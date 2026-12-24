import SwiftUI
import Combine

// THE LIVE GAME WINDOW (SPEC.md §4.4; LEDGER LIV-*). Scoreboard and clock on
// top, the two teams' floors with the stat island between, the benches, a
// footer saying what just happened or what is being typed.
//
// POINTER (the court board's gestures, CourtGesture shared): click a card =
// a miss (Tap = miss) or a basket (Classic); press and hold until the card
// fills = a basket; drag onto a teammate = basket + assist, onto an opponent
// = they stole it; a click while "Rebound?" is open = the rebound; drag an
// island chip onto a player; drag a bench player onto a floor player = sub.
// KEYS (Linear): each floor player has a number (left 1–5, right 6–0); type
// it, then ⏎ basket · M miss · R rebound · S steal · B block · T turnover ·
// F foul · A + a number = basket with that assist. ⌥1–3 = basket value,
// Space = playback in film mode (C for clock), otherwise clock, ⌘Z = undo, Esc cancels.

struct GameWindow: View {
    // Each open board owns a batched writer. Never rebind footage underneath it.
    private static var boards: [UUID: Set<UUID>] = [:]
    @State private var boardID = UUID()
    static func isOpen(_ id: UUID) -> Bool { boards[id]?.isEmpty == false }

    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    let sessionId: UUID
    let gameId: UUID
    /// SCORED FROM FILM (18 Dec 2026): the film plays above the board, and
    /// everything logged lands at the moment on screen.
    var filmId: UUID? = nil

    @State private var live: MacLiveGame?
    @State private var playback = ClipPlayback()
    @State private var retry = 0
    @State private var footage = AngleFootage()
    @State private var selected: UUID?
    @State private var awaitingAssist = false
    @State private var frames: [UUID: CGRect] = [:]
    @State private var drag: (player: UUID, team: UUID, point: CGPoint)?
    @State private var draft = ScoreClipDraft()
    @AppStorage(FilmInput.stepKey) private var scrubStep = 1.0
    @State private var correctingMark: FilmActionMark?
    @State private var choosingNext = false
    @State private var confirmReset = false
    @State private var confirmDelete = false
    @State private var historyShown = false
    @State private var showsRecap: Bool?
    @State private var exporting = false
    @State private var quartersShown = false
    @FocusState private var focused: Bool
    @AppStorage(GameScoringSettings.schemeKey) private var schemeRaw = GameScoringScheme.tapMiss.rawValue

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if let live {
                if live.isFilm && playback.duration <= 0 { filmPane(live) }
                else { board(live) }
            } else {
                ContentUnavailableView(tr("No Game", "没有比赛"), systemImage: "sportscourt",
                                       description: Text(tr("This game was deleted.", "这场比赛已被删除。")))
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .onAppear {
            Self.boards[gameId, default: []].insert(boardID)
            load()
        }
        // A game written a moment ago (set up, then opened on its film) may
        // reach the store's lists a beat after the window opens.
        .task {
            for _ in 0..<20 where live == nil {
                try? await Task.sleep(for: .milliseconds(250))
                load()
            }
        }
        .onDisappear {
            live?.flush()
            playback.stop()
            Self.boards[gameId]?.remove(boardID)
            if Self.boards[gameId]?.isEmpty == true { Self.boards[gameId] = nil }
        }
        .onChange(of: showsRecap) { _, recap in if recap == true { playback.pause() } }
        .onChange(of: playback.time) { _, t in live?.setFilmTime(t) }
        .task(id: "\(filmId?.uuidString ?? "")-\(retry)") {
            guard let filmId, let film = data.studyFilm(filmId), let asset = await footage.load(film) else { return }
            await playback.load(asset)
            playback.pause()
        }
        .onReceive(tick) { _ in live?.tick() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in live?.flush() }
    }

    private func load() {
        guard live == nil,
              let session = data.sessionEvents.first(where: { $0.id == sessionId }),
              let game = session.games.first(where: { $0.id == gameId }) else { return }
        if let filmId, game.film?.filmId != filmId { return }
        let made = MacLiveGame(game: game, sessionId: sessionId, data: data)
        if filmId != nil, game.film?.filmId == filmId { made.startFilm() }
        live = made
        focused = true
    }

    // MARK: Board

    /// The Game Day's planned subs (GamePlan.subs, players still on the roster)
    /// and this game's place among the session's games (its period).
    private var plannedSubs: [PlannedSub] {
        guard let session = data.sessionEvents.first(where: { $0.id == sessionId }), session.sessionType == .game else { return [] }
        return (session.curriculum.gamePlan ?? GamePlan())
            .validSubs(roster: AttendanceMath.expectedIds(of: session, programs: data.programs))
    }
    private var period: Int {
        (data.sessionEvents.first { $0.id == sessionId }?.games.firstIndex { $0.id == gameId } ?? 0) + 1
    }

    private func board(_ live: MacLiveGame) -> some View {
        let recap = live.game.status == .completed && (showsRecap ?? true)
        return VStack(spacing: 0) {
            if recap {
                GameRecapPane(game: live.filmStored ?? live.game)
            } else if live.isFilm {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        filmPane(live, height: geo.size.height)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        Divider()
                        ScrollView {
                            VStack(spacing: 10) {
                                scoringBoard(live)
                                if let filmId, let film = data.studyFilm(filmId) {
                                    if draft.range.isClosed {
                                        ScoreClipEditor(filmId: filmId, playback: playback, game: live.game, draft: $draft)
                                            .padding(.horizontal, 12)
                                    } else if draft.range.isEmpty {
                                        RecentFilmActions(live: live, film: film, playback: playback, draft: $draft)
                                            .padding(.horizontal, 12)
                                    }
                                }
                            }
                            .padding(.bottom, 12)
                            .frame(minHeight: geo.size.height, alignment: .top)
                            .background { emptyCourt(live) }
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: min(660, max(430, geo.size.width * 0.34)))
                    }
                    .background {
                        FilmControls { command, step in
                            performFilmCommand(command, step: step, live: live)
                        }
                    }
                }
            } else {
                scoringBoard(live)
                Spacer(minLength: 0)
            }
            Divider()
            footer(live)
        }
        .background { emptyCourt(live) }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: draft.range.isClosed) { _, _ in focused = true }
        .onKeyPress(phases: [.down, .repeat]) { press in key(press, live) }
        .toolbar { toolbar(live) }
        .navigationTitle(live.game.gameType.isIndividual ? tr("Battle Royal \(live.game.gameNumber)", "混战 \(live.game.gameNumber)")
                                                          : tr("Game \(live.game.gameNumber)", "第 \(live.game.gameNumber) 场"))
        .sheet(isPresented: $choosingNext) { NextTeamsSheet(live: live) { picked in next(live, picked) } }
        .sheet(isPresented: $historyShown) { GameHistoryList(live: live) }
        .sheet(item: $correctingMark) { mark in
            if let stored = live.filmStored, let event = stored.events?.first(where: { $0.basketId == mark.statID }) {
                CorrectFilmAction(live: live, original: event, at: mark.time, stored: stored)
            }
        }
        .sheet(isPresented: $quartersShown) { QuarterStatsSheet(game: live.game, name: live.name) }
        .sheet(isPresented: $exporting) {
            if let session = data.sessionEvents.first(where: { $0.id == sessionId }) {
                StatsSheetExport(session: session, start: [live.game.id])
            }
        }
        .confirmationDialog(tr("Reset this game?", "重置这场比赛？"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(tr("Reset Game", "重置比赛"), role: .destructive) { live.resetGame() }
        } message: {
            Text(tr("Scores, every player's stats, the history and the clock go back to zero. Teams and lineups stay.",
                    "比分、所有球员数据、记录和时钟都会清零。队伍和阵容保留。"))
        }
        .confirmationDialog(tr("Delete this game?", "删除这场比赛？"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete Game", "删除比赛"), role: .destructive) {
                data.deleteSessionGame(inSessionId: sessionId, gameId: gameId)
                self.live = nil
                dismiss()
            }
        } message: {
            Text(tr("The game and all its stats are removed. This can't be undone.", "这场比赛和它的所有数据都会删除，无法恢复。"))
        }
    }

    // Behind the cards so the tap that records a miss cannot cancel it too.
    private func emptyCourt(_ live: MacLiveGame) -> some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture { live.closeRebound() }
    }

    private func scoringBoard(_ live: MacLiveGame) -> some View {
        let teams = live.scoringTeams
        let subs = plannedSubs
        return VStack(spacing: 0) {
            Scoreboard(live: live)
            ContinuousBar(live: live)
            Divider()
            if live.game.gameType.isIndividual {
                BattleRoyalList(live: live)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    if let left = teams.first {
                        TeamPanel(live: live, team: left, keyBase: 1, selected: $selected, frames: $frames,
                                  plannedSubs: subs, period: period,
                                  act: { act($0, on: $1, team: left.id) })
                    }
                    StatIsland(scheme: GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss)
                    if teams.count > 1 {
                        let right = teams[1]
                        TeamPanel(live: live, team: right, keyBase: 6, selected: $selected, frames: $frames,
                                  plannedSubs: subs, period: period,
                                  act: { act($0, on: $1, team: right.id) })
                    }
                }
                .overlay { dragOverlay(live).allowsHitTesting(false) }
                .coordinateSpace(name: "court")
                .padding(live.isFilm ? 8 : 14)
            }
        }
    }

    private func target(at point: CGPoint, excluding source: UUID, live: MacLiveGame) -> (player: UUID, team: UUID)? {
        for team in live.scoringTeams.prefix(2) {
            for id in team.playerIds.prefix(live.game.onCourtCount(of: team))
                where id != source && frames[id]?.contains(point) == true {
                return (id, team.id)
            }
        }
        return nil
    }

    @ViewBuilder private func dragOverlay(_ live: MacLiveGame) -> some View {
        if let drag, let rect = frames[drag.player] {
            let from = CGPoint(x: rect.midX, y: rect.midY)
            let hit = target(at: drag.point, excluding: drag.player, live: live)
            let same = hit?.team == drag.team
            let tint: Color = hit == nil ? .accentColor : (same ? .green : .orange)
            let line = Path { path in
                path.move(to: from)
                path.addLine(to: drag.point)
            }
            ZStack(alignment: .topLeading) {
                line.stroke(.black.opacity(0.35), lineWidth: 6)
                line.stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle().fill(tint).frame(width: 11, height: 11).position(drag.point)
                if let hit, let box = frames[hit.player] {
                    RoundedRectangle(cornerRadius: 12).stroke(tint, lineWidth: 3)
                        .frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY)
                    Text(same ? tr("Assist", "助攻") : tr("Steal", "抢断"))
                        .font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(tint, in: Capsule())
                        .position(x: box.midX, y: box.minY + 9)
                }
            }
        }
    }

    // MARK: The film

    /// One playhead for the scoring board, clip range and coaching notes.
    @ViewBuilder
    private func filmPane(_ live: MacLiveGame, height: CGFloat = 0) -> some View {
        let marks = (live.filmStored?.events ?? []).compactMap { e in live.filmStored?.film.map { FilmScoring.time(of: e, in: $0) } }
        Group {
            if let filmId, footage.assets[filmId] != nil {
                if let film = data.studyFilm(filmId) {
                    VStack(spacing: 10) {
                        CoachingPlayer(playback: playback, marks: marks + (film.game?.sequence?.joins ?? []), scoringRange: draft.range)
                        ScoringFilmTools(film: film, playback: playback, draft: $draft, selected: selected)
                            .fixedSize(horizontal: false, vertical: true)
                        if let stored = live.filmStored, playback.duration > 0 {
                            ScoringTracks(film: film, game: stored, playback: playback, draft: $draft,
                                          height: height, correct: { correctingMark = $0 }) { target in
                                openWindow(id: FilmWindow.id, value: target)
                            }.fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                if let filmId, footage.problems[filmId] != nil || footage.missing.contains(filmId) {
                    VStack {
                        Text(footage.problems[filmId] ?? tr("Recording unavailable on this Mac", "此 Mac 上没有这段录像"))
                        Button(tr("Retry", "重试")) { footage.forget(filmId); retry += 1 }
                    }
                } else {
                Text(filmId.map { footage.missing.contains($0) } == true
                     ? tr("The film is not on this Mac yet (iCloud Photos).", "录像还没通过 iCloud 照片传到这台 Mac。")
                     : tr("Opening the film…", "正在打开录像…"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            }
        }
        .padding(.bottom, 10)
        .padding(.horizontal, 14).padding(.top, 10)
        .accessibilityIdentifier("filmScore.player")
    }

    private func performFilmCommand(_ command: FilmCommand, step: Double, live: MacLiveGame) {
        if command == .cancel {
            awaitingAssist = false
            selected = nil
            live.closeRebound()
            return
        }
        guard playback.duration > 0, let filmId, let film = data.studyFilm(filmId) else { return }
        let now = playback.time
        func seek(_ target: Double) {
            draft.previewEnd = nil
            playback.clearLoop()
            playback.seek(to: target)
            live.setFilmTime(playback.time)
        }
        switch command {
        case .off, .cancel: break
        case .play: playback.toggle()
        case .markIn, .markOut:
            draft.mark(command == .markIn, playback: playback, selected: selected)
        case .slow:
            playback.setSpeed(playback.speed == 1 ? 0.5 : 1)
        case .back, .forward:
            seek(now + (command == .back ? -step : step))
        case .replay:
            seek(max(0, now - 8))
            playback.play()
        case .previous, .next:
            guard let stored = live.filmStored, let record = stored.film else { return }
            let stats = (stored.events ?? []).map { FilmScoring.time(of: $0, in: record) }
            let cuts = film.cuts.filter { !$0.isAuto }.map(\.start)
            guard let target = FilmCommand.adjacent(stats + cuts, from: now, forward: command == .next,
                                                    duration: playback.duration) else {
                draft.feedback = command == .next ? tr("No later action", "没有下一条记录") : tr("No earlier action", "没有上一条记录")
                return
            }
            draft.feedback = ""
            playback.pause()
            seek(target)
        case .highlight, .observation:
            guard draft.range.isEmpty else {
                draft.feedback = tr("Save or clear the current clip first", "请先保存或清除当前片段")
                return
            }
            let range = FilmDeskRange(inPoint: max(0, now - 10), outPoint: now)
            guard range.valid(duration: playback.duration) != nil else {
                draft.feedback = tr("Play more footage first", "请先播放一段录像")
                return
            }
            let player = selected.flatMap { teamOf($0, live) == nil ? nil : $0 }
            let clip = ScoreClipDraft(range: range, player: player, kind: command == .observation ? .observation : nil)
            guard command == .highlight, let player else {
                playback.pause()
                draft = clip
                return
            }
            if film.cuts.contains(where: { !$0.isAuto && $0.review == nil && $0.players == [player] &&
                abs($0.end - now) < playback.frame && abs($0.start - max(0, now - 10)) < playback.frame }) {
                draft.feedback = tr("Already saved", "已保存") + " · " + data.shortName(player)
                return
            }
            if clip.persist(in: filmId, duration: playback.duration, data: data) {
                draft.feedback = tr("Saved", "已保存") + " · " + data.shortName(player)
            } else {
                playback.pause()
                draft = clip
                draft.feedback = tr("Could not save clip", "保存失败")
            }
        }
    }

    // MARK: Pointer and chips

    /// A press on a card, a chip dropped on it, or a bench player dropped on it.
    enum CardEvent {
        case dragging(CGPoint)
        case press(moved: Bool, held: Bool, end: CGPoint)
        case chip(GameStatAction.Kind)
        case sub(UUID)
    }

    private func act(_ event: CardEvent, on player: UUID, team: UUID) {
        guard let live else { return }
        switch event {
        case .dragging(let point):
            drag = (player, team, point)
            return
        case .press(let moved, let held, let end):
            let wasDragging = drag != nil
            drag = nil
            if live.isFilm { live.setFilmTime(playback.time) }
            let target = self.target(at: end, excluding: player, live: live)
            // Dropping in empty space must not turn a slow assist drag into a basket.
            if (moved || wasDragging) && target == nil { return }
            let outcome = CourtGesture.outcome(scheme: GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss,
                                               moved: moved, held: held, team: team, target: target,
                                               reboundOpen: live.reboundOpen)
            switch outcome {
            case .bucket(let assist):
                var a = GameStatAction(playerId: player, teamId: team, kind: .points(live.basketValue))
                a.assistId = assist
                live.log(a)
            case .steal(let by, let byTeam):
                var a = GameStatAction(playerId: by, teamId: byTeam, kind: .steal)
                a.counterpartId = player; a.counterpartTeamId = team
                live.log(a)
            case .lost(let to):
                var a = GameStatAction(playerId: player, teamId: team, kind: .turnover)
                a.counterpartTeamId = to
                live.log(a)
            case .miss: live.log(GameStatAction(playerId: player, teamId: team, kind: .miss))
            case .rebound: live.log(GameStatAction(playerId: player, teamId: team, kind: .rebound))
            case .nothing: break
            }
            selected = player
        case .chip(let kind):
            if live.isFilm { live.setFilmTime(playback.time) }
            live.log(GameStatAction(playerId: player, teamId: team, kind: kind))
        case .sub(let incoming):
            if live.isFilm { live.setFilmTime(playback.time) }
            live.substitute(in: incoming, out: player, team: team)
        }
        focused = true
    }

    // MARK: Keys

    /// Floor players in key order: left team 1–5, right team 6–0.
    private func keyed(_ live: MacLiveGame) -> [Character: (player: UUID, team: UUID)] {
        var out: [Character: (UUID, UUID)] = [:]
        let keys: [Character] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
        for (side, team) in live.scoringTeams.prefix(2).enumerated() {
            let floor = team.playerIds.prefix(live.game.onCourtCount(of: team))
            for (i, id) in floor.prefix(5).enumerated() { out[keys[side * 5 + i]] = (id, team.id) }
        }
        return out
    }

    private func key(_ press: KeyPress, _ live: MacLiveGame) -> KeyPress.Result {
        // Playback shortcuts are handled by FilmControls in the film pane.
        guard press.phase == .down else { return .ignored }
        guard press.modifiers.subtracting([.shift, .numericPad]).isEmpty else { return .ignored }
        guard !(NSApp.keyWindow?.firstResponder is NSTextView) else { return .ignored }
        if live.isFilm {
            guard !(live.game.status == .completed && (showsRecap ?? true)) else { return .ignored }
            live.setFilmTime(playback.time)
            switch press.characters.lowercased() {
            case "c": live.toggleClock(); return .handled
            case ",": playback.step(-1); return .handled
            case ".": playback.step(1); return .handled
            default: break
            }
        }
        if press.key == .escape { selected = nil; awaitingAssist = false; live.closeRebound(); return .handled }
        let map = keyed(live)
        let c = press.characters.lowercased().first ?? " "
        if let hit = map[c] {
            if awaitingAssist, let shooter = selected, let shooterTeam = teamOf(shooter, live) {
                var a = GameStatAction(playerId: shooter, teamId: shooterTeam, kind: .points(live.basketValue))
                guard hit.team == shooterTeam, hit.player != shooter else { return .handled }
                a.assistId = hit.player
                live.log(a)
                awaitingAssist = false
            } else {
                selected = hit.player
            }
            return .handled
        }
        guard let player = selected, let team = teamOf(player, live) else { return .ignored }
        switch press.key {
        case .return: live.log(GameStatAction(playerId: player, teamId: team, kind: .points(live.basketValue))); return .handled
        default: break
        }
        switch c {
        case "m": live.log(GameStatAction(playerId: player, teamId: team, kind: .miss))
        case "r": live.log(GameStatAction(playerId: player, teamId: team, kind: .rebound))
        case "s": live.log(GameStatAction(playerId: player, teamId: team, kind: .steal))
        case "b": live.log(GameStatAction(playerId: player, teamId: team, kind: .block))
        case "t": live.log(GameStatAction(playerId: player, teamId: team, kind: .turnover))
        case "f": live.log(GameStatAction(playerId: player, teamId: team, kind: .foul))
        case "a": live.closeRebound(); awaitingAssist = true
        default: return .ignored
        }
        return .handled
    }

    private func finalLine(_ live: MacLiveGame) -> String {
        let scores = live.game.teamsForScoring.map { "\(GameTeam.localizedColorName($0.name)) \(live.game.score(for: $0.id))" }
            .joined(separator: " – ")
        let winner = live.game.winningTeamId.flatMap { id in live.game.teams.first { $0.id == id } }
        let won = winner.map { tr(" · \(GameTeam.localizedColorName($0.name)) won", " · \(GameTeam.localizedColorName($0.name))获胜") } ?? ""
        return tr("Final · ", "终场 · ") + scores + won + tr(" · Next Game starts another", " · 点“下一场”开始新比赛")
    }

    private func teamOf(_ player: UUID, _ live: MacLiveGame) -> UUID? {
        live.game.teams.first { $0.playerIds.contains(player) }?.id
    }

    // MARK: Footer and toolbar

    private func footer(_ live: MacLiveGame) -> some View {
        HStack(spacing: 12) {
            Group {
                if awaitingAssist, let s = selected {
                    Text(tr("\(live.name(s)) scores · type the passer's number (Esc cancels)", "\(live.name(s)) 得分 · 输入传球人的号码（Esc 取消）"))
                        .foregroundStyle(Color.accentColor)
                } else if live.reboundOpen {
                    Text(tr("Rebound? Click a player or type their number then R · Esc to dismiss", "篮板？点击球员或输入号码再按 R · Esc 取消"))
                        .foregroundStyle(.orange)
                } else if let s = selected {
                    Text(tr("\(live.name(s)) · ⏎ basket  M miss  R reb  A assist  S steal  B block  T turnover  F foul",
                            "\(live.name(s)) · ⏎ 得分  M 不中  R 篮板  A 助攻  S 抢断  B 盖帽  T 失误  F 犯规"))
                        .foregroundStyle(.secondary)
                } else if live.game.status == .completed {
                    Text(finalLine(live)).foregroundStyle(.secondary)
                } else if let m = live.message {
                    Text(m)
                } else if live.isFilm {
                    Text(tr("Space  Play / pause    ← →  \(scrubStep.formatted())s    Shift + ← →  5s    , / .  Frame    I / O  In / Out    C  Clock",
                            "空格 播放或暂停 · ← → \(scrubStep.formatted())秒 · Shift + ← → 5秒 · , / . 逐帧 · I / O 入点和出点 · C 比赛计时"))
                        .foregroundStyle(.secondary)
                } else if let last = live.game.events?.last {
                    Text(live.describe(last)).foregroundStyle(.secondary)
                } else {
                    Text(tr("Space starts the clock · click a player for a miss, hold for a basket, drag to a teammate for an assist · or type their number",
                            "空格开始计时 · 点击球员记不中，按住记得分，拖到队友记助攻 · 也可以输入号码"))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("live.last")
            if live.reboundOpen {
                Button(tr("No rebound", "不记篮板")) { live.closeRebound() }
            }
            Button(tr("History", "记录")) { historyShown = true }
                .disabled((live.game.events ?? []).isEmpty)
            Button { live.undo() } label: { Label(tr("Undo", "撤销"), systemImage: "arrow.uturn.backward") }
                .keyboardShortcut("z")
                .disabled(!live.canUndo)
                .accessibilityIdentifier("live.undo")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    @ToolbarContentBuilder
    private func toolbar(_ live: MacLiveGame) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if live.game.status == .completed {
                Picker("", selection: Binding(get: { showsRecap ?? true }, set: { showsRecap = $0 })) {
                    Text(tr("Recap", "回顾")).tag(true)
                    Text(tr("Board", "记分板")).tag(false)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("live.recapToggle")
            }
            Button(tr("Export Stats Sheet…", "导出数据表…")) { exporting = true }
                .disabled(!GameStatsReport.played(live.game))
                .accessibilityIdentifier("recap.export")
            if !live.isFilm {
                Button(tr("Next Game", "下一场")) {
                    if live.game.teams.count <= max(2, live.game.gameType.requiredTeams) {
                        next(live, live.game.teams.map(\.id))
                    } else {
                        choosingNext = true
                    }
                }
                .accessibilityIdentifier("live.nextGame")
            }
            Button(live.isFilm ? tr("Finish Game", "结束比赛") : tr("End Game", "结束比赛")) { live.endGame() }
                .disabled(live.game.status == .completed)
            Menu {
                Picker(tr("A click on a player", "点击球员"), selection: $schemeRaw) {
                    Text(tr("Is a miss (hold for a basket)", "记不中（按住记得分）")).tag(GameScoringScheme.tapMiss.rawValue)
                    Text(tr("Is a basket (Classic)", "记得分（经典）")).tag(GameScoringScheme.classic.rawValue)
                }
                Divider()
                if !live.isFilm { Button(tr("Reset Clock", "重置时钟")) { live.resetClock() } }
                if live.game.periods?.mode == .time, !live.isFilm {
                    Button(tr("End Q\(live.quarter) Now", "现在结束第\(live.quarter)节")) { live.endQuarterNow() }
                }
                Button(tr("Game History…", "比赛记录…")) { historyShown = true }
                if live.game.periods != nil {
                    Button(tr("Stats by Quarter…", "分节数据…")) { quartersShown = true }
                        .accessibilityIdentifier("live.quarters")
                }
                Divider()
                if !live.isFilm { Button(tr("Reset Game…", "重置比赛…")) { confirmReset = true } }
                Button(tr("Delete Game…", "删除比赛…"), role: .destructive) { confirmDelete = true }
            } label: {
                Label(tr("More", "更多"), systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("live.more")
        }
    }

    private func next(_ live: MacLiveGame, _ onCourt: [UUID]) {
        let number = (data.sessionEvents.first { $0.id == sessionId }?.games.map(\.gameNumber).max() ?? live.game.gameNumber) + 1
        let made = live.startNextGame(onCourt: onCourt, number: number)
        openWindow(value: MacRoute.game(session: sessionId, game: made.id))
        dismiss()
    }
}

// MARK: - Scoreboard

private struct Scoreboard: View {
    let live: MacLiveGame
    @Environment(\.colorScheme) private var scheme
    @State private var typing: UUID?
    @State private var typed = ""

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let teams = live.scoringTeams
        HStack(alignment: .center, spacing: live.isFilm ? 6 : 18) {
            if let a = teams.first { side(a, trailing: false) }
            VStack(spacing: 6) {
                Button { live.toggleClock() } label: {
                    VStack(spacing: 2) {
                        Text(live.clockText).font(.system(size: live.isFilm ? 28 : 44, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(live.running ? Color.primary : Color.secondary)
                        Text(live.game.status == .completed ? tr("FINAL", "终场")
                             : live.isFilm ? (live.running ? tr("Stop clock · C", "停止计时 · C")
                                                           : tr("Start clock · C", "开始计时 · C"))
                             : live.running ? tr("LIVE · SPACE TO PAUSE", "进行中 · 空格暂停")
                             : tr("PAUSED · SPACE TO PLAY", "暂停 · 空格开始"))
                            .font(.caption2.weight(.semibold)).foregroundStyle(live.running ? Color.green : Color.orange)
                    }
                    .frame(width: live.isFilm ? 126 : 240)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(live.isFilm ? nil : KeyboardShortcut(.space, modifiers: []))
                .disabled(live.game.status == .completed)
                .accessibilityIdentifier("live.clock")
                if let p = live.game.periods {
                    Text(p.mode == .points ? "Q\(live.quarter) · \(tr("to", "到")) \(min(live.quarter, p.count) * p.points)" : "Q\(min(live.quarter, p.count))")
                        .font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                        .accessibilityIdentifier("live.period")
                }
                valueStrip
            }
            if teams.count > 1 { side(teams[1], trailing: true) }
        }
        .padding(.horizontal, live.isFilm ? 8 : 20).padding(.vertical, 12)
    }

    private func side(_ team: GameTeam, trailing: Bool) -> some View {
        let colour = team.displayColor(for: scheme)
        let fouls = live.game.teamFouls(team.id)
        let layout = live.isFilm ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            if trailing && !live.isFilm { score(team, colour) }
            VStack(alignment: trailing ? .leading : .trailing, spacing: 4) {
                teamName(team)
                if live.game.countsFouls {
                    Text(tr("Team fouls \(fouls)", "全队犯规 \(fouls)"))
                        .font(.caption).foregroundStyle(fouls >= GameScoringSettings.teamFoulPenalty ? Color.red : fouls >= 4 ? Color.orange : Color.secondary)
                }
                if team.wins + team.losses > 0 {
                    Text("\(team.wins)–\(team.losses)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            if !trailing || live.isFilm { score(team, colour) }
        }
        .frame(maxWidth: .infinity, alignment: live.isFilm ? .center : (trailing ? .leading : .trailing))
    }

    /// The team's mark and name; before anything happened, with teams
    /// waiting, a menu that puts a waiting team on in its place.
    @ViewBuilder
    private func teamName(_ team: GameTeam) -> some View {
        let label = HStack(spacing: 8) {
            TeamMark(team: team, size: live.isFilm ? 20 : 30)
            Text(GameTeam.localizedColorName(team.name)).font(live.isFilm ? .headline : .title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            if live.lineupEditable { Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary) }
        }
        if live.lineupEditable {
            Menu {
                Section(tr("Who's up instead?", "换上哪队？")) {
                    ForEach(live.game.waitingTeams) { waiting in
                        Button(GameTeam.localizedColorName(waiting.name)) { live.putOnCourt(waiting, replacing: team) }
                    }
                }
            } label: { label }
            .menuStyle(.button).buttonStyle(.plain).fixedSize()
            .accessibilityIdentifier("live.team.\(live.game.teamsForScoring.firstIndex { $0.id == team.id } ?? 0)")
        } else {
            label
        }
    }

    @ViewBuilder
    private func score(_ team: GameTeam, _ colour: Color) -> some View {
        let value = live.game.score(for: team.id)
        if team.playerIds.isEmpty {
            // A team with no players in the app (a Game Day opponent): a pad.
            VStack(spacing: 4) {
                Button { typed = "\(value)"; typing = team.id } label: {
                    Text("\(value)").font(.system(size: live.isFilm ? 36 : 56, weight: .bold, design: .rounded)).monospacedDigit()
                }
                .buttonStyle(.plain)
                .help(tr("Type their score", "输入对方得分"))
                .popover(isPresented: Binding(get: { typing == team.id }, set: { if !$0 { typing = nil } })) {
                    HStack {
                        TextField(tr("Score", "得分"), text: $typed).frame(width: 80).onSubmit { commit(team.id) }
                        Button(tr("Set", "确定")) { commit(team.id) }.keyboardShortcut(.defaultAction)
                    }
                    .padding(12)
                }
                .accessibilityIdentifier("live.opponent.score")
                HStack(spacing: 4) {
                    ForEach(1...3, id: \.self) { n in
                        Button("+\(n)") { live.typeScore(team.id, value + n) }.controlSize(.small)
                    }
                    Button("−1") { live.typeScore(team.id, max(0, value - 1)) }.controlSize(.small)
                }
                .disabled(live.game.status == .completed)
            }
        } else {
            Text("\(value)").font(.system(size: live.isFilm ? 36 : 56, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(team.colorHex.isEmpty ? Color.primary : colour)
                .accessibilityIdentifier("live.court.score")
        }
    }

    private func commit(_ team: UUID) {
        if let v = Int(typed.trimmingCharacters(in: .whitespaces)), v >= 0 { live.typeScore(team, v) }
        typing = nil
    }

    private var valueStrip: some View {
        HStack(spacing: 6) {
            ForEach(1...3, id: \.self) { v in
                Button {
                    live.closeRebound()
                    live.basketValue = v
                } label: {
                    Text("+\(v)").font(.headline).frame(width: live.isFilm ? 36 : 46, height: 26)
                        .background(live.basketValue == v ? Color.accentColor : Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                        .foregroundStyle(live.basketValue == v ? Color.white : Color.primary)
                        .overlay(alignment: .bottom) {
                            if live.game.basketValue == v { Capsule().fill(Color.primary.opacity(0.5)).frame(width: 14, height: 2).offset(y: 4) }
                        }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(v)")), modifiers: .option)
                .help(tr("The next basket counts \(v) (⌥\(v))", "下一个进球算 \(v) 分（⌥\(v)）"))
                .accessibilityIdentifier("live.value.\(v)")
            }
        }
    }
}

// MARK: - Team panel

private struct TeamPanel: View {
    @EnvironmentObject private var data: DataManager
    let live: MacLiveGame
    let team: GameTeam
    let keyBase: Int
    @Binding var selected: UUID?
    @Binding var frames: [UUID: CGRect]
    var plannedSubs: [PlannedSub] = []
    var period = 1
    let act: (GameWindow.CardEvent, UUID) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var choosingOut: UUID?

    var body: some View {
        let onCourt = live.game.onCourtCount(of: team)
        let floor = Array(team.playerIds.prefix(onCourt))
        let bench = live.game.commonBench ?? Array(team.playerIds.dropFirst(onCourt))
        let prompts = plannedSubs.isEmpty || live.game.status == .completed ? [] :
            PlannedSubPrompts.pending(plannedSubs, done: live.game.plannedSubsDone ?? [], floor: floor, bench: bench,
                                      period: period, elapsedSeconds: live.timerSeconds)
        VStack(alignment: .leading, spacing: 8) {
            if team.playerIds.isEmpty {
                Text(tr("Their score is kept on the pad above.", "对方得分记在上面的计分板。"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
            }
            ForEach(Array(floor.enumerated()), id: \.element) { i, id in
                PlayerCard(live: live, player: id, team: team, number: (keyBase + i) % 10,
                           selected: selected == id, frames: $frames, act: { act($0, id) })
            }
            if !prompts.isEmpty {
                Text(tr("PLANNED SUBS", "计划换人")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                ForEach(prompts) { sub in plannedChip(sub, floor: floor) }
            }
            if !bench.isEmpty {
                Text(tr("BENCH", "替补")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(bench, id: \.self) { id in benchPlayer(id, floor: floor) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// A planned sub: click makes it (asks who goes off when nobody is named
    /// or that player is not on the floor); ✕ skips it. Orange once due.
    private func plannedChip(_ sub: PlannedSub, floor: [UUID]) -> some View {
        let due = sub.isDue(period: period, elapsedSeconds: live.timerSeconds)
        let out = sub.playerOut.flatMap { floor.contains($0) ? $0 : nil }
        let answered = plannedSubs.filter { $0.playerIn == sub.playerIn && $0.shows(inPeriod: period) }.map(\.id)
        let title = out.map { tr("\(live.name(sub.playerIn)) for \(live.name($0))", "\(live.name(sub.playerIn)) 换 \(live.name($0))") }
            ?? tr("\(live.name(sub.playerIn)) in", "\(live.name(sub.playerIn)) 上场")
        let detail = sub.when.isEmpty ? (sub.promptLabel ?? tr("Planned", "计划换人")) : sub.when
        return HStack(spacing: 8) {
            Button {
                if let out { live.substitute(in: sub.playerIn, out: out, team: team.id, answering: answered) }
                else { choosingOut = sub.id }
            } label: {
                HStack(spacing: 8) {
                    GamePersonAvatar(id: sub.playerIn, size: 26)
                    Image(systemName: "arrow.right").font(.caption2.weight(.heavy))
                    if let out { GamePersonAvatar(id: out, size: 26) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(due ? tr("NOW · ", "现在 · ") + detail : detail).font(.caption2.weight(due ? .heavy : .regular))
                            .foregroundStyle(due ? Color.white.opacity(0.9) : Color.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(due ? Color.white : Color.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: Binding(get: { choosingOut == sub.id }, set: { if !$0 { choosingOut = nil } })) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("\(live.name(sub.playerIn)) in for…", "\(live.name(sub.playerIn)) 换下…")).font(.headline)
                    ForEach(floor, id: \.self) { id in
                        Button(live.name(id)) {
                            live.substitute(in: sub.playerIn, out: id, team: team.id, answering: answered)
                            choosingOut = nil
                        }
                    }
                }
                .padding(12)
            }
            .help(tr("Make this sub", "执行这次换人"))
            .accessibilityIdentifier("live.planned.sub")
            Button { live.skipPlannedSub(sub) } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .foregroundStyle(due ? Color.white.opacity(0.85) : Color.secondary)
                .help(tr("Skip this sub", "跳过这次换人"))
                .accessibilityIdentifier("live.planned.skip")
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(due ? Color.orange : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityIdentifier("live.planned")
    }

    private func benchPlayer(_ id: UUID, floor: [UUID]) -> some View {
        Menu {
            Section(tr("\(live.name(id)) in for…", "\(live.name(id)) 换下…")) {
                ForEach(floor, id: \.self) { out in
                    Button(live.name(out)) { live.substitute(in: id, out: out, team: team.id) }
                }
            }
        } label: {
            VStack(spacing: 2) {
                GamePersonAvatar(id: id, size: 34)
                Text(live.name(id)).font(.caption2).lineLimit(1).frame(width: 64)
            }
        }
        .menuStyle(.button).buttonStyle(.plain).fixedSize()
        .draggable("sub:\(id.uuidString)")
        .help(tr("Drag onto a player on the floor, or click to choose", "拖到场上球员，或点击选择"))
        .accessibilityIdentifier("live.bench.player")
    }
}

private struct PlayerCard: View {
    @EnvironmentObject private var data: DataManager
    let live: MacLiveGame
    let player: UUID
    let team: GameTeam
    let number: Int
    let selected: Bool
    @Binding var frames: [UUID: CGRect]
    let act: (GameWindow.CardEvent) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var pressStart: Date?
    @State private var targeted = false

    var body: some View {
        let stats = live.game.stats(for: player)
        let colour = team.displayColor(for: scheme)
        // A paused video must never pause the stat labels. Animate only the hold fill.
        HStack(spacing: live.isFilm ? 5 : 12) {
            Text("\(number)").font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                .frame(width: 26, height: 26).background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
            GamePersonAvatar(id: player, size: live.isFilm ? 28 : 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(live.name(player)).font(.headline).lineLimit(1)
                Text(figures(stats)).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            }
            Spacer()
            Text("\(stats?.points ?? 0)").font(.system(size: live.isFilm ? 20 : 30, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .padding(live.isFilm ? 6 : 10)
        .background {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(colour.opacity(0.16))
                if let pressStart {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                        let fill = min(1, max(0, context.date.timeIntervalSince(pressStart) / GameScoringSettings.hold))
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.35))
                                .frame(width: geo.size.width * fill)
                            if fill >= 1 {
                                Text("+\(live.basketValue)").font(.headline.bold())
                                    .padding(6).background(.green, in: Capsule())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                                    .padding(.trailing, 4)
                            }
                        }
                    }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.accentColor : targeted ? Color.orange : colour.opacity(0.5),
                                                           lineWidth: selected || targeted ? 2.5 : 1))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("court")) } action: { frames[player] = $0 }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("court"))
                .onChanged { g in
                    if hypot(g.translation.width, g.translation.height) > CourtGesture.dragThreshold {
                        pressStart = nil
                        act(.dragging(g.location))
                    } else if pressStart == nil {
                        pressStart = Date()
                    }
                }
                .onEnded { g in
                    let held = pressStart.map { Date().timeIntervalSince($0) >= GameScoringSettings.hold } ?? false
                    let moved = hypot(g.translation.width, g.translation.height) > CourtGesture.dragThreshold
                    pressStart = nil
                    act(.press(moved: moved, held: held, end: g.location))
                })
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.first else { return false }
            if item.hasPrefix("sub:"), let id = UUID(uuidString: String(item.dropFirst(4))) { act(.sub(id)); return true }
            if let kind = StatIsland.kind(item) { act(.chip(kind)); return true }
            return false
        } isTargeted: { targeted = $0 }
        .disabled(live.game.status == .completed)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(number), \(live.name(player)), \(stats?.points ?? 0)")
        .accessibilityIdentifier("live.card")
    }

    private func figures(_ s: SessionPlayerStats?) -> String {
        guard let s else { return "—" }
        var parts: [String] = []
        if let shot = live.game.shooting(for: player) { parts.append("FG \(shot.made)/\(shot.attempts)") }
        if s.rebounds > 0 { parts.append("\(s.rebounds) REB") }
        if s.assists > 0 { parts.append("\(s.assists) AST") }
        if s.steals > 0 { parts.append("\(s.steals) STL") }
        if s.blocks > 0 { parts.append("\(s.blocks) BLK") }
        if s.turnovers > 0 { parts.append("\(s.turnovers) TO") }
        if s.fouls > 0 { parts.append("\(s.fouls) PF") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }
}

/// A player's photo in a game: an athlete's avatar, or a coach's initials.
struct GamePersonAvatar: View {
    @EnvironmentObject private var data: DataManager
    let id: UUID
    var size: CGFloat = 32

    var body: some View {
        if let s = data.students.first(where: { $0.id == id }) {
            AthleteAvatar(student: s, size: size)
        } else {
            let name = data.staffCoaches.first { $0.id == id }?.name ?? "?"
            Circle().fill(Color.gray.opacity(0.5)).frame(width: size, height: size)
                .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white))
        }
    }
}

// MARK: - The stat island

private struct StatIsland: View {
    let scheme: GameScoringScheme

    static let chips: [(id: String, title: String, kind: GameStatAction.Kind, colour: Color)] = [
        ("miss", tr("MISS", "不中"), .miss, .red),
        ("rebound", tr("REB", "篮板"), .rebound, .blue),
        ("block", tr("BLK", "盖帽"), .block, .purple),
        ("steal", tr("STL", "抢断"), .steal, .orange),
        ("turnover", tr("TO", "失误"), .turnover, .gray),
        ("foul", tr("FOUL", "犯规"), .foul, .pink),
    ]

    static func kind(_ payload: String) -> GameStatAction.Kind? {
        guard payload.hasPrefix("chip:") else { return nil }
        let id = String(payload.dropFirst(5))
        return chips.first { $0.id == id }?.kind
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Self.chips.filter { $0.id != "miss" || scheme == .classic }, id: \.id) { chip in
                Text(chip.title).font(.caption.weight(.bold)).foregroundStyle(chip.colour)
                    .frame(width: 54, height: 40)
                    .background(chip.colour.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    .draggable("chip:\(chip.id)") {
                        Text(chip.title).font(.caption.weight(.bold)).padding(8)
                            .background(chip.colour.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .help(tr("Drag onto a player", "拖到球员身上"))
                    .accessibilityIdentifier("live.chip.\(chip.id)")
            }
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .accessibilityIdentifier("live.island")
    }
}

// MARK: - Battle Royal

private struct BattleRoyalList: View {
    let live: MacLiveGame
    @Environment(\.colorScheme) private var scheme

    // Everyone for themselves: a card each, in roster order (a card never
    // moves under the pointer; the rank is a badge). Click the card = a
    // basket at the value strip's value; REB · STL · BLK under it. Every stat
    // goes through the game's history, so ⌘Z works as in a team game.
    var body: some View {
        let ranks = Self.ranks(live.game.playerStats)
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                ForEach(live.game.playerStats, id: \.playerId) { s in card(s, rank: ranks[s.playerId]) }
            }
            .padding(14)
        }
        .disabled(live.game.status == .completed)
    }

    static func ranks(_ stats: [SessionPlayerStats]) -> [UUID: Int] {
        let sorted = stats.filter { $0.points > 0 }.sorted { $0.points > $1.points }
        var out: [UUID: Int] = [:]
        for (i, s) in sorted.enumerated() {
            out[s.playerId] = i > 0 && sorted[i - 1].points == s.points ? out[sorted[i - 1].playerId] : i + 1
        }
        return out
    }

    private func card(_ s: SessionPlayerStats, rank: Int?) -> some View {
        let leader = rank == 1
        return VStack(spacing: 10) {
            Button {
                live.log(GameStatAction(playerId: s.playerId, teamId: s.teamId, kind: .points(live.basketValue)))
            } label: {
                HStack(spacing: 10) {
                    GamePersonAvatar(id: s.playerId, size: 46)
                        .overlay(alignment: .topLeading) {
                            if let rank {
                                Text(leader ? "👑" : "\(rank)")
                                    .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(leader ? Color.orange : Color.secondary))
                                    .offset(x: -4, y: -4)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(live.name(s.playerId)).font(.headline).lineLimit(1)
                        Text(tr("\(s.rebounds) REB · \(s.steals) STL · \(s.blocks) BLK", "\(s.rebounds) 篮板 · \(s.steals) 抢断 · \(s.blocks) 盖帽"))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text("\(s.points)").font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(leader ? Color.orange : Color.accentColor)
                        .contentTransition(.numericText(value: Double(s.points)))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("Click for a basket at the selected value", "点一下记一个进球（按所选分值）"))
            .accessibilityIdentifier("live.royal.player")
            HStack(spacing: 6) {
                stat(tr("REB", "篮板"), .purple) { live.log(GameStatAction(playerId: s.playerId, teamId: s.teamId, kind: .rebound)) }
                stat(tr("STL", "抢断"), .orange) { live.log(GameStatAction(playerId: s.playerId, teamId: s.teamId, kind: .steal)) }
                stat(tr("BLK", "盖帽"), .teal) { live.log(GameStatAction(playerId: s.playerId, teamId: s.teamId, kind: .block)) }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(leader ? Color.orange.opacity(0.7) : Color.primary.opacity(0.08), lineWidth: leader ? 2 : 1))
    }

    private func stat(_ title: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.callout.weight(.bold)).foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }
}

/// CONTINUOUS: who attacks, who defends this basket, who waits at the other —
/// and "Possession over" (N): the defenders attack the other way, the team
/// waiting there defends, the old attackers stay.
private struct ContinuousBar: View {
    let live: MacLiveGame
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let order = live.game.continuousOrder
        if live.game.gameType == .continuousFullCourt, order.count == 3 {
            HStack(spacing: 12) {
                team(order[0], tr("ATTACK", "进攻"))
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                team(order[1], tr("DEFEND", "防守"))
                Divider().frame(height: 28)
                team(order[2], tr("WAITS AT THE OTHER END", "另一端等候"), score: true)
                Spacer()
                if live.game.status != .completed {
                    Button { live.changePossession(back: true) } label: { Image(systemName: "arrow.uturn.backward") }
                        .help(tr("Back one possession", "退回上一回合"))
                        .accessibilityIdentifier("live.continuous.previous")
                    Button {
                        live.changePossession()
                    } label: {
                        Label(tr("Possession over · \(GameTeam.localizedColorName(order[1].name)) attack \(GameTeam.localizedColorName(order[2].name))",
                                 "换攻 · \(GameTeam.localizedColorName(order[1].name))进攻\(GameTeam.localizedColorName(order[2].name))"),
                              systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("n", modifiers: [])
                    .help(tr("N — the defenders attack the other way", "N — 防守方转向另一端进攻"))
                    .accessibilityIdentifier("live.continuous.next")
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(Color.secondary.opacity(0.06))
            .accessibilityIdentifier("live.continuous")
        }
    }

    private func team(_ t: GameTeam, _ caption: String, score: Bool = false) -> some View {
        HStack(spacing: 6) {
            TeamMark(team: t, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(caption).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(GameTeam.localizedColorName(t.name)).font(.callout.weight(.semibold))
                    if score { Text("\(live.game.score(for: t.id))").font(.callout.weight(.heavy)).monospacedDigit().foregroundStyle(t.displayColor(for: scheme)) }
                }
            }
        }
    }
}

// MARK: - Next game and history

private struct NextTeamsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let live: MacLiveGame
    let start: ([UUID]) -> Void
    @State private var picked: Set<UUID> = []

    var body: some View {
        let need = max(2, live.game.gameType.requiredTeams)
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Who plays next?", "下一场谁上？")).font(.headline)
            Text(tr("Pick \(need) · this game ends and is saved", "选 \(need) 队 · 这一场会结束并保存")).foregroundStyle(.secondary)
            ForEach(live.game.teams) { team in
                Toggle(isOn: Binding(get: { picked.contains(team.id) },
                                     set: { on in if on { picked.insert(team.id) } else { picked.remove(team.id) } })) {
                    HStack {
                        TeamMark(team: team, size: 18)
                        Text(GameTeam.localizedColorName(team.name))
                        Text("\(team.wins)–\(team.losses)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                .disabled(!picked.contains(team.id) && picked.count >= need)
            }
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Start Game \(live.game.gameNumber + 1)", "开始第 \(live.game.gameNumber + 1) 场")) {
                    let order = live.game.teams.map(\.id).filter(picked.contains)
                    dismiss()
                    start(order)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(picked.count != need)
                .accessibilityIdentifier("live.next.start")
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { picked = Set(live.game.suggestedNextTeams()) }
    }
}

/// The five most recent plays at the playhead. Automatic cuts already have
/// a stat row, so only manually tagged clips are included alongside stats.
private struct RecentFilmActions: View {
    let live: MacLiveGame
    let film: StudyFilm
    let playback: ClipPlayback
    @Binding var draft: ScoreClipDraft
    @State private var editing: Entry?
    @State private var replayAnchor: Double?
    @State private var expanded = true
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private struct Entry: Identifiable {
        let id: UUID
        let time: Double
        let title: String
        let stat: GameStatAction?
        let cut: FilmCut?
        var player: UUID? { stat?.playerId ?? cut?.review?.player ?? cut?.players?.first }
    }

    private var recent: [Entry] {
        guard let stored = live.filmStored, let record = stored.film else { return [] }
        let limit = (replayAnchor ?? playback.time) + 0.000001
        var rows: [Entry] = []
        for action in (stored.events ?? []).reversed() {
            let time = FilmScoring.time(of: action, in: record)
            guard time >= 0, time <= limit else { continue }
            let title = GameHighlights.describe(action, chinese: zh, name: live.name)
            rows.append(Entry(id: action.basketId, time: time, title: title, stat: action, cut: nil))
            if rows.count == 5 { break }
        }
        for cut in film.cuts where !cut.isAuto && cut.start <= limit {
            let title: String
            if let review = cut.review {
                title = live.name(review.player) + " · " + review.kind.title(zh) + " · " + review.note
            } else {
                title = cut.name
            }
            rows.append(Entry(id: cut.id, time: cut.start, title: title, stat: nil, cut: cut))
        }
        return Array(rows.sorted { $0.time > $1.time }.prefix(5))
    }

    var body: some View {
        let rows = recent
        if !rows.isEmpty {
            VStack(spacing: 4) {
                Divider()
                Button { expanded.toggle() } label: {
                    HStack {
                        Text(tr("Recent actions", "最近记录")).font(.headline)
                        Spacer()
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.vertical, 4)
                if expanded {
                    ForEach(rows) { row in
                        HStack(spacing: 10) {
                            Button { replay(row) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "play.circle").foregroundStyle(Color.accentColor)
                                    Text(FilmStudy.label(row.time)).monospacedDigit().foregroundStyle(.secondary)
                                        .frame(width: 64, alignment: .leading)
                                    Text(row.title).lineLimit(1)
                                    Spacer(minLength: 0)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).help(row.title)
                            if let stat = row.stat, live.game.status != .completed {
                                Button {
                                    playback.pause()
                                    editing = row
                                } label: { Image(systemName: "pencil") }
                                .help(tr("Correct stat or player", "更正数据或球员"))
                                .disabled(stat.kind == .turnover && stat.counterpartId != nil)
                            }
                            if row.player != nil && row.cut?.review == nil {
                                Button { observe(row) } label: { Image(systemName: "square.and.pencil") }
                                    .help(tr("Add observation", "添加观察记录"))
                            }
                        }
                        .buttonStyle(.borderless)
                        .frame(height: 27)
                    }
                }
            }
            .sheet(item: $editing) { row in
                if let stat = row.stat, let stored = live.filmStored {
                    CorrectFilmAction(live: live, original: stat, at: row.time, stored: stored)
                }
            }
            .onChange(of: draft.previewEnd) { _, end in if end == nil { replayAnchor = nil } }
        }
    }

    private func replay(_ row: Entry) {
        replayAnchor = replayAnchor ?? playback.time
        playback.clearLoop()
        playback.seek(to: max(0, row.time - 3))
        draft.previewEnd = min(playback.duration, row.cut?.end ?? row.time + 2)
        playback.play()
    }

    private func observe(_ row: Entry) {
        let start = row.cut?.start ?? max(0, row.time - 3)
        let end = min(playback.duration, row.cut?.end ?? row.time + 2)
        playback.jump(to: row.time)
        draft = ScoreClipDraft(range: FilmDeskRange(inPoint: start, outPoint: end),
                               player: row.player, kind: .observation)
    }
}

private struct CorrectFilmAction: View {
    @Environment(\.dismiss) private var dismiss
    let live: MacLiveGame
    let original: GameStatAction
    let teams: [GameTeam]
    @State private var player: UUID
    @State private var kind: GameStatAction.Kind
    @State private var partner: UUID?
    @State private var value: Int

    init(live: MacLiveGame, original: GameStatAction, at time: Double, stored: SessionGame) {
        self.live = live
        self.original = original
        let then = FilmScoring.state(stored, at: time)
        teams = then.teams.map { team in
            var floor = team
            floor.playerIds = Array(team.playerIds.prefix(then.onCourtCount(of: team)))
            return floor
        }
        _player = State(initialValue: original.playerId)
        _kind = State(initialValue: original.kind)
        _partner = State(initialValue: original.assistId ?? original.counterpartId)
        _value = State(initialValue: original.shotValue ?? stored.basketValue)
    }

    private func team(_ id: UUID) -> UUID? { teams.first { $0.playerIds.contains(id) }?.id }
    private var basket: Bool { if case .points = kind { return true }; return false }
    private var partners: [UUID] {
        teams.filter { ($0.id == team(player)) == basket }.flatMap(\.playerIds).filter { $0 != player }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr("Correct action", "更正记录")).font(.headline)
            Form {
                Picker(tr("Player", "球员"), selection: $player) {
                    ForEach(teams, id: \.id) { group in
                        Section(group.name) {
                            ForEach(group.playerIds, id: \.self) { id in Text(live.name(id)).tag(id) }
                        }
                    }
                }
                Picker(tr("Stat", "数据"), selection: $kind) {
                    ForEach(1...3, id: \.self) { n in Text("+\(n)").tag(GameStatAction.Kind.points(n)) }
                    Text(tr("Miss", "未中")).tag(GameStatAction.Kind.miss)
                    Text(tr("Rebound", "篮板")).tag(GameStatAction.Kind.rebound)
                    Text(tr("Steal", "抢断")).tag(GameStatAction.Kind.steal)
                    Text(tr("Block", "盖帽")).tag(GameStatAction.Kind.block)
                    Text(tr("Turnover", "失误")).tag(GameStatAction.Kind.turnover)
                    Text(tr("Foul", "犯规")).tag(GameStatAction.Kind.foul)
                }
                if kind == .miss {
                    Picker(tr("Shot value", "投篮分值"), selection: $value) {
                        ForEach(1...3, id: \.self) { n in Text("\(n)").tag(n) }
                    }
                }
                if basket || kind == .steal {
                    Picker(basket ? tr("Assist", "助攻") : tr("Taken from", "被抢断球员"), selection: $partner) {
                        Text(tr("None", "无")).tag(nil as UUID?)
                        ForEach(partners, id: \.self) { id in Text(live.name(id)).tag(Optional(id)) }
                    }
                }
            }
            .onChange(of: kind) { old, new in
                if case .points = old, case .points = new { return }
                partner = nil
            }
            .onChange(of: player) { _, _ in
                if let partner, !partners.contains(partner) { self.partner = nil }
            }
            HStack {
                Spacer()
                Button(tr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) {
                    guard let teamID = team(player) else { return }
                    live.correct(original, player: player, team: teamID, kind: kind,
                                 partner: partner, partnerTeam: partner.flatMap(team), shotValue: value)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(team(player) == nil)
            }
        }.padding(20).frame(width: 380)
    }
}

private struct GameHistoryList: View {
    @Environment(\.dismiss) private var dismiss
    let live: MacLiveGame

    var body: some View {
        VStack(spacing: 0) {
            List(Array((live.game.events ?? []).enumerated().reversed()), id: \.offset) { _, e in
                HStack {
                    Text(e.clock.map { String(format: "%d:%02d", $0 / 60, $0 % 60) } ?? "—").monospacedDigit()
                        .foregroundStyle(.secondary).frame(width: 50, alignment: .leading)
                    if let p = e.period { Text("Q\(p)").foregroundStyle(.secondary).frame(width: 28) }
                    Text(live.describe(e))
                }
            }
            Divider()
            HStack {
                Text(tr("Undo (⌘Z) takes back the newest.", "撤销（⌘Z）会去掉最新的一条。")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 460, height: 480)
    }
}
