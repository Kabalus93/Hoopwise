import XCTest
@testable import Hoopwise

/// A game split by quarter (Services/GameQuarters.swift, 14 Dec 2026).
final class GameQuartersTests: XCTestCase {

    private let blue = UUID(), white = UUID(), pad = GamePlan.opponentTeamId
    private let a = UUID(), b = UUID(), c = UUID()

    private func game(periods: GamePeriods? = GamePeriods(mode: .time, minutes: 10)) -> SessionGame {
        let x = GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [a, b])
        let y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c])
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, y], status: .inProgress)
        g.activeTeamIds = [blue, white]
        g.periods = periods
        return g
    }

    private func log(_ g: inout SessionGame, _ action: GameStatAction, q: Int?) {
        var action = action
        action.period = q
        action.apply(to: &g)
        g.events = (g.events ?? []) + [action]
    }

    func testEachStatLandsInItsQuarter() {
        var g = game()
        var basket = GameStatAction(playerId: a, teamId: blue, kind: .points(2))
        basket.assistId = b
        log(&g, basket, q: 1)
        log(&g, GameStatAction(playerId: c, teamId: white, kind: .rebound), q: 1)
        log(&g, GameStatAction(playerId: a, teamId: blue, kind: .points(3)), q: 2)
        var steal = GameStatAction(playerId: c, teamId: white, kind: .steal)
        steal.counterpartId = a
        steal.counterpartTeamId = blue
        log(&g, steal, q: 2)
        var miss = GameStatAction(playerId: b, teamId: blue, kind: .miss)
        miss.shotValue = 2
        log(&g, miss, q: 2)

        XCTAssertTrue(GameQuarters.isSplit(g))
        let qs = GameQuarters.quarters(of: g)
        XCTAssertEqual(qs.map(\.number), [1, 2])
        XCTAssertEqual(qs[0].lines[a]?.points, 2)
        XCTAssertEqual(qs[0].lines[b]?.assists, 1)
        XCTAssertEqual(qs[0].lines[c]?.rebounds, 1)
        XCTAssertEqual(qs[0].teamPoints[blue], 2)
        XCTAssertEqual(qs[1].lines[a]?.points, 3)
        XCTAssertEqual(qs[1].lines[a]?.turnovers, 1, "the player the ball was stolen from")
        XCTAssertEqual(qs[1].lines[c]?.steals, 1)
        XCTAssertEqual(qs[1].lines[b]?.fieldGoals, ShotTally(made: 0, attempts: 1))
        XCTAssertEqual(qs[1].teamPoints[blue], 3)
        // The quarters add up to the game.
        let total = qs.reduce(GameQuarters.Line()) { $0 + ($1.lines[a] ?? .init()) }
        XCTAssertEqual(total.points, g.stats(for: a)?.points)
    }

    func testAScorePadSplitsByTheScoresKeptAtEachQuarterEnd() {
        var g = game(periods: GamePeriods(mode: .points, points: 10))
        g.teams[1] = GameTeam(id: pad, name: "Visitors", colorHex: "#8E8E93", playerIds: [])
        g.activeTeamIds = [blue, pad]
        log(&g, GameStatAction(playerId: a, teamId: blue, kind: .points(2)), q: 1)
        g.teamScores[pad] = 10
        g.quarterEnds = [QuarterEnd(quarter: 1, scores: [blue: 2, pad: 10])]
        log(&g, GameStatAction(playerId: a, teamId: blue, kind: .points(2)), q: 2)
        g.teamScores[pad] = 14
        let qs = GameQuarters.quarters(of: g)
        XCTAssertEqual(qs[0].teamPoints[pad], 10)
        XCTAssertEqual(qs[1].teamPoints[pad], 4, "after the last quarter's end: the quarter being played")
    }

    func testStatsWithoutAQuarterAreNotSplit() {
        var g = game()
        log(&g, GameStatAction(playerId: a, teamId: blue, kind: .points(2)), q: nil)
        XCTAssertFalse(GameQuarters.isSplit(g))
        XCTAssertTrue(GameQuarters.quarters(of: g).isEmpty)
        XCTAssertFalse(GameQuarters.isSplit(game(periods: nil)))
    }

    func testTheQuarterAndClockSurviveTheGamesJSON() throws {
        var g = game()
        var e = GameStatAction(playerId: a, teamId: blue, kind: .rebound)
        e.period = 3
        g.events = [e]
        g.clockSeconds = 1234
        g.quarterEnds = [QuarterEnd(quarter: 1, scores: [blue: 8])]
        let back = try JSONDecoder().decode(SessionGame.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back.events?.first?.period, 3)
        XCTAssertEqual(back.clockSeconds, 1234)
        XCTAssertEqual(back.quarterEnds?.first?.scores[blue], 8)
    }
}
