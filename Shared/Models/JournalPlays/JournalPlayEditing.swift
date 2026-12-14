import Foundation

// The rules of drawing a play: where a new play starts, what a touch hits,
// how a finger's path becomes a cut or a pass, and what moves with a player.
// Pure functions on `JournalPlayDiagram`, in metres; the editor only converts
// points and calls these.

nonisolated extension JournalPlayMath {
    /// A new play's first step: five out on the half court (1 at the top,
    /// 2 and 3 on the wings, 4 and 5 in the corners), or the five spread
    /// in the back court, 1 with the ball, on the full court.
    static func defaultAlignment(_ court: JournalCourtKind) -> JournalPlayDiagram {
        switch court {
        case .half:
            JournalPlayDiagram(offense: [
                .init(number: 1, at: JournalCourtPoint(7.5, 9.6)), .init(number: 2, at: JournalCourtPoint(12.6, 6.6)),
                .init(number: 3, at: JournalCourtPoint(2.4, 6.6)), .init(number: 4, at: JournalCourtPoint(13.9, 1.2)),
                .init(number: 5, at: JournalCourtPoint(1.1, 1.2)),
            ], ball: 1)
        case .full:
            JournalPlayDiagram(offense: [
                .init(number: 1, at: JournalCourtPoint(5.5, 7.5)), .init(number: 2, at: JournalCourtPoint(9, 13)),
                .init(number: 3, at: JournalCourtPoint(9, 2)), .init(number: 4, at: JournalCourtPoint(3, 9.5)),
                .init(number: 5, at: JournalCourtPoint(3, 5.5)),
            ], ball: 1)
        }
    }

    /// The same drawing on the other court. Half court to full court: the
    /// baseline goes to the right (full x = 28 − half y, full y = half x),
    /// and back.
    static func converted(_ diagram: JournalPlayDiagram, from: JournalCourtKind, to: JournalCourtKind) -> JournalPlayDiagram {
        guard from != to else { return diagram }
        let map: (JournalCourtPoint) -> JournalCourtPoint = to == .full
            ? { JournalCourtPoint(28 - $0.y, $0.x) }
            : { JournalCourtPoint($0.y, 28 - $0.x) }
        var out = diagram
        out.offense = diagram.offense.map { .init(number: $0.number, at: map($0.at)) }
        // A nudge is a vector: turned with the court, not moved.
        let turn: (JournalCourtPoint) -> JournalCourtPoint = to == .full
            ? { JournalCourtPoint(-$0.y, $0.x) } : { JournalCourtPoint($0.y, -$0.x) }
        out.defense = diagram.defense.map { var d = $0; d.at = map($0.at); d.nudge = $0.nudge.map(turn); return d }
        out.actions = diagram.actions.map { .init(kind: $0.kind, player: $0.player, path: $0.path.map(map),
                                                  receiver: $0.receiver, shape: $0.shape, highlight: $0.highlight) }
        out.notes = diagram.notes.map { .init(text: $0.text, at: map($0.at)) }
        out.cones = diagram.cones.map(map)
        out.areas = diagram.areas.map { .init(outline: $0.outline.map(map), owner: $0.owner) }
        return out
    }

    // MARK: - Paths

    /// A finger's path as a few bend points (Ramer–Douglas–Peucker): keeps
    /// the ends and any point further than `tolerance` metres from the
    /// line, at most `maxPoints`.
    static func simplified(_ points: [JournalCourtPoint], tolerance: Double = 0.4, maxPoints: Int = 5) -> [JournalCourtPoint] {
        guard points.count > 2 else { return points }
        var tolerance = tolerance
        var result = douglasPeucker(points, tolerance)
        while result.count > maxPoints {
            tolerance *= 1.5
            result = douglasPeucker(points, tolerance)
        }
        return result
    }

    private static func douglasPeucker(_ points: [JournalCourtPoint], _ tolerance: Double) -> [JournalCourtPoint] {
        guard points.count > 2, let first = points.first, let last = points.last else { return points }
        var farthest = 0, distance = 0.0
        for i in 1..<(points.count - 1) {
            let d = distanceToSegment(points[i], first, last)
            if d > distance { (farthest, distance) = (i, d) }
        }
        guard distance > tolerance else { return [first, last] }
        let left = douglasPeucker(Array(points[...farthest]), tolerance)
        let right = douglasPeucker(Array(points[farthest...]), tolerance)
        return left.dropLast() + right
    }

    static func distanceToSegment(_ p: JournalCourtPoint, _ a: JournalCourtPoint, _ b: JournalCourtPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = dx * dx + dy * dy
        guard length > 0 else { return p.distance(to: a) }
        let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / length, 0), 1)
        return p.distance(to: JournalCourtPoint(a.x + t * dx, a.y + t * dy))
    }

    /// A finger's path as the line it means. Straight: one segment, with a
    /// corner only where the hand clearly turned (over a metre off the
    /// line) — at most two. Curved: one or two bends, drawn as a smooth
    /// curve, so the hand's shake never reaches the drawing.
    static func shaped(_ points: [JournalCourtPoint], _ shape: JournalPlayDiagram.PathShape) -> [JournalCourtPoint] {
        switch shape {
        case .straight: simplified(points, tolerance: 1.0, maxPoints: 3)
        case .curved: simplified(points, tolerance: 0.7, maxPoints: 4)
        }
    }

    /// The line as it is drawn, in metres: the bend points for a straight
    /// line, else the smooth curve through them (Catmull-Rom, as the
    /// diagram draws it), sampled. Playback and touches follow this.
    static func drawnPath(_ action: JournalPlayDiagram.Action) -> [JournalCourtPoint] {
        let p = action.path
        guard !action.isStraight else { return p }
        var out = [p[0]]
        // The same curve JournalPlayDiagramView.smooth draws: interior
        // tangents Catmull-Rom, the ends the parabola through three points.
        let n = p.count - 1
        func tangent(_ i: Int) -> (Double, Double) {
            if i == 0 { return (-1.5 * p[0].x + 2 * p[1].x - 0.5 * p[2].x, -1.5 * p[0].y + 2 * p[1].y - 0.5 * p[2].y) }
            if i == n { return (1.5 * p[n].x - 2 * p[n - 1].x + 0.5 * p[n - 2].x, 1.5 * p[n].y - 2 * p[n - 1].y + 0.5 * p[n - 2].y) }
            return ((p[i + 1].x - p[i - 1].x) / 2, (p[i + 1].y - p[i - 1].y) / 2)
        }
        for i in 0..<n {
            let p1 = p[i], p2 = p[i + 1], t1 = tangent(i), t2 = tangent(i + 1)
            let c1 = JournalCourtPoint(p1.x + t1.0 / 3, p1.y + t1.1 / 3)
            let c2 = JournalCourtPoint(p2.x - t2.0 / 3, p2.y - t2.1 / 3)
            for k in 1...12 {
                let t = Double(k) / 12, u = 1 - t
                out.append(JournalCourtPoint(
                    u * u * u * p1.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p2.x,
                    u * u * u * p1.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p2.y))
            }
        }
        return out
    }

    static func length(of path: [JournalCourtPoint]) -> Double {
        zip(path, path.dropFirst()).map { $0.distance(to: $1) }.reduce(0, +)
    }

    /// Shorter than this, a drag is a tap, not a line.
    static let shortestAction = 0.8

    // MARK: - Touches

    enum PlayHit: Equatable, Sendable {
        case player(Int)
        case defender(Int)
        /// A cone (drill drawings).
        case cone(Int)
        /// An area a player covers (lowest: a touch inside it picks it only
        /// when nothing else is there).
        case area(Int)
        /// The end of an action's path (its dashed ring, for a move).
        case actionEnd(Int)
        /// A bend point inside a line: action, point.
        case actionBend(Int, Int)
        case action(Int)
        case note(Int)
    }

    /// What a touch at `point` lands on, nearest first within `radius`
    /// metres: players, defenders, cones, the ends of lines, lines, notes. Of two
    /// on the same spot, the one drawn on top (the later one).
    static func hit(_ point: JournalCourtPoint, in diagram: JournalPlayDiagram, radius: Double) -> PlayHit? {
        func nearest<T>(_ items: [T], _ distance: (T) -> Double) -> Int? {
            items.indices.reversed().map { ($0, distance(items[$0])) }.filter { $0.1 <= radius }
                .min { $0.1 < $1.1 }?.0
        }
        if let i = nearest(diagram.offense, { $0.at.distance(to: point) }) { return .player(diagram.offense[i].number) }
        if let i = nearest(diagram.defense, { $0.at.distance(to: point) }) { return .defender(i) }
        if let i = nearest(diagram.cones, { $0.distance(to: point) }) { return .cone(i) }
        let moves = diagram.actions.indices.filter { diagram.actions[$0].kind.movesPlayer }
        if let i = nearest(moves, { diagram.actions[$0].path.last?.distance(to: point) ?? .infinity }) {
            return .actionEnd(moves[i])
        }
        let bends = diagram.actions.indices.flatMap { a in
            diagram.actions[a].path.indices.dropFirst().dropLast().map { (a, $0) }
        }
        if let i = nearest(bends, { diagram.actions[$0.0].path[$0.1].distance(to: point) }) {
            return .actionBend(bends[i].0, bends[i].1)
        }
        if let i = nearest(diagram.actions, { action in
            let drawn = drawnPath(action)
            return zip(drawn, drawn.dropFirst()).map { distanceToSegment(point, $0, $1) }.min() ?? .infinity
        }) { return .action(i) }
        if let i = nearest(diagram.notes, { $0.at.distance(to: point) }) { return .note(i) }
        if let i = diagram.areas.indices.last(where: { areaContains(diagram.areas[$0], point) }) { return .area(i) }
        return nil
    }

    /// The player a line drawn from `point` belongs to: the one whose
    /// current end (after their earlier moves) or start is nearest, and
    /// where the new line starts (always their current end, so a screen
    /// can be followed by a roll).
    /// With `defenders`, a defender is a starting point too (his actor
    /// number, see `JournalPlayDiagram.defenderActor`) — only while the
    /// defense is drawn by hand; an offensive player wins a tie.
    static func lineStart(at point: JournalCourtPoint, in diagram: JournalPlayDiagram, radius: Double,
                          defenders: Bool = false) -> (player: Int, from: JournalCourtPoint)? {
        let candidates = diagram.offense.compactMap { player -> (Int, JournalCourtPoint, Double)? in
            guard let end = endPosition(of: player.number, in: diagram) else { return nil }
            let d = min(end.distance(to: point), player.at.distance(to: point))
            return d <= radius ? (player.number, end, d) : nil
        }
        if let best = candidates.min(by: { $0.2 < $1.2 }) { return (best.0, best.1) }
        guard defenders, diagram.defenseMode == nil else { return nil }
        let guarding = diagram.defense.indices.compactMap { i -> (Int, JournalCourtPoint, Double)? in
            let actor = JournalPlayDiagram.defenderActor(i)
            guard let end = endPosition(of: actor, in: diagram) else { return nil }
            let d = min(end.distance(to: point), diagram.defense[i].at.distance(to: point))
            return d <= radius ? (actor, end, d) : nil
        }
        return guarding.min { $0.2 < $1.2 }.map { ($0.0, $0.1) }
    }

    /// A drawn line added to the step: a cut, dribble or screen along the
    /// finger's path (simplified), or a pass from the passer to whoever is
    /// nearest the finger's end, snapped to them. `nil` when the line is a
    /// tap, or a pass ends on no teammate.
    static func adding(_ kind: JournalPlayDiagram.ActionKind, by player: Int, along points: [JournalCourtPoint],
                       to diagram: JournalPlayDiagram, radius: Double,
                       shape: JournalPlayDiagram.PathShape = .straight,
                       court: JournalCourtKind = .half) -> JournalPlayDiagram? {
        guard let start = points.first, let end = points.last else { return nil }
        var out = diagram
        if kind == .shot {
            // A shot always ends in the rim: the basket nearest the release.
            guard let rim = court.baskets.min(by: { $0.distance(to: end) < $1.distance(to: end) }),
                  start.distance(to: rim) >= shortestAction else { return nil }
            out.actions.append(.init(kind: .shot, player: player, path: [start, rim]))
            return out
        }
        if kind == .handoff {
            return addingHandoff(by: player, along: points, to: diagram, radius: radius, shape: shape)
        }
        if kind.hasReceiver {
            let receivers = diagram.offense.filter { $0.number != player }.compactMap { other -> (Int, JournalCourtPoint)? in
                endPosition(of: other.number, in: diagram).map { (other.number, $0) }
            }
            guard let (receiver, at) = receivers.min(by: { $0.1.distance(to: end) < $1.1.distance(to: end) }),
                  at.distance(to: end) <= radius * 2, start.distance(to: at) >= shortestAction else { return nil }
            out.actions.append(.init(kind: kind, player: player, path: [start, at], receiver: receiver))
            return out
        }
        let path = shaped(points, shape)
        guard length(of: path) >= shortestAction else { return nil }
        out.actions.append(.init(kind: kind, player: player, path: path, shape: shape))
        return out
    }

    /// Where a dribble hand-off's handler stops: this far from the receiver
    /// (two circles and the hand-off mark between them).
    static let handoffGap = 1.9

    /// The hand-off tool (12 November 2026, Luther: "add a dribble hand-off
    /// tool, let it replace the existing hand-off or make them work
    /// together"): drawn to a teammate from more than `handoffGap` + 0.3 m
    /// away it is a DRIBBLE HAND-OFF — the handler dribbles along the drawn
    /// line to `handoffGap` short of him, then hands off; closer, a plain
    /// hand-off. The receiver is whoever is nearest the finger's end.
    static func addingHandoff(by player: Int, along points: [JournalCourtPoint], to diagram: JournalPlayDiagram,
                              radius: Double, shape: JournalPlayDiagram.PathShape = .straight) -> JournalPlayDiagram? {
        guard let start = points.first, let end = points.last else { return nil }
        let receivers = diagram.offense.filter { $0.number != player }.compactMap { other -> (Int, JournalCourtPoint)? in
            endPosition(of: other.number, in: diagram).map { (other.number, $0) }
        }
        guard let (receiver, at) = receivers.min(by: { $0.1.distance(to: end) < $1.1.distance(to: end) }),
              at.distance(to: end) <= radius * 2, start.distance(to: at) >= shortestAction else { return nil }
        var out = diagram
        var from = start
        if start.distance(to: at) > handoffGap + 0.3 {
            // The dribble: the drawn stroke, ending handoffGap short of the
            // receiver, on the side it arrives from.
            var stroke = points.filter { $0.distance(to: at) > handoffGap }
            let last = stroke.last ?? start
            let d = max(last.distance(to: at), 0.01)
            let stop = JournalCourtPoint(at.x + (last.x - at.x) / d * handoffGap, at.y + (last.y - at.y) / d * handoffGap)
            stroke.append(stop)
            if stroke.count < 2 { stroke.insert(start, at: 0) }
            let path = shaped(stroke, shape)
            if length(of: path) >= shortestAction {
                out.actions.append(.init(kind: .dribble, player: player, path: path, shape: shape))
                from = path.last ?? stop
            }
        }
        out.actions.append(.init(kind: .handoff, player: player, path: [from, at], receiver: receiver))
        return out
    }

    /// A line turned straight or curved. Straight runs start to end; curved
    /// gets a gentle bend at its middle (a fifth of its length to the
    /// side) when it has none, to drag into the curve wanted.
    static func toggledShape(of index: Int, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.actions.indices.contains(index), diagram.actions[index].kind.movesPlayer,
              let first = diagram.actions[index].path.first, let last = diagram.actions[index].path.last else { return diagram }
        var out = diagram
        if diagram.actions[index].isStraight {
            if diagram.actions[index].path.count == 2 {
                let dx = last.x - first.x, dy = last.y - first.y
                let length = (dx * dx + dy * dy).squareRoot()
                guard length > 0 else { return diagram }
                let off = max(0.6, length * 0.2)
                out.actions[index].path.insert(JournalCourtPoint((first.x + last.x) / 2 - dy / length * off,
                                                                 (first.y + last.y) / 2 + dx / length * off), at: 1)
            }
            out.actions[index].shape = .curved
        } else {
            out.actions[index].path = [first, last]
            out.actions[index].shape = .straight
        }
        return out
    }

    /// A bend point inside a line dragged to `point`.
    static func moving(bend point: Int, of index: Int, to at: JournalCourtPoint, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.actions.indices.contains(index),
              diagram.actions[index].path.indices.dropFirst().dropLast().contains(point) else { return diagram }
        var out = diagram
        out.actions[index].path[point] = at
        return out
    }

    // MARK: - Changes

    /// A player dragged to `point`. Lines that start where they stood
    /// start from the new spot, and passes to them land there.
    static func moving(player number: Int, to point: JournalCourtPoint, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard let index = diagram.offense.firstIndex(where: { $0.number == number }) else { return diagram }
        let old = diagram.offense[index].at
        var out = diagram
        out.offense[index].at = point
        out.actions = diagram.actions.map { action in
            var action = action
            if action.player == number, action.path.first.map({ $0.distance(to: old) < 0.05 }) == true {
                action.path[0] = point
            }
            if action.kind.hasReceiver, action.receiver == number,
               let last = action.path.last, last.distance(to: old) < 0.05 {
                action.path[action.path.count - 1] = point
            }
            return action
        }
        return out
    }

    /// A hand-drawn defender dragged to `point`: his own line starting where
    /// he stood starts from the new spot.
    static func moving(defender index: Int, to point: JournalCourtPoint, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.defense.indices.contains(index) else { return diagram }
        let old = diagram.defense[index].at
        let actor = JournalPlayDiagram.defenderActor(index)
        var out = diagram
        out.defense[index].at = point
        for i in out.actions.indices where out.actions[i].player == actor
            && out.actions[i].path.first.map({ $0.distance(to: old) < 0.05 }) == true {
            out.actions[i].path[0] = point
        }
        return out
    }

    /// A defender taken off: his lines go with him, and the defenders after
    /// him keep their lines (their actor numbers move up one).
    static func removing(defender index: Int, from diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.defense.indices.contains(index) else { return diagram }
        var out = diagram
        out.defense.remove(at: index)
        out.actions = diagram.actions.compactMap { action in
            guard let i = JournalPlayDiagram.defenderIndex(action.player) else { return action }
            if i == index { return nil }
            var moved = action
            if i > index { moved.player = JournalPlayDiagram.defenderActor(i - 1) }
            return moved
        }
        // His areas become nobody's; the later defenders keep theirs.
        out.areas = diagram.areas.map { area in
            guard let owner = area.owner, let i = JournalPlayDiagram.defenderIndex(owner) else { return area }
            var a = area
            a.owner = i == index ? nil : (i > index ? JournalPlayDiagram.defenderActor(i - 1) : owner)
            return a
        }
        return out
    }

    /// The end of a line dragged to `point`: the player's later lines
    /// start there, and passes to or from that spot follow.
    static func moving(endOf index: Int, to point: JournalCourtPoint, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.actions.indices.contains(index), let old = diagram.actions[index].path.last else { return diagram }
        let player = diagram.actions[index].player
        var out = diagram
        out.actions[index].path[out.actions[index].path.count - 1] = point
        for i in out.actions.indices where i != index {
            let action = out.actions[i]
            let fromHere = action.path.first.map { $0.distance(to: old) < 0.05 } == true
            let toHere = action.path.last.map { $0.distance(to: old) < 0.05 } == true
            if fromHere, action.player == player { out.actions[i].path[0] = point }
            if toHere, action.kind.hasReceiver, action.receiver == player {
                out.actions[i].path[action.path.count - 1] = point
            }
        }
        return out
    }

    /// A step changed from `old` to `new`: in the step after it (`next`),
    /// everyone who still starts where the old step left them starts where
    /// the new one leaves them, with their lines (8 Dec 2026, Luther: "if I
    /// change where 5 is ending his cut on layer one, 5's start on the next
    /// layer should be where it ended"). A player the coach placed somewhere
    /// else in the next step keeps that spot. Hand-drawn defenders who cut
    /// follow the same way; an auto defense is placed again.
    static func carryingMoves(from old: JournalPlayDiagram, to new: JournalPlayDiagram,
                              into next: JournalPlayDiagram, court: JournalCourtKind = .half) -> JournalPlayDiagram {
        var out = next
        for player in new.offense {
            guard let oldEnd = endPosition(of: player.number, in: old),
                  let newEnd = endPosition(of: player.number, in: new),
                  oldEnd.distance(to: newEnd) > 0.0001,
                  let start = out.offense.first(where: { $0.number == player.number })?.at,
                  start.distance(to: oldEnd) < 0.05 else { continue }
            out = moving(player: player.number, to: newEnd, in: out)
        }
        if old.defenseMode == nil, new.defenseMode == nil, out.defenseMode == nil {
            for i in new.defense.indices where old.defense.indices.contains(i) && out.defense.indices.contains(i) {
                let actor = JournalPlayDiagram.defenderActor(i)
                let oldEnd = endPosition(of: actor, in: old) ?? old.defense[i].at
                let newEnd = endPosition(of: actor, in: new) ?? new.defense[i].at
                guard oldEnd.distance(to: newEnd) > 0.0001,
                      out.defense[i].at.distance(to: oldEnd) < 0.05 else { continue }
                out = moving(defender: i, to: newEnd, in: out)
            }
        }
        guard out != next else { return next }
        return placingDefense(out, court: court)
    }

    /// `carryingMoves` down a whole run of steps: each changed step hands
    /// its new ends to the one after, until a step comes out unchanged.
    static func carryingMoves(from old: JournalPlayDiagram, to new: JournalPlayDiagram,
                              through later: [JournalPlayDiagram], court: JournalCourtKind = .half) -> [JournalPlayDiagram] {
        var result = later
        var before = old, after = new
        for i in later.indices {
            let carried = carryingMoves(from: before, to: after, into: later[i], court: court)
            if carried == later[i] { break }
            result[i] = carried
            before = later[i]
            after = carried
        }
        return result
    }

    /// Takes away what was hit: a line, a defender, a cone or a note.
    /// Players stay (a play always has five; a drill drawing removes one
    /// with `removing(player:)`); a player's own lines are erased one by one.
    static func erasing(_ hit: PlayHit, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        var out = diagram
        switch hit {
        case .player: break
        case .defender(let i): out = removing(defender: i, from: out)
        case .cone(let i): if out.cones.indices.contains(i) { out.cones.remove(at: i) }
        case .area(let i): if out.areas.indices.contains(i) { out.areas.remove(at: i) }
        case .action(let i), .actionEnd(let i), .actionBend(let i, _):
            if out.actions.indices.contains(i) { out.actions.remove(at: i) }
        case .note(let i): if out.notes.indices.contains(i) { out.notes.remove(at: i) }
        }
        return out
    }

    /// A player taken off the court (drill drawings): their lines, the
    /// passes thrown to them and their ball go with them. The others keep
    /// their numbers.
    static func removing(player number: Int, from diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        var out = diagram
        out.offense.removeAll { $0.number == number }
        out.actions.removeAll { $0.player == number || ($0.kind.hasReceiver && $0.receiver == number) }
        out.balls.removeAll { $0 == number }
        for i in out.areas.indices where out.areas[i].owner == number { out.areas[i].owner = nil }
        return out
    }
}
