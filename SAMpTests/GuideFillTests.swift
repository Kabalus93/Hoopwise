import XCTest
@testable import Hoopwise

/// GuideFill: a class's place in its pathway → the three blocks, from the
/// bundled Guide and library (U10 C phase 1 is filled by library batch 16).
final class GuideFillTests: XCTestCase {
    private let library = ActivityLibrary.shared.items
    private var c: Guide.Pathway { Guide.shared.pathway(age: "U10", track: "C")! }

    private func plan(phase: Int = 1, session: Int, state: GuideFill.ClassState = .init()) throws -> GuideFill.Plan {
        try XCTUnwrap(GuideFill.plan(pathway: c, phase: phase, session: session, state: state, library: library))
    }

    func testU10CPhase1RotatesItsFourTargetsWithNothingEmpty() throws {
        let expected = [
            ("U8|routine|Ball familiarity: toss, around the body, roll", "U8|smallGames|Box ball"),
            ("U8|routine|Near miss", "U8|smallGames|Stop tag"),
            ("U8|routine|Catch your own dribble", "U8|routine|Feeding"),
            ("U8|routine|Shooting form without a ball (B.E.E.F.)", "U8|routine|Shooting course"),
        ]
        for session in 1...8 {
            let p = try plan(session: session)
            XCTAssertEqual(p.emptyCount, 0, "session \(session)")
            XCTAssertEqual(p.blocks.map(\.minutes), [30, 30, 30])
            let target = p.blocks[1].activities
            let (tech, game) = expected[(session - 1) % 4]
            XCTAssertEqual(target.map(\.key), [tech, game], "session \(session)")
            XCTAssertEqual(target.map(\.role), ["technical", "game"])
        }
    }

    func testBlocksOneAndThree() throws {
        let p = try plan(session: 1)
        let routine = p.blocks[0].activities
        XCTAssertEqual(routine.count, 2, "one series for ball handling 1–2, then the coach's small game")
        XCTAssertEqual(routine[0].key, "U8|routine|Ball familiarity: toss, around the body, roll")
        XCTAssertEqual(routine[0].seriesLevel, 1)
        XCTAssertEqual(routine[0].seriesLevels, 7)
        XCTAssertEqual(routine[1].content, .coachChoice)
        XCTAssertEqual(p.blocks[2].activities.map(\.key), ["U8|game|King ball"])
        XCTAssertEqual(p.blocks[2].teachingPoints, [GuideRung("teamOffence.1")!])
    }

    func testTheSeriesClimbsOnlyWithTheClass() throws {
        var state = GuideFill.ClassState()
        state.seriesLevel["ballHandling.1"] = 3
        XCTAssertEqual(try plan(session: 1, state: state).blocks[0].activities[0].key, "U8|compete|First dribble record")
        state.seriesLevel["ballHandling.1"] = 99
        XCTAssertEqual(try plan(session: 1, state: state).blocks[0].activities[0].key, "U8|routine|Dribble course, alone")
    }

    /// A slot whose item is missing from the library shows empty with the
    /// source's name and page — never a substitute. (Since batch 17 every U10
    /// slot is filled, so the item is taken out of the library here.)
    func testAMissingItemShowsItsSlotEmptyWithTheReason() throws {
        let without = library.filter { $0.key != "U10|smallGames|Team gate dribble" }
        let p = try XCTUnwrap(GuideFill.plan(pathway: c, phase: 2, session: 1, library: without))
        XCTAssertGreaterThan(p.emptyCount, 0)
        let game = try XCTUnwrap(p.blocks[2].activities.first)
        guard case .empty(let why) = game.content else { return XCTFail("Team gate dribble should show empty") }
        XCTAssertTrue(why.contains("Team-Tordribbeln"), why)
        XCTAssertEqual(try plan(phase: 2, session: 1).emptyCount, 0, "with the full library nothing is empty")
    }

    func testGamesAgainTakesEachRungInTurnAndSessionsClamp() throws {
        // Phase 4: Rebounding 3, then the four stage 3 games, one a session.
        let p2 = try plan(phase: 4, session: 2)
        XCTAssertEqual(p2.blocks[1].activities.map(\.role), ["game"])
        XCTAssertEqual(p2.blocks[1].activities.first?.rung, GuideRung("ballHandling.3"))
        let last = try plan(phase: 4, session: 25)
        XCTAssertEqual(last.session, 20)
        XCTAssertTrue(last.exitTest)
        XCTAssertEqual(last.blocks[2].activities.last?.rule, "Shoot only after three passes")
    }
}
