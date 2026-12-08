import Foundation
import Testing
@testable import Hoopwise

/// A moved end spot carries into the next steps (8 Dec 2026, Luther: "if I
/// change where 5 is ending his cut on layer one, 5's start on the next
/// layer should be the location of where it ended on the previous layer").
struct JournalPlayCarryTests {
    typealias P = JournalCourtPoint

    static let step1 = JournalPlayDiagram(
        offense: [.init(number: 1, at: P(10, 1)), .init(number: 5, at: P(8, 2))],
        actions: [.init(kind: .cut, player: 5, path: [P(8, 2), P(8.5, 4)])])

    @Test func theNextStepsFollowAMovedEnd() {
        let step2 = JournalPlayMath.startOfNextStep(after: Self.step1)
        // Step 2: 5 cuts again from where step 1 left him; 1 stands.
        var two = step2
        two.actions = [.init(kind: .cut, player: 5, path: [P(8.5, 4), P(6, 6)])]
        let three = JournalPlayMath.startOfNextStep(after: two)
        // 5's cut in step 1 now ends somewhere else.
        let moved = JournalPlayMath.moving(endOf: 0, to: P(11, 5), in: Self.step1)
        let carried = JournalPlayMath.carryingMoves(from: Self.step1, to: moved, through: [two, three])
        #expect(carried[0].player(5)?.at == P(11, 5))
        #expect(carried[0].actions[0].path.first == P(11, 5))
        #expect(carried[0].actions[0].path.last == P(6, 6))
        // Step 3 starts where step 2's cut ends, which did not change.
        #expect(carried[1] == three)
        #expect(carried[0].player(1)?.at == P(10, 1))
    }

    @Test func aPlayerWhoStandsCarriesAllTheWayDown() {
        let two = JournalPlayMath.startOfNextStep(after: Self.step1)
        let three = JournalPlayMath.startOfNextStep(after: two)
        let moved = JournalPlayMath.moving(player: 1, to: P(12, 2), in: Self.step1)
        let carried = JournalPlayMath.carryingMoves(from: Self.step1, to: moved, through: [two, three])
        #expect(carried[0].player(1)?.at == P(12, 2))
        #expect(carried[1].player(1)?.at == P(12, 2))
    }

    @Test func aPlayerPlacedElsewhereInTheNextStepStays() {
        var two = JournalPlayMath.startOfNextStep(after: Self.step1)
        two = JournalPlayMath.moving(player: 5, to: P(3, 3), in: two)
        let moved = JournalPlayMath.moving(endOf: 0, to: P(11, 5), in: Self.step1)
        let carried = JournalPlayMath.carryingMoves(from: Self.step1, to: moved, through: [two])
        #expect(carried[0] == two)
    }
}
