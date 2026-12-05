import XCTest
import SwiftUI
@testable import Hoopwise

/// Steals with the player who lost the ball, and turnovers (5 Dec 2026,
/// Luther: "drag a line to the player who lost the ball, the same way assists
/// work. That gives the defender a steal and the ball-handler a turnover.
/// Make it skippable for loose balls and deflections … a separate TO button").
final class StealAttributionTests: XCTestCase {

    private let black = UUID(), white = UUID()
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    private func game() -> SessionGame {
        var x = GameTeam(id: black, name: "Black", colorHex: "#000000", playerIds: [a, b])
        x.starters = 2
        var y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c, d])
        y.starters = 2
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, y], status: .inProgress)
        g.activeTeamIds = [black, white]
        return g
    }

    func testAStealDraggedOntoAPlayerIsTheirTurnoverAndUndoTakesBothBack() {
        var g = game()
        let action = GameStatAction(playerId: a, teamId: black, kind: .steal, counterpartId: c, counterpartTeamId: white)
        action.apply(to: &g)
        XCTAssertEqual(g.stats(for: a)?.steals, 1)
        XCTAssertEqual(g.stats(for: c)?.turnovers, 1)
        XCTAssertEqual(g.stealLog?.count, 1)
        XCTAssertEqual(g.stealLog?.first?.stealerId, a)
        XCTAssertEqual(g.stealLog?.first?.loserId, c)
        XCTAssertTrue(g.countsTurnovers)
        XCTAssertEqual(g.teamScores[black] ?? 0, 0, "no score changes")
        action.undo(on: &g)
        XCTAssertEqual(g.stats(for: a)?.steals, 0)
        XCTAssertEqual(g.stats(for: c)?.turnovers, 0)
        XCTAssertNil(g.stealLog)
    }

    func testASkippedStealNamesNobodyAndATurnoverStandsAlone() {
        var g = game()
        // A loose ball: the steal alone.
        GameStatAction(playerId: a, teamId: black, kind: .steal).apply(to: &g)
        XCTAssertEqual(g.stats(for: a)?.steals, 1)
        XCTAssertNil(g.stealLog)
        XCTAssertFalse(g.countsTurnovers)
        // The TO button: a turnover on their own.
        let to = GameStatAction(playerId: d, teamId: white, kind: .turnover)
        to.apply(to: &g)
        XCTAssertEqual(g.stats(for: d)?.turnovers, 1)
        XCTAssertNil(g.stealLog)
        XCTAssertEqual(g.stats(for: d)?.hasStats, true, "a turnover is a stat line: they played")
        to.undo(on: &g)
        XCTAssertEqual(g.stats(for: d)?.turnovers, 0)
    }

    /// The phone: the steal is tapped first, "taken from?" answered after —
    /// the answer adds the turnover and the link, never a second steal.
    func testThePhonesAnswerAddsTheTurnoverNotASecondSteal() {
        var g = game()
        GameStatAction(playerId: a, teamId: black, kind: .steal).apply(to: &g)
        let answer = GameStatAction(playerId: c, teamId: white, kind: .turnover, counterpartId: a, counterpartTeamId: black)
        answer.apply(to: &g)
        XCTAssertEqual(g.stats(for: a)?.steals, 1)
        XCTAssertEqual(g.stats(for: c)?.turnovers, 1)
        XCTAssertEqual(g.stealLog?.first?.stealerId, a)
        XCTAssertEqual(g.stealLog?.first?.loserId, c)
        answer.undo(on: &g)
        XCTAssertEqual(g.stats(for: a)?.steals, 1, "the steal stays")
        XCTAssertEqual(g.stats(for: c)?.turnovers, 0)
        XCTAssertNil(g.stealLog)
    }

    /// A hold on STL or TO takes one back by hand: the log follows the counts.
    func testTakingOneBackByHandKeepsTheLogHonest() {
        var g = game()
        GameStatAction(playerId: a, teamId: black, kind: .steal, counterpartId: c, counterpartTeamId: white).apply(to: &g)
        GameStatAction(playerId: a, teamId: black, kind: .steal).apply(to: &g)
        // One of a's two steals goes: the attributed one can stay.
        g.removeStat(.steal, for: a, teamId: black)
        g.reconcileStealLog()
        XCTAssertEqual(g.stealLog?.count, 1)
        XCTAssertEqual(g.stats(for: c)?.turnovers, 1)
        // The last goes: its turnover goes with it.
        g.removeStat(.steal, for: a, teamId: black)
        g.reconcileStealLog()
        XCTAssertNil(g.stealLog)
        XCTAssertEqual(g.stats(for: c)?.turnovers, 0)
        // A turnover taken back drops the link; the steal stays.
        GameStatAction(playerId: b, teamId: black, kind: .steal, counterpartId: d, counterpartTeamId: white).apply(to: &g)
        g.removeStat(.turnover, for: d, teamId: white)
        g.reconcileStealLog()
        XCTAssertNil(g.stealLog)
        XCTAssertEqual(g.stats(for: b)?.steals, 1)
    }

    func testWhereTheDragEnded() {
        let rows: [UUID: [UUID: CGRect]] = [
            black: [a: CGRect(x: 0, y: 0, width: 200, height: 100), b: CGRect(x: 0, y: 108, width: 200, height: 100)],
            white: [c: CGRect(x: 400, y: 0, width: 200, height: 100), d: CGRect(x: 400, y: 108, width: 200, height: 100)],
        ]
        // On an opponent's row.
        let hit = StealDrop.loser(stealerTeam: black, end: CGPoint(x: 450, y: 150), rows: rows)
        XCTAssertEqual(hit?.player, d)
        XCTAssertEqual(hit?.team, white)
        // Across the opponent's stat buttons, right of the row: still that row.
        XCTAssertEqual(StealDrop.loser(stealerTeam: black, end: CGPoint(x: 700, y: 50), rows: rows)?.player, c)
        // On a team-mate, or nowhere: nobody — the steal alone.
        XCTAssertNil(StealDrop.loser(stealerTeam: black, end: CGPoint(x: 50, y: 150), rows: rows))
        XCTAssertNil(StealDrop.loser(stealerTeam: black, end: CGPoint(x: 300, y: 400), rows: rows))
    }

    func testItSavesAndAnOlderGameReadsWithoutIt() throws {
        var g = game()
        GameStatAction(playerId: a, teamId: black, kind: .steal, counterpartId: c, counterpartTeamId: white).apply(to: &g)
        let data = try JSONEncoder().encode(g)
        let back = try JSONDecoder().decode(SessionGame.self, from: data)
        XCTAssertEqual(back.stats(for: c)?.turnovers, 1)
        XCTAssertEqual(back.stealLog, g.stealLog)
        // Nothing recorded: neither key is written.
        let plain = String(data: try JSONEncoder().encode(game()), encoding: .utf8) ?? ""
        XCTAssertFalse(plain.contains("stealLog"))
        var quiet = game()
        quiet.addStat(.rebound, for: a, teamId: black)
        XCTAssertFalse((String(data: try JSONEncoder().encode(quiet), encoding: .utf8) ?? "").contains("turnovers"))
        XCTAssertFalse(quiet.countsTurnovers)
    }

    func testTheLeaderboardCountsTurnoversOnlyWhereTheyWereRecorded() {
        var counted = game()
        GameStatAction(playerId: a, teamId: black, kind: .turnover).apply(to: &counted)
        GameStatAction(playerId: a, teamId: black, kind: .turnover).apply(to: &counted)
        var older = game()
        older.addStat(.rebound, for: a, teamId: black)
        older.addStat(.rebound, for: c, teamId: white)
        var one = SessionEvent.samples.first!
        one.status = .completed
        one.games = [counted, older]
        let rows = GameLeaderboard.rows(sessions: [one])
        let row = rows.first { $0.playerId == a }
        XCTAssertEqual(row?.value(.turnovers, perGame: false), 2)
        XCTAssertEqual(row?.value(.turnovers, perGame: true), 2, "over the one game that counted them")
        XCTAssertEqual(rows.first { $0.playerId == b }?.value(.turnovers, perGame: false), 0, "on the floor of a game that counted them")
        var before = one
        before.games = [older]
        XCTAssertNil(GameLeaderboard.rows(sessions: [before]).first { $0.playerId == a }?.value(.turnovers, perGame: true),
                     "a game from before turnovers were counted shows a dash, not zero")
        XCTAssertNil(GameLeaderboard.best(rows, .turnovers, perGame: false), "the most turnovers is no lead")
    }
}
