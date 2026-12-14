import SwiftUI
import Charts


/// Threes, twos and free throws over the sessions: a figure for each (every
/// shot so far, and how the latest session compares with before it), then
/// one line each on one graph.
struct ShootingTrendView: View {
    let points: [ShootingHistory.SessionShooting]
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    enum Kind: String, CaseIterable, Identifiable {
        case threes, twos, freeThrows
        var id: String { rawValue }
        var colour: Color {
            switch self {
            case .threes: Color(red: 1.0, green: 0.58, blue: 0.2)
            case .twos: Color(red: 0.27, green: 0.72, blue: 0.85)
            case .freeThrows: Color(red: 0.69, green: 0.45, blue: 0.96)
            }
        }
        func title(chinese: Bool) -> String {
            switch self {
            case .threes: chinese ? "三分" : "3PT"
            case .twos: chinese ? "两分" : "2PT"
            case .freeThrows: chinese ? "罚球" : "FT"
            }
        }
        func value(_ p: ShootingHistory.SessionShooting) -> ShotZoneValue? {
            switch self {
            case .threes: p.threes
            case .twos: p.twos
            case .freeThrows: p.freeThrows
            }
        }
    }

    private func total(_ kind: Kind, _ list: some Sequence<ShootingHistory.SessionShooting>) -> ShotZoneValue? {
        let v = list.compactMap(kind.value)
        let att = v.reduce(0) { $0 + $1.attempted }
        return att > 0 ? ShotZoneValue(made: v.reduce(0) { $0 + $1.made }, attempted: att) : nil
    }

    var body: some View {
        let kinds = Kind.allCases.filter { k in points.contains { k.value($0) != nil } }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(isChinese ? "趋势" : "TREND")
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                Text(isChinese ? "\(points.count) 次训练" : "\(points.count) session\(points.count == 1 ? "" : "s")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 10) {
                ForEach(kinds) { figure($0) }
            }
            if points.count >= 2 {
                Chart {
                    ForEach(kinds) { kind in
                        ForEach(Array(points.enumerated()), id: \.offset) { i, p in
                            if let v = kind.value(p) {
                                LineMark(x: .value("Session", p.date), y: .value("%", v.share),
                                         series: .value("Kind", kind.title(chinese: isChinese)))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(kind.colour)
                                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                PointMark(x: .value("Session", p.date), y: .value("%", v.share))
                                    .foregroundStyle(kind.colour)
                                    .symbolSize(i == points.count - 1 ? 46 : 20)
                            }
                        }
                    }
                }
                .chartYScale(domain: 0...1)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [0, 0.25, 0.5, 0.75, 1]) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        AxisValueLabel {
                            if let d = v.as(Double.self) { Text("\(Int(d * 100))%") }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .frame(height: 150)
                .accessibilityIdentifier("athlete.shootingTrend")
            }
        }
    }

    /// The kind's figure: its share over every session, ↑/↓ how the latest
    /// session compares with every one before it.
    private func figure(_ kind: Kind) -> some View {
        let all = total(kind, points)
        let latestIndex = points.lastIndex { kind.value($0) != nil }
        let before = latestIndex.flatMap { total(kind, points[..<$0]) }
        let latest = latestIndex.flatMap { kind.value(points[$0]) }
        let delta = (latest != nil && before != nil) ? latest!.share - before!.share : nil
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle().fill(kind.colour).frame(width: 8, height: 8)
                Text(kind.title(chinese: isChinese)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(all.map { "\(Int(($0.share * 100).rounded()))%" } ?? "—")
                    .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                if let delta, abs(delta) >= 0.005 {
                    Label("\(Int((abs(delta) * 100).rounded()))", systemImage: delta > 0 ? "arrow.up" : "arrow.down")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(delta > 0 ? Color.green : Color.red)
                        .accessibilityLabel(isChinese ? "最近一次与之前相比" : "latest session against before")
                }
            }
            if let all {
                Text("\(Int(all.made.rounded()))/\(Int(all.attempted.rounded()))")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("athlete.shootingTrend.\(kind.rawValue)")
    }
}
