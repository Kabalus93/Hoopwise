import SwiftUI
import Combine
import os
import UIKit
import AudioToolbox

// The session page's GAMES tab. Moved out of FlightySessionPageView.swift
// (25 Nov 2026, clean-up: that file held the whole session page, 7,900 lines).
// Behaviour unchanged.

struct SessionGamesTabView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Binding var session: SessionEvent
    let enrolledStudents: [Student]
    let programColor: Color
    let onSave: () -> Void
    /// Organization coaches playing in this scrimmage / game prep: on game
    /// teams like anyone, left out of every stat and insight.
    var guestPlayers: [Student] = []
    /// Set by the Media tab's "Score with This Device": open the game's
    /// setup as this tab appears (then it is cleared).
    var openSetup: Binding<Bool> = .constant(false)
    /// The athlete a leaderboard row or an analytics finding opened (the
    /// session page hosts its own peep on the Attend tab only).
    @State private var peepStudent: Student?
    private var onOpenStudent: (Student) -> Void { { peepStudent = $0 } }

    /// Everyone who can be put on a team or scored.
    private var players: [Student] { enrolledStudents + guestPlayers }
    
    @State private var showingCreateGame = false
    @State private var selectedGame: SessionGame?
    /// Start on the setup page (19 Dec 2026): the game it made, opened on its
    /// live screen once the page has gone.
    @State private var startedGame: SessionGame?
    /// The live game's writes, batched (6 Dec 2026, Luther: the scoring
    /// "felt a bit unresponsive"): each stat used to save the session —
    /// a revision, a store save and a reload of every cache — before the
    /// tap's animation could draw. The screen updates at once; the store is
    /// written 0.6 s after the last stat, and at once when the game closes,
    /// the next game starts or the app leaves the front.
    let gameWrites: LiveGameWrites
    @State private var deleteAfterClose: SessionGame?
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedRecapGame: SessionGame?
    /// The stats sheet: which games it opens on (empty = every game played).
    @State private var statsExport: StatsExport?
    private struct StatsExport: Identifiable { let id = UUID(); var games: Set<UUID> }

    /// Every played game of this session's program so far (just this
    /// session's when it has no program) — GameStatsReport.
    private var statsSessions: [SessionEvent] {
        let all = session.programId.map { pid in
            dataManager.sessionEvents.filter { $0.programId == pid && $0.id != session.id } + [session]
        } ?? [session]
        // Coaches who played are not athletes: their lines leave the stats.
        let coachIds = Set(dataManager.staffCoaches.map(\.id))
        return all.map { GameStatsReport.withoutPlayers(coachIds, in: $0) }
    }


    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    @State private var gameToDelete: SessionGame?
    
    var body: some View {
        ScrollView(showsIndicators: false) {
            // The record of games and, beside it on iPad / Mac (under it on
            // the phone), the dashboard of how they were played (14 Nov 2026).
            // By the tab's OWN width: in the Mac's class workspace the tab
            // shares the window with the roster and the sidebar, and at
            // ~400 pt the dashboard's tiles broke their words letter by letter.
            // THE PAGE (29 Nov 2026, Luther: "keep the game records and under
            // set a leaderboard … the rest of the data is analytics that
            // should go at the bottom of the page in one well designed window
            // that is giving smart context"): the game records, the
            // leaderboard, then ONE analytics window. The same order on
            // every width; a wide page only gives each more room.
            VStack(alignment: .leading, spacing: 24) {
                    gamesColumn
                    leaderboard
                analyticsWindow
                    .padding(.horizontal, 16)
                Spacer(minLength: 76)
            }
            .frame(maxWidth: horizontalSizeClass == .regular ? 1100 : .infinity)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
        .alert(LocalizationManager.shared.currentLanguage == .chinese ? "删除比赛" : "Delete Game", isPresented: Binding(
            get: { gameToDelete != nil },
            set: { if !$0 { gameToDelete = nil } }
        )) {
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "取消" : "Cancel", role: .cancel) {
                gameToDelete = nil
            }
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "删除" : "Delete", role: .destructive) {
                if let game = gameToDelete {
                    deleteGame(game)
                }
            }
        } message: {
            Text(LocalizationManager.shared.currentLanguage == .chinese ? "确定要删除这场比赛吗？" : "Are you sure you want to delete this game?")
        }
        .onAppear { openSetupIfAsked() }
        .onChange(of: openSetup.wrappedValue) { _, _ in openSetupIfAsked() }
        .fullScreenCover(isPresented: $showingCreateGame, onDismiss: {
            // Start: straight to the live screen, and the linked cameras roll
            // (whatever the recording scope — it still decides when they stop).
            guard let started = startedGame else { return }
            startedGame = nil
            selectedGame = session.games.first { $0.id == started.id } ?? started
            GameCameraController.shared.gameStarted(session.id)
        }) {
            CreateGameSheet(session: $session, enrolledStudents: players, programColor: programColor, onSave: onSave,
                            onStart: { startedGame = $0 })
        }
        .fullScreenCover(item: $selectedGame, onDismiss: {
            gameWrites.flush()
            // Deleted from its own ⋯ menu: removed once the screen has gone,
            // so nothing under the closing cover reads a game that is gone.
            if let gone = deleteAfterClose {
                deleteAfterClose = nil
                deleteGame(gone)
            }
        }) { game in
            if let index = session.games.firstIndex(where: { $0.id == game.id }) {
                LiveGameScoringView(
                    // Custom binding: local mutation for UI, then a
                    // field-level write that updates ONLY this one game's
                    // entry — siblings (other games, photo, attendance)
                    // stay intact even if our local snapshot is stale.
                    game: Binding(
                        get: { session.games.first { $0.id == game.id } ?? game },
                        set: { updated in
                            guard let current = session.games.firstIndex(where: { $0.id == game.id }) else { return }
                            session.games[current] = updated
                            gameWrites.schedule(updated, sessionId: session.id, dataManager: dataManager)
                        }
                    ),
                    students: players,
                    allGamesInSession: session.games,
                    // The Save button on the scoring screen used to do a
                    // whole-session overwrite. The binding above already
                    // persists per change, so this is a no-op stub —
                    // safer than a stale full-session write.
                    onSave: {},
                    onSaveCompletedRound: { completedRound in
                        gameWrites.flush()
                        session.games.append(completedRound)
                        dataManager.appendSessionGame(toSessionId: session.id, game: completedRound)
                    },
                    onNextGame: { next in
                        gameWrites.flush()
                        session.games.append(next)
                        dataManager.appendSessionGame(toSessionId: session.id, game: next)
                        selectedGame = next
                    },
                    onDeleteGame: {
                        guard let gone = session.games.first(where: { $0.id == game.id }) else { return }
                        gameWrites.discard(gone.id)
                        deleteAfterClose = gone
                        selectedGame = nil
                    },
                    plannedSubs: isTeamGame ? (session.curriculum.gamePlan ?? GamePlan())
                        .validSubs(roster: AttendanceMath.expectedIds(of: session, programs: dataManager.programs)) : [],
                    period: index + 1
                )
            }
        }
        .quickPeep(item: $peepStudent) { student in
            StudentQuickPeepView(student: student, sessionId: session.id)
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { gameWrites.flush() } }
        .onDisappear { gameWrites.flush() }
        // The game camera follows the live screen: rolling while a game is
        // on screen, stopping 20 s after the last one closes (17 Dec 2026).
        .onChange(of: selectedGame?.id) { old, new in
            if old == nil, new != nil {
                GameCameraController.shared.liveGameOpened(session.id)
            } else if new == nil {
                let underWay = session.games.contains { $0.status == .inProgress || $0.status == .paused }
                GameCameraController.shared.liveGameClosed(session.id, underWay: underWay)
            }
        }
        .fullScreenCover(item: $selectedRecapGame) { game in
            GameRecapView(game: game, students: players, allGamesInSession: session.games)
        }
        .sheet(item: $statsExport) { export in
            GameStatsShareSheet(games: session.games, selected: export.games, people: players)
        }

    }
    
    @ViewBuilder private var leaderboard: some View {
        // Not while a game is open over this tab (audit, per-draw recomputes):
        // every stat tap changes session.games, and the table re-read the
        // class's whole game history under the live screen. It is worked out
        // once the game closes.
        if selectedGame == nil, statsSessions.contains(where: { $0.games.contains(where: GameStatsReport.played) }) {
            GameLeaderboardView(session: session, programSessions: statsSessions,
                                students: dataManager.students,
                                excluding: Set(dataManager.staffCoaches.map(\.id)),
                                onOpen: onOpenStudent)
                .padding(.horizontal, 16)
        }
    }

    /// The games as the recap's scoreboard tiles (8 Dec 2026): two across
    /// when there is room, one on a phone.
    private var gamesColumn: some View {
        VStack(spacing: 0) {
            gamesHeader
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            // The game camera filming this session (17 Dec 2026); its films
            // are on the Media tab (18 Dec 2026).
            VStack(spacing: 8) {
                GameCameraBar(sessionId: session.id)
                SessionFilmActions(session: session)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            // No "Why play games?" tip card on an empty tab (19 Dec 2026,
            // Luther: "Remove").
            if !session.games.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 12)], spacing: 12) {
                    ForEach(session.games, id: \.id) { game in
                        GameTile(game: game, students: players,
                                 onOpen: { openGame(game) },
                                 onExport: { statsExport = StatsExport(games: [game.id]) },
                                 onDelete: { gameToDelete = game })
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    /// ONE window at the foot of the tab — THIS SESSION ONLY (5 Dec 2026,
    /// Luther: class-wide findings do not belong on one session's page):
    /// each player's numbers against their own usual, who was present and
    /// never played, and a link to the class's insights (the class page).
    @ViewBuilder
    private var analyticsWindow: some View {
        if selectedGame == nil, session.games.contains(where: GameStatsReport.played) {
            let program = dataManager.programs.first { $0.id == session.programId }
            SessionGamesSummaryView(session: session, allSessions: dataManager.sessionEvents,
                                    students: dataManager.students,
                                    excluding: Set(dataManager.staffCoaches.map(\.id)),
                                    program: program.flatMap { SessionPrivacy.isPrivate($0) ? nil : $0 },
                                    onOpen: onOpenStudent)
        }
    }

    private var gamesHeader: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let played = session.games.filter { $0.status == .completed }.count
        return HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                GamesUI.title(isTeamGame && !gameDayInQuarters ? (isChinese ? "比赛 · 各节" : "THE GAME · PERIODS")
                               : isTeamGame ? (isChinese ? "比赛" : "THE GAME") : (isChinese ? "比赛" : "GAMES"))
                Text(isChinese ? "\(session.games.count) 场 · 已结束 \(played)" : "\(session.games.count) game\(session.games.count == 1 ? "" : "s") · \(played) final")
                    .font(.subheadline.weight(.regular) as Font)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: Double(session.games.count)))
            }
            Spacer()
            if session.games.contains(where: GameStatsReport.played) {
                // Every game of the session on one page, for the group chat.
                Button { statsExport = StatsExport(games: []) } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 38, height: 36)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChinese ? "导出技术统计单" : "Export stats sheet")
                .accessibilityIdentifier("games.export")
            }
            if isTeamGame {
                // A team's game opens the SETUP PAGE too (14 Dec 2026, Luther:
                // "should open the new game setup page where I get to decide
                // against opponent, type of games, starting fives") — the
                // opponent is the first choice there.
                Button {
                    openTeamSetup()
                } label: {
                    newGameLabel(session.games.isEmpty ? (isChinese ? "开始比赛" : "Start the game") : (isChinese ? "新比赛" : "New Game"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("games.new")
                .sensoryFeedback(.selection, trigger: showingCreateGame)
            } else {
                Button {
                    newGameTapped()
                } label: {
                    newGameLabel(isChinese ? "新比赛" : "New Game")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("games.new")
                .sensoryFeedback(.selection, trigger: showingCreateGame)
            }
        }
    }
    
    private func quickStartGameButton(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(color)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.1))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }

    // MARK: A team's game against an opponent (23 Nov 2026 — GamePlan.swift)

    private var isTeamGame: Bool { session.sessionType == .game && session.curriculum.teamId != nil }

    /// The Game Day's plan sets quarters: the game is ONE game of four
    /// quarters (each "period" used to be a game of its own).
    private var gameDayInQuarters: Bool { session.curriculum.gamePlan?.periods != nil }

    private func newGameLabel(_ title: String) -> some View {
        Label(title, systemImage: "plus")
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Color.accentColor, in: Capsule())
    }

    private func openSetupIfAsked() {
        guard openSetup.wrappedValue else { return }
        openSetup.wrappedValue = false
        newGameTapped()
    }

    /// New Game: a team's game starts its next PERIOD against the opponent;
    /// everything else opens the setup page.
    private func newGameTapped() {
        if isTeamGame { openTeamSetup() } else { showingCreateGame = true }
    }

    /// The setup page for a team's game, with the team's coaches in the pool
    /// (13 Dec 2026: a team of coaches played; a game scheduled before
    /// coaches joined the team had none on it).
    private func openTeamSetup() {
        if let team = session.curriculum.teamId.flatMap({ id in dataManager.teams.first { $0.id == id } }) {
            let missing = dataManager.teamCoachIds(team).filter { !session.curriculum.coachIds.contains($0) }
            if !missing.isEmpty {
                session.curriculum.coachIds.append(contentsOf: missing)
                onSave()
            }
        }
        showingCreateGame = true
    }

    private func createStarterGame(type: SessionGameType) {
        if isTeamGame { openTeamSetup(); return }
        let availableStudents = enrolledStudents.filter { session.actualAttendeeIds.contains($0.id) }
        // Coaches on a scrimmage are always in the pool (they take no roll call).
        let playerPool = (availableStudents.isEmpty ? enrolledStudents : availableStudents) + guestPlayers

        guard playerPool.count >= 2 else {
            showingCreateGame = true
            return
        }

        let gameNumber = (session.games.map { $0.gameNumber }.max() ?? 0) + 1
        let teamCount = max(type.requiredTeams, 2)
        var teams: [GameTeam] = []

        if !type.isIndividual {
            for index in 0..<teamCount {
                let preset = GameTeam.presetColors[index]
                teams.append(GameTeam(name: preset.name, colorHex: preset.hex))
            }

            for (index, student) in playerPool.enumerated() {
                teams[index % teamCount].playerIds.append(student.id)
            }
        }

        var newGame = SessionGame(
            sessionId: session.id,
            gameNumber: gameNumber,
            gameType: type,
            teams: teams,
            durationMinutes: 10,
            basketValue: UserDefaults.standard.object(forKey: SessionGame.basketValueDefaultsKey) as? Int ?? 2,
            status: .ready
        )

        if type.isIndividual {
            newGame.playerStats = playerPool.map {
                SessionPlayerStats(playerId: $0.id, gameId: newGame.id, teamId: newGame.id)
            }
        }

        // Optimistic local update for snappy UI, then a field-level write
        // through SwiftDataManager. The field-level helper reads the current
        // SDSessionEvent from the model context and only mutates `games`, so
        // a stale `@State session` on this view (or any sibling view) can
        // no longer wipe sibling fields like `attendancePhotoPath`.
        session.games.append(newGame)
        dataManager.appendSessionGame(toSessionId: session.id, game: newGame)
        selectedGame = newGame
    }

    private func deleteGame(_ game: SessionGame) {
        session.games.removeAll { $0.id == game.id }
        dataManager.deleteSessionGame(inSessionId: session.id, gameId: game.id)
    }

    
    private func openGame(_ game: SessionGame) {
        if game.status == .completed { selectedRecapGame = game } else { selectedGame = game }
    }

}

