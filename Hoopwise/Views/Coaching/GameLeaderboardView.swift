import SwiftUI

// THE LEADERBOARD on the Games tab, under the game records (29 Nov 2026,
// Luther). GP · MIN · PTS · REB · AST · STL · BLK · FG%, one row a player;
// tap a column to sort by it; Per game | Totals; This session | This month |
// Program; MIN is always the average a game. The
// leader of each column is marked. Numbers from GameLeaderboard (pure).

struct GameLeaderboardView: View {
    let session: SessionEvent
    /// The program's sessions (this one included), coaches' lines removed.
    let programSessions: [SessionEvent]
    let students: [Student]
    let excluding: Set<UUID>
    /// A row opens the athlete's Quick Peep (29 Nov 2026, Luther).
    var onOpen: ((Student) -> Void)? = nil

    @State private var chosenScope: Scope?
    /// `.month` = the games of the session's own month (3 Dec 2026, Luther).
    enum Scope: Hashable { case session, month, program }
    @AppStorage("games.leaderboard.perGame") private var perGame = true
    @AppStorage("games.leaderboard.sort") private var sortRaw = GameLeaderboard.Column.points.rawValue
    @State private var showAll = false
    @State private var width: CGFloat = 0

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var hasOtherSessions: Bool {
        programSessions.contains { $0.id != session.id && $0.games.contains(where: GameStatsReport.played) }
    }
    private var scope: Scope {
        chosenScope ?? (session.games.contains(where: GameStatsReport.played) || !hasOtherSessions ? .session : .program)
    }
    private var sessions: [SessionEvent] {
        switch scope {
        case .session: programSessions.filter { $0.id == session.id }
        case .month: programSessions.filter { Calendar.current.isDate($0.startTime, equalTo: session.startTime, toGranularity: .month) }
        case .program: programSessions
        }
    }
    /// "This month" for a class of the running month, else the month's name.
    private var monthTitle: String {
        if Calendar.current.isDate(session.startTime, equalTo: Date(), toGranularity: .month) {
            return isChinese ? "本月" : "This month"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: isChinese ? "zh_CN" : "en_US")
        f.dateFormat = isChinese ? "M月" : "MMMM"
        return f.string(from: session.startTime)
    }
    private var sort: GameLeaderboard.Column { GameLeaderboard.Column(rawValue: sortRaw) ?? .points }

    /// Rows shown before "Show all".
    private static let folded = 8

    var body: some View {
        let inScope = sessions
        let rows = GameLeaderboard.sorted(GameLeaderboard.rows(sessions: inScope, excluding: excluding), by: sort, perGame: perGame)
        let games = inScope.filter { !SessionLifecycle.didNotHappen($0) }.reduce(0) { $0 + $1.games.filter(GameStatsReport.played).count }
        VStack(alignment: .leading, spacing: 14) {
            header(players: rows.count, games: games)
            if rows.isEmpty {
                Text(isChinese ? "还没有打过的比赛。" : "No games played yet.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                table(rows)
                footer(rows: rows, sessions: inScope)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 18))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.leaderboard")
    }

    // MARK: Header

    private func header(players: Int, games: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                titleBlock(players: players, games: games)
                Spacer(minLength: 8)
                controls
            }
            VStack(alignment: .leading, spacing: 10) {
                titleBlock(players: players, games: games)
                controls
            }
        }
    }

    private func titleBlock(players: Int, games: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(isChinese ? "数据榜" : "LEADERBOARD").font(.caption.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: "trophy").font(.caption)
            }
            .foregroundStyle(AppTheme.amber)
            Text(isChinese ? "\(players) 名队员 · \(games) 场比赛" : "\(players) player\(players == 1 ? "" : "s") · \(games) game\(games == 1 ? "" : "s")")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        // Side by side where there is room, else one over the other (a phone).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { scopePicker; modePicker }
            VStack(alignment: .leading, spacing: 8) { scopePicker; modePicker }
        }
    }

    @ViewBuilder private var scopePicker: some View {
        if hasOtherSessions {
            Picker("", selection: Binding(get: { scope }, set: { chosenScope = $0; showAll = false })) {
                Text(isChinese ? "本次课" : "This session").tag(Scope.session)
                Text(monthTitle).tag(Scope.month)
                Text(isChinese ? "整个训练班" : "Class").tag(Scope.program)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("games.leaderboard.scope")
        }
    }

    private var modePicker: some View {
        Picker("", selection: $perGame) {
            Text(isChinese ? "场均" : "Per game").tag(true)
            Text(isChinese ? "总计" : "Totals").tag(false)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .accessibilityIdentifier("games.leaderboard.mode")
    }

    // MARK: The table

    /// Narrower beside nine columns on an upright iPad mini (5 Dec 2026: TO
    /// joined the table and pushed FG% off the edge).
    private var nameWidth: CGFloat { width >= 760 ? 210 : width >= 600 ? 170 : 132 }
    private let rowHeight: CGFloat = 48
    /// Stat columns share what is left; never under this (the phone scrolls them).
    private let minimumColumn: CGFloat = 50
    private var columnWidth: CGFloat {
        let room = width - 36 - nameWidth
        return max(minimumColumn, room / CGFloat(GameLeaderboard.Column.allCases.count))
    }

    private func table(_ all: [GameLeaderboard.Row]) -> some View {
        let rows = showAll ? all : Array(all.prefix(Self.folded))
        let best = Dictionary(uniqueKeysWithValues: GameLeaderboard.Column.allCases.map { ($0, GameLeaderboard.best(all, $0, perGame: perGame)) })
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                // Names stay put; on a phone the numbers scroll beside them.
                VStack(alignment: .leading, spacing: 0) {
                    Text(isChinese ? "队员" : "PLAYER")
                        .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        .frame(height: 30, alignment: .leading)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                        nameCell(rank: i + 1, row.playerId)
                            .frame(height: rowHeight)
                            .overlay(alignment: .top) { if i > 0 { Divider() } }
                            .contentShape(Rectangle())
                            .onTapGesture { open(row.playerId) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("games.leaderboard.row")
                    }
                }
                .frame(width: nameWidth, alignment: .leading)
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            ForEach(GameLeaderboard.Column.allCases) { headerCell($0) }
                        }
                        .frame(height: 30)
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                            HStack(spacing: 0) {
                                ForEach(GameLeaderboard.Column.allCases) { c in
                                    valueCell(row, c, best: best[c] ?? nil)
                                }
                            }
                            .frame(height: rowHeight)
                            .overlay(alignment: .top) { if i > 0 { Divider() } }
                            .contentShape(Rectangle())
                            .onTapGesture { open(row.playerId) }
                        }
                    }
                }
                .scrollDisabled(width >= 36 + nameWidth + minimumColumn * CGFloat(GameLeaderboard.Column.allCases.count))
            }
            if all.count > Self.folded {
                Button {
                    withAnimation(.snappy) { showAll.toggle() }
                } label: {
                    Text(showAll ? (isChinese ? "收起" : "Show fewer")
                                 : (isChinese ? "显示全部 \(all.count) 人" : "Show all \(all.count)"))
                        .font(.subheadline.weight(.semibold))
                        .padding(.top, 10)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("games.leaderboard.showAll")
            }
        }
    }

    private func headerCell(_ c: GameLeaderboard.Column) -> some View {
        let on = c == sort
        return Button {
            withAnimation(.snappy) { sortRaw = c.rawValue }
        } label: {
            HStack(spacing: 2) {
                Text(c.title(chinese: isChinese))
                if on { Image(systemName: "arrowtriangle.down.fill").font(.system(size: 6)) }
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(on ? Color.accentColor : .secondary)
            .frame(width: columnWidth, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.long(chinese: isChinese))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("games.leaderboard.sort.\(c.rawValue)")
    }

    private func open(_ id: UUID) {
        guard let s = students.first(where: { $0.id == id }) else { return }
        onOpen?(s)
    }

    private func nameCell(rank: Int, _ id: UUID) -> some View {
        HStack(spacing: 8) {
            Text("\(rank)").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(.tertiary)
                .frame(width: 18, alignment: .trailing)
            if let s = students.first(where: { $0.id == id }) {
                StudentAvatarView(student: s, size: 28)
            } else {
                Circle().fill(Color.secondary.opacity(0.2)).frame(width: 28, height: 28)
            }
            Text(students.first { $0.id == id }?.primaryDisplayName ?? (isChinese ? "队员" : "Player"))
                .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func valueCell(_ row: GameLeaderboard.Row, _ c: GameLeaderboard.Column, best: Double?) -> some View {
        let v = row.value(c, perGame: perGame)
        let leads = v != nil && best != nil && abs((v ?? 0) - (best ?? 0)) < 0.0001
        let sorted = c == sort
        return VStack(spacing: 1) {
            Text(text(v, c))
                .font(.subheadline.monospacedDigit().weight(leads ? .bold : (sorted ? .semibold : .regular)))
                .foregroundStyle(v == nil || v == 0 ? AnyShapeStyle(.tertiary) : (leads ? AnyShapeStyle(AppTheme.amber) : AnyShapeStyle(.primary)))
            if c == .fieldGoal, row.attempts > 0 {
                Text("\(row.made)/\(row.attempts)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .frame(width: columnWidth, height: rowHeight)
        .background(sorted ? Color.accentColor.opacity(0.06) : .clear)
        .accessibilityLabel("\(c.long(chinese: isChinese)) \(text(v, c))")
    }

    private func text(_ v: Double?, _ c: GameLeaderboard.Column) -> String {
        guard let v else { return "—" }
        switch c {
        case .fieldGoal: return "\(Int((v * 100).rounded()))%"
        case .games: return "\(Int(v))"
        case .minutes:
            return v < 10 ? String(format: "%.1f", v) : "\(Int(v.rounded()))"
        default:
            if v == 0 { return "0" }
            return perGame ? String(format: v < 10 ? "%.1f" : "%.0f", v) : "\(Int(v.rounded()))"
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(rows: [GameLeaderboard.Row], sessions: [SessionEvent]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(GameLeaderboard.timesCourt(sessions)
                 ? (isChinese ? "分钟 = 每场比赛平均在场时间（比赛计时进行时）。" : "MIN = average minutes on the court a game, while the game clock runs.")
                 : (isChinese ? "分钟 = 每场比赛平均在场时间（比赛计时进行时），从这个版本之后计时的比赛开始记录。"
                              : "MIN = average minutes on the court a game, while the game clock runs — counted in games timed from this version on."))
            if !GameLeaderboard.tracksShots(sessions) {
                Text(isChinese ? "命中率需要记录投失的比赛：创建比赛时把“投篮”设为“进球 + 投失”。"
                               : "FG% needs games that count misses: set Shots to Makes + misses when you create a game.")
            }
        }
        .font(.caption).foregroundStyle(.tertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
}
