import SwiftUI
import PhotosUI
import Photos
import AVFoundation

// SCORE A GAME FROM FILM (18 Dec 2026, Luther: "at the top the video, at the
// bottom the game engine … a miss is a tap, an assist is a drag, a score is a
// hold, a turnover and steal is a drag to the opponent … if I pause the video
// at X moment and log a stat, the engine knows that at this moment of the
// video this has happened … a game timer that I could hit to say that the game
// is running or paused"). Services/FilmScoring.swift is the engine; this is the
// screen: the coaching player on top, the live game's court board under it
// (LiveTeamPanel, the stat island, the drag line — the same gestures), the
// game clock, the value strip and Undo in the bar between. The board shows the
// game AT THE MOMENT ON SCREEN; every stat lands on the film's timeline.
// Regular width (iPad); the phone's live screen shows one team at a time.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct FilmScoringScreen: View {
    /// The stored game (a binding into the session, written through the
    /// live game's batcher).
    @Binding var game: SessionGame
    let film: StudyFilm
    let students: [Student]

    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var playback = ClipPlayback()
    @State private var footage = AngleFootage()
    @State private var court = CourtBoard()
    @State private var basketValue = 2
    @State private var logged: [FilmScoring.Logged] = []
    @State private var showingHistory = false
    @State private var confirmFinish = false
    /// Opening the film again after it failed (Try Again).
    @State private var attempt = 0
    /// Photos has said nothing for a while.
    @State private var slow = false
    /// Stalled downloads asked again on their own.
    @State private var autoRestarts = 0
    @AppStorage(GameScoringSettings.schemeKey) private var schemeRaw = GameScoringScheme.tapMiss.rawValue
    @AppStorage(GameScoringSettings.holdKey) private var holdSeconds = GameScoringSettings.defaultHold

    private var scheme: GameScoringScheme { GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss }
    private var t: Double { playback.time }
    /// The game as it stood at the moment on screen.
    private var shown: SessionGame { FilmScoring.state(game, at: t) }
    private var record: FilmScoreRecord? { game.film }
    private var running: Bool { record.map { FilmScoring.isRunning(at: t, in: $0) } ?? false }
    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                topBar
                video
                    .frame(height: max(220, geo.size.height * 0.40))
                controls
                board
            }
        }
        .background(GameRecapView.page.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { basketValue = game.basketValue }
        .task(id: attempt) {
            slow = false
            let watch = Task { try? await Task.sleep(for: .seconds(12)); if !Task.isCancelled { slow = true } }
            // A STALLED DOWNLOAD STARTS AGAIN (19 Dec 2026, Luther: the film
            // played in the Hub's film study but stayed on "Downloading the
            // original" here). A Photos request can stop moving and never
            // finish while a fresh one for the same video goes through: no
            // progress for 20 s → ask Photos again, up to three times.
            let stall = Task { await restartIfStalled() }
            defer { watch.cancel(); stall.cancel() }
            if let asset = await footage.load(film) { await playback.load(asset) ; playback.pause() }
        }
        .onChange(of: playback.time) { _, now in buzzer(at: now) }
        .onDisappear {
            // A clock left running stops where the film was left.
            if let r = game.film, r.clock.contains(where: { $0.to == nil }) {
                game.film = FilmScoring.stoppingClock(r, at: t)
                game = FilmScoring.rebuilt(game)
            }
            playback.stop()
            footage.cancel(film.id)
        }
        .sheet(isPresented: $showingHistory) {
            GameHistorySheet(game: Binding(get: { game }, set: { game = FilmScoring.rebuilt($0) }), students: students)
        }
        .confirmationDialog(isChinese ? "结束这场比赛？" : "Finish this game?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button(isChinese ? "结束比赛" : "Finish Game") {
                if let r = game.film { game.film = FilmScoring.stoppingClock(r, at: t) }
                game = FilmScoring.rebuilt(game)
                game.endGame()
                dismiss()
            }
        } message: {
            Text(isChinese ? "比分定为 \(scoreLine(game))。之后还可以从录像继续修改。"
                           : "The final score is \(scoreLine(game)). You can still come back and change it from the film.")
        }
    }

    // MARK: The bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(isChinese ? "完成" : "Done") { dismiss() }
                .font(.body.weight(.semibold))
                .accessibilityIdentifier("filmScore.done")
            VStack(alignment: .leading, spacing: 1) {
                Text(isChinese ? "从录像记分 · 第 \(game.gameNumber) 场" : "Score from film · Game \(game.gameNumber)")
                    .font(.headline)
                Text(isChinese ? "暂停在某一刻，记下那时发生了什么" : "Pause on a moment, log what happened there")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            scoreboard
            Spacer()
            Button { showingHistory = true } label: { Image(systemName: "list.bullet.rectangle") }
                .accessibilityLabel(isChinese ? "记录" : "History")
                .accessibilityIdentifier("filmScore.history")
            Button(isChinese ? "结束比赛" : "Finish") { confirmFinish = true }
                .font(.body.weight(.semibold))
                .disabled(game.status == .completed)
                .accessibilityIdentifier("filmScore.finish")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    /// "Blue 12 · 10 White" at the moment on screen.
    private var scoreboard: some View {
        let g = shown
        return HStack(spacing: 14) {
            ForEach(Array(teams.enumerated()), id: \.element.id) { i, team in
                if i > 0 { Text("–").foregroundStyle(.secondary) }
                HStack(spacing: 6) {
                    if i == 0 { Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold)).lineLimit(1) }
                    Text("\(g.score(for: team.id))")
                        .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(team.displayColor(for: .dark))
                    if i > 0 { Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold)).lineLimit(1) }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("filmScore.score")
    }

    // MARK: The video

    @ViewBuilder
    private var video: some View {
        if let asset = footage.assets[film.id] {
            CoachingVideoPlayer(asset: asset, identifier: "filmScore.player", playback: playback,
                                marks: (game.events ?? []).compactMap { e in record.map { FilmScoring.time(of: e, in: $0) } })
                .padding(.horizontal, 16)
        } else {
            VStack(spacing: 10) {
                Image(systemName: footage.missing.contains(film.id) || footage.progress[film.id] != nil
                      ? "icloud.and.arrow.down" : (footage.problems[film.id] != nil ? "exclamationmark.triangle" : "film"))
                    .font(.largeTitle).foregroundStyle(.secondary)
                Text(loadingLine)
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let p = footage.progress[film.id] {
                    ProgressView(value: p).frame(maxWidth: 260)
                        .accessibilityIdentifier("filmScore.download")
                }
                if footage.problems[film.id] != nil || footage.missing.contains(film.id) || slow {
                    Button(isChinese ? "再试一次" : "Try Again") {
                        footage.cancel(film.id)
                        footage.forget(film.id)
                        attempt += 1
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("filmScore.retry")
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Asks Photos again when the download has not moved for 20 s (at most
    /// three times on its own; Try Again stays there after that).
    private func restartIfStalled() async {
        var last = footage.progress[film.id]
        var still = 0
        while !Task.isCancelled, footage.assets[film.id] == nil {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            let now = footage.progress[film.id]
            if now != nil, now == last { still += 5 } else { still = 0; last = now }
            if still >= 20, autoRestarts < 3 {
                debugLog("🎞️ film load stalled at \(Int((now ?? 0) * 100))% — asking Photos again")
                autoRestarts += 1
                footage.cancel(film.id)
                footage.forget(film.id)
                attempt += 1
                return
            }
        }
    }

    /// What the film is doing while it isn't on screen — never a silent wait.
    private var loadingLine: String {
        if let problem = footage.problems[film.id] {
            if film.media.file != nil {
                return isChinese ? "打不开这段录像文件：\(problem)" : "This film file couldn't be opened: \(problem)"
            }
            return isChinese ? "“照片”打不开这段录像：\(problem)" : "Photos couldn't open this film: \(problem)"
        }
        let inFiles = film.media.file != nil
        if footage.missing.contains(film.id) {
            if inFiles {
                return isChinese ? "录像还没通过 iCloud 云盘传到这台设备（Hoopwise › Game Film）"
                                 : "The film has not reached this device through iCloud Drive (Hoopwise › Game Film) yet"
            }
            return isChinese ? "录像还没通过 iCloud 照片传到这台设备" : "The film has not reached this device through iCloud Photos yet"
        }
        if let p = footage.progress[film.id] {
            let pct = Int((p * 100).rounded())
            if inFiles {
                return isChinese ? "正在从 iCloud 云盘下载录像… \(pct)%" : "Downloading the film from iCloud Drive… \(pct)%"
            }
            return isChinese ? "正在从 iCloud 下载录像原片… \(pct)%" : "Downloading the original film from iCloud… \(pct)%"
        }
        if slow {
            if inFiles {
                return isChinese ? "录像还在从 iCloud 云盘下载。" : "The film is still coming down from iCloud Drive."
            }
            return isChinese ? "“照片”还没把录像交过来。长录像要先下载原片。"
                             : "Photos hasn't handed the film over yet. A long film's original has to download first."
        }
        return isChinese ? "正在打开录像…" : "Opening the film…"
    }

    // MARK: Clock, value, undo

    private var controls: some View {
        HStack(spacing: 14) {
            clockButton
            valueStrip
            Spacer(minLength: 8)
            lastLine
            Button { undo() } label: {
                Label(isChinese ? "撤销" : "Undo", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .disabled(logged.isEmpty)
            .accessibilityIdentifier("filmScore.undo")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    /// The game clock at the moment on screen; tap to start or stop it there.
    private var clockButton: some View {
        Button { toggleClock() } label: {
            HStack(spacing: 8) {
                Image(systemName: running ? "pause.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(running ? Color.green : Color.orange)
                VStack(alignment: .leading, spacing: 0) {
                    Text(FilmScoring.clockLabel(shown, at: t, chinese: isChinese))
                        .font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(running ? (isChinese ? "计时中 · 点一下停" : "RUNNING · TAP TO STOP")
                                 : (isChinese ? "已停 · 点一下开始" : "STOPPED · TAP TO START"))
                        .font(.system(size: 9, weight: .heavy)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(running ? Color.green.opacity(0.7) : Color.orange.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .disabled(game.status == .completed)
        .accessibilityIdentifier("filmScore.clock")
    }

    private var valueStrip: some View {
        HStack(spacing: 4) {
            ForEach([1, 2, 3], id: \.self) { v in
                Button { basketValue = v } label: {
                    Text("+\(v)").font(.subheadline.weight(.heavy))
                        .frame(width: 44, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9).fill(basketValue == v ? Color.accentColor : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(basketValue == v ? .isSelected : [])
                .accessibilityIdentifier("filmScore.value.\(v)")
            }
        }
    }

    /// What was logged last, with its moment.
    @ViewBuilder
    private var lastLine: some View {
        if let last = logged.last, let words = describe(last) {
            Text(words).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                .accessibilityIdentifier("filmScore.last")
        }
    }

    // MARK: The board

    private var board: some View {
        let narrow = true
        return VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                if let a = teams.first { panel(a, leading: true) }
                if game.status != .completed {
                    CourtStatIsland(board: court, chips: CourtChip.island(for: scheme), compact: narrow) { chip, player, team in
                        giveStat(chip, to: player, team: team)
                    }
                    .frame(width: 72)
                }
                if teams.count > 1 { panel(teams[1], leading: false) }
            }
            .frame(maxHeight: .infinity)
            .overlay { CourtDragOverlay(board: court) }
            .onChange(of: teams.map(\.id), initial: true) { _, ids in court.onCourt = Set(ids) }
            if game.status != .completed {
                CourtFooterLine(board: court, scheme: scheme, showsHint: false)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 8)
        .background {
            Color.clear.contentShape(Rectangle())
                .onTapGesture {
                    guard court.rebound != nil else { return }
                    court.closeRebound()
                    court.say(isChinese ? "没人抢到篮板" : "No rebound")
                }
        }
        .task(id: court.rebound) {
            guard let token = court.rebound else { return }
            try? await Task.sleep(nanoseconds: UInt64(GameScoringSettings.reboundSeconds * 1_000_000_000))
            if !Task.isCancelled, court.rebound == token { court.closeRebound() }
        }
    }

    private func panel(_ team: GameTeam, leading: Bool) -> some View {
        LiveTeamPanel(game: boardBinding, team: team, students: students,
                      pointValue: basketValue, onAction: log,
                      elapsedSeconds: shown.clockSeconds ?? 0,
                      court: court, photoLeading: leading, scheme: scheme,
                      holdSeconds: GameScoringSettings.clampHold(holdSeconds))
            .allowsHitTesting(game.status != .completed)
    }

    /// The board edits the game at the moment on screen: a substitution or a
    /// pad's points become entries on the film's timeline.
    private var boardBinding: Binding<SessionGame> {
        Binding(get: { shown }, set: { new in
            let old = shown
            let before = game.film
            game = FilmScoring.applying(board: new, shown: old, to: game, at: t)
            if let before, let after = game.film {
                let subs = Set(before.subs.map(\.id)), pads = Set(before.pad.map(\.id))
                for s in after.subs where !subs.contains(s.id) { logged.append(.sub(s.id)) }
                for p in after.pad where !pads.contains(p.id) { logged.append(.pad(p.id)) }
            }
        })
    }

    // MARK: Logging

    private func log(_ action: GameStatAction) {
        game = FilmScoring.logging(action, at: t, basketValue: basketValue, to: game)
        logged.append(.stat(action.basketId))
        switch action.kind {
        case .points, .miss: basketValue = game.basketValue
        default: break
        }
    }

    /// A stat from the island dropped on a player.
    private func giveStat(_ chip: CourtChip, to player: UUID, team: UUID) {
        log(GameStatAction(playerId: player, teamId: team, kind: chip.kind))
        switch chip {
        case .miss:
            court.emit(.miss, on: player)
            court.openRebound()
        case .rebound, .turnover, .steal:
            court.closeRebound()
            court.emit(.stat(chip), on: player)
        case .block, .foul:
            court.emit(.stat(chip), on: player)
        }
        CourtHaptics.play(.medium)
    }

    private func toggleClock() {
        guard let r = game.film else { return }
        logged.append(.clock(r))
        game.film = FilmScoring.togglingClock(r, at: t)
        game = FilmScoring.rebuilt(game)
        CourtHaptics.play(.light)
    }

    /// Quarters by time: the clock stops where a quarter's time runs out
    /// while the film plays.
    private func buzzer(at now: Double) {
        guard let r = game.film, let p = game.periods, p.mode == .time,
              r.clock.contains(where: { $0.to == nil && $0.from <= now }) else { return }
        let clock = FilmScoring.gameClock(at: now, in: r)
        let q = Int(clock) / max(1, p.quarterSeconds)
        guard q >= 1, clock - Double(q * p.quarterSeconds) < 1.5,
              let moment = FilmScoring.moment(whenClockReaches: Double(q * p.quarterSeconds), in: r, openEnd: now) else { return }
        game.film = FilmScoring.stoppingClock(r, at: moment)
        game = FilmScoring.rebuilt(game)
        court.say(q < p.count
                  ? (isChinese ? "第\(q)节结束 · 下一节开始时点时钟" : "End of Q\(q) · start the clock when Q\(q + 1) begins")
                  : (isChinese ? "比赛时间到" : "Time is up"))
    }

    private func undo() {
        guard let last = logged.popLast() else { return }
        court.closeRebound()
        game = FilmScoring.undoing(last, in: game)
    }

    // MARK: Words

    private func describe(_ logged: FilmScoring.Logged) -> String? {
        guard let r = game.film else { return nil }
        switch logged {
        case .stat(let id):
            guard let e = game.events?.first(where: { $0.basketId == id }) else { return nil }
            return FilmStudy.label(FilmScoring.time(of: e, in: r)) + " · "
                + GameHighlights.describe(e, chinese: isChinese, name: dataManager.shortName)
        case .sub(let id):
            guard let s = r.subs.first(where: { $0.id == id }) else { return nil }
            return FilmStudy.label(s.time) + " · " + (isChinese ? "\(dataManager.shortName(s.playerIn)) 换下 \(dataManager.shortName(s.playerOut))"
                                                                : "\(dataManager.shortName(s.playerIn)) in for \(dataManager.shortName(s.playerOut))")
        case .pad(let id):
            guard let p = r.pad.first(where: { $0.id == id }) else { return nil }
            return FilmStudy.label(p.time) + " · " + (p.points >= 0 ? "+\(p.points)" : "\(p.points)")
        case .clock:
            return FilmStudy.label(t) + " · " + (running ? (isChinese ? "计时开始" : "Clock started") : (isChinese ? "计时停止" : "Clock stopped"))
        }
    }

    private func scoreLine(_ g: SessionGame) -> String {
        teams.map { "\(GameTeam.localizedColorName($0.name)) \(g.score(for: $0.id))" }.joined(separator: " – ")
    }
}

// MARK: - Starting: which film, which game

/// What the session page opens: the film and the game to score from it.
struct FilmScoringTarget: Identifiable, Hashable {
    let filmId: UUID
    let gameId: UUID
    var id: String { filmId.uuidString + gameId.uuidString }
}

/// "Score a game from film": a film of this session (or a video from Photos,
/// filed as one), then the game — one of the session's games not scored live,
/// one already scored from this film (to go on), or a new game set up first.
struct FilmScoreStartSheet: View {
    let session: SessionEvent
    /// The film and the game; the game nil = set up a new one first.
    let onStart: (_ filmId: UUID, _ gameId: UUID?) -> Void
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var filmId: UUID?
    @State private var item: PhotosPickerItem?
    @State private var problem: String?
    @State private var loading = false
    @State private var importing = false

    private var films: [StudyFilm] { dataManager.gameAngles(ofSession: session.id) }
    /// Games that can be scored from a film: not scored live (no stats), or
    /// already scored from this film.
    private var games: [SessionGame] {
        session.games.filter { g in
            guard !g.gameType.isIndividual else { return false }
            if let f = g.film { return f.filmId == filmId }
            return (g.events ?? []).isEmpty && g.playerStats.isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(films) { film in
                        Button { filmId = film.id } label: {
                            HStack {
                                Image(systemName: filmId == film.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(filmId == film.id ? Color.accentColor : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(film.game?.cameraAngle.label(chinese: isChinese) ?? film.title).foregroundStyle(.primary)
                                    Text(FilmStudy.length(film.duration)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("filmScore.film")
                    }
                    PhotosPicker(selection: $item, matching: .videos, photoLibrary: .shared()) {
                        Label(isChinese ? "从“照片”选一段视频" : "Choose a video from Photos", systemImage: "film.stack")
                    }
                    .accessibilityIdentifier("filmScore.pick")
                    Button { importing = true } label: {
                        Label(isChinese ? "从“文件”选一段视频" : "Choose a video from Files", systemImage: "folder")
                    }
                    .accessibilityIdentifier("filmScore.pickFile")
                    if loading { ProgressView() }
                    if let problem { Text(problem).foregroundStyle(.orange) }
                } header: {
                    Text(isChinese ? "录像" : "Film")
                } footer: {
                    Text(isChinese ? "随手拍的比赛视频就可以：它会成为这节课的比赛录像，你记下的每条数据都落在它的时间线上，精彩片段自动剪出来。从“文件”选的视频存在 iCloud 云盘 › Hoopwise › Game Film，不进“照片”。"
                                   : "Any video of the game will do: it becomes this session's game film, every stat you log lands on its timeline, and the highlights cut themselves. A video from Files is kept in iCloud Drive › Hoopwise › Game Film, out of your Photos.")
                }
                if filmId != nil {
                    Section {
                        ForEach(games) { g in
                            Button { start(g.id) } label: {
                                HStack {
                                    Text(isChinese ? "第 \(g.gameNumber) 场" : "Game \(g.gameNumber)").foregroundStyle(.primary)
                                    Spacer()
                                    Text(g.film != nil ? (isChinese ? "继续记分" : "Continue scoring") : g.teams.map { GameTeam.localizedColorName($0.name) }.joined(separator: " v "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityIdentifier("filmScore.game")
                        }
                        Button { start(nil) } label: {
                            Label(isChinese ? "设置一场新比赛…" : "Set Up a New Game…", systemImage: "plus")
                        }
                        .accessibilityIdentifier("filmScore.newGame")
                    } header: {
                        Text(isChinese ? "比赛" : "Game")
                    } footer: {
                        Text(isChinese ? "选队伍和首发，就像现场比赛一样；之后看着录像记分。"
                                       : "Pick the teams and starters as for a live game; then score it while the film plays.")
                    }
                }
            }
            .navigationTitle(isChinese ? "从录像记分" : "Score from Film")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
            }
            .onAppear { if filmId == nil { filmId = films.first?.id } }
            .onChange(of: item) { _, new in Task { await file(new) } }
            .fileImporter(isPresented: $importing, allowedContentTypes: FilmFiles.types) { result in
                if case .success(let url) = result { Task { await fileFromFiles(url) } }
            }
        }
    }

    /// A video file filed as the session's game film — kept in iCloud Drive ›
    /// Hoopwise › Game Film, never in Photos (FilmFiles.swift).
    private func fileFromFiles(_ url: URL) async {
        problem = nil
        loading = true
        defer { loading = false }
        do {
            let filed = try await FilmFiles.file(url, sessionId: session.id)
            if let existing = films.first(where: { $0.media.sameAsset(as: filed.media) }) { filmId = existing.id; return }
            var angle = GameCameraAngle(mount: .handheld)
            angle.confirmed = true
            filmId = dataManager.fileGameFilm(media: filed.media, sessionId: session.id,
                                              start: filed.shot ?? session.startTime, duration: filed.duration,
                                              angle: angle, offset: 0, settings: GameCameraSettings.load().film,
                                              alignedBy: "date")
        } catch {
            problem = isChinese ? "这段视频存不进来：\(error.localizedDescription)" : "That video could not be filed: \(error.localizedDescription)"
        }
    }

    private func start(_ gameId: UUID?) {
        guard let filmId else { return }
        dismiss()
        onStart(filmId, gameId)
    }

    /// A video from Photos becomes the session's game film, placed by its own date.
    private func file(_ item: PhotosPickerItem?) async {
        problem = nil
        guard let id = item?.itemIdentifier else { return }
        loading = true
        defer { loading = false }
        guard await PhotoVault.requestAccess(),
              let media = PhotoVault.entries(localIds: [id], sessionId: session.id).first,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            problem = isChinese ? "读不到这段视频" : "That video could not be read"
            return
        }
        if let existing = films.first(where: { $0.media.sameAsset(as: media) }) { filmId = existing.id; return }
        var angle = GameCameraAngle(mount: .handheld)
        angle.confirmed = true
        filmId = dataManager.fileGameFilm(media: media, sessionId: session.id,
                                          start: asset.creationDate ?? session.startTime, duration: asset.duration,
                                          angle: angle, offset: 0, settings: GameCameraSettings.load().film,
                                          alignedBy: "date")
    }
}
