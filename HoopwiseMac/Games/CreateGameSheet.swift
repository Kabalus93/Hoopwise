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
    @Environment(\.colorScheme) private var colorScheme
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
    // What the app knows about the players, read once when the sheet opens:
    // the blended skills (octagons, Balance Teams), chemistry, past results.
    @State private var profiles: [UUID: TeamBalance.Profile] = [:]
    @State private var links: [TeamBalance.Pair: Int] = [:]
    @State private var pastGames: [GameImpact.TeamGame] = []
    @State private var resultRatings: [UUID: Double] = [:]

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
                if gameType != .battleRoyal, !againstOpponent, teams.contains(where: { !$0.playerIds.isEmpty }) {
                    VStack(alignment: .leading, spacing: 6) {
                        balanceVerdict
                        prediction
                    }
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                // Start, not Create (19 Dec 2026, as on the iPhone and iPad):
                // the game window opens on it at once.
                Button(tr("Start Game", "开始比赛"), action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
                    .accessibilityIdentifier("setup.create")
            }
            .padding(14)
        }
        // Resizable: a 13-player roster and three teams need room, and a
        // fixed 980 × 660 pushed the headers off the top of the sheet.
        .frame(minWidth: 1120, idealWidth: 1240, maxWidth: .infinity,
               minHeight: 620, idealHeight: 780, maxHeight: .infinity)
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
                ScrollView {
                    personGrid(pool, drop: nil).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    // The roster: its own column, scrolling, three across.
                    column(title: tr("Roster · \(roster.count)", "名单 · \(roster.count)"), tint: .secondary) {
                        ScrollView {
                            personGrid(roster, drop: nil).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(width: 250)
                    .dropDestination(for: String.self) { items, _ in move(items, to: nil, starter: false) }
                    // The teams: side by side, wrapping onto a second row from
                    // a fourth team, scrolling when they do not fit.
                    ScrollView {
                        // Up to three teams across, then the next row.
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 170), spacing: 12, alignment: .top),
                                                 count: max(1, min(3, teams.count + (againstOpponent ? 1 : 0)))),
                                  alignment: .leading, spacing: 12) {
                            ForEach(teams.indices, id: \.self) { i in teamColumn(i) }
                            if againstOpponent, let opponent = opponentName {
                                column(title: opponent, tint: .gray) {
                                    Text(tr("Their score is kept on a pad in the game.", "对方得分在比赛中用计分板记录。"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(minHeight: 200)
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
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
                        TeamMark(team: team, size: 22)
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
            if !againstOpponent, !team.playerIds.isEmpty {
                teamOctagon(index: i, color: team.displayColor(for: colorScheme))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .contentShape(Rectangle())
        // Dropped anywhere else on the team: onto its bench.
        .dropDestination(for: String.self) { items, _ in move(items, to: team.id, starter: false) }
        .background(Color(hex: team.colorHex).opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        // A pale team (White) gets a grey edge — its own colour vanished.
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(team.displayColor(for: colorScheme).opacity(0.5)))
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
        loadBalanceData()
        resetTeams()
        #if DEBUG
        // HOOPWISE_MAC_NEWGAME_BALANCE=1 — teams balanced on open (screenshots).
        if ProcessInfo.processInfo.environment["HOOPWISE_MAC_NEWGAME_BALANCE"] == "1", teams.count >= 2 { balance() }
        #endif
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

    /// Reads what the app knows about everyone who could play, once.
    private func loadBalanceData() {
        let ids = AttendanceMath.expectedIds(of: session, programs: data.programs) + pool
        let enrolled = data.programs.first { $0.id == session.programId }?.enrolledStudentIds ?? []
        let members = enrolled + ids.filter { !enrolled.contains($0) }
        let memberSet = Set(members)
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for player in data.players where memberSet.contains(player.studentId) { evaluations[player.studentId] = player.skills }
        var tiers: [UUID: SkillTier] = [:]
        for id in ids { if let tier = data.skillTier(for: id, program: session.programId) { tiers[id] = tier } }
        let sessions = data.sessionEvents
        profiles = TeamBalance.profiles(players: Array(Set(ids)), evaluations: evaluations, tiers: tiers,
                                        blend: SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions))
        links = TeamBalance.links(players: Set(ids), sessions: sessions)
        let scope = session.programId.map { id in sessions.filter { $0.programId == id } } ?? sessions
        pastGames = GameImpact.teamGames(in: scope, excluding: Set(data.staffCoaches.map(\.id)))
        resultRatings = GameImpact.ratings(pastGames)
    }

    private func balance() {
        let ids = pool
        before = teams
        let split = TeamBalance.balanced(players: ids, teamCount: teams.count, profiles: profiles, links: links, badges: data.badges)
        for i in teams.indices where split.indices.contains(i) { teams[i].playerIds = split[i] }
    }

    // MARK: Balance (the iPhone's octagons, verdict and prediction)

    private func teamShape(_ index: Int) -> TeamBalance.TeamShape {
        TeamBalance.shape(of: teams[index].playerIds, profiles: profiles)
    }

    /// The team's eight skills (its colour) over the other teams' average (dashed).
    private func teamOctagon(index: Int, color: Color) -> some View {
        let shape = teamShape(index)
        let others = teams.indices.filter { $0 != index && !teams[$0].playerIds.isEmpty }.map(teamShape)
        var rest: [DrillAttribute: Double] = [:]
        for axis in DrillAttribute.allCases {
            let values = others.compactMap { $0.axes[axis] }.filter { $0 > 0 }
            if !values.isEmpty { rest[axis] = values.reduce(0, +) / Double(values.count) }
        }
        return VStack(spacing: 2) {
            AttributeOctagon(values: shape.axes, tint: color,
                             standing: rest.count == DrillAttribute.allCases.count ? rest : nil,
                             standingColor: Color.primary.opacity(0.45))
                .frame(width: 200, height: 150)
                .animation(.easeOut(duration: 0.25), value: shape)
            if shape.known > 0 {
                Text(zh ? "实力 \(String(format: "%.1f", shape.strength))" : "Strength \(String(format: "%.1f", shape.strength))")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                if shape.known < shape.players {
                    Text(zh ? "\(shape.known)/\(shape.players) 人有数据" : "\(shape.known) of \(shape.players) with data")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text(zh ? "暂无数据" : "No data yet").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("setup.team.\(index).octagon")
    }

    /// One line saying how even the teams are, and where they differ.
    @ViewBuilder
    private var balanceVerdict: some View {
        let filled = teams.indices.filter { !teams[$0].playerIds.isEmpty }
        let shapes = filled.map(teamShape)
        if shapes.count >= 2, shapes.contains(where: { $0.known > 0 }) {
            let strengths = shapes.map(\.strength)
            let spread = (strengths.max() ?? 0) - (strengths.min() ?? 0)
            let gaps = TeamBalance.gaps(shapes).prefix(2)
            let even = spread < 0.4 && gaps.isEmpty
            let missing = PlayerBadges.gaps(filled.map { index in teams[index].playerIds.compactMap { data.badge(for: $0) } })
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: even ? "checkmark.circle.fill" : "scale.3d").foregroundStyle(even ? Color.green : Color.orange)
                Text(verdictTitle(even: even, strengths: strengths, filled: filled)).font(.callout.weight(.semibold))
                if !gaps.isEmpty {
                    Text(gaps.map { gap in
                        let name = GameTeam.localizedColorName(teams[filled[gap.leader]].name)
                        let by = String(format: "%.1f", gap.by * 10)
                        return zh ? "\(name)\(gap.axis.title(chinese: true))高 \(by)" : "\(name) +\(by) \(gap.axis.title(chinese: false))"
                    }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                }
                if !missing.isEmpty {
                    Text(missing.map { gap in
                        let without = GameTeam.localizedColorName(teams[filled[gap.without]].name)
                        let holder = GameTeam.localizedColorName(teams[filled[gap.holder]].name)
                        let role = gap.archetype.title(chinese: zh)
                        return zh ? "\(without)没有\(role)，\(holder)有 \(gap.count) 个" : "\(without) has no \(role.lowercased()) · \(holder) has \(gap.count)"
                    }.joined(separator: zh ? "；" : " · "))
                    .font(.caption).foregroundStyle(.orange)
                    .accessibilityIdentifier("setup.balance.badges")
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("setup.balance.verdict")
        }
    }

    private func verdictTitle(even: Bool, strengths: [Double], filled: [Int]) -> String {
        if even { return zh ? "两边势均力敌" : "Evenly matched" }
        guard let top = strengths.max(), let low = strengths.min(), top - low >= 0.4,
              let leader = strengths.firstIndex(of: top) else {
            return zh ? "实力接近，技术特点不同" : "Close in strength, different in shape"
        }
        let name = GameTeam.localizedColorName(teams[filled[leader]].name)
        let by = String(format: "%.1f", top - low)
        return zh ? "\(name)整体强 \(by)" : "\(name) is stronger by \(by)"
    }

    /// With two teams filled: who the results so far favour, and by how much.
    @ViewBuilder
    private var prediction: some View {
        let filled = teams.indices.filter { !teams[$0].playerIds.isEmpty }
        if filled.count == 2,
           let p = GameImpact.predict(a: teams[filled[0]].playerIds, b: teams[filled[1]].playerIds,
                                      games: pastGames, ratings: resultRatings) {
            let leader = p.margin >= 0 ? filled[0] : filled[1]
            let size = abs(p.margin)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(.secondary)
                Text(size < 0.5
                     ? (zh ? "按以往结果：势均力敌" : "On past results: too close to call")
                     : (zh ? "按以往结果：\(GameTeam.localizedColorName(teams[leader].name))占优，约 \(String(format: "%.1f", size)) 球"
                           : "On past results: \(GameTeam.localizedColorName(teams[leader].name)) favoured by about \(String(format: "%.1f", size)) basket\(size >= 1.25 ? "s" : "")"))
                    .font(.callout.weight(.semibold))
                Text(zh ? "根据本组 \(p.games) 场比赛" : "From \(p.games) games of this group").font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("setup.prediction")
        }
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
