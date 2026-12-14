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
}
