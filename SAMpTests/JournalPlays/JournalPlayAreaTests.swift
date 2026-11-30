import Foundation
import Testing
@testable import Hoopwise

@Suite("Areas players cover")
struct JournalPlayAreaTests {
    typealias D = JournalPlayDiagram

    private var base: D {
        var d = D(offense: [.init(number: 1, at: .init(7.5, 9.6)), .init(number: 5, at: .init(5, 2.7))], ball: 1)
        d.defense = [.init(at: .init(7.5, 8))]
        return d
    }

    @Test func aLoopBecomesACalmOutlineOwnedByWhoStandsInIt() throws {
        // A shaky loop around 5 on the block.
        let loop = stride(from: 0.0, to: 2 * .pi, by: 0.2).map {
            JournalCourtPoint(5 + 1.6 * cos($0) + (Int($0 * 10) % 2 == 0 ? 0.1 : -0.1), 2.7 + 1.4 * sin($0))
        }
        let outline = try #require(JournalPlayMath.areaOutline(from: loop))
        #expect(outline.count == 14)
        #expect(JournalPlayMath.areaOwner(outline, in: base) == 5)
        #expect(JournalPlayMath.areaContains(.init(outline: outline, owner: 5), .init(5, 2.7)))
        #expect(!JournalPlayMath.areaContains(.init(outline: outline, owner: 5), .init(7.5, 9.6)))
        #expect(JournalPlayMath.areaOutline(from: [.init(1, 1), .init(1.2, 1), .init(1.1, 1.1), .init(1, 1.05)]) == nil,
                "a slip is not an area")
    }

    @Test func aDefendersAreaCarriesOnAnAttackersDoesNot() {
        var d = base
        d.areas = [.init(outline: JournalPlayMath.ring(around: .init(7.5, 8)), owner: D.defenderActor(0)),
                   .init(outline: JournalPlayMath.ring(around: .init(5, 2.7)), owner: 5)]
        let next = JournalPlayMath.startOfNextStep(after: d)
        #expect(next.areas.map(\.owner) == [D.defenderActor(0)])
    }

    @Test func areasRoundTripAndOlderStepsReadWithout() throws {
        var d = base
        d.areas = [.init(outline: JournalPlayMath.ring(around: .init(5, 2.7)), owner: 5)]
        let back = try JSONDecoder().decode(D.self, from: JSONEncoder().encode(d))
        #expect(back.areas == d.areas)
        let plain = try JSONEncoder().encode(base)
        #expect(String(data: plain, encoding: .utf8)?.contains("areas") == false, "no areas, no key")
    }

    @Test func removingADefenderLeavesHisAreaToNobody() {
        var d = base
        d.areas = [.init(outline: JournalPlayMath.ring(around: .init(7.5, 8)), owner: D.defenderActor(0))]
        #expect(JournalPlayMath.removing(defender: 0, from: d).areas.first?.owner == nil)
        #expect(JournalPlayMath.hit(.init(8.5, 8.5), in: d, radius: 0.5) == .area(0))
    }
}
