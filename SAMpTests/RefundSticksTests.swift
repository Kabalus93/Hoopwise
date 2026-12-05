import XCTest
@testable import Hoopwise

/// Audit #1: a refund did not stick. (a) The contract sheet kept the copy it
/// was opened with and its Save wrote that copy back — refund then Save
/// re-charged at once. (b) Any later save of the session re-ran redemption for
/// everyone still marked present or absent, charging the refunded athlete
/// again.
@MainActor
final class RefundSticksTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var student: Student!
    private var session: SessionEvent!

    override func setUp() async throws {
        try await super.setUp()
        dm = SwiftDataManager.inMemoryForTesting()
        student = Student(name: "Refund Kid")
        dm.addStudent(student)
        dm.addContract(Contract(studentId: student.id, kind: .privateBundle, pricePerSession: 300, bundleSize: 10))
        let start = Date().addingTimeInterval(-86_400)
        session = SessionEvent(title: "Private", date: start, startTime: start, endTime: start.addingTimeInterval(3600),
                               status: .completed, attendeeIds: [student.id])
        dm.addSessionEvent(session)
        dm.setStudentAttendanceStates(sessionId: session.id, states: [student.id: .present])
        XCTAssertEqual(charged(), 1, "the private lesson charged one session")
    }

    private func charged() -> Int {
        dm.contracts.filter { $0.studentId == student.id }.reduce(0) { $0 + $1.bundleSessionIds.filter { $0 == session.id }.count }
    }

    func testARefundSurvivesLaterSavesOfTheSession() throws {
        dm.refundAndRemember(sessionId: session.id, studentId: student.id)
        XCTAssertEqual(charged(), 0)

        var edited = try XCTUnwrap(dm.sessionEvents.first { $0.id == session.id })
        edited.notes = "Worked on lay-ups"
        dm.updateSessionEvent(edited)
        XCTAssertEqual(charged(), 0, "saving the session does not charge them again")

        let other = UUID()
        dm.setStudentAttendanceStates(sessionId: session.id, states: [other: .present])
        XCTAssertEqual(charged(), 0, "nor does marking someone else")
    }

    func testTheContractSheetSavesOverWhatIsStoredNotItsOldCopy() throws {
        let opened = try XCTUnwrap(dm.contracts.first { $0.studentId == student.id })   // the sheet's copy
        dm.refundAndRemember(sessionId: session.id, studentId: student.id)
        var saved = dm.storedContract(opened)                                          // what Save edits
        saved.notes = "Paid in cash"
        dm.updateContract(saved)
        XCTAssertEqual(charged(), 0, "Save after Refund keeps the refund")
    }

    func testOtherAthletesAreStillCharged() throws {
        let classmate = Student(name: "Classmate")
        dm.addStudent(classmate)
        dm.addContract(Contract(studentId: classmate.id, kind: .privateBundle, pricePerSession: 300, bundleSize: 10))
        dm.refundAndRemember(sessionId: session.id, studentId: student.id)
        dm.setStudentAttendanceStates(sessionId: session.id, states: [classmate.id: .present])
        XCTAssertTrue(dm.contracts.contains { $0.studentId == classmate.id && $0.bundleSessionIds.contains(session.id) })
    }
}
