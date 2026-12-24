import XCTest
import SwiftData
@testable import Hoopwise

/// The full backup (DataBackup): every row, the JSON inside them and the
/// photos kept beside the store come back from the archive.
@MainActor
final class DataBackupTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("backup-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func container(_ url: URL) throws -> ModelContainer {
        try ModelContainer(for: SwiftDataManager.schema,
                           configurations: [ModelConfiguration(schema: SwiftDataManager.schema, url: url,
                                                               allowsSave: true, cloudKitDatabase: .none)])
    }

    func testABackupBringsBackEveryRowItsJSONAndItsPhotos() throws {
        let source = folder.appendingPathComponent("source.store")
        let studentId = UUID(), sessionId = UUID(), contractId = UUID()
        let photo = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })   // large: external storage
        var game = SessionGame(sessionId: sessionId, teams: [GameTeam(name: "Black", colorHex: "#000000", playerIds: [studentId])])
        game.addStat(.points(2), for: studentId, teamId: game.teams[0].id)
        do {
            let c = try container(source)
            let context = ModelContext(c)
            let student = SDStudent.from(Student(id: studentId, name: "Backup Kid"))
            student.profileImageData = photo
            context.insert(student)
            let session = SDSessionEvent(id: sessionId, title: "Class", date: Date(), startTime: Date(), endTime: Date().addingTimeInterval(3600))
            session.games = [game]
            session.actualAttendeeIds = [studentId]
            context.insert(session)
            var contract = Contract(studentId: studentId, kind: .privateBundle, pricePerSession: 100, bundleSize: 10)
            contract.bundleSessionIds = [sessionId]
            let sdContract = SDContract.from(contract)
            sdContract.id = contractId
            context.insert(sdContract)
            try context.save()
        }

        let made = try DataBackup.makeArchive(from: source)
        XCTAssertTrue(made.manifest.report.ok)
        XCTAssertEqual(made.manifest.count("SDStudent"), 1)
        XCTAssertEqual(try DataBackup.manifest(of: made.data).report.lines, made.manifest.report.lines)

        // Restored into an empty store.
        let target = folder.appendingPathComponent("target.store")
        let report = try DataBackup.restore(made.data, into: target)
        XCTAssertTrue(report.ok, report.text)

        let context = ModelContext(try container(target))
        let student = try XCTUnwrap(context.fetch(FetchDescriptor<SDStudent>()).first)
        XCTAssertEqual(student.id, studentId)
        XCTAssertEqual(student.profileImageData, photo, "the photo kept beside the store comes back")
        let session = try XCTUnwrap(context.fetch(FetchDescriptor<SDSessionEvent>()).first)
        XCTAssertEqual(session.games, [game], "the games JSON comes back")
        XCTAssertEqual(session.actualAttendeeIds, [studentId])
        let contract = try XCTUnwrap(context.fetch(FetchDescriptor<SDContract>()).first)
        XCTAssertEqual(contract.toStruct().bundleSessionIds, [sessionId], "and the charges")
    }

    func testARestoreReplacesTheSameRecordAndKeepsNewerOnes() throws {
        let source = folder.appendingPathComponent("a.store")
        let id = UUID()
        do {
            let context = ModelContext(try container(source))
            context.insert(SDStudent.from(Student(id: id, name: "Before")))
            try context.save()
        }
        let archive = try DataBackup.makeArchive(from: source).data
        let laterId = UUID()
        do {
            let context = ModelContext(try container(source))
            try context.fetch(FetchDescriptor<SDStudent>()).first?.name = "Changed"
            context.insert(SDStudent.from(Student(id: laterId, name: "Added later")))
            try context.save()
        }
        _ = try DataBackup.restore(archive, into: source)
        let context = ModelContext(try container(source))
        let names = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<SDStudent>()).map { ($0.id, $0.name) })
        XCTAssertEqual(names[id], "Before")
        XCTAssertEqual(names[laterId], "Added later")
    }

    func testAnythingElseIsRefused() {
        XCTAssertThrowsError(try DataBackup.manifest(of: Data("not a zip".utf8)))
        let noStore = XLSXZipWriter.storedArchive([("manifest.json", Data("{}".utf8))])
        XCTAssertThrowsError(try DataBackup.manifest(of: noStore))
    }

    func testTheFileNameIsStable() {
        let date = Date(timeIntervalSince1970: 1_796_600_000)
        XCTAssertTrue(DataBackup.fileName(for: date).hasPrefix("Hoopsidian Backup 2026-"))
        XCTAssertTrue(DataBackup.fileName(for: date).hasSuffix(".zip"))
    }
}
