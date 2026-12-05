import XCTest
import SwiftData
@testable import Hoopwise

/// The read-only report of charges the billing bugs may have made.
@MainActor
final class ChargeAuditTests: XCTestCase {
    private func session(_ day: Double, program: UUID, roster: [UUID] = [], present: [UUID] = [], absent: [UUID] = []) -> SessionEvent {
        let start = Date(timeIntervalSince1970: 1_790_000_000 + day * 86_400)
        return SessionEvent(programId: program, title: "Class", date: start, startTime: start, endTime: start.addingTimeInterval(5400),
                            status: .completed, attendeeIds: roster, actualAttendeeIds: present, unexcusedAbsences: absent)
    }

    func testItFindsChargesBeforeTheRecordAndOpeningRunsOnly() {
        let program = UUID()
        var newcomer = Student(name: "New")
        newcomer.createdAt = Date(timeIntervalSince1970: 1_790_000_000 + 10 * 86_400)
        var oldRegular = Student(name: "Regular")
        oldRegular.createdAt = Date(timeIntervalSince1970: 1_780_000_000)

        let s1 = session(1, program: program, present: [oldRegular.id], absent: [newcomer.id])          // before record
        let s2 = session(12, program: program, present: [oldRegular.id], absent: [newcomer.id])          // opening run
        let s3 = session(14, program: program, present: [oldRegular.id], absent: [newcomer.id])          // opening run
        let s4 = session(16, program: program, present: [newcomer.id], absent: [oldRegular.id])          // ordinary absence
        let s5 = session(18, program: program, present: [oldRegular.id], absent: [newcomer.id])          // after first came: ordinary
        let all = [s1, s2, s3, s4, s5]
        let contracts = [
            Contract(studentId: newcomer.id, kind: .group, bundleSize: 20, bundleSessionIds: [s1.id, s2.id, s3.id, s5.id]),
            Contract(studentId: oldRegular.id, kind: .group, bundleSize: 20, bundleSessionIds: [s4.id]),
        ]
        let found = ChargeAudit.suspects(sessions: all, students: [newcomer, oldRegular], contracts: contracts)
        XCTAssertEqual(found.filter { $0.reason == .beforeRecord }.map(\.sessionId), [s1.id])
        XCTAssertEqual(Set(found.filter { $0.reason == .beforeFirstAttendance }.map(\.sessionId)), [s2.id, s3.id])
        XCTAssertFalse(found.contains { $0.studentId == oldRegular.id }, "an athlete who came before is not listed")
    }

    func testAnUnchargedAbsenceIsNotListed() {
        let program = UUID()
        var kid = Student(name: "Kid")
        kid.createdAt = Date(timeIntervalSince1970: 1_799_000_000)
        let s = session(1, program: program, absent: [kid.id])
        XCTAssertTrue(ChargeAudit.suspects(sessions: [s], students: [kid], contracts: []).isEmpty)
    }

    /// TEST_RUNNER_HOOPWISE_CHECK_STORE=<folder with default.store>: prints the report for that store.
    func testReportOnARealStore() throws {
        guard let path = ProcessInfo.processInfo.environment["HOOPWISE_CHECK_STORE"] else { throw XCTSkip("no store given") }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("audit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        for suffix in ["", "-wal", "-shm"] {
            let from = URL(fileURLWithPath: path).appendingPathComponent("default.store" + suffix)
            if FileManager.default.fileExists(atPath: from.path) { try FileManager.default.copyItem(at: from, to: temp.appendingPathComponent("default.store" + suffix)) }
        }
        let context = ModelContext(try ModelContainer(for: SwiftDataManager.schema, configurations: [
            ModelConfiguration(schema: SwiftDataManager.schema, url: temp.appendingPathComponent("default.store"), allowsSave: false, cloudKitDatabase: .none)]))
        let students = try context.fetch(FetchDescriptor<SDStudent>()).map { $0.toStruct() }
        let sessions = try context.fetch(FetchDescriptor<SDSessionEvent>()).map { $0.toStruct() }
        let contracts = try context.fetch(FetchDescriptor<SDContract>()).map { $0.toStruct() }
        let found = ChargeAudit.suspects(sessions: sessions, students: students, contracts: contracts)
        print("CHARGE AUDIT: \(students.count) athletes, \(sessions.count) sessions, \(found.count) suspect charges")
        for s in found {
            print("CHARGE AUDIT: \(students.first { $0.id == s.studentId }?.name ?? "?") · \(s.sessionStart) · contract \(s.contractNumber) · \(s.reason.rawValue)")
        }
    }
}
