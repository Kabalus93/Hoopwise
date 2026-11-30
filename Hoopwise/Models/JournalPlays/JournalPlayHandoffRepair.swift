import Foundation
import SwiftData

// HAND-OFFS THAT WERE DRAWN AS PASSES (30 Nov 2026, Luther: "lots of plays
// that are supposed to have hand off are still drawing short passes").
//
// The connector's tool schema listed only cut / dribble / pass / shot /
// screen, so Claude (Desktop and Code) could not send "handoff" even though
// the app reads it — every hand-off it drew became a short pass, often with a
// "Hand-off" note on the court beside it. The schema lists handoff now; this
// repairs what was saved before:
//   · a pass between two players standing ≤ `nearby` apart is a hand-off
//     (nobody draws a 2 m pass);
//   · a pass up to `mentioned` apart in a step whose words or court notes say
//     hand-off becomes a DRIBBLE hand-off — the giver dribbles to 1.9 m of the
//     receiver first, as the editor draws one — and the note goes.
// Pure; idempotent (a repaired step has no short pass left to change).
nonisolated enum JournalPlayHandoffRepair {
    static let nearby = 2.6
    static let mentioned = 6.0
    private static let words = ["hand-off", "hand off", "handoff", "hand offs", "hand-offs", "handoffs", "dho", "手递手"]

    static func mentionsHandoff(_ text: String) -> Bool {
        let t = text.lowercased()
        return words.contains { word in
            if word.allSatisfy({ $0.isASCII }) {
                // Whole words, so "dhole" is not a DHO.
                return t.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b", options: .regularExpression) != nil
            }
            return t.contains(word)
        }
    }

    /// The step with its hand-offs drawn as hand-offs, or nil when nothing
    /// changes.
    static func repaired(_ diagram: JournalPlayDiagram, text: String = "") -> JournalPlayDiagram? {
        let noted = diagram.notes.contains { mentionsHandoff($0.text) }
        let said = noted || mentionsHandoff(text)
        var d = diagram
        func length(_ a: JournalPlayDiagram.Action) -> Double? {
            guard a.kind == .pass, a.player > 0, let f = a.path.first, let t = a.path.last else { return nil }
            return f.distance(to: t)
        }
        // Words alone move ONE pass: the shortest, when no pass is short
        // enough to be a hand-off by itself.
        let hasNearby = diagram.actions.contains { (length($0) ?? .infinity) <= nearby }
        let wordedIndex: Int? = (said && !hasNearby)
            ? diagram.actions.indices.filter { (length(diagram.actions[$0]) ?? .infinity) <= mentioned }
                .min { (length(diagram.actions[$0]) ?? 0) < (length(diagram.actions[$1]) ?? 0) }
            : nil
        var actions: [JournalPlayDiagram.Action] = []
        var changed = false
        for (index, action) in diagram.actions.enumerated() {
            guard action.kind == .pass, action.player > 0, let from = action.path.first, let to = action.path.last else {
                actions.append(action)
                continue
            }
            let apart = from.distance(to: to)
            if apart <= nearby {
                var a = action
                a.kind = .handoff
                actions.append(a)
                changed = true
            } else if index == wordedIndex {
                let gap = JournalPlayMath.handoffGap
                let share: Double = gap / apart
                let sx: Double = to.x + (from.x - to.x) * share
                let sy: Double = to.y + (from.y - to.y) * share
                let stop = JournalCourtPoint(sx, sy)
                actions.append(.init(kind: .dribble, player: action.player, path: [from, stop], shape: .straight))
                var a = action
                a.kind = .handoff
                a.path = [stop, to]
                actions.append(a)
                changed = true
            } else {
                actions.append(action)
            }
        }
        guard changed else { return nil }
        d.actions = actions
        if noted, hasNearby || wordedIndex != nil { d.notes.removeAll { mentionsHandoff($0.text) } }
        return d
    }
}

extension JournalPlayLibrary {
    /// Runs over every step in the library; saves only when something changed.
    @discardableResult
    static func repairHandoffs(_ context: ModelContext) -> Int {
        let steps = (try? context.fetch(FetchDescriptor<JournalPlayStep>())) ?? []
        var count = 0
        for step in steps {
            guard let fixed = JournalPlayHandoffRepair.repaired(step.diagram, text: step.text) else { continue }
            step.diagram = fixed
            count += 1
        }
        if count > 0 { try? context.save() }
        return count
    }
}
