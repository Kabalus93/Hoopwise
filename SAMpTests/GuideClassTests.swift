import XCTest
import PDFKit
import SwiftUI
@testable import Hoopwise

/// A class following the Guide: what is stored (in existing JSON), which
/// sessions a phase fills, that a coach's change stays, that a raised series
/// level reaches the untouched sessions, and the two printed sheets.
@MainActor
final class GuideClassTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var program: Program!
    private let now = Date()

    override func setUp() async throws {
        try await super.setUp()
        dm = SwiftDataManager.inMemoryForTesting()
        program = Program(name: "U10 Saturday", ageGroup: .u10)
        dm.addProgram(program)
    }

    override func tearDown() async throws {
        dm = nil; program = nil
        try await super.tearDown()
    }

    @discardableResult
    private func addSession(days: Double, status: SessionEventStatus = .scheduled) -> SessionEvent {
        let start = now.addingTimeInterval(days * 86_400)
        let s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(5400), status: status, attendeeIds: [])
        dm.addSessionEvent(s)
        return s
    }

    private func fresh(_ s: SessionEvent) -> SessionEvent { dm.sessionEvents.first { $0.id == s.id }! }

    func testStoredInExistingJSONAndOlderDataStillReads() throws {
        var targets = ProgramSkillTargets()
        targets.guide = GuideClass(age: "U10", track: "C", phase: 2, seriesLevel: ["ballHandling.1": 3])
        let back = try JSONDecoder().decode(ProgramSkillTargets.self, from: JSONEncoder().encode(targets))
        XCTAssertEqual(back.guide, targets.guide)
        let plain = try JSONEncoder().encode(ProgramSkillTargets())
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("guide"), "no guide, no key")

        var c = SessionCurriculum()
        c.guide = GuideSessionRef(pathway: "U10-C", phase: 1, session: 4, warmupKeys: ["a"])
        let cBack = try JSONDecoder().decode(SessionCurriculum.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(cBack.guide, c.guide)
        XCTAssertEqual(cBack.guide?.age, "U10")
        XCTAssertEqual(cBack.guide?.track, "C")
    }

    func testFollowingFillsUpcomingSessionsInOrderAndSkipsWhatWillNotHappen() throws {
        addSession(days: -3)                                  // already over
        let skipped = addSession(days: 1, status: .skipped)
        let first = addSession(days: 2)
        let second = addSession(days: 5)
        let result = dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        XCTAssertEqual(result.filled, 2)
        XCTAssertEqual(result.emptyPlaces, 0, "U10 C phase 1 is filled in the library")
        XCTAssertEqual(result.missingSessions, 18)
        XCTAssertNil(fresh(skipped).curriculum.guide)
        XCTAssertEqual(fresh(first).curriculum.guide?.session, 1)
        XCTAssertEqual(fresh(second).curriculum.guide?.session, 2)
        let c = fresh(first).curriculum
        XCTAssertEqual(c.skillDrillIds, ["U8|routine|Ball familiarity: toss, around the body, roll", "U8|smallGames|Box ball"]
            .map(ActivityLibrary.drillId(forKey:)))
        XCTAssertEqual(c.gameDrillIds, [ActivityLibrary.drillId(forKey: "U8|game|King ball")])
        XCTAssertEqual([c.warmupMinutes, c.skillsMinutes, c.gameMinutes], [30, 30, 30])
        XCTAssertTrue(GuideCurriculum.isUntouched(c))
        XCTAssertEqual(dm.programs.first { $0.id == program.id }?.skillTargets?.guide?.pathwayKey, "U10-C")
    }

    func testACoachsChangeStaysAndARaisedLevelReachesTheRest() throws {
        let a = addSession(days: 1), b = addSession(days: 2)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        // The coach adds a drill to session 2.
        var changed = fresh(b)
        changed.curriculum.warmupDrillIds.append(UUID())
        dm.updateSessionEvent(changed)
        XCTAssertFalse(GuideCurriculum.isUntouched(fresh(b).curriculum))

        dm.moveGuideSeries(programId: program.id, rung: GuideRung("ballHandling.1")!, by: 1, levels: 7)
        XCTAssertEqual(dm.programs.first { $0.id == program.id }?.skillTargets?.guide?.seriesLevel["ballHandling.2"], 2,
                       "a slot's stages move together")
        XCTAssertEqual(fresh(a).curriculum.warmupDrillIds.first,
                       ActivityLibrary.drillId(forKey: "U8|routine|Holding the ball and triple threat"), "level 2 now")
        XCTAssertEqual(fresh(b).curriculum, changed.curriculum, "the coach's session is left as it is")
    }

    func testAPlannedSessionIsKeptUnlessReplaced() throws {
        var s = addSession(days: 1)
        s.curriculum.warmupDrillIds = [UUID()]
        dm.updateSessionEvent(s)
        let kept = dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        XCTAssertEqual(kept.keptPlanned, 1)
        XCTAssertNil(fresh(s).curriculum.guide)
        let replaced = dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: true)
        XCTAssertEqual(replaced.filled, 1)
        XCTAssertEqual(fresh(s).curriculum.guide?.session, 1)
    }

    func testHeldSessionsCountAndTheNextFillStartsAfterThem() throws {
        let done = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        var held = fresh(done)
        held.status = .completed
        dm.updateSessionEvent(held)
        let next = addSession(days: 3)
        dm.fillGuideSessions(programId: program.id)
        XCTAssertEqual(fresh(next).curriculum.guide?.session, 2)
        XCTAssertEqual(GuideCurriculum.heldCount(sessions: dm.sessionEvents, programId: program.id, pathway: "U10-C", phase: 1), 1)
    }

    func testTheRuleAGameIsPlayedWithIsWrittenOnce() throws {
        let s = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 4, replacePlanned: false)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 4, replacePlanned: true)
        XCTAssertEqual(fresh(s).curriculum.rules.filter { $0.text == "Shoot only after three passes" }.count, 1)
    }

    func testBothSheetsRenderAsA4PDFs() throws {
        let s = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        let stored = dm.programs.first { $0.id == program.id }!
        let guide = try XCTUnwrap(stored.skillTargets?.guide)
        let phaseFacts = try XCTUnwrap(GuidePhaseSheetFacts.make(program: stored, guide: guide))
        XCTAssertEqual(phaseFacts.rows.filter { $0.kind.en == "New target" }.count, 4)
        XCTAssertEqual(phaseFacts.checks.count, 4)
        XCTAssertNotNil(phaseFacts.checks.first?.zh)
        let phasePDF = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(GuideSheetRenderer.phasePages(phaseFacts))))
        XCTAssertEqual(phasePDF.pageCount, 1)
        XCTAssertEqual(phasePDF.page(at: 0)?.bounds(for: .mediaBox).size, CGSize(width: 595, height: 842))
        XCTAssertTrue(phasePDF.string?.contains("Box ball") == true, "text stays text")

        let session = fresh(s)
        let ref = try XCTUnwrap(session.curriculum.guide)
        let pathway = try XCTUnwrap(Guide.shared.pathway(age: ref.age, track: ref.track))
        let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: ref.phase, session: ref.session,
                                                library: ActivityLibrary.shared.items))
        let facts = GuideSessionSheetFacts.make(session: session, plan: plan, pathway: pathway)
        XCTAssertEqual(facts.pages.count, 3, "ball familiarity (routine and target), box ball, king ball: one page each")
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(GuideSheetRenderer.sessionPages(facts))))
        XCTAssertEqual(pdf.pageCount, 1 + facts.pages.count)
        XCTAssertTrue(pdf.page(at: 0)?.string?.contains("Dose") == true)

        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_GUIDE"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("guide-sheets", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try GuideSheetRenderer.pdf(GuideSheetRenderer.phasePages(phaseFacts)).write(to: dir.appendingPathComponent("phase.pdf"))
            try GuideSheetRenderer.pdf(GuideSheetRenderer.sessionPages(facts)).write(to: dir.appendingPathComponent("session.pdf"))
            print("GUIDE SHEETS:", dir.path)
        }
    }

    func testTheCardsDrawWithAFilledSession() throws {
        let s = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        dm.setGuideChecks(sessionId: s.id, on: true)
        let session = fresh(s)
        let card = GuideSessionCard(session: session, canEdit: true)
            .environmentObject(dm).frame(width: 420).padding().background(Color(white: 0.95))
        let r1 = ImageRenderer(content: card); r1.scale = 2
        let image = try XCTUnwrap(r1.uiImage, "the session card draws")
        XCTAssertGreaterThan(image.size.height, 300)
        var bound = dm.programs.first { $0.id == program.id }!
        let programCard = GuideProgramCard(program: Binding(get: { bound }, set: { bound = $0 }))
            .environmentObject(dm).frame(width: 420).padding().background(Color(white: 0.95))
        let r2 = ImageRenderer(content: programCard); r2.scale = 2
        let image2 = try XCTUnwrap(r2.uiImage, "the program card draws")
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_GUIDE"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("guide-sheets", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try image.pngData()?.write(to: dir.appendingPathComponent("session-card.png"))
            try image2.pngData()?.write(to: dir.appendingPathComponent("program-card.png"))
            print("GUIDE CARDS:", dir.path)
        }
    }

    // MARK: Phase checks (phase 4)

    func testTheCheckDrillsAreTrackedAndHaveNoPassMark() throws {
        XCTAssertEqual(GuideCheck.allCases.count, 4, "rebounding is a coach rating, not a drill")
        for check in GuideCheck.allCases {
            let d = check.drillItem
            XCTAssertEqual(d.guideCheck, check)
            XCTAssertEqual(d.tracking, check.tracking, "the definition rides the drill's track: tag")
            XCTAssertTrue(d.description.contains("Hoopsidian original"))
            XCTAssertTrue(d.description.contains("No pass mark"))
            XCTAssertFalse(check.description(chinese: true).isEmpty)
        }
        XCTAssertEqual(GuideCheck.ballHandling.tracking.measure, .timeToFinish)
        XCTAssertEqual(GuideCheck.ballHandling.tracking.spots.count, 2, "once with each hand")
        XCTAssertEqual(GuideCheck.passing.tracking.measure, .inTime)
        XCTAssertEqual(GuideCheck.passing.tracking.amount, 20)
        XCTAssertEqual(GuideCheck.shooting.tracking.amount, 10)
        XCTAssertTrue(GuideCheck.passing.drillItem.description.contains("20 seconds is from"), "the borrowed part is credited")
    }

    func testTheExitTestPutsTheChecksFirstInSkills() throws {
        let pathway = try XCTUnwrap(Guide.shared.pathway(age: "U10", track: "C"))
        let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: 4, session: 20, library: ActivityLibrary.shared.items))
        XCTAssertTrue(plan.exitTest)
        XCTAssertEqual(plan.checks.map(\.id), ["ballHandling.3", "footwork.3", "passing.3", "shooting.3"])
        let c = GuideCurriculum.applying(plan, pathway: pathway, to: SessionCurriculum())
        XCTAssertEqual(Array(c.skillDrillIds.prefix(4)), GuideCheck.allCases.map(\.drillId))
        XCTAssertEqual(c.guide?.checkAreas, GuideCheck.allCases.map(\.rawValue))
        XCTAssertTrue(GuideCurriculum.isUntouched(c))
        let ordinary = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: 4, session: 3, library: ActivityLibrary.shared.items))
        XCTAssertTrue(ordinary.checks.isEmpty)
    }

    func testTheCoachPutsChecksInAndTheyStayThroughARefill() throws {
        let s = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        dm.setGuideChecks(sessionId: s.id, on: true)
        var c = fresh(s).curriculum
        XCTAssertEqual(c.guide?.checkAreas, ["ballHandling", "footwork", "passing", "shooting"])
        XCTAssertEqual(Array(c.skillDrillIds.prefix(4)), GuideCheck.allCases.map(\.drillId))
        XCTAssertTrue(GuideCurriculum.isUntouched(c), "checks the coach put in are the Guide's own")
        dm.setGuideChecks(sessionId: s.id, on: true)
        XCTAssertEqual(fresh(s).curriculum.skillDrillIds.filter { id in GuideCheck.allCases.contains { $0.drillId == id } }.count, 4,
                       "never doubled")

        dm.moveGuideSeries(programId: program.id, rung: GuideRung("ballHandling.1")!, by: 1, levels: 7)
        c = fresh(s).curriculum
        XCTAssertEqual(c.guide?.checkAreas?.count, 4, "a refill keeps them")
        XCTAssertEqual(Array(c.skillDrillIds.prefix(4)), GuideCheck.allCases.map(\.drillId))

        let pathway = try XCTUnwrap(Guide.shared.pathway(age: "U10", track: "C"))
        let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: 1, session: 1, library: ActivityLibrary.shared.items))
        let facts = GuideSessionSheetFacts.make(session: fresh(s), plan: plan, pathway: pathway)
        XCTAssertEqual(facts.blocks.first?.title.en, "Phase checks")
        XCTAssertEqual(facts.blocks.first?.activities.first?.name.en, "Ball handling and dribbling 1–2")
        XCTAssertNotNil(PDFDocument(data: GuideSheetRenderer.pdf(GuideSheetRenderer.sessionPages(facts))))

        dm.setGuideChecks(sessionId: s.id, on: false)
        c = fresh(s).curriculum
        XCTAssertNil(c.guide?.checkAreas)
        XCTAssertFalse(c.skillDrillIds.contains { id in GuideCheck.allCases.contains { $0.drillId == id } })
    }

    /// The same definition gives the same tag every time, so a sync never
    /// rewrites (and re-uploads) the built-in check drills.
    func testTheCheckDrillsTagsAreStable() throws {
        for check in GuideCheck.allCases {
            let first = check.drillItem.tags
            for _ in 0..<10 { XCTAssertEqual(check.drillItem.tags, first, "\(check)") }
        }
    }

    func testTheChecksAreSeeded() throws {
        dm.syncActivityLibrary()
        for check in GuideCheck.allCases {
            XCTAssertNotNil(dm.drills.first { $0.id == check.drillId }, "\(check) seeded")
        }
    }

    // MARK: Tests follow the calendar (2 Dec 2026)

    /// Weekly classes from day 2: day 72 is the first at least 10 weeks after
    /// the class started following the Guide (today).
    private func weekly(_ count: Int) -> [SessionEvent] { (0..<count).map { addSession(days: 2 + 7 * Double($0)) } }

    private func tested(_ s: SessionEvent) -> Bool { !(fresh(s).curriculum.guide?.checkAreas ?? []).isEmpty }

    func testTheClassIsTestedEveryTenWeeksWhereverItIsInItsPhase() throws {
        let sessions = weekly(13)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        let due = sessions[10]                              // day 72
        XCTAssertTrue(tested(due))
        XCTAssertEqual(fresh(due).curriculum.guide?.calendarTest, true)
        XCTAssertEqual(sessions.filter(tested).map(\.id), [due.id], "only the test week")
        XCTAssertTrue(GuideCurriculum.isUntouched(fresh(due).curriculum))

        // The coach takes the checks out: a refill leaves them out, and the
        // test falls to the next class.
        dm.setGuideChecks(sessionId: due.id, on: false)
        dm.fillGuideSessions(programId: program.id)
        XCTAssertFalse(tested(due))
        XCTAssertEqual(fresh(due).curriculum.guide?.calendarTest, false)
        XCTAssertTrue(tested(sessions[11]), "the test moves to the next class")
    }

    func testChecksTheCoachPutsInRestartTheClock() throws {
        let sessions = weekly(13)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        dm.setGuideChecks(sessionId: sessions[4].id, on: true)      // day 30
        dm.fillGuideSessions(programId: program.id)
        XCTAssertTrue(tested(sessions[4]))
        XCTAssertNil(fresh(sessions[4]).curriculum.guide?.calendarTest, "the coach's own")
        XCTAssertEqual(sessions.filter(tested).map(\.id), [sessions[4].id], "next due day 100, past these classes")
    }

    // MARK: The class's phases follow the Guide (2 Dec 2026)

    private func addPhase(_ n: Int, from: Double, to: Double, title: String) -> MicroCycle {
        let p = MicroCycle(programId: program.id, phaseNumber: n, title: title,
                           startDate: now.addingTimeInterval(from * 86_400), endDate: now.addingTimeInterval(to * 86_400))
        dm.addMicroCycle(p)
        return p
    }

    func testFollowingRealignsThePhasesAndLosesNothingHeld() throws {
        let p1 = addPhase(1, from: -60, to: -31, title: "Old one")
        let p2 = addPhase(2, from: -30, to: 10, title: "Old two")
        let p3 = addPhase(3, from: 11, to: 60, title: "Old three")
        let heldA = addSession(days: -40, status: .completed)
        let heldB = addSession(days: -5, status: .completed)
        var withNotes = fresh(heldB); withNotes.notes = "Great class"; dm.updateSessionEvent(withNotes)
        let upcoming = (0..<25).map { addSession(days: 2 + 3 * Double($0)) }
        let before = dm.sessionEvents.filter { $0.programId == program.id }.count

        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 2, replacePlanned: false)

        let phases = dm.microCycles.filter { $0.programId == program.id }.sorted { $0.phaseNumber < $1.phaseNumber }
        XCTAssertEqual(dm.sessionEvents.filter { $0.programId == program.id }.count, before, "no session deleted")
        XCTAssertEqual(fresh(heldB).notes, "Great class")
        XCTAssertTrue(phases.contains { $0.id == p1.id && $0.title == "Old one" }, "a held phase stays")
        let two = try XCTUnwrap(phases.first { $0.id == p2.id }, "the phase in progress stays")
        XCTAssertEqual(Calendar.current.startOfDay(for: two.endDate!), Calendar.current.startOfDay(for: heldB.startTime),
                       "and ends on its last held session")
        XCTAssertFalse(phases.contains { $0.id == p3.id }, "an upcoming phase with nothing held is replaced")
        XCTAssertEqual(phases.count, 2 + 3, "two kept + Guide phases 2, 3 and 4")
        let guide = try XCTUnwrap(dm.programs.first { $0.id == program.id }?.skillTargets?.guide)
        XCTAssertEqual(Set(guide.guidePhaseIds.keys), [2, 3, 4])
        // Sessions 1–20 of Guide phase 2, then 1–5 of phase 3.
        XCTAssertEqual(fresh(upcoming[0]).curriculum.guide?.phase, 2)
        XCTAssertEqual(fresh(upcoming[19]).curriculum.guide?.session, 20)
        XCTAssertEqual(fresh(upcoming[20]).curriculum.guide?.phase, 3)
        XCTAssertEqual(fresh(upcoming[20]).curriculum.guide?.session, 1)
        XCTAssertEqual(fresh(upcoming[0]).microCycleId, guide.guidePhaseIds[2])
        XCTAssertEqual(fresh(upcoming[22]).microCycleId, guide.guidePhaseIds[3])
        XCTAssertEqual(fresh(heldA).microCycleId ?? p1.id, p1.id, "held sessions keep their phase")

        // Aligning again changes nothing structural: no duplicate phases.
        dm.alignGuidePhases(programId: program.id)
        XCTAssertEqual(dm.microCycles.filter { $0.programId == program.id }.count, phases.count)
    }

    func testTheRatingsAddUpToTheGroupsStanding() throws {
        let kids = (0..<3).map { _ in UUID() }
        let s = addSession(days: -2, status: .completed)
        let r = GuideRung("teamOffence.1")!
        dm.setGuideRatings(sessionId: s.id, ratings: [
            GuideRating(athleteId: kids[0], rung: r.id, value: .mostOfTheTime),
            GuideRating(athleteId: kids[1], rung: r.id, value: .mostOfTheTime),
        ])
        var st = try XCTUnwrap(GuideRatings.standing(rungs: [r], athletes: kids, programId: program.id, sessions: dm.sessionEvents).first)
        XCTAssertEqual([st.mostOfTheTime, st.unrated], [2, 1])
        XCTAssertTrue(st.ready, "two thirds of the group, rated, at most of the time")
        dm.setGuideRatings(sessionId: s.id, ratings: [GuideRating(athleteId: kids[0], rung: r.id, value: .sometimes)])
        st = try XCTUnwrap(GuideRatings.standing(rungs: [r], athletes: kids, programId: program.id, sessions: dm.sessionEvents).first)
        XCTAssertFalse(st.ready)
    }

    // MARK: The coach's rating (2 Dec 2026)

    func testTheRatingCoversTheTeamRungAndRebounding() throws {
        let path = try XCTUnwrap(Guide.shared.pathway(age: "U10", track: "C"))
        XCTAssertEqual(GuideRatings.rungs(for: path.phases[0], age: "U10").map(\.id), ["teamOffence.1"])
        XCTAssertEqual(GuideRatings.rungs(for: path.phases[1], age: "U10").map(\.id), ["teamDefence.2", "rebounding.2"],
                       "one slot rated once at its higher stage; rebounding at the highest stage the phase works on")
        XCTAssertEqual(GuideRatings.rungs(for: path.phases[3], age: "U10").map(\.id), ["teamDefence.3", "rebounding.3"])
        XCTAssertEqual(GuideRatingValue.allCases.map { $0.title(chinese: false) }, ["Not yet", "Sometimes", "Most of the time"])
    }

    func testRatingsAreStoredOnlyWhenGivenAndSetOrClear() throws {
        let kid = UUID()
        var r = GuideRatings.setting(.sometimes, athlete: kid, rung: "teamOffence.1", in: [])
        r = GuideRatings.setting(.mostOfTheTime, athlete: kid, rung: "teamOffence.1", in: r)
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(GuideRatings.value(r, athlete: kid, rung: "teamOffence.1"), .mostOfTheTime)
        XCTAssertTrue(GuideRatings.setting(nil, athlete: kid, rung: "teamOffence.1", in: r).isEmpty)

        let plain = try JSONEncoder().encode(SessionCurriculum())
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("guideRatings"), "no ratings, no key")
        var c = SessionCurriculum(); c.guideRatings = r
        XCTAssertEqual(try JSONDecoder().decode(SessionCurriculum.self, from: JSONEncoder().encode(c)).guideRatings, r)
    }

    func testRatingsSurviveAStaleSaveAndARefill() throws {
        let s = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false)
        let stale = fresh(s)                         // a page's copy, before the rating
        let kid = UUID()
        let ratings = [GuideRating(athleteId: kid, rung: "teamOffence.1", value: .sometimes)]
        dm.setGuideRatings(sessionId: s.id, ratings: ratings)
        XCTAssertEqual(fresh(s).curriculum.guideRatings, ratings)

        var copy = stale; copy.notes = "edited elsewhere"
        dm.updateSessionEvent(copy)
        XCTAssertEqual(fresh(s).curriculum.guideRatings, ratings, "a whole-session save keeps the stored ratings")

        dm.fillGuideSessions(programId: program.id, replacePlanned: true)
        XCTAssertEqual(fresh(s).curriculum.guideRatings, ratings, "a refill keeps them")
        XCTAssertTrue(GuideCurriculum.isUntouched(fresh(s).curriculum), "rating is not changing the plan")
    }

    func testTheProfileReadsTheLatestWordPerRungAndLeavesSkippedClassesOut() throws {
        let kid = UUID()
        let older = addSession(days: -10)
        let newer = addSession(days: -3)
        let skipped = addSession(days: -1, status: .skipped)
        dm.setGuideRatings(sessionId: older.id, ratings: [GuideRating(athleteId: kid, rung: "teamOffence.1", value: .notYet)])
        dm.setGuideRatings(sessionId: newer.id, ratings: [GuideRating(athleteId: kid, rung: "teamOffence.1", value: .sometimes),
                                                          GuideRating(athleteId: kid, rung: "rebounding.2", value: .mostOfTheTime)])
        dm.setGuideRatings(sessionId: skipped.id, ratings: [GuideRating(athleteId: kid, rung: "teamOffence.1", value: .mostOfTheTime)])
        let rows = GuideRatings.latest(of: kid, sessions: dm.sessionEvents)
        XCTAssertEqual(rows.map(\.rung.id), ["rebounding.2", "teamOffence.1"], "ladder order")
        let offence = try XCTUnwrap(rows.first { $0.rung.id == "teamOffence.1" })
        XCTAssertEqual(offence.entries.map(\.value), [.sometimes, .notYet], "newest first, skipped class left out")
    }

    func testTheRatingSummaryAndSheetDraw() throws {
        let kids = (0..<3).map { Student(name: "Kid \($0)") }
        kids.forEach { dm.addStudent($0) }
        let start = now.addingTimeInterval(86_400)
        let s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(5400), status: .scheduled, attendeeIds: kids.map(\.id))
        dm.addSessionEvent(s)
        dm.followGuide(programId: program.id, age: "U10", track: "C", phase: 2, replacePlanned: false)
        dm.setGuideRatings(sessionId: s.id, ratings: [GuideRating(athleteId: kids[0].id, rung: "teamDefence.2", value: .sometimes)])
        let card = GuideSessionCard(session: fresh(s), canEdit: true)
            .environmentObject(dm).frame(width: 420).padding().background(Color(white: 0.95))
        let r1 = ImageRenderer(content: card); r1.scale = 2
        XCTAssertNotNil(r1.uiImage)
        let path = try XCTUnwrap(Guide.shared.pathway(age: "U10", track: "C"))
        let sheet = GuideRatingSheet(sessionId: s.id, pathway: path, phase: 2)
            .environmentObject(dm).frame(width: 420, height: 900)
        let r2 = ImageRenderer(content: sheet); r2.scale = 2
        XCTAssertNotNil(r2.uiImage)
        let profile = GuideRatingsProfileSection(studentId: kids[0].id)
            .environmentObject(dm).frame(width: 420).padding()
        let r3 = ImageRenderer(content: profile); r3.scale = 2
        let image3 = try XCTUnwrap(r3.uiImage)
        XCTAssertGreaterThan(image3.size.height, 100, "the profile section shows once there is a rating")
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_GUIDE"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("guide-sheets", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try r1.uiImage?.pngData()?.write(to: dir.appendingPathComponent("rating-card.png"))
            try image3.pngData()?.write(to: dir.appendingPathComponent("rating-profile.png"))
            print("GUIDE CARDS:", dir.path)
        }
    }
}
