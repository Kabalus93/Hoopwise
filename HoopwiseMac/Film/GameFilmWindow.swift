import SwiftUI
import AVFoundation

// A SESSION'S GAME FILM ON THE MAC, in its own window (17 Dec 2026 — the game
// camera and multicam; Services/GameAngles.swift). Every angle that filmed
// the game: the angle bar (tap one to make it the main picture, at the same
// moment), SIDE BY SIDE by default when there are several (the others follow
// the main one — AngleSyncPlayback — each with its line-up buttons), every
// logged stat a mark on the scrub bar. The inspector: the highlights once per
// play with the angles it was filmed from (a chip makes it the play's angle),
// −1 s / +1 s / Here (move it on every angle), take it out; the reels; Cut by
// hand opens the cutting window on the main angle.
struct GameFilmTarget: Codable, Hashable {
    static let windowId = "gameFilm"
    var session: UUID
    /// The angle it opens on.
    var film: UUID?
}

struct GameFilmWindow: View {
    static let id = GameFilmTarget.windowId
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let target: GameFilmTarget

    @State private var footage = AngleFootage()
    @State private var playback = ClipPlayback()
    @State private var sync = AngleSyncPlayback()
    @State private var selected: UUID?
    @State private var sideBySide = true
    @State private var athlete: UUID?
    @State private var pendingTime: Double?
    @State private var keepPlaying = true
    @State private var message: String?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var angles: [StudyFilm] { data.gameAngles(ofSession: target.session) }
    private var current: StudyFilm? { angles.first { $0.id == (selected ?? target.film) } ?? angles.first }

    var body: some View {
        Group {
            if let current {
                HSplitView {
                    stage(current).frame(minWidth: 700, maxWidth: .infinity, maxHeight: .infinity)
                    inspector(current).frame(minWidth: 340, idealWidth: 380, maxWidth: 460)
                }
            } else {
                ContentUnavailableView(tr("No Game Film", "没有比赛录像"), systemImage: "film")
            }
        }
        .frame(minWidth: 1080, minHeight: 680)
        .navigationTitle(current.map { data.sessionFilmTitle($0, chinese: zh) } ?? tr("Game Film", "比赛录像"))
        .task(id: current?.id) { await loadCurrent() }
        .task(id: sideBySide ? current?.id : nil) { await followOthers() }
        .task {
            guard angles.count > 1 else { return }
            let said = await data.lineUpBySound(session: target.session)
            if !said.isEmpty { message = said.joined(separator: " · ") }
        }
        .onDisappear {
            playback.stop()
            sync.stop()
        }
    }

    // MARK: Loading

    private func loadCurrent() async {
        guard let current, let asset = await footage.load(current) else { return }
        let time = pendingTime ?? (current.cuts.first(where: \.isAuto).map(\.start) ?? 0)
        let playing = keepPlaying
        await playback.load(asset)
        if GameAngles.covers(current, at: time) { playback.seek(to: time) }
        if !playing || pendingTime == nil { playback.pause() }
        pendingTime = nil
        keepPlaying = true
    }

    private func followOthers() async {
        guard sideBySide, let current, angles.count > 1 else { sync.stop(); return }
        var list: [(filmId: UUID, asset: AVAsset, delta: Double)] = []
        for other in angles where other.id != current.id {
            guard let asset = await footage.load(other) else { continue }
            list.append((other.id, asset, GameAngles.time(0, from: current, to: other)))
        }
        await sync.follow(playback, angles: list)
    }

    private func show(_ film: StudyFilm) {
        guard let current, film.id != current.id else { return }
        pendingTime = GameAngles.time(playback.time, from: current, to: film)
        keepPlaying = playback.isPlaying
        selected = film.id
    }

    // MARK: The stage

    private func stage(_ film: StudyFilm) -> some View {
        let games = data.games(of: film)
        let marks = film.game.map { info in
            GameHighlights.events(info, games: games).filter { GameHighlights.inFilm($0, duration: film.duration) }.map(\.time)
        } ?? []
        return VStack(alignment: .leading, spacing: 10) {
            if angles.count > 1 { angleBar(film) }
            if footage.assets[film.id] != nil {
                // One player whatever the layout; the other angles beside it.
                HStack(alignment: .top, spacing: 10) {
                    CoachingPlayer(playback: playback, marks: marks)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if sideBySide, angles.count > 1 {
                        VStack(spacing: 10) {
                            ForEach(sync.followers) { follower in followerTile(follower) }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                ContentUnavailableView(footage.missing.contains(film.id)
                                       ? tr("Still on Its Way Through iCloud Photos", "录像还在通过 iCloud 照片传来")
                                       : tr("Opening the Film…", "正在打开录像…"),
                                       systemImage: footage.missing.contains(film.id) ? "icloud.and.arrow.down" : "film")
            }
            if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
        }
        .padding(14)
    }

    private func angleBar(_ film: StudyFilm) -> some View {
        HStack(spacing: 8) {
            ForEach(angles) { angle in
                let on = angle.id == film.id
                Button { show(angle) } label: {
                    Text(angle.game?.cameraAngle.label(chinese: zh) ?? "")
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(on ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Toggle(tr("Side by Side", "并排看"), isOn: $sideBySide).toggleStyle(.switch)
        }
    }

    private func followerTile(_ follower: AngleSyncPlayback.Follower) -> some View {
        let film = angles.first { $0.id == follower.filmId }
        let covers = film.map { GameAngles.covers($0, at: playback.time + follower.delta) } ?? false
        return VStack(alignment: .leading, spacing: 6) {
            PlayerSurface(player: follower.playback.player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if !covers {
                        Text(tr("Not rolling at this moment", "这时还没开拍"))
                            .font(.caption.weight(.semibold)).padding(8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .onTapGesture { if let film { show(film) } }
                .help(tr("Make this the main angle", "设为主画面"))
            if let film {
                HStack(spacing: 4) {
                    Text(film.game?.cameraAngle.label(chinese: zh) ?? "").font(.caption.weight(.semibold))
                    Text(words(film.game)).font(.caption)
                        .foregroundStyle(film.game?.needsLineUp == true ? .orange : .secondary)
                    Spacer()
                    ForEach([-1.0, -0.1, 0.1, 1.0], id: \.self) { step in
                        Button(step.magnitude >= 1 ? String(format: "%+.0fs", step) : String(format: "%+.1f", step)) {
                            data.lineUp(film: film.id, by: -step)
                            Task { await followOthers() }
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func words(_ info: GameFilmInfo?) -> String {
        switch info?.alignedBy {
        case "sound": return tr("· lined up by sound", "· 按声音对齐")
        case "hand": return tr("· lined up by hand", "· 手动对齐")
        case "date": return tr("· by the video's date only — line it up", "· 只按视频时间，请对齐")
        default: return tr("· lined up by the clock", "· 按时钟对齐")
        }
    }

    // MARK: The inspector

    private func inspector(_ film: StudyFilm) -> some View {
        let games = data.games(of: film)
        let all = GameAngles.plays(angles)
        let plays = all.filter { athlete == nil || $0.players.contains(athlete!) }
        let people = Set(all.flatMap(\.players)).map { ($0, data.shortName($0)) }.sorted { $0.1 < $1.1 }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Highlights · \(plays.count)", "精彩片段 · \(plays.count)")).font(.headline)
                Spacer()
                Menu {
                    Button(tr("Session Highlights Reel", "本节精彩集锦")) { reel(replays: true) }
                    if angles.count > 1 { Button(tr("Reel Without Replays", "集锦（不加回放）")) { reel(replays: false) } }
                    Button(tr("Cut by Hand…", "手动剪辑…")) {
                        openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: film.id, startAt: playback.time))
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
            }
            Picker(tr("Athlete", "学员"), selection: $athlete) {
                Text(tr("Everyone", "全部")).tag(UUID?.none)
                ForEach(people, id: \.0) { id, name in Text(name).tag(UUID?.some(id)) }
            }
            List {
                ForEach(plays) { play in playRow(play, film: film, games: games) }
            }
            .listStyle(.inset)
        }
        .padding(12)
    }

    private func playRow(_ play: GamePlay, film: StudyFilm, games: [SessionGame]) -> some View {
        let chosen = play.chosen
        let chosenFilm = angles.first { $0.id == chosen.filmId } ?? film
        return VStack(alignment: .leading, spacing: 4) {
            Button { watch(play, film: film) } label: {
                HStack {
                    Text(FilmStudy.label(play.angle(in: film.id)?.cut.start ?? film.game?.filmTime(of: play.time) ?? 0))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                    Text(GameHighlights.title(of: chosen.cut, in: chosenFilm, games: games, chinese: zh, name: data.shortName))
                        .lineLimit(2)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 4) {
                if angles.count > 1 {
                    ForEach(play.angles, id: \.filmId) { angle in
                        let on = angle.filmId == chosen.filmId
                        Button(angle.angle.label(chinese: zh)) {
                            data.chooseAngle(play: play, film: on && play.picked ? nil : angle.filmId)
                        }
                        .controlSize(.small)
                        .tint(on ? .accentColor : .secondary)
                    }
                }
                Spacer()
                Button("−1s") { data.nudge(play: play, by: -1) }.controlSize(.small)
                Button("+1s") { data.nudge(play: play, by: 1) }.controlSize(.small)
                Button(tr("Here", "此处")) { data.place(play: play, inFilm: film.id, at: playback.time) }
                    .controlSize(.small)
                    .disabled(play.angle(in: film.id) == nil)
                Button { data.hide(play: play) } label: { Image(systemName: "trash") }
                    .controlSize(.small)
                    .help(tr("Take this highlight out", "删掉这个片段"))
            }
        }
        .padding(.vertical, 3)
    }

    private func watch(_ play: GamePlay, film: StudyFilm) {
        if let here = play.angle(in: film.id) {
            playback.seek(to: here.cut.start)
            playback.play()
        } else if let other = angles.first(where: { $0.id == play.chosen.filmId }) {
            pendingTime = play.chosen.cut.start
            keepPlaying = true
            selected = other.id
        }
    }

    private func reel(replays: Bool) {
        if let id = data.makeSessionReel(session: target.session, replays: replays, chinese: zh) {
            openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: id))
        }
    }
}
