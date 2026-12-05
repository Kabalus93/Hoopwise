import XCTest
@testable import Hoopwise

/// Audit #2: a session whose stored roster is empty reads the class's
/// enrolment as it is TODAY, so an athlete enrolled later was "expected and
/// unmarked" at every earlier session with a roll call, and the next
/// automation pass wrote an unexcused absence on each and charged it.
@MainActor
final class LateEnrolmentChargeTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var program: Program!

    override func setUp() {
        dm = SwiftDataManager.inMemoryForTesting()
        program = Program(name: "U10 Late", ageGroup: .u10)
        dm.addProgram(program)
    }

    private func athlete(_ name: String, enrol: Bool) -> Student {
        let s = Student(name: name)
        dm.addStudent(s)
        dm.addContract(Contract(studentId: s.id, kind: .group, bundleSize: 20,
                                bundlePurchaseDate: Date().addingTimeInterval(-200 * 86_400)))
        if enrol { dm.addStudentEnrollment(studentId: s.id, programId: program.id) }
        return s
    }

    private func heldSession(daysAgo: Double) -> SessionEvent {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        let s = SessionEvent(programId: program.id, title: "Class", date: start, startTime: start,
                             endTime: start.addingTimeInterval(5400), status: .completed, attendeeIds: [])
        dm.addSessionEvent(s)
        return s
    }

    private func charged(_ s: Student, _ session: SessionEvent) -> Bool {
        dm.contracts.contains { $0.studentId == s.id && $0.bundleSessionIds.contains(session.id) }
    }

    func testAnAthleteWhoJoinsLaterIsNotChargedForEarlierSessions() {
        let early = athlete("Early", enrol: true)
        let session = heldSession(daysAgo: 3)
        dm.setStudentAttendanceStates(sessionId: session.id, states: [early.id: .present])   // roll call

        let late = athlete("Late", enrol: true)                                               // joins after
        dm.chargeInferredAbsences()
        XCTAssertFalse(charged(late, session), "not expected at a class held before they joined")
        XCTAssertFalse(dm.sessionEvents.first { $0.id == session.id }!.unexcusedAbsences.contains(late.id))
    }

    func testTheRosterStillCountsWhoWasThere() {
        let a = athlete("A", enrol: true), b = athlete("B", enrol: true)
        let session = heldSession(daysAgo: 3)
        dm.setStudentAttendanceStates(sessionId: session.id, states: [a.id: .present])
        dm.chargeInferredAbsences()
        XCTAssertTrue(charged(b, session), "an enrolled athlete left unmarked is still inferred absent and charged")
    }

    func testAnOldSessionMarkedBeforeThisFixDoesNotChargeNewcomers() {
        // Roll call taken by an older build: marks but no stored roster.
        let a = athlete("A", enrol: true)
        let session = heldSession(daysAgo: 6)
        dm.setSessionAttendance(sessionId: session.id, actualAttendeeIds: [a.id], excusedAbsences: [])
        let late = athlete("Late", enrol: true)
        dm.chargeInferredAbsences()
        XCTAssertFalse(charged(late, session))
    }
}
