import SwiftUI
import AVFoundation

// GAME FILM ON SCREEN (17 Dec 2026 — Models/GameFilm.swift,
// Services/GameHighlights.swift; MULTICAM the same day — Services/
// GameAngles.swift):
// · GameFilmScreen — a session's game film from every angle that filmed it
//   (switch at the same moment; side by side in regular width, with the
//   line-up buttons), every logged stat a mark on the scrub bar, the
//   highlights once per play with their angles (tap one to watch it; −1 s /
//   +1 s / "here" to move it on every angle; take it out), "check these",
//   the session's highlight reel (with replays from another angle).
// · The session's films are listed on its Media tab (SessionMediaTab, GAME FILM).
// · GameHighlightsCard — an athlete's highlights (profile, Quick Peep).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// A session's game film: every angle that filmed it (MULTICAM, 17 Dec
/// 2026), switching at the same moment, side by side in regular width; every
/// logged stat a mark on the scrub bar; the highlights once per PLAY, each
/// with the angles it was filmed from (tap one to make it the play's angle);
/// −1 s / +1 s / "here" move a play on every angle; "check these".
struct GameFilmScreen: View {
    /// The angle it opens on.
    let filmId: UUID
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var footage = AngleFootage()
    @State private var playback = ClipPlayback()
    @State private var sync = AngleSyncPlayback()
    @State private var selected: UUID?
    @State private var sideBySide = false
    @State private var athlete: UUID?
    @State private var openedReel: StudyReel?
    @State private var cuttingByHand = false
    @State private var makingCopies = false
    @State private var lineUpMessage: String?
    /// Where the next angle opens (the same moment) and whether it plays.
    @State private var pendingTime: Double?
    @State private var keepPlaying = true
    /// Take highlights out, several at once (18 Dec 2026).
    @State private var question: MediaRemoveQuestion?
    @State private var selecting = false
    @State private var selectedPlays: Set<String> = []

    private var opened: StudyFilm? { dataManager.studyFilm(filmId) }
    private var angles: [StudyFilm] {
        guard let opened else { return [] }
        guard let session = opened.game?.sessionId else { return [opened] }
        let all = dataManager.gameAngles(ofSession: session)
        return all.isEmpty ? [opened] : all
    }
    private var current: StudyFilm? {
        angles.first { $0.id == (selected ?? filmId) } ?? opened
    }
    private var canSideBySide: Bool { sizeClass == .regular && angles.count > 1 }

    var body: some View {
        Group {
            if let current {
                content(current)
            } else {
                Text(isChinese ? "录像已删除" : "This film was removed").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(current.map { dataManager.sessionFilmTitle($0, chinese: isChinese) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { moreMenu }
        }
        .navigationDestination(item: $openedReel) { reel in ReelScreen(reelId: reel.id) }
        .navigationDestination(isPresented: $cuttingByHand) { FilmCutScreen(filmId: selected ?? filmId) }
        .task(id: selected ?? filmId) { await loadCurrent() }
        .task {
            // Angles with no measured clock, or a clock the sound disagrees
            // with, line up by themselves once.
            guard let session = opened?.game?.sessionId, angles.count > 1 else { return }
            let said = await dataManager.lineUpBySound(session: session)
            if !said.isEmpty { lineUpMessage = said.joined(separator: " · ") }
        }
        .task(id: sideBySide ? (selected ?? filmId) : nil) { await followOthers() }
        .onDisappear {
            playback.stop()
            sync.stop()
        }
        .mediaRemoveDialog($question, dataManager: dataManager) { selectedPlays = []; selecting = false }
        .mediaUndoToast()
    }

    private var moreMenu: some View {
        Menu {
            Button { makeReel(replays: true) } label: {
                Label(isChinese ? "本节精彩集锦" : "Session highlights reel", systemImage: "film.stack")
            }
            .accessibilityIdentifier("gameFilm.reel")
            if angles.count > 1 {
                Button { makeReel(replays: false) } label: {
                    Label(isChinese ? "精彩集锦（不加回放）" : "Highlights reel without replays", systemImage: "film")
                }
            }
            Button { cuttingByHand = true } label: {
                Label(isChinese ? "手动剪辑" : "Cut by hand", systemImage: "scissors")
            }
            if current?.game?.settings.highlights == .copies {
                Button { makeCopies() } label: {
                    Label(isChinese ? "把片段存给学员" : "Save clips to athletes", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(makingCopies)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityIdentifier("gameFilm.more")
    }

    // MARK: Loading

    private func loadCurrent() async {
        guard let current, let asset = await footage.load(current) else { return }
        let time = pendingTime
        let playing = keepPlaying
        await playback.load(asset)
        if let time, GameAngles.covers(current, at: time) { playback.seek(to: time) }
        if !playing { playback.pause() }
        pendingTime = nil
        keepPlaying = true
    }

    private func followOthers() async {
        guard sideBySide, let current else { sync.stop(); return }
        var list: [(filmId: UUID, asset: AVAsset, delta: Double)] = []
        for other in angles where other.id != current.id {
            guard let asset = await footage.load(other) else { continue }
            list.append((other.id, asset, GameAngles.time(0, from: current, to: other)))
        }
        await sync.follow(playback, angles: list)
    }

    /// Shows another angle at the same moment.
    private func show(_ film: StudyFilm) {
        guard let current, film.id != current.id else { return }
        pendingTime = GameAngles.time(playback.time, from: current, to: film)
        keepPlaying = playback.isPlaying
        selected = film.id
    }

    // MARK: The page

    @ViewBuilder
    private func content(_ film: StudyFilm) -> some View {
        let games = dataManager.games(of: film)
        let events = film.game.map { GameHighlights.events($0, games: games) } ?? []
        let marks = events.filter { GameHighlights.inFilm($0, duration: film.duration) }.map(\.time)
        let checks = GameHighlights.checks(events, duration: film.duration)
        let plays = GameAngles.plays(angles).filter { athlete == nil || $0.players.contains(athlete!) }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if angles.count > 1 { angleBar(film) }
                pictures(film, marks: marks)
                if let lineUpMessage {
                    Text(lineUpMessage).font(.footnote).foregroundStyle(.secondary)
                }
                summary(film, events: events, games: games, plays: plays.count)
                athleteFilter(plays: GameAngles.plays(angles))
                let toCheck = events.filter { checks[$0.key] != nil }
                if !toCheck.isEmpty, athlete == nil {
                    sectionHeader(isChinese ? "检查一下 · \(toCheck.count)" : "CHECK THESE · \(toCheck.count)")
                    VStack(spacing: 0) {
                        ForEach(toCheck) { event in
                            checkRow(event, check: checks[event.key]!, film: film)
                            Divider().padding(.leading, 14)
                        }
                    }
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
                HStack {
                    sectionHeader(isChinese ? "精彩片段 · \(plays.count)" : "HIGHLIGHTS · \(plays.count)")
                    Spacer()
                    if !plays.isEmpty, let session = film.game?.sessionId {
                        if selecting {
                            Button(isChinese ? "全选" : "All") { selectedPlays = Set(plays.map(\.key)) }
                                .font(.subheadline.weight(.semibold))
                            Button(role: .destructive) {
                                question = MediaRemoveQuestion(
                                    picks: Set(selectedPlays.map { MediaPick.highlight(session: session, key: $0) }),
                                    from: isChinese ? "比赛录像" : "the game film")
                            } label: { Text(isChinese ? "移出 \(selectedPlays.count)" : "Remove \(selectedPlays.count)") }
                            .font(.subheadline.weight(.semibold))
                            .disabled(selectedPlays.isEmpty)
                            .accessibilityIdentifier("gameFilm.removeSelected")
                        }
                        Button(selecting ? (isChinese ? "取消" : "Cancel") : (isChinese ? "选择" : "Select")) {
                            selecting.toggle()
                            selectedPlays = []
                        }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("gameFilm.select")
                    }
                }
                if plays.isEmpty {
                    Text(isChinese ? "还没有精彩片段：进球、抢断和盖帽会自动剪成片段。"
                                   : "No highlights yet — baskets, steals and blocks logged during the games become clips by themselves.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(plays) { play in
                            playRow(play, current: film, games: games)
                            Divider().padding(.leading, 14)
                        }
                    }
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(16)
            .frame(maxWidth: sideBySide ? 1400 : 900)
            .frame(maxWidth: .infinity)
        }
        .filmRoomPage()
    }

    /// The angles: tap one to see it at the same moment; side by side.
    private func angleBar(_ film: StudyFilm) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(angles) { angle in
                    let label = angle.game?.cameraAngle.label(chinese: isChinese) ?? ""
                    let on = angle.id == film.id
                    Button { show(angle) } label: {
                        Label(label, systemImage: AnglePill.symbol(angle.game?.cameraAngle.mount ?? .tripod))
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(on ? Color.accentColor.opacity(0.22) : Color.filmCard, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("gameFilm.angle")
                }
                if canSideBySide {
                    Toggle(isOn: $sideBySide) {
                        Label(isChinese ? "并排看" : "Side by side", systemImage: "rectangle.split.2x1")
                    }
                    .toggleStyle(.button)
                    .accessibilityIdentifier("gameFilm.sideBySide")
                }
            }
        }
    }

    @ViewBuilder
    private func pictures(_ film: StudyFilm, marks: [Double]) -> some View {
        if let asset = footage.assets[film.id] {
            // One player whatever the layout: it stops its playback when its
            // view goes, so the other angles are added BESIDE it.
            HStack(alignment: .top, spacing: 10) {
                CoachingVideoPlayer(asset: asset, identifier: "gameFilm.player", playback: playback, marks: marks)
                    .frame(minHeight: sideBySide && canSideBySide ? 300 : 260)
                    .frame(maxWidth: .infinity)
                if sideBySide, canSideBySide {
                    VStack(spacing: 10) {
                        ForEach(sync.followers) { follower in
                            followerTile(follower)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: footage.missing.contains(film.id) ? "icloud.and.arrow.down" : "film")
                    .font(.largeTitle).foregroundStyle(.secondary)
                Text(footage.missing.contains(film.id)
                     ? (isChinese ? "录像还在从 \(film.game?.cameraName ?? "相机") 通过 iCloud 照片传来" : "The film is still on its way from \(film.game?.cameraName ?? "the camera") through iCloud Photos")
                     : (isChinese ? "正在打开录像…" : "Opening the film…"))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    /// Another angle beside the main one: tap to make it the main one; the
    /// line-up buttons move it against the game by tenths of a second.
    private func followerTile(_ follower: AngleSyncPlayback.Follower) -> some View {
        let film = angles.first { $0.id == follower.filmId }
        let covers = film.map { GameAngles.covers($0, at: playback.time + follower.delta) } ?? false
        return VStack(alignment: .leading, spacing: 6) {
            Button { if let film { show(film) } } label: {
                PlayerSurface(player: follower.playback.player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        if !covers {
                            Text(isChinese ? "这时还没开拍" : "Not rolling at this moment")
                                .font(.caption.weight(.semibold)).padding(8)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("gameFilm.follower")
            if let film { lineUpRow(film) }
        }
    }

    /// "Lined up by clock · −1 s −0.1 s +0.1 s +1 s" — moves that angle's
    /// whole film against the game (then its highlights follow).
    private func lineUpRow(_ film: StudyFilm) -> some View {
        HStack(spacing: 4) {
            Text(film.game?.cameraAngle.label(chinese: isChinese) ?? "")
                .font(.caption.weight(.semibold)).lineLimit(1)
            Text(lineUpWords(film.game)).font(.caption).foregroundStyle(film.game?.needsLineUp == true ? .orange : .secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            smallButton("−1s") { lineUp(film, by: -1) }
            smallButton("−0.1") { lineUp(film, by: -0.1) }
            smallButton("+0.1") { lineUp(film, by: 0.1) }
            smallButton("+1s") { lineUp(film, by: 1) }
        }
        .accessibilityIdentifier("gameFilm.lineUp")
    }

    private func lineUpWords(_ info: GameFilmInfo?) -> String {
        switch info?.alignedBy {
        case "sound": return isChinese ? "· 按声音对齐" : "· lined up by sound"
        case "hand": return isChinese ? "· 手动对齐" : "· lined up by hand"
        case "date": return isChinese ? "· 只按视频时间，请对齐" : "· by the video's date only — line it up"
        default: return isChinese ? "· 按时钟对齐" : "· lined up by the clock"
        }
    }

    /// Moves that angle's picture by `seconds` against the one on screen
    /// (−0.1 = it shows a tenth of a second earlier): its start on the clock
    /// moves the other way, and its highlights follow.
    private func lineUp(_ film: StudyFilm, by seconds: Double) {
        dataManager.lineUp(film: film.id, by: -seconds)
        Task { await followOthers() }
    }

    private func summary(_ film: StudyFilm, events: [GameFilmEvent], games: [SessionGame], plays: Int) -> some View {
        let inside = events.filter { GameHighlights.inFilm($0, duration: film.duration) }.count
        return HStack(spacing: 14) {
            stat(FilmStudy.length(film.duration), isChinese ? "时长" : "length")
            stat("\(games.filter { !($0.events ?? []).isEmpty }.count)", isChinese ? "场比赛" : "games")
            stat("\(inside)", isChinese ? "条记录" : "stats on film")
            stat("\(plays)", isChinese ? "个片段" : "highlights")
            if angles.count > 1 { stat("\(angles.count)", isChinese ? "个角度" : "angles") }
            Spacer()
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.title3.weight(.bold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func athleteFilter(plays: [GamePlay]) -> some View {
        let ids = Set(plays.flatMap(\.players))
        let people = ids.map { ($0, dataManager.shortName($0)) }.sorted { $0.1 < $1.1 }
        if !people.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(isChinese ? "全部" : "Everyone", on: athlete == nil) { athlete = nil }
                    ForEach(people, id: \.0) { id, name in
                        chip(name, on: athlete == id) { athlete = id }
                    }
                }
            }
            .accessibilityIdentifier("gameFilm.filter")
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(on ? Color.accentColor.opacity(0.2) : Color.filmCard, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text).font(.caption.weight(.heavy)).foregroundStyle(.secondary).padding(.top, 4)
    }

    // MARK: Plays

    private func playRow(_ play: GamePlay, current: StudyFilm, games: [SessionGame]) -> some View {
        let chosen = play.chosen
        let chosenFilm = angles.first { $0.id == chosen.filmId } ?? current
        let here = play.angle(in: current.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if selecting {
                    let on = selectedPlays.contains(play.key)
                    Button {
                        if on { selectedPlays.remove(play.key) } else { selectedPlays.insert(play.key) }
                    } label: {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(on ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("gameFilm.pick")
                }
                Button { watch(play, current: current) } label: {
                    HStack(spacing: 10) {
                        HighlightRowPicture(play: play)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(GameHighlights.title(of: chosen.cut, in: chosenFilm, games: games, chinese: isChinese, name: dataManager.shortName))
                                .font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text(FilmStudy.label(here?.cut.start ?? current.game?.filmTime(of: play.time) ?? 0) + " · "
                                 + (chosen.cut.edited == true ? (isChinese ? "已调整 · " : "Moved · ") : "") + ClipTime.label(chosen.cut.length))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("gameFilm.highlight")
                nudgeButtons(play, current: current)
                Menu {
                    Button(role: .destructive) {
                        if let session = current.game?.sessionId {
                            question = MediaRemoveQuestion(picks: [.highlight(session: session, key: play.key)],
                                                           from: isChinese ? "比赛录像" : "the game film")
                        }
                    } label: {
                        Label(angles.count > 1 ? (isChinese ? "从所有角度删掉这个片段" : "Take this highlight out of every angle")
                                               : (isChinese ? "删掉这个片段" : "Take this highlight out"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28)
                }
            }
            if angles.count > 1 { angleChips(play) }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }

    /// The angles a play was filmed from; the one it plays from is filled —
    /// tap another to make it the play's angle.
    private func angleChips(_ play: GamePlay) -> some View {
        let chosen = play.chosen.filmId
        return HStack(spacing: 6) {
            ForEach(play.angles, id: \.filmId) { angle in
                let on = angle.filmId == chosen
                Button {
                    dataManager.chooseAngle(play: play, film: on && play.picked ? nil : angle.filmId)
                } label: {
                    Text(angle.angle.label(chinese: isChinese))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(on ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("gameFilm.play.angle")
            }
            if play.picked {
                Text(isChinese ? "你选的" : "your pick").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 66)
    }

    private func nudgeButtons(_ play: GamePlay, current: StudyFilm) -> some View {
        HStack(spacing: 4) {
            smallButton("−1s") { dataManager.nudge(play: play, by: -1) }
            smallButton("+1s") { dataManager.nudge(play: play, by: 1) }
            smallButton(isChinese ? "此处" : "Here") { dataManager.place(play: play, inFilm: current.id, at: playback.time) }
                .disabled(footage.assets[current.id] == nil || play.angle(in: current.id) == nil)
        }
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.caption.weight(.semibold)).monospacedDigit()
                .padding(.horizontal, 7).padding(.vertical, 5)
                .background(Color.secondary.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func checkRow(_ event: GameFilmEvent, check: GameHighlights.Check, film: StudyFilm) -> some View {
        let play = GameAngles.plays(angles).first { p in
            guard let here = p.angle(in: film.id) else { return false }
            return here.cut.event == event.key || (here.cut.start <= event.time && here.cut.end >= event.time)
        }
        return HStack(spacing: 10) {
            Button {
                if GameHighlights.inFilm(event, duration: film.duration) {
                    playback.seek(to: max(0, event.time - (film.game?.settings.lead ?? 12)))
                    playback.play()
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(GameHighlights.describe(event.action, chinese: isChinese, name: dataManager.shortName))
                        .font(.subheadline.weight(.semibold))
                    Text(GameHighlights.checkText(check, chinese: isChinese) + " · " + FilmStudy.label(event.time))
                        .font(.caption).foregroundStyle(.orange)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let play { nudgeButtons(play, current: film) }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .accessibilityIdentifier("gameFilm.check")
    }

    /// Plays a play: in the angle on screen when it filmed it, else in the
    /// play's own angle.
    private func watch(_ play: GamePlay, current: StudyFilm) {
        if let here = play.angle(in: current.id) {
            playback.seek(to: here.cut.start)
            playback.play()
        } else if let film = angles.first(where: { $0.id == play.chosen.filmId }) {
            pendingTime = play.chosen.cut.start
            keepPlaying = true
            selected = film.id
        }
    }

    private func makeReel(replays: Bool) {
        guard let session = current?.game?.sessionId,
              let id = dataManager.makeSessionReel(session: session, replays: replays, chinese: isChinese),
              let reel = dataManager.studyReel(id) else { return }
        openedReel = reel
    }

    private func makeCopies() {
        guard let session = current?.game?.sessionId else { return }
        makingCopies = true
        Task {
            await dataManager.makeGameCopies(session: session)
            makingCopies = false
        }
    }
}

/// An athlete's game highlights (profile, Quick Peep): the latest game with
/// plays of theirs, each once, played from its angle; a reel to share.
struct GameHighlightsCard: View {
    let student: Student
    /// Inside the athlete's Media card (19 Dec 2026, Luther: "Media & Game
    /// highlights should be one"): a strip of pictures under a small heading,
    /// no card of its own.
    var embedded = false
    @EnvironmentObject var dataManager: DataManager
    @State private var playing: PlayingClip?
    @State private var exportReel: StudyReel?
    @State private var question: MediaRemoveQuestion?

    struct PlayingClip: Identifiable {
        let play: GamePlay
        let films: [StudyFilm]
        var id: String { play.key }
    }

    /// Sessions with game film, newest first, and this athlete's plays there.
    private var sessions: [(session: UUID, films: [StudyFilm], plays: [GamePlay])] {
        let ids = Set(dataManager.studyFilms.compactMap { $0.game?.sessionId })
        var out: [(session: UUID, films: [StudyFilm], plays: [GamePlay])] = []
        for id in ids {
            let films = dataManager.gameAngles(ofSession: id)
            let plays = GameAngles.plays(of: student.id, in: GameAngles.plays(films))
            if !plays.isEmpty { out.append((id, films, plays)) }
        }
        return out.sorted { ($0.plays.first?.time ?? .distantPast) > ($1.plays.first?.time ?? .distantPast) }
    }

    var body: some View {
        let all = sessions
        if embedded, let latest = all.first, let first = latest.films.first {
            strip(latest, first: first, count: all.count)
        } else if let latest = all.first, let first = latest.films.first {
            let games = dataManager.games(of: first)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(isChinese ? "比赛精彩片段" : "Game highlights", systemImage: "film.stack")
                        .font(.headline)
                    Spacer()
                    Button {
                        if let id = dataManager.makeAthleteReel(athlete: student, session: latest.session, chinese: isChinese),
                           let reel = dataManager.studyReel(id) { exportReel = reel }
                    } label: {
                        Label(isChinese ? "分享集锦" : "Share reel", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("athlete.highlights.share")
                }
                Text(dataManager.sessionFilmTitle(first, chinese: isChinese) + " · "
                     + (isChinese ? "\(latest.plays.count) 个片段" : "\(latest.plays.count) clip\(latest.plays.count == 1 ? "" : "s")")
                     + (latest.films.count > 1 ? (isChinese ? " · \(latest.films.count) 个角度" : " · \(latest.films.count) angles") : "")
                     + (all.count > 1 ? (isChinese ? " · 共 \(all.count) 场" : " · \(all.count) games filmed") : ""))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(latest.plays.prefix(6)) { play in
                    let film = latest.films.first { $0.id == play.chosen.filmId } ?? first
                    Button { playing = PlayingClip(play: play, films: latest.films) } label: {
                        HStack(spacing: 10) {
                            HighlightRowPicture(play: play, width: 56, height: 32)
                            Text(GameHighlights.title(of: play.chosen.cut, in: film, games: games, chinese: isChinese, name: dataManager.shortName))
                                .font(.subheadline).lineLimit(2)
                            Spacer()
                            if play.angles.count > 1 {
                                Image(systemName: "video.badge.plus").font(.caption).foregroundStyle(.secondary)
                            }
                            Text(ClipTime.label(play.chosen.cut.length)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            question = MediaRemoveQuestion(picks: [.highlight(session: latest.session, key: play.key)],
                                                           from: isChinese ? "比赛录像" : "the game film")
                        } label: {
                            Label(isChinese ? "从比赛录像移出…" : "Remove from the Game Film…", systemImage: "minus.circle")
                        }
                    }
                }
                if !dataManager.mayPublishMedia(for: student.id) {
                    Text(isChinese ? "没有媒体发布许可：集锦只发给家人。" : "No media consent on record — share the reel with the family only.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(16)
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18))
            .accessibilityIdentifier("athlete.highlights")
            .sheet(item: $playing) { clip in GameClipSheet(play: clip.play, films: clip.films).environmentObject(dataManager) }
            .sheet(item: $exportReel) { reel in ReelExportSheet(reelId: reel.id).environmentObject(dataManager) }
            .mediaRemoveDialog($question, dataManager: dataManager)
        }
    }
}

extension GameHighlightsCard {
    /// The embedded strip: the latest filmed game's plays as pictures.
    @ViewBuilder
    func strip(_ latest: (session: UUID, films: [StudyFilm], plays: [GamePlay]), first: StudyFilm, count: Int) -> some View {
        let games = dataManager.games(of: first)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(isChinese ? "比赛精彩片段" : "Game highlights")
                        .font(.subheadline.weight(.semibold))
                    Text(dataManager.sessionFilmTitle(first, chinese: isChinese) + " · "
                         + (isChinese ? "\(latest.plays.count) 个片段" : "\(latest.plays.count) clip\(latest.plays.count == 1 ? "" : "s")")
                         + (count > 1 ? (isChinese ? " · 共 \(count) 场" : " · \(count) games filmed") : ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button {
                    if let id = dataManager.makeAthleteReel(athlete: student, session: latest.session, chinese: isChinese),
                       let reel = dataManager.studyReel(id) { exportReel = reel }
                } label: {
                    Label(isChinese ? "分享集锦" : "Share reel", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("athlete.highlights.share")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(latest.plays) { play in
                        let film = latest.films.first { $0.id == play.chosen.filmId } ?? first
                        Button { playing = PlayingClip(play: play, films: latest.films) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HighlightPicture(play: play)
                                    .frame(width: 132, height: 76)
                                    .overlay {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                            .shadow(color: .black.opacity(0.5), radius: 2)
                                    }
                                    .overlay(alignment: .bottomTrailing) {
                                        Text(ClipTime.label(play.chosen.cut.length))
                                            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                                            .padding(.horizontal, 5).padding(.vertical, 1)
                                            .background(Capsule().fill(.black.opacity(0.55))).padding(4)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(GameHighlights.title(of: play.chosen.cut, in: film, games: games, chinese: isChinese, name: dataManager.shortName))
                                    .font(.caption).foregroundStyle(.primary).lineLimit(2)
                                    .frame(width: 132, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                question = MediaRemoveQuestion(picks: [.highlight(session: latest.session, key: play.key)],
                                                               from: isChinese ? "比赛录像" : "the game film")
                            } label: {
                                Label(isChinese ? "从比赛录像移出…" : "Remove from the Game Film…", systemImage: "minus.circle")
                            }
                        }
                    }
                }
            }
            if !dataManager.mayPublishMedia(for: student.id) {
                Text(isChinese ? "没有媒体发布许可：集锦只发给家人。" : "No media consent on record — share the reel with the family only.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athlete.highlights")
        .sheet(item: $playing) { clip in GameClipSheet(play: clip.play, films: clip.films).environmentObject(dataManager) }
        .sheet(item: $exportReel) { reel in ReelExportSheet(reelId: reel.id).environmentObject(dataManager) }
        .mediaRemoveDialog($question, dataManager: dataManager)
    }

    /// Whether the athlete has any filmed highlight (the Media card's empty words).
    static func has(_ student: Student, dataManager: DataManager) -> Bool {
        let ids = Set(dataManager.studyFilms.compactMap { $0.game?.sessionId })
        return ids.contains { !GameAngles.plays(of: student.id, in: dataManager.gamePlays(ofSession: $0)).isEmpty }
    }
}

/// One highlight, played from the film (nothing copied) — from its angle,
/// with the others a tap away.
struct GameClipSheet: View {
    let play: GamePlay
    let films: [StudyFilm]
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var footage = AngleFootage()
    @State private var playback = ClipPlayback()
    @State private var angle: UUID?

    private var shown: GamePlay.Angle { play.angles.first { $0.filmId == angle } ?? play.chosen }
    private var film: StudyFilm? { films.first { $0.id == shown.filmId } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if play.angles.count > 1 {
                    Picker(isChinese ? "角度" : "Angle", selection: Binding(get: { shown.filmId }, set: { angle = $0 })) {
                        ForEach(play.angles, id: \.filmId) { a in
                            Text(a.angle.label(chinese: isChinese)).tag(a.filmId)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("gameClip.angle")
                }
                if let film, let asset = footage.assets[film.id] {
                    CoachingVideoPlayer(asset: asset, identifier: "gameClip.player", playback: playback,
                                        trim: ClipTrim(start: shown.cut.start, end: shown.cut.end))
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                    if let film, footage.missing.contains(film.id) {
                        Text(isChinese ? "录像还没通过 iCloud 照片传到这台设备" : "The film has not reached this device through iCloud Photos yet")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle(film.map { GameHighlights.title(of: shown.cut, in: $0, games: dataManager.games(of: $0), chinese: isChinese,
                                                             name: dataManager.shortName) } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            .task(id: shown.filmId) {
                guard let film, let asset = await footage.load(film) else { return }
                await playback.load(asset, trim: ClipTrim(start: shown.cut.start, end: shown.cut.end))
            }
            .onDisappear { playback.stop() }
        }
    }
}
