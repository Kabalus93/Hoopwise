import SwiftUI

// NEW GAME (LEDGER CGM-*): the settings (format, game type, quarters or
// minutes, basket value, shots, bench, player order — each remembered on this
// Mac, as on the iPhone), then the players: the roster on the left, the teams
// as columns on the right — drag a player onto a team's starters or bench, or
// back to the roster; a player's menu does the same. Balance Teams splits the
// pool on the shared TeamBalance (blended skills, chemistry, badges); Undo
// puts the teams back. A Game Day can play "vs <opponent>": our team and the
// opponent's score pad.

struct CreateGameSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let session: SessionEvent
    var onCreated: (SessionGame) -> Void = { _ in }

    @AppStorage(SessionGame.basketValueDefaultsKey) private var basketValue = 2
    @AppStorage("game.playersPerSide") private var playersPerSide = 5
    @AppStorage("game.commonBench") private var commonBench = false
    @AppStorage("game.tracksShots") private var tracksShots = false
    @AppStorage("game.periods.mode") private var periodsMode = ""
    @AppStorage("game.periods.minutes") private var quarterMinutes = 10
    @AppStorage("game.periods.points") private var quarterPoints = 30
    @AppStorage(FloorOrder.defaultsKey) private var floorOrderRaw = FloorOrder.fixed.rawValue
    @State private var gameType: SessionGameType = .twoTeam
    @State private var minutes = 10
    @State private var allPlayers = false
    @State private var againstOpponent = false
    @State private var teams: [GameTeam] = []
    @State private var before: [GameTeam]?
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var opponentName: String? {
        guard session.sessionType == .game, let plan = session.curriculum.gamePlan,
              !plan.opponent.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return plan.opponent
    }

    /// Who can play: present once roll call started (else expected), and the
    /// coaches playing in this session.
    private var pool: [UUID] {
        let expected = AttendanceMath.expectedIds(of: session, programs: data.programs)
        let present = session.actualAttendeeIds
        let athletes = allPlayers || present.isEmpty ? expected + present.filter { !expected.contains($0) } : present
        return athletes + session.curriculum.coachIds.filter { !athletes.contains($0) }
    }

    private var assigned: Set<UUID> { Set(teams.flatMap(\.playerIds)) }
    private var roster: [UUID] { pool.filter { !assigned.contains($0) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                settings.frame(width: 300)
                Divider()
                players
            }
            Divider()
            HStack {
                if gameType != .battleRoyal, teams.contains(where: { !$0.playerIds.isEmpty }) {
                    Text(verdict).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Create Game", "创建比赛"), action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
                    .accessibilityIdentifier("setup.create")
            }
            .padding(14)
        }
        .frame(width: 980, height: 660)
        .onAppear(perform: setUp)
    }

    // MARK: Settings

    private var settings: some View {
        Form {
            if let opponent = opponentName {
                Picker(tr("Opponent", "对手"), selection: $againstOpponent) {
                    Text(tr("vs \(opponent)", "对阵 \(opponent)")).tag(true)
                    Text(tr("Among ourselves", "队内对抗")).tag(false)
                }
                .onChange(of: againstOpponent) { _, _ in resetTeams() }
                .accessibilityIdentifier("setup.opponent")
            }
            if !againstOpponent {
                Picker(tr("Game", "比赛类型"), selection: $gameType) {
                    ForEach(SessionGameType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .onChange(of: gameType) { _, _ in resetTeams() }
            }
            if gameType != .battleRoyal {
                Picker(tr("Format", "人数"), selection: $playersPerSide) {
                    ForEach(2...5, id: \.self) { Text("\($0)v\($0)").tag($0) }
                }
                .accessibilityIdentifier("setup.format")
                Picker(tr("Quarters", "分节"), selection: $periodsMode) {
                    Text(tr("One game", "一场到底")).tag("")
                    Text(tr("4 quarters by time", "4 节 · 按时间")).tag(GamePeriods.Mode.time.rawValue)
                    Text(tr("4 quarters by points", "4 节 · 按分数")).tag(GamePeriods.Mode.points.rawValue)
                }
                .accessibilityIdentifier("setup.quarters")
                if periodsMode == GamePeriods.Mode.time.rawValue {
                    Stepper(tr("Each quarter \(quarterMinutes) min", "每节 \(quarterMinutes) 分钟"), value: $quarterMinutes, in: 2...15)
                } else if periodsMode == GamePeriods.Mode.points.rawValue {
                    Picker(tr("Each quarter", "每节"), selection: $quarterPoints) {
                        ForEach([10, 15, 20, 25, 30, 40, 50, 60], id: \.self) { Text(tr("\($0) points", "\($0) 分")).tag($0) }
                    }
                }
                if let p = chosenPeriods {
                    Text(p.summary(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                }
            }
            if chosenPeriods == nil {
                Stepper(tr("Time \(minutes) min", "时间 \(minutes) 分钟"), value: $minutes, in: 1...40)
                    .accessibilityIdentifier("setup.duration")
            }
            Picker(tr("Basket", "进球分值"), selection: $basketValue) {
                ForEach(1...3, id: \.self) { Text("+\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("setup.basket")
            if gameType != .battleRoyal {
                Picker(tr("Shots", "投篮"), selection: $tracksShots) {
                    Text(tr("Makes only", "只记命中")).tag(false)
                    Text(tr("Makes and misses", "命中和不中")).tag(true)
                }
                .accessibilityIdentifier("setup.shots")
                if !againstOpponent {
                    Picker(tr("Bench", "替补"), selection: $commonBench) {
                        Text(tr("Each team's own", "各队自己的")).tag(false)
                        Text(tr("Common", "共用")).tag(true)
                    }
                    .accessibilityIdentifier("setup.bench")
                }
                Picker(tr("Player order", "球员顺序"), selection: $floorOrderRaw) {
                    ForEach(FloorOrder.allCases, id: \.rawValue) { Text($0.title(chinese: zh)).tag($0.rawValue) }
                }
                .accessibilityIdentifier("setup.floorOrder")
            }
            Toggle(tr("Everyone on the roster (not only present)", "名单上所有人（不只是到场的）"), isOn: $allPlayers)
        }
        .formStyle(.grouped)
    }

    private var chosenPeriods: GamePeriods? {
        guard gameType != .battleRoyal, let mode = GamePeriods.Mode(rawValue: periodsMode) else { return nil }
        return GamePeriods(mode: mode, minutes: quarterMinutes, points: quarterPoints)
    }

    // MARK: Players

    private var players: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(gameType == .battleRoyal ? tr("Everyone plays for themselves", "每人各自为战") : tr("Teams", "队伍"))
                    .font(.headline)
                Spacer()
                if gameType != .battleRoyal && !againstOpponent {
                    Button(tr("Add Team", "添加队伍"), action: addTeam).disabled(teams.count >= GameTeam.presetColors.count)
                    Button(tr("Balance Teams", "平衡分队"), action: balance)
                        .disabled(teams.count < 2 || pool.count < teams.count)
                        .accessibilityIdentifier("setup.balance")
                    if before != nil { Button(tr("Undo", "撤销")) { if let b = before { teams = b; before = nil } } }
                }
            }
            if gameType == .battleRoyal {
                personGrid(pool, drop: nil)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    column(title: tr("Roster · \(roster.count)", "名单 · \(roster.count)"), tint: .secondary) {
                        personGrid(roster, drop: nil)
                    }
                    .dropDestination(for: String.self) { items, _ in move(items, to: nil, starter: false) }
                    ForEach(teams.indices, id: \.self) { i in teamColumn(i) }
                    if againstOpponent, let opponent = opponentName {
                        column(title: opponent, tint: .gray) {
                            Text(tr("Their score is kept on a pad in the game.", "对方得分在比赛中用计分板记录。"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    private func column<Content: View>(title: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
            content()
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func teamColumn(_ i: Int) -> some View {
        let team = teams[i]
        let starters = Array(team.playerIds.prefix(playersPerSide))
        let bench = Array(team.playerIds.dropFirst(playersPerSide))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Menu {
                    ForEach(GameTeam.presetColors, id: \.hex) { preset in
                        Button(GameTeam.localizedColorName(preset.name)) {
                            teams[i].name = preset.name; teams[i].colorHex = preset.hex
                        }
                        .disabled(teams.contains { $0.colorHex == preset.hex } && team.colorHex != preset.hex)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle().fill(Color(hex: team.colorHex)).frame(width: 12, height: 12)
                        Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold))
                    }
                }
                .menuStyle(.button).buttonStyle(.plain).fixedSize()
                Spacer()
                if teams.count > 2 && !againstOpponent {
                    Button { teams.remove(at: i) } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                        .help(tr("Remove this team", "移除这一队"))
                }
            }
            Text(tr("STARTERS", "首发")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            personGrid(starters, drop: nil)
                .frame(minHeight: 60, alignment: .topLeading)
                .dropDestination(for: String.self) { items, _ in move(items, to: team.id, starter: true) }
            Text(tr("BENCH", "替补")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            personGrid(bench, drop: nil)
                .frame(minHeight: 50, alignment: .topLeading)
                .dropDestination(for: String.self) { items, _ in move(items, to: team.id, starter: false) }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(hex: team.colorHex).opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: team.colorHex).opacity(0.5)))
        .accessibilityIdentifier("setup.team.\(i)")
    }

    private func personGrid(_ ids: [UUID], drop: UUID?) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 6)], alignment: .leading, spacing: 8) {
            ForEach(ids, id: \.self) { id in
                VStack(spacing: 2) {
                    GamePersonAvatar(id: id, size: 40)
                        .overlay(alignment: .bottomTrailing) {
                            if let badge = data.badge(for: id) {
                                Image(badge.artName).renderingMode(.template).resizable().scaledToFit()
                                    .frame(width: 13, height: 13).padding(2).background(Circle().fill(.background))
                            }
                        }
                    Text(name(id)).font(.caption2).lineLimit(1)
                }
                .frame(width: 70)
                .draggable(id.uuidString)
                .contextMenu { playerMenu(id) }
                .accessibilityIdentifier("setup.player")
            }
        }
    }

    @ViewBuilder
    private func playerMenu(_ id: UUID) -> some View {
        ForEach(teams) { t in
            Button(tr("To \(GameTeam.localizedColorName(t.name)) · Starter", "到\(GameTeam.localizedColorName(t.name)) · 首发")) {
                _ = move([id.uuidString], to: t.id, starter: true)
            }
            Button(tr("To \(GameTeam.localizedColorName(t.name)) · Bench", "到\(GameTeam.localizedColorName(t.name)) · 替补")) {
                _ = move([id.uuidString], to: t.id, starter: false)
            }
        }
        if assigned.contains(id) {
            Divider()
            Button(tr("Back to the Roster", "回到名单")) { _ = move([id.uuidString], to: nil, starter: false) }
        }
    }

    private func name(_ id: UUID) -> String {
        if let s = data.students.first(where: { $0.id == id }) {
            if zh { return s.primaryName(chinese: true) }
            let words = s.name.split(separator: " ")
            return (s.chineseName?.isEmpty == false && words.count > 1) ? words.dropFirst().joined(separator: " ") : String(words.first ?? "")
        }
        return data.staffCoaches.first { $0.id == id }?.name ?? "—"
    }

    // MARK: Teams

    private func setUp() {
        guard !loaded else { return }
        loaded = true
        againstOpponent = opponentName != nil
        resetTeams()
    }

    private func resetTeams() {
        before = nil
        if againstOpponent, let teamId = session.curriculum.teamId {
            let ours = data.teams.first { $0.id == teamId }
            let starters = session.curriculum.gamePlan?.starters.filter { pool.contains($0) } ?? []
            let rest = pool.filter { !starters.contains($0) }
            var team = GameTeam(id: teamId, name: ours?.name ?? tr("Us", "我们"), colorHex: ours?.colorHex ?? "#3B82F6")
            team.playerIds = starters + rest
            teams = [team]
        } else if gameType == .battleRoyal {
            teams = []
        } else {
            let count = gameType == .continuousFullCourt ? 3 : 2
            teams = (0..<count).map { i in
                let preset = GameTeam.presetColors[i % GameTeam.presetColors.count]
                return GameTeam(name: preset.name, colorHex: preset.hex)
            }
        }
    }

    private func addTeam() {
        let used = Set(teams.map(\.colorHex))
        if let next = GameTeam.presetColors.first(where: { !used.contains($0.hex) }) {
            teams.append(GameTeam(name: next.name, colorHex: next.hex))
        }
    }

    /// Players dropped on a team (starters or bench) or the roster (nil).
    private func move(_ items: [String], to team: UUID?, starter: Bool) -> Bool {
        let ids = items.compactMap(UUID.init(uuidString:)).filter(pool.contains)
        guard !ids.isEmpty else { return false }
        for id in ids {
            for i in teams.indices { teams[i].playerIds.removeAll { $0 == id } }
            guard let team, let t = teams.firstIndex(where: { $0.id == team }) else { continue }
            if starter {
                let at = min(teams[t].playerIds.count, playersPerSide)
                teams[t].playerIds.insert(id, at: min(at, teams[t].playerIds.count))
            } else {
                teams[t].playerIds.append(id)
            }
        }
        before = nil
        return true
    }

    private func balance() {
        let ids = pool
        let enrolled = data.programs.first { $0.id == session.programId }?.enrolledStudentIds ?? []
        let members = enrolled + ids.filter { !enrolled.contains($0) }
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for player in data.players where members.contains(player.studentId) { evaluations[player.studentId] = player.skills }
        var tiers: [UUID: SkillTier] = [:]
        for id in ids { if let tier = data.skillTier(for: id, program: session.programId) { tiers[id] = tier } }
        let profiles = TeamBalance.profiles(players: ids, evaluations: evaluations, tiers: tiers,
                                            blend: SkillBlend.make(members: members, evaluations: evaluations, sessions: data.sessionEvents))
        let links = TeamBalance.links(players: Set(ids), sessions: data.sessionEvents)
        before = teams
        let split = TeamBalance.balanced(players: ids, teamCount: teams.count, profiles: profiles, links: links, badges: data.badges)
        for i in teams.indices where split.indices.contains(i) { teams[i].playerIds = split[i] }
    }

    private var verdict: String {
        let filled = teams.filter { !$0.playerIds.isEmpty }
        return filled.map { "\(GameTeam.localizedColorName($0.name)) \($0.playerIds.count)" }.joined(separator: " · ")
    }

    private var canCreate: Bool {
        if gameType == .battleRoyal { return pool.count >= 2 }
        if againstOpponent { return !(teams.first?.playerIds.isEmpty ?? true) }
        return teams.filter { !$0.playerIds.isEmpty }.count >= 2
    }

    // MARK: Create

    private func create() {
        let number = (session.games.map(\.gameNumber).max() ?? 0) + 1
        var game: SessionGame
        if gameType == .battleRoyal {
            game = SessionGame(sessionId: session.id, gameNumber: number, gameType: .battleRoyal, teams: [],
                               durationMinutes: minutes, basketValue: basketValue, status: .ready)
            for pid in pool { game.playerStats.append(SessionPlayerStats(playerId: pid, gameId: game.id, teamId: pid)) }
        } else {
            var gameTeams = teams.filter { !$0.playerIds.isEmpty || againstOpponent }
            for i in gameTeams.indices { gameTeams[i].starters = min(playersPerSide, gameTeams[i].playerIds.count) }
            var bench: [UUID]?
            if commonBench && !againstOpponent {
                bench = gameTeams.flatMap { Array($0.playerIds.dropFirst(playersPerSide)) }
                for i in gameTeams.indices { gameTeams[i].playerIds = Array(gameTeams[i].playerIds.prefix(playersPerSide)) }
            }
            if againstOpponent, let opponent = opponentName {
                gameTeams.append(GameTeam(id: GamePlan.opponentTeamId, name: opponent, colorHex: "#8E8E93"))
            }
            game = SessionGame(sessionId: session.id, gameNumber: number, gameType: againstOpponent ? .twoTeam : gameType,
                               teams: gameTeams, durationMinutes: minutes, basketValue: basketValue, status: .ready)
            game.playersPerSide = playersPerSide
            if tracksShots { game.tracksShots = true }
            if let p = chosenPeriods {
                game.periods = p
                if p.mode == .time { game.durationMinutes = p.count * p.minutes }
            }
            game.commonBench = bench
            game.floorOrder = floorOrderRaw
            if againstOpponent {
                let done = session.games.flatMap { $0.plannedSubsDone ?? [] }
                if !done.isEmpty { game.plannedSubsDone = Array(Set(done)) }
            }
        }
        data.appendSessionGame(toSessionId: session.id, game: game)
        onCreated(game)
        dismiss()
    }
}
