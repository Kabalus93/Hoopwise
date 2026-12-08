import XCTest
@testable import Hoopwise

/// The recap's leaders and achievements (8 Dec 2026).
final class GameRecapFactsTests: XCTestCase {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    private func game(_ lines: [(UUID, Int, Int, Int, Int, Int)], teamA: [UUID], teamB: [UUID]) -> SessionGame {
        let ta = GameTeam(name: "Black", colorHex: "#1A1A1A", playerIds: teamA)
        let tb = GameTeam(name: "White", colorHex: "#F5F5F5", playerIds: teamB)
        let gid = UUID()
        let stats = lines.map { l in
            SessionPlayerStats(playerId: l.0, gameId: gid, teamId: teamA.contains(l.0) ? ta.id : tb.id,
                               points: l.1, rebounds: l.2, assists: l.3, steals: l.4, blocks: l.5)
        }
        var g = SessionGame(id: gid, sessionId: UUID(), teams: [ta, tb], activeTeamIds: [ta.id, tb.id], playerStats: stats, status: .completed)
        g.teamScores = [ta.id: stats.filter { teamA.contains($0.playerId) }.reduce(0) { $0 + $1.points },
                        tb.id: stats.filter { teamB.contains($0.playerId) }.reduce(0) { $0 + $1.points }]
        return g
    }

    func testOneCardPerLeaderAndATieGoesToTheBetterGame() {
        let g = game([(a, 8, 2, 3, 0, 0), (b, 2, 2, 0, 0, 0), (c, 0, 1, 0, 0, 0)], teamA: [a, b, c], teamB: [])
        let leaders = GameRecapFacts.leaders(of: g.participantLines)
        XCTAssertEqual(leaders.map(\.playerId), [a], "a leads PTS, AST and the tied REB — one card")
        XCTAssertEqual(leaders.first?.leads, [.points, .rebounds, .assists])
        XCTAssertEqual(leaders.first?.shared, [.rebounds])
    }

    func testDoubleDoubleTripleDoubleAndFullStatSheet() {
        let g = game([(a, 12, 10, 10, 1, 1), (b, 10, 10, 0, 0, 0), (c, 2, 1, 1, 1, 1)], teamA: [a, b, c], teamB: [])
        let list = GameRecapFacts.achievements(game: g, history: [], name: { _ in "x" }, teamName: { $0.name }, chinese: false)
        XCTAssertTrue(list.contains { $0.kind == .tripleDouble && $0.playerId == a })
        XCTAssertTrue(list.contains { $0.kind == .doubleDouble && $0.playerId == b })
        XCTAssertTrue(list.contains { $0.kind == .fullStatSheet && $0.playerId == c })
    }

    func testClassRecordAndCareerHighReadTheHistory() {
        let past = (0..<5).map { _ in game([(a, 4, 1, 0, 0, 0), (b, 6, 2, 0, 0, 0)], teamA: [a], teamB: [b]) }
        let now = game([(a, 7, 1, 0, 0, 0), (b, 9, 2, 0, 0, 0)], teamA: [a], teamB: [b])
        let list = GameRecapFacts.achievements(game: now, history: past, name: { _ in "x" }, teamName: { $0.name }, chinese: false)
        XCTAssertTrue(list.contains { $0.kind == .classRecord && $0.playerId == b && $0.figure == "9" }, "9 beats the class's best of 6")
        XCTAssertTrue(list.contains { $0.kind == .careerHigh && $0.playerId == a && $0.figure == "7" }, "7 beats a's own best of 4")
        XCTAssertFalse(list.contains { $0.kind == .careerHigh && $0.playerId == b }, "the class record already says it")
    }
}
