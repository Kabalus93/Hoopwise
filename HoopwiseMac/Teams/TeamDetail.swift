import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation

// THE TEAM (LEDGER TEM-010…030, TMD-001…006): hero (badge, name, coach,
// venue, the record against opponents, the next game, the team's colour as a
// wash) and THREE PARTS (16 Dec 2026 — it was one long page of eight blocks):
// PLAYERS = a stat card each, coaches too, in one format at a time, ranked,
// with the team's records and who plays well together (Services/
// SquadStats.swift; a card opens the player's page; right-click: profile,
// remove — undoable) · GAMES = the record, every result (Game Days and the
// games among ourselves), the next game, practices, media · PLAYBOOK = the
// practice focus, the shelves (plays as drawings → the breakdown; notes;
// add, remove, reorder; focus plays marked), the standards. Every change goes
// through TeamStore.update and is undoable.

struct TeamDetail: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var library: [JournalPlay]
    let teamId: UUID
    let model: WindowModel
    var onDeleted: () -> Void = {}

    @State private var editing = false
    @State private var movingOrganization = false
    @State private var choosingFocus = false
    @State private var addingPlayers = false
    @State private var addingTo: TeamPlaybook.Kind?
    @State private var breakdown: SessionPlayRef?
    @State private var playerPage: UUID?
    @State private var confirmingDelete = false
    @State private var gameSheet: GameSheetTarget?
    @State private var pinTick = 0
    @AppStorage("team.page.tab") private var tabRaw = TeamPageTab.players.rawValue
    @AppStorage("team.page.sort") private var sortRaw = SquadStats.Stat.overall.rawValue
    /// The format the cards are in (0 = the one played most).
    @State private var formatChoice = 0
    @State private var showAllResults = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var tab: TeamPageTab { TeamPageTab(rawValue: tabRaw) ?? .players }
    private var sort: SquadStats.Stat { SquadStats.Stat(rawValue: sortRaw) ?? .overall }

    struct GameSheetTarget: Identifiable { let id = UUID(); let session: SessionEvent? }

    private var team: Team? { data.teams.first { $0.id == teamId } }

    var body: some View {
        if let team {
            content(team)
        } else {
            ContentUnavailableView(tr("This Team Is Gone", "这支球队已删除"), systemImage: "person.3.sequence")
        }
    }

    private func content(_ team: Team) -> some View {
        let roster = TeamRoster(team: team, dataManager: data)
        let results = SquadStats.results(teamId: team.id, sessions: data.sessionEvents, chinese: zh)
        return GeometryReader { geo in
            let wide = geo.size.width >= 1050
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero(team, roster: roster, results: results)
                    TeamTabBar(selection: Binding(get: { tab }, set: { tabRaw = $0.rawValue }),
                               accent: Color(hex: team.colorHex),
                               counts: [.players: roster.count, .games: results.count, .playbook: team.playbook.playCount])
                    switch tab {
                    case .players: playersTab(team, roster: roster)
                    case .games: gamesTab(team, results: results, wide: wide)
                    case .playbook: playbookTab(team, wide: wide)
                    }
                }
                .padding(22)
                .frame(maxWidth: 1500, alignment: .leading)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(pinTick >= 0 && HomePins.isPinned(teamId) ? tr("Unpin from Home", "从首页取消固定") : tr("Pin to Home", "固定到首页")) {
                        HomePins.toggle(teamId); pinTick += 1
                    }
                    .accessibilityIdentifier("team.pin")
                    Button(tr("Edit Team…", "编辑球队…")) { editing = true }
                    Button(tr("Add Players…", "添加队员…")) { addingPlayers = true }
                    if OrganizationStore.hasSeveral {
                        Button(tr("Move to Another Organization…", "移到另一个机构…")) { movingOrganization = true }
                            .accessibilityIdentifier("team.moveOrganization")
                    }
                    Divider()
                    Button(tr("Delete Team…", "删除球队…"), role: .destructive) { confirmingDelete = true }
                } label: { Label(tr("Team", "球队"), systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("team.menu")
            }
        }
        .onAppear {
            #if DEBUG
            // HOOPWISE_MAC_TEAM_SHEET=breakdown|player|gameday|focus opens that sheet.
            switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_TEAM_SHEET"] {
            case "breakdown": breakdown = team.playbook.focusPlays.first ?? team.playbook.allPlays.first?.ref
            case "player": playerPage = team.playerIds.first
            case "gameday":
                gameSheet = GameSheetTarget(session: data.sessionEvents.first { $0.curriculum.teamId == team.id && $0.sessionType == .game })
            case "focus": choosingFocus = true
            default: break
            }
            #endif
        }
        .sheet(isPresented: $editing) { TeamEditor(team: team) }
        .sheet(isPresented: $movingOrganization) {
            MacOrganizationMoveSheet(title: team.name, current: data.organizationScope.of(team)) { _ in
                OrganizationMovePlan(members: [.team(team.id)],
                                     lines: [tr("\(team.name), its practices and games — its players stay where they are",
                                                "球队「\(team.name)」及其训练和比赛（队员不移动）")])
            }
            .environmentObject(data)
        }
        .sheet(isPresented: $choosingFocus) { TeamFocusSheet(team: team) }
        .sheet(isPresented: $addingPlayers) { TeamAddPlayersSheet(team: team) }
        .sheet(item: $addingTo) { kind in
            AddPlaysSheet(existing: team.playbook[kind].plays) { refs in
                change(tr("Add Plays", "添加战术")) { t in
                    var book = t.playbook
                    for r in refs where !book[kind].plays.contains(where: { $0.key == r.key }) { book[kind].plays.append(r) }
                    t.playbook = book
                }
            }
        }
        .sheet(item: Binding(get: { breakdown.map(BreakdownTarget.init) }, set: { breakdown = $0?.ref })) { t in
            PlayBreakdownPage(teamId: teamId, ref: t.ref)
        }
        .sheet(item: Binding(get: { playerPage.map(PlayerTarget.init) }, set: { playerPage = $0?.id })) { t in
            TeamPlayerPage(teamId: teamId, playerId: t.id)
        }
        .sheet(item: $gameSheet) { target in GameDayEditor(team: team, editing: target.session) }
        .confirmationDialog(tr("Delete this team?", "删除这支球队？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Team", "删除球队"), role: .destructive) { data.deleteTeam(team); onDeleted() }
        } message: {
            Text(tr("Its players and plays stay in the app; only the team goes. This cannot be undone.",
                    "队员和战术本身不会被删除，只删除这支球队。无法撤销。"))
        }
    }

    private struct BreakdownTarget: Identifiable { let ref: SessionPlayRef; var id: String { ref.key } }
    private struct PlayerTarget: Identifiable { let id: UUID }

    /// One undoable change to the team.
    private func change(_ action: String, _ body: (inout Team) -> Void) {
        guard let before = data.teams.first(where: { $0.id == teamId }) else { return }
        TeamStore.update(teamId, in: data, body)
        undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
        undoManager?.setActionName(action)
    }

    // MARK: - Hero

    /// The team: badge, name, coach · venue · players, the next game, and
    /// the record against opponents. (The faces left the header: the cards
    /// under it are the people.)
    private func hero(_ team: Team, roster: TeamRoster, results: [SquadStats.Result]) -> some View {
        let colour = Color(hex: team.colorHex)
        let record = SquadStats.record(results).all
        let next = data.sessionEvents
            .filter { $0.curriculum.teamId == team.id && $0.sessionType == .game && $0.endTime >= Date()
                      && !SessionLifecycle.didNotHappen($0) && $0.status != .completed }
            .min { $0.startTime < $1.startTime }
        return HStack(alignment: .center, spacing: 18) {
            TeamBadge(team: team, size: 76)
            VStack(alignment: .leading, spacing: 4) {
                Text(team.name).font(.mac(.largeTitle))
                Text([team.coachName, team.homeVenue, tr(plural(roster.count, "player"), "\(roster.count) 名队员")]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if let next {
                    let plan = next.curriculum.gamePlan ?? GamePlan()
                    Button {
                        openWindow(value: MacRoute.session(next.id))
                    } label: {
                        Label(tr("Next ", "下一场 ") + (plan.isHome ? "vs " : "@ ") + plan.opponentName(chinese: zh) + " · "
                              + next.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()),
                              systemImage: "flag.checkered")
                    }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("team.hero.next")
                }
            }
            Spacer()
            if record.games > 0 {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(record.text).font(StatCardInk.cond(46)).monospacedDigit()
                    Text(tr("RECORD", "对外战绩")).font(StatCardInk.cond(12, .semibold)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("team.hero.record")
            }
        }
        .padding(18)
        .background(LinearGradient(colors: [colour.opacity(0.28), colour.opacity(0.05)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team.macHeader")
    }

    // MARK: - Blocks

    private func block<C: View, T: View>(_ title: String, _ icon: String, id: String,
                                         @ViewBuilder trailing: () -> T, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: icon).font(.mac(.title3))
                Spacer()
                trailing()
            }
            content()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    private func focus(_ team: Team) -> some View {
        let book = team.playbook
        let plays = book.focusPlays
        return block(tr("Practice Focus", "训练重点"), "scope", id: "team.focus") {
            if book.playCount > 0 {
                Button(plays.isEmpty ? tr("Choose Plays…", "选择战术…") : tr("Change…", "更改…")) { choosingFocus = true }
                    .accessibilityIdentifier("team.focus.edit")
            }
        } content: {
            if plays.isEmpty {
                Text(book.playCount == 0
                     ? tr("Add plays to the playbook, then pick the ones practice works on now.", "先在战术本里添加战术，再选出当前要练的。")
                     : tr("Pick the plays practice works on now. Team practices build their plan from them — the roles' drills, the skills they need, the plays.",
                          "选出当前要练的战术。球队训练会用它们的号位练习、所需技术和战术来生成计划。"))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(plays, id: \.key) { ref in
                        let roles = book.breakdowns[ref.key]?.roles ?? []
                        let drills = Set(roles.flatMap(\.drillIds)).count
                        Button { breakdown = ref } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "scope").foregroundStyle(.orange).frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(library.first { $0.isNamed(by: ref) }?.name ?? ref.name).font(.headline)
                                    Text(roles.isEmpty ? tr("Not broken down yet", "还没拆解") : tr("\(roles.count) roles · \(drills) drills", "\(roles.count) 个号位 · \(drills) 个练习"))
                                        .foregroundStyle(roles.isEmpty ? Color.orange : .secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 5).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("team.focus.play")
                        Divider()
                    }
                }
                let skills = book.skills(in: plays).compactMap { ActivityType(rawValue: $0)?.title }
                if !skills.isEmpty {
                    Text(tr("Skills it needs: ", "需要的技术：") + skills.joined(separator: " · ")).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func playbook(_ team: Team) -> some View {
        let book = team.playbook
        let empty = TeamPlaybook.Kind.allCases.filter { book[$0].isEmpty }
        return block(tr("Playbook", "战术本"), "sportscourt", id: "team.playbook") {
            if !empty.isEmpty {
                Menu(tr("Add a Section", "添加分类")) {
                    ForEach(empty) { kind in Button(kind.title) { addingTo = kind } }
                }
                .fixedSize()
                .accessibilityIdentifier("team.addSection")
            }
        } content: {
            let filled = TeamPlaybook.Kind.allCases.filter { !book[$0].isEmpty }
            if filled.isEmpty {
                Text(tr("No plays yet. Add a section: base offense, transition, against zone, BLOB, SLOB, press break, defense.",
                        "还没有战术。添加一个分类：基础进攻、攻防转换、打联防、底线球、边线球、破紧逼、防守。")).foregroundStyle(.secondary)
            }
            ForEach(filled) { kind in PlaybookShelf(team: team, kind: kind, library: library, open: { breakdown = $0 },
                                                    add: { addingTo = kind }, change: change) }
        }
    }

    private func standards(_ team: Team) -> some View {
        let demands = team.playbook.skillDemands
        return block(tr("Standards", "标准"), "checklist", id: "team.standards") { EmptyView() } content: {
            if demands.isEmpty {
                Text(tr("Break plays down into roles to see what the system leans on.", "把战术拆解到号位，就能看到体系依赖哪些技术。")).foregroundStyle(.secondary)
            } else {
                Text(tr("Our system leans on", "我们的体系依赖")).foregroundStyle(.secondary)
                ForEach(demands) { d in
                    HStack(alignment: .firstTextBaseline) {
                        Label(ActivityType(rawValue: d.skill)?.title ?? d.skill, systemImage: ActivityType(rawValue: d.skill)?.icon ?? "circle")
                            .frame(width: 180, alignment: .leading)
                        Text(tr(plural(d.roles.count, "role"), "\(d.roles.count) 个号位")).monospacedDigit().foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
                        Text(d.roles.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }

    // MARK: - Players (16 Dec 2026 — the roster table became stat cards)

    @ViewBuilder
    private func playersTab(_ team: Team, roster: TeamRoster) -> some View {
        let people = roster.everyone(data)
        let coachIds = Set(roster.coaches.map(\.id))
        let members = Set(team.playerIds)
        let group = SquadStats.group(teamId: team.id, members: members, sessions: data.sessionEvents)
        let format = group.format(formatChoice)
        let order = format.map { group.ranked(people.map(\.id), format: $0, by: sort) } ?? people.map(\.id)
        let leaders = format.map { group.leaders(format: $0) } ?? [:]
        let records = format.map { group.records(format: $0) } ?? []
        let together = SquadStats.together(teamId: team.id, members: members, sessions: data.sessionEvents)
        let book = team.playbook
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                if group.formats.count >= 2 {
                    SquadFormatPicker(group: group, selection: Binding(get: { format ?? formatChoice }, set: { formatChoice = $0 }))
                } else if let format {
                    Text(tr("\(SquadStats.formatLabel(format, chinese: false)) games", "\(SquadStats.formatLabel(format, chinese: true)) 比赛"))
                        .font(.headline).foregroundStyle(.secondary)
                }
                if !group.isEmpty { SquadSortMenu(selection: Binding(get: { sort }, set: { sortRaw = $0.rawValue })) }
                Spacer()
                Button(tr("Add Players…", "添加队员…")) { addingPlayers = true }.accessibilityIdentifier("team.addPlayers")
            }
            if people.isEmpty {
                Text(tr("No players yet. Add athletes and coaches from your organization.", "还没有队员。从机构添加学员和教练。"))
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                ForEach(Array(order.enumerated()), id: \.element) { index, id in
                    if let person = people.first(where: { $0.id == id }) {
                        let isCoach = coachIds.contains(id)
                        let ranked = format.flatMap { f in group.line(id, format: f).flatMap { sort.value($0) }.map { sort.ranks($0) } } ?? false
                        let facts = MemberCardFacts.make(person, isCoach: isCoach, group: group, format: format,
                                                         rank: ranked ? index + 1 : nil, leads: leaders[id] ?? [], records: records,
                                                         badge: isCoach ? nil : data.badge(for: id),
                                                         footer: teamRoleLine(roles: book.roles(of: id).count, drills: book.workout(for: id).count, chinese: zh),
                                                         chinese: zh)
                        Button { playerPage = id } label: {
                            TeamMemberCard(facts: facts, accent: Color(hex: team.colorHex)) { size in
                                AthleteAvatar(student: person, size: size)
                            }
                        }
                        .buttonStyle(.plain)
                        .help(facts.badgeReason ?? "")
                        .contextMenu {
                            Button(tr("Open Player Page", "打开队员页面")) { playerPage = id }
                            if isCoach {
                                Button(tr("Open Coach", "打开教练")) { model.show(.coach(id)) }
                            } else {
                                Button(tr("Open Athlete", "打开学员")) { openWindow(value: MacRoute.athlete(id)) }
                            }
                            Divider()
                            Button(tr("Remove from Team", "移出球队"), role: .destructive) {
                                change(tr("Remove from Team", "移出球队")) { $0.playerIds.removeAll { $0 == id } }
                            }
                        }
                        .accessibilityIdentifier(isCoach ? "team.coach" : "team.athlete")
                    }
                }
            }
            if !records.isEmpty || !together.isEmpty {
                SquadInsightsPanel(records: records, format: format, together: together) { id in
                    people.first { $0.id == id }?.primaryDisplayName ?? "—"
                }
                .frame(maxWidth: 760, alignment: .leading)
            }
            if let format {
                Text(tr("\(SquadStats.formatLabel(format, chinese: false)) games in \(team.name)'s practices and Game Days, ranked by \(sort.title(chinese: false).lowercased()) a game. Gold = the team's best, orange = a team record. Each profile holds all their games." + (sort == .overall ? " " + SquadStats.Stat.gameScoreNote(chinese: false) : ""),
                        "只统计\(team.name)的训练和比赛日里的 \(SquadStats.formatLabel(format, chinese: true)) 比赛，按每场\(sort.title(chinese: true))排名。金色 = 全队最高，橙色 = 全队纪录。每人的全部比赛在其资料页。" + (sort == .overall ? SquadStats.Stat.gameScoreNote(chinese: true) : "")))
                    .font(.callout).foregroundStyle(.secondary)
            } else if !people.isEmpty {
                Text(tr("Once the team plays games in its practices or Game Days, each card fills in — 3v3 and 5v5 kept apart.",
                        "球队训练或比赛日打过比赛后，每个人的数据卡会显示在这里——3v3 和 5v5 分开统计。"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Games

    @ViewBuilder
    private func gamesTab(_ team: Team, results: [SquadStats.Result], wide: Bool) -> some View {
        let record = SquadStats.record(results)
        let scrimmages = results.filter { !$0.isGameDay }.count
        if wide {
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    if record.all.games > 0 || scrimmages > 0 {
                        SquadRecordStrip(record: record.all, byFormat: record.byFormat, scrimmages: scrimmages)
                    }
                    resultsBlock(team, results: results)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 22) { gameDay(team); practices(team); TeamMediaStrip(team: team) }
                    .frame(width: 440, alignment: .topLeading)
            }
        } else {
            if record.all.games > 0 || scrimmages > 0 {
                SquadRecordStrip(record: record.all, byFormat: record.byFormat, scrimmages: scrimmages)
            }
            gameDay(team)
            resultsBlock(team, results: results)
            practices(team)
            TeamMediaStrip(team: team)
        }
    }

    /// Every result: Game Days and the games among ourselves, newest first.
    @ViewBuilder
    private func resultsBlock(_ team: Team, results: [SquadStats.Result]) -> some View {
        if results.isEmpty {
            Text(tr("No games yet. Score a game in a team practice, or schedule a Game Day.", "还没有比赛。在球队训练中记一场比赛，或安排一个比赛日。"))
                .foregroundStyle(.secondary)
        } else {
            let shown = showAllResults ? results : Array(results.prefix(10))
            VStack(alignment: .leading, spacing: 2) {
                StatCardInk.title(tr("Results", "比赛结果")).padding(.horizontal, 14).padding(.top, 12)
                ForEach(shown) { result in
                    Button { openWindow(value: MacRoute.session(result.sessionId)) } label: {
                        SquadResultRow(result: result, teamName: team.name)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("team.result")
                    if result.id != shown.last?.id { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.horizontal, 14) }
                }
                if results.count > 10 {
                    Button(showAllResults ? tr("Show Fewer", "收起") : tr("Show All \(results.count)", "全部 \(results.count) 场")) {
                        showAllResults.toggle()
                    }
                    .buttonStyle(.link)
                    .padding(.horizontal, 14).padding(.bottom, 12)
                }
            }
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StatCardInk.pane(accent: .clear))
            .environment(\.colorScheme, .dark)
        }
    }

    // MARK: - Playbook

    @ViewBuilder
    private func playbookTab(_ team: Team, wide: Bool) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 22) {
                playbook(team).frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 22) { focus(team); standards(team) }
                    .frame(width: 420, alignment: .topLeading)
            }
        } else {
            focus(team); playbook(team); standards(team)
        }
    }

    // MARK: - Game day, practices

    private func gameDay(_ team: Team) -> some View {
        let games = data.sessionEvents.filter { $0.curriculum.teamId == team.id && $0.sessionType == .game }
        let upcoming = games.filter { $0.endTime >= Date() && !SessionLifecycle.didNotHappen($0) && $0.status != .completed }
            .sorted { $0.startTime < $1.startTime }
        // Played games are under Results, with the games among ourselves.
        return block(tr("Game Day", "比赛日"), "flag.checkered", id: "team.gameDay") {
            Button(tr("Schedule a Game…", "安排比赛…")) { gameSheet = GameSheetTarget(session: nil) }
                .accessibilityIdentifier("team.gameDay.schedule")
        } content: {
            if let next = upcoming.first {
                nextGame(next)
            } else {
                Text(tr("Schedule a game: the opponent, when, the lineup, the plays to run and the keys to the game.",
                        "安排一场比赛：对手、时间、阵容、要打的战术和比赛要点。")).foregroundStyle(.secondary)
            }
            ForEach(Array(upcoming.dropFirst().prefix(3))) { g in gameRow(g) }
        }
    }

    private func nextGame(_ session: SessionEvent) -> some View {
        let plan = session.curriculum.gamePlan ?? GamePlan()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("NEXT", "下一场")).font(.caption.weight(.bold)).foregroundStyle(.orange)
                Text((plan.isHome ? tr("vs ", "对 ") : "@ ") + plan.opponentName(chinese: zh))
                    .font(.mac(.title2))
                Spacer()
                Button(tr("Plan…", "计划…")) { gameSheet = GameSheetTarget(session: session) }.accessibilityIdentifier("team.gameDay.plan")
                Button(tr("Open", "打开")) { openWindow(value: MacRoute.session(session.id)) }.accessibilityIdentifier("team.gameDay.open")
            }
            Text([session.startTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute()), session.location]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
            if !plan.starters.isEmpty {
                HStack(spacing: 6) {
                    ForEach(plan.starters, id: \.self) { id in
                        if let p = data.gamePerson(id) { AthleteAvatar(student: p, size: 28).help(p.primaryDisplayName) }
                    }
                    Text(tr(plural(plan.starters.count, "starter") + " · " + plural(session.curriculum.plays.count, "play") + " · " + plural(plan.keys.count, "key"),
                            "首发 \(plan.starters.count) 人 · \(session.curriculum.plays.count) 个战术 · \(plan.keys.count) 个要点"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team.gameDay.next")
    }

    private func gameRow(_ session: SessionEvent) -> some View {
        let plan = session.curriculum.gamePlan ?? GamePlan()
        let score = GameDay.score(of: session)
        return Button { openWindow(value: MacRoute.session(session.id)) } label: {
            HStack {
                Text((plan.isHome ? tr("vs ", "对 ") : "@ ") + plan.opponentName(chinese: zh)).lineLimit(1)
                Spacer()
                if let score, session.startTime < Date() {
                    Text(score.text(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                        .monospacedDigit().foregroundStyle(score.won ? Color.green : (score.tied ? .secondary : .red))
                }
                Text(session.startTime.formatted(.dateTime.month(.abbreviated).day())).foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(.vertical, 3).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("team.gameDay.row")
    }

    private func practices(_ team: Team) -> some View {
        let list = data.sessionEvents.filter { $0.curriculum.teamId == team.id && $0.sessionType == .teamPractice && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime > $1.startTime }
        return block(tr("Practices · \(list.count)", "训练 · \(list.count)"), "figure.basketball", id: "team.practices") { EmptyView() } content: {
            if list.isEmpty {
                Text(tr("Create a Team Practice from New Session (⌘N) and choose this team.", "用“新建课程”（⌘N）创建球队训练并选择这支球队。"))
                    .foregroundStyle(.secondary)
            }
            ForEach(list.prefix(6)) { s in
                Button { openWindow(value: MacRoute.session(s.id)) } label: {
                    HStack {
                        Text(s.title).lineLimit(1)
                        Spacer()
                        if s.startTime < Date() {
                            // Present, a coach on the session, or in one of its games.
                            let there = SquadStats.there(s, roster: Set(team.playerIds))
                            Text(tr("\(there) there", "到场 \(there)")).foregroundStyle(.secondary)
                        }
                        Text(s.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// "1 play", "3 plays".
func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

// MARK: - A playbook section as a shelf

private struct PlaybookShelf: View {
    @EnvironmentObject private var data: DataManager
    let team: Team
    let kind: TeamPlaybook.Kind
    let library: [JournalPlay]
    let open: (SessionPlayRef) -> Void
    let add: () -> Void
    let change: (String, (inout Team) -> Void) -> Void
    @State private var notes = ""
    @State private var saving: Task<Void, Never>?

    var body: some View {
        let section = team.playbook[kind]
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(kind.title, systemImage: kind.icon).font(.headline)
                Text(kind.hint).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Add Plays…", "添加战术…"), action: add).controlSize(.small)
                    .accessibilityIdentifier("team.section.add")
            }
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Array(section.plays.enumerated()), id: \.element.key) { i, ref in
                        tile(ref, roles: team.playbook.breakdowns[ref.key]?.roles.count ?? 0)
                            .contextMenu {
                                Button(tr("Open Breakdown", "打开拆解")) { open(ref) }
                                Button(tr("Move Left", "左移")) { move(i, -1) }.disabled(i == 0)
                                Button(tr("Move Right", "右移")) { move(i, 1) }.disabled(i == section.plays.count - 1)
                                Divider()
                                Button(tr("Remove from \(kind.title)", "从\(kind.title)移除"), role: .destructive) {
                                    change(tr("Remove Play", "移除战术")) { t in
                                        var book = t.playbook
                                        book[kind].plays.removeAll { $0.key == ref.key }
                                        t.playbook = book
                                    }
                                }
                            }
                    }
                }
                .padding(.bottom, 4)
            }
            TextField(tr("Notes on \(kind.title)", "\(kind.title)备注"), text: $notes, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .onChange(of: notes) { _, _ in scheduleSave() }
                .onSubmit(saveNotes)
                .accessibilityIdentifier("team.section.notes")
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .onAppear { notes = section.notes }
        .onDisappear(perform: saveNotes)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team.section.\(kind.rawValue)")
    }

    private func tile(_ ref: SessionPlayRef, roles: Int) -> some View {
        let found = library.first { $0.isNamed(by: ref) }
        return Button { open(ref) } label: {
            VStack(alignment: .leading, spacing: 4) {
                JournalPlayDiagramView(diagram: found?.conceptPart?.sortedSteps.first?.diagram ?? JournalPlayDiagram(), court: found?.court ?? .half)
                    .aspectRatio(JournalPlayCourt.aspectRatio(found?.court ?? .half), contentMode: .fit)
                    .frame(height: 104)
                    .padding(4)
                    .background(JPalette.courtTile, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .topLeading) {
                        if team.playbook.focus.contains(ref.key) {
                            Text(tr("FOCUS", "重点")).font(.caption2.weight(.heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color.orange, in: Capsule()).padding(6)
                                .help(tr("Practice works on this play now", "当前训练重点"))
                        }
                    }
                Text(found?.name ?? ref.name).font(.callout.weight(.medium)).lineLimit(1)
                Text(roles == 0 ? tr("Not broken down", "未拆解") : tr("\(roles) roles", "\(roles) 个号位"))
                    .font(.caption).foregroundStyle(roles == 0 ? Color.orange : .secondary)
            }
            .frame(width: 150, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("team.play")
    }

    private func move(_ index: Int, _ step: Int) {
        change(tr("Move Play", "移动战术")) { t in
            var book = t.playbook
            let to = index + step
            guard book[kind].plays.indices.contains(to) else { return }
            book[kind].plays.swapAt(index, to)
            t.playbook = book
        }
    }

    private func scheduleSave() {
        saving?.cancel()
        saving = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            saveNotes()
        }
    }

    private func saveNotes() {
        saving?.cancel()
        let text = notes
        guard text != (data.teams.first { $0.id == team.id }?.playbook[kind].notes ?? "") else { return }
        TeamStore.update(team.id, in: data) { t in
            var book = t.playbook
            book[kind].notes = text
            t.playbook = book
        }
    }
}

// MARK: - Focus, add players

struct TeamFocusSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let team: Team
    @State private var chosen: Set<String>

    init(team: Team) {
        self.team = team
        _chosen = State(initialValue: Set(team.playbook.focus))
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(TeamPlaybook.Kind.allCases.filter { !team.playbook[$0].plays.isEmpty }) { kind in
                    Section(kind.title) {
                        ForEach(team.playbook[kind].plays, id: \.key) { ref in
                            Toggle(ref.name, isOn: Binding(get: { chosen.contains(ref.key) }, set: { on in
                                if on { chosen.insert(ref.key) } else { chosen.remove(ref.key) }
                            }))
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("team.focus.option")
                        }
                    }
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Text(tr("Team practices build their plan from these.", "球队训练会根据这些生成计划。")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) {
                    let before = data.teams.first { $0.id == team.id }
                    let ordered = team.playbook.allPlays.map(\.ref.key).filter { chosen.contains($0) }
                    TeamStore.update(team.id, in: data) { t in var b = t.playbook; b.focus = ordered; t.playbook = b }
                    if let before {
                        undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
                        undoManager?.setActionName(tr("Change Focus", "更改重点"))
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("team.focus.save")
            }
            .padding(14)
        }
        .frame(width: 440, height: 520)
    }
}

/// Athletes and organization coaches not on the team, in its organization.
struct TeamAddPlayersSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let team: Team
    @State private var query = ""
    @State private var chosen = Set<UUID>()

    var body: some View {
        let scope = data.organizationScope
        let org = scope.of(team)
        let athletes = data.students
            .filter { !team.playerIds.contains($0.id) && (!OrganizationStore.hasSeveral || scope.of($0) == org) }
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        let coaches = data.staffCoaches.filter { $0.isActive && !team.playerIds.contains($0.id) }
            .filter { query.isEmpty || $0.matchesSearch(query) }
        VStack(spacing: 0) {
            TextField(tr("Search", "搜索"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List {
                if !coaches.isEmpty {
                    Section(tr("Coaches", "教练")) {
                        ForEach(coaches) { c in row(c.id, Text(c.name), nil) }
                    }
                }
                Section(tr("Athletes", "学员")) {
                    ForEach(athletes) { s in row(s.id, Text(s.primaryDisplayName), s) }
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Add \(chosen.count)", "添加 \(chosen.count) 人")) {
                    let before = data.teams.first { $0.id == team.id }
                    TeamStore.update(team.id, in: data) { t in
                        for id in chosen where !t.playerIds.contains(id) { t.playerIds.append(id) }
                    }
                    if let before {
                        undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
                        undoManager?.setActionName(tr("Add Players", "添加队员"))
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
                .accessibilityIdentifier("team.addPlayers.done")
            }
            .padding(14)
        }
        .frame(width: 440, height: 560)
    }

    private func row(_ id: UUID, _ label: Text, _ student: Student?) -> some View {
        Toggle(isOn: Binding(get: { chosen.contains(id) }, set: { on in if on { chosen.insert(id) } else { chosen.remove(id) } })) {
            HStack(spacing: 8) {
                if let student { AthleteAvatar(student: student, size: 22) }
                label
            }
        }
        .toggleStyle(.checkbox)
    }
}

// MARK: - Media

/// The team's photos and videos, named in Photos: add from Photos or Files,
/// open, remove (stays in Photos; undoable).
struct TeamMediaStrip: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let team: Team
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickerShown = false
    @State private var importing = false
    @State private var viewing: VaultPhoto?
    @State private var posting = false

    var body: some View {
        let media = team.playbook.media
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(tr("Media · \(media.count)", "媒体 · \(media.count)"), systemImage: "photo.on.rectangle").font(.mac(.title3))
                Spacer()
                Button(tr("Make a Team Post…", "制作球队海报…")) { posting = true }
                    .accessibilityIdentifier("team.media.makePost")
                Menu(tr("Add", "添加")) {
                    Button(tr("From Photos…", "从照片…")) { pickerShown = true }
                    Button(tr("From Files…", "从文件…")) { importing = true }
                }
                .fixedSize()
                .accessibilityIdentifier("team.media.add")
            }
            if media.isEmpty {
                Text(tr("Photos and videos of the team, kept in your Photos library.", "球队的照片和视频，保存在你的照片图库中。")).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(media, id: \.self) { m in
                            VaultThumb(entry: m)
                                .onTapGesture(count: 2) { viewing = m }
                                .contextMenu {
                                    Button(tr("Open", "打开")) { viewing = m }
                                    Button(tr("Remove from the Team (Stays in Photos)", "从球队移除（照片中保留）"), role: .destructive) { remove(m) }
                                }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team.media")
        .sheet(isPresented: $posting) { TeamPostSheet(teamId: team.id) }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_TEAM_SHEET"] == "post" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { posting = true }
            }
        }
        #endif
        .photosPicker(isPresented: $pickerShown, selection: $picked, matching: .any(of: [.videos, .images]), photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            add(PhotoVault.entries(localIds: ids))
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let scoped = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
                let ids = await VaultFileImport.importIntoPhotos(urls)
                for (url, on) in scoped where on { url.stopAccessingSecurityScopedResource() }
                add(PhotoVault.entries(localIds: ids))
            }
        }
        .sheet(item: Binding(get: { viewing.map(Viewing.init) }, set: { viewing = $0?.entry })) { v in
            VStack(spacing: 0) {
                VaultFull(entry: v.entry).frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { viewing = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 820, height: 640)
        }
    }

    private struct Viewing: Identifiable { let entry: VaultPhoto; var id: String { entry.localId } }

    private func add(_ entries: [VaultPhoto]) {
        guard !entries.isEmpty else { return }
        let before = team.playbook.media
        data.setTeamVault(teamId: team.id) { list in
            for e in entries where !list.contains(where: { $0.localId == e.localId || ($0.cloudId != nil && $0.cloudId == e.cloudId) }) {
                list.append(e)
            }
        }
        let id = team.id
        undoManager?.registerUndo(withTarget: data) { dm in dm.setTeamVault(teamId: id) { $0 = before } }
        undoManager?.setActionName(tr("Add Media", "添加媒体"))
    }

    private func remove(_ m: VaultPhoto) {
        let before = team.playbook.media
        data.setTeamVault(teamId: team.id) { $0.removeAll { $0 == m } }
        let id = team.id
        undoManager?.registerUndo(withTarget: data) { dm in dm.setTeamVault(teamId: id) { $0 = before } }
        undoManager?.setActionName(tr("Remove Media", "移除媒体"))
    }
}

/// A Photos item as a thumbnail (a video marked with its length).
struct VaultThumb: View {
    let entry: VaultPhoto
    var side: CGFloat = 96
    @State private var image: NSImage?
    @State private var isVideo = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 8).fill(.quaternary)
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            if isVideo { Image(systemName: "play.fill").font(.caption).foregroundStyle(.white).padding(5) }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: entry) {
            #if DEBUG
            if let demo = ReelComposition.debugAssets[entry.localId] {
                let generator = AVAssetImageGenerator(asset: demo)
                generator.appliesPreferredTrackTransform = true
                if let cg = try? await generator.image(at: CMTime(seconds: 2, preferredTimescale: 600)).image {
                    image = NSImage(cgImage: cg, size: .zero)
                }
                isVideo = true
                return
            }
            #endif
            guard let asset = PhotoVault.assets(for: [entry]).first?.asset else { return }
            isVideo = asset.mediaType == .video
            image = await PhotoVault.image(asset, side: side * 2)
        }
        .accessibilityIdentifier("team.media.photo")
    }
}

/// A Photos item full size (a video plays).
struct VaultFull: View {
    let entry: VaultPhoto
    @State private var image: NSImage?
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black
            // A sideways drag scrubs the video; it plays on when let go.
            if let player { PlayerSurfaceMac(player: player).scrubsOnDrag(.player(player, resumes: true)) }
            else if let image { Image(nsImage: image).resizable().scaledToFit() }
            else { ProgressView() }
        }
        .task(id: entry) {
            guard let asset = PhotoVault.assets(for: [entry]).first?.asset else { return }
            if asset.mediaType == .video, let av = await VideoPost.asset(for: asset) {
                let p = AVPlayer(playerItem: AVPlayerItem(asset: av))
                player = p
                p.play()
            } else {
                image = await PhotoVault.fullImage(asset)
            }
        }
    }
}
