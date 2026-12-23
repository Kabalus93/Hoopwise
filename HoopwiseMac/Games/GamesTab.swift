import SwiftUI

// THE SESSION'S GAMES TAB (SPEC.md §4.3; LEDGER GMS-*): the session's games
// as tiles (status, each team's score and top performer, the winner; double-
// click opens the game in its own window), New Game (⌃⌘G), then the
// LEADERBOARD — a sortable table over this session, its month or the whole
// class, per game or totals (GameLeaderboard, shared) — and THIS SESSION
// AGAINST THEIR USUAL (SessionGameSummary, shared).

struct GamesTab: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let session: SessionEvent
    @Binding var creating: Bool
    @State private var deleting: SessionGame?
    @State private var exportStart: Set<UUID>?
    @Environment(\.colorScheme) private var colorScheme

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                SessionFilmActions(session: session)
                if session.games.isEmpty {
                    ContentUnavailableView {
                        Label(tr("No Games Yet", "还没有比赛"), systemImage: "sportscourt")
                    } description: {
                        Text(tr("Games give every athlete numbers the skill graph reads — points, rebounds, assists, steals.",
                                "比赛给每位学员留下数据——得分、篮板、助攻、抢断——技能图会读取这些数据。"))
                    } actions: {
                        Button(tr("New Game", "新比赛")) { creating = true }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                        ForEach(session.games.sorted { $0.gameNumber < $1.gameNumber }) { tile($0) }
                    }
                    LeaderboardTable(session: session)
                    UsualTable(session: session)
                }
            }
            .padding(20)
        }
        .sheet(isPresented: Binding(get: { exportStart != nil }, set: { if !$0 { exportStart = nil } })) {
            StatsSheetExport(session: session, start: exportStart ?? [])
        }
        .confirmationDialog(tr("Delete this game?", "删除这场比赛？"), isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { g in
            Button(tr("Delete Game", "删除比赛"), role: .destructive) {
                data.deleteSessionGame(inSessionId: session.id, gameId: g.id)
            }
        } message: { _ in
            Text(tr("The game and all its stats are removed. This can't be undone.", "这场比赛和它的所有数据都会删除，无法恢复。"))
        }
    }

    private var header: some View {
        let final = session.games.filter { $0.status == .completed }.count
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Games", "比赛")).font(.mac(.title))
                Text(tr("\(session.games.count) games · \(final) final", "\(session.games.count) 场 · \(final) 场结束"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(tr("Export Stats Sheet…", "导出数据表…")) { exportStart = [] }
                .disabled(!session.games.contains(where: GameStatsReport.played))
                .accessibilityIdentifier("games.export")
            Button { creating = true } label: { Label(tr("New Game", "新比赛"), systemImage: "plus") }
                .keyboardShortcut("g", modifiers: [.command, .control])
                .accessibilityIdentifier("games.new")
        }
    }

    private func tile(_ g: SessionGame) -> some View {
        let status: (String, Color) = switch g.status {
        case .completed: (tr("FINAL", "终场"), .secondary)
        case .inProgress, .paused: (tr("LIVE", "进行中"), .green)
        default: (tr("READY", "准备"), .orange)
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("G\(g.gameNumber)").font(.headline)
                Text(status.0).font(.caption.weight(.bold)).foregroundStyle(status.1)
                Spacer()
                Text(g.gameType == .twoTeam ? (g.playersPerSide.map { "\($0)v\($0)" } ?? "") : g.gameType.displayName)
                    .font(.caption).foregroundStyle(.secondary)
            }
            if g.gameType.isIndividual {
                ForEach(g.individualLeaderboard.prefix(3), id: \.playerId) { row in
                    HStack { Text(name(row.playerId)); Spacer(); Text("\(row.points)").monospacedDigit() }
                }
            } else {
                ForEach(g.teams) { team in
                    HStack(spacing: 8) {
                        TeamMark(team: team, size: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(GameTeam.localizedColorName(team.name)).fontWeight(g.winningTeamId == team.id ? .semibold : .regular)
                            if let top = topPerformer(team, in: g) { Text(top).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if g.winningTeamId == team.id { Image(systemName: "arrowtriangle.right.fill").font(.caption2) }
                        Text("\(g.score(for: team.id))").font(.title2.weight(.bold)).monospacedDigit()
                    }
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { open(g) }
        .contextMenu {
            Button(g.status == .completed ? tr("Open Recap", "打开回顾") : tr("Keep Scoring", "继续记分")) { open(g) }
            Button(tr("Export Stats Sheet…", "导出数据表…")) { exportStart = [g.id] }.disabled(!GameStatsReport.played(g))
            Divider()
            Button(tr("Delete Game…", "删除比赛…"), role: .destructive) { deleting = g }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("games.row")
    }

    private func open(_ g: SessionGame) { openWindow(value: MacRoute.game(session: session.id, game: g.id)) }

    private func topPerformer(_ team: GameTeam, in g: SessionGame) -> String? {
        guard let best = g.playerStats.filter({ $0.teamId == team.id && $0.points + $0.rebounds + $0.assists > 0 })
            .max(by: { ($0.points, $0.rebounds + $0.assists) < ($1.points, $1.rebounds + $1.assists) }) else { return nil }
        return "\(name(best.playerId)): \(best.points) PTS · \(best.rebounds) REB · \(best.assists) AST"
    }

    private func name(_ id: UUID) -> String {
        data.students.first { $0.id == id }?.primaryDisplayName ?? data.staffCoaches.first { $0.id == id }?.name ?? "—"
    }
}

// MARK: - Leaderboard

private struct LeaderboardTable: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    @AppStorage("games.leaderboard.perGame") private var perGame = true
    @State private var scope = 0   // 0 session · 1 month · 2 class
    @State private var sortColumn: GameLeaderboard.Column = .points
    @State private var peeking: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    struct Line: Identifiable {
        let row: GameLeaderboard.Row
        let name: String
        var sortValue: Double
        var id: UUID { row.playerId }
    }

    private var sessions: [SessionEvent] {
        let mine = session.programId.map { id in data.sessionEvents.filter { $0.programId == id } } ?? [session]
        switch scope {
        case 1: return mine.filter { Calendar.current.isDate($0.startTime, equalTo: session.startTime, toGranularity: .month) }
        case 2: return mine
        default: return mine.filter { $0.id == session.id }
        }
    }

    var body: some View {
        let excluded = Set(data.staffCoaches.map(\.id))
        let rows = GameLeaderboard.rows(sessions: sessions, excluding: excluded)
        let lines = rows.map { r in
            Line(row: r, name: data.students.first { $0.id == r.playerId }?.primaryDisplayName ?? "—",
                 sortValue: r.value(sortColumn, perGame: perGame) ?? -1)
        }.sorted { $0.sortValue > $1.sortValue }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Leaderboard", "排行榜")).font(.mac(.title3))
                Spacer()
                Picker("", selection: $scope) {
                    Text(tr("This session", "本次课")).tag(0)
                    Text(tr("This month", "本月")).tag(1)
                    Text(tr("Class", "整个训练班")).tag(2)
                }
                .pickerStyle(.segmented).fixedSize()
                .accessibilityIdentifier("games.leaderboard.scope")
                Picker("", selection: $perGame) {
                    Text(tr("Per game", "场均")).tag(true)
                    Text(tr("Totals", "总计")).tag(false)
                }
                .pickerStyle(.segmented).fixedSize()
                .accessibilityIdentifier("games.leaderboard.mode")
            }
            if lines.isEmpty {
                Text(tr("No games played in this range.", "这个范围内没有比赛。")).foregroundStyle(.secondary)
            } else {
                Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 6) {
                    GridRow {
                        Text(tr("Player", "球员")).gridColumnAlignment(.leading)
                        ForEach(GameLeaderboard.Column.allCases) { c in
                            Button(c.title(chinese: zh)) { sortColumn = c }
                                .buttonStyle(.plain)
                                .foregroundStyle(sortColumn == c ? Color.accentColor : Color.secondary)
                                .accessibilityIdentifier("games.leaderboard.sort.\(c.rawValue)")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(lines) { line in
                        GridRow {
                            Text(line.name).lineLimit(1)
                            ForEach(GameLeaderboard.Column.allCases) { c in
                                Text(format(line.row.value(c, perGame: perGame), c))
                                    .foregroundStyle(c == sortColumn ? Color.primary : Color.secondary)
                            }
                        }
                        .monospacedDigit()
                        .contentShape(Rectangle())
                        .onTapGesture { peeking = data.students.first { $0.id == line.row.playerId } }
                        .help(tr("Click for a Quick Peep", "点按快速查看"))
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { peeking = data.students.first { $0.id == line.row.playerId } }
                        .accessibilityIdentifier("games.leaderboard.tableRow")
                    }
                }
                Text(tr("MIN is the average a timed game; FG% only from games that counted misses.",
                        "分钟为每场计时比赛的平均值；命中率只来自记录了不中的比赛。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("games.leaderboard")
        .sheet(item: $peeking) { QuickPeepPanel(student: $0, program: session.programId).environmentObject(data) }
    }

    private func format(_ v: Double?, _ c: GameLeaderboard.Column) -> String {
        guard let v else { return "—" }
        switch c {
        case .fieldGoal: return "\(Int((v * 100).rounded()))%"
        case .games: return "\(Int(v))"
        default: return perGame || c == .minutes ? String(format: "%.1f", v) : "\(Int(v))"
        }
    }
}

// MARK: - This session against their usual

private struct UsualTable: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    @State private var insightsFor: Program?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let report = SessionGameSummary.make(session: session, sessions: data.sessionEvents,
                                             excluding: Set(data.staffCoaches.map(\.id)))
        let stats = SessionGameSummary.Stat.allCases.filter {
            ($0 != .turnovers || report.countsTurnovers) && ($0 != .fouls || report.countsFouls)
        }
        if !report.rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("This Session Against Their Usual", "本次对比平时")).font(.mac(.title3))
                Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text(tr("Player", "球员")).gridColumnAlignment(.leading)
                        ForEach(stats) { Text($0.title(chinese: zh)) }
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(report.rows) { row in
                        GridRow {
                            Text(data.students.first { $0.id == row.playerId }?.primaryDisplayName ?? "—").lineLimit(1)
                            ForEach(stats) { s in
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text(row.now[s].map { String(format: "%.1f", $0) } ?? "—")
                                        .foregroundStyle(row.standsOut.contains(s) ? Color.accentColor : Color.primary)
                                        .fontWeight(row.standsOut.contains(s) ? .semibold : .regular)
                                    Text(row.usual[s].map { String(format: "%.1f", $0) } ?? "")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .monospacedDigit()
                    }
                }
                if !report.presentNotPlayed.isEmpty {
                    Text(tr("Present, not played: ", "到场但没上场：")
                         + report.presentNotPlayed.compactMap { id in data.students.first { $0.id == id }?.primaryDisplayName }.joined(separator: ", "))
                        .font(.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("games.thisSession.notPlayed")
                }
                // LEDGER GMS-016: the class's insights (Classes/ClassDetail.swift).
                if let program = session.programId.flatMap({ id in data.programs.first { $0.id == id } }),
                   !SessionPrivacy.isPrivate(program) {
                    Button(tr("Class Insights →", "训练班洞察 →")) { insightsFor = program }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("games.thisSession.insights")
                }
                Text(tr("Grey under each number: their usual over their latest \(SessionGameSummary.usualGames) earlier games (from \(SessionGameSummary.minimumUsualGames)).",
                        "每个数字下的灰色：之前最近 \(SessionGameSummary.usualGames) 场的平均（至少 \(SessionGameSummary.minimumUsualGames) 场）。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("games.thisSession")
            .sheet(item: $insightsFor) { p in ClassInsightsSheet(program: p).environmentObject(data) }
        }
    }
}
