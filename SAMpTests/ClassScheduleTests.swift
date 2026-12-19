import XCTest
@testable import Hoopwise

/// The class page's audit (4 Dec 2026): a class's calendar can be read and
/// extended, phases are numbered in order after the Guide aligns them, and
/// the creation flow's level suggestion.
@MainActor
final class ClassScheduleTests: XCTestCase {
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

    @discardableResult
    private func addSession(days: Double, status: SessionEventStatus = .scheduled, phase: UUID? = nil) -> SessionEvent {
        let start = now.addingTimeInterval(days * 86_400)
        let s = SessionEvent(microCycleId: phase, programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(5400), status: status, attendeeIds: [])
        dm.addSessionEvent(s)
        return s
    }

    private var mine: [SessionEvent] { dm.sessionEvents.filter { $0.programId == program.id } }

    // MARK: - Ending a class

    func testEndingAClassArchivesItAndClearsOnlyWhatIsAhead() {
        let held = addSession(days: -3, status: .completed)
        let skippedAhead = addSession(days: 1, status: .skipped)
        let ahead1 = addSession(days: 2)
        let ahead2 = addSession(days: 9)

        let preview = dm.classEnding(programId: program.id, now: now)
        XCTAssertEqual(preview.ahead, 3)
        XCTAssertEqual(preview.held, 1)

        let removed = dm.endClass(programId: program.id, now: now)
        XCTAssertEqual(removed, 3)
        XCTAssertEqual(mine.map(\.id), [held.id], "what happened stays; nothing ahead is left on the calendar")
        XCTAssertFalse(mine.contains { [skippedAhead.id, ahead1.id, ahead2.id].contains($0.id) })

        let ended = dm.programs.first { $0.id == program.id }
        XCTAssertEqual(ended?.status, .archived)
        XCTAssertEqual(ended?.endDate.map { abs($0.timeIntervalSince(now)) < 1 }, true, "an open class ends today")
    }

    // MARK: - Pure

    func testNewStartsFallOnTheClassDaysNeverOnATakenDayNeverInThePast() {
        let monday = cal.date(from: DateComponents(year: 2027, month: 3, day: 1))!   // a Monday
        let taken: Set<Date> = [cal.date(from: DateComponents(year: 2027, month: 3, day: 4))!]   // that Thursday
        let starts = ClassSchedule.newStarts(weekdays: [.wednesday, .thursday], hour: 18, minute: 30, weeks: 2,
                                             from: monday, taken: taken,
                                             now: cal.date(from: DateComponents(year: 2027, month: 1, day: 1))!, calendar: cal)
        XCTAssertEqual(starts.count, 3, "two weeks of Wed + Thu, less the Thursday already there")
        XCTAssertTrue(starts.allSatisfy { [4, 5].contains(cal.component(.weekday, from: $0)) })
        XCTAssertTrue(starts.allSatisfy { cal.component(.hour, from: $0) == 18 && cal.component(.minute, from: $0) == 30 })

        let byCount = ClassSchedule.newStarts(weekdays: [.wednesday], hour: 9, minute: 0, count: 5, from: monday,
                                              taken: [], now: monday, calendar: cal)
        XCTAssertEqual(byCount.count, 5)

        let past = ClassSchedule.newStarts(weekdays: [.wednesday], hour: 9, minute: 0, weeks: 1, from: monday,
                                           taken: [], now: monday.addingTimeInterval(30 * 86_400), calendar: cal)
        XCTAssertTrue(past.isEmpty, "nothing is laid out in the past")
        XCTAssertTrue(ClassSchedule.newStarts(weekdays: [], hour: 9, minute: 0, weeks: 4, from: monday, taken: []).isEmpty,
                      "a class with no fixed day gets nothing")
    }

    func testTheSummaryIsWhatIsAheadAndSkipsWhatWillNotHappen() {
        addSession(days: -2, status: .completed)
        addSession(days: 1, status: .skipped)
        let next = addSession(days: 2)
        let last = addSession(days: 9)
        let summary = ClassSchedule.summary(programId: program.id, sessions: dm.sessionEvents, now: now)
        XCTAssertEqual(summary.next?.id, next.id)
        XCTAssertEqual(summary.upcoming, 2)
        XCTAssertEqual(summary.last, dm.sessionEvents.first { $0.id == last.id }?.startTime)
    }

    func testPhasesGoOldestFirstADatelessOneByItsSessions() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        let late = MicroCycle(programId: program.id, phaseNumber: 1, title: "Late", startDate: day(40), endDate: day(60))
        let early = MicroCycle(programId: program.id, phaseNumber: 6, title: "Early", startDate: day(-30), endDate: day(-10))
        let dateless = MicroCycle(programId: program.id, phaseNumber: 6, title: "By its session")
        let empty = MicroCycle(programId: program.id, phaseNumber: 2, title: "Nothing yet")
        let s = SessionEvent(microCycleId: dateless.id, programId: program.id, title: "x", date: day(5), startTime: day(5),
                             endTime: day(5).addingTimeInterval(3600), status: .scheduled, attendeeIds: [])
        let order = ClassSchedule.chronological([late, early, dateless, empty], sessions: [s]).map(\.title)
        XCTAssertEqual(order, ["Early", "By its session", "Late", "Nothing yet"])
    }

    func testTheLevelSuggestionPointsAtAGuideLevel() {
        XCTAssertEqual([1, 2, 3, 4, 5].map(AddProgramOnboardingView.suggestedTrack(level:)), ["C", "C", "B", "A", "A"])
    }

    // MARK: - Writers

    func testAddingWeeksPutsSessionsAfterTheLastOneOnTheClassDays() {
        addSession(days: 3)
        let before = mine.count
        let added = dm.extendSchedule(programId: program.id, weeks: 4, now: now)
        XCTAssertEqual(mine.count, before + added)
        XCTAssertTrue((7...8).contains(added), "four weeks of two days a week: \(added)")
        let lastBefore = cal.startOfDay(for: now.addingTimeInterval(3 * 86_400))
        let new = mine.filter { $0.seriesId != nil }
        XCTAssertEqual(new.count, added)
        XCTAssertEqual(Set(new.compactMap(\.seriesId)).count, 1, "one run, one series")
        XCTAssertTrue(new.allSatisfy { cal.startOfDay(for: $0.startTime) > lastBefore })
        XCTAssertTrue(new.allSatisfy { [4, 5].contains(cal.component(.weekday, from: $0.startTime)) })
        XCTAssertTrue(new.allSatisfy { $0.durationMinutes == 90 })
        // Again: it carries on from the new last session, no day twice.
        dm.extendSchedule(programId: program.id, weeks: 2, now: now)
        let days = mine.map { cal.startOfDay(for: $0.startTime) }
        XCTAssertEqual(days.count, Set(days).count)
    }

    func testAClassWithNoFixedDayIsNotExtended() {
        var p = program!
        p.recurringDays = []
        dm.updateProgram(p)
        XCTAssertEqual(dm.extendSchedule(programId: program.id, weeks: 4, now: now), 0)
    }

    /// The defect on Luther's class: the Guide's alignment kept the old
    /// phases' numbers and numbered its own after their count — 1, 3, 5, 6, 6,
    /// 7, 7.
    func testAfterTheGuideAlignsThePhasesAreNumberedOnceEachOldestFirst() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        // Three old phases numbered 1, 3, 5 — each with a session held in it.
        var old: [MicroCycle] = []
        for (i, number) in [1, 3, 5].enumerated() {
            let p = MicroCycle(programId: program.id, phaseNumber: number, title: "Old \(number)",
                               startDate: day(-90 + i * 30), endDate: day(-61 + i * 30))
            dm.addMicroCycle(p)
            old.append(p)
            addSession(days: Double(-80 + i * 30), status: .completed, phase: p.id)
        }
        // An upcoming phase with nothing held: the Guide replaces it.
        dm.addMicroCycle(MicroCycle(programId: program.id, phaseNumber: 6, title: "Not started", startDate: day(1), endDate: day(30)))
        for d in stride(from: 2.0, to: 60.0, by: 2.0) { addSession(days: d) }

        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, now: now)

        let phases = ClassSchedule.chronological(dm.microCycles.filter { $0.programId == program.id }, sessions: mine)
        XCTAssertEqual(phases.map(\.phaseNumber), Array(1...phases.count), "numbered once each, in order")
        XCTAssertEqual(Array(phases.prefix(3).map(\.title)), ["Old 1", "Old 3", "Old 5"], "what was held comes first")
        XCTAssertFalse(phases.contains { $0.title == "Not started" })
        XCTAssertEqual(phases.count, 3 + 4, "the three held phases and the Guide's four")
        XCTAssertEqual(dm.normalizePhaseNumbers(programId: program.id), 0, "nothing left to put right")
    }

    func testNormalizingRepairsNumbersThatWereLeftDoubled() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        for (number, start) in [(1, -60), (6, -30), (6, 0), (7, 30)] {
            dm.addMicroCycle(MicroCycle(programId: program.id, phaseNumber: number, title: "P\(start)",
                                        startDate: day(start), endDate: day(start + 20)))
        }
        XCTAssertGreaterThan(dm.normalizePhaseNumbers(programId: program.id), 0)
        let phases = dm.microCycles.filter { $0.programId == program.id }.sorted { $0.phaseNumber < $1.phaseNumber }
        XCTAssertEqual(phases.map(\.phaseNumber), [1, 2, 3, 4])
        XCTAssertEqual(phases.map(\.title), ["P-60", "P-30", "P0", "P30"])
    }

    // MARK: - Reordering phases (held sessions never move)

    func testReorderingLeavesHeldPhasesAndMovesOnlyUpcomingSessionsByWholeWeeks() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        let first = MicroCycle(programId: program.id, phaseNumber: 1, title: "Held", durationWeeks: 2,
                               startDate: day(-13), endDate: day(0))
        let second = MicroCycle(programId: program.id, phaseNumber: 2, title: "Two weeks", durationWeeks: 2,
                                startDate: day(1), endDate: day(14))
        let third = MicroCycle(programId: program.id, phaseNumber: 3, title: "Three weeks", durationWeeks: 3,
                               startDate: day(15), endDate: day(35))
        [first, second, third].forEach(dm.addMicroCycle)
        let held = addSession(days: -5, status: .completed, phase: first.id)
        let inSecond = addSession(days: 3, phase: second.id)
        let inThird = addSession(days: 17, phase: third.id)
        let before = Dictionary(uniqueKeysWithValues: mine.map { ($0.id, $0.startTime) })

        // The coach drags the last phase to the very top.
        dm.reorderPhases(in: program.id, oldIndices: IndexSet(integer: 2), newOffset: 0, now: now)

        let phases = dm.microCycles.filter { $0.programId == program.id }.sorted { $0.phaseNumber < $1.phaseNumber }
        XCTAssertEqual(phases.map(\.title), ["Held", "Three weeks", "Two weeks"], "the held phase stays first")
        XCTAssertEqual(phases[0].startDate, first.startDate)
        XCTAssertEqual(phases[0].endDate, first.endDate)
        let after = Dictionary(uniqueKeysWithValues: mine.map { ($0.id, $0.startTime) })
        XCTAssertEqual(after[held.id], before[held.id], "a session already held never moves")
        XCTAssertEqual(after[inThird.id]!.timeIntervalSince(before[inThird.id]!), -14 * 86_400, accuracy: 3700, "two weeks earlier")
        XCTAssertEqual(after[inSecond.id]!.timeIntervalSince(before[inSecond.id]!), 21 * 86_400, accuracy: 3700, "three weeks later")
        XCTAssertEqual(cal.component(.weekday, from: after[inThird.id]!), cal.component(.weekday, from: before[inThird.id]!),
                       "same weekday")
        XCTAssertEqual(cal.startOfDay(for: phases[1].startDate!), day(1), "chained from the day after the held phase")
        XCTAssertEqual(cal.startOfDay(for: phases[2].startDate!), day(22))
    }

    /// A weekly class with no phases is told when its calendar is about to
    /// run out; one with an end date is meant to end.
    func testAClassWithoutPhasesIsRemindedWhenItsCalendarRunsOut() {
        addSession(days: 3)
        addSession(days: 10)
        let key = "scheduleEnds:\(program.id)"
        XCTAssertTrue(AttentionEngine.items(dataManager: dm, now: now).contains { $0.key.hasPrefix(key) })
        // Plenty of calendar left: nothing.
        addSession(days: 40)
        XCTAssertFalse(AttentionEngine.items(dataManager: dm, now: now).contains { $0.key.hasPrefix(key) })
    }

    func testAClassWithAnEndDateIsNotReminded() {
        var p = program!
        p.endDate = now.addingTimeInterval(10 * 86_400)
        dm.updateProgram(p)
        addSession(days: 10)
        XCTAssertFalse(AttentionEngine.items(dataManager: dm, now: now).contains { $0.key.hasPrefix("scheduleEnds:") })
    }

    /// Generate sessions fills what is ahead; it never invents a past class.
    func testGenerateSessionsCreatesNothingInThePast() {
        let day = { (n: Int) in self.cal.date(byAdding: .day, value: n, to: self.cal.startOfDay(for: self.now))! }
        dm.addMicroCycle(MicroCycle(programId: program.id, phaseNumber: 1, title: "Straddles today", durationWeeks: 4,
                                    startDate: day(-14), endDate: day(13)))
        let created = dm.materializeMissingSessions(forProgramId: program.id)
        XCTAssertGreaterThan(created, 0)
        XCTAssertTrue(mine.allSatisfy { $0.startTime > now }, "nothing before now")
        XCTAssertLessThanOrEqual(created, 4, "only the two weeks ahead")
    }

    /// A class on the Guide that adds weeks: the new sessions are filled and
    /// sit in the Guide's phases, and the pathway's need goes down.
    func testAddingWeeksToAGuideClassFillsThemAndFilesThemInItsPhases() {
        for d in [2.0, 4.0, 6.0] { addSession(days: d) }
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, now: now)
        let neededBefore = dm.guideSessionsNeeded(programId: program.id, now: now)
        XCTAssertEqual(neededBefore, 4 * 20 - 3)

        let added = dm.extendSchedule(programId: program.id, sessions: 10, now: now)
        XCTAssertEqual(added, 10)
        XCTAssertEqual(dm.guideSessionsNeeded(programId: program.id, now: now), neededBefore - 10)
        let upcoming = mine.filter { GuidePhaseAlignment.isUpcoming($0, now: now) }.sorted { $0.startTime < $1.startTime }
        XCTAssertEqual(upcoming.count, 13)
        XCTAssertEqual(upcoming.compactMap { $0.curriculum.guide?.session }, Array(1...13), "filled in order")
        let guidePhase1 = dm.programs.first { $0.id == program.id }?.skillTargets?.guide?.guidePhaseIds[1]
        XCTAssertNotNil(guidePhase1)
        XCTAssertTrue(upcoming.allSatisfy { $0.microCycleId == guidePhase1 }, "all thirteen sit in the Guide's phase 1")
    }
}
