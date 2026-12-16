import SwiftUI
import AVFoundation

// GAME FILM ON SCREEN (17 Dec 2026 — Models/GameFilm.swift,
// Services/GameHighlights.swift):
// · GameFilmScreen — the film with every logged stat as a mark on its scrub
//   bar, the highlights (tap one to watch it; −1 s / +1 s / "here" to move it;
//   take it out), "check these", the session's highlight reel.
// · SessionGameFilmsSection — the session's game films on its Games tab.
// · GameHighlightsCard — an athlete's highlights (profile, Quick Peep).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// Loads a film's footage from Photos (iCloud Photos may still be bringing it).
@MainActor
@Observable
final class GameFilmFootage {
    private(set) var asset: AVAsset?
    private(set) var missing = false

    func load(_ media: VaultPhoto) async {
        guard asset == nil else { return }
        guard await PhotoVault.requestAccess(), let found = PhotoVault.assets(for: [media]).first?.asset,
              let loaded = await VideoPost.asset(for: found) else {
            missing = true
            return
        }
        missing = false
        asset = loaded
    }
}

struct GameFilmScreen: View {
    let filmId: UUID
    @EnvironmentObject var dataManager: DataManager
    @State private var footage = GameFilmFootage()
    @State private var playback = ClipPlayback()
    @State private var athlete: UUID?
    @State private var openedReel: StudyReel?
    @State private var cuttingByHand = false
    @State private var makingCopies = false

    private var film: StudyFilm? { dataManager.studyFilm(filmId) }

    var body: some View {
        Group {
            if let film {
                content(film)
            } else {
                Text(isChinese ? "录像已删除" : "This film was removed").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(film?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { makeReel() } label: {
                        Label(isChinese ? "本节精彩集锦" : "Session highlights reel", systemImage: "film.stack")
                    }
                    .accessibilityIdentifier("gameFilm.reel")
                    Button { cuttingByHand = true } label: {
                        Label(isChinese ? "手动剪辑" : "Cut by hand", systemImage: "scissors")
                    }
                    if film?.game?.settings.highlights == .copies {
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
        }
        .navigationDestination(item: $openedReel) { reel in ReelScreen(reelId: reel.id) }
        .navigationDestination(isPresented: $cuttingByHand) { FilmCutScreen(filmId: filmId) }
        .task {
            if let film { await footage.load(film.media) }
            if let asset = footage.asset { await playback.load(asset) }
        }
        .onDisappear { playback.stop() }
    }

    @ViewBuilder
    private func content(_ film: StudyFilm) -> some View {
        let games = dataManager.games(of: film)
        let events = film.game.map { GameHighlights.events($0, games: games) } ?? []
        let marks = events.filter { GameHighlights.inFilm($0, duration: film.duration) }.map(\.time)
        let checks = GameHighlights.checks(events, duration: film.duration)
        let cuts = film.cuts.filter(\.isAuto).filter { athlete == nil || ($0.players ?? []).contains(athlete!) }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Group {
                    if let asset = footage.asset {
                        CoachingVideoPlayer(asset: asset, identifier: "gameFilm.player", playback: playback, marks: marks)
                            .frame(minHeight: 260)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: footage.missing ? "icloud.and.arrow.down" : "film")
                                .font(.largeTitle).foregroundStyle(.secondary)
                            Text(footage.missing
                                 ? (isChinese ? "录像还在从 \(film.game?.cameraName ?? "相机") 通过 iCloud 照片传来" : "The film is still on its way from \(film.game?.cameraName ?? "the camera") through iCloud Photos")
                                 : (isChinese ? "正在打开录像…" : "Opening the film…"))
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 220)
                        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                summary(film, events: events, games: games)
                athleteFilter(film)
                let toCheck = events.filter { checks[$0.key] != nil }
                if !toCheck.isEmpty, athlete == nil {
                    sectionHeader(isChinese ? "检查一下 · \(toCheck.count)" : "CHECK THESE · \(toCheck.count)")
                    VStack(spacing: 0) {
                        ForEach(toCheck) { event in
                            checkRow(event, check: checks[event.key]!, film: film, games: games)
                            Divider().padding(.leading, 14)
                        }
                    }
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
                sectionHeader(isChinese ? "精彩片段 · \(cuts.count)" : "HIGHLIGHTS · \(cuts.count)")
                if cuts.isEmpty {
                    Text(isChinese ? "还没有精彩片段：进球、抢断和盖帽会自动剪成片段。"
                                   : "No highlights yet — baskets, steals and blocks logged during the games become clips by themselves.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(cuts) { cut in
                            highlightRow(cut, film: film, games: games)
                            Divider().padding(.leading, 14)
                        }
                    }
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(16)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .filmRoomPage()
    }

    private func summary(_ film: StudyFilm, events: [GameFilmEvent], games: [SessionGame]) -> some View {
        let inside = events.filter { GameHighlights.inFilm($0, duration: film.duration) }.count
        return HStack(spacing: 14) {
            stat(FilmStudy.length(film.duration), isChinese ? "时长" : "length")
            stat("\(games.filter { !($0.events ?? []).isEmpty }.count)", isChinese ? "场比赛" : "games")
            stat("\(inside)", isChinese ? "条记录" : "stats on film")
            stat("\(film.cuts.filter(\.isAuto).count)", isChinese ? "个片段" : "highlights")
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
    private func athleteFilter(_ film: StudyFilm) -> some View {
        let ids = Set(film.cuts.filter(\.isAuto).flatMap { $0.players ?? [] })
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

    private func highlightRow(_ cut: FilmCut, film: StudyFilm, games: [SessionGame]) -> some View {
        HStack(spacing: 10) {
            Button { watch(cut) } label: {
                HStack(spacing: 10) {
                    Text(FilmStudy.label(cut.start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(GameHighlights.title(of: cut, in: film, games: games, chinese: isChinese, name: dataManager.shortName))
                            .font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text((cut.edited == true ? (isChinese ? "已调整 · " : "Moved · ") : "") + ClipTime.label(cut.length))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("gameFilm.highlight")
            nudgeButtons(cut, film: film)
            Menu {
                Button(role: .destructive) { dataManager.hideHighlight(cut: cut.id, in: film.id) } label: {
                    Label(isChinese ? "删掉这个片段" : "Take this highlight out", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }

    private func nudgeButtons(_ cut: FilmCut, film: StudyFilm) -> some View {
        HStack(spacing: 4) {
            smallButton("−1s") { dataManager.nudge(cut: cut.id, in: film.id, by: -1) }
            smallButton("+1s") { dataManager.nudge(cut: cut.id, in: film.id, by: 1) }
            smallButton(isChinese ? "此处" : "Here") { dataManager.place(cut: cut.id, in: film.id, at: playback.time) }
                .disabled(footage.asset == nil)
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

    private func checkRow(_ event: GameFilmEvent, check: GameHighlights.Check, film: StudyFilm,
                          games: [SessionGame]) -> some View {
        let cut = film.cuts.first { $0.isAuto && $0.event == event.key }
            ?? film.cuts.first { $0.isAuto && $0.start <= event.time && $0.end >= event.time }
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
            if let cut { nudgeButtons(cut, film: film) }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .accessibilityIdentifier("gameFilm.check")
    }

    private func watch(_ cut: FilmCut) {
        playback.seek(to: cut.start)
        playback.play()
    }

    private func makeReel() {
        guard let id = dataManager.makeSessionReel(film: filmId, chinese: isChinese),
              let reel = dataManager.studyReel(id) else { return }
        openedReel = reel
    }

    private func makeCopies() {
        makingCopies = true
        Task {
            await dataManager.makeGameCopies(film: filmId)
            makingCopies = false
        }
    }
}

/// The session's game films, on its Games tab.
struct SessionGameFilmsSection: View {
    let sessionId: UUID
    @EnvironmentObject var dataManager: DataManager
    @State private var opened: StudyFilm?

    var body: some View {
        let films = dataManager.gameFilms(ofSession: sessionId)
        if !films.isEmpty {
            VStack(spacing: 8) {
                ForEach(films) { film in
                    Button { opened = film } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "film.fill").font(.title3).foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isChinese ? "比赛录像" : "Game film").font(.subheadline.weight(.semibold))
                                Text("\(FilmStudy.length(film.duration)) · " + (isChinese ? "\(film.cuts.filter(\.isAuto).count) 个精彩片段" : "\(film.cuts.filter(\.isAuto).count) highlights"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("games.film")
                }
            }
            .sheet(item: $opened) { film in
                NavigationStack {
                    GameFilmScreen(filmId: film.id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(isChinese ? "完成" : "Done") { opened = nil }
                            }
                        }
                }
                .environmentObject(dataManager)
            }
        }
    }
}

/// An athlete's game highlights (profile, Quick Peep): the latest game film
/// that has some, the clips, and a reel to share.
struct GameHighlightsCard: View {
    let student: Student
    @EnvironmentObject var dataManager: DataManager
    @State private var playing: PlayingClip?
    @State private var exportReel: StudyReel?

    struct PlayingClip: Identifiable {
        let film: StudyFilm
        let cut: FilmCut
        var id: UUID { cut.id }
    }

    var body: some View {
        let films = dataManager.studyFilms.filter { $0.game != nil && !GameHighlights.cuts(of: student.id, in: $0).isEmpty }
        if let film = films.first {
            let cuts = GameHighlights.cuts(of: student.id, in: film)
            let games = dataManager.games(of: film)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(isChinese ? "比赛精彩片段" : "Game highlights", systemImage: "film.stack")
                        .font(.headline)
                    Spacer()
                    Button {
                        if let id = dataManager.makeAthleteReel(athlete: student, film: film.id, chinese: isChinese),
                           let reel = dataManager.studyReel(id) { exportReel = reel }
                    } label: {
                        Label(isChinese ? "分享集锦" : "Share reel", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("athlete.highlights.share")
                }
                Text(film.title + " · " + (isChinese ? "\(cuts.count) 个片段" : "\(cuts.count) clip\(cuts.count == 1 ? "" : "s")")
                     + (films.count > 1 ? (isChinese ? " · 共 \(films.count) 场录像" : " · \(films.count) game films") : ""))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(cuts.prefix(6)) { cut in
                    Button { playing = PlayingClip(film: film, cut: cut) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(.orange)
                            Text(GameHighlights.title(of: cut, in: film, games: games, chinese: isChinese, name: dataManager.shortName))
                                .font(.subheadline).lineLimit(2)
                            Spacer()
                            Text(ClipTime.label(cut.length)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if !dataManager.mayPublishMedia(for: student.id) {
                    Text(isChinese ? "没有媒体发布许可：集锦只发给家人。" : "No media consent on record — share the reel with the family only.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(16)
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18))
            .accessibilityIdentifier("athlete.highlights")
            .sheet(item: $playing) { clip in GameClipSheet(film: clip.film, cut: clip.cut).environmentObject(dataManager) }
            .sheet(item: $exportReel) { reel in ReelExportSheet(reelId: reel.id).environmentObject(dataManager) }
        }
    }
}

/// One highlight, played from the film (nothing copied).
struct GameClipSheet: View {
    let film: StudyFilm
    let cut: FilmCut
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var footage = GameFilmFootage()
    @State private var playback = ClipPlayback()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let asset = footage.asset {
                    CoachingVideoPlayer(asset: asset, identifier: "gameClip.player", playback: playback,
                                        trim: ClipTrim(start: cut.start, end: cut.end))
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                    if footage.missing {
                        Text(isChinese ? "录像还没通过 iCloud 照片传到这台设备" : "The film has not reached this device through iCloud Photos yet")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle(GameHighlights.title(of: cut, in: film, games: dataManager.games(of: film), chinese: isChinese,
                                                  name: dataManager.shortName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            .task {
                await footage.load(film.media)
                if let asset = footage.asset { await playback.load(asset, trim: ClipTrim(start: cut.start, end: cut.end)) }
            }
            .onDisappear { playback.stop() }
        }
    }
}
