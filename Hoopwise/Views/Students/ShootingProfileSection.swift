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
