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
        VStack(alignment: .leading, spacing: 14) {
            header
            if report.rows.isEmpty {
                Text(zh ? "这节课还没有打过的比赛。" : "No game played in this session yet.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                table
            }
            chips
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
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
        HStack(alignment: .firstTextBaseline) {
            Text(zh ? "这节课 · 与平时比" : "THIS SESSION AGAINST THEIR USUAL")
                .font(.caption.weight(.bold)).monospaced().foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(zh ? "\(report.games) 场 · \(report.rows.count) 人上场" : "\(report.games) game\(report.games == 1 ? "" : "s") · \(report.rows.count) played")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var columns: [SessionGameSummary.Stat] { [.points, .rebounds, .assists] }

    private var table: some View {
        let rows = showsAll ? report.rows : Array(report.rows.prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                InsightHeading(text: zh ? "球员" : "Player", alignment: .leading)
                ForEach(columns) { InsightHeading(text: $0.title(chinese: zh), width: 46) }
                InsightHeading(text: report.countsTurnovers ? (zh ? "断 / 失" : "STL / TO") : (zh ? "抢断" : "STL"),
                               width: report.countsTurnovers ? 78 : 46)
                if report.countsFouls { InsightHeading(text: zh ? "犯规" : "PF", width: 40) }
            }
            .padding(.bottom, 6)
            ForEach(rows) { row in
                Divider()
                Button {
                    if let s = student(row.playerId) { onOpen?(s) }
                } label: { line(row) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("games.thisSession.row")
            }
            Divider()
            HStack {
                if report.rows.count > 8 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showsAll.toggle() }
                    } label: {
                        Text(showsAll ? (zh ? "收起" : "Show fewer") : (zh ? "全部 \(report.rows.count) 人" : "All \(report.rows.count)"))
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 8)
                Text(zh ? "每场 · 灰色是平时（之前最近 10 场，不足 5 场不显示）"
                        : "A game · grey is their usual (their 10 games before this; none under 5)")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.top, 8)
        }
    }

    private func number(_ v: Double?) -> String {
        guard let v else { return "—" }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// This session's number over the usual; the accent only when it stands out.
    private func cell(_ row: SessionGameSummary.Row, _ stat: SessionGameSummary.Stat) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(number(row.now[stat]))
                .font(.subheadline.weight(row.standsOut.contains(stat) ? .semibold : .regular))
                .foregroundStyle(row.standsOut.contains(stat) ? Color.accentColor : Color.primary)
            Text(number(row.usual[stat])).font(.caption2).foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }

    private func line(_ row: SessionGameSummary.Row) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(student(row.playerId)?.primaryDisplayName ?? "—")
                    .font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                if row.games != report.games {
                    Text(zh ? "\(row.games) 场" : "\(row.games) game\(row.games == 1 ? "" : "s")")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(columns) { cell(row, $0).frame(width: 46, alignment: .trailing) }
            if report.countsTurnovers {
                HStack(alignment: .top, spacing: 3) {
                    cell(row, .steals)
                    Text("/").font(.subheadline).foregroundStyle(.tertiary)
                    cell(row, .turnovers)
                }
                .frame(width: 78, alignment: .trailing)
            } else {
                cell(row, .steals).frame(width: 46, alignment: .trailing)
            }
            if report.countsFouls { cell(row, .fouls).frame(width: 40, alignment: .trailing) }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
