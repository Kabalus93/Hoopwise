import XCTest
@testable import Hoopwise

/// The audit of Edit Class, phases and the session page (4 Dec 2026): each
/// test pins one defect it found.
@MainActor
final class SessionAuditTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var program: Program!
    private let cal = Calendar.current
    private let now = Date()

    override func setUp() async throws {
        try await super.setUp()
        dm = SwiftDataManager.inMemoryForTesting()
        program = Program(name: "U10 Wed Thu", ageGroup: .u10, status: .active,
                          recurringDays: [.wednesday, .thursday],
                          defaultSessionTime: cal.date(bySettingHour: 18, minute: 30, second: 0, of: now),
                          defaultSessionDurationMinutes: 90, usesPhases: false)
        dm.addProgram(program)
    }

    override func tearDown() async throws {
        dm = nil; program = nil
        try await super.tearDown()
    }

    private func session(days: Double, status: SessionEventStatus = .scheduled, phase: UUID? = nil,
                         series: UUID? = nil, drills: [UUID] = []) -> SessionEvent {
        let start = now.addingTimeInterval(days * 86_400)
        var s = SessionEvent(microCycleId: phase, programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(5400), status: status, attendeeIds: [])
        s.seriesId = series
        s.curriculum.skillDrillIds = drills
        return s
    }

    @discardableResult
    private func add(_ s: SessionEvent) -> SessionEvent { dm.addSessionEvent(s); return s }
    private var mine: [SessionEvent] { dm.sessionEvents.filter { $0.programId == program.id } }

    /// Edit Class on a private client's class (no time of day) used to move
    /// every upcoming lesson to whatever time the form showed.
    func testSettingATimeOnAClassThatHadNoneMovesNoSession() {
        var before = program!
        before.defaultSessionTime = nil
        var after = before
        after.defaultSessionTime = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now)
        let lessons = [session(days: 2), session(days: 5)]
        XCTAssertTrue(ProgramSessionSync.follow(before: before, after: after, sessions: lessons, now: now).isEmpty)
        // A class WITH a time still carries its sessions to the new one.
        let moved = ProgramSessionSync.follow(before: program, after: after,
                                              sessions: [session(days: 2)].map { s in
                                                  var s = s
                                                  let at = cal.date(bySettingHour: 18, minute: 30, second: 0, of: s.startTime)!
                                                  s.startTime = at; s.date = at; s.endTime = at.addingTimeInterval(5400)
                                                  return s
                                              }, now: now)
        XCTAssertEqual(moved.count, 1)
        XCTAssertEqual(cal.component(.hour, from: moved[0].startTime), 9)
    }

    /// Adding and removing days at once: the sessions just created take plans
    /// but their emptiness is not part of the sequence.
    func testPlansReflowOntoFreshSessionsWithoutLosingEveryOtherOne() {
        let a = UUID(), b = UUID(), c = UUID()
        let old1 = session(days: 2, drills: [a]), old2 = session(days: 9, drills: [b]), old3 = session(days: 16, drills: [c])
        let new1 = session(days: 3), new2 = session(days: 10), new3 = session(days: 17)
        let all = [old1, new1, old2, new2, old3, new3]
        let result = ProgramSessionSync.reflowPlans(removing: [old1.id, old2.id, old3.id], programId: program.id,
                                                    sessions: all, fresh: [new1.id, new2.id, new3.id], now: now)
        let plans = Dictionary(uniqueKeysWithValues: result.updated.map { ($0.id, $0.curriculum.skillDrillIds) })
        XCTAssertEqual(plans[new1.id], [a])
        XCTAssertEqual(plans[new2.id], [b])
        XCTAssertEqual(plans[new3.id], [c])
        XCTAssertEqual(result.leftOver, 0)
    }

    /// Edit Details: the day moves start AND end, not `date` alone.
    func testATimeIsCarriedToAnotherDay() {
        let time = cal.date(bySettingHour: 16, minute: 45, second: 0, of: now)!
        let day = cal.date(byAdding: .day, value: 9, to: now)!
        let moved = EditSessionDetailsView.moved(time, to: day)
        XCTAssertTrue(cal.isDate(moved, inSameDayAs: day))
        XCTAssertEqual(cal.component(.hour, from: moved), 16)
        XCTAssertEqual(cal.component(.minute, from: moved), 45)
    }

    /// "Delete Series" removed the whole generated run, held sessions and
    /// their attendance included.
    func testDeletingASeriesTakesOnlyWhatIsStillAhead() {
        let series = UUID()
        let held = add(session(days: -7, status: .completed, series: series))
        add(session(days: 2, series: series))
        add(session(days: 9, series: series))
        XCTAssertEqual(dm.upcomingInSeries(of: held, now: now).count, 2)
        XCTAssertEqual(dm.deleteRecurringSeries(of: held), 2)
        XCTAssertEqual(mine.map(\.id), [held.id], "the held session stays")
    }

    /// A new weekday on a class with no phases silently added nothing.
    func testANewWeekdayOnAClassWithoutPhasesGetsSessionsAsFarAsItIsScheduled() {
        add(session(days: 20))
        let created = dm.backfillSessions(forProgramId: program.id, addedDays: [.monday])
        XCTAssertGreaterThan(created, 0)
        let mondays = mine.filter { cal.component(.weekday, from: $0.startTime) == 2 }
        XCTAssertEqual(mondays.count, created)
        XCTAssertTrue(mondays.allSatisfy { $0.startTime > now && $0.startTime <= now.addingTimeInterval(21 * 86_400) })
    }

    /// Plan a cycle from a date already gone created held-looking sessions.
    func testPlanningACycleFromAPastDateCreatesNothingBehindNow() {
        let start = cal.date(byAdding: .day, value: -28, to: cal.startOfDay(for: now))!
        let target = cal.date(byAdding: .day, value: 27, to: cal.startOfDay(for: now))!
        let input = CyclePlanner.Input(program: program, start: start, target: target, level: 3, emphasis: [])
        let planned = CyclePlanner.plan(input)
        XCTAssertFalse(planned.isEmpty)
        CyclePlanner.apply(planned, input: input, dataManager: dm, now: now)
        XCTAssertFalse(mine.isEmpty)
        XCTAssertTrue(mine.allSatisfy { $0.startTime > now }, "no session before now")
    }

    /// After "Stop following" a filled session kept its Guide bar and a dead
    /// "next step" button.
    func testASessionIsAGuideSessionOnlyWhileItsClassFollowsTheGuide() {
        let s = add(session(days: 2))
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, now: now)
        let filled = dm.sessionEvents.first { $0.id == s.id }!
        XCTAssertNotNil(GuideSessionContext.make(filled, programs: dm.programs))
        dm.stopGuide(programId: program.id)
        XCTAssertNil(GuideSessionContext.make(filled, programs: dm.programs))
        XCTAssertGreaterThan(filled.curriculum.totalDrillCount, 0, "its plan stays")
    }

    /// A plan that moves on takes the drills, not the people.
    func testAMovedPlanLeavesEachSessionItsOwnCoaches() {
        let coach = UUID(), other = UUID(), drill = UUID()
        var first = session(days: 2, drills: [drill])
        first.curriculum.coachIds = [coach]
        var second = session(days: 9)
        second.curriculum.coachIds = [other]
        guard let forward = SessionPlanShift.forward(cancelling: first, in: [first, second]) else {
            return XCTFail("nothing moved")
        }
        XCTAssertEqual(forward.updated.first?.curriculum.skillDrillIds, [drill])
        XCTAssertEqual(forward.updated.first?.curriculum.coachIds, [other])
    }

    /// Reordering phases of a class that ran for months without them chained
    /// them back to its first day, upcoming sessions with them.
    func testReorderingNeverChainsPhasesBackToAStartLongGone() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        let a = MicroCycle(programId: program.id, phaseNumber: 1, title: "A", durationWeeks: 2, startDate: day(7), endDate: day(20))
        let b = MicroCycle(programId: program.id, phaseNumber: 2, title: "B", durationWeeks: 2, startDate: day(21), endDate: day(34))
        let inA = session(days: 8, phase: a.id), inB = session(days: 22, phase: b.id)
        let plan = PhaseReorder.plan(ordered: [b, a], sessions: [inA, inB],
                                     classStart: day(-120), now: now, calendar: cal)
        let starts = Dictionary(uniqueKeysWithValues: plan.phases.map { ($0.title, $0.startDate!) })
        XCTAssertEqual(starts["B"], day(7), "from the phases' own first day, not the class's")
        XCTAssertEqual(plan.shifts[inB.id], -14 * 86_400)
        XCTAssertEqual(plan.shifts[inA.id], 14 * 86_400)
        XCTAssertTrue(plan.shifts.allSatisfy { id, delta in
            ([inA, inB].first { $0.id == id }!.startTime.addingTimeInterval(delta)) > now
        })
    }
}
