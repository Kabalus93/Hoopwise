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
// Keep both teams available for cross-team actions on the phone.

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
    @State private var editor: FilmWindowTarget?
    @State private var draft = ScoreClipDraft()
    @State private var correctingMark: FilmActionMark?
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.verticalSizeClass) private var vertical
    private var compact: Bool { horizontal == .compact || vertical == .compact }
    private var filmTools: some View {
        VStack(spacing: 4) {
            ScoringFilmTools(film: film, playback: playback, draft: $draft) { editor = $0 }
        }.padding(.horizontal, 10)
    }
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
                if compact {
                    let landscape = vertical == .compact
                    let layout = landscape ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 0))
                    layout {
                        VStack(spacing: 0) {
                            video.frame(height: landscape ? nil : min(310, geo.size.height * 0.37))
                            if playback.duration > 0 { filmTools.controlSize(.small) }
                        }.frame(width: landscape ? geo.size.width * 0.45 : nil)
                        VStack(spacing: 0) {
                            controls
                            lastLine
                            ScrollView {
                                ScoringTracks(film: dataManager.studyFilm(film.id) ?? film, game: game, playback: playback,
                                              draft: $draft, height: geo.size.height, correct: { correctingMark = $0 }) { editor = $0 }
                                    .padding(.horizontal, 6)
                                if draft.range.isClosed {
                                    ScoreClipEditor(filmId: film.id, playback: playback, game: game, draft: $draft)
                                        .padding(.horizontal, 6)
                                }
                                board.frame(height: teams.contains { $0.playerIds.count > ($0.starters ?? 5) } ? 490 : 400)
                            }.scrollBounceBehavior(.basedOnSize)
                                .scrollDismissesKeyboard(.interactively)
                        }.disabled(playback.duration <= 0)
                    }
                } else {
                    video.frame(height: max(220, geo.size.height * 0.40))
                    if playback.duration > 0 {
                        filmTools
                        ScoringTracks(film: dataManager.studyFilm(film.id) ?? film, game: game, playback: playback,
                                      draft: $draft, height: geo.size.height, correct: { correctingMark = $0 }) { editor = $0 }
                            .padding(.horizontal, 12)
                    }
                    controls.disabled(playback.duration <= 0)
                    ScrollView {
                        if draft.range.isClosed {
                            ScoreClipEditor(filmId: film.id, playback: playback, game: game, draft: $draft)
                                .padding(.horizontal, 16)
                        }
                        board.frame(height: max(460, geo.size.height * 0.60 - 180))
                            .disabled(playback.duration <= 0)
                    }.scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .background(GameRecapView.page.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { basketValue = game.basketValue }
        .fullScreenCover(isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
            if let editor { FilmDeskHost(target: editor) }
        }
        .task(id: attempt) {
            guard playback.player.currentItem == nil else { return }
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
            guard editor == nil else { return }
            // A clock left running stops where the film was left.
            if let r = game.film, r.clock.contains(where: { $0.to == nil }) {
                game.film = FilmScoring.stoppingClock(r, at: t)
                game = FilmScoring.rebuilt(game)
            }
            playback.stop()
            footage.cancel(film.id)
        }
        .sheet(item: $correctingMark) { mark in
            if let action = game.events?.first(where: { $0.basketId == mark.statID }) {
                GameEventEditor(event: action, game: FilmScoring.state(game, at: mark.time), students: students) { result in
                    correct(action, result: result)
                }
            }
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
        HStack(spacing: compact ? 6 : 12) {
            Button(isChinese ? "完成" : "Done") { dismiss() }
                .font(.body.weight(.semibold))
                .accessibilityIdentifier("filmScore.done")
            if !compact {
                VStack(alignment: .leading, spacing: 1) {
                    Text(isChinese ? "从录像记分 · 第 \(game.gameNumber) 场" : "Score from film · Game \(game.gameNumber)")
                        .font(.headline)
                    Text(isChinese ? "暂停在某一刻，记下那时发生了什么" : "Pause on a moment, log what happened there")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            scoreboard.lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Button { showingHistory = true } label: { Image(systemName: "list.bullet.rectangle") }
                .accessibilityLabel(isChinese ? "记录" : "History")
                .accessibilityIdentifier("filmScore.history")
            Button(isChinese ? "结束比赛" : "Finish") { confirmFinish = true }
                .font(.body.weight(.semibold))
                .disabled(game.status == .completed)
                .accessibilityIdentifier("filmScore.finish")
        }
        .padding(.horizontal, compact ? 8 : 16).padding(.vertical, compact ? 5 : 10)
    }

    /// "Blue 12 · 10 White" at the moment on screen.
    private var scoreboard: some View {
        let g = shown
        return HStack(spacing: compact ? 6 : 14) {
            ForEach(Array(teams.enumerated()), id: \.element.id) { i, team in
                if i > 0 { Text("–").foregroundStyle(.secondary) }
                HStack(spacing: 6) {
                    if !compact && i == 0 { Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold)).lineLimit(1) }
                    Text("\(g.score(for: team.id))")
                        .font(.system(size: compact ? 23 : 30, weight: .heavy, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(team.displayColor(for: .dark))
                    if !compact && i > 0 { Text(GameTeam.localizedColorName(team.name)).font(.subheadline.weight(.semibold)).lineLimit(1) }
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
                                marks: (film.game?.sequence?.joins ?? []) + (game.events ?? []).compactMap { e in record.map { FilmScoring.time(of: e, in: $0) } },
                                managesPlayback: false, condensed: compact)
                .padding(.horizontal, compact ? 6 : 16)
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
                return isChinese ? "录像还没通过 iCloud 云盘传到这台设备（Hoopsidian › Game Film）"
                                 : "The film has not reached this device through iCloud Drive (Hoopsidian › Game Film) yet"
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
        ViewThatFits(in: .horizontal) {
            HStack(spacing: compact ? 5 : 14) {
                clockButton
                valueStrip
                Spacer(minLength: 0)
                if !compact { lastLine }
                undoButton
            }
            VStack(spacing: 4) {
                HStack { clockButton; Spacer(); undoButton }
                valueStrip
            }
        }
        .padding(.horizontal, compact ? 6 : 16).padding(.vertical, compact ? 3 : 10)
    }

    private var undoButton: some View {
        Button { undo() } label: {
            Label(isChinese ? "撤销" : "Undo", systemImage: "arrow.uturn.backward")
                .labelStyle(.iconOnly)
                .frame(minWidth: 40, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(logged.isEmpty)
        .accessibilityIdentifier("filmScore.undo")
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
            .padding(.horizontal, compact ? 6 : 12).padding(.vertical, 6)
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
                Button { court.closeRebound(); basketValue = v } label: {
                    Text("+\(v)").font(.subheadline.weight(.heavy))
                        .frame(width: 44, height: 44)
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
            HStack(alignment: .center, spacing: compact ? 4 : 10) {
                if let a = teams.first { panel(a, leading: true) }
                if game.status != .completed {
                    CourtStatIsland(board: court, chips: CourtChip.island(for: scheme), compact: narrow) { chip, player, team in
                        giveStat(chip, to: player, team: team)
                    }
                    .frame(width: compact ? 46 : 72)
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
        .padding(.horizontal, compact ? 4 : 16).padding(.bottom, 8)
        .background {
            Color.clear.contentShape(Rectangle())
                .onTapGesture {
                    guard court.rebound != nil else { return }
                    court.closeRebound()
                    court.say(isChinese ? "没人抢到篮板" : "No rebound")
                }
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
        if action.kind == .miss { court.openRebound() } else { court.closeRebound() }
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
        court.emit(chip == .miss ? .miss : .stat(chip), on: player)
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

    private func correct(_ action: GameStatAction, result: GameEventEditor.Result) {
        guard let index = game.events?.firstIndex(of: action) else { return }
        var updated = game
        switch result {
        case .save(var edit):
            edit.shotValue = action.shotValue
            if let start = game.film?.start { edit.at = max(start, edit.at) }
            updated.events?[index] = edit
            logged.append(.correction(action))
        case .delete:
            updated.events?.remove(at: index)
            logged.removeAll {
                switch $0 {
                case .stat(let id): id == action.basketId
                case .correction(let before): before.basketId == action.basketId
                default: false
                }
            }
        }
        court.closeRebound()
        updated.updatedAt = Date()
        game = FilmScoring.rebuilt(updated)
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
        case .correction(let before):
            return GameHighlights.describe(before, chinese: isChinese, name: dataManager.shortName)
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

/// Scoring a film (19 Dec 2026: the Media tab's GAME FILM lists the films,
/// with + to import; each film's Score opens this): the game to score from
/// it — one of the session with no stats, one already scored from this film
/// (Continue scoring), or Set Up a New Game….
struct FilmScoreStartSheet: View {
    let session: SessionEvent
    let filmId: UUID
    /// The film and the game; the game nil = set up a new one first.
    let onStart: (_ filmId: UUID, _ gameId: UUID?) -> Void
    var body: some View {
        ScoreFilmSetup(session: session, initial: filmId, start: onStart)
    }
}
