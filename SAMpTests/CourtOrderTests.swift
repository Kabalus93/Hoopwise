import XCTest
@testable import Hoopwise

/// The live floor shown busiest first (Services/CourtOrder.swift, 14 Dec 2026).
final class CourtOrderTests: XCTestCase {

    private let a = UUID(), b = UUID(), c = UUID(), newcomer = UUID()

    private func line(_ player: UUID, game: UUID = UUID(), daysAgo: Int = 1,
                      baskets: Double = 0, rebounds: Int = 0, assists: Int = 0) -> GameLedger.Line {
        var l = GameLedger.Line(playerId: player, teamId: UUID(), gameId: game, sessionId: UUID(), programId: nil,
                                date: Date().addingTimeInterval(-Double(daysAgo) * 86_400))
        l.baskets = baskets
        l.rebounds = rebounds
        l.assists = assists
        return l
    }

    func testTheBusiestPlayerGoesOnTopAndTheQuietestToTheBottom() {
        let lines: [UUID: [GameLedger.Line]] = [
            a: (0..<5).map { _ in line(a, baskets: 1) },               // 1 a game
            b: (0..<5).map { _ in line(b, baskets: 4, rebounds: 3) },  // 7 a game
            c: (0..<5).map { _ in line(c, rebounds: 3) },              // 3 a game
        ]
        let activity = CourtOrder.activity(lines: lines)
        XCTAssertEqual(CourtOrder.order([a, b, c], activity: activity), [1, 2, 0], "b, then c, then a")
    }

    func testANewcomerSitsInTheMiddleAndOneBigGameDoesNotPutThemOnTop() {
        let lines: [UUID: [GameLedger.Line]] = [
            a: (0..<6).map { _ in line(a, baskets: 5) },   // steady 5
            b: (0..<6).map { _ in line(b, baskets: 1) },   // steady 1
            c: [line(c, baskets: 9)],                       // one big game
        ]
        let activity = CourtOrder.activity(lines: lines)
        XCTAssertEqual(activity[c]!, 6, accuracy: 0.001, "one 9-stat game is pulled toward the middle (5): (9 + 5×3) ÷ 4")
        let order = CourtOrder.order([b, newcomer, a], activity: activity)
        XCTAssertEqual(order.first, 2, "a on top")
        XCTAssertEqual(order.last, 0, "b, the quietest, at the bottom")
    }

    func testTheGameBeingPlayedIsLeftOut() {
        let now = UUID()
        let lines: [UUID: [GameLedger.Line]] = [a: [line(a, game: now, baskets: 9)]]
        XCTAssertTrue(CourtOrder.activity(lines: lines, excludingGame: now).isEmpty)
    }

    func testWithNoHistoryTheLineupKeepsItsOrder() {
        XCTAssertEqual(CourtOrder.order([a, b, c], activity: [:]), [0, 1, 2])
    }

    // MARK: Dynamic (14 Dec 2026)

    func testDynamicAddsWhatTheyDidInThisGame() {
        var game = SessionGame(sessionId: UUID(), teams: [GameTeam(name: "Red", colorHex: "#f00", playerIds: [a, b, c])],
                               basketValue: 2)
        // History: a busiest, then b, then c.
        let history: [UUID: Double] = [a: 6, b: 4, c: 2]
        XCTAssertEqual(CourtOrder.order([a, b, c], activity: CourtOrder.dynamic(history: history, game: game)), [0, 1, 2])
        // c has a big game so far: 3 baskets (6 pts), 2 rebounds = 5 things.
        var line = SessionPlayerStats(playerId: c, gameId: game.id, teamId: game.teams[0].id)
        line.points = 6; line.rebounds = 2
        game.playerStats = [line]
        let now = CourtOrder.dynamic(history: history, game: game)
        XCTAssertEqual(now[c]!, 7, accuracy: 0.001, "2 expected + 5 done")
        XCTAssertEqual(CourtOrder.order([a, b, c], activity: now), [2, 0, 1], "c climbs to the top")
    }

    func testAPlayerWithoutHistoryStartsInTheMiddleInDynamic() {
        let game = SessionGame(sessionId: UUID(), teams: [GameTeam(name: "Red", colorHex: "#f00", playerIds: [a, b, newcomer])])
        let now = CourtOrder.dynamic(history: [a: 6, b: 2], game: game)
        XCTAssertEqual(now[newcomer]!, 4, accuracy: 0.001)
    }

    func testAGameMadeBeforeTheChoiceIsFixed() {
        var game = SessionGame(sessionId: UUID())
        XCTAssertEqual(FloorOrder(game: game), .fixed)
        game.floorOrder = "dynamic"
        XCTAssertEqual(FloorOrder(game: game), .dynamic)
        let data = try! JSONEncoder().encode(game)
        XCTAssertEqual(FloorOrder(game: try! JSONDecoder().decode(SessionGame.self, from: data)), .dynamic, "kept in the games JSON")
    }
}
