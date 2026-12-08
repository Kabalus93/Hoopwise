import SwiftUI

// THE GAMES TAB'S WINDOW — THIS SESSION ONLY (5 Dec 2026, Luther, phase 3:
// class-wide findings do not belong on one session's page). One table: each
// player's numbers a game in THIS session over their own usual (grey), the
// one accent on a number that stands out from it; who was present and never
// played; a link to the class's insights. Numbers from
// Services/SessionGameSummary.swift.

struct SessionGamesSummaryView: View {
    let session: SessionEvent
    /// Every session: a player's usual is read from their games in any class.
    let allSessions: [SessionEvent]
    let students: [Student]
    let excluding: Set<UUID>
    /// The class whose insights the link opens (nil = no link).
    var program: Program? = nil
    var onOpen: ((Student) -> Void)? = nil

    @State private var report = SessionGameSummary.Report()
    @State private var showsAll = false
    @State private var showsWaiting = false
    @State private var showsInsights = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var key: String {
        "\(session.id)|\(session.updatedAt.timeIntervalSince1970)|\(session.games.count)|\(session.actualAttendeeIds.count)|\(allSessions.count)"
    }

    private func student(_ id: UUID) -> Student? { students.first { $0.id == id } }

    var body: some View {
        // THE RECAP'S LANGUAGE (8 Dec 2026): the leaderboard above already
        // lists this session's numbers, so this block no longer repeats them
        // as a table — only the players whose game stood out from their own
        // usual, as cards: above their usual first, then below.
        VStack(alignment: .leading, spacing: 12) {
            header
            if report.rows.isEmpty {
                Text(zh ? "这节课还没有打过的比赛。" : "No game played in this session yet.")
                    .font(GamesInk.cond(16, .medium)).foregroundStyle(.secondary)
            } else {
                standouts
            }
            chips
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.thisSession")
        .task(id: key) {
            report = SessionGameSummary.make(session: session, sessions: allSessions, excluding: excluding)
        }
        .sheet(isPresented: $showsInsights) {
            if let program { ClassInsightsSheet(program: program) }
        }
    }

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            GamesInk.title(zh ? "与平时比" : "AGAINST THEIR USUAL")
            Spacer(minLength: 8)
            Text(zh ? "\(report.games) 场 · \(report.rows.count) 人上场" : "\(report.games) game\(report.games == 1 ? "" : "s") · \(report.rows.count) played")
                .font(GamesInk.cond(14, .semibold)).foregroundStyle(.secondary)
        }
    }

    /// Fewer is better for turnovers and fouls.
    private func better(_ stat: SessionGameSummary.Stat, _ row: SessionGameSummary.Row) -> Bool {
        let now = row.now[stat] ?? 0, usual = row.usual[stat] ?? 0
        return (stat == .turnovers || stat == .fouls) ? now < usual : now > usual
    }

    private var standouts: some View {
        let marked = report.rows.filter { !$0.standsOut.isEmpty }
        let up = marked.filter { r in r.standsOut.contains { better($0, r) } }
        let down = marked.filter { r in !r.standsOut.contains { better($0, r) } }
        let steady = report.rows.filter { $0.standsOut.isEmpty && !$0.usual.isEmpty }
        let noUsual = report.rows.filter { $0.usual.isEmpty }
        return VStack(alignment: .leading, spacing: 12) {
            if marked.isEmpty {
                Text(zh ? "没有人明显高于或低于平时。" : "Nobody was far from their usual.")
                    .font(GamesInk.cond(16, .medium)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                ForEach(up + down) { row in card(row) }
            }
            if !steady.isEmpty {
                summaryLine(zh ? "和平时差不多" : "In line with their usual", steady)
            }
            if !noUsual.isEmpty {
                summaryLine(zh ? "之前不足 5 场，还没有“平时”" : "Not enough earlier games for a usual", noUsual)
            }
        }
    }

    private func summaryLine(_ label: String, _ rows: [SessionGameSummary.Row]) -> some View {
        (Text(label + " · ").foregroundStyle(.secondary)
         + Text(rows.compactMap { student($0.playerId)?.primaryDisplayName }.joined(separator: zh ? "、" : ", ")).foregroundStyle(.primary))
            .font(GamesInk.cond(14, .medium))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func number(_ v: Double?) -> String {
        guard let v else { return "—" }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// One player who stood out: their numbers that moved, big, over the usual.
    private func card(_ row: SessionGameSummary.Row) -> some View {
        let s = student(row.playerId)
        let stats = SessionGameSummary.Stat.allCases.filter { row.standsOut.contains($0) }
        let anyUp = stats.contains { better($0, row) }
        return Button { if let s { onOpen?(s) } } label: {
            HStack(alignment: .center, spacing: 12) {
                Group {
                    if let s { StudentAvatarView(student: s, size: 48) } else { Circle().fill(.white.opacity(0.12)).frame(width: 48, height: 48) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        GamesInk.nameLines(s, chinese: zh, size: 16)
                        Spacer(minLength: 6)
                        Text(anyUp ? (zh ? "高于平时" : "ABOVE USUAL") : (zh ? "低于平时" : "BELOW USUAL"))
                            .font(GamesInk.cond(11, .bold)).tracking(0.5)
                            .foregroundStyle(anyUp ? GamesInk.gold : .white.opacity(0.5))
                    }
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(stats) { stat in
                            let up = better(stat, row)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text(number(row.now[stat])).font(GamesInk.cond(28)).monospacedDigit()
                                        .foregroundStyle(up ? GamesInk.gold : .white.opacity(0.75))
                                    Image(systemName: (row.now[stat] ?? 0) > (row.usual[stat] ?? 0) ? "arrow.up" : "arrow.down")
                                        .font(.system(size: 11, weight: .heavy))
                                        .foregroundStyle(up ? GamesInk.gold : .white.opacity(0.5))
                                }
                                Text(stat.title(chinese: zh))
                                    .font(GamesInk.cond(12, .bold)).foregroundStyle(.white.opacity(0.75))
                                Text("\(zh ? "平时" : "usual") \(number(row.usual[stat]))")
                                    .font(GamesInk.cond(11, .medium)).foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GamesInk.paneBackground(radius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("games.thisSession.row")
    }

    private func chip(_ text: String, systemImage: String? = nil) -> some View {
        HStack(spacing: 5) {
            Text(text)
            if let systemImage { Image(systemName: systemImage).font(.caption2.weight(.bold)) }
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 10).padding(.vertical, 6)
        .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 0.75))
        .contentShape(Capsule())
    }

    @ViewBuilder private var chips: some View {
        let waiting = report.presentNotPlayed
        if !waiting.isEmpty || program != nil {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if !waiting.isEmpty {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { showsWaiting.toggle() } } label: {
                            chip(zh ? "到场未上场：\(waiting.count)" : "Present, not played: \(waiting.count)",
                                 systemImage: showsWaiting ? "chevron.up" : "chevron.down")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("games.thisSession.notPlayed")
                    }
                    if program != nil {
                        Button { showsInsights = true } label: {
                            chip(zh ? "训练班洞察" : "Class insights", systemImage: "arrow.right")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("games.thisSession.insights")
                    }
                }
                if showsWaiting {
                    Text(waiting.compactMap { student($0)?.primaryDisplayName }.joined(separator: zh ? "、" : ", "))
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("games.thisSession.notPlayed.names")
                }
            }
        }
    }
}
