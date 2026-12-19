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

    @AppStorage("games.leaderboard.table") private var showsTable = false

    /// The categories the leaders card can show (FG% and MIN only with data).
    private func categories(_ sessions: [SessionEvent]) -> [GameLeaderboard.Column] {
        [.points, .rebounds, .assists, .steals, .blocks]
            + (GameLeaderboard.tracksShots(sessions) ? [.fieldGoal] : [])
            + (GameLeaderboard.timesCourt(sessions) ? [.minutes] : [])
    }

    var body: some View {
        let inScope = sessions
        let rows = GameLeaderboard.sorted(GameLeaderboard.rows(sessions: inScope, excluding: excluding), by: sort, perGame: perGame)
        let games = inScope.filter { !SessionLifecycle.didNotHappen($0) }.reduce(0) { $0 + $1.games.filter(GameStatsReport.played).count }
        // THE GUIDE'S LEADERS CARD (8 Dec 2026): the category huge beside its
        // ranked top five with photos; the chips pick the category and sort
        // the full table, which folds open under it.
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline) {
                    GamesUI.title(isChinese ? "数据榜" : "LEADERS")
                    Spacer(minLength: 8)
                    HStack(spacing: 8) { scopePicker; modePicker }
                }
                VStack(alignment: .leading, spacing: 8) {
                    GamesUI.title(isChinese ? "数据榜" : "LEADERS")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { scopePicker; modePicker }
                    }
                }
            }
            if rows.isEmpty {
                Text(isChinese ? "还没有打过的比赛。" : "No games played yet.")
                    .font(GamesUI.font(16, .medium)).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                leadersCard(rows, games: games, sessions: inScope)
                tableToggle(rows.count)
                if showsTable {
                    VStack(alignment: .leading, spacing: 12) {
                        table(rows)
                        footer(rows: rows, sessions: inScope)
                    }
                    .padding(18)
                    .background(GamesUI.pane())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.leaderboard")
    }

    private var scopeTitle: String {
        switch scope {
        case .session: isChinese ? "本次课" : "THIS SESSION"
        case .month: monthTitle.uppercased()
        case .program: isChinese ? "整个训练班" : "THE CLASS"
        }
    }

    private func leadersCard(_ all: [GameLeaderboard.Row], games: Int, sessions: [SessionEvent]) -> some View {
        let cats = categories(sessions)
        let column = cats.contains(sort) ? sort : .points
        let ranked = GameLeaderboard.sorted(all, by: column, perGame: perGame)
            .filter { ($0.value(column, perGame: perGame) ?? 0) > 0 }
        let top = Array(ranked.prefix(5))
        let title = VStack(alignment: .leading, spacing: 6) {
            Text(scopeTitle).font(GamesUI.font(15, .bold)).foregroundStyle(GamesUI.accent)
            Text(categoryTitle(column))
                .font(GamesUI.font(width >= 640 ? 46 : 38))
                .foregroundStyle(.primary)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            Text(isChinese ? "\(all.count) 名队员 · \(games) 场比赛" : "\(all.count) player\(all.count == 1 ? "" : "s") · \(games) game\(games == 1 ? "" : "s")")
                .font(GamesUI.font(13, .medium)).foregroundStyle(.primary.opacity(0.5))
            Spacer(minLength: 0)
            chips(cats, selected: column)
        }
        let list = VStack(spacing: 0) {
            if top.isEmpty {
                Text(isChinese ? "还没有人有这项数据。" : "Nobody has one yet.")
                    .font(GamesUI.font(15, .medium)).foregroundStyle(.primary.opacity(0.5))
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
            ForEach(Array(top.enumerated()), id: \.element.id) { i, row in
                let place = ranked.firstIndex { ($0.value(column, perGame: perGame) ?? 0) == (row.value(column, perGame: perGame) ?? 0) }.map { $0 + 1 } ?? i + 1
                rankedRow(rank: place, row: row, column: column, first: place == 1)
            }
        }
        return Group {
            if width >= 640 {
                HStack(alignment: .top, spacing: 18) {
                    title.frame(width: min(300, width * 0.38), alignment: .leading)
                    list.frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: 14) { title; list }
            }
        }
        .padding(18)
        .background {
            ZStack {
                GamesUI.pane()
                CourtArtwork(style: .halfCourt)
                    .opacity(0.06)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .allowsHitTesting(false)
            }
        }
    }

    private func categoryTitle(_ c: GameLeaderboard.Column) -> String {
        if c.perGameApplies && perGame {
            return isChinese ? "场均\n\(c.long(chinese: true))" : "\(c.long(chinese: false).uppercased())\nPER GAME"
        }
        if c == .minutes { return isChinese ? "场均\n在场时间" : "MINUTES\nPER GAME" }
        return c.long(chinese: isChinese).uppercased()
    }

    private func chips(_ cats: [GameLeaderboard.Column], selected: GameLeaderboard.Column) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(cats) { c in
                Button {
                    withAnimation(.snappy) { sortRaw = c.rawValue }
                } label: {
                    Text(c.title(chinese: isChinese))
                        .font(GamesUI.font(13, .bold))
                        .foregroundStyle(c == selected ? Color.primary : Color.primary.opacity(0.75))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(c == selected ? AnyShapeStyle(GamesUI.lead) : AnyShapeStyle(Color.primary.opacity(0.08)), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("games.leaderboard.category.\(c.rawValue)")
            }
        }
    }

    private func rankedRow(rank: Int, row: GameLeaderboard.Row, column: GameLeaderboard.Column, first: Bool) -> some View {
        let s = students.first { $0.id == row.playerId }
        return Button { open(row.playerId) } label: {
            HStack(spacing: 12) {
                HStack(spacing: 0) {
                    Rectangle().fill(first ? GamesUI.accent : .clear).frame(width: 3)
                    Text("\(rank)").font(GamesUI.font(18)).foregroundStyle(.primary).frame(width: 30)
                }
                .frame(height: 52)
                .background(Color.primary.opacity(0.05))
                Group {
                    if let s { StudentAvatarView(student: s, size: 40) } else { Circle().fill(.primary.opacity(0.12)).frame(width: 40, height: 40) }
                }
                GamesUI.nameLines(s, chinese: isChinese)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(text(row.value(column, perGame: perGame), column))
                        .font(GamesUI.font(28))
                        .monospacedDigit()
                        .foregroundStyle(first ? GamesUI.lead : .primary)
                    if column == .fieldGoal, row.attempts > 0 {
                        Text("\(row.made)/\(row.attempts)").font(GamesUI.font(12, .medium)).foregroundStyle(.primary.opacity(0.5))
                    }
                }
            }
            .padding(.trailing, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.06)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("games.leaderboard.row")
    }

    private func tableToggle(_ count: Int) -> some View {
        Button {
            withAnimation(.snappy) { showsTable.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(showsTable ? (isChinese ? "收起完整数据表" : "Hide the full table")
                                : (isChinese ? "完整数据表 · \(count) 人" : "Full table · \(count) players"))
                Image(systemName: showsTable ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .font(GamesUI.font(15, .bold))
            .foregroundStyle(GamesUI.accent)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("games.leaderboard.table")
    }

    // MARK: Controls

    private func pill(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(GamesUI.font(14, .bold))
                .foregroundStyle(on ? Color.primary : Color.secondary)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? Color.primary.opacity(0.14) : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var scopePicker: some View {
        if hasOtherSessions {
            HStack(spacing: 2) {
                pill(isChinese ? "本次课" : "This session", on: scope == .session) { chosenScope = .session; showAll = false }
                pill(monthTitle, on: scope == .month) { chosenScope = .month; showAll = false }
                pill(isChinese ? "整个训练班" : "Class", on: scope == .program) { chosenScope = .program; showAll = false }
            }
            .padding(3)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .fixedSize()
            .accessibilityIdentifier("games.leaderboard.scope")
        }
    }

    private var modePicker: some View {
        HStack(spacing: 2) {
            pill(isChinese ? "场均" : "Per game", on: perGame) { perGame = true }
            pill(isChinese ? "总计" : "Totals", on: !perGame) { perGame = false }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: Capsule())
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
                        .font(GamesUI.font(12, .semibold)).foregroundStyle(.primary.opacity(0.5))
                        .frame(height: 30, alignment: .leading)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                        nameCell(rank: i + 1, row.playerId)
                            .frame(height: rowHeight)
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(.primary.opacity(0.06)).frame(height: 1) } }
                            .contentShape(Rectangle())
                            .onTapGesture { open(row.playerId) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("games.leaderboard.tableRow")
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
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(.primary.opacity(0.06)).frame(height: 1) } }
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
                        .font(GamesUI.font(15, .bold))
                        .padding(.top, 10)
                }
                .buttonStyle(.plain)
                .foregroundStyle(GamesUI.accent)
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
            .font(GamesUI.font(12, .bold))
            .foregroundStyle(on ? GamesUI.accent : .primary.opacity(0.5))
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
            Text("\(rank)").font(GamesUI.font(13, .semibold)).foregroundStyle(.primary.opacity(0.35))
                .frame(width: 18, alignment: .trailing)
            if let s = students.first(where: { $0.id == id }) {
                StudentAvatarView(student: s, size: 28)
            } else {
                Circle().fill(Color.secondary.opacity(0.2)).frame(width: 28, height: 28)
            }
            Text(students.first { $0.id == id }?.primaryDisplayName ?? (isChinese ? "队员" : "Player"))
                .font(GamesUI.font(16, .semibold)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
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
                .font(GamesUI.font(17, leads ? .heavy : (sorted ? .bold : .medium)))
                .monospacedDigit()
                .foregroundStyle(v == nil || v == 0 ? Color.primary.opacity(0.3) : (leads ? GamesUI.lead : .primary))
            if c == .fieldGoal, row.attempts > 0 {
                Text("\(row.made)/\(row.attempts)").font(GamesUI.font(11, .medium)).foregroundStyle(.primary.opacity(0.5))
            }
        }
        .frame(width: columnWidth, height: rowHeight)
        .background(sorted ? Color.primary.opacity(0.05) : .clear)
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
        .font(.caption).foregroundStyle(.primary.opacity(0.4))
        .fixedSize(horizontal: false, vertical: true)
    }
}
