import SwiftUI

// THE GAMES TAB IN THE RECAP'S LANGUAGE (8 Dec 2026, Luther: "Absolutely love
// what you've done! Bring that philosophy to the game page"). Dark panes,
// condensed figures, gold for a lead, orange for a section; numbers first,
// nothing said twice. The palette and type are the recap's (GameRecapView).

enum GamesInk {
    static var gold: Color { GameRecapView.gold }
    static var orange: Color { GameRecapView.orange }
    static var pane: Color { GameRecapView.pane }
    static var navy: Color { GameRecapView.navy }
    static func cond(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { GameRecapView.cond(size, weight) }

    /// A section's title: orange condensed caps.
    static func title(_ text: String) -> some View {
        Text(text).font(cond(18)).tracking(0.6).foregroundStyle(orange)
    }

    /// The dark pane every block sits on (it stays dark in a light theme,
    /// like the guide's cards).
    static func paneBackground(radius: CGFloat = 22) -> some View {
        ZStack {
            LinearGradient(colors: [navy.opacity(0.75), pane], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.07)))
    }

    /// Given name small over family name bold, as a roster prints it.
    static func nameLines(_ s: Student?, chinese zh: Bool, size: CGFloat = 15) -> some View {
        let parts: (first: String, last: String) = s.map { AthletePostFacts.nameParts($0, chinese: zh) } ?? (first: "", last: zh ? "队员" : "Player")
        return VStack(alignment: .leading, spacing: -1) {
            if !parts.first.isEmpty {
                Text(parts.first).font(cond(size * 0.8, .medium)).foregroundStyle(.white.opacity(0.7))
            }
            Text(parts.last).font(cond(size, .bold)).foregroundStyle(.white)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// THE GAMES TAB IN APPLE'S OWN LOOK (19 Dec 2026, Luther: the dark panes
/// were "visually too far from the made by Apple look. Change!!"): system
/// grouped cards that follow light and dark, SF type, the accent colour for
/// a lead. The recap keeps GamesInk's dark page.
enum GamesUI {
    static var lead: Color { .accentColor }
    static var accent: Color { .accentColor }

    /// SF, not the recap's condensed heavy face.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size * 0.92, weight: weight == .heavy ? .bold : weight)
    }

    /// A section's title, as Apple's own apps print one.
    static func title(_ text: String) -> some View {
        Text(text.capitalized(with: nil)).font(.title2.weight(.bold)).foregroundStyle(.primary)
    }

    /// The grouped card every block sits on.
    static func pane(radius: CGFloat = 22) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
            .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
    }

    /// Given name small over family name, as a roster prints it.
    static func nameLines(_ s: Student?, chinese zh: Bool, size: CGFloat = 15) -> some View {
        let parts: (first: String, last: String) = s.map { AthletePostFacts.nameParts($0, chinese: zh) } ?? (first: "", last: zh ? "队员" : "Player")
        return VStack(alignment: .leading, spacing: 0) {
            if !parts.first.isEmpty {
                Text(parts.first).font(.system(size: size * 0.75)).foregroundStyle(.secondary)
            }
            Text(parts.last).font(.system(size: size, weight: .semibold)).foregroundStyle(.primary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// One game as the guide's schedule card: the status in its own column, each
/// team on a line with its top performer under the name, the score with ▸ on
/// the winner.
struct GameTile: View {
    let game: SessionGame
    let students: [Student]
    let onOpen: () -> Void
    /// The one-page stats sheet of this game (nil = not offered).
    var onExport: (() -> Void)? = nil
    let onDelete: () -> Void

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 6) {
                status
                Text(zh ? "第\(game.gameNumber)场" : "G\(game.gameNumber)")
                    .font(GamesUI.font(12, .semibold))
                    .foregroundStyle(.primary.opacity(0.45))
                Menu {
                    Button(action: onOpen) {
                        Label(game.status == .completed ? (zh ? "比赛回顾" : "Game Recap") : (zh ? "继续记分" : "Keep Scoring"),
                              systemImage: game.status == .completed ? "chart.bar.fill" : "play.fill")
                    }
                    if let onExport, GameStatsReport.played(game) {
                        Button(action: onExport) {
                            Label(zh ? "导出技术统计单" : "Export Stats Sheet", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button(role: .destructive, action: onDelete) {
                        Label(zh ? "删除比赛" : "Delete Game", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.primary.opacity(0.5))
                        .frame(width: 34, height: 22)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("games.row.menu")
            }
            .frame(width: 70)
            Rectangle().fill(.primary.opacity(0.08)).frame(width: 1).padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 10) {
                if game.gameType.isIndividual || teams.count != 2 {
                    individual
                } else {
                    let a = game.score(for: teams[0].id), b = game.score(for: teams[1].id)
                    teamLine(teams[0], a, wins: game.status == .completed && a > b, bright: game.status != .completed || a >= b)
                    teamLine(teams[1], b, wins: game.status == .completed && b > a, bright: game.status != .completed || b >= a)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GamesUI.pane(radius: 20))
        .overlay {
            if game.status == .inProgress {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(GamesUI.accent.opacity(0.8), lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.row")
    }

    @ViewBuilder
    private var status: some View {
        switch game.status {
        case .completed:
            Text(zh ? "终场" : "FINAL").font(GamesUI.font(15)).foregroundStyle(.primary)
        case .inProgress:
            HStack(spacing: 4) {
                Circle().fill(Color.red).frame(width: 6, height: 6)
                Text(zh ? "进行中" : "LIVE").font(GamesUI.font(15)).foregroundStyle(Color.red)
            }
        case .paused:
            Text(zh ? "暂停" : "PAUSED").font(GamesUI.font(14)).foregroundStyle(GamesUI.accent)
        case .ready:
            Text(zh ? "待开始" : "READY").font(GamesUI.font(14)).foregroundStyle(Color.accentColor)
        case .setup:
            Text(zh ? "设置中" : "SETUP").font(GamesUI.font(14)).foregroundStyle(.primary.opacity(0.5))
        }
    }

    private func teamLine(_ t: GameTeam, _ score: Int, wins: Bool, bright: Bool) -> some View {
        HStack(spacing: 10) {
            if let m = t.mascot { TeamMascotBadge(mascot: m, size: 28) }
            else { Circle().fill(t.displayColor(for: .dark)).frame(width: 18, height: 18).frame(width: 28) }
            VStack(alignment: .leading, spacing: 1) {
                Text(GameTeam.localizedColorName(t.name))
                    .font(GamesUI.font(16, wins ? .heavy : .bold))
                    .foregroundStyle(.primary.opacity(bright ? 1 : 0.6))
                    .lineLimit(1)
                if let line = performer(of: t) {
                    Text(line)
                        .font(GamesUI.font(12, .medium))
                        .foregroundStyle(.primary.opacity(0.55))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 6)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: 9))
                .foregroundStyle(.primary.opacity(wins ? 0.9 : 0))
            Text("\(score)")
                .font(GamesUI.font(26))
                .monospacedDigit()
                .foregroundStyle(.primary.opacity(bright ? 1 : 0.45))
                .contentTransition(.numericText(value: Double(score)))
        }
    }

    /// "Chén Yǔ Tóng: 8 PTS · 1 REB · 3 AST" — the team's best game.
    private func performer(of t: GameTeam) -> String? {
        let lines = GameRecapFacts.lines(of: t, in: game).filter(\.hasStats)
        guard let best = lines.max(by: { GameRecapFacts.contribution($0) < GameRecapFacts.contribution($1) }),
              let s = students.first(where: { $0.id == best.playerId }) else { return nil }
        let parts = RecapStat.allCases.filter { $0.value(best) > 0 }.prefix(3).map { "\($0.value(best)) \($0.short(chinese: zh))" }
        guard !parts.isEmpty else { return nil }
        return "\(s.primaryName(chinese: zh)): " + parts.joined(separator: " · ")
    }

    private var individual: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(game.gameType.displayName.uppercased()).font(GamesUI.font(14)).foregroundStyle(.primary.opacity(0.6))
            ForEach(Array(game.individualLeaderboard.prefix(3).enumerated()), id: \.element.playerId) { i, entry in
                HStack {
                    Text("\(i + 1)").font(GamesUI.font(14)).foregroundStyle(.primary.opacity(0.45)).frame(width: 14)
                    Text(students.first { $0.id == entry.playerId }?.primaryName(chinese: zh) ?? "—")
                        .font(GamesUI.font(15, .bold)).foregroundStyle(.primary).lineLimit(1)
                    Spacer()
                    Text("\(entry.points)").font(GamesUI.font(20)).foregroundStyle(.primary).monospacedDigit()
                }
            }
        }
    }
}
