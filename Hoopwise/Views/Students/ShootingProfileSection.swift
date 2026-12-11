import SwiftUI
import Charts

/// The athlete's tracked shooting. Since 11 Dec 2026 (Luther, markup on the
/// Quick Peep: "combine all trackable shooting on court in one map: 3pt,
/// 2pts, free throw" and, on the row of spot dots under it, "remove this part
/// and make it a combined shooting graph that shows trends"): ONE map — every
/// drill with a place on the floor, free throws on their line — then ONE
/// graph: threes, twos and free throws session by session, each with its
/// figure. Drills on the clock make no percentage; they keep a short line
/// each under the graph. Hidden until there is a result.
struct ShootingProfileSection: View {
    @EnvironmentObject var dataManager: DataManager
    let studentId: UUID
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let series = ShootingHistory.series(for: studentId, sessions: dataManager.sessionEvents)
        if !series.isEmpty {
            let trend = ShootingHistory.trend(for: studentId, sessions: dataManager.sessionEvents)
            let timed = series.filter { $0.setup.mode == .timed }
            VStack(alignment: .leading, spacing: 18) {
                Label(isChinese ? "投篮记录" : "Shooting", systemImage: "gauge.with.dots.needle.67percent")
                    .font(.headline)
                AthleteShotChartCard(studentId: studentId)
                if !trend.isEmpty {
                    ShootingTrendView(points: trend)
                }
                if !timed.isEmpty { timedRows(timed) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("athlete.shooting")
        }
    }

    /// Drills on the clock: makes a minute, a line each.
    private func timedRows(_ list: [ShootingHistory.Series]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isChinese ? "限时投篮" : "ON THE CLOCK")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            ForEach(list) { s in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.setup.drill.title(chinese: isChinese)).font(.subheadline.weight(.semibold))
                        Text(s.setup.summary(chinese: isChinese)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let latest = s.latest {
                        Text(ShootingResult.text(latest.value, mode: .timed, chinese: isChinese))
                            .font(.subheadline.weight(.bold)).monospacedDigit()
                    }
                    if let best = s.best, s.points.count > 1 {
                        Text((isChinese ? "最佳 " : "best ") + ShootingResult.text(best, mode: .timed, chinese: isChinese))
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}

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

/// SHOOTING IN GAMES on the athlete's profile (28 Nov 2026, Luther: "add
/// shooting percentage to the athlete profile and dashboard"): made over
/// taken across the games that counted misses, and the last five of them.
/// Nothing shows for an athlete with no such game.
struct AthleteGameShootingCard: View {
    @EnvironmentObject var dataManager: DataManager
    let studentId: UUID
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let games = GameStatsReport.playerGames(studentId, in: dataManager.sessionEvents)
            .compactMap { g -> (date: Date, made: Int, attempts: Int)? in
                guard let shot = g.game.shooting(for: studentId), shot.attempts > 0 else { return nil }
                return (g.date, shot.made, shot.attempts)
            }
        if !games.isEmpty {
            let made = games.reduce(0) { $0 + $1.made }, attempts = games.reduce(0) { $0 + $1.attempts }
            VStack(alignment: .leading, spacing: 12) {
                Label(isChinese ? "比赛投篮" : "Shooting in games", systemImage: "scope")
                    .font(.headline)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(Int((Double(made) / Double(attempts) * 100).rounded()))%")
                        .font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(isChinese ? "\(made)/\(attempts) · \(games.count) 场" : "\(made) of \(attempts) · \(games.count) game\(games.count == 1 ? "" : "s")")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                // The last five games, oldest first: how each one went.
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(games.suffix(5).enumerated()), id: \.offset) { _, g in
                        let share = Double(g.made) / Double(g.attempts)
                        VStack(spacing: 3) {
                            Text("\(g.made)/\(g.attempts)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.accentColor.opacity(0.35 + 0.65 * share))
                                .frame(height: max(4, 44 * share))
                        }
                        .frame(maxWidth: 44)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 64, alignment: .bottom)
                Text(isChinese ? "只统计开启了“记命中率”的比赛。" : "Only games set to count misses.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("athlete.gameShooting")
        }
    }
}
