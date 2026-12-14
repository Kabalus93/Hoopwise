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

    /// The bands — the system's own hues, cool to hot (ShotChartColour.band).
    static func bandColour(_ v: Double) -> Color { ShotChartColour.band(v) }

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
            let seam: Color = forImage ? .white : Color.chartGround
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
        .overlay(Capsule().strokeBorder(forImage ? Color.white : Color.chartGround, lineWidth: 1.5))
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
                        .fill(order == nil ? Color.chartEmptyFill : Color.orange.opacity(0.8))
                        .overlay(ZoneShape(layout: .full, index: i).stroke(Color.chartGround, lineWidth: 1.5))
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

private extension Color {
    /// The page behind the chart: the seams between zones are cut in it.
    static var chartGround: Color {
        #if canImport(UIKit)
        Color(.systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }
    static var chartEmptyFill: Color {
        #if canImport(UIKit)
        Color(.tertiarySystemFill)
        #else
        Color(nsColor: .tertiarySystemFill)
        #endif
    }
}
