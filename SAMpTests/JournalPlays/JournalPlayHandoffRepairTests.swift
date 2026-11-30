import Testing
@testable import Hoopwise

@Suite("Hand-offs drawn as passes")
struct JournalPlayHandoffRepairTests {
    typealias D = JournalPlayDiagram

    private func diagram(passFrom from: JournalCourtPoint, to: JournalCourtPoint, note: String? = nil) -> D {
        var d = D(offense: [.init(number: 5, at: from), .init(number: 3, at: to)], ball: 5)
        d.actions = [.init(kind: .pass, player: 5, path: [from, to], receiver: 3)]
        if let note { d.notes = [.init(text: note, at: JournalCourtPoint(3, 8))] }
        return d
    }

    @Test func aTwoMetrePassIsAHandoff() throws {
        let fixed = try #require(JournalPlayHandoffRepair.repaired(diagram(passFrom: .init(5, 6), to: .init(4, 7.5))))
        #expect(fixed.actions.map(\.kind) == [.handoff])
        #expect(JournalPlayHandoffRepair.repaired(fixed) == nil, "repairing twice changes nothing")
    }

    @Test func aLongerPassBesideAHandoffNoteBecomesADribbleHandoff() throws {
        let d = diagram(passFrom: .init(5, 3), to: .init(4.4, 7.4), note: "Hand-off")
        let fixed = try #require(JournalPlayHandoffRepair.repaired(d))
        #expect(fixed.actions.map(\.kind) == [.dribble, .handoff])
        #expect(fixed.notes.isEmpty)
        let gap = try #require(fixed.actions.last?.path.first).distance(to: JournalCourtPoint(4.4, 7.4))
        #expect(abs(gap - JournalPlayMath.handoffGap) < 0.01)
    }

    @Test func anOrdinaryPassIsLeftAlone() {
        #expect(JournalPlayHandoffRepair.repaired(diagram(passFrom: .init(7.5, 9.6), to: .init(2.4, 6.6))) == nil)
        #expect(JournalPlayHandoffRepair.repaired(diagram(passFrom: .init(5, 3), to: .init(4.4, 7.4)), text: "5 kicks it out") == nil)
        #expect(!JournalPlayHandoffRepair.mentionsHandoff("a dhole"))
        #expect(JournalPlayHandoffRepair.mentionsHandoff("Then a DHO to 2"))
    }
}
