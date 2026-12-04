import XCTest
@testable import Hoopwise

/// What each kind of session does (4 Dec 2026, Luther: "their differences
/// should be in their functions").
@MainActor
final class SessionTypeTests: XCTestCase {

    private let lib = ActivityLibrary.shared
    private lazy var drills = lib.plannable.map { ActivityLibrary.drill(for: $0) }
        + ShootingDrill.allCases.map(\.drillItem)
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let random: () -> Double = { var x = 0.137; return { x = (x * 9301 + 0.49297).truncatingRemainder(dividingBy: 1); return x } }()

    private func plan(_ type: SessionType, curriculum: SessionCurriculum? = nil) -> (SessionCurriculum, DrillPlanGenerator.PlanRationale) {
        let program = Program(name: "U10", ageGroup: .u10)
        var s = SessionEvent(programId: program.id, sessionType: type, title: "Class", date: t0, startTime: t0,
                             endTime: t0.addingTimeInterval(5400), status: .scheduled, attendeeIds: [])
        s.curriculum = curriculum ?? SessionCurriculum(warmupMinutes: 30, skillsMinutes: 40, gameMinutes: 20)
        let ctx = DrillPlanGenerator.Context(session: s, program: program, phase: nil, enrolledStudents: [], players: [],
                                             allDrills: drills, programHistory: [])
        return DrillPlanGenerator.generatePlan(in: ctx, random: random)
    }

    private func minutes(_ ids: [UUID]) -> Int {
        ids.reduce(0) { sum, id in sum + (drills.first { $0.id == id }?.durationMinutes ?? 0) }
    }

    func testTrainingHasWarmupAndSkills() {
        let (c, _) = plan(.training)
        XCTAssertFalse(c.warmupDrillIds.isEmpty)
        XCTAssertFalse(c.skillDrillIds.isEmpty)
    }

    func testAScrimmageIsAWarmupThenTheGames() {
        let (c, r) = plan(.scrimmage)
        XCTAssertFalse(c.warmupDrillIds.isEmpty)
        XCTAssertTrue(c.skillDrillIds.isEmpty, "no skills block")
        XCTAssertLessThanOrEqual(minutes(c.warmupDrillIds), 20)
        XCTAssertTrue(r.notes.first?.contains("scrimmage") ?? false)
        XCTAssertEqual(FlightySessionPageView.openingTab(.scrimmage), 2, "opens on the games")
    }

    func testRecoveryIsLightWorkOnly() {
        let (c, _) = plan(.recovery)
        XCTAssertTrue(c.skillDrillIds.isEmpty)
        XCTAssertFalse(c.warmupDrillIds.isEmpty)
        for id in c.warmupDrillIds {
            let activity = drills.first { $0.id == id }?.libraryActivity
            XCTAssertEqual(activity?.block, ActivityBlock.routine)
            XCTAssertTrue(activity.map { TypeShape.recoveryTypes.contains($0.type) } ?? false)
        }
        XCTAssertFalse(SessionType.recovery.hasGames)
    }

    func testGamePrepLeansToReadingTheGame() {
        let (_, r) = plan(.gamePrep)
        XCTAssertTrue(r.notes.first?.contains("game prep") ?? false)
    }

    func testAnAssessmentKeepsOnlyItsTestsInSkills() {
        let ordinary = drills.first { $0.libraryActivity?.block == .compete }!.id
        let test = ShootingDrill.freeThrows.drillId
        var cur = SessionCurriculum(warmupMinutes: 30, skillsMinutes: 40, gameMinutes: 20)
        cur.skillDrillIds = [ordinary, test]
        let (c, _) = plan(.assessment, curriculum: cur)
        XCTAssertEqual(c.skillDrillIds, [test])
        XCTAssertLessThanOrEqual(minutes(c.warmupDrillIds), 15)
    }

    func testARecoverySessionIsNotAStepOfItsPhase() {
        let program = Program(name: "U10", ageGroup: .u10)
        let phase = MicroCycle(programId: program.id, phaseNumber: 1, title: "Base")
        func s(_ day: Double, _ type: SessionType) -> SessionEvent {
            let start = t0.addingTimeInterval(day * 86_400)
            var e = SessionEvent(programId: program.id, sessionType: type, title: "", date: start, startTime: start,
                                 endTime: start.addingTimeInterval(3600), status: .scheduled, attendeeIds: [])
            e.microCycleId = phase.id
            return e
        }
        let all = [s(0, .training), s(1, .recovery), s(2, .assessment)]
        let names = all.map { SessionNaming.name(for: $0, programs: [program], phases: [phase], allSessions: all, style: .planFirst) }
        XCTAssertEqual(names[1], "Base · Recovery")
        XCTAssertEqual(names[2], "Base · Session 2 of 2", "the recovery session does not take a number")
    }

    func testGamePrepRoundTripsInThePlan() throws {
        var cur = SessionCurriculum()
        cur.prep = GamePrep(opponent: "Tigers", keys: ["Box out"], notes: "Fast break")
        let back = try JSONDecoder().decode(SessionCurriculum.self, from: JSONEncoder().encode(cur))
        XCTAssertEqual(back.prep, cur.prep)
        let empty = try JSONDecoder().decode(SessionCurriculum.self, from: JSONEncoder().encode(SessionCurriculum()))
        XCTAssertNil(empty.prep)
    }
}
