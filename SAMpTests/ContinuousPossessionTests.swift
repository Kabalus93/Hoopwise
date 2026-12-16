import XCTest
@testable import Hoopwise

/// Continuous (16 Dec 2026): attackers v this basket's defenders, the third
/// team waiting at the other basket; a possession over moves the cycle on.
final class ContinuousPossessionTests: XCTestCase {
    private func game() -> (SessionGame, [UUID]) {
        let teams = ["Blue", "White", "Yellow"].map { GameTeam(name: $0, colorHex: "#000000") }
        return (SessionGame(sessionId: UUID(), gameType: .continuousFullCourt, teams: teams), teams.map(\.id))
    }

    func testStartsInTeamOrder() {
        let (g, ids) = game()
        XCTAssertEqual(g.continuousOrder.map(\.id), ids)
        XCTAssertEqual(g.continuousMatchup.map(\.id), [ids[0], ids[1]])
    }

    func testThePossessionMovesTheDefendersOnToAttack() {
        var (g, ids) = game()
        g.nextContinuousPossession()
        XCTAssertEqual(g.continuousOrder.map(\.id), [ids[1], ids[2], ids[0]])
        g.nextContinuousPossession()
        XCTAssertEqual(g.continuousOrder.map(\.id), [ids[2], ids[0], ids[1]])
        g.nextContinuousPossession()
        XCTAssertEqual(g.continuousOrder.map(\.id), ids)
    }

    func testBackUndoesOnePossession() {
        var (g, ids) = game()
        g.nextContinuousPossession()
        g.previousContinuousPossession()
        XCTAssertEqual(g.continuousOrder.map(\.id), ids)
    }

    func testSurvivesAReopenedGame() throws {
        var (g, ids) = game()
        g.nextContinuousPossession()
        let back = try JSONDecoder().decode(SessionGame.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back.continuousOrder.map(\.id), [ids[1], ids[2], ids[0]])
    }

    func testOnlyContinuousGamesHaveAnOrder() {
        let g = SessionGame(sessionId: UUID(), teams: [GameTeam(name: "A", colorHex: "#000"), GameTeam(name: "B", colorHex: "#FFF")])
        XCTAssertTrue(g.continuousOrder.isEmpty)
    }
}
