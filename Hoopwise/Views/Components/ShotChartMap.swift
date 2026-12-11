import SwiftUI

// THE SHOT CHART (21 Nov 2026, Luther: "this type of map … tap on a zone,
// enter numbers, the app calculates the percentage per student … useful and
// practical to show athletes"). Ten zones on a FIBA half court drawn in
// METRES, basket at the bottom as in a broadcast chart: at the rim, four
// mid-range (left baseline, left elbow, right elbow, right baseline), five
// threes (left corner, left wing, top, right wing, right corner). Zone order
// = ShootingDrill.shotChart's spots. Each zone is shaded by its percentage —
// absolute bands, or hot / cold against the athlete's own average — with
// the number on it; a zone can be tapped.

enum ShotChartColour: String, CaseIterable {
    case bands, ownAverage
    func title(chinese: Bool) -> String {
        switch self {
        case .bands: chinese ? "命中率" : "By %"
        case .ownAverage: chinese ? "对比自身平均" : "Vs own average"
        }
    }
}

struct ShotZoneValue: Hashable {
    var made: Double
    var attempted: Double
    var share: Double { attempted > 0 ? made / attempted : 0 }
}

enum ShotChartGeometry {
    static let width = 15.0, depth = 10.0
    static let rim = CGPoint(x: 0, y: 1.575)
    static let arc = 6.75, cornerX = 6.6
    static var cornerTop: Double { rim.y + (arc * arc - cornerX * cornerX).squareRoot() }
    static let rimZoneRadius = 2.5
    static var aspect: CGFloat { width / depth }

    /// Court metres → view points (basket at the bottom).
    static func transform(in rect: CGRect) -> CGAffineTransform {
        let s = min(rect.width / width, rect.height / depth)
        let ox = rect.midX - width * s / 2, oy = rect.midY - depth * s / 2
        return CGAffineTransform(a: s, b: 0, c: 0, d: -s, tx: ox + 7.5 * s, ty: oy + depth * s)
    }

    private static func sector(_ a0: Double, _ a1: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: rim)
        p.addLine(to: CGPoint(x: rim.x + 40 * cos(a0 * .pi / 180), y: rim.y + 40 * sin(a0 * .pi / 180)))
        p.addArc(center: rim, radius: 40, startAngle: a0 * .pi / 180, endAngle: a1 * .pi / 180, clockwise: false)
        p.closeSubpath()
        return p
    }

    static var court: CGPath { CGPath(rect: CGRect(x: -7.5, y: 0, width: width, height: depth), transform: nil) }

    static var threeInsideArea: CGPath { threeInside }

    private static var threeInside: CGPath {
        let p = CGMutablePath()
        let yc = cornerTop
        let start = atan2(yc - rim.y, -cornerX), end = atan2(yc - rim.y, cornerX)
        p.move(to: CGPoint(x: -cornerX, y: 0))
        p.addLine(to: CGPoint(x: -cornerX, y: yc))
        p.addArc(center: rim, radius: arc, startAngle: start, endAngle: end, clockwise: true)
        p.addLine(to: CGPoint(x: cornerX, y: 0))
        p.closeSubpath()
        return p
    }

    static var rimDisc: CGPath {
        CGPath(ellipseIn: CGRect(x: rim.x - rimZoneRadius, y: rim.y - rimZoneRadius,
                                 width: rimZoneRadius * 2, height: rimZoneRadius * 2), transform: nil)
            .intersection(court)
    }

    /// Everything outside the arc (the three-point area).
    static var outside: CGPath { court.subtracting(threeInside) }

    /// The ten zones in court metres.
    static let zones: [CGPath] = {
        let mid = threeInside.subtracting(rimDisc)
        let leftCornerBox = CGPath(rect: CGRect(x: -7.5, y: 0, width: 7.5 - cornerX, height: cornerTop), transform: nil)
        let rightCornerBox = CGPath(rect: CGRect(x: cornerX, y: 0, width: 7.5 - cornerX, height: cornerTop), transform: nil)
        let above = outside.subtracting(leftCornerBox).subtracting(rightCornerBox)
        return [
            rimDisc,
            mid.intersection(sector(135, 270)),      // left baseline
            mid.intersection(sector(90, 135)),       // left elbow
            mid.intersection(sector(45, 90)),        // right elbow
            mid.intersection(sector(-90, 45)),       // right baseline
            outside.intersection(leftCornerBox),
            above.intersection(sector(120, 270)),    // left wing
            above.intersection(sector(60, 120)),     // top
            above.intersection(sector(-90, 60)),     // right wing
            outside.intersection(rightCornerBox),
        ]
    }()

    /// 5-Spot Twos: five spots inside the arc — corner (baseline), wing, top
    /// — the rim's circle left out (it is no spot of the drill).
    static let twoZones: [CGPath] = {
        let inside = threeInside.subtracting(rimDisc)
        return [
            inside.intersection(sector(150, 270)),
            inside.intersection(sector(108, 150)),
            inside.intersection(sector(72, 108)),
            inside.intersection(sector(30, 72)),
            inside.intersection(sector(-90, 30)),
        ]
    }()

    /// Where each zone's number sits (metres), and its rotation.
    static let labels: [(CGPoint, Double)] = [
        (CGPoint(x: 0, y: 1.0), 0),
        (CGPoint(x: -4.7, y: 1.6), 0), (CGPoint(x: -2.4, y: 4.9), 0),
        (CGPoint(x: 2.4, y: 4.9), 0), (CGPoint(x: 4.7, y: 1.6), 0),
        (CGPoint(x: -7.05, y: 1.45), -90), (CGPoint(x: -6.1, y: 6.9), 0),
        (CGPoint(x: 0, y: 9.15), 0), (CGPoint(x: 6.1, y: 6.9), 0),
        (CGPoint(x: 7.05, y: 1.45), 90),
    ]

    static let twoLabels: [(CGPoint, Double)] = [
        (CGPoint(x: -4.9, y: 1.7), 0), (CGPoint(x: -3.6, y: 5.0), 0),
        (CGPoint(x: 0, y: 7.0), 0),
        (CGPoint(x: 3.6, y: 5.0), 0), (CGPoint(x: 4.9, y: 1.7), 0),
    ]

    /// The court's own lines, drawn over the zones.
    static var lines: CGPath {
        let p = CGMutablePath()
        p.addRect(CGRect(x: -2.45, y: 0, width: 4.9, height: 5.8))                   // lane
        p.addEllipse(in: CGRect(x: -1.8, y: 5.8 - 1.8, width: 3.6, height: 3.6))     // FT circle
        p.move(to: CGPoint(x: -0.9, y: 1.2)); p.addLine(to: CGPoint(x: 0.9, y: 1.2)) // backboard
        p.addEllipse(in: CGRect(x: -0.225, y: rim.y - 0.225, width: 0.45, height: 0.45))
        return p
    }
}

/// Which zones a map draws (11 Dec 2026): the ten-zone shot chart, or a
/// five-spot drill's own five — threes behind the arc, twos inside it — with
/// the rest of the floor drawn quiet behind them.
enum ShotChartLayout: String, Hashable {
    case full, twos, threes

    var count: Int { self == .full ? 10 : 5 }

    var zones: [CGPath] {
        switch self {
        case .full: ShotChartGeometry.zones
        case .threes: Array(ShotChartGeometry.zones[5...9])
        case .twos: ShotChartGeometry.twoZones
        }
    }

    var labels: [(CGPoint, Double)] {
        switch self {
        case .full: ShotChartGeometry.labels
        case .threes: Array(ShotChartGeometry.labels[5...9])
        case .twos: ShotChartGeometry.twoLabels
        }
    }

    /// The floor that is not this drill's: drawn quiet, never tapped.
    var backdrop: CGPath? {
        switch self {
        case .full: nil
        case .threes: ShotChartGeometry.threeInsideArea
        case .twos: ShotChartGeometry.outside.union(ShotChartGeometry.rimDisc)
        }
    }

    /// A corner zone: narrow, its number turned and without the counts.
    func isCorner(_ i: Int) -> Bool {
        switch self {
        case .full: i == 5 || i == 9
        case .threes: i == 0 || i == 4
        case .twos: false
        }
    }

    /// The drill whose spot names the zones carry.
    var drill: ShootingDrill {
        switch self {
        case .full: .shotChart
        case .twos: .twos
        case .threes: .threes
        }
    }

    func name(_ i: Int, chinese: Bool) -> String {
        guard self == .threes else { return drill.spotName(i, chinese: chinese) }
        return ShootingDrill.shotChart.spotName(5 + i, chinese: chinese)
    }
}

private struct ZoneShape: Shape {
    var layout: ShotChartLayout = .full
    let index: Int
    func path(in rect: CGRect) -> Path {
        var t = ShotChartGeometry.transform(in: rect)
        return Path(layout.zones[index].copy(using: &t) ?? CGMutablePath())
    }
}

private struct BackdropShape: Shape {
    let layout: ShotChartLayout
    func path(in rect: CGRect) -> Path {
        var t = ShotChartGeometry.transform(in: rect)
        guard let p = layout.backdrop else { return Path() }
        return Path(p.copy(using: &t) ?? CGMutablePath())
    }
}

private struct CourtLinesShape: Shape {
    func path(in rect: CGRect) -> Path {
        var t = ShotChartGeometry.transform(in: rect)
        return Path(ShotChartGeometry.lines.copy(using: &t) ?? CGMutablePath())
    }
}

struct ShotChartMap: View {
    /// One value a zone of the layout (nil = no shots there).
    let zones: [ShotZoneValue?]
    /// Change vs before, in share points (−1…1), per zone.
    var deltas: [Double?]? = nil
    var colour: ShotChartColour = .bands
    var selected: Int? = nil
    var showCounts = true
    /// Light, for the shared image.
    var forImage = false
    var onTap: ((Int) -> Void)? = nil
    /// Zones outside the drill being logged: drawn faint (a coach's shooting
    /// drill uses only the zones it names).
    var dimmed: Set<Int> = []
    /// The number pad popping out of a zone (23 Nov 2026): which zone shows
    /// it, and what it holds.
    var pad: ZonePad? = nil
    /// The ten zones, or a five-spot drill's five (11 Dec 2026).
    var layout: ShotChartLayout = .full
    /// Makes a zone instead of a share (a drill scored on the clock): the
    /// number on the zone, the colour by how it stands against the best.
    var counts: [Double?]? = nil
    /// Free throws, on the line (11 Dec 2026, Luther: "combine all trackable
    /// shooting on court in one map: 3pt, 2pts, free throw").
    var freeThrow: ShotZoneValue? = nil
    /// The words' language when it is not the app's (the player card follows
    /// its own Languages by Area setting).
    var chineseLabels: Bool? = nil

    struct ZonePad {
        var isPresented: (Int) -> Binding<Bool>
        var content: () -> AnyView
    }

    private var average: Double? {
        let all = zones.compactMap { $0 }
        let att = all.reduce(0) { $0 + $1.attempted }
        return att > 0 ? all.reduce(0) { $0 + $1.made } / att : nil
    }

    /// The bands — the system's own hues, cool to hot.
    static func bandColour(_ v: Double) -> Color {
        switch v {
        case ..<0.25: Color(red: 0.31, green: 0.52, blue: 0.97)
        case ..<0.35: Color(red: 0.27, green: 0.76, blue: 0.80)
        case ..<0.45: Color(red: 1.00, green: 0.80, blue: 0.26)
        case ..<0.55: Color(red: 1.00, green: 0.58, blue: 0.20)
        default: Color(red: 0.97, green: 0.33, blue: 0.29)
        }
    }

    private var emptyFill: Color { forImage ? Color(white: 0.93) : Color.primary.opacity(0.07) }

    private func hasValue(_ i: Int) -> Bool {
        if let counts { return counts.indices.contains(i) && counts[i] != nil }
        return zones.indices.contains(i) && (zones[i]?.attempted ?? 0) > 0
    }

    private func fill(_ i: Int) -> Color {
        guard hasValue(i) else { return emptyFill }
        if let counts {
            let top = counts.compactMap { $0 }.max() ?? 1
            return Color.orange.opacity(0.3 + 0.6 * ((counts[i] ?? 0) / max(top, 1)))
        }
        let z = zones[i]!
        switch colour {
        case .bands: return Self.bandColour(z.share).opacity(0.9)
        case .ownAverage:
            guard let avg = average, avg > 0 else { return Color.orange.opacity(0.5) }
            if z.share >= avg * 1.15 { return Self.bandColour(0.6).opacity(0.9) }
            if z.share <= avg * 0.85 { return Self.bandColour(0.1).opacity(0.9) }
            return Color.orange.opacity(0.55)
        }
    }

    private var chinese: Bool { chineseLabels ?? (LocalizationManager.shared.currentLanguage == .chinese) }

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            let t = ShotChartGeometry.transform(in: rect)
            let unit = min(geo.size.width / ShotChartGeometry.width, geo.size.height / ShotChartGeometry.depth)
            let seam: Color = forImage ? .white : Color(.systemBackground)
            ZStack {
                (forImage ? Color(white: 0.97) : Color.primary.opacity(0.03))
                BackdropShape(layout: layout)
                    .fill(forImage ? Color(white: 0.96) : Color.primary.opacity(0.035))
                ForEach(0..<layout.count, id: \.self) { i in
                    ZoneShape(layout: layout, index: i)
                        .fill(fill(i).opacity(dimmed.contains(i) ? 0.3 : 1))
                        .overlay(ZoneShape(layout: layout, index: i).stroke(seam, lineWidth: 1.25))
                        .contentShape(ZoneShape(layout: layout, index: i))
                        .onTapGesture { onTap?(i) }
                        .accessibilityElement()
                        .accessibilityLabel(layout.name(i, chinese: chinese)
                                            + (zones.indices.contains(i) ? (zones[i].map { " \(Int(($0.share * 100).rounded()))%" } ?? "") : ""))
                        .accessibilityAddTraits(onTap == nil ? [] : .isButton)
                        .accessibilityIdentifier("shotchart.zone.\(i)")
                        .popover(isPresented: pad?.isPresented(i) ?? .constant(false),
                                 attachmentAnchor: .rect(.rect(ZoneShape(layout: layout, index: i).path(in: rect).boundingRect))) {
                            pad?.content()
                        }
                }
                CourtLinesShape()
                    .stroke((forImage ? Color.black : Color.primary).opacity(0.28), lineWidth: 1)
                    .allowsHitTesting(false)
                // The zone being logged: a bright edge, lifted.
                if let selected, selected < layout.count {
                    ZoneShape(layout: layout, index: selected)
                        .stroke(Color.white, lineWidth: 3)
                        .shadow(color: .black.opacity(0.35), radius: 6)
                        .allowsHitTesting(false)
                }
                ForEach(0..<layout.count, id: \.self) { i in
                    label(i, unit: unit)
                        .rotationEffect(.degrees(layout.labels[i].1))
                        .position(layout.labels[i].0.applying(t))
                        .allowsHitTesting(false)
                }
                if let freeThrow, freeThrow.attempted > 0 {
                    freeThrowPill(freeThrow, unit: unit)
                        .position(CGPoint(x: 0, y: 5.8).applying(t))
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: max(6, unit * 0.45), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: max(6, unit * 0.45), style: .continuous)
                .strokeBorder((forImage ? Color.black : Color.primary).opacity(0.12), lineWidth: 1))
        }
        .aspectRatio(ShotChartGeometry.aspect, contentMode: .fit)
    }

    /// Dark ink on a coloured zone (every band reads with it), the page's own
    /// ink on an empty one.
    private func ink(_ i: Int) -> Color {
        hasValue(i) ? Color.black.opacity(0.82) : (forImage ? .black : .primary)
    }

    @ViewBuilder
    private func label(_ i: Int, unit: CGFloat) -> some View {
        let corner = layout.isCorner(i)
        if let counts, counts.indices.contains(i), let c = counts[i] {
            Text(c.rounded() == c ? "\(Int(c))" : String(format: "%.1f", c))
                .font(.system(size: max(11, unit * (corner ? 0.46 : 0.7)), weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ink(i))
                .fixedSize()
        } else if zones.indices.contains(i), let z = zones[i], z.attempted > 0 {
            VStack(spacing: 0) {
                HStack(spacing: 2) {
                    Text("\(Int((z.share * 100).rounded()))%")
                        .font(.system(size: max(10, unit * (corner ? 0.42 : 0.62)), weight: .heavy, design: .rounded))
                        .monospacedDigit()
                    if let d = deltas?[i], abs(d) >= 0.01 {
                        Image(systemName: d > 0 ? "arrow.up" : "arrow.down")
                            .font(.system(size: max(8, unit * 0.32), weight: .heavy))
                            .foregroundStyle(d > 0 ? Color(red: 0.05, green: 0.45, blue: 0.15) : Color(red: 0.7, green: 0.05, blue: 0.05))
                    }
                }
                if showCounts && !corner {
                    Text("\(Int(z.made.rounded()))/\(Int(z.attempted.rounded()))")
                        .font(.system(size: max(8, unit * 0.32), weight: .semibold))
                        .monospacedDigit()
                        .opacity(0.7)
                }
            }
            .foregroundStyle(ink(i))
            .fixedSize()
        } else {
            Text("—").font(.system(size: max(9, unit * 0.4), weight: .bold)).foregroundStyle(ink(i).opacity(0.3))
        }
    }

    /// Free throws as a pill on the line, in its band.
    private func freeThrowPill(_ ft: ShotZoneValue, unit: CGFloat) -> some View {
        HStack(spacing: 4) {
            Text(chinese ? "罚球" : "FT")
                .font(.system(size: max(8, unit * 0.3), weight: .heavy))
                .opacity(0.7)
            Text("\(Int((ft.share * 100).rounded()))%")
                .font(.system(size: max(10, unit * 0.46), weight: .heavy, design: .rounded))
                .monospacedDigit()
            if showCounts {
                Text("\(Int(ft.made.rounded()))/\(Int(ft.attempted.rounded()))")
                    .font(.system(size: max(8, unit * 0.28), weight: .semibold))
                    .monospacedDigit()
                    .opacity(0.7)
            }
        }
        .foregroundStyle(Color.black.opacity(0.85))
        .padding(.horizontal, max(6, unit * 0.3))
        .padding(.vertical, max(3, unit * 0.12))
        .background(Capsule().fill(colour == .bands ? Self.bandColour(ft.share) : Color.orange.opacity(0.85)))
        .overlay(Capsule().strokeBorder(forImage ? Color.white : Color(.systemBackground), lineWidth: 1.5))
        .shadow(color: .black.opacity(forImage ? 0.1 : 0.3), radius: 4, y: 1)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shotchart.freeThrows")
    }
}

/// A result's values, one a spot (= one a zone of the drill's layout).
extension ShootingResult {
    var zoneValues: [ShotZoneValue?] {
        (0..<setup.drill.spotCount).map { i in shots(at: i).map { ShotZoneValue(made: Double($0.made), attempted: Double($0.attempted)) } }
    }
}

/// The legend for the absolute bands.
struct ShotChartLegend: View {
    var forImage = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach([(0.2, "<25"), (0.3, "25"), (0.4, "35"), (0.5, "45"), (0.6, "55+")], id: \.1) { v, t in
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 2).fill(ShotChartMap.bandColour(v).opacity(0.9)).frame(width: 12, height: 8)
                    Text(t).font(.system(size: 9, weight: .medium))
                        .foregroundStyle(forImage ? Color.black.opacity(0.6) : Color.secondary)
                }
            }
            Text("%").font(.system(size: 9, weight: .medium)).foregroundStyle(forImage ? Color.black.opacity(0.6) : Color.secondary)
        }
    }
}

/// Choosing the zones a shooting drill is shot from (24 Nov 2026): the same
/// ten-zone court; a tap adds a zone (numbered in the order it is logged)
/// or takes it out.
struct ShotZonePicker: View {
    @Binding var zones: [Int]

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            let t = ShotChartGeometry.transform(in: rect)
            ZStack {
                ForEach(0..<10, id: \.self) { i in
                    let order = zones.firstIndex(of: i)
                    ZoneShape(layout: .full, index: i)
                        .fill(order == nil ? Color(.tertiarySystemFill) : Color.orange.opacity(0.8))
                        .overlay(ZoneShape(layout: .full, index: i).stroke(Color(.systemBackground), lineWidth: 1.5))
                        .contentShape(ZoneShape(layout: .full, index: i))
                        .onTapGesture {
                            if let order { zones.remove(at: order) } else { zones.append(i) }
                        }
                        .accessibilityElement()
                        .accessibilityLabel(TrackDefinition.zoneShort[LocalizationManager.shared.currentLanguage == .chinese ? 1 : 0][i]
                                            + (order == nil ? "" : " ✓"))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("zonepicker.zone.\(i)")
                }
                CourtLinesShape()
                    .stroke(Color.primary.opacity(0.35), lineWidth: 1)
                    .allowsHitTesting(false)
                ForEach(Array(zones.enumerated()), id: \.element) { order, zone in
                    let at = ShotChartGeometry.labels[zone].0.applying(t)
                    Text("\(order + 1)")
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .position(at)
                        .allowsHitTesting(false)
                }
            }
        }
        .aspectRatio(ShotChartGeometry.aspect, contentMode: .fit)
    }
}
