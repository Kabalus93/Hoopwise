import SwiftUI
import Observation
import PencilKit

// THE STEP EDITOR'S RULES on the Mac (LEDGER PLY-110…; SPEC.md §4.10 — the
// play editor, the Coach board and drill drawings all use it). The drawing is
// held as values (`steps`); every change goes through `change`, which places
// the auto defense, carries moved end spots into the later steps (as the
// iPhone's editor does), registers ONE undo step with the window's undo
// manager and hands the drawing to the host to keep (`onChange`). The rules
// for drawing — the ball rule, what Move picks up, taps for each tool — are
// the iPhone editor's, on the shared JournalPlayMath.

enum EditorTool: String, CaseIterable, Identifiable {
    case move, cut, dribble, pass, handoff, shot, screen, player, defender, ball, cone, area, erase
    var id: String { rawValue }

    static func groups(drill: Bool) -> [[EditorTool]] {
        [[.move], [.cut, .dribble, .pass, .handoff, .shot, .screen],
         drill ? [.player, .defender, .ball, .cone, .area] : [.defender, .ball, .area], [.erase]]
    }

    var label: JPString {
        switch self {
        case .move: "Move"
        case .cut: "Cut"
        case .dribble: "legend.dribble"
        case .pass: "Pass"
        case .handoff: "Hand-off"
        case .shot: "Shot"
        case .screen: "Screen"
        case .player: "Player"
        case .defender: "Defender"
        case .ball: "Ball"
        case .cone: "Cone"
        case .area: "Area"
        case .erase: "Erase"
        }
    }

    func hint(drill: Bool) -> JPString {
        switch self {
        case .move: "Drag a player, a defender, the end of a line or a bend. Tap a line to make it straight or curved."
        case .cut: "Drag from a player to where they run."
        case .dribble: "Drag from the ball handler to where they dribble."
        case .pass: "Drag from the passer to a teammate."
        case .handoff: "Drag from the ball handler to a teammate: from a distance he dribbles over and hands it off; next to him, a plain hand-off."
        case .shot: "Drag from the shooter toward the basket; the line ends in the rim."
        case .screen: "Drag from a player to where they set the screen."
        case .player: "Tap the court to add a player."
        case .defender: "Tap the court to add a defender; tap one to mark the one to read."
        case .ball: "Tap a player to give or take a ball. Several players can each have one."
        case .cone: "Tap the court to add a cone."
        case .area: "Draw around the floor a player covers, or tap a player for the floor around them."
        case .erase: drill ? "Tap a player, a line, a defender, a cone or a note to erase it."
                           : "Tap a line, a defender, an area or a note to erase it."
        }
    }

    var lineKind: JournalPlayDiagram.ActionKind? {
        switch self {
        case .cut: .cut
        case .dribble: .dribble
        case .pass: .pass
        case .handoff: .handoff
        case .shot: .shot
        case .screen: .screen
        default: nil
        }
    }

    var shapesLine: Bool { self == .cut || self == .dribble || self == .screen || self == .handoff }

    /// Single keys, as in a graphics app (V for the pointer).
    var key: Character {
        switch self {
        case .move: "v"
        case .cut: "c"
        case .dribble: "d"
        case .pass: "p"
        case .handoff: "f"
        case .shot: "h"
        case .screen: "s"
        case .player: "o"
        case .defender: "x"
        case .ball: "b"
        case .cone: "k"
        case .area: "a"
        case .erase: "e"
        }
    }

    var symbol: String {
        switch self {
        case .move: "cursorarrow"
        case .cut: "arrow.up.right"
        case .dribble: "scribble"
        case .pass: "arrow.right.to.line"
        case .handoff: "arrow.left.arrow.right"
        case .shot: "target"
        case .screen: "t.square"
        case .player: "circle"
        case .defender: "xmark"
        case .ball: "basketball"
        case .cone: "cone"
        case .area: "lasso"
        case .erase: "eraser"
        }
    }
}

@MainActor
@Observable
final class StepEditorModel {
    struct Step: Identifiable, Equatable {
        var id = UUID()
        var diagram: JournalPlayDiagram
        var caption: String
        var text: String
    }

    enum Selection: Equatable {
        case player(Int), defender(Int), cone(Int), action(Int), area(Int)

        var hit: JournalPlayMath.PlayHit {
            switch self {
            case .player(let n): .player(n)
            case .defender(let i): .defender(i)
            case .cone(let i): .cone(i)
            case .area(let i): .area(i)
            case .action(let i): .action(i)
            }
        }
    }

    enum Drag: Equatable {
        case player(Int), defender(Int), cone(Int), actionEnd(Int)
        case bend(action: Int, point: Int)
        case line(player: Int, points: [JournalCourtPoint])
        case area(points: [JournalCourtPoint])
        case areaMove(Int, last: JournalCourtPoint)
        case tap
    }

    let court: JournalCourtKind
    let isDrill: Bool
    private(set) var steps: [Step]
    private(set) var current: Int
    var tool: EditorTool = .move { didSet { if tool != oldValue { scrubSeconds = nil } } }
    var selection: Selection?
    private(set) var drag: Drag?
    var hover: JournalCourtPoint?
    /// The scrub bar's moment (nil = drawing): the court shows the play then.
    var scrubSeconds: Double?
    /// Playback in place: when it started and from which step.
    private(set) var playStart: Date?
    private(set) var playFrom = 0

    var lineShape: JournalPlayDiagram.PathShape {
        get { JournalPlayDiagram.PathShape(rawValue: UserDefaults.standard.string(forKey: "plays.lineShape") ?? "") ?? .straight }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "plays.lineShape"); lineShapeTick += 1 }
    }
    private var lineShapeTick = 0

    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored var onChange: (DrillDrawing) -> Void = { _ in }
    @ObservationIgnored private var dragBefore: (steps: [Step], current: Int)?

    init(court: JournalCourtKind, steps: [Step], current: Int = 0, isDrill: Bool) {
        self.court = court
        self.isDrill = isDrill
        let list = steps.isEmpty ? [Step(diagram: JournalPlayMath.defaultAlignment(court), caption: "", text: "")] : steps
        self.steps = list
        self.current = max(0, min(current, list.count - 1))
    }

    var diagram: JournalPlayDiagram { steps[current].diagram }
    var caption: String { steps[current].caption }
    var text: String { steps[current].text }

    /// The steps as they are kept: their annotations only when the coach
    /// keeps them (Annotate ▸ Keep annotations, this Mac's setting).
    var keptSteps: [Step] {
        guard !keepsInk else { return steps }
        return steps.map { var s = $0; s.diagram.ink = nil; return s }
    }

    var drawing: DrillDrawing {
        DrillDrawing(court: court, steps: keptSteps.map {
            DrillDrawing.Step(diagram: $0.diagram, caption: $0.caption.trimmingCharacters(in: .whitespacesAndNewlines),
                              text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines))
        })
    }

    var tools: [[EditorTool]] { EditorTool.groups(drill: isDrill) }

    // MARK: - Changes (each one undoable)

    /// One change to the drawing: undo restores everything as it was.
    func change(_ name: String, _ body: (StepEditorModel) -> Void) {
        let before = (steps, current)
        body(self)
        commit(name, from: before)
    }

    private func commit(_ name: String, from before: (steps: [Step], current: Int)) {
        guard steps != before.steps || current != before.current else { return }
        if steps != before.steps {
            let after = (steps, current)
            undoManager?.registerUndo(withTarget: self) { m in m.restore(before, redo: after, name: name) }
            undoManager?.setActionName(name)
            onChange(drawing)
        }
        validateSelection()
        scrubSeconds = nil
    }

    private func restore(_ state: (steps: [Step], current: Int), redo: (steps: [Step], current: Int), name: String) {
        steps = state.steps
        current = max(0, min(state.current, steps.count - 1))
        undoManager?.registerUndo(withTarget: self) { m in m.restore(redo, redo: state, name: name) }
        undoManager?.setActionName(name)
        validateSelection()
        drag = nil
        onChange(drawing)
    }

    /// Sets the step on screen's diagram: the auto defense is placed and a
    /// moved end spot carries into the later steps' starts.
    func setDiagram(_ new: JournalPlayDiagram) {
        let old = steps[current].diagram
        let placed = JournalPlayMath.placingDefense(new, court: court)
        steps[current].diagram = placed
        guard current + 1 < steps.count else { return }
        let later = steps[(current + 1)...].map(\.diagram)
        let carried = JournalPlayMath.carryingMoves(from: old, to: placed, through: Array(later), court: court)
        for (k, d) in carried.enumerated() where steps[current + 1 + k].diagram != d {
            steps[current + 1 + k].diagram = d
        }
    }

    func setCaption(_ value: String) {
        guard value != steps[current].caption else { return }
        change(tr("Edit Caption", "编辑标题")) { $0.steps[$0.current].caption = value }
    }

    func setText(_ value: String) {
        guard value != steps[current].text else { return }
        change(tr("Edit Words", "编辑说明")) { $0.steps[$0.current].text = value }
    }

    // MARK: - Steps

    func show(_ index: Int) {
        guard steps.indices.contains(index), index != current else { return }
        stopPlaying()
        current = index
        selection = nil
        drag = nil
        scrubSeconds = nil
    }

    func addStep() {
        change(tr("Add Step", "添加步骤")) { m in
            let next = Step(diagram: JournalPlayMath.startOfNextStep(after: m.diagram, court: m.court), caption: "", text: "")
            m.steps.insert(next, at: m.current + 1)
            m.current += 1
            m.selection = nil
        }
    }

    func deleteStep() {
        guard steps.count > 1 else { return }
        change(tr("Delete Step", "删除步骤")) { m in
            m.steps.remove(at: m.current)
            m.current = min(m.current, m.steps.count - 1)
            m.selection = nil
        }
    }

    func moveStep(by offset: Int) {
        guard steps.indices.contains(current + offset) else { return }
        change(tr("Move Step", "移动步骤")) { m in
            m.steps.swapAt(m.current, m.current + offset)
            m.current += offset
        }
    }

    /// A whole new drawing (the Coach board's Clear, a court change).
    func replaceAll(with drawing: DrillDrawing, name: String) {
        change(name) { m in
            m.steps = drawing.steps.map { Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) }
            if m.steps.isEmpty { m.steps = [Step(diagram: JournalPlayDiagram(), caption: "", text: "")] }
            m.current = 0
            m.selection = nil
        }
    }

    // MARK: - Pointer input (court metres)

    /// Hit radius: a player's circle, at least 12 pt — a pointer is precise.
    func radius(width: CGFloat) -> Double {
        let s = JournalPlayCourt.scale(court, width: width)
        return max(JournalPlayCourt.playerRadius * max(1, 17 / s), 12 / s)
    }

    func began(at point: JournalCourtPoint, radius: Double) {
        stopPlaying()
        scrubSeconds = nil
        dragBefore = (steps, current)
        drag = begin(at: point, radius: radius)
    }

    func moved(to point: JournalCourtPoint) {
        guard drag != nil else { return }
        update(to: point)
    }

    func ended(at point: JournalCourtPoint, isTap: Bool, radius: Double) {
        guard drag != nil, let before = dragBefore else { return }
        finish(at: point, isTap: isTap, radius: radius, before: before)
        drag = nil
        dragBefore = nil
        commit(actionName, from: before)
    }

    func cancelled() {
        if let before = dragBefore { steps = before.steps; current = before.current }
        drag = nil
        dragBefore = nil
    }

    private var actionName: String {
        switch tool {
        case .move: tr("Move", "移动")
        case .erase: tr("Erase", "擦除")
        default: jp(tool.label)
        }
    }

    private func begin(at point: JournalCourtPoint, radius: Double) -> Drag {
        if tool == .move {
            let hit = JournalPlayMath.hit(point, in: diagram, radius: radius)
            switch hit {
            case .player(let n): selection = .player(n)
            case .defender(let i): selection = .defender(i)
            case .cone(let i): selection = .cone(i)
            case .area(let i): selection = .area(i)
            case .actionEnd(let i), .actionBend(let i, _), .action(let i): selection = .action(i)
            case .note, nil: selection = nil
            }
            switch hit {
            case .player(let n): return .player(n)
            case .defender(let i): return .defender(i)
            case .cone(let i): return .cone(i)
            case .area(let i): return .areaMove(i, last: point)
            case .actionEnd(let i): return .actionEnd(i)
            case .actionBend(let a, let p): return .bend(action: a, point: p)
            default: return .tap
            }
        }
        if tool == .area { return .area(points: [point]) }
        if let kind = tool.lineKind,
           let start = JournalPlayMath.lineStart(at: point, in: diagram, radius: radius, defenders: kind == .cut),
           Self.mayStart(kind, by: start.player, in: diagram) {
            return .line(player: start.player, points: [start.from])
        }
        return .tap
    }

    /// THE BALL RULE: a pass, dribble, shot or hand-off starts only from a
    /// player who holds a ball at that point of the step.
    static func mayStart(_ kind: JournalPlayDiagram.ActionKind, by player: Int, in diagram: JournalPlayDiagram) -> Bool {
        let needsBall = kind.throwsBall || kind == .dribble || kind == .handoff
        return !needsBall || JournalPlayMath.ballsAfter(diagram).contains(player)
    }

    private func update(to point: JournalCourtPoint) {
        var d = diagram
        switch drag {
        case .player(let n): d = JournalPlayMath.moving(player: n, to: point, in: d)
        case .defender(let i):
            guard d.defense.indices.contains(i) else { return }
            d = d.defenseMode != nil ? JournalPlayMath.nudging(defender: i, to: point, in: d, court: court)
                                     : JournalPlayMath.moving(defender: i, to: point, in: d)
        case .cone(let i): if d.cones.indices.contains(i) { d.cones[i] = point }
        case .actionEnd(let i): d = JournalPlayMath.moving(endOf: i, to: point, in: d)
        case .bend(let a, let p): d = JournalPlayMath.moving(bend: p, of: a, to: point, in: d)
        case .line(let player, var points):
            if let last = points.last, last.distance(to: point) > 0.15 { points.append(point); drag = .line(player: player, points: points) }
            return
        case .area(var points):
            if let last = points.last, last.distance(to: point) > 0.15 { points.append(point); drag = .area(points: points) }
            return
        case .areaMove(let i, let last):
            d = JournalPlayMath.moving(area: i, by: point.x - last.x, point.y - last.y, in: d)
            drag = .areaMove(i, last: point)
        case .tap, nil: return
        }
        setDiagram(d)
    }

    private func finish(at point: JournalCourtPoint, isTap: Bool, radius: Double, before: (steps: [Step], current: Int)) {
        switch drag {
        case .line(let player, let points):
            if let kind = tool.lineKind,
               let added = JournalPlayMath.adding(kind, by: player, along: points + [point], to: diagram, radius: radius,
                                                  shape: lineShape, court: court) {
                setDiagram(added)
            }
        case .area(let points):
            if isTap {
                areaTap(at: point, radius: radius)
            } else if let outline = JournalPlayMath.areaOutline(from: points + [point]) {
                var d = diagram
                d.areas.append(.init(outline: outline, owner: JournalPlayMath.areaOwner(outline, in: d)))
                setDiagram(d)
            }
        case .player, .defender, .cone, .actionEnd, .areaMove, .bend:
            // A click that didn't move changes nothing (it selected).
            if isTap { steps = before.steps }
        case .tap, nil:
            guard isTap else { return }
            tap(at: point, radius: radius)
        }
    }

    private func areaTap(at point: JournalCourtPoint, radius: Double) {
        var d = diagram
        let actor: (Int, JournalCourtPoint)? = {
            switch JournalPlayMath.hit(point, in: d, radius: radius) {
            case .player(let n)?: return d.player(n).map { (n, $0.at) }
            case .defender(let i)? where d.defenseMode == nil: return (JournalPlayDiagram.defenderActor(i), d.defense[i].at)
            case .area(let i)?: selection = .area(i); return nil
            default: return nil
            }
        }()
        guard let (owner, at) = actor else { return }
        if let ring = d.areas.lastIndex(where: { $0.owner == owner && JournalPlayMath.areaContains($0, at) }) {
            d.areas.remove(at: ring)
        } else {
            d.areas.append(.init(outline: JournalPlayMath.ring(around: at), owner: owner))
        }
        setDiagram(d)
    }

    private func tap(at point: JournalCourtPoint, radius: Double) {
        var d = diagram
        let hit = JournalPlayMath.hit(point, in: d, radius: radius)
        switch tool {
        case .player:
            if case .player? = hit { return }
            d.offense.append(.init(number: d.nextPlayerNumber, at: point))
        case .cone:
            d.cones.append(point)
        case .defender:
            if case .defender(let i)? = hit { d.defense[i].isRead.toggle() } else { d.defense.append(.init(at: point)) }
        case .ball:
            guard case .player(let n)? = hit else { return }
            if let i = d.balls.firstIndex(of: n) { d.balls.remove(at: i) } else { d.balls.append(n) }
        case .erase:
            guard let hit else { return }
            if case .player(let n) = hit {
                guard isDrill else { return }
                d = JournalPlayMath.removing(player: n, from: d)
            } else {
                d = JournalPlayMath.erasing(hit, in: d)
            }
            selection = nil
        default:
            return
        }
        setDiagram(d)
    }

    /// The drawing with the line being drawn, already as it will be kept.
    var shown: JournalPlayDiagram {
        let base = diagram
        if case .area(let points)? = drag, points.count >= 3 {
            var out = base
            out.areas.append(.init(outline: points, owner: JournalPlayMath.areaOwner(points, in: base)))
            return out
        }
        guard case .line(let player, let points)? = drag, points.count >= 2, let kind = tool.lineKind else { return base }
        var out = base
        let shape = lineShape
        if kind == .handoff {
            if let snapped = JournalPlayMath.addingHandoff(by: player, along: points, to: base, radius: 0.9, shape: shape) { return snapped }
            out.actions.append(.init(kind: .dribble, player: player, path: JournalPlayMath.shaped(points, shape), shape: shape))
        } else if kind.hasReceiver {
            out.actions.append(.init(kind: kind, player: player, path: [points[0], points[points.count - 1]]))
        } else if kind == .shot {
            let end = points[points.count - 1]
            let rim = court.baskets.min { $0.distance(to: end) < $1.distance(to: end) } ?? end
            out.actions.append(.init(kind: kind, player: player, path: [points[0], rim]))
        } else {
            out.actions.append(.init(kind: kind, player: player, path: JournalPlayMath.shaped(points, shape), shape: shape))
        }
        return out
    }

    // MARK: - The selection

    func deleteSelection() {
        guard let selection else { return }
        change(tr("Delete", "删除")) { m in
            var d = m.diagram
            switch selection {
            case .player(let n): guard m.isDrill, d.player(n) != nil else { return }; d = JournalPlayMath.removing(player: n, from: d)
            case .cone(let i): guard d.cones.indices.contains(i) else { return }; d.cones.remove(at: i)
            case .area(let i): guard d.areas.indices.contains(i) else { return }; d.areas.remove(at: i)
            case .defender(let i): guard d.defense.indices.contains(i) else { return }; d = JournalPlayMath.removing(defender: i, from: d)
            case .action(let i): guard d.actions.indices.contains(i) else { return }; d.actions.remove(at: i)
            }
            m.setDiagram(d)
            m.selection = nil
        }
    }

    /// Arrow keys: the way they point on screen (the full court is drawn turned).
    func nudgeOnScreen(_ dx: Double, _ dy: Double) {
        if JournalPlayCourt.isUpright(court) { nudge(-dy, dx) } else { nudge(dx, dy) }
    }

    private func nudge(_ dx: Double, _ dy: Double) {
        guard let selection else { return }
        change(tr("Nudge", "微调")) { m in
            var d = m.diagram
            switch selection {
            case .player(let n):
                guard let at = d.player(n)?.at else { return }
                d = JournalPlayMath.moving(player: n, to: JournalCourtPoint(at.x + dx, at.y + dy), in: d)
            case .defender(let i):
                guard d.defense.indices.contains(i) else { return }
                let at = d.defense[i].at
                let to = JournalCourtPoint(at.x + dx, at.y + dy)
                d = d.defenseMode != nil ? JournalPlayMath.nudging(defender: i, to: to, in: d, court: m.court)
                                         : JournalPlayMath.moving(defender: i, to: to, in: d)
            case .cone(let i):
                guard d.cones.indices.contains(i) else { return }
                d.cones[i].x += dx; d.cones[i].y += dy
            case .area(let i):
                guard d.areas.indices.contains(i) else { return }
                d = JournalPlayMath.moving(area: i, by: dx, dy, in: d)
            case .action: return
            }
            m.setDiagram(d)
        }
    }

    /// An edit of the step on screen's diagram from the inspector.
    func edit(_ name: String, _ body: (inout JournalPlayDiagram) -> Void) {
        change(name) { m in
            var d = m.diagram
            body(&d)
            m.setDiagram(d)
        }
    }

    private func validateSelection() {
        let d = diagram
        switch selection {
        case .player(let n)?: if d.player(n) == nil { selection = nil }
        case .defender(let i)?: if !d.defense.indices.contains(i) { selection = nil }
        case .cone(let i)?: if !d.cones.indices.contains(i) { selection = nil }
        case .area(let i)?: if !d.areas.indices.contains(i) { selection = nil }
        case .action(let i)?: if !d.actions.indices.contains(i) { selection = nil }
        case nil: break
        }
    }

    // MARK: - Every step of the part

    /// Applies a change to every step's diagram (defense mode, scheme,
    /// colour, lanes are the part's, not one step's).
    private func everyStep(_ name: String, _ body: ([JournalPlayDiagram]) -> [JournalPlayDiagram]) {
        change(name) { m in
            let applied = body(m.steps.map(\.diagram))
            for (i, d) in applied.enumerated() where m.steps.indices.contains(i) { m.steps[i].diagram = d }
            m.selection = nil
        }
    }

    var scheme: DefenseScheme { diagram.defenseScheme ?? .standard }

    func setDefense(_ mode: JournalPlayDiagram.DefenseMode?) {
        guard mode != diagram.defenseMode || (mode == nil && diagram.defense.isEmpty) else { return }
        everyStep(tr("Defense", "防守")) { JournalPlayMath.applyingDefense(mode, to: $0, court: court) }
    }

    func removeDefense() {
        guard !diagram.defense.isEmpty || diagram.defenseMode != nil else { return }
        everyStep(tr("No Defense", "无防守")) { list in
            list.map { d in
                var d = d
                d.defense = []
                d.defenseMode = nil
                d.actions.removeAll { JournalPlayDiagram.defenderIndex($0.player) != nil }
                d.areas = d.areas.map { var a = $0; if (a.owner ?? 0) < 0 { a.owner = nil }; return a }
                return d
            }
        }
    }

    func setScheme(_ body: (inout DefenseScheme) -> Void) {
        var new = scheme
        body(&new)
        guard new != scheme else { return }
        everyStep(tr("Defense Scheme", "防守方案")) { JournalPlayMath.applyingScheme(new, to: $0, court: court) }
    }

    func setDefenseColor(_ hex: String?) {
        guard hex != diagram.defenseColor else { return }
        everyStep(tr("Defense Colour", "防守颜色")) { $0.map { var d = $0; d.defenseColor = hex; return d } }
    }

    func toggleLanes() {
        let on = !diagram.lanes
        everyStep(tr("Lanes", "分道")) { $0.map { var d = $0; d.lanes = on; return d } }
    }

    func apply(_ preset: OffensePreset) {
        edit(tr("Offense Set", "进攻站位")) { d in d = JournalPlayMath.applying(preset, to: d, court: court) }
    }

    // MARK: - Annotations (D6: the ink is PencilKit data, as on the iPhone)

    /// The court takes ink instead of the tools.
    var annotating = false {
        didSet { if annotating { stopPlaying(); selection = nil; scrubSeconds = nil } }
    }
    private var inkTick = 0
    var keepsInk: Bool {
        get { _ = inkTick; return UserDefaults.standard.bool(forKey: "plays.keepAnnotations") }
        set { UserDefaults.standard.set(newValue, forKey: "plays.keepAnnotations"); inkTick += 1; onChange(drawing) }
    }
    var highlighter: Bool {
        get { _ = inkTick; return UserDefaults.standard.string(forKey: "plays.annotate.pen") == "highlighter" }
        set { UserDefaults.standard.set(newValue ? "highlighter" : "pen", forKey: "plays.annotate.pen"); inkTick += 1 }
    }
    static let penColors = ["red", "white", "yellow", "blue", "green"]
    static let highlighterColors = ["yellow", "green", "pink", "blue", "orange"]
    var inkColor: String {
        get {
            _ = inkTick
            let key = highlighter ? "plays.annotate.highlighterColor" : "plays.annotate.penColor"
            return UserDefaults.standard.string(forKey: key) ?? (highlighter ? "yellow" : "red")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: highlighter ? "plays.annotate.highlighterColor" : "plays.annotate.penColor")
            inkTick += 1
        }
    }

    static func nsColor(_ name: String) -> NSColor {
        switch name {
        case "white": .white
        case "yellow": .systemYellow
        case "blue": .systemBlue
        case "green": .systemGreen
        case "pink": .systemPink
        case "orange": .systemOrange
        default: .systemRed
        }
    }

    /// One stroke drawn over the court (points in the court view, `width` its
    /// width) joins this step's ink — one undo step.
    func addInk(_ points: [CGPoint], width: CGFloat) {
        guard points.count >= 2, width > 0 else { return }
        let s = JournalPlayCourt.scale(court, width: width)
        var ink = PlayInkImages.drawing(diagram.ink, scale: s)
        let color = Self.nsColor(inkColor)
        let tool = highlighter ? PKInk(.marker, color: color.withAlphaComponent(0.55)) : PKInk(.pen, color: color)
        let size = CGSize(width: highlighter ? 26 : 5, height: highlighter ? 26 : 5)
        let stroke = PKStroke(ink: tool, path: PKStrokePath(controlPoints: points.enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) * 0.016, size: size, opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }, creationDate: .now))
        ink.strokes.append(stroke)
        let data = PlayInkImages.data(ink, scale: s)
        edit(tr("Annotation", "标注")) { $0.ink = data }
    }

    func clearInk() {
        guard diagram.ink != nil else { return }
        edit(tr("Clear Annotations", "清除标注")) { $0.ink = nil }
    }

    // MARK: - Playback in place

    var durations: [Double] { steps.map { PlayScrub.duration($0.diagram) } }
    var isPlaying: Bool { playStart != nil }

    func togglePlay() { isPlaying ? stopPlaying() : play() }

    func play() {
        scrubSeconds = nil
        selection = nil
        playFrom = current >= steps.count - 1 && steps.count > 1 ? 0 : current
        playStart = .now
    }

    func stopPlaying() {
        guard playStart != nil else { return }
        playStart = nil
    }

    /// Where playback is at `date`: the step and how far through it; nil when over.
    func playback(at date: Date) -> (index: Int, t: Double)? {
        guard let playStart else { return nil }
        let d = durations
        let elapsed = date.timeIntervalSince(playStart) + PlayScrub.start(of: playFrom, d)
        let total = d.reduce(0, +)
        if elapsed > total + 0.6 { return nil }
        return PlayScrub.locate(min(elapsed, total), d)
    }

    /// Playback reached the end: back to drawing, on the last step.
    func playbackEnded() {
        playStart = nil
        current = steps.count - 1
    }

    func scrub(to seconds: Double) {
        stopPlaying()
        drag = nil
        selection = nil
        let (i, _) = PlayScrub.locate(seconds, durations)
        if steps.indices.contains(i) { current = i }
        scrubSeconds = seconds
    }

    var scrubFrame: JournalPlayMath.PlayFrame? {
        guard let scrubSeconds else { return nil }
        let (_, t) = PlayScrub.locate(scrubSeconds, durations)
        return JournalPlayMath.frame(diagram, at: t, court: court)
    }
}
