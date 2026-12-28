import SwiftUI
import Combine
import os
import UIKit
import AudioToolbox

// The LIVE GAME screen (scoreboard, clock, entry, Next Game) and the
// "who plays next?" chooser. Moved out of FlightySessionPageView.swift
// (25 Nov 2026, clean-up). Behaviour unchanged.

struct LiveGameScoringView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var game: SessionGame
    let students: [Student]
    let allGamesInSession: [SessionGame]
    let onSave: () -> Void
    var onSaveCompletedRound: ((SessionGame) -> Void)? = nil  // Callback to save completed round as new game
    /// NEXT GAME (20 Nov 2026, Luther): the current game is finished and
    /// saved, this new one (same teams; the chosen ones on court) is added
    /// to the session and opened in its place.
    var onNextGame: ((SessionGame) -> Void)? = nil
    /// DELETE THIS GAME from the ⋯ menu (6 Dec 2026, Luther). The caller
    /// closes the screen and removes the game.
    var onDeleteGame: (() -> Void)? = nil
    /// A team's game: its planned subs and which period this is — the
    /// panel of the team they belong to prompts them.
    var plannedSubs: [PlannedSub] = []
    var period: Int = 1
    /// The teams preselected when the "who plays next?" sheet opens (nil = closed).
    @AppStorage(GameTeamBackdrop.key) private var teamBackdrop = true
    @State private var nextPick: NextPick?
    struct NextPick: Identifiable { let id = UUID(); let teams: Set<UUID> }
    @State private var timerSeconds: Int = 0
    @State private var isTimerRunning = false
    @State private var selectedTeamIndex: Int = 0
    @State private var headerCollapsed = false
    @State private var showingRecap = false
    /// Expected stats a game per player, from their recent games before this
    /// one (CourtOrder) — the floor is shown busiest first.
    @State private var activity: [UUID: Double] = [:]
    /// Stats by quarter (14 Dec 2026).
    @State private var showingQuarters = false
    /// Value of the next basket scored by tapping a row; back to the game's
    /// standard value (setup page) after each basket.
    @State private var basketValue = 2
    /// The game's history open (hold the last-action line).
    @State private var showingHistory = false
    @State private var confirmReset = false
    @State private var confirmDelete = false
    /// THE COURT BOARD's shared state (iPad / Mac, two teams): card frames,
    /// the drag, "Rebound?", feedback (LiveCourt.swift).
    @State private var court = CourtBoard()
    @AppStorage(GameScoringSettings.schemeKey) private var schemeRaw = GameScoringScheme.tapMiss.rawValue
    @AppStorage(GameScoringSettings.holdKey) private var holdSeconds = GameScoringSettings.defaultHold
    /// One of the coach's first games on the board: the hint line shows.
    @State private var showsCourtHint = false
    /// The screen's width: a wide one (an iPad on its side, the Mac) puts the
    /// basket value beside the clock, leaving the cards more height.
    @State private var screenWidth: CGFloat = 0
    @State private var undoTick = 0
    /// Set the moment the countdown reaches 0 so we don't fire the alarm
    /// every tick afterward. Reset by `resetTimer()` and on round transitions.
    @State private var hasFiredAlarm = false
    /// Seconds of running clock per floor player not yet written into the
    /// game (written every 15 s and whenever the clock stops) — TIME ON THE
    /// COURT (29 Nov 2026).
    @State private var pendingCourtSeconds: [UUID: Int] = [:]
    /// Set when the screen itself resets the scores (a new round), so that
    /// change is not read as points scored against the floor.
    @State private var scoresResetting = false
    /// The end of the last counted second while the clock runs (GameClock,
    /// audit #5); nil while stopped.
    @State private var clockMark: Date?
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // MARK: - Countdown helpers

    /// Total seconds the game is configured to run (in quarters by time:
    /// every quarter together).
    private var totalSeconds: Int {
        if let p = game.periods, p.mode == .time { return p.quarterSeconds * p.count }
        return game.durationMinutes * 60
    }

    /// QUARTERS (13 Dec 2026): the game's periods, the top score on court and
    /// the quarter being played.
    private var periods: GamePeriods? { game.periods }
    private var playedToPoints: Bool { periods?.mode == .points }
    private var topScore: Int { activeTeamsForScoring.map { game.score(for: $0.id) }.max() ?? 0 }
    private var quarter: Int { periods?.quarter(clock: timerSeconds, topScore: topScore) ?? 1 }

    /// BETWEEN QUARTERS (14 Dec 2026): the last quarter ended and nothing has
    /// happened in the next one yet — the clock's caption says START Q3.
    private var quarterToStart: String? {
        guard periods != nil, !isTimerRunning, game.status != .completed,
              let lastEnded = game.quarterEnds?.map(\.quarter).max(),
              quarter == lastEnded + 1,
              periods.map({ !$0.finished(topScore: topScore) }) ?? false,
              !(game.events ?? []).contains(where: { $0.period == quarter }) else { return nil }
        return GamePeriods.label(quarter, chinese: isChinese)
    }

    /// How the quarter being played ends, for the badge's menu.
    private var periodNote: String? {
        guard let p = periods else { return nil }
        switch p.mode {
        case .time:
            return isChinese ? "每节 \(p.minutes) 分钟，时间到时钟自动停止" : "\(p.minutes) min a quarter — the clock stops at the end"
        case .points:
            let m = p.milestone(topScore: topScore)
            return isChinese ? "一队先到 \(m) 分时本节结束" : "The quarter ends when a team reaches \(m)"
        }
    }

    private var canEndQuarter: Bool {
        guard let p = periods, game.status != .completed else { return false }
        switch p.mode {
        case .time: return timerSeconds < totalSeconds
        case .points: return false
        }
    }

    private var endQuarterTitle: String? {
        guard canEndQuarter else { return nil }
        return isChinese ? "现在结束\(GamePeriods.label(quarter, chinese: true))" : "End Q\(quarter) now"
    }

    /// The badge over the clock: "Q2", "Q2 · to 60", "Final".
    private var periodBadge: String? {
        guard let p = periods else { return nil }
        if p.finished(topScore: topScore) || (p.mode == .time && timerSeconds >= totalSeconds) {
            return isChinese ? "终场" : "Final"
        }
        let q = GamePeriods.label(quarter, chinese: isChinese)
        if p.mode == .points {
            return isChinese ? "\(q) · 到 \(p.milestone(topScore: topScore)) 分" : "\(q) · to \(p.milestone(topScore: topScore))"
        }
        return q
    }

    /// Seconds left on the clock. Goes negative once we're in overtime;
    /// the game does not auto-end at zero — the coach decides.
    private var remainingSeconds: Int { totalSeconds - timerSeconds }

    /// Display string. Counts down to 00:00, then keeps going as "OT MM:SS"
    /// so coaches can see how much extra they're letting it run.
    private var formattedClock: String {
        // Played to points: the clock counts up, it never runs out.
        if playedToPoints {
            return String(format: "%02d:%02d", timerSeconds / 60, timerSeconds % 60)
        }
        // By time: what is left of the quarter being played.
        if let p = periods, p.mode == .time, timerSeconds < totalSeconds {
            let left = p.quarterSeconds - timerSeconds % p.quarterSeconds
            return String(format: "%02d:%02d", left / 60, left % 60)
        }
        if remainingSeconds >= 0 {
            return String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
        }
        let over = -remainingSeconds
        return String(format: "OT %02d:%02d", over / 60, over % 60)
    }

    /// True once we've crossed zero — drives the red-flash colour and the
    /// reset of the alarm guard.
    private var isExpired: Bool { !playedToPoints && timerSeconds >= totalSeconds }

    /// Has the clock entered the warning window (last 30s)? Used for tint.
    private var isWarningWindow: Bool {
        if playedToPoints { return false }
        if let p = periods, p.mode == .time, timerSeconds < totalSeconds {
            let left = p.quarterSeconds - timerSeconds % p.quarterSeconds
            return left <= 30
        }
        return remainingSeconds > 0 && remainingSeconds <= 30
    }

    private var clockTint: Color {
        if isExpired { return .red }
        if isWarningWindow { return .orange }
        return .primary
    }
    
    private var isBattleRoyal: Bool { game.gameType.isIndividual }
    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }

    private var scheme: GameScoringScheme { GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss }
    /// The court board: an iPad (regular width), two teams on court.
    @Environment(\.verticalSizeClass) private var courtHeightClass
    @State private var showLastPlay = false
    private var shortCourt: Bool { courtHeightClass == .compact && !isBattleRoyal && activeTeamsForScoring.count == 2 }
    private var usesCourt: Bool {
        !isBattleRoyal && (isIPad || shortCourt) && activeTeamsForScoring.count == 2
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isBattleRoyal {
                    battleRoyalCompactHeader
                    battleRoyalBoard
                } else if usesCourt {
                    // THE COURT BOARD (6 Dec 2026): iPad and Mac, two teams —
                    // a scoreboard whose clock is the play / pause button,
                    // the teams as photo cards either side of the stat island.
                    courtScoreboard
                    if !shortCourt { continuousBar }
                    courtEntry
                        .frame(maxWidth: 2000, maxHeight: .infinity)
                        .frame(maxWidth: .infinity)
                } else {
                    // iPhone: one team at a time, all its players on screen
                    // (October 2026 field redesign — see LiveTeamPanel).
                    liveScoreboard
                    continuousBar
                    liveEntry
                }
            }
            .filmRoomPage()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
            .navigationTitle(isBattleRoyal ? (isChinese ? "大乱斗 \(game.gameNumber)" : "Battle Royal \(game.gameNumber)") : "Game \(game.gameNumber)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(shortCourt ? .hidden : .automatic, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "完成" : "Done") { onSave(); dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    if !isBattleRoyal && onNextGame != nil {
                        Button(action: nextGameTapped) {
                            Label(isChinese ? "下一场" : "Next Game", systemImage: "forward.end.fill")
                                .labelStyle(.titleAndIcon)
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(Color.accentColor)
                        .accessibilityIdentifier("live.nextGame")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if game.status != .completed {
                        Button(role: .destructive, action: endGame) {
                            Text(isChinese ? "结束" : "End Game")
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    gameMenu
                    }
            }
            .confirmationDialog(isChinese ? "重置这场比赛？" : "Reset this game?", isPresented: $confirmReset,
                                titleVisibility: .visible) {
                Button(isChinese ? "重置比赛" : "Reset game", role: .destructive, action: resetGame)
                Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
            } message: {
                Text(isChinese ? "比分、所有球员数据、记录和时钟都会清零。队伍和阵容保留。"
                     : "Scores, every player's stats, the history and the clock go back to zero. Teams and lineups stay.")
            }
            .confirmationDialog(isChinese ? "删除这场比赛？" : "Delete this game?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button(isChinese ? "删除比赛" : "Delete game", role: .destructive) {
                    isTimerRunning = false
                    onDeleteGame?()
                }
                Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
            } message: {
                Text(isChinese ? "这场比赛和它的所有数据都会删除，无法恢复。"
                     : "The game and all its stats are removed. This can't be undone.")
            }
            .sheet(isPresented: $showingHistory) {
                GameHistorySheet(game: $game, students: students)
            }
            .onReceive(timer) { _ in
                guard isTimerRunning && game.status == .inProgress else { clockMark = nil; return }
                // Wall time, not ticks (audit #5): the timer stops in the
                // background and on the lock screen; the next tick counts
                // every second that passed.
                let step = GameClock.advance(mark: clockMark, now: Date())
                clockMark = step.mark
                guard step.seconds > 0 else { return }
                let before = timerSeconds
                var seconds = step.seconds
                // QUARTERS BY TIME: the clock stops at the end of each quarter
                // (a gap of several seconds — the app in the background — is
                // cut at the buzzer).
                var quarterEnded: Int?
                if let p = periods, p.mode == .time, before < totalSeconds {
                    let boundary = (before / p.quarterSeconds + 1) * p.quarterSeconds
                    if before + seconds >= boundary {
                        seconds = boundary - before
                        quarterEnded = boundary / p.quarterSeconds
                    }
                }
                timerSeconds += seconds
                for p in game.floorPlayers.keys { pendingCourtSeconds[p, default: 0] += seconds }
                if let ended = quarterEnded {
                    isTimerRunning = false
                    noteQuarterEnd(ended, scores: game.teamScores)
                    flushCourtSeconds()
                    game.status = .paused
                    onSave()
                    if ended < (periods?.count ?? 1) {
                        CourtHaptics.play(.heavy)
                        AudioServicesPlayAlertSound(SystemSoundID(1005))
                        court.say(isChinese ? "第\(ended)节结束 · 点时钟开始第\(ended + 1)节"
                                            : "End of Q\(ended) · tap the clock for Q\(ended + 1)")
                        return
                    }
                }
                if timerSeconds / 15 != before / 15 { flushCourtSeconds() }
                // First tick that crosses the duration: ring + vibrate but
                // keep ticking. Coach manually ends the game from the toolbar.
                if !hasFiredAlarm && isExpired {
                    fireExpirationAlarm()
                    hasFiredAlarm = true
                }
            }
            // ON-COURT PLUS-MINUS: every change of a team's score once the
            // game has started is credited to the players on the floor
            // (Undo takes it back the same way).
            .onChange(of: game.teamScores) { old, new in
                if scoresResetting { scoresResetting = false; return }
                announceQuarter(old: old, new: new)
                guard game.startedAt != nil else { return }
                for team in Set(old.keys).union(new.keys) {
                    game.recordScoreChange(team: team, by: (new[team] ?? 0) - (old[team] ?? 0))
                }
            }
            .onDisappear {
                flushCourtSeconds()
                UIApplication.shared.isIdleTimerDisabled = false
            }
            // A running clock keeps the screen awake (audit #5).
            .onChange(of: isTimerRunning) { _, running in
                UIApplication.shared.isIdleTimerDisabled = running
                if !running { clockMark = nil }
            }
            // Who is likely to get stats, from their games before this one.
            .task(id: game.id) {
                let lines = GameLedger.lines(sessions: SwiftDataManager.shared.sessionEvents)
                activity = CourtOrder.activity(lines: lines, excludingGame: game.id)
            }
            .onAppear {
                basketValue = game.basketValue
                if usesCourt { showsCourtHint = GameScoringSettings.showsHint(gameId: game.id) }
                if game.status == .paused, game.startedAt != nil {
                    // Paused (a quarter's buzzer, or by hand): the clock as it
                    // stood — it used to come back at 0:00, in Q1.
                    timerSeconds = game.clockSeconds ?? game.timedSeconds
                    if isExpired { hasFiredAlarm = true }
                } else if game.status == .inProgress, let startedAt = game.startedAt {
                    // The clock as it stood when the screen last closed (its
                    // running seconds, audit #5), else wall time since the start.
                    timerSeconds = game.clockSeconds ?? (game.timedSeconds > 0 ? game.timedSeconds : Int(Date().timeIntervalSince(startedAt)))
                    // If the app was backgrounded past expiration, don't
                    // ring the alarm now — only ring on a live transition.
                    if isExpired { hasFiredAlarm = true }
                }
            }
            .sheet(isPresented: $showingQuarters) {
                NavigationStack {
                    ScrollView {
                        QuarterStatsView(game: game, chinese: isChinese, name: name)
                            .padding(16)
                    }
                    .background(GameRecapView.page.ignoresSafeArea())
                    .navigationTitle(isChinese ? "分节数据" : "Stats by quarter")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(isChinese ? "完成" : "Done") { showingQuarters = false }
                        }
                    }
                }
                .environment(\.colorScheme, .dark)
            }
            .sheet(isPresented: $showingRecap) {
                GameRecapView(game: game, students: students, allGamesInSession: allGamesInSession)
            }
            // A sheet, not a popover on the toolbar button: a toolbar
            // popover kept a stale copy of the choice (nothing ticked).
            .sheet(item: $nextPick) { pick in
                NextTeamsChooser(game: game, required: teamsOnCourtCount, initial: pick.teams,
                                 gameNumber: allGamesInSession.count + 1) { chosen in
                    nextPick = nil
                    startNextGame(onCourt: game.teams.map(\.id).filter { chosen.contains($0) })
                }
                .presentationDetents([.height(CGFloat(200 + 50 * game.teams.count))])
            }
        }
    }
    
    // MARK: - Battle Royal Header
    private var battleRoyalHeader: some View {
        VStack(spacing: 16) {
            // Timer
            VStack(spacing: 4) {
                Text(String(format: "%02d:%02d", timerSeconds / 60, timerSeconds % 60))
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .foregroundStyle(timerSeconds >= game.durationMinutes * 60 ? AnyShapeStyle(Color.red) : AnyShapeStyle(HierarchicalShapeStyle.primary))
                    .contentTransition(.numericText())
                Text("/ \(game.durationMinutes):00")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            // Timer controls
            if game.status != .completed {
                HStack(spacing: 12) {
                    Button(action: toggleTimer) {
                        Label(
                            isTimerRunning ? (isChinese ? "暂停" : "Pause")
                                            : (game.status == .ready ? (isChinese ? "开始" : "Start") : (isChinese ? "继续" : "Resume")),
                            systemImage: isTimerRunning ? "pause.fill" : "play.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.regular)
                    .tint(isTimerRunning ? .red : .green)
                    .sensoryFeedback(.impact, trigger: isTimerRunning)

                    Button(action: resetTimer) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.regular)
                    .tint(.secondary)
                }
            }

            // Crown + title
            Label {
                Text(isChinese ? "个人排名" : "Leaderboard")
                    .font(.headline)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: "crown.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.top, 8)
            
            // Top 3 preview
            let leaderboard = game.individualLeaderboard
            if !leaderboard.isEmpty {
                HStack(spacing: 16) {
                    ForEach(Array(leaderboard.prefix(3).enumerated()), id: \.element.playerId) { index, entry in
                        if let student = students.first(where: { $0.id == entry.playerId }) {
                            VStack(spacing: 6) {
                                ZStack(alignment: .top) {
                                    StudentAvatarView(student: student, size: 50)
                                    if index == 0 {
                                        Image(systemName: "crown.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(.yellow)
                                            .offset(y: -10)
                                    }
                                }
                                Text("\(entry.points)")
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(index == 0 ? .orange : (index == 1 ? .gray : .brown))
                                Text(student.primaryDisplayName.components(separatedBy: " ").first ?? student.primaryDisplayName)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }.padding(24).background(Color.filmCard)
    }
    
    // MARK: - Battle Royal Compact Header
    private var battleRoyalCompactHeader: some View {
        VStack(spacing: 8) {
            // Timer and controls in one row
            HStack(spacing: 12) {
                // Countdown clock
                Text(formattedClock)
                    .font(.system(size: 36, weight: .heavy, design: .monospaced))
                    .foregroundStyle(clockTint)
                    .contentTransition(.numericText())
                    .symbolEffect(.pulse, options: .repeating, isActive: isExpired && isTimerRunning)
                Text("/ \(game.durationMinutes):00")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Spacer()

                // Timer controls
                if game.status != .completed {
                    bigPlayPauseButton
                    Button(action: resetTimer) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(10)
                            .background(Color.gray.opacity(0.12), in: Circle())
                    }
                }
            }
            
            // Top 3 leaderboard compact
            let leaderboard = game.individualLeaderboard
            if !leaderboard.isEmpty {
                HStack(spacing: 16) {
                    ForEach(Array(leaderboard.prefix(3).enumerated()), id: \.element.playerId) { index, entry in
                        if let student = students.first(where: { $0.id == entry.playerId }) {
                            HStack(spacing: 6) {
                                if index == 0 {
                                    Image(systemName: "crown.fill").font(.system(size: 12)).foregroundColor(.orange)
                                }
                                Text(student.primaryDisplayName.components(separatedBy: " ").first ?? student.primaryDisplayName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Text("\(entry.points)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(index == 0 ? .orange : (index == 1 ? .gray : .brown))
                            }
                        }
                    }
                    Spacer()
                }
            }
        }.padding(.horizontal, 16).padding(.vertical, 12).background(Color.filmCard)
    }
    
    // MARK: - Compact Game Header (smaller to show more players)
    private var compactGameHeader: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Text(formattedClock)
                    .font(.system(size: 36, weight: .heavy, design: .monospaced))
                    .foregroundStyle(clockTint)
                    .contentTransition(.numericText())
                    .symbolEffect(.pulse, options: .repeating, isActive: isExpired && isTimerRunning)
                Text(String(format: "/ %d:00", game.durationMinutes))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Spacer()

                if game.status != .completed {
                    bigPlayPauseButton
                    Button(action: resetTimer) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.regular)
                    .tint(.secondary)
                }
            }

            // Team scores
            let teamsOnCourt = game.activeTeams.isEmpty ? game.teams : game.activeTeams
            HStack(spacing: 0) {
                ForEach(Array(teamsOnCourt.enumerated()), id: \.element.id) { index, team in
                    HStack(spacing: 8) {
                        Circle().fill(Color(hex: team.colorHex)).frame(width: 24, height: 24)
                            .overlay(
                                Text(String(team.name.prefix(1)))
                                    .font(.caption2.bold())
                                    .foregroundStyle(team.colorHex == "#F5F5F5" ? AnyShapeStyle(HierarchicalShapeStyle.primary) : AnyShapeStyle(Color.white))
                            )
                        Text("\(game.score(for: team.id))")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color(hex: team.colorHex))
                            .contentTransition(.numericText(value: Double(game.score(for: team.id))))
                    }
                    .frame(maxWidth: .infinity)
                    if index < teamsOnCourt.count - 1 {
                        Text("vs")
                            .font(.subheadline.bold())
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // Waiting teams
            if !game.waitingTeams.isEmpty {
                HStack(spacing: 6) {
                    Text(isChinese ? "候场" : "Next")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(game.waitingTeams) { team in
                        HStack(spacing: 4) {
                            TeamMark(team: team, size: 22)
                            Text(GameTeam.localizedColorName(team.name))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .filmGlass(.regular, in: Capsule())
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.filmMaterial)
    }
    
    private var gameHeader: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(String(format: "%02d:%02d", timerSeconds / 60, timerSeconds % 60)).font(.system(size: 48, weight: .bold, design: .monospaced)).foregroundColor(timerSeconds >= game.durationMinutes * 60 ? .red : .black)
                Text("/ \(game.durationMinutes):00").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            if game.status != .completed {
                HStack(spacing: 16) {
                    Button(action: toggleTimer) {
                        HStack(spacing: 6) { Image(systemName: isTimerRunning ? "pause.fill" : "play.fill"); Text(isTimerRunning ? (isChinese ? "暂停" : "Pause") : (game.status == .ready ? (isChinese ? "开始" : "Start") : (isChinese ? "继续" : "Resume"))) }
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(.white).padding(.horizontal, 20).padding(.vertical, 10).background(isTimerRunning ? .orange : .green).cornerRadius(20)
                    }
                    Button(action: resetTimer) { Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary).padding(10).background(Color.gray.opacity(0.1)).cornerRadius(20) }
                }
            }
            // Only show active teams on court
            let teamsOnCourt = game.activeTeams.isEmpty ? game.teams : game.activeTeams
            HStack(spacing: 0) {
                ForEach(Array(teamsOnCourt.enumerated()), id: \.element.id) { index, team in
                    VStack(spacing: 8) {
                        Circle().fill(Color(hex: team.colorHex)).frame(width: 40, height: 40).overlay(Text(String(team.name.prefix(1))).font(.system(size: 16, weight: .bold)).foregroundColor(.white))
                        Text("\(game.score(for: team.id))").font(.system(size: 36, weight: .bold, design: .rounded)).foregroundColor(Color(hex: team.colorHex))
                        Text(GameTeam.localizedColorName(team.name)).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        if game.teams.count > 2 {
                            Text("\(team.wins)W-\(team.losses)L").font(.system(size: 10, weight: .medium)).foregroundColor(.gray.opacity(0.7))
                        }
                    }.frame(maxWidth: .infinity)
                    if index < teamsOnCourt.count - 1 { Text("vs").font(.system(size: 20, weight: .bold)).foregroundColor(.gray.opacity(0.4)) }
                }
            }
            // Show waiting teams if more than 2 teams total
            if !game.waitingTeams.isEmpty {
                HStack(spacing: 8) {
                    Text(isChinese ? "候场" : "NEXT UP").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.gray.opacity(0.6))
                    ForEach(game.waitingTeams) { team in
                        HStack(spacing: 4) {
                            Circle().fill(Color(hex: team.colorHex)).frame(width: 16, height: 16)
                            Text(team.name).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                            Text("\(team.wins)W").font(.system(size: 10)).foregroundColor(.gray.opacity(0.7))
                        }.padding(.horizontal, 8).padding(.vertical, 4).background(Color.gray.opacity(0.1)).cornerRadius(12)
                    }
                }.padding(.top, 8)
            }
        }.padding(24).background(Color.filmCard)
    }
    
    // MARK: - Live entry (iPhone)

    /// THE COURT BOARD'S SCOREBOARD: each team's name and score either side;
    /// in the middle the clock — tap it to start or pause — and the basket
    /// value. Team fouls show under a team's name once fouls are counted.
    private var gameMenu: some View {
        Menu {
            if shortCourt {
                if game.status != .completed {
                    Button(role: .destructive, action: endGame) {
                        Label(isChinese ? "结束" : "End Game", systemImage: "stop.circle")
                    }
                }
                if game.gameType == .continuousFullCourt, game.continuousOrder.count == 3 {
                    let waiting = game.continuousOrder[2]
                    Text((isChinese ? "候场 " : "Waiting ") + GameTeam.localizedColorName(waiting.name) + " · \(game.score(for: waiting.id))")
                    if game.status != .completed {
                        Button(action: previousPossession) {
                            Label(isChinese ? "退回上一回合" : "Back one possession", systemImage: "arrow.uturn.backward")
                        }
                        .accessibilityIdentifier("live.continuous.previous")
                    }
                } else if !game.waitingTeams.isEmpty {
                    Section(isChinese ? "候场" : "Waiting") {
                        ForEach(game.waitingTeams) { team in
                            Text(GameTeam.localizedColorName(team.name))
                        }
                    }
                }
            }
            if usesCourt {
                Picker(selection: $schemeRaw) {
                    ForEach(GameScoringScheme.allCases) { s in
                        Text(s.title(chinese: isChinese)).tag(s.rawValue)
                    }
                } label: {
                    Label(isChinese ? "记录方式" : "Gesture scheme", systemImage: "hand.tap")
                }
                if game.status != .completed {
                    Button(action: resetTimer) {
                        Label(isChinese ? "时钟归零" : "Reset clock", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            if !isBattleRoyal {
                Toggle(isOn: $teamBackdrop) {
                    Label(isChinese ? "照片背景用队伍颜色" : "Team colour behind photos",
                          systemImage: "paintpalette")
                }
            }
            if periods != nil {
                Divider()
                Button { showingQuarters = true } label: {
                    Label(isChinese ? "分节数据" : "Stats by quarter", systemImage: "square.grid.3x2")
                }
                .accessibilityIdentifier("live.quarters")
                if let p = periods, p.mode == .time, timerSeconds < totalSeconds, game.status != .completed {
                    // A quarter cut short (the gym's time, a coach's call):
                    // the clock jumps to its end and stops, as at the buzzer.
                    Button { endQuarterNow() } label: {
                        Label(isChinese ? "结束\(GamePeriods.label(quarter, chinese: true))" : "End Q\(quarter) now",
                              systemImage: "forward.end")
                    }
                    .accessibilityIdentifier("live.endQuarter")
                }
            }
            Divider()
            Button { showingHistory = true } label: {
                Label(isChinese ? "比赛记录" : "Game history", systemImage: "list.bullet.rectangle")
            }
            Button(role: .destructive) { confirmReset = true } label: {
                Label(isChinese ? "重置比赛" : "Reset game", systemImage: "arrow.counterclockwise.circle")
            }
            .accessibilityIdentifier("live.resetGame")
            if onDeleteGame != nil {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(isChinese ? "删除比赛" : "Delete game", systemImage: "trash")
                }
                .accessibilityIdentifier("live.deleteGame")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityIdentifier("live.more")
    }

    private var shortCourtLeading: some View {
        HStack(spacing: 0) {
            Button { onSave(); dismiss() } label: {
                Label(isChinese ? "完成" : "Done", systemImage: "chevron.down")
                    .frame(width: 40, height: 44)
            }
            if game.events?.last != nil || GameCameraController.shared.remoteRecording {
                Button { showLastPlay = true } label: {
                    Label(lastActionText, systemImage: GameCameraController.shared.remoteRecording ? "record.circle" : "clock.arrow.circlepath")
                        .frame(width: 40, height: 44)
                }
                .popover(isPresented: $showLastPlay) {
                    lastActionBar.frame(width: 350).padding(6).presentationCompactAdaptation(.popover)
                }
            }
        }
        .labelStyle(.iconOnly)
        .font(.headline)
    }

    private var shortCourtTrailing: some View {
        HStack(spacing: 0) {
            if game.gameType == .continuousFullCourt && game.continuousOrder.count == 3 && game.status != .completed {
                Button(action: nextPossession) {
                    Label(isChinese ? "换攻" : "Possession over", systemImage: "arrow.triangle.2.circlepath")
                        .labelStyle(.iconOnly)
                        .frame(width: 40, height: 44)
                }
                .accessibilityIdentifier("live.continuous.next")
            }
            if onNextGame != nil {
                Button(action: nextGameTapped) {
                    Label(isChinese ? "下一场" : "Next Game", systemImage: "forward.end.fill")
                        .labelStyle(.iconOnly)
                        .frame(width: 40, height: 44)
                }
                .accessibilityIdentifier("live.nextGame")
            }
            gameMenu.frame(width: 40, height: 44)
        }
        .font(.headline)
    }

    private var courtScoreboard: some View {
        let teams = activeTeamsForScoring
        return VStack(spacing: 6) {
            HStack(alignment: .center, spacing: shortCourt ? 6 : 20) {
                if shortCourt { shortCourtLeading }
                if let a = teams.first { courtSide(a, index: 0, trailing: false) }
                VStack(spacing: 6) {
                    if game.status == .completed {
                        Text(formattedClock)
                            .font(.system(size: 42, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(.secondary)
                    } else if shortCourt || screenWidth >= 1000 {
                        HStack(spacing: shortCourt ? 5 : 16) {
                            CourtClock(text: formattedClock, tint: clockTint, running: isTimerRunning,
                                       started: timerSeconds > 0 || game.startedAt != nil, period: periodBadge, startsQuarter: quarterToStart,
                                       periodNote: periodNote, onEndQuarter: canEndQuarter ? { endQuarterNow() } : nil,
                                       endQuarterTitle: endQuarterTitle, onQuarterStats: { showingQuarters = true },
                                       action: toggleTimer)
                            if shortCourt && screenWidth < 700 {
                                Menu {
                                    ForEach(1...3, id: \.self) { value in
                                        Button("+\(value)") { court.closeRebound(); basketValue = value }
                                    }
                                } label: {
                                    Text("+\(basketValue)").font(.headline).frame(width: 40, height: 40)
                                }
                            } else {
                                basketValueStrip.frame(width: shortCourt ? 142 : 200)
                            }
                        }
                    } else {
                        CourtClock(text: formattedClock, tint: clockTint, running: isTimerRunning,
                                   started: timerSeconds > 0 || game.startedAt != nil, period: periodBadge, startsQuarter: quarterToStart,
                                       periodNote: periodNote, onEndQuarter: canEndQuarter ? { endQuarterNow() } : nil,
                                       endQuarterTitle: endQuarterTitle, onQuarterStats: { showingQuarters = true },
                                       action: toggleTimer)
                        basketValueStrip
                            .frame(width: 220)
                    }
                }
                if teams.count > 1 { courtSide(teams[1], index: 1, trailing: true) }
                if shortCourt { shortCourtTrailing }
            }
            if !shortCourt && !game.waitingTeams.isEmpty {
                HStack(spacing: 6) {
                    Text(isChinese ? "候场" : "Next").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(game.waitingTeams) { team in
                        HStack(spacing: 4) {
                            TeamMark(team: team, size: 22)
                            Text(GameTeam.localizedColorName(team.name)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, shortCourt ? 8 : 24)
        .padding(.vertical, shortCourt ? 0 : 10)
        .frame(height: shortCourt ? 48 : nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.scoreboard")
        .frame(maxWidth: 1600)
        .frame(maxWidth: .infinity)
        .background(.filmMaterial)
        .overlay {
            if shortCourt && game.status != .completed && (court.rebound != nil || court.message != nil || showsCourtHint) {
                CourtFooterLine(board: court, scheme: scheme, showsHint: showsCourtHint)
                    .background(.regularMaterial)
                    .allowsHitTesting(court.rebound != nil)
                    .task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { showsCourtHint = false } }
            }
        }
    }

    private func courtSide(_ team: GameTeam, index: Int, trailing: Bool) -> some View {
        let colour = team.displayColor(for: colorScheme)
        let score = game.score(for: team.id)
        let fouls = game.teamFouls(team.id)
        let name = VStack(alignment: trailing ? .leading : .trailing, spacing: 3) {
            teamScoreSwitchLabel(team: team, index: index)
            // Only once this team has a foul (a "0" on both sides was noise).
            if fouls > 0 {
                let penalty = fouls >= GameScoringSettings.teamFoulPenalty
                Text(shortCourt ? (isChinese ? "犯规 \(fouls)" : "\(fouls) PF") : isChinese ? "全队犯规 \(fouls)\(penalty ? " · 罚球" : "")" : "Team fouls \(fouls)\(penalty ? " · penalty" : "")")
                    .font(.caption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(penalty ? Color.red : (fouls == GameScoringSettings.teamFoulPenalty - 1 ? Color.orange : Color.secondary))
                    .accessibilityIdentifier("live.teamFouls")
            }
        }
        let number = Text("\(score)")
            .font(.system(size: shortCourt ? 28 : 60, weight: .heavy, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
            .monospacedDigit()
            .foregroundStyle(Self.readableScore(colour, hex: team.colorHex, dark: colorScheme == .dark))
            .contentTransition(.numericText(value: Double(score)))
            .keyframeAnimator(initialValue: CGFloat(1), trigger: score) { content, s in
                content.scaleEffect(s)
            } keyframes: { _ in
                CubicKeyframe(1.14, duration: 0.1)
                CubicKeyframe(0.985, duration: 0.11)
                CubicKeyframe(1, duration: 0.12)
            }
        return HStack(spacing: shortCourt ? 5 : 16) {
            if trailing { number; name } else { name; number }
        }
        .frame(maxWidth: .infinity, alignment: trailing ? .leading : .trailing)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live.court.score.\(index)")
    }

    /// A score readable on the page: a pale team colour (yellow, white) on a
    /// light page is the ink instead, a deep one on a dark page too; the
    /// team's dot beside the name keeps the colour.
    static func readableScore(_ colour: Color, hex: String, dark: Bool) -> Color {
        let clean = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        guard clean.count == 6, Scanner(string: clean).scanHexInt64(&value) else { return colour }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if !dark && luminance > 0.55 { return .primary }
        if dark && luminance < 0.12 { return .primary }
        return colour
    }

    /// The team's name: with waiting teams before the start, a menu to put
    /// another team on (WHO IS UP); else just the name.
    @ViewBuilder
    private func teamScoreSwitchLabel(team: GameTeam, index: Int) -> some View {
        let label = HStack(spacing: shortCourt ? 4 : 10) {
            TeamMark(team: team, size: shortCourt ? 22 : 68)

            if !shortCourt || screenWidth >= 750 {
                Text(GameTeam.localizedColorName(team.name)).font(shortCourt ? .caption.bold() : .title3.weight(.bold))
                    .lineLimit(shortCourt ? 1 : 2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if lineupEditable { Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
        }
        if lineupEditable {
            Menu {
                Section(isChinese ? "换上哪队？" : "Who's up instead?") {
                    ForEach(game.waitingTeams) { waiting in
                        Button { putOnCourt(waiting, replacing: team) } label: {
                            Label(GameTeam.localizedColorName(waiting.name), systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
            } label: { label }
            .buttonStyle(.plain)
            .accessibilityIdentifier("live.team.\(index)")
        } else {
            label.accessibilityIdentifier("live.team.\(index)")
        }
    }

    private var liveScoreboard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text(formattedClock)
                    .font(.system(size: 30, weight: .heavy, design: .monospaced))
                    .foregroundStyle(clockTint)
                    .contentTransition(.numericText())
                if let periodBadge {
                    Text(periodBadge)
                        .font(.system(size: 12, weight: .heavy)).tracking(0.6)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor))
                        .accessibilityIdentifier("live.period")
                }
                Spacer()
                if game.status != .completed {
                    Button(action: resetTimer) {
                        Image(systemName: "arrow.counterclockwise").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.circle).tint(.secondary)
                    Button(action: toggleTimer) {
                        Image(systemName: isTimerRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(isTimerRunning ? Color.orange : Color.green))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isTimerRunning ? "Pause timer" : "Start timer")
                }
            }
            HStack(spacing: 8) {
                ForEach(Array(activeTeamsForScoring.enumerated()), id: \.element.id) { index, team in
                    teamScoreSwitch(team: team, index: index)
                }
            }
            if !game.waitingTeams.isEmpty {
                HStack(spacing: 6) {
                    Text(isChinese ? "候场" : "Next").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(game.waitingTeams) { team in
                        HStack(spacing: 4) {
                            TeamMark(team: team, size: 22)
                            Text(GameTeam.localizedColorName(team.name)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.filmMaterial)
        .sensoryFeedback(.selection, trigger: selectedTeamIndex)
    }

    /// WHO IS UP (19 Nov 2026, Luther: with more than two teams, tap a team on
    /// the scoreboard and pick which team plays instead). Only before the
    /// clock has run and before anyone has a stat — after that the round is
    /// under way and the rotation decides.
    private var lineupEditable: Bool {
        guard game.status != .completed, !game.waitingTeams.isEmpty,
              timerSeconds == 0, !isTimerRunning else { return false }
        let noStats = game.playerStats.allSatisfy {
            $0.points == 0 && $0.rebounds == 0 && $0.assists == 0 && $0.steals == 0 && $0.blocks == 0
        }
        return noStats && game.baskets.isEmpty && game.teamScores.values.allSatisfy { $0 == 0 }
    }

    /// `waiting` goes on court in `current`'s slot, and `current` takes
    /// `waiting`'s place in the queue.
    private func putOnCourt(_ waiting: GameTeam, replacing current: GameTeam) {
        guard let slot = game.activeTeamIds.firstIndex(of: current.id),
              let a = game.teams.firstIndex(where: { $0.id == current.id }),
              let b = game.teams.firstIndex(where: { $0.id == waiting.id }) else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            game.activeTeamIds[slot] = waiting.id
            game.teams.swapAt(a, b)
        }
        HapticFeedback.impact(.light)
        onSave()
    }

    @ViewBuilder
    private func teamScoreSwitch(team: GameTeam, index: Int) -> some View {
        if lineupEditable {
            Menu {
                Section(isChinese ? "换上哪队？" : "Who's up instead?") {
                    ForEach(game.waitingTeams) { waiting in
                        Button {
                            putOnCourt(waiting, replacing: team)
                        } label: {
                            Label(GameTeam.localizedColorName(waiting.name), systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
                if !(isIPad && activeTeamsForScoring.count == 2) {
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selectedTeamIndex = index }
                    } label: {
                        Label(isChinese ? "显示\(GameTeam.localizedColorName(team.name))的球员" : "Show \(GameTeam.localizedColorName(team.name))'s players",
                              systemImage: "person.3")
                    }
                }
            } label: {
                teamScoreLabel(team: team, index: index, choosable: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("live.team.\(index)")
        } else {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selectedTeamIndex = index }
            } label: {
                teamScoreLabel(team: team, index: index, choosable: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("live.team.\(index)")
        }
    }

    private func teamScoreLabel(team: GameTeam, index: Int, choosable: Bool) -> some View {
        // Side by side (iPad / Mac) both teams are on screen: no selection.
        let selected = (isIPad && activeTeamsForScoring.count == 2) || selectedTeamIndex == index
        let color = team.displayColor(for: colorScheme)
        return Group {
            HStack(spacing: 8) {
                TeamMark(team: team, size: 40)

                Text(GameTeam.localizedColorName(team.name))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? .primary : .secondary)
                if choosable {
                    // Says the team can be swapped for a waiting one.
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Text("\(game.score(for: team.id))")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .contentTransition(.numericText(value: Double(game.score(for: team.id))))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(selected ? 0.18 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? color : .clear, lineWidth: 2))
        }
    }

    /// Basket-value strip, the selected team's players, and the last action.
    @ViewBuilder
    private var liveEntry: some View {
        let teams = activeTeamsForScoring
        if selectedTeamIndex < teams.count {
            let team = teams[selectedTeamIndex]
            VStack(spacing: 10) {
                if game.status != .completed {
                    basketValueStrip
                }
                LiveTeamPanel(game: $game, team: team, students: students,
                              pointValue: basketValue, onAction: log,
                              plannedSubs: plannedSubs, period: period, elapsedSeconds: timerSeconds,
                              onTypedScore: typeScore, activity: activity)
                    .id(team.id)
                    .transition(.asymmetric(
                        insertion: .move(edge: selectedTeamIndex == 0 ? .leading : .trailing),
                        removal: .move(edge: selectedTeamIndex == 0 ? .trailing : .leading)))
                    .allowsHitTesting(game.status != .completed)
                lastActionBar
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .clipped()
        }
    }

    /// THE COURT BOARD: both teams' cards either side of the stat island, the
    /// drag drawn over everything, "Rebound?" / a message / the hint, then
    /// the last action and Undo. A tap on empty space ends "Rebound?".
    private var courtEntry: some View {
        let teams = activeTeamsForScoring
        return GeometryReader { geo in
            let narrow = geo.size.width < 900
            VStack(spacing: shortCourt ? 4 : 10) {
                HStack(alignment: .center, spacing: narrow ? 10 : 14) {
                    if let a = teams.first { courtPanel(a, leading: true) }
                    if game.status != .completed {
                        CourtStatIsland(board: court, chips: CourtChip.island(for: scheme), compact: narrow) { chip, player, team in
                            giveStat(chip, to: player, team: team)
                        }
                        .frame(width: narrow ? 72 : 84)
                    }
                    if teams.count > 1 { courtPanel(teams[1], leading: false) }
                }
                .frame(maxHeight: .infinity)
                .overlay { CourtDragOverlay(board: court) }
                .onChange(of: teams.map(\.id), initial: true) { _, ids in court.onCourt = Set(ids) }
                CourtBenches(game: $game, teams: teams, students: students, court: court,
                             plannedSubs: plannedSubs, period: period, short: shortCourt)
                if !shortCourt && game.status != .completed {
                    CourtFooterLine(board: court, scheme: scheme, showsHint: showsCourtHint)
                }
                if !shortCourt { lastActionBar }
            }
            .padding(.horizontal, shortCourt ? 6 : 16)
            .padding(.top, shortCourt ? 3 : 12)
            .padding(.bottom, shortCourt ? 3 : 8)
            .background {
                // Empty space: "nobody got the rebound".
                Color.clear.contentShape(Rectangle())
                    .onTapGesture {
                        guard court.rebound != nil else { return }
                        court.closeRebound()
                        court.say(isChinese ? "没人抢到篮板" : "No rebound")
                    }
            }
        }
    }

    private func courtPanel(_ team: GameTeam, leading: Bool) -> some View {
        LiveTeamPanel(game: $game, team: team, students: students,
                      pointValue: basketValue, onAction: log,
                      plannedSubs: plannedSubs, period: period, elapsedSeconds: timerSeconds,
                      court: court, photoLeading: leading, scheme: scheme,
                      holdSeconds: GameScoringSettings.clampHold(holdSeconds),
                      onTypedScore: typeScore, activity: activity)
            // A finished game stays read-only — but the opponent's score can
            // still be typed in after the game (13 Dec 2026).
            .allowsHitTesting(game.status != .completed || team.playerIds.isEmpty)
    }

    /// A stat from the island dropped on a player.
    private func giveStat(_ chip: CourtChip, to player: UUID, team: UUID) {
        log(GameStatAction(playerId: player, teamId: team, kind: chip.kind))
        court.emit(chip == .miss ? .miss : .stat(chip), on: player)
        CourtHaptics.play(.medium)
    }

    /// +1 / +2 / +3. The game's standard value (set on the setup page) is
    /// selected by default and marked; any other is for the next basket only.
    private var basketValueStrip: some View {
        HStack(spacing: 6) {
            ForEach(1...3, id: \.self) { value in
                let selected = basketValue == value
                let standard = game.basketValue == value
                Button {
                    court.closeRebound()
                    basketValue = value
                } label: {
                    VStack(spacing: 0) {
                        Text("+\(value)")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        if standard {
                            Text(isChinese ? "标准" : "standard")
                                .font(.system(size: 9, weight: .semibold))
                                .opacity(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .background(RoundedRectangle(cornerRadius: 10)
                        .fill(selected ? Color.accentColor : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                // A keyboard (the Mac, an iPad's): 1 · 2 · 3 pick the value.
                .keyboardShortcut(KeyEquivalent(Character("\(value)")), modifiers: [])
                .accessibilityIdentifier("live.value.\(value)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: basketValue)
    }

    private var lastActionBar: some View {
        HStack(spacing: 10) {
            // The game camera is filming (17 Dec 2026).
            if GameCameraController.shared.remoteRecording {
                Label("REC", systemImage: "circle.fill")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.red)
                    .labelStyle(.titleAndIcon)
                    .accessibilityLabel(isChinese ? "比赛相机正在录像" : "The game camera is recording")
                    .accessibilityIdentifier("live.camera")
            }
            Text(lastActionText)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .contentShape(Rectangle())
                // HOLD = the whole history (6 Dec 2026, Luther).
                .onLongPressGesture(minimumDuration: 0.4) {
                    HapticFeedback.impact(.medium)
                    showingHistory = true
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(isChinese ? "按住查看比赛记录" : "Hold for the game's history")
                .accessibilityAction(named: isChinese ? "比赛记录" : "Game history") { showingHistory = true }
                .accessibilityIdentifier("live.last")
            // "THAT WAS EARLIER" (17 Dec 2026): the last stat was logged
            // late — move it back so the game film's clip lands on the play.
            if let last = game.events?.last {
                Menu {
                    ForEach(GameFilmEarlier.choices, id: \.self) { seconds in
                        Button(isChinese ? "早 \(seconds) 秒" : "\(seconds) s earlier") {
                            game.moveEarlier(event: last.basketId.uuidString, seconds: seconds)
                            HapticFeedback.impact(.light)
                        }
                    }
                } label: {
                    Label(isChinese ? "更早" : "Earlier", systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.iconOnly)
                        .frame(width: usesCourt ? 30 : 40, height: usesCourt ? 30 : 40)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel(isChinese ? "上一条其实更早" : "The last stat happened earlier")
                .accessibilityIdentifier("live.earlier")
            }
            Button(action: undoLast) {
                Label(isChinese ? "撤销" : "Undo", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, usesCourt ? 8 : 14)
                    .frame(minHeight: usesCourt ? 30 : 40)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .disabled((game.events ?? []).isEmpty)
            .keyboardShortcut("z", modifiers: .command)
            .accessibilityIdentifier("live.undo")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
        .sensoryFeedback(.warning, trigger: undoTick)
    }

    private func name(_ id: UUID) -> String {
        students.first { $0.id == id }?.primaryDisplayName ?? "—"
    }

    private var lastActionText: String {
        guard let last = game.events?.last else {
            if usesCourt {
                return isChinese ? "第 \(game.gameNumber) 场 · 点时钟开始" : "Game \(game.gameNumber) · tap the clock to start"
            }
            if isBattleRoyal {
                return isChinese ? "点球员卡片记进球 · 下面记篮板、抢断、盖帽" : "Tap a player for a basket · REB, STL, BLK under each"
            }
            return isChinese ? "点击球员得分 · 按住拖到传球人记助攻" : "Tap a player to score · drag to the passer for an assist"
        }
        let who = name(last.playerId)
        switch last.kind {
        case .points(let n):
            let assist = last.assistId.map { isChinese ? " · 助攻 \(name($0))" : " · assist \(name($0))" } ?? ""
            return "+\(n) \(who)\(assist)"
        case .rebound: return (isChinese ? "篮板 " : "Rebound ") + who
        case .steal:
            let from = last.counterpartId.map { isChinese ? " · 断 \(name($0))" : " · from \(name($0))" } ?? ""
            return (isChinese ? "抢断 " : "Steal ") + who + from
        case .block: return (isChinese ? "盖帽 " : "Block ") + who
        case .miss:
            // The kind of shot missed (13 Dec 2026): +1 = a free throw.
            let v = last.shotValue ?? game.basketValue
            let kind = v == 1 && game.oneIsFreeThrow ? (isChinese ? "罚球" : "free throw") : (isChinese ? "\(v)分" : "\(v)")
            return isChinese ? "\(kind)不中 \(who)" : "Missed \(kind) · \(who)"
        case .turnover:
            let by = last.counterpartId.map { isChinese ? " · 被 \(name($0)) 断" : " · taken by \(name($0))" } ?? ""
            return (isChinese ? "失误 " : "Turnover ") + who + by
        case .foul:
            let n = game.stats(for: last.playerId)?.fouls ?? 0
            return (isChinese ? "犯规 " : "Foul ") + who + (isChinese ? " · 第 \(n) 次" : " · \(n) PF")
        }
    }

    private func log(_ action: GameStatAction) {
        if action.kind == .miss { court.openRebound() } else { court.closeRebound() }
        game.log(action, clock: timerSeconds, basketValue: basketValue)
        // After a shot — made OR missed — the strip goes back to the game's
        // standard value (14 Dec 2026, Luther: "after a 3pt miss, the points
        // type should go back to standard").
        switch action.kind {
        case .points, .miss: basketValue = game.basketValue
        default: break
        }
        onSave()
    }

    private func undoLast() {
        guard game.events?.last != nil else { return }
        court.closeRebound()
        var g = game
        g.undoLastAction()
        game = g
        undoTick += 1
        onSave()
    }

    // Teams currently on court for scoring
    private var activeTeamsForScoring: [GameTeam] {
        // CONTINUOUS: only the two teams of this possession are scored; the
        // third waits at the other basket (shown on the possession bar).
        if game.gameType == .continuousFullCourt, game.continuousOrder.count == 3 {
            return game.continuousMatchup
        }
        return game.activeTeams.isEmpty ? game.teams : game.activeTeams
    }
    
    private var teamTabs: some View {
        HStack(spacing: 8) {
            ForEach(Array(activeTeamsForScoring.enumerated()), id: \.element.id) { index, team in
                teamTabButton(team: team, index: index)
            }
        }
        .padding(16)
        .sensoryFeedback(.selection, trigger: selectedTeamIndex)
    }

    @ViewBuilder
    private func teamTabButton(team: GameTeam, index: Int) -> some View {
        let isSelected = selectedTeamIndex == index
        let label = HStack(spacing: 6) {
            TeamMark(team: team, size: 22)
            Text(GameTeam.localizedColorName(team.name))
                .font(.footnote.weight(.semibold))
        }
        let action: () -> Void = {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                selectedTeamIndex = index
            }
        }

        if isSelected {
            Button(action: action) { label }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .tint(Color(hex: team.colorHex))
        } else {
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .tint(Color(hex: team.colorHex))
        }
    }
    
    // MARK: - iPad Side-by-Side Teams View
    private var sideBySideTeamsView: some View {
        HStack(spacing: 12) {
            // Only show active teams for scoring
            ForEach(Array(activeTeamsForScoring.enumerated()), id: \.element.id) { index, team in
                teamColumn(team: team, teamIndex: index)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
    
    private func teamColumn(team: GameTeam, teamIndex: Int) -> some View {
        let teamColor = Color(hex: team.colorHex)
        let isWhiteTeam = team.colorHex == "#F5F5F5"
        let isYellowTeam = team.colorHex == "#FFD700"
        // Use darker color for light teams (yellow, white) for better readability
        let displayColor = (isWhiteTeam || isYellowTeam) ? Color.black : teamColor
        
        return VStack(spacing: 0) {
            // Team header with score
            HStack(spacing: 8) {
                Circle().fill(teamColor).frame(width: 20, height: 20)
                    .overlay(Text(String(team.name.prefix(1))).font(.system(size: 9, weight: .bold)).foregroundColor(isWhiteTeam || isYellowTeam ? .black : .white))
                Text(GameTeam.localizedColorName(team.name))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(game.score(for: team.id))")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(displayColor)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(teamColor.opacity(0.15))
            .cornerRadius(12, corners: [.topLeft, .topRight])
            
            // Players list
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 6) {
                    ForEach(team.playerIds, id: \.self) { playerId in
                        if let student = students.first(where: { $0.id == playerId }) {
                            compactPlayerRow(student: student, team: team)
                        }
                    }
                }
                .padding(8)
            }
            .background(Color.filmCard)
            .cornerRadius(12, corners: [.bottomLeft, .bottomRight])
        }
        .background(Color.filmCard)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
    }
    
    private func compactPlayerRow(student: Student, team: GameTeam) -> some View {
        let stats = game.stats(for: student.id)
        let teamColor = Color(hex: team.colorHex)
        let isWhiteTeam = team.colorHex == "#F5F5F5"
        let isYellowTeam = team.colorHex == "#FFD700"
        // Use darker color for light teams for better button/text readability
        let buttonColor = (isWhiteTeam || isYellowTeam) ? Color(hex: "#CC9900") : teamColor
        
        return VStack(spacing: 6) {
            // Player info row
            HStack(spacing: 8) {
                StudentAvatarView(student: student, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(student.primaryDisplayName.components(separatedBy: " ").first ?? student.primaryDisplayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text("\(stats?.points ?? 0)").font(.system(size: 11, weight: .bold)).foregroundColor(buttonColor)
                        Text("PTS").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            
            // Compact scoring buttons
            if game.status != .completed {
                let rebLabel = isChinese ? "篮板" : "REB"
                let astLabel = isChinese ? "助攻" : "AST"
                let stlLabel = isChinese ? "抢断" : "STL"
                let blkLabel = isChinese ? "盖帽" : "BLK"
                
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        compactStatButton("+1", color: buttonColor) { game.addStat(.points(1), for: student.id, teamId: team.id); onSave() }
                        compactStatButton("+2", color: buttonColor) { game.addStat(.points(2), for: student.id, teamId: team.id); onSave() }
                        compactStatButton("+3", color: buttonColor) { game.addStat(.points(3), for: student.id, teamId: team.id); onSave() }
                    }
                    HStack(spacing: 4) {
                        compactStatButton(rebLabel, color: .secondary) { game.addStat(.rebound, for: student.id, teamId: team.id); onSave() }
                        compactStatButton(astLabel, color: .secondary) { game.addStat(.assist, for: student.id, teamId: team.id); onSave() }
                        compactStatButton(stlLabel, color: .secondary) { game.addStat(.steal, for: student.id, teamId: team.id); onSave() }
                        compactStatButton(blkLabel, color: .secondary) { game.addStat(.block, for: student.id, teamId: team.id); onSave() }
                    }
                }
            }
        }
        .padding(8)
        .filmGlass(.regular, in: .rect(cornerRadius: 8))
    }

    private func compactStatButton(_ label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption2.bold())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 6))
        .controlSize(.small)
        .tint(color)
    }
    
    // MARK: - Continuous (16 Dec 2026)

    /// CONTINUOUS: who attacks, who defends this basket, who waits at the
    /// other — and one tap when the possession ends (a basket, or the
    /// defense wins the ball): the defenders attack the other way, the team
    /// waiting there defends, the old attackers stay at this basket.
    @ViewBuilder
    private var continuousBar: some View {
        let order = game.continuousOrder
        if game.gameType == .continuousFullCourt, order.count == 3 {
            let attack = order[0], defend = order[1], wait = order[2]
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    possessionTeam(attack, caption: isChinese ? "进攻" : "ATTACK")
                    Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    possessionTeam(defend, caption: isChinese ? "防守" : "DEFEND")
                    Rectangle().fill(Color.secondary.opacity(0.3)).frame(width: 1, height: 30).padding(.horizontal, 4)
                    possessionTeam(wait, caption: isChinese ? "另一端等候" : "WAITING", score: true)
                }
                Spacer(minLength: 4)
                if game.status != .completed {
                    Button(action: previousPossession) {
                        Image(systemName: "arrow.uturn.backward").font(.subheadline.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.circle)
                    .accessibilityLabel(isChinese ? "退回上一回合" : "Back one possession")
                    .accessibilityIdentifier("live.continuous.previous")
                    Button(action: nextPossession) {
                        VStack(spacing: 1) {
                            Label(isChinese ? "换攻" : "Possession over", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline.weight(.bold))
                            Text(isChinese
                                 ? "\(GameTeam.localizedColorName(defend.name))进攻\(GameTeam.localizedColorName(wait.name))"
                                 : "\(GameTeam.localizedColorName(defend.name)) attack \(GameTeam.localizedColorName(wait.name))")
                                .font(.caption2).opacity(0.85).lineLimit(1)
                        }
                        .fixedSize()
                        .padding(.horizontal, 14).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut("n", modifiers: [])
                    .accessibilityIdentifier("live.continuous.next")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.filmCard)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("live.continuous")
        }
    }

    private func previousPossession() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            game.previousContinuousPossession()
            selectedTeamIndex = 0
        }
        onSave()
    }

    private func nextPossession() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            game.nextContinuousPossession()
            selectedTeamIndex = 0
        }
        court.closeRebound()
        HapticFeedback.impact(.medium)
        onSave()
    }

    private func possessionTeam(_ team: GameTeam, caption: String, score: Bool = false) -> some View {
        HStack(spacing: 6) {
            TeamMark(team: team, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(caption).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 4) {
                    Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if score {
                        Text("\(game.score(for: team.id))").font(.subheadline.weight(.heavy)).monospacedDigit()
                            .foregroundStyle(team.displayColor(for: colorScheme))
                    }
                }
            }
        }
        .minimumScaleFactor(0.7)
    }

    // MARK: - Battle Royal (16 Dec 2026)

    /// BATTLE ROYAL: everyone for themselves. The players stay in roster
    /// order (a card never moves under the finger; the rank is a badge), each
    /// a card: TAP the card = a basket at the strip's value, REB · STL · BLK
    /// under it. Every stat goes through the game's history, so Undo and the
    /// game history work as in a team game.
    private var battleRoyalBoard: some View {
        let ranks = battleRoyalRanks
        let columns = [GridItem(.adaptive(minimum: isIPad ? 300 : 170), spacing: 10)]
        return VStack(spacing: 10) {
            if game.status != .completed { basketValueStrip }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(game.playerStats, id: \.playerId) { stats in
                        if let student = students.first(where: { $0.id == stats.playerId }) {
                            battleRoyalCard(student: student, stats: stats, rank: ranks[stats.playerId])
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .allowsHitTesting(game.status != .completed)
            lastActionBar
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    /// Rank by points (ties share a place); nobody ranks before a point.
    private var battleRoyalRanks: [UUID: Int] {
        let sorted = game.playerStats.filter { $0.points > 0 }.sorted { $0.points > $1.points }
        var out: [UUID: Int] = [:]
        for (i, s) in sorted.enumerated() {
            out[s.playerId] = i > 0 && sorted[i - 1].points == s.points ? out[sorted[i - 1].playerId] : i + 1
        }
        return out
    }

    private func battleRoyalCard(student: Student, stats: SessionPlayerStats, rank: Int?) -> some View {
        let leader = rank == 1
        let tick = (game.events ?? []).filter { $0.playerId == student.id }.count
        return VStack(spacing: 10) {
            Button {
                log(GameStatAction(playerId: student.id, teamId: student.id, kind: .points(basketValue)))
                HapticFeedback.impact(.heavy)
            } label: {
                HStack(spacing: 10) {
                    StudentAvatarView(student: student, size: isIPad ? 54 : 42)
                        .overlay(alignment: .topLeading) {
                            if let rank {
                                Text(leader ? "👑" : "\(rank)")
                                    .font(.system(size: leader ? 14 : 11, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(leader ? Color.orange : Color.secondary))
                                    .offset(x: -4, y: -4)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(student.primaryDisplayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if let second = student.secondaryNameLine {
                            Text(second).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Text(battleRoyalLine(stats)).font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text("\(stats.points)")
                        .font(.system(size: isIPad ? 40 : 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(leader ? Color.orange : Color.accentColor)
                        .contentTransition(.numericText(value: Double(stats.points)))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(student.primaryDisplayName), \(stats.points) \(isChinese ? "分" : "points")")
            .accessibilityHint(isChinese ? "点按记一个进球" : "Tap for a basket")
            .accessibilityIdentifier("live.royal.player")
            HStack(spacing: 6) {
                royalStatButton(isChinese ? "篮板" : "REB", color: .purple) {
                    log(GameStatAction(playerId: student.id, teamId: student.id, kind: .rebound))
                }
                royalStatButton(isChinese ? "抢断" : "STL", color: .orange) {
                    log(GameStatAction(playerId: student.id, teamId: student.id, kind: .steal))
                }
                royalStatButton(isChinese ? "盖帽" : "BLK", color: .teal) {
                    log(GameStatAction(playerId: student.id, teamId: student.id, kind: .block))
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(leader ? Color.orange.opacity(0.7) : Color.primary.opacity(0.08),
                                                           lineWidth: leader ? 2 : 1))
        .hitGlow(trigger: tick, color: leader ? .orange : .accentColor, cornerRadius: 14)
    }

    private func battleRoyalLine(_ s: SessionPlayerStats) -> String {
        isChinese ? "\(s.rebounds) 篮板 · \(s.steals) 抢断 · \(s.blocks) 盖帽"
                  : "\(s.rebounds) REB · \(s.steals) STL · \(s.blocks) BLK"
    }

    private func royalStatButton(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            action()
            HapticFeedback.impact(.medium)
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    private var playersList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                // Use activeTeamsForScoring to match teamTabs indexing
                if selectedTeamIndex < activeTeamsForScoring.count {
                    let team = activeTeamsForScoring[selectedTeamIndex]
                    ForEach(team.playerIds, id: \.self) { playerId in
                        if let student = students.first(where: { $0.id == playerId }) { playerScoringRow(student: student, team: team) }
                    }
                }
            }.padding(16)
        }
    }
    
    private func playerScoringRow(student: Student, team: GameTeam) -> some View {
        let stats = game.stats(for: student.id)
        let teamColor = Color(hex: team.colorHex)
        let isWhiteTeam = team.colorHex == "#F5F5F5"
        let buttonColor = isWhiteTeam ? Color.gray : teamColor
        
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                StudentAvatarView(student: student, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    // Show both English and Chinese names
                    HStack(spacing: 6) {
                        Text(student.primaryDisplayName).font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
                        if let chineseName = student.secondaryNameLine {
                            Text(chineseName).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    // Show all stats in a compact row
                    HStack(spacing: 8) {
                        statLabel("PTS", value: stats?.points ?? 0)
                        statLabel("REB", value: stats?.rebounds ?? 0)
                        statLabel("AST", value: stats?.assists ?? 0)
                        statLabel("STL", value: stats?.steals ?? 0)
                        statLabel("BLK", value: stats?.blocks ?? 0)
                    }
                }
                Spacer()
            }
            
            if game.status != .completed {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        undoableStatButton("+1", color: buttonColor, add: { game.addStat(.points(1), for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.points(1), for: student.id, teamId: team.id); onSave() })
                        undoableStatButton("+2", color: buttonColor, add: { game.addStat(.points(2), for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.points(2), for: student.id, teamId: team.id); onSave() })
                        undoableStatButton("+3", color: buttonColor, add: { game.addStat(.points(3), for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.points(3), for: student.id, teamId: team.id); onSave() })
                    }
                    HStack(spacing: 6) {
                        undoableStatButton("REB", color: .secondary, add: { game.addStat(.rebound, for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.rebound, for: student.id, teamId: team.id); onSave() })
                        undoableStatButton("AST", color: .secondary, add: { game.addStat(.assist, for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.assist, for: student.id, teamId: team.id); onSave() })
                        undoableStatButton("STL", color: .secondary, add: { game.addStat(.steal, for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.steal, for: student.id, teamId: team.id); onSave() })
                        undoableStatButton("BLK", color: .secondary, add: { game.addStat(.block, for: student.id, teamId: team.id); onSave() }, remove: { game.removeStat(.block, for: student.id, teamId: team.id); onSave() })
                    }
                }
            }
        }
        .padding(12)
        .filmGlass(.regular, in: .rect(cornerRadius: 12))
    }

    private func statLabel(_ label: String, value: Int) -> some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let localizedLabel: String = {
            switch label {
            case "PTS": return isChinese ? "分" : "PTS"
            case "REB": return isChinese ? "板" : "REB"
            case "AST": return isChinese ? "助" : "AST"
            case "STL": return isChinese ? "断" : "STL"
            case "BLK": return isChinese ? "帽" : "BLK"
            default: return label
            }
        }()
        return HStack(spacing: 2) { Text("\(value)").font(.system(size: 13, weight: .bold)).foregroundStyle(.primary); Text(localizedLabel).font(.system(size: 10)).foregroundStyle(.secondary) }
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("stat.\(label)")
            .accessibilityValue("\(value)")
    }
    private func statButton(_ label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.caption.bold())
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 8))
        .controlSize(.small)
        .tint(color)
    }

    /// Stat button with long-press to undo/remove
    private func undoableStatButton(_ label: String, color: Color, add: @escaping () -> Void, remove: @escaping () -> Void) -> some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let localizedLabel: String = {
            switch label {
            case "REB": return isChinese ? "篮板" : "REB"
            case "AST": return isChinese ? "助攻" : "AST"
            case "STL": return isChinese ? "抢断" : "STL"
            case "BLK": return isChinese ? "盖帽" : "BLK"
            default: return label
            }
        }()
        // One touch, one action: StatPressButton (tap adds, hold removes).
        // The Button + simultaneous long press here re-added on release.
        return StatPressButton(label: localizedLabel, color: color, add: add, remove: remove)
    }
    /// Write the counted court time into the game.
    private func flushCourtSeconds() {
        // The clock goes with it: a paused game reopens where it stood.
        if game.startedAt != nil, game.clockSeconds != timerSeconds { game.clockSeconds = timerSeconds }
        guard !pendingCourtSeconds.isEmpty else { return }
        let seconds = pendingCourtSeconds
        pendingCourtSeconds = [:]
        game.addCourtSeconds(seconds)
    }

    /// A score typed in for a team (the opponent's, often after the game):
    /// written as it is, not credited to the floor's plus-minus, no quarter
    /// announced. A finished game's result follows the new score.
    private func typeScore(_ team: UUID, _ value: Int) {
        guard game.score(for: team) != value else { return }
        court.closeRebound()
        scoresResetting = true
        game.typeScore(team, value)
        onSave()
    }

    /// QUARTERS BY POINTS: a team reaching the next milestone ends the
    /// quarter ("Q1 to Red Dragons · 30"); the winning total ends the game
    /// (the clock stops; End Game stays the coach's).
    private func announceQuarter(old: [UUID: Int], new: [UUID: Int]) {
        guard let p = periods, p.mode == .points else { return }
        let ids = activeTeamsForScoring.map(\.id)
        let before = ids.map { old[$0] ?? 0 }.max() ?? 0
        let after = ids.map { new[$0] ?? 0 }.max() ?? 0
        guard after > before, after / p.points > before / p.points, before < p.target else { return }
        let leader = activeTeamsForScoring.max { (new[$0.id] ?? 0) < (new[$1.id] ?? 0) }
        let name = leader.map { GameTeam.localizedColorName($0.name) } ?? ""
        if after >= p.target {
            noteQuarterEnd(p.count, scores: new)
            if isTimerRunning { toggleTimer() }
            fireExpirationAlarm()
            court.say(isChinese ? "\(name) 先到 \(p.target) 分 · 比赛结束" : "\(name) reach \(p.target) first · game over")
        } else {
            let ended = min(p.count, after / p.points)
            noteQuarterEnd(ended, scores: new)
            // The quarter is over: the clock stops, as at a buzzer (14 Dec
            // 2026 — the quarter changed with nothing on screen saying so).
            if isTimerRunning { toggleTimer() }
            CourtHaptics.play(.heavy)
            AudioServicesPlayAlertSound(SystemSoundID(1005))
            court.say(isChinese ? "第\(ended)节结束 · \(name) 先到 \(ended * p.points) 分 · 点时钟开始第\(ended + 1)节"
                                : "End of Q\(ended) · \(name) reached \(ended * p.points) · tap the clock for Q\(ended + 1)")
        }
    }

    /// End the quarter being played now (by time): the clock goes to its
    /// end and stops, as the buzzer does.
    private func endQuarterNow() {
        guard let p = periods, p.mode == .time, timerSeconds < totalSeconds else { return }
        let ended = quarter
        let boundary = ended * p.quarterSeconds
        // The time skipped was not played: nobody is credited court time for it.
        isTimerRunning = false
        timerSeconds = boundary
        noteQuarterEnd(ended, scores: game.teamScores)
        flushCourtSeconds()
        if game.status == .inProgress { game.status = .paused }
        onSave()
        if ended < p.count {
            court.say(isChinese ? "第\(ended)节结束 · 点时钟开始第\(ended + 1)节"
                                : "End of Q\(ended) · tap the clock for Q\(ended + 1)")
        } else if !hasFiredAlarm {
            fireExpirationAlarm()
            hasFiredAlarm = true
        }
    }

    /// Each team's score when a quarter ends — how a team without players
    /// (the score pad) splits by quarter. Kept once a quarter.
    private func noteQuarterEnd(_ quarter: Int, scores: [UUID: Int]) {
        game.noteQuarterEnd(quarter, scores: scores)
    }

    private func toggleTimer() {
        if isTimerRunning { flushCourtSeconds() }
        isTimerRunning.toggle()
        clockMark = isTimerRunning ? Date() : nil
        if isTimerRunning {
            if game.status == .ready {
                game.status = .inProgress
                game.startedAt = Date()
                hasFiredAlarm = false
            } else {
                game.status = .inProgress
            }
        } else {
            game.status = .paused
        }
        onSave()
    }
    private func resetTimer() {
        // A restarted game starts its court time and plus-minus again.
        pendingCourtSeconds = [:]
        game.secondsOnCourt = nil
        game.plusMinus = nil
        game.clockSeconds = nil
        game.quarterEnds = nil
        timerSeconds = 0
        isTimerRunning = false
        game.status = .ready
        game.startedAt = nil
        hasFiredAlarm = false
        onSave()
    }

    /// RESET GAME (6 Dec 2026, Luther): back to before the first point —
    /// scores, stat lines, the basket and steal logs, the history, court
    /// time, plus-minus and the clock. Teams, lineups and settings stay. A
    /// game already finished gives back the win and losses it recorded.
    private func resetGame() {
        isTimerRunning = false
        court.closeRebound()
        pendingCourtSeconds = [:]
        var g = game
        scoresResetting = g.teamScores.values.contains { $0 != 0 }
        g.resetToStart()
        game = g
        timerSeconds = 0
        hasFiredAlarm = false
        basketValue = game.basketValue
        undoTick += 1
        onSave()
    }

    /// Hero play/pause control — sized so it's tappable across the gym
    /// from a bench. 56pt circle, large SF symbol, prominent fill.
    @ViewBuilder
    private var bigPlayPauseButton: some View {
        Button(action: toggleTimer) {
            Image(systemName: isTimerRunning ? "pause.fill" : "play.fill")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(
                    Circle().fill(isTimerRunning ? Color.orange : Color.green)
                )
                .shadow(color: (isTimerRunning ? Color.orange : Color.green).opacity(0.35),
                        radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .medium), trigger: isTimerRunning)
        .accessibilityLabel(isTimerRunning ? "Pause timer" : "Start timer")
    }

    /// Time-up alarm. Three short haptics + system sound bursts so the
    /// coach hears it across the gym even with the phone in a bag.
    /// Doesn't end the game — that stays on the coach's End Game tap.
    private func fireExpirationAlarm() {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        // Sound 1005 = "Tweet" / short notification chime, audible without
        // disturbing nearby gyms. AudioServicesPlayAlertSound also vibrates
        // by default on devices that support it, but the haptic generator
        // adds a sharper kick on newer iPhones.
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.6) {
                AudioServicesPlayAlertSound(SystemSoundID(1005))
                generator.notificationOccurred(.warning)
            }
        }
        #endif
    }
    
    private func endRound() {
        isTimerRunning = false
        flushCourtSeconds()
        
        // Determine winner of this round (use score(for:) which returns 0 if not set)
        let activeScores = game.activeTeamIds.map { teamId -> (UUID, Int) in
            (teamId, game.score(for: teamId))
        }
        
        // Find winner (highest score, or first team if tied)
        if let winner = activeScores.max(by: { $0.1 < $1.1 }) {
            // Rotate teams for next round (winner stays on)
            if game.gameType == .twoTeam && game.teams.count > 2 {
                // Save completed round as a separate game before resetting
                let completedRound = SessionGame(
                    id: UUID(),
                    sessionId: game.sessionId,
                    gameNumber: allGamesInSession.count + 1,
                    gameType: game.gameType,
                    teams: game.teams,
                    activeTeamIds: game.activeTeamIds,
                    teamScores: game.teamScores,
                    playerStats: game.playerStats,
                    durationMinutes: game.durationMinutes,
                    basketValue: game.basketValue,
                    roundNumber: game.roundNumber,
                    status: .completed,
                    startedAt: game.startedAt,
                    endedAt: Date(),
                    winningTeamId: winner.0
                )
                var round = completedRound
                round.secondsOnCourt = game.secondsOnCourt
                round.plusMinus = game.plusMinus
                round.stealLog = game.stealLog
                round.events = game.events
                onSaveCompletedRound?(round)
                game.secondsOnCourt = nil
                game.plusMinus = nil
                game.stealLog = nil
                game.events = nil
                scoresResetting = game.activeTeamIds.contains { game.score(for: $0) != 0 }
                
                // Rotate teams
                game.rotateTeamsForWinner(winnerId: winner.0)
                
                // Reset scores and player stats for new round
                for teamId in game.activeTeamIds {
                    game.teamScores[teamId] = 0
                }
                game.playerStats.removeAll()  // Clear all player stats for fresh round
                
                timerSeconds = 0
                game.clockSeconds = nil
                game.quarterEnds = nil
                game.status = .ready
                game.startedAt = nil
                hasFiredAlarm = false
            }
        }
        onSave()
    }
    
    // MARK: - Next game

    private var teamsOnCourtCount: Int { max(2, game.gameType.requiredTeams) }

    private func nextGameTapped() {
        if game.teams.count <= teamsOnCourtCount {
            startNextGame(onCourt: game.teams.map(\.id))
            return
        }
        // Winner stays on, the next waiting team comes in — preselected,
        // the coach changes it if he wants.
        nextPick = NextPick(teams: Set(game.suggestedNextTeams()))
    }

    /// Finish this game (winner, record) and open a fresh one with the same
    /// teams and lineups, `onCourt` playing.
    private func startNextGame(onCourt: [UUID]) {
        isTimerRunning = false
        flushCourtSeconds()
        if game.status != .completed {
            game.finishForNextGame()
            onSave()
        }
        let next = game.nextGame(number: allGamesInSession.count + 1, onCourt: onCourt)
        HapticFeedback.impact(.medium)
        onNextGame?(next)
    }

    private func endGame() {
        flushCourtSeconds()
        isTimerRunning = false
        game.endGame()
        
        onSave()
        
        // Show recap if there are stats
        if !game.playerStats.isEmpty {
            showingRecap = true
        }
    }
}

/// "Who plays next?" — pick the teams for the next game (Next Game with
/// more teams than fit on the court).
struct NextTeamsChooser: View {
    let game: SessionGame
    let required: Int
    let gameNumber: Int
    let onStart: (Set<UUID>) -> Void
    @State private var picked: Set<UUID>
    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese

    init(game: SessionGame, required: Int, initial: Set<UUID>, gameNumber: Int, onStart: @escaping (Set<UUID>) -> Void) {
        self.game = game; self.required = required; self.gameNumber = gameNumber; self.onStart = onStart
        _picked = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isChinese ? "下一场谁上？" : "Who plays next?")
                .font(.headline)
                .padding(.horizontal, 16).padding(.top, 20)
            Text(isChinese ? "选 \(required) 队 · 这一场会结束并保存" : "Pick \(required) · this game ends and is saved")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 16).padding(.bottom, 8)
            ForEach(game.teams) { team in
                let on = picked.contains(team.id)
                Button {
                    if on { picked.remove(team.id) }
                    else if picked.count < required { picked.insert(team.id) }
                } label: {
                    HStack(spacing: 10) {
                        TeamMark(team: team, size: 30)

                        Text(GameTeam.localizedColorName(team.name)).foregroundStyle(.primary)
                        if game.activeTeamIds.contains(team.id) {
                            Text("\(game.score(for: team.id))")
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(.secondary)
                        } else {
                            Text(isChinese ? "候场" : "waiting").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("live.next.team")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Button {
                onStart(picked)
            } label: {
                Text(isChinese ? "开始第 \(gameNumber) 场" : "Start Game \(gameNumber)")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(picked.count != required)
            .padding(16)
            .accessibilityIdentifier("live.next.start")
        }
        .frame(maxWidth: 520)
    }
}

