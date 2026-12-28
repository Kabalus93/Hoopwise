import SwiftUI
import Combine
import UIKit.UIGestureRecognizerSubclass

// MARK: - Create Game Sheet
/// Native-Form layout for creating an in-session scrimmage game.
/// One screen, one Form, all decisions visible at once. Inline validation so
/// the Create button is only enabled when the configuration will actually work.
struct CreateGameSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss

    @Binding var session: SessionEvent
    let enrolledStudents: [Student]
    let programColor: Color
    let onSave: () -> Void
    /// Start: the game just made, to open on its live screen once this sheet
    /// has gone (nil = the caller does something else with it — scoring
    /// from film).
    var onStart: ((SessionGame) -> Void)? = nil

    // Configuration
    @State private var gameType: SessionGameType = .twoTeam
    @State private var durationMinutes: Int = 5
    /// What a basket is worth in this game. Remembered between games — the
    /// coach sets it for what the session is working on.
    @AppStorage(SessionGame.basketValueDefaultsKey) private var basketValue: Int = 2
    /// Players a side (2v2 … 5v5) — remembered between games.
    @AppStorage("game.playersPerSide") private var playersPerSide: Int = 5
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var colorScheme
    /// The slot (or "roster") a drag is over, for its highlight.
    @State private var dropTargetKey: String?
    /// The player being carried (in-app drag, 21 Nov 2026 — the system drag
    /// and drop crashed on the court) and where the finger is, in the
    /// page's content space.
    @State private var carrying: (pid: UUID, at: CGPoint)?
    /// Where everything is on screen — drop targets ("t.p" slots, "team.t"
    /// rows, "roster", "bench", "p.<id>" players), the visible part of the
    /// page and how far it can scroll. A plain object, NOT view state
    /// (28 Nov 2026, Luther: "the pregame setup page would not scroll"):
    /// these change on every frame of a scroll, and as @State each change
    /// redrew the whole page — every slot, photo and team octagon — several
    /// times a frame, which a full roster could not keep up with. Nothing
    /// drawn depends on them; only the carry reads them.
    @State private var geometry = CarryGeometry()
    @State private var scrollPosition = ScrollPosition()
    @State private var liftTick = 0
    /// When a carry last ended — the Button under it must not open options.
    @State private var carryEndedAt = Date.distantPast
    @State private var dropTick = 0
    private let edgeTimer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    static let space = "createGame.content"
    /// The player whose options are open (a tap on him).
    @State private var optionsFor: UUID?
    @State private var showOnlyPresent: Bool = true
    /// Tracks whether the coach has manually edited the duration. Once true
    /// we stop auto-snapping the duration when team count changes —
    /// otherwise their custom value gets clobbered every time they add a team.
    @State private var durationManuallyEdited: Bool = false

    // Team mode state
    @State private var teams: [GameTeam] = []
    @State private var unassignedIds: Set<UUID> = []

    // Battle royal state
    @State private var battleRoyalIds: Set<UUID> = []

    // Optional reuse of last game's setup
    @State private var hasPreviousConfig: Bool = false
    /// COMMON BENCH: the non-starters wait on one bench and can come on for
    /// any team. Off = each team keeps its own bench (as before).
    @AppStorage("game.commonBench") private var commonBenchSetting = false
    /// A common bench needs two teams on our side: a game against the
    /// opponent keeps everyone on our team.
    private var commonBench: Bool { commonBenchSetting && !againstOpponent }
    /// How the live screen orders each team's floor (14 Dec 2026) —
    /// remembered on the device, written on the game.
    @AppStorage(FloorOrder.defaultsKey) private var floorOrderRaw = FloorOrder.fixed.rawValue
    /// A GAME DAY (14 Dec 2026, Luther: "Tapping on start a new game in a
    /// coach game … should open the new game setup page where I get to
    /// decide against opponent, type of games, starting fives"): our team
    /// against the opponent, or a scrimmage among ourselves.
    @State private var againstOpponent = false
    /// The players on the common bench, in order.
    @State private var benchIds: [UUID] = []
    /// Count missed shots too, so the game has a shooting percentage.
    @AppStorage("game.tracksShots") private var tracksShots = false
    /// QUARTERS (13 Dec 2026): "" = one game, "time" or "points"; the length
    /// of a quarter and the points a quarter. Remembered on the device.
    @AppStorage("game.periods.mode") private var periodsMode = ""
    @AppStorage("game.periods.minutes") private var quarterMinutes = 10
    @AppStorage("game.periods.points") private var quarterPoints = 30
    /// Each team's colour behind its players' photos, to find them at a
    /// glance (display only — the level underneath is untouched).
    @AppStorage(GameTeamBackdrop.key) private var teamBackdrop = true
    /// What the app knows about each player in the pool (TeamBalance): the
    /// eight skills and a strength. Gathered once when the page opens.
    @State private var profiles: [UUID: TeamBalance.Profile] = [:]
    /// Passer → scorer links between players of the pool.
    @State private var chemistryLinks: [TeamBalance.Pair: Int] = [:]
    /// What past results say (GameImpact): the games between two teams of
    /// this program and each player's rating from them.
    @State private var pastGames: [GameImpact.TeamGame] = []
    @State private var resultRatings: [UUID: Double] = [:]
    /// The teams as they were before "Balance teams" — for Undo.
    @State private var beforeBalance: (teams: [GameTeam], unassigned: Set<UUID>, bench: [UUID])?
    @State private var usePreviousConfig: Bool = false

    private var isChinese: Bool {
        LocalizationManager.shared.currentLanguage == .chinese
    }

    // MARK: - Derived state

    /// Present = marked present, and the session's coaches (they take no
    /// roll call; a coaches' game was left with nobody "present").
    private var presentStudents: [Student] {
        enrolledStudents.filter { session.actualAttendeeIds.contains($0.id) || session.curriculum.coachIds.contains($0.id) }
    }

    /// The session is a team's Game Day: its team and plan.
    private var gameDay: (team: Team, plan: GamePlan)? {
        guard session.sessionType == .game, let id = session.curriculum.teamId,
              let team = dataManager.teams.first(where: { $0.id == id }) else { return nil }
        return (team, session.curriculum.gamePlan ?? GamePlan())
    }

    private var opponentName: String { (gameDay?.plan ?? GamePlan()).opponentName(chinese: isChinese) }

    private var availableStudents: [Student] {
        showOnlyPresent ? presentStudents : enrolledStudents
    }

    private var presentCount: Int { presentStudents.count }
    private var totalCount: Int { enrolledStudents.count }

    private var isBattleRoyal: Bool { gameType.isIndividual }

    private var minTeams: Int { againstOpponent ? 1 : gameType.requiredTeams }
    private var maxTeams: Int { againstOpponent ? 1 : (gameType == .twoTeam ? 6 : 4) }

    /// Reasons we can't create the game yet, in priority order.
    private var blockingReason: String? {
        if isBattleRoyal {
            if battleRoyalIds.count < 2 {
                return isChinese
                    ? "至少选择 2 名球员"
                    : "Pick at least 2 players"
            }
            return nil
        }
        if teams.count < minTeams {
            return isChinese
                ? "至少需要 \(minTeams) 支队伍"
                : "Need at least \(minTeams) teams"
        }
        if let empty = teams.first(where: { $0.playerIds.isEmpty }) {
            let teamName = GameTeam.localizedColorName(empty.name)
            return isChinese
                ? "\(teamName)还没有球员"
                : "\(teamName) has no players yet"
        }
        return nil
    }

    private var canCreate: Bool { blockingReason == nil }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
              Group {
                stackedLayout
              }
              .padding(.horizontal, 20)
              .padding(.vertical, 16)
              .frame(maxWidth: 860)
              .frame(maxWidth: .infinity)
              .coordinateSpace(name: Self.space)
              // Where the content is on screen, so the carry's touches
              // (UIKit, in the content's own points) meet the targets'
              // screen frames.
              .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { [geometry] in geometry.contentFrame = $0 }
              .background(carryTouches)
              .onPreferenceChange(TargetFrameKey.self) { [geometry] in geometry.frames = $0 }
            }
            .scrollPosition($scrollPosition)
            // The carried player rides above everything, under the finger.
            .overlay {
                GeometryReader { g in
                    carriedGhost(origin: g.frame(in: .global).origin)
                }
                .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { [geometry] in geometry.scrollFrame = $0 }
            .onScrollGeometryChange(for: CGRect.self) { $0.visibleRect } action: { old, rect in
                geometry.visibleRect = rect
                // The page moved under a carried player: keep it under the
                // finger. Only scrolling that HAPPENED counts.
                // Targets are re-measured on screen as the page moves; the
                // finger stays where it is — nothing to adjust.
                if let at = carrying?.at {
                    let k = target(at: at)
                    if k != dropTargetKey { dropTargetKey = k }
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { max(0, $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height) } action: { [geometry] _, v in geometry.maxScroll = v }
            .onReceive(edgeTimer) { _ in scrollWhileCarrying() }
            .sensoryFeedback(.impact(weight: .medium), trigger: liftTick)
            .sensoryFeedback(.impact(weight: .light), trigger: dropTick)
            .sensoryFeedback(.selection, trigger: dropTargetKey)
            .filmRoomPage()
            .navigationTitle(isChinese ? "创建比赛" : "Create Game")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                // START, not Create (19 Dec 2026, Luther: "instead of create up
                // there, it should be start. starting a game start recording
                // on the linked device"): the game is made and goes straight
                // to its live screen (`onStart`), and the linked cameras roll.
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "开始" : "Start") { createGame() }
                        .fontWeight(.semibold)
                        .disabled(!canCreate)
                        .accessibilityIdentifier("setup.start")
                }
            }
            .onAppear {
                loadBalanceData()
                loadInitialState()
                if !durationManuallyEdited { durationMinutes = defaultDurationForLayout }
            }
            .onChange(of: gameType) { _, newType in
                adjustForGameType(newType)
                if !durationManuallyEdited { durationMinutes = defaultDurationForLayout }
            }
            .onChange(of: teams.count) { _, _ in
                if !durationManuallyEdited { durationMinutes = defaultDurationForLayout }
            }
            .onChange(of: showOnlyPresent) { _, _ in
                if againstOpponent { setupOpponentTeams() } else { refreshUnassigned() }
            }
            .onChange(of: againstOpponent) { _, vs in
                withAnimation(.snappy) {
                    if vs {
                        setupOpponentTeams()
                    } else {
                        gameType = .twoTeam
                        setupDefaultTeams()
                        refreshUnassigned()
                        distributeUnassignedBalanced()
                    }
                }
            }
            .onChange(of: playersPerSide) { _, _ in normalizeStarters(); if commonBench { gatherBench() } }
            .onChange(of: commonBench) { _, common in
                withAnimation(.snappy) { if common { gatherBench() } else { dealBenchToTeams() } }
            }
            .onChange(of: usePreviousConfig) { _, useIt in
                if useIt, let last = session.games.last(where: { !$0.gameType.isIndividual }) {
                    loadPreviousConfiguration(from: last)
                } else {
                    setupDefaultTeams()
                    refreshUnassigned()
                    distributeUnassignedBalanced()
                }
            }
        }
    }

    // MARK: - The Mac's layout (2 Dec 2026, Luther: "the game engine seems to
    // not have been touched, it's still a spitting image of the ipad app")
    //
    // A wide Mac window: the settings, the bench and the roster in a column
    // on the left, the teams SIDE BY SIDE as columns on the right — each its
    // starters, its bench and its octagon — with the balance line and the
    // buttons under them. One scroll view, so carrying a player works as
    // everywhere else (targets are measured on screen).

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: 22) {
            settingsCard
            if isBattleRoyal {
                battleRoyalSection
            } else {
                teamsSection
                if commonBench { benchSection }
                unassignedSection
            }
            blockingCard
        }
    }

    @ViewBuilder private var blockingCard: some View {
        if let reason = blockingReason {
            SetupCard {
                Label(reason, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.subheadline)
            }
        }
    }

    // MARK: - Sections

    /// Default minutes for the current team layout. Tuned to roster sizes
    /// the user actually runs:
    /// - 2 teams: 5 min — long enough for momentum, short enough to rotate
    /// - 3+ teams: 3 min — more rounds, less court hogging
    /// - Battle royal: 5 min — same rationale as 2 teams
    private var defaultDurationForLayout: Int {
        if isBattleRoyal { return 5 }
        return teams.count >= 3 ? 3 : 5
    }

    private var durationPresets: [Int] {
        if isBattleRoyal { return [3, 5, 8, 10] }
        return teams.count >= 3 ? [2, 3, 4, 5] : [3, 5, 8, 10]
    }

    // MARK: - Settings (one compact card)
    //
    // 20 Nov 2026, Luther: the settings "take unreasonable space — make it
    // smarter". One card: the game type, then four chips — format, minutes,
    // basket value, who is in the pool — each a tap-to-change menu showing
    // its value. Explanations went; the choices say what they are.

    private var settingsCard: some View {
        SetupCard {
            if gameDay != nil { opponentRow }
            if !againstOpponent {
                Picker(isChinese ? "比赛模式" : "Game type", selection: $gameType) {
                    ForEach(SessionGameType.allCases, id: \.self) { type in
                        Text(type.localizedName).tag(type)
                    }
                }
                .pickerStyle(.segmented)
            }

            SetupRows {
                if !isBattleRoyal {
                    settingChip(isChinese ? "人数" : "Format", value: "\(playersPerSide)v\(playersPerSide)", id: "setup.format") {
                        Picker("", selection: $playersPerSide) {
                            ForEach(2...5, id: \.self) { n in Text("\(n)v\(n)").tag(n) }
                        }
                    }
                }
                if isBattleRoyal || periodsMode.isEmpty {
                    settingChip(isChinese ? "时长" : "Time", value: isChinese ? "\(durationMinutes) 分钟" : "\(durationMinutes) min", id: "setup.duration") {
                        Picker("", selection: Binding(get: { durationMinutes }, set: { durationMinutes = $0; durationManuallyEdited = true })) {
                            ForEach(durationChoices, id: \.self) { m in
                                Text(isChinese ? "\(m) 分钟" : "\(m) min").tag(m)
                            }
                        }
                    }
                }
                settingChip(isChinese ? "每球" : "Basket", value: isChinese ? "\(basketValue) 分" : "\(basketValue) pt\(basketValue == 1 ? "" : "s")", id: "setup.basket") {
                    Picker("", selection: $basketValue) {
                        ForEach(1...3, id: \.self) { v in Text(isChinese ? "\(v) 分" : "\(v) pt\(v == 1 ? "" : "s")").tag(v) }
                    }
                }
                settingChip(isChinese ? "球员" : "Players",
                            value: showOnlyPresent ? (isChinese ? "到场 \(presentCount)" : "Present \(presentCount)")
                                                   : (isChinese ? "全部 \(totalCount)" : "All \(totalCount)"),
                            id: "setup.pool") {
                    Picker("", selection: $showOnlyPresent) {
                        Text(isChinese ? "已到场 (\(presentCount))" : "Present (\(presentCount))").tag(true)
                        Text(isChinese ? "全部 (\(totalCount))" : "All (\(totalCount))").tag(false)
                    }
                }
                if !isBattleRoyal {
                    settingChip(isChinese ? "投篮" : "Shots",
                                value: tracksShots ? (isChinese ? "记命中率" : "Makes + misses") : (isChinese ? "只记进球" : "Makes only"),
                                id: "setup.shots") {
                        Picker("", selection: $tracksShots) {
                            Text(isChinese ? "只记进球" : "Makes only").tag(false)
                            Text(isChinese ? "进球和不中（命中率）" : "Makes and misses (shooting %)").tag(true)
                        }
                    }
                    if !againstOpponent {
                        settingChip(isChinese ? "替补席" : "Bench",
                                    value: commonBench ? (isChinese ? "公共" : "Common") : (isChinese ? "各队" : "Each team's"),
                                    id: "setup.bench") {
                            Picker("", selection: $commonBenchSetting) {
                                Text(isChinese ? "各队自己的替补" : "Each team's own bench").tag(false)
                                Text(isChinese ? "公共替补（可上任何一队）" : "Common bench (subs for any team)").tag(true)
                            }
                        }
                    }
                    settingChip(isChinese ? "球员顺序" : "Player order",
                                value: floorOrder.title(chinese: isChinese), id: "setup.floorOrder") {
                        Picker("", selection: $floorOrderRaw) {
                            ForEach(FloorOrder.allCases) { o in
                                Button {} label: {
                                    Text(o.title(chinese: isChinese))
                                    Text(o.explanation(chinese: isChinese))
                                }
                                .tag(o.rawValue)
                            }
                        }
                    }
                }
            }

            if !isBattleRoyal { quartersRow }

            if showOnlyPresent && presentCount == 0 {
                Button { showOnlyPresent = false } label: {
                    Label(isChinese ? "没有人到场，使用全部球员" : "No one is marked present — use the full roster",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A compact setting: its name small, its value big, a menu on tap.
    private func settingChip<Choices: View>(_ title: String, value: String, id: String,
                                            @ViewBuilder choices: () -> Choices) -> some View {
        Menu {
            choices()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .lineLimit(1)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var floorOrder: FloorOrder { FloorOrder(rawValue: floorOrderRaw) ?? .fixed }

    /// A Game Day: against the opponent (our team, their score typed or
    /// tapped in live) or a scrimmage among ourselves (teams split here).
    private var opponentRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text((isChinese ? "对手" : "Opponent").uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                pillOption(isChinese ? "对阵\(opponentName)" : "vs \(opponentName)", on: againstOpponent, id: "setup.opponent.vs") {
                    againstOpponent = true
                }
                pillOption(isChinese ? "队内分队" : "Among ourselves", on: !againstOpponent, id: "setup.opponent.scrimmage") {
                    againstOpponent = false
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.tertiarySystemFill)))
    }

    private func pillOption(_ title: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.white : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(on ? Color.accentColor : Color(.secondarySystemFill)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The opponent under our team: no players in the app — their score is
    /// typed (or tapped) in on the live screen.
    private var opponentCard: some View {
        HStack(spacing: 12) {
            Text("VS")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(hex: "#8E8E93")))
            VStack(alignment: .leading, spacing: 2) {
                Text(opponentName)
                    .font(.body.weight(.semibold))
                Text(isChinese ? "对手不录入球员，比分在比赛中直接输入。" : "No players to set up — their score is entered on the live screen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("setup.opponent.card")
    }

    /// QUARTERS, on a row of their own (14 Dec 2026, Luther: "the way the
    /// quarter function is unclear"): one game, by time or by points, the
    /// one number each needs, and a line saying how the game will run.
    private var quartersRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text((isChinese ? "分节" : "Quarters").uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            SetupRows(spacing: 6) {
                quarterOption(isChinese ? "一场到底" : "One game", tag: "", id: "one")
                quarterOption(isChinese ? "4 节 · 按时间" : "4 quarters · time", tag: GamePeriods.Mode.time.rawValue, id: "time")
                quarterOption(isChinese ? "4 节 · 按分数" : "4 quarters · points", tag: GamePeriods.Mode.points.rawValue, id: "points")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("setup.quarters")
            if periodsMode == GamePeriods.Mode.time.rawValue {
                HStack(spacing: 8) {
                    Text(isChinese ? "每节" : "Each quarter")
                        .font(.subheadline)
                    Menu {
                        Picker("", selection: $quarterMinutes) {
                            ForEach([2, 3, 4, 5, 6, 8, 10, 12], id: \.self) { m in
                                Text(isChinese ? "\(m) 分钟" : "\(m) min").tag(m)
                            }
                        }
                    } label: {
                        quarterValue(isChinese ? "\(quarterMinutes) 分钟" : "\(quarterMinutes) min")
                    }
                    .accessibilityIdentifier("setup.quarters.minutesMenu")
                    Spacer(minLength: 0)
                }
            } else if periodsMode == GamePeriods.Mode.points.rawValue {
                HStack(spacing: 8) {
                    Text(isChinese ? "每节" : "Each quarter")
                        .font(.subheadline)
                    Menu {
                        Picker("", selection: $quarterPoints) {
                            ForEach([5, 7, 10, 11, 15, 20, 21, 25, 30, 40], id: \.self) { n in
                                Text(isChinese ? "\(n) 分" : "\(n) points").tag(n)
                            }
                        }
                    } label: {
                        quarterValue(isChinese ? "\(quarterPoints) 分" : "\(quarterPoints) points")
                    }
                    .accessibilityIdentifier("setup.quarters.pointsMenu")
                    Spacer(minLength: 0)
                }
            }
            if let p = chosenPeriods {
                Text(Self.quartersExplanation(p, chinese: isChinese))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("setup.quarters.explain")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.tertiarySystemFill)))
    }

    private func quarterOption(_ title: String, tag: String, id: String) -> some View {
        let on = periodsMode == tag
        return Button {
            withAnimation(.snappy(duration: 0.2)) { periodsMode = tag }
        } label: {
            Text(title)
                .font(.subheadline.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.white : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(on ? Color.accentColor : Color(.secondarySystemFill)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("setup.quarters.\(id)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func quarterValue(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.subheadline.weight(.semibold))
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color(.secondarySystemFill)))
    }

    /// How a game in quarters runs, in one or two sentences.
    static func quartersExplanation(_ p: GamePeriods, chinese: Bool) -> String {
        switch p.mode {
        case .time:
            return chinese
                ? "共 \(p.count * p.minutes) 分钟。每节结束时钟自动停止，点时钟开始下一节。每个数据都记在它发生的那一节。"
                : "\(p.count * p.minutes) min in all. The clock stops at the end of each quarter; tap it to start the next. Every stat is kept with its quarter."
        case .points:
            let marks = (1..<p.count).map { "\($0 * p.points)" }.joined(separator: chinese ? "、" : ", ")
            return chinese
                ? "一队先到 \(marks) 分时该节结束，先到 \(p.target) 分获胜。时钟只计时，不会结束比赛。每个数据都记在它发生的那一节。"
                : "A quarter ends when a team reaches \(marks); first to \(p.target) wins. The clock only counts up. Every stat is kept with its quarter."
        }
    }

    /// The quarters the setup asks for (nil = one game).
    private var chosenPeriods: GamePeriods? {
        guard !isBattleRoyal, let mode = GamePeriods.Mode(rawValue: periodsMode) else { return nil }
        return GamePeriods(mode: mode, minutes: quarterMinutes, points: quarterPoints)
    }

    private var quartersSummary: String {
        chosenPeriods?.summary(chinese: isChinese) ?? (isChinese ? "一场到底" : "One game")
    }

    private var durationChoices: [Int] {
        Array(Set([2, 3, 4, 5, 6, 8, 10, 12, 15, 20, durationMinutes])).sorted()
    }

    // MARK: - Teams
    //
    // TEAMS AS SLOTS (20 Nov 2026, Luther): each team is a row of photo
    // slots with names — the first `playersPerSide` are STARTERS, then the
    // bench. Everything moves by drag and drop (onto a slot = take that
    // slot, swapping with whoever was there; onto the roster = unassign),
    // and a tap on any player shows the same moves as a menu.

    private var slotSize: CGFloat { sizeClass == .regular ? 60 : 50 }

    private var teamsSection: some View {
        SetupCard {
            ForEach(Array(teams.enumerated()), id: \.element.id) { index, team in
                if index > 0 { Divider() }
                teamRow(index: index, team: team)
            }

            Divider()
            if againstOpponent {
                opponentCard
            } else {
                balanceVerdict
                prediction
                teamsButtons
            }
        } header: {
            teamsHeader
        }
    }

    private var teamsButtons: some View {
        HStack(spacing: 12) {
            if teams.count < maxTeams {
                Button {
                    addTeam()
                } label: {
                    Label(isChinese ? "添加队伍" : "Add Team", systemImage: "plus")
                }
            }
            Spacer(minLength: 8)
            if beforeBalance != nil {
                Button(isChinese ? "撤销" : "Undo") { undoBalance() }
                    .font(.subheadline)
                    .accessibilityIdentifier("setup.balance.undo")
            }
            Button {
                balanceTeams()
            } label: {
                Label(isChinese ? "均衡分队" : "Balance teams", systemImage: "scale.3d")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .disabled(teams.count < 2 || balancePool.count < teams.count)
            .accessibilityIdentifier("setup.balance")
        }
    }

    private var teamsHeader: some View {
        HStack {
            Text(isChinese ? "队伍" : "Teams")
            Spacer()
            if hasPreviousConfig && !againstOpponent {
                Toggle(isOn: $usePreviousConfig.animation()) {
                    Label(isChinese ? "沿用上次分队" : "Last game's teams", systemImage: "clock.arrow.circlepath")
                }
                .toggleStyle(.button)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .font(.caption.weight(.semibold))
                .accessibilityIdentifier("setup.reuse")
            }
            Toggle(isOn: $teamBackdrop) {
                Label(isChinese ? "队伍颜色" : "Team colours", systemImage: "paintpalette")
            }
            .toggleStyle(.button)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .font(.caption.weight(.semibold))
            .accessibilityIdentifier("setup.teamBackdrop")
            if !againstOpponent {
                Text("\(teams.count) / \(maxTeams)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func teamHeader(index: Int, team: GameTeam, starters: [UUID], bench: [UUID]) -> some View {
        HStack(spacing: 12) {
            colorPickerMenu(for: index, currentHex: team.colorHex)
            VStack(alignment: .leading, spacing: 1) {
                Text(GameTeam.localizedColorName(team.name))
                    .font(.body.weight(.semibold))
                Text(commonBench
                     ? (isChinese ? "首发 \(starters.count)/\(playersPerSide)" : "\(starters.count)/\(playersPerSide) starters")
                     : (isChinese
                        ? "首发 \(starters.count)/\(playersPerSide) · 替补 \(bench.count)"
                        : "\(starters.count)/\(playersPerSide) starters · \(bench.count) bench"))
                    .font(.subheadline)
                    .foregroundStyle(starters.count < playersPerSide ? .orange : .secondary)
                    .monospacedDigit()
            }
            Spacer()
            if teams.count > minTeams {
                Button(role: .destructive) {
                    removeTeam(at: index)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func teamRow(index: Int, team: GameTeam) -> some View {
        let color = team.displayColor(for: colorScheme)
        let sc = starterCount(index)
        let starters = Array(team.playerIds.prefix(sc))
        let bench = Array(team.playerIds.dropFirst(sc))
        let benchSlots = max(2, bench.count + 1)
        let wide = sizeClass == .regular
        return HStack(alignment: .center, spacing: 14) {
          VStack(alignment: .leading, spacing: 10) {
            teamHeader(index: index, team: team, starters: starters, bench: bench)

            FlowLayout(spacing: 8) {
                ForEach(0..<playersPerSide, id: \.self) { i in
                    slot(teamIndex: index, position: i, playerId: i < starters.count ? starters[i] : nil,
                         color: color, starter: true)
                }
                if !commonBench {
                    Rectangle()
                        .fill(Color.primary.opacity(0.15))
                        .frame(width: 1, height: slotSize)
                        .padding(.horizontal, 2)
                    ForEach(0..<benchSlots, id: \.self) { j in
                        slot(teamIndex: index, position: playersPerSide + j,
                             playerId: j < bench.count ? bench[j] : nil, color: color, starter: false)
                    }
                }
            }
            // On a phone the chart sits under the team's players.
            if !wide {
                teamOctagon(index: index, color: color, width: 210, height: 124)
                    .frame(maxWidth: .infinity)
            }
          }
          if wide { teamOctagon(index: index, color: color, width: 190, height: 132) }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .environment(\.photoBackdropOverride, GameTeamBackdrop.hex(for: team, on: teamBackdrop))
        .dropTarget("team.\(index)")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.team.\(index)")
    }

    // MARK: - Balance (26 Nov 2026, Luther: "give each team an oct diagram to
    // see the balance live … a button that balances the teams based on data")

    private func teamShape(_ index: Int) -> TeamBalance.TeamShape {
        TeamBalance.shape(of: teams[index].playerIds, profiles: profiles)
    }

    /// The team's eight skills (its colour) over the other teams' average
    /// (dashed), redrawn as players move.
    private func teamOctagon(index: Int, color: Color, width: CGFloat, height: CGFloat) -> some View {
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
                .frame(width: width, height: height)
                .animation(.easeOut(duration: 0.25), value: shape)
            if shape.known > 0 {
                Text(isChinese
                     ? "实力 \(String(format: "%.1f", shape.strength))"
                     : "Strength \(String(format: "%.1f", shape.strength))")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if shape.known < shape.players {
                    Text(isChinese ? "\(shape.known)/\(shape.players) 人有数据" : "\(shape.known) of \(shape.players) with data")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(isChinese ? "暂无数据" : "No data yet")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: even ? "checkmark.circle.fill" : "scale.3d")
                    .foregroundStyle(even ? Color.green : Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verdictTitle(even: even, strengths: strengths, filled: filled))
                        .font(.subheadline.weight(.semibold))
                    if !gaps.isEmpty {
                        Text(gaps.map { gap in
                            let name = GameTeam.localizedColorName(teams[filled[gap.leader]].name)
                            let by = String(format: "%.1f", gap.by * 10)
                            return isChinese ? "\(name)\(gap.axis.title(chinese: true))高 \(by)"
                                             : "\(name) +\(by) \(gap.axis.title(chinese: false))"
                        }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    // A team with none of a key badge while another has two.
                    let missing = PlayerBadges.gaps(filled.map { index in teams[index].playerIds.compactMap { dataManager.badges[$0] } })
                    if !missing.isEmpty {
                        Text(missing.map { gap in
                            let without = GameTeam.localizedColorName(teams[filled[gap.without]].name)
                            let holder = GameTeam.localizedColorName(teams[filled[gap.holder]].name)
                            let role = gap.archetype.title(chinese: isChinese)
                            return isChinese ? "\(without)没有\(role)，\(holder)有 \(gap.count) 个"
                                             : "\(without) has no \(role.lowercased()) · \(holder) has \(gap.count)"
                        }.joined(separator: isChinese ? "；" : " · "))
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("setup.balance.badges")
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("setup.balance.verdict")
        }
    }

    private func verdictTitle(even: Bool, strengths: [Double], filled: [Int]) -> String {
        if even { return isChinese ? "两边势均力敌" : "Evenly matched" }
        guard let top = strengths.max(), let low = strengths.min(), top - low >= 0.4,
              let leader = strengths.firstIndex(of: top) else {
            return isChinese ? "实力接近，技术特点不同" : "Close in strength, different in shape"
        }
        let name = GameTeam.localizedColorName(teams[filled[leader]].name)
        let by = String(format: "%.1f", top - low)
        return isChinese ? "\(name)整体强 \(by)" : "\(name) is stronger by \(by)"
    }

    /// Everyone who would play: on a team or waiting in the roster.
    private var balancePool: [UUID] {
        teams.flatMap(\.playerIds) + benchIds + rosterIds
    }

    /// Reads what the app knows about the players once.
    private func loadBalanceData() {
        let ids = enrolledStudents.map(\.id)
        let pool = Set(ids)
        let sessions = dataManager.sessionEvents
        // The blended skill is worked out within the CLASS (its enrolment
        // and whoever is in this game) — games enter the balance there, once.
        let enrolled = dataManager.programs.first { $0.id == session.programId }?.enrolledStudentIds ?? []
        let members = enrolled + ids.filter { !enrolled.contains($0) }
        let memberSet = Set(members)
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for player in dataManager.players where memberSet.contains(player.studentId) {
            evaluations[player.studentId] = player.skills
        }
        var tiers: [UUID: SkillTier] = [:]
        for id in ids {
            if let tier = dataManager.skillTier(for: id, program: session.programId) { tiers[id] = tier }
        }
        profiles = TeamBalance.profiles(players: ids, evaluations: evaluations, tiers: tiers,
                                        blend: SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions))
        chemistryLinks = TeamBalance.links(players: pool, sessions: sessions)
        // Results: this program's games (every game for a one-off session).
        let scope = session.programId.map { id in sessions.filter { $0.programId == id } } ?? sessions
        pastGames = GameImpact.teamGames(in: scope, excluding: Set(dataManager.staffCoaches.map(\.id)))
        resultRatings = GameImpact.ratings(pastGames)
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
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(size < 0.5
                         ? (isChinese ? "按以往结果：势均力敌" : "On past results: too close to call")
                         : (isChinese ? "按以往结果：\(GameTeam.localizedColorName(teams[leader].name))占优，约 \(String(format: "%.1f", size)) 球"
                                      : "On past results: \(GameTeam.localizedColorName(teams[leader].name)) favoured by about \(String(format: "%.1f", size)) basket\(size >= 1.25 ? "s" : "")"))
                        .font(.subheadline.weight(.semibold))
                    Text(isChinese ? "根据本组 \(p.games) 场比赛" : "From \(p.games) games of this group")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("setup.prediction")
        }
    }

    /// Splits everyone evenly on strength, the eight skills and chemistry;
    /// each team's strongest take its starter slots.
    private func balanceTeams() {
        let pool = balancePool
        guard teams.count >= 2, pool.count >= teams.count else { return }
        beforeBalance = (teams, unassignedIds, benchIds)
        let split = TeamBalance.balanced(players: pool, teamCount: teams.count,
                                         profiles: profiles, links: chemistryLinks, badges: dataManager.badges)
        withAnimation(.snappy(duration: 0.3)) {
            benchIds = []
            for i in teams.indices {
                teams[i].playerIds = split[i]
                teams[i].starters = min(playersPerSide, split[i].count)
            }
            unassignedIds.subtract(pool)
            // With a common bench the players past each team's starters share it.
            if commonBench { gatherBench() }
        }
        dropTick += 1
    }

    private func undoBalance() {
        guard let before = beforeBalance else { return }
        withAnimation(.snappy(duration: 0.3)) {
            teams = before.teams
            unassignedIds = before.unassigned
            benchIds = before.bench
        }
        beforeBalance = nil
    }

    /// One slot of a team: a player (tap = options; drag to carry
    /// to move) or an empty place.
    @ViewBuilder
    private func slot(teamIndex: Int, position: Int, playerId: UUID?, color: Color, starter: Bool) -> some View {
        let key = "\(teamIndex).\(position)"
        let targeted = dropTargetKey == key && carrying?.pid != playerId
        Group {
            if let pid = playerId, let s = student(pid) {
                Button { if Date().timeIntervalSince(carryEndedAt) > 0.4 { optionsFor = pid } } label: {
                    playerBubble(s, ring: color, solidRing: starter, highlighted: targeted)
                }
                .buttonStyle(.plain)
                .popover(isPresented: optionsBinding(pid)) { optionsPopover(pid: pid, currentTeam: teamIndex) }
                .carryable(pid, in: self)
                .accessibilityIdentifier("setup.slot.\(key)")
            } else {
                emptySlot(starter: starter, color: color, highlighted: targeted)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("setup.slot.\(key)")
            }
        }
        .scaleEffect(targeted ? 1.08 : 1)
        .animation(.snappy(duration: 0.18), value: targeted)
        .dropTarget(key)
    }

    private func playerBubble(_ s: Student, ring: Color?, solidRing: Bool, highlighted: Bool) -> some View {
        VStack(spacing: 4) {
            StudentAvatarView(student: s, size: slotSize)
                // Their badge (8 Dec 2026): who handles, who shoots, who rebounds.
                .overlay(alignment: .bottomTrailing) {
                    if let badge = dataManager.badge(for: s.id) {
                        ArchetypeBadge(archetype: badge, size: max(20, slotSize * 0.42))
                            .offset(x: 4, y: 4)
                            .accessibilityIdentifier("setup.badge.\(badge.rawValue)")
                    }
                }
                .overlay {
                    if let ring {
                        Circle().strokeBorder(ring, style: StrokeStyle(lineWidth: 2.5, dash: solidRing ? [] : [4, 3]))
                            .padding(-3)
                    }
                }
                .overlay {
                    if highlighted { Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-6) }
                }
            Text(s.primaryDisplayName)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .frame(width: slotSize + 14, height: 28, alignment: .top)
        }
        .contentShape(Rectangle())
    }

    private func emptySlot(starter: Bool, color: Color, highlighted: Bool) -> some View {
        VStack(spacing: 4) {
            Circle()
                .strokeBorder(highlighted ? Color.accentColor : color.opacity(starter ? 0.7 : 0.4),
                              style: StrokeStyle(lineWidth: highlighted ? 3 : 1.5, dash: [5, 4]))
                .background(Circle().fill(highlighted ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04)))
                .frame(width: slotSize, height: slotSize)
                .overlay {
                    Image(systemName: "plus").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            Text(starter ? (isChinese ? "首发" : "Starter") : (isChinese ? "替补" : "Bench"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(width: slotSize + 14, height: 28, alignment: .top)
        }
        .contentShape(Rectangle())
    }

    /// The moves a tap on a player offers.
    @ViewBuilder
    private func playerMenu(pid: UUID, currentTeam: Int?) -> some View {
        if let current = currentTeam, let at = teams[current].playerIds.firstIndex(of: pid) {
            if at >= starterCount(current) {
                Button { act { makeStarter(pid, team: current) } } label: {
                    Label(isChinese ? "改为首发" : "Make a starter", systemImage: "arrow.up.circle")
                }
            } else {
                Button { act { if commonBench { toBench(pid) } else { place(pid, team: current, position: playersPerSide + benchCount(current)) } } } label: {
                    Label(isChinese ? "移到替补" : "Move to the bench", systemImage: "arrow.down.circle")
                }
            }
        } else if commonBench, !benchIds.contains(pid) {
            Button { act { toBench(pid) } } label: {
                Label(isChinese ? "到替补席" : "To the bench", systemImage: "arrow.down.circle")
            }
        }
        ForEach(Array(teams.enumerated()), id: \.element.id) { index, team in
            if index != currentTeam {
                Button { act { addToTeam(pid, index) } } label: {
                    Label {
                        Text(isChinese ? "到\(GameTeam.localizedColorName(team.name))" : "To \(GameTeam.localizedColorName(team.name))")
                    } icon: {
                        Circle().fill(Color(hex: team.colorHex)).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
                    }
                }
            }
        }
        if currentTeam != nil || benchIds.contains(pid) {
            Divider()
            Button(role: .destructive) { act { unassign(pid) } } label: {
                Label(isChinese ? "移回名单" : "Back to the roster", systemImage: "arrow.uturn.backward")
            }
        }
    }

    private func optionsBinding(_ pid: UUID) -> Binding<Bool> {
        Binding(get: { optionsFor == pid }, set: { if !$0, optionsFor == pid { optionsFor = nil } })
    }

    private func act(_ change: () -> Void) {
        optionsFor = nil
        withAnimation(.snappy) { change() }
    }

    private func optionsPopover(pid: UUID, currentTeam: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let s = student(pid) {
                Text(s.primaryDisplayName)
                    .font(.headline)
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
            }
            playerMenu(pid: pid, currentTeam: currentTeam)
        }
        .buttonStyle(OptionRowStyle())
        .padding(.bottom, 8)
        .frame(minWidth: 240, alignment: .leading)
        .presentationCompactAdaptation(.popover)
    }

    private func colorPickerMenu(for index: Int, currentHex: String) -> some View {
        let usedHexes = Set(teams.enumerated().compactMap { $0.offset == index ? nil : $0.element.colorHex })
        return Menu {
            ForEach(GameTeam.presetColors, id: \.hex) { preset in
                let taken = usedHexes.contains(preset.hex)
                Button {
                    teams[index].colorHex = preset.hex
                    teams[index].name = preset.name
                } label: {
                    HStack {
                        Circle().fill(Color(hex: preset.hex)).frame(width: 14, height: 14)
                        Text(GameTeam.localizedColorName(preset.name))
                        if taken {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .disabled(taken)
            }
        } label: {
            if let mascot = TeamMascot(colorName: teams.indices.contains(index) ? teams[index].name : "") {
                TeamMascotBadge(mascot: mascot, size: 38)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white, Color(.systemGray))
                            .offset(x: 4, y: 4)
                    }
            } else {
            ZStack {
                Circle()
                    .fill(Color(hex: currentHex))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(radius: 1)
            }
            }
        }
    }

    // MARK: - Roster (unassigned)

    private var rosterIds: [UUID] {
        availableStudents.map(\.id).filter { unassignedIds.contains($0) }
    }

    private var unassignedSection: some View {
        SetupCard {
            if rosterIds.isEmpty {
                Image(systemName: "person.crop.circle.dashed")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: slotSize + 22), spacing: 8)], spacing: 12) {
                    ForEach(rosterIds, id: \.self) { pid in
                        if let s = student(pid) {
                            Button { if Date().timeIntervalSince(carryEndedAt) > 0.4 { optionsFor = pid } } label: {
                                playerBubble(s, ring: nil, solidRing: true, highlighted: false)
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: optionsBinding(pid)) { optionsPopover(pid: pid, currentTeam: nil) }
                            .carryable(pid, in: self)
                            .accessibilityIdentifier("setup.roster.player")
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            if !teams.isEmpty && !rosterIds.isEmpty {
                Menu {
                    ForEach(Array(teams.enumerated()), id: \.element.id) { index, team in
                        Button {
                            assignAllUnassigned(to: index)
                        } label: {
                            Text(isChinese
                                 ? "全部分配到\(GameTeam.localizedColorName(team.name))"
                                 : "Assign all to \(GameTeam.localizedColorName(team.name))")
                        }
                    }
                    if teams.count >= 2 {
                        Divider()
                        Button { distributeUnassignedBalanced() } label: {
                            Label(isChinese ? "按能力均衡分配" : "Balance by skill", systemImage: "scale.3d")
                        }
                        Button { distributeUnassignedEvenly() } label: {
                            Label(isChinese ? "随机均匀分配" : "Distribute randomly", systemImage: "shuffle")
                        }
                    }
                } label: {
                    Label(isChinese ? "快速分配…" : "Quick assign…", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.semibold))
                }
            }
        } header: {
            HStack {
                Text(isChinese ? "名单" : "Roster")
                Spacer()
                Text("\(rosterIds.count)").foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .overlay {
            if dropTargetKey == "roster" {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .dropTarget("roster")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.roster")
    }

    // MARK: - Carrying a player (in-app drag, like the Home Screen)
    //
    // 21 Nov 2026, Luther: the system drag and drop crashed on the court —
    // its preview is rendered outside the page (no data for the photo) and
    // the drop wrote the teams while the page redrew. Now: a drag that starts on a player
    // lifts it (a bump) and it follows the finger above everything,
    // the slot under it swells, letting go drops it — on a player = swap, on
    // an empty slot or a team row = join, on the roster = off the team;
    // anywhere else = back where it was. The page scrolls near its edges.
    // No hints.

    fileprivate func isCarrying(_ pid: UUID) -> Bool { carrying?.pid == pid }

    /// ONE carry for the whole page (a gesture on each player broke: when a
    /// drop swapped players, the slot's still-running gesture picked up the
    /// newcomer). DRAG TO MOVE (18 Dec 2026, Luther: "I don't want to have
    /// to hold to then being able to drag … drag to move", and the page
    /// would not scroll on the iPhone): a finger that lands on a player and
    /// moves carries it at once; a finger that lands anywhere else scrolls.
    /// It is a UIKit recognizer on the page's own scroll view, which waits
    /// for it — it gives up the moment a touch starts off a player, so
    /// scrolling never waits. The SwiftUI hold-then-drag that was here sat
    /// as a simultaneous gesture on the whole scroll content and kept the
    /// scroll view from scrolling.
    private var carryTouches: some View {
        PlayerCarryTouches(
            toScreen: { [geometry] p in CGPoint(x: p.x + geometry.contentFrame.minX, y: p.y + geometry.contentFrame.minY) },
            canStart: { [geometry] p in geometry.player(at: p) != nil },
            onChange: { phase, p in carry(phase, at: p) }
        )
    }

    private func carry(_ phase: PlayerCarryTouches.Phase, at p: CGPoint) {
        switch phase {
        case .began(let start):
            guard let pid = geometry.player(at: start) else { return }
            optionsFor = nil
            geometry.carryStart = start
            withAnimation(.snappy(duration: 0.2)) { carrying = (pid, p) }
            liftTick += 1
            dropTargetKey = target(at: p)
        case .moved:
            guard carrying != nil else { return }
            carrying?.at = p
            let k = target(at: p)
            if k != dropTargetKey { dropTargetKey = k }
        case .ended:
            finishCarry(true)
        case .cancelled:
            finishCarry(false)
        }
    }

    /// The drop target under a point: a slot first, then a team row, then
    /// the roster.
    private func target(at p: CGPoint) -> String? {
        let frames = geometry.frames
        if let k = frames.first(where: { !$0.key.hasPrefix("team.") && !$0.key.hasPrefix("p.") && $0.key != "roster" && $0.key != "bench"
                                         && $0.value.insetBy(dx: -6, dy: -6).contains(p) })?.key { return k }
        if let k = frames.first(where: { $0.key.hasPrefix("team.") && $0.value.contains(p) })?.key { return k }
        if frames["bench"]?.contains(p) == true { return "bench" }
        if frames["roster"]?.contains(p) == true { return "roster" }
        return nil
    }

    private func finishCarry(_ dropped: Bool) {
        guard let c = carrying else { return }
        let key = dropTargetKey
        withAnimation(.snappy(duration: 0.28)) {
            if dropped, let key {
                if key == "roster" {
                    if !unassignedIds.contains(c.pid) { unassign(c.pid) }
                } else if key == "bench" {
                    if !benchIds.contains(c.pid) { toBench(c.pid) }
                } else if key.hasPrefix("team."), let t = Int(key.dropFirst(5)), teams.indices.contains(t) {
                    if !teams[t].playerIds.contains(c.pid) { addToTeam(c.pid, t) }
                } else {
                    let parts = key.split(separator: ".")
                    if parts.count == 2, let t = Int(parts[0]), let pos = Int(parts[1]), teams.indices.contains(t) {
                        place(c.pid, team: t, position: pos)
                    }
                }
                dropTick += 1
            }
            carrying = nil
            dropTargetKey = nil
        }
        carryEndedAt = Date()
    }

    /// Near the top or bottom of what is visible, the page scrolls under
    /// the carried player.
    private func scrollWhileCarrying() {
        guard let c = carrying, geometry.scrollFrame.height > 0, geometry.visibleRect.height > 0 else { return }
        // A player picked up near an edge does not set the page moving
        // until the finger has gone somewhere.
        guard hypot(c.at.x - geometry.carryStart.x, c.at.y - geometry.carryStart.y) > 24 else { return }
        let edge: CGFloat = 90, step: CGFloat = 14
        var y = geometry.visibleRect.minY
        if c.at.y < geometry.scrollFrame.minY + edge { y -= step } else if c.at.y > geometry.scrollFrame.maxY - edge { y += step }
        y = min(max(0, y), geometry.maxScroll)
        guard abs(y - geometry.visibleRect.minY) > 0.5 else { return }
        scrollPosition.scrollTo(y: y)
    }

    @ViewBuilder
    private func carriedGhost(origin: CGPoint) -> some View {
        if let c = carrying, let s = student(c.pid) {
            playerBubble(s, ring: teams.first { $0.playerIds.contains(c.pid) }.map { $0.displayColor(for: colorScheme) },
                         solidRing: true, highlighted: false)
                .scaleEffect(1.2)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                .position(x: c.at.x - origin.x, y: c.at.y - origin.y - 10)
                .allowsHitTesting(false)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    // MARK: - Moving players

    private func student(_ id: UUID) -> Student? {
        enrolledStudents.first { $0.id == id }
    }

    /// Bench → starters: the first open starter place, else swap with the
    /// last starter.
    private func makeStarter(_ pid: UUID, team: Int) {
        normalizeStarters()
        let n = starterCount(team)
        place(pid, team: team, position: n < playersPerSide ? n : playersPerSide - 1)
    }

    /// Put a player at a slot. Onto someone: they swap places (the other
    /// goes where the dragged one came from — another slot, another team or
    /// the roster). Onto an empty starter slot: he joins the starters; onto
    /// an empty bench slot: the end of the bench.
    private func place(_ pid: UUID, team: Int, position: Int) {
        guard teams.indices.contains(team) else { return }
        normalizeStarters()
        let sc = starterCount(team)
        let ids = teams[team].playerIds
        let occupant: UUID?
        if position < playersPerSide {
            occupant = position < sc ? ids[position] : nil
        } else {
            let b = position - playersPerSide
            occupant = sc + b < ids.count ? ids[sc + b] : nil
        }
        if occupant == pid { return }

        var from: (team: Int, index: Int)? = nil
        for t in teams.indices {
            if let i = teams[t].playerIds.firstIndex(of: pid) { from = (t, i) }
        }

        if let occupant, let at = teams[team].playerIds.firstIndex(of: occupant) {
            if let from {
                teams[from.team].playerIds[from.index] = occupant
            } else if let seat = benchIds.firstIndex(of: pid) {
                // From the common bench: the two change places.
                benchIds[seat] = occupant
            } else {
                unassignedIds.insert(occupant)
            }
            teams[team].playerIds[at] = pid
            unassignedIds.remove(pid)
            benchIds.removeAll { $0 == pid }
            return
        }

        // An empty slot.
        if let from {
            if from.index < starterCount(from.team) { teams[from.team].starters = starterCount(from.team) - 1 }
            teams[from.team].playerIds.remove(at: from.index)
        }
        unassignedIds.remove(pid)
        benchIds.removeAll { $0 == pid }
        if position < playersPerSide {
            let n = starterCount(team)
            teams[team].playerIds.insert(pid, at: n)
            teams[team].starters = n + 1
        } else {
            teams[team].playerIds.append(pid)
        }
    }

    /// Onto a team by a menu or a quick assign: a free starter place first,
    /// else the end of the bench.
    private func addToTeam(_ pid: UUID, _ team: Int) {
        let n = starterCount(team)
        // With a common bench a full team has no place of its own left.
        if commonBench, n >= playersPerSide { toBench(pid); return }
        place(pid, team: team, position: n < playersPerSide ? n : playersPerSide + benchCount(team))
    }

    /// Onto the common bench, from a team or the roster.
    private func toBench(_ pid: UUID) {
        normalizeStarters()
        for t in teams.indices {
            if let i = teams[t].playerIds.firstIndex(of: pid) {
                if i < starterCount(t) { teams[t].starters = starterCount(t) - 1 }
                teams[t].playerIds.remove(at: i)
            }
        }
        unassignedIds.remove(pid)
        if !benchIds.contains(pid) { benchIds.append(pid) }
    }

    /// Switching to a common bench: every team's bench players move to it.
    private func gatherBench() {
        normalizeStarters()
        for t in teams.indices {
            let n = starterCount(t)
            benchIds += teams[t].playerIds.dropFirst(n).filter { !benchIds.contains($0) }
            teams[t].playerIds = Array(teams[t].playerIds.prefix(n))
            teams[t].starters = n
        }
    }

    /// Back to each team's own bench: the common bench is dealt out in turn.
    private func dealBenchToTeams() {
        guard !teams.isEmpty else { unassignedIds.formUnion(benchIds); benchIds = []; return }
        for (i, pid) in benchIds.enumerated() { teams[i % teams.count].playerIds.append(pid) }
        benchIds = []
        normalizeStarters()
    }

    private func starterCount(_ team: Int) -> Int {
        let t = teams[team]
        return min(t.starters ?? t.playerIds.count, playersPerSide, t.playerIds.count)
    }

    private func benchCount(_ team: Int) -> Int {
        teams[team].playerIds.count - starterCount(team)
    }

    /// Every team's starter count written down and within the format.
    private func normalizeStarters() {
        for t in teams.indices { teams[t].starters = starterCount(t) }
    }

    private func unassign(_ pid: UUID) {
        for t in teams.indices { teams[t].playerIds.removeAll { $0 == pid } }
        benchIds.removeAll { $0 == pid }
        unassignedIds.insert(pid)
    }

    // MARK: - The common bench

    private var benchSection: some View {
        SetupCard {
            if benchIds.isEmpty {
                Image(systemName: "chair.lounge")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: slotSize + 22), spacing: 8)], spacing: 12) {
                    ForEach(benchIds, id: \.self) { pid in
                        if let s = student(pid) {
                            Button { if Date().timeIntervalSince(carryEndedAt) > 0.4 { optionsFor = pid } } label: {
                                playerBubble(s, ring: Color.secondary, solidRing: false, highlighted: false)
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: optionsBinding(pid)) { optionsPopover(pid: pid, currentTeam: nil) }
                            .carryable(pid, in: self)
                            .accessibilityIdentifier("setup.bench.player")
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            HStack {
                Text(isChinese ? "公共替补" : "Common bench")
                Spacer()
                Text("\(benchIds.count)").foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .overlay {
            if dropTargetKey == "bench" {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .dropTarget("bench")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.bench")
    }

    // MARK: - Battle Royal

    private var battleRoyalSection: some View {
        SetupCard {
            HStack {
                Button {
                    battleRoyalIds = Set(availableStudents.map(\.id))
                } label: {
                    Text(isChinese ? "全选" : "Select All")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(role: .destructive) {
                    battleRoyalIds.removeAll()
                } label: {
                    Text(isChinese ? "全部取消" : "Deselect")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(battleRoyalIds.isEmpty)

                Spacer()

                Text("\(battleRoyalIds.count)/\(availableStudents.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ForEach(availableStudents) { s in
                Button {
                    if battleRoyalIds.contains(s.id) { battleRoyalIds.remove(s.id) }
                    else { battleRoyalIds.insert(s.id) }
                } label: {
                    HStack(spacing: 10) {
                        StudentAvatarView(student: s, size: 28)
                        Text(s.primaryDisplayName).foregroundStyle(.primary)
                        Spacer()
                        if battleRoyalIds.contains(s.id) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                        } else {
                            Image(systemName: "circle")
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: battleRoyalIds.contains(s.id))
            }
        } header: {
            Text(isChinese ? "参赛球员" : "Participants")
        }
    }

    // MARK: - Actions

    private func loadInitialState() {
        if gameDay != nil {
            againstOpponent = true
            // Roll call not taken yet on a Game Day: the whole team, as the
            // old direct start did.
            if presentCount == 0 { showOnlyPresent = false }
            setupOpponentTeams()
            if let p = gameDay?.plan.periods {
                periodsMode = p.mode.rawValue
                quarterMinutes = p.minutes
                quarterPoints = p.points
            }
            return
        }
        if isBattleRoyal {
            battleRoyalIds = Set(availableStudents.map(\.id))
            return
        }

        if let last = session.games.last(where: { !$0.gameType.isIndividual }) {
            hasPreviousConfig = true
            usePreviousConfig = true
            loadPreviousConfiguration(from: last)
        } else {
            setupDefaultTeams()
            refreshUnassigned()
            // Pre-fill skill-balanced teams so the coach lands on a fair
            // setup by default. They can still tap "Quick assign…" or
            // drag players if they want to override.
            distributeUnassignedBalanced()
        }
    }

    private func adjustForGameType(_ newType: SessionGameType) {
        if newType.isIndividual {
            battleRoyalIds = Set(availableStudents.map(\.id))
            return
        }
        // Switching back to a team mode after Battle Royal
        if teams.isEmpty { setupDefaultTeams() }
        while teams.count < newType.requiredTeams { addTeam() }
        refreshUnassigned()
    }

    private func setupDefaultTeams() {
        teams = (0..<gameType.requiredTeams).map { i in
            let preset = GameTeam.presetColors[i % GameTeam.presetColors.count]
            return GameTeam(name: preset.name, colorHex: preset.hex)
        }
    }

    /// Our team against the opponent: the lineup of the last game against
    /// them (subs and all), else the plan's starters, then everyone else
    /// on the bench.
    private func setupOpponentTeams() {
        guard let day = gameDay else { return }
        gameType = .twoTeam
        let pool = availableStudents.map(\.id)
        let last = session.games.last { g in g.teams.contains { $0.id == GamePlan.opponentTeamId } }?
            .teams.first { $0.id != GamePlan.opponentTeamId }
        var ours: GameTeam
        if let last {
            ours = GameTeam(id: day.team.id, name: day.team.name, colorHex: last.colorHex,
                            playerIds: last.playerIds.filter(pool.contains))
            ours.starters = last.starters
            ours.playerIds += pool.filter { !ours.playerIds.contains($0) }
        } else {
            ours = GameDay.teams(team: day.team, plan: day.plan, pool: pool, chinese: isChinese)[0]
            let planned = day.plan.starters.filter(pool.contains).count
            if (2...5).contains(planned) { playersPerSide = planned }
        }
        teams = [ours]
        benchIds = []
        unassignedIds = []
        normalizeStarters()
    }

    private func addTeam() {
        let usedHexes = Set(teams.map(\.colorHex))
        if let next = GameTeam.presetColors.first(where: { !usedHexes.contains($0.hex) }) {
            teams.append(GameTeam(name: next.name, colorHex: next.hex))
        }
    }

    private func removeTeam(at index: Int) {
        unassignedIds.formUnion(teams[index].playerIds)
        teams.remove(at: index)
    }

    private func refreshUnassigned() {
        let pool = Set(availableStudents.map(\.id))
        // Drop any assignments that are no longer in the pool, push them out as unassigned-but-hidden:
        // simpler approach — keep team assignments stable but unassignedIds only shows what's in pool.
        for i in teams.indices {
            teams[i].playerIds = teams[i].playerIds.filter { pool.contains($0) }
        }
        benchIds = benchIds.filter { pool.contains($0) }
        let assigned = Set(teams.flatMap(\.playerIds)).union(benchIds)
        unassignedIds = pool.subtracting(assigned)
    }

    private func loadPreviousConfiguration(from game: SessionGame) {
        gameType = game.gameType
        durationMinutes = game.durationMinutes
        basketValue = game.basketValue
        if let n = game.playersPerSide { playersPerSide = n }
        if let p = game.periods {
            periodsMode = p.mode.rawValue
            quarterMinutes = p.minutes
            quarterPoints = p.points
        }
        let pool = Set(availableStudents.map(\.id))
        teams = game.teams.map { team in
            GameTeam(
                id: UUID(),
                name: team.name,
                colorHex: team.colorHex,
                playerIds: team.playerIds.filter { pool.contains($0) }
            )
        }
        for i in teams.indices { teams[i].starters = game.teams[i].starters }
        normalizeStarters()
        // The bench as it was: shared if that game had a common bench.
        benchIds = (game.commonBench ?? []).filter { pool.contains($0) }
        if commonBench { gatherBench() } else if !benchIds.isEmpty { dealBenchToTeams() }
        let assigned = Set(teams.flatMap(\.playerIds)).union(benchIds)
        unassignedIds = pool.subtracting(assigned)
    }

    private func assign(playerId: UUID, toTeamAt index: Int) {
        guard teams.indices.contains(index) else { return }
        addToTeam(playerId, index)
    }

    private func assignAllUnassigned(to teamIndex: Int) {
        guard teams.indices.contains(teamIndex) else { return }
        for pid in unassignedIds { addToTeam(pid, teamIndex) }
    }

    /// Round-robin shuffle — kept as an option for the "I just want random
    /// teams" case (e.g. mixing kids who always pair up). Default is the
    /// skill-balanced version below.
    private func distributeUnassignedEvenly() {
        guard !teams.isEmpty else { return }
        let shuffled = Array(unassignedIds).shuffled()
        for (i, pid) in shuffled.enumerated() {
            addToTeam(pid, i % teams.count)
        }
        unassignedIds.removeAll()
    }

    /// Skill-balanced auto-assign using a snake-draft over the player skill
    /// ratings. The strongest player goes to the team with the lowest
    /// current total, then the next, and so on. Teams end up as close in
    /// total skill as the roster allows.
    ///
    /// Players without an evaluation default to a neutral 5.0 — they
    /// don't tank or boost a team, just get distributed.
    private func distributeUnassignedBalanced() {
        guard !teams.isEmpty else { return }

        // Existing assignments contribute to each team's running rating
        // so adding more players continues the balance instead of
        // re-balancing from scratch.
        var ratingByTeam: [Int: Double] = Dictionary(
            uniqueKeysWithValues: teams.indices.map { ($0, totalSkill(of: teams[$0].playerIds)) }
        )

        // Sort unassigned by skill descending — strongest go first so the
        // weakest team always picks up the next-best to catch up.
        let sortedIds = unassignedIds.sorted { lhs, rhs in
            playerSkill(lhs) > playerSkill(rhs)
        }

        for pid in sortedIds {
            // Pick the team with the lowest current rating. Tiebreak by the
            // smaller roster size — never pile onto a team that's already
            // numerically larger.
            guard let pick = ratingByTeam.min(by: { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return teams[lhs.key].playerIds.count < teams[rhs.key].playerIds.count
            }) else { continue }
            addToTeam(pid, pick.key)
            ratingByTeam[pick.key, default: 0] += playerSkill(pid)
        }
        unassignedIds.removeAll()
    }

    /// The player's strength (0–10) from TeamBalance — ratings, levels, game
    /// and shooting results; 5.0 when nothing is known. (It read the retired
    /// six-skill evaluation, so every player counted the same.)
    private func playerSkill(_ studentId: UUID) -> Double {
        (profiles[studentId]?.strength ?? 0.5) * 10
    }

    private func totalSkill(of ids: [UUID]) -> Double {
        ids.reduce(0) { $0 + playerSkill($1) }
    }

    private func createGame() {
        var newGame: SessionGame
        if isBattleRoyal {
            newGame = SessionGame(
                sessionId: session.id,
                gameNumber: session.games.count + 1,
                gameType: gameType,
                teams: [],
                durationMinutes: durationMinutes,
                basketValue: basketValue,
                status: .ready
            )
            for pid in battleRoyalIds {
                newGame.playerStats.append(
                    SessionPlayerStats(playerId: pid, gameId: newGame.id, teamId: pid)
                )
            }
        } else {
            normalizeStarters()
            var gameTeams = teams
            if againstOpponent {
                gameTeams.append(GameTeam(id: GamePlan.opponentTeamId, name: opponentName, colorHex: "#8E8E93"))
            }
            newGame = SessionGame(
                sessionId: session.id,
                gameNumber: (session.games.map(\.gameNumber).max() ?? 0) + 1,
                gameType: againstOpponent ? .twoTeam : gameType,
                teams: gameTeams,
                durationMinutes: durationMinutes,
                basketValue: basketValue,
                status: .ready
            )
            newGame.playersPerSide = playersPerSide
            if tracksShots { newGame.tracksShots = true }
            if let periods = chosenPeriods {
                newGame.periods = periods
                // By time, the game lasts all its quarters (minutes on the
                // leaderboard, the recap's length).
                if periods.mode == .time { newGame.durationMinutes = periods.count * periods.minutes }
            }
            if commonBench { newGame.commonBench = benchIds }
            newGame.floorOrder = floorOrder.rawValue
            if againstOpponent {
                // Planned subs made or skipped in earlier periods are not asked again.
                let done = session.games.flatMap { $0.plannedSubsDone ?? [] }
                if !done.isEmpty { newGame.plannedSubsDone = Array(Set(done)) }
            }
        }
        // Optimistic local append for the binding-driven UI, then a
        // field-level write so a stale parent `@State session` can no
        // longer overwrite siblings (games, photo, attendance) on the
        // canonical SDSessionEvent.
        session.games.append(newGame)
        dataManager.appendSessionGame(toSessionId: session.id, game: newGame)
        onStart?(newGame)
        dismiss()
    }

    // MARK: - Helpers

    private func firstName(of student: Student) -> String {
        student.name.components(separatedBy: " ").first ?? student.name
    }
}

/// A row in a player's options popover.
private struct OptionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.primary))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(configuration.isPressed ? Color.primary.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
    }
}

/// A grouped card with a header and footer — the setup page's sections.
/// (Not a Form: inside a List, iOS drags the whole ROW, so a player could
/// not be dragged on his own.)
private struct SetupCard<Content: View, Header: View, Footer: View>: View {
    let content: Content
    let header: Header
    let footer: Footer

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.content = content(); self.header = header(); self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.filmCard))
            footer
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        }
    }
}

extension SetupCard where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension SetupCard where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { EmptyView() }, footer: footer)
    }
}

extension SetupCard where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
    }
}

// MARK: - In-app carry

/// Where things are on screen during a carry. A reference the page holds,
/// so writing to it never redraws anything.
private final class CarryGeometry {
    var frames: [String: CGRect] = [:]
    var visibleRect: CGRect = .zero
    var scrollFrame: CGRect = .zero
    var maxScroll: CGFloat = 0
    /// The page content's frame on screen, and where the carry began.
    var contentFrame: CGRect = .zero
    var carryStart: CGPoint = .zero

    /// The player whose photo is under a screen point.
    func player(at p: CGPoint) -> UUID? {
        guard let hit = frames.first(where: { $0.key.hasPrefix("p.") && $0.value.contains(p) }) else { return nil }
        return UUID(uuidString: String(hit.key.dropFirst(2)))
    }
}

/// The page's carry, in UIKit. A probe behind the page content finds the
/// scroll view around it and adds `PlayerCarryRecognizer` there; the scroll
/// view's own pan waits for it to fail. Points are reported on SCREEN (the
/// space the drop targets measure in): the touch in the content's points
/// plus the content's frame on screen.
private struct PlayerCarryTouches: UIViewRepresentable {
    enum Phase { case began(start: CGPoint), moved, ended, cancelled }
    /// A point in the content's own points → on screen.
    var toScreen: (CGPoint) -> CGPoint
    var canStart: (CGPoint) -> Bool
    var onChange: (Phase, CGPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.coordinator = context.coordinator
        probe.isUserInteractionEnabled = false
        probe.backgroundColor = .clear
        return probe
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        context.coordinator.toScreen = toScreen
        context.coordinator.canStart = canStart
        context.coordinator.onChange = onChange
    }

    static func dismantleUIView(_ uiView: Probe, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { coordinator?.uninstall() } else { coordinator?.install(from: self) }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var toScreen: (CGPoint) -> CGPoint = { $0 }
        var canStart: (CGPoint) -> Bool = { _ in false }
        var onChange: (Phase, CGPoint) -> Void = { _, _ in }
        private weak var probe: UIView?
        private weak var scrollView: UIScrollView?
        private lazy var recognizer: PlayerCarryRecognizer = {
            let r = PlayerCarryRecognizer(target: self, action: #selector(handle(_:)))
            r.delaysTouchesEnded = false
            r.delegate = self
            r.canStart = { [weak self] p in
                guard let self, let screen = self.screen(p) else { return false }
                return self.canStart(screen)
            }
            return r
        }()

        func install(from probe: UIView) {
            self.probe = probe
            var view = probe.superview
            while let current = view, !(current is UIScrollView) { view = current.superview }
            guard let scroll = view as? UIScrollView, scroll !== scrollView else { return }
            uninstall()
            scroll.addGestureRecognizer(recognizer)
            scroll.panGestureRecognizer.require(toFail: recognizer)
            scrollView = scroll
        }

        /// SwiftUI's own gestures on the player (its Button's press starts at
        /// touch-down) would otherwise knock the carry out before it moves.
        /// Never alongside the page's scroll: that one waits for the carry.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other !== scrollView?.panGestureRecognizer
        }

        func uninstall() {
            scrollView?.removeGestureRecognizer(recognizer)
            scrollView = nil
        }

        /// A point in the window → the same point on SCREEN as SwiftUI
        /// measures it: through the probe, which fills the page content.
        private func screen(_ windowPoint: CGPoint) -> CGPoint? {
            guard let probe, let window = probe.window else { return nil }
            return toScreen(probe.convert(windowPoint, from: window))
        }

        @objc private func handle(_ r: PlayerCarryRecognizer) {
            guard let p = screen(r.windowPoint) else { return }
            switch r.state {
            case .began:
                onChange(.began(start: screen(r.windowStart) ?? p), p)
            case .changed: onChange(.moved, p)
            case .ended: onChange(.ended, p)
            case .cancelled, .failed: onChange(.cancelled, p)
            default: break
            }
        }
    }
}

/// A drag that belongs to a player from the first touch: it fails at once
/// when the touch does not start on a player (so the page scrolls without
/// waiting), and begins after 4 pt of movement — before the scroll view's
/// own pan would. A tap without movement fails, so the player's Button
/// still opens its options.
///
/// TWO FINGERS SCROLL (18 Dec 2026, Luther: "on iPhone and iPad it scrolls 2
/// times out of ten when using 2 fingers"). The fingers of a two-finger
/// swipe land a few milliseconds apart: the first, on a player, was taken
/// for a carry and the second was ignored — and the page's pan, which waits
/// for this recognizer to fail, never started. Now a second finger before
/// the carry has begun fails it, so the page scrolls. (The simulator scrolls
/// with the trackpad — no touches — which is why it looked fine there.)
private final class PlayerCarryRecognizer: UIGestureRecognizer {
    var canStart: (CGPoint) -> Bool = { _ in false }
    private(set) var windowStart: CGPoint = .zero
    private var touch: UITouch?
    var windowPoint: CGPoint { touch?.location(in: nil) ?? windowStart }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if touch != nil {
            // A second finger before the carry began: it's a scroll.
            if state == .possible { state = .failed; return }
            for t in touches { ignore(t, for: event) }
            return
        }
        guard touches.count == 1, let t = touches.first else { state = .failed; return }
        let p = t.location(in: nil)
        guard canStart(p) else { state = .failed; return }
        touch = t
        windowStart = p
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t) else { return }
        let p = t.location(in: nil)
        switch state {
        case .possible:
            // More than one finger down (they landed together): a scroll.
            if activeTouches(event) > 1 { state = .failed; return }
            if hypot(p.x - windowStart.x, p.y - windowStart.y) >= 4 { state = .began }
        case .began, .changed:
            state = .changed
        default: break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t) else { return }
        state = (state == .began || state == .changed) ? .ended : .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t) else { return }
        state = (state == .began || state == .changed) ? .cancelled : .failed
    }

    override func reset() {
        super.reset()
        touch = nil
    }

    /// Fingers on the glass in this event (ended / cancelled ones left out).
    private func activeTouches(_ event: UIEvent) -> Int {
        (event.allTouches ?? []).filter { $0.phase != .ended && $0.phase != .cancelled }.count
    }
}

private struct TargetFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

private extension View {
    /// Registers this view as a drop target under `key`.
    func dropTarget(_ key: String) -> some View {
        background(GeometryReader { g in
            // SCREEN space: the finger's screen position is the one number
            // that always matched reality (named-space frames came back
            // ~70 pt off inside the page). Re-measured as the page scrolls.
            Color.clear.preference(key: TargetFrameKey.self, value: [key: g.frame(in: .global)])
        })
    }

    /// Drag this player to carry it; the original fades while carried.
    func carryable(_ pid: UUID, in sheet: CreateGameSheet) -> some View {
        opacity(sheet.isCarrying(pid) ? 0.0 : 1)
            .dropTarget("p.\(pid)")
    }
}

/// Measure complete menu labels before wrapping. Distribute leftover space
/// within each line so even the last row aligns with the card edges.
private struct SetupRows: Layout {
    var spacing: CGFloat = 8

    private func frames(_ views: Subviews, width: CGFloat) -> [CGRect] {
        let sizes = views.map { $0.sizeThatFits(.unspecified) }
        var result: [CGRect] = []
        var y: CGFloat = 0
        while result.count < sizes.count {
            let start = result.count
            var end = start
            var used: CGFloat = 0
            var height: CGFloat = 0
            while end < sizes.count {
                let next = sizes[end].width + (end == start ? 0 : spacing)
                if end > start && used + next > width { break }
                used += next
                height = max(height, sizes[end].height)
                end += 1
            }
            let extra = (width - used) / CGFloat(end - start)
            var x: CGFloat = 0
            for i in start..<end {
                let w = max(0, sizes[i].width + extra)
                result.append(CGRect(x: x, y: y, width: w, height: height))
                x += w + spacing
            }
            y += height + spacing
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let available = width.isFinite ? width : 360
        return CGSize(width: available, height: frames(subviews, width: available).last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, rect) in zip(subviews, frames(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(rect.size))
        }
    }
}
