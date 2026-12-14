import Foundation

// AREAS (30 Nov 2026, Luther: "zones as in areas that a player covers … a
// tool that highlights in a sophisticated and thoughtful way, that means what
// it shows without being a nuisance and distraction").
//
// An area is drawn by hand — a loop around the floor someone covers — or by
// a tap on a player (a ring of `ringRadius` around them). It belongs to the
// player or defender standing in it (nearest its middle), else to nobody.
// The geometry here is pure; the editor and the court view call it.
nonisolated extension JournalPlayMath {
    typealias Area = JournalPlayDiagram.Area

    /// A tap on a player: the floor within this of them.
    static let ringRadius = 2.4
    /// A loop smaller across than this is a slip, not an area.
    static let smallestArea = 1.2

    /// Is `point` inside the area's outline (even–odd)?
    static func areaContains(_ area: Area, _ point: JournalCourtPoint) -> Bool {
        let p = area.outline
        guard p.count >= 3 else { return false }
        var inside = false
        var j = p.count - 1
        for i in p.indices {
            let a = p[i], b = p[j]
            if (a.y > point.y) != (b.y > point.y),
               point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func centroid(_ outline: [JournalCourtPoint]) -> JournalCourtPoint {
        guard !outline.isEmpty else { return JournalCourtPoint(0, 0) }
        let n = Double(outline.count)
        return JournalCourtPoint(outline.map(\.x).reduce(0, +) / n, outline.map(\.y).reduce(0, +) / n)
    }

    /// A hand-drawn loop as a calm outline: points evenly spaced along it
    /// (`count` of them), so the shake of the hand smooths out when it is
    /// drawn through them as one closed curve. Nil for a slip.
    static func areaOutline(from stroke: [JournalCourtPoint], count: Int = 14) -> [JournalCourtPoint]? {
        guard stroke.count >= 4 else { return nil }
        let xs = stroke.map(\.x), ys = stroke.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max(),
              max(maxX - minX, maxY - minY) >= smallestArea else { return nil }
        let loop = stroke + [stroke[0]]
        let lengths = zip(loop, loop.dropFirst()).map { $0.distance(to: $1) }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return nil }
        var out: [JournalCourtPoint] = []
        var segment = 0, walked = 0.0
        for k in 0..<count {
            let target = total * Double(k) / Double(count)
            while segment < lengths.count - 1, walked + lengths[segment] < target {
                walked += lengths[segment]
                segment += 1
            }
            let a = loop[segment], b = loop[segment + 1]
            let t = lengths[segment] > 0 ? (target - walked) / lengths[segment] : 0
            out.append(JournalCourtPoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t))
        }
        return out
    }

    /// A round area around `center`.
    static func ring(around center: JournalCourtPoint, radius: Double = ringRadius, count: Int = 12) -> [JournalCourtPoint] {
        (0..<count).map { k in
            let a = Double(k) / Double(count) * 2 * .pi
            return JournalCourtPoint(center.x + radius * cos(a), center.y + radius * sin(a))
        }
    }

    /// Who covers an outline: the player or defender standing inside it
    /// nearest its middle (an offensive number, or a defender's actor
    /// number); nobody when no one stands in it.
    static func areaOwner(_ outline: [JournalCourtPoint], in diagram: JournalPlayDiagram) -> Int? {
        let area = Area(outline: outline, owner: nil)
        let middle = centroid(outline)
        var candidates: [(Int, JournalCourtPoint)] = diagram.offense.map { ($0.number, $0.at) }
        if diagram.defenseMode == nil {
            candidates += diagram.defense.indices.map { (JournalPlayDiagram.defenderActor($0), diagram.defense[$0].at) }
        }
        return candidates.filter { areaContains(area, $0.1) }
            .min { $0.1.distance(to: middle) < $1.1.distance(to: middle) }?.0
    }

    /// The area at `index` moved by (dx, dy).
    static func moving(area index: Int, by dx: Double, _ dy: Double, in diagram: JournalPlayDiagram) -> JournalPlayDiagram {
        guard diagram.areas.indices.contains(index) else { return diagram }
        var out = diagram
        out.areas[index].outline = diagram.areas[index].outline.map { JournalCourtPoint($0.x + dx, $0.y + dy) }
        return out
    }
}
