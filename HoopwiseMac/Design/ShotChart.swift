import SwiftUI

/// THE SHOT CHART on the Mac (LEDGER ATH-016/017, the session's map): the ten
/// zones in court metres (ShotChartGeometry, shared with the iPhone), each in
/// its band (cool to hot) or against the athlete's own average, its % and
/// made / attempted on it; free throws on the line. Basket at the bottom, as a
/// broadcast chart.
struct ShotChart: View {
    let zones: [ShotZoneValue?]
    var freeThrows: ShotZoneValue? = nil
    var colour: ShotChartColour = .bands

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var average: Double? {
        let all = zones.compactMap { $0 }
        let att = all.reduce(0) { $0 + $1.attempted }
        return att > 0 ? all.reduce(0) { $0 + $1.made } / att : nil
    }

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let t = ShotChartGeometry.transform(in: rect)
            context.fill(Path(ShotChartGeometry.court.copy(using: [t])!), with: .color(Color.secondary.opacity(0.06)))
            for (i, zone) in ShotChartGeometry.zones.enumerated() {
                guard let path = zone.copy(using: [t]) else { continue }
                context.fill(Path(path), with: .color(fill(i)))
                context.stroke(Path(path), with: .color(Color.primary.opacity(0.18)), lineWidth: 0.6)
            }
            if let lines = ShotChartGeometry.lines.copy(using: [t]) {
                context.stroke(Path(lines), with: .color(Color.primary.opacity(0.35)), lineWidth: 1)
            }
            let scale = min(size.width / ShotChartGeometry.width, size.height / ShotChartGeometry.depth)
            for (i, (point, angle)) in ShotChartGeometry.labels.enumerated() {
                guard zones.indices.contains(i), let z = zones[i], z.attempted > 0 else { continue }
                let p = point.applying(t)
                var c = context
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: .degrees(angle))
                let pct = Text("\(Int((z.share * 100).rounded()))%").font(.system(size: max(10, scale * 0.62), weight: .bold))
                let counts = Text("\(Int(z.made))/\(Int(z.attempted))").font(.system(size: max(8, scale * 0.42))).monospacedDigit()
                if ShotChartLayout.full.isCorner(i) {
                    c.draw(pct.foregroundStyle(.black.opacity(0.82)), at: .zero)
                } else {
                    c.draw(pct.foregroundStyle(.black.opacity(0.82)), at: CGPoint(x: 0, y: -scale * 0.25))
                    c.draw(counts.foregroundStyle(.black.opacity(0.65)), at: CGPoint(x: 0, y: scale * 0.32))
                }
            }
            if let ft = freeThrows, ft.attempted > 0 {
                let p = CGPoint(x: 0, y: 5.8).applying(t)
                let label = Text("FT \(Int((ft.share * 100).rounded()))% · \(Int(ft.made))/\(Int(ft.attempted))")
                    .font(.system(size: max(9, scale * 0.45), weight: .semibold))
                let resolved = context.resolve(label)
                let s = resolved.measure(in: size)
                let pill = CGRect(x: p.x - s.width / 2 - 6, y: p.y - s.height / 2 - 3, width: s.width + 12, height: s.height + 6)
                context.fill(Path(roundedRect: pill, cornerRadius: pill.height / 2), with: .color(ShotChartColour.band(ft.share)))
                context.draw(resolved, at: p)
            }
        }
        .aspectRatio(ShotChartGeometry.aspect, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(tr("Shot chart", "投篮分布图"))
        .accessibilityValue(summary)
    }

    private func fill(_ i: Int) -> Color {
        guard zones.indices.contains(i), let z = zones[i], z.attempted > 0 else { return Color.primary.opacity(0.05) }
        switch colour {
        case .bands: return ShotChartColour.band(z.share).opacity(0.9)
        case .ownAverage:
            guard let avg = average, avg > 0 else { return Color.orange.opacity(0.5) }
            if z.share >= avg * 1.15 { return ShotChartColour.band(0.6).opacity(0.9) }
            if z.share <= avg * 0.85 { return ShotChartColour.band(0.1).opacity(0.9) }
            return Color.orange.opacity(0.55)
        }
    }

    private var summary: String {
        zones.enumerated().compactMap { i, z -> String? in
            guard let z, z.attempted > 0 else { return nil }
            return "\(ShotChartLayout.full.name(i, chinese: zh)) \(Int(z.made)) / \(Int(z.attempted))"
        }.joined(separator: ", ")
    }
}

/// The legend under a chart in bands.
struct MacShotChartLegend: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach([(0.1, "<25%"), (0.3, "25%"), (0.4, "35%"), (0.5, "45%"), (0.6, "55%+")], id: \.1) { v, label in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(ShotChartColour.band(v)).frame(width: 12, height: 8)
                    Text(label).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
