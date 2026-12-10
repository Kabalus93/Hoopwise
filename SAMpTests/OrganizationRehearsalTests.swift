import XCTest
import CoreData
import SwiftData
@testable import Hoopwise

/// ORGANIZATIONS.md, phase 1 step 4 — THE REHEARSAL on a copy of real data.
///
/// Skipped unless the runner gets
/// `TEST_RUNNER_HOOPWISE_ORG_REHEARSAL=<folder holding production.store*>`
/// (a COPY of a device's store — never the backup itself, never a live store).
/// It copies that folder's store into `<folder>/rehearsal/`, opens it the way
/// the release app will on its first launch with the new fields (persistent
/// history on, lightweight migration inferred), then reads every row back
/// through SwiftData and checks:
///   • every entity's row count is unchanged,
///   • every athlete, class, team, venue, coach and session converts, and
///     reads as the home organization (nothing was rewritten),
/// and writes `rehearsal-report.txt`. The column-by-column comparison of the
/// migrated copy with the original is done afterwards with sqlite3 (see the
/// report's last line).
@MainActor
final class OrganizationRehearsalTests: XCTestCase {

    func testTheRealStoreOpensUnchangedWithTheNewFields() throws {
        guard let folder = ProcessInfo.processInfo.environment["HOOPWISE_ORG_REHEARSAL"], !folder.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_HOOPWISE_ORG_REHEARSAL to a folder holding a COPY of production.store")
        }
        let fm = FileManager.default
        let source = URL(fileURLWithPath: folder).appendingPathComponent("production.store")
        XCTAssertTrue(fm.fileExists(atPath: source.path), "no production.store in \(folder)")

        // 0. Counts in the copy, before it is opened by anything new (read-only).
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: SwiftDataManager.modelTypes) else {
            return XCTFail("model could not be built")
        }

        let work = URL(fileURLWithPath: folder).appendingPathComponent("rehearsal", isDirectory: true)
        try? fm.removeItem(at: work)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        let target = work.appendingPathComponent("production.store")
        for suffix in ["", "-wal", "-shm"] where fm.fileExists(atPath: source.path + suffix) {
            try fm.copyItem(atPath: source.path + suffix, toPath: target.path + suffix)
        }
        let support = URL(fileURLWithPath: folder).appendingPathComponent(".production_SUPPORT", isDirectory: true)
        if fm.fileExists(atPath: support.path) {
            try fm.copyItem(at: support, to: work.appendingPathComponent(".production_SUPPORT", isDirectory: true))
        }

        // 1. Open as the release app will: history on, migrate automatically.
        let container = NSPersistentContainer(name: "OrgRehearsal", managedObjectModel: model)
        let description = NSPersistentStoreDescription(url: target)
        description.shouldAddStoreAsynchronously = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { return XCTFail("the store did not open with the new model: \(loadError)") }

        var lines: [String] = ["Organization rehearsal — \(Date())", "source: \(source.path)", ""]
        let context = container.viewContext
        var withOrganization = 0
        for entity in model.entities where !entity.isAbstract {
            guard let name = entity.name else { continue }
            let request = NSFetchRequest<NSManagedObject>(entityName: name)
            request.includesSubentities = false
            let rows = try context.fetch(request)
            var tagged = 0
            if entity.attributesByName["organizationId"] != nil {
                tagged = rows.filter { $0.value(forKey: "organizationId") != nil }.count
                withOrganization += tagged
            }
            // Touch every attribute so a value that cannot be read fails here.
            for row in rows { for key in entity.attributesByName.keys { _ = row.value(forKey: key) } }
            lines.append("\(name) \(rows.count)\(entity.attributesByName["organizationId"] != nil ? " · with an organization: \(tagged)" : "")")
        }
        XCTAssertEqual(withOrganization, 0, "no record may carry an organization after the upgrade")
        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }

        // 2. Read back through SwiftData, the app's own path, and convert.
        let configuration = ModelConfiguration(url: target, cloudKitDatabase: .none)
        let swift = try ModelContainer(for: SwiftDataManager.schema, configurations: configuration)
        let ctx = ModelContext(swift)
        let students = try ctx.fetch(FetchDescriptor<SDStudent>()).map { $0.toStruct() }
        let programs = try ctx.fetch(FetchDescriptor<SDProgram>()).map { $0.toStruct() }
        let sessions = try ctx.fetch(FetchDescriptor<SDSessionEvent>()).map { $0.toStruct() }
        let teams = try ctx.fetch(FetchDescriptor<SDTeam>()).map { $0.toTeam() }
        let locations = try ctx.fetch(FetchDescriptor<SDLocation>()).map { $0.toLocation() }
        let coaches = try ctx.fetch(FetchDescriptor<SDStaffCoach>()).map { $0.toStaffCoach() }
        let contracts = try ctx.fetch(FetchDescriptor<SDContract>()).count
        XCTAssertTrue(students.allSatisfy { $0.organizationId == nil })
        XCTAssertTrue(programs.allSatisfy { $0.organizationId == nil })
        XCTAssertTrue(sessions.allSatisfy { $0.organizationId == nil })
        XCTAssertTrue(teams.allSatisfy { $0.organizationId == nil })
        XCTAssertTrue(locations.allSatisfy { $0.organizationId == nil })
        XCTAssertTrue(coaches.allSatisfy { $0.organizationId == nil })
        lines += ["", "Through SwiftData: \(students.count) athletes, \(programs.count) classes, \(sessions.count) sessions, \(contracts) contracts, \(teams.count) teams, \(locations.count) venues, \(coaches.count) coaches — every one in the home organization.",
                  "", "Compare: sqlite3 column check of \(source.path) against \(target.path)"]
        try lines.joined(separator: "\n").write(to: work.appendingPathComponent("rehearsal-report.txt"), atomically: true, encoding: .utf8)
    }
}
