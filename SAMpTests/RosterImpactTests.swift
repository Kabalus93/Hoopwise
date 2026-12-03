import XCTest
@testable import Hoopwise

/// Session level vs class level (4 Dec 2026, Luther): a session-level change
/// touches that one session; a class-level change touches the class and its
/// upcoming sessions; no game is ever deleted, and a removed athlete's mark
/// (and charge) on the session they leave is cleared.
@MainActor
final class RosterImpactTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var program: Program!
    private let now = Date()

    override func setUp() {
        dm = SwiftDataManager.inMemoryForTesting()
        program = Program(name: "U10 Tuesdays", ageGroup: .u10)
        dm.addProgram(program)
    }

    private func student(_ name: String, enrolled: Bool = true, balance: Int = 0) -> Student {
        let s = Student(name: name)
        dm.addStudent(s)
        if enrolled { dm.addStudentEnrollment(studentId: s.id, programId: program.id) }
        if balance > 0 {
            dm.addContract(Contract(studentId: s.id, contractNumber: 1, kind: .group, bundleSize: balance,
                                    bundlePurchaseDate: now.addingTimeInterval(-90 * 86_400)))
        }
        return s
    }

    @discardableResult
    private func session(days: Double, status: SessionEventStatus = .scheduled) -> SessionEvent {
        let start = now.addingTimeInterval(days * 86_400)
        let event = SessionEvent(programId: program.id, title: program.name, date: start, startTime: start,
                                 endTime: start.addingTimeInterval(5400), status: status, attendeeIds: [])
        dm.addSessionEvent(event)
        return event
    }

    private func stored(_ s: SessionEvent) -> SessionEvent { dm.sessionEvents.first { $0.id == s.id }! }
    private func remaining(_ s: Student) -> Int? { dm.contracts.first { $0.studentId == s.id }?.bundleRedemptionsRemaining }

    private func playedGame(in session: SessionEvent, with ids: [UUID]) {
        var g = SessionGame(sessionId: session.id,
                            teams: [GameTeam(name: "A", colorHex: "#FFFFFF", playerIds: ids),
                                    GameTeam(name: "B", colorHex: "#000000", playerIds: [UUID()])],
                            durationMinutes: 8)
        g.activeTeamIds = g.teams.map(\.id)
        g.status = .completed
        dm.appendSessionGame(toSessionId: session.id, game: g)
    }

    // MARK: Session level

    func testAddingToAnUpcomingSessionExpectsThemWithoutChargingAnyone() {
        let a = student("A", balance: 10)
        let guest = student("Guest", enrolled: false, balance: 10)
        let next = session(days: 3), later = session(days: 10)

        dm.addStudentsToSessionOnly(sessionId: next.id, studentIds: [guest.id], now: now)

        let after = stored(next)
        XCTAssertEqual(Set(AttendanceMath.expectedIds(of: after, programs: dm.programs)), [a.id, guest.id])
        XCTAssertTrue(after.actualAttendeeIds.isEmpty, "not marked present days before the session")
        XCTAssertEqual(remaining(guest), 10, "nobody charged for a session that has not happened")
        XCTAssertEqual(dm.programs.first { $0.id == program.id }?.enrolledStudentIds, [a.id], "the class is untouched")
        XCTAssertEqual(AttendanceMath.expectedIds(of: stored(later), programs: dm.programs), [a.id],
                       "the guest is not expected at the class's other sessions")
    }

    func testAddingToASessionUnderWayMarksThemPresent() {
        student("A")
        let guest = student("Guest", enrolled: false, balance: 10)
        let today = session(days: -0.01, status: .inProgress)

        dm.addStudentsToSessionOnly(sessionId: today.id, studentIds: [guest.id], now: now)

        XCTAssertTrue(stored(today).actualAttendeeIds.contains(guest.id))
        XCTAssertEqual(remaining(guest), 9)
    }

    func testRemovingFromOneSessionClearsTheMarkAndChargeButKeepsTheGames() {
        let a = student("A", balance: 10), b = student("B", balance: 10)
        let held = session(days: -2, status: .completed), next = session(days: 5)
        dm.setStudentAttendanceStates(sessionId: held.id, states: [a.id: .present, b.id: .present])
        playedGame(in: held, with: [a.id, b.id])
        XCTAssertEqual(remaining(b), 9)
        XCTAssertEqual(RosterImpact.sessionRemoval([b.id], from: stored(held)),
                       .init(marked: [b.id], gamesHere: 1), "the screen can say what goes and what stays")

        dm.removeStudentsFromSessionOnly(sessionId: held.id, studentIds: [b.id])

        let after = stored(held)
        XCTAssertFalse(after.actualAttendeeIds.contains(b.id))
        XCTAssertEqual(remaining(b), 10, "the charge for a session they are no longer on is returned")
        XCTAssertEqual(remaining(a), 9)
        XCTAssertEqual(RosterImpact.games(of: b.id, in: [after]), 1, "the game stays, with them in it")
        XCTAssertTrue(dm.programs.first { $0.id == program.id }!.enrolledStudentIds.contains(b.id), "still in the class")
        XCTAssertTrue(AttendanceMath.expectedIds(of: stored(next), programs: dm.programs).contains(b.id),
                      "still expected at the class's next session")
    }

    // MARK: Class level

    func testClassLevelChangesTouchUpcomingSessionsOnly() {
        let a = student("A", balance: 10), b = student("B", balance: 10)
        let newcomer = student("New", enrolled: false)
        let held = session(days: -7, status: .completed), next = session(days: 2), later = session(days: 9)
        dm.setStudentAttendanceStates(sessionId: held.id, states: [a.id: .present, b.id: .present])
        playedGame(in: held, with: [b.id])

        let change = RosterImpact.classChange(programId: program.id, before: [a.id, b.id], after: [a.id, newcomer.id],
                                              programs: dm.programs, sessions: dm.sessionEvents, now: now)
        XCTAssertEqual(change.added, [newcomer.id])
        XCTAssertEqual(change.removed, [b.id])
        XCTAssertEqual(change.upcoming, 2)
        XCTAssertEqual(change.heldKept, 1)
        XCTAssertEqual(change.gamesKept, 1)

        dm.setClassRoster(programId: program.id, to: [a.id, newcomer.id], now: now)

        for upcoming in [next, later] {
            let expected = Set(AttendanceMath.expectedIds(of: stored(upcoming), programs: dm.programs))
            XCTAssertTrue(expected.contains(newcomer.id))
            XCTAssertFalse(expected.contains(b.id))
        }
        let past = stored(held)
        XCTAssertTrue(past.actualAttendeeIds.contains(b.id), "a held session keeps who was there")
        XCTAssertEqual(remaining(b), 9, "and what it charged")
        XCTAssertEqual(RosterImpact.games(of: b.id, in: [past]), 1, "their game stays")
    }

    // MARK: A completed session that did not happen

    func testACompletedSessionCanStillBeMarkedAsNotHappened() {
        var done = session(days: -3, status: .completed)
        XCTAssertTrue(SessionLifecycle.isAllowed(.skip(.other), from: done.status))
        XCTAssertTrue(SessionLifecycle.apply(.skip(.other), to: &done))
        XCTAssertTrue(SessionLifecycle.didNotHappen(done))
        XCTAssertFalse(SessionLifecycle.isAllowed(.skip(.other), from: .cancelled))
    }
}
