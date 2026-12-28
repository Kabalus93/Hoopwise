import SwiftUI
import Photos
import AVFoundation

nonisolated enum AthleteVideoType: CaseIterable, Hashable {
    case all, scoring, assists, stocks, other

    func matches(_ kinds: Set<HighlightKind>) -> Bool {
        switch self {
        case .all: true
        case .scoring: kinds.contains(.scoring)
        case .assists: kinds.contains(.assists)
        case .stocks: !kinds.isDisjoint(with: [.steals, .blocks])
        case .other: kinds.isEmpty || kinds.contains(.moves)
        }
    }

    func title(_ zh: Bool) -> String {
        switch self {
        case .all: zh ? "全部" : "All"
        case .scoring: zh ? "得分" : "Scoring"
        case .assists: zh ? "助攻" : "Assists"
        case .stocks: zh ? "抢断和盖帽" : "Stocks"
        case .other: zh ? "其他" : "Other"
        }
    }
}

private struct AthleteVideo: Identifiable {
    enum Source {
        case photos(VaultPhoto, PHAsset)
        case play(GamePlay, StudyFilm, UUID?)
    }
    let id: UUID
    let source: Source
    let title: String
    let date: Date
    let duration: Double
    let kinds: Set<HighlightKind>
    let gameID: UUID?

    var sessionID: UUID? {
        switch source {
        case .photos(let entry, _): entry.sessionId
        case .play(_, _, let session): session
        }
    }
}

struct AthleteVideoLibrary {
    fileprivate var items: [AthleteVideo] = []
    fileprivate var sessions: [(id: UUID, name: String, date: Date)] = []
    var isEmpty: Bool { items.isEmpty }

    init(student: Student, data: DataManager, resolved: [(entry: VaultPhoto, asset: PHAsset)]) {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        var copies: [VaultPhoto] = []
        let groups = Dictionary(grouping: data.studyFilms, by: { $0.game?.sessionId })
        var included = Set<UUID>()
        for (key, group) in groups {
            guard let session = key else { continue }
            let films = GameAngles.films(group, session: session)
            let plays = GameAngles.plays(of: student.id, in: GameAngles.plays(films))
                .filter { $0.chosen.cut.review == nil }
            guard let first = films.first, let date = plays.first?.time else { continue }
            sessions.append((session, data.sessionFilmTitle(first, chinese: zh), date))
            let games = data.games(of: first)
            let index = HighlightIndex(films: films, games: games)
            let gameIDs = Dictionary(games.flatMap { game in
                (game.events ?? []).map { ($0.basketId.uuidString, game.id) }
            }, uniquingKeysWith: { first, _ in first })
            for play in plays {
                let cut = play.chosen.cut
                guard let film = films.first(where: { $0.id == play.chosen.filmId }) else { continue }
                included.formUnion(play.angles.map { $0.cut.id })
                copies += play.angles.flatMap { angle in
                    angle.cut.tags.filter { $0.kind == .athlete && $0.uuid == student.id }.compactMap(\.copy)
                }
                items.append(AthleteVideo(id: cut.id, source: .play(play, film, session),
                    title: index.title(cut, chinese: zh, name: data.shortName),
                    date: play.time, duration: cut.length, kinds: index.kinds(play, player: student.id),
                    gameID: gameIDs[cut.event ?? play.key]))
            }
        }
        // Standalone Film Desk cuts have athlete tags but no scored game or Photos copy.
        for film in data.studyFilms where FilmFiles.hasLinkedSource(film.media) {
            let start = film.game?.effectiveStart ?? film.media.takenAt ?? film.createdAt
            for cut in film.cuts where cut.review == nil && !included.contains(cut.id) {
                guard let tag = cut.tags.first(where: { $0.kind == .athlete && $0.uuid == student.id }) else { continue }
                if let copy = tag.copy { copies.append(copy) }
                let angle = GamePlay.Angle(filmId: film.id, cut: cut, angle: film.game?.cameraAngle ?? GameCameraAngle(mount: .handheld),
                                           from: start.addingTimeInterval(cut.start), to: start.addingTimeInterval(cut.end))
                let play = GamePlay(key: cut.id.uuidString, angles: [angle])
                items.append(AthleteVideo(id: cut.id, source: .play(play, film, nil),
                                          title: cut.trimmedName ?? film.title, date: angle.from,
                                          duration: cut.length, kinds: [], gameID: nil))
            }
        }
        for (entry, asset) in resolved where asset.mediaType == .video {
            guard !copies.contains(where: { $0.sameAsset(as: entry) }) else { continue }
            items.append(AthleteVideo(id: entry.id, source: .photos(entry, asset),
                title: zh ? "视频" : "Video", date: entry.takenAt ?? entry.addedAt,
                duration: asset.duration, kinds: [], gameID: nil))
        }
        items.sort { $0.date > $1.date }
        sessions.sort { $0.date > $1.date }
    }
}

struct AthleteVideos: View {
    let student: Student
    let library: AthleteVideoLibrary
    let openVault: (VaultPhoto) -> Void
    @EnvironmentObject private var data: DataManager
    @State private var filter = AthleteVideoType.all
    @State private var expanded = false
    @State private var posting: AthleteVideo?
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    @State private var playing: HighlightSelection?
    @State private var exportReel: StudyReel?
    @State private var question: MediaRemoveQuestion?
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let matches = library.items.filter { filter.matches($0.kinds) }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(zh ? "视频 · \(library.items.count)" : "Videos · \(library.items.count)").font(.headline)
                Spacer()
                if !library.sessions.isEmpty {
                    Menu(zh ? "制作集锦" : "Make Reel") {
                        ForEach(library.sessions, id: \.id) { session in
                            Button(session.name) { makeReel(session.id) }
                        }
                    }
                    .fixedSize()
                    .accessibilityIdentifier("athlete.highlights.reel")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(AthleteVideoType.allCases, id: \.self) { type in
                        let count = library.items.filter { type.matches($0.kinds) }.count
                        Button {
                            filter = type
                            expanded = false
                        } label: {
                            Text("\(type.title(zh)) \(count)").font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(type == filter ? Color.white : Color.primary)
                                .background(type == filter ? Color.accentColor : Color.secondary.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(type == filter ? .isSelected : [])
                    }
                }
            }
            if filter == .stocks {
                Text(zh ? "抢断和盖帽" : "Steals and blocks").font(.caption).foregroundStyle(.secondary)
            }
            if !data.mayPublishMedia(for: student.id) {
                Text(zh ? "没有媒体发布许可，仅限与家人分享。" : "No media consent on record — share with the family only.")
                    .font(.caption).foregroundStyle(.orange)
            }
            if matches.isEmpty {
                Text(zh ? "暂无此类视频" : "No videos in this category.").foregroundStyle(.secondary)
            }
            LazyVStack(spacing: 10) {
                ForEach(matches.prefix(expanded ? matches.count : 5)) { item in
                    row(item)
                }
            }
            if matches.count > 5 {
                Button(expanded ? (zh ? "收起" : "Show less") : (zh ? "查看全部 \(matches.count) 个视频" : "Show all \(matches.count) videos")) {
                    expanded.toggle()
                }
            }
        }
        .accessibilityIdentifier("athlete.videos")
        #if os(macOS)
        .sheet(item: $posting) { item in AthleteVideoPost(student: student, item: item).environmentObject(data) }
        #else
        .fullScreenCover(item: $posting) { item in AthleteVideoPost(student: student, item: item).environmentObject(data) }
        .sheet(item: $playing) { selection in
            GameClipSheet(selection: selection).environmentObject(data)
        }
        .sheet(item: $exportReel) { reel in ReelExportSheet(reelId: reel.id).environmentObject(data) }
        .mediaRemoveDialog($question, dataManager: data)
        #endif
    }

    private func row(_ item: AthleteVideo) -> some View {
        HStack(spacing: 10) {
            Button {
                switch item.source {
                case .photos(let entry, _): openVault(entry)
                case .play(let play, let film, _):
                    #if os(macOS)
                    openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id, cut: play.chosen.cut.id))
                    #else
                    let highlights = library.items.compactMap { video -> GamePlay? in
                        guard filter.matches(video.kinds), case let .play(play, _, _) = video.source else { return nil }
                        return play
                    }
                    if let index = highlights.firstIndex(where: { $0.chosen.cut.id == item.id }) {
                        playing = HighlightSelection(items: highlights, index: index)
                    }
                    #endif
                }
            } label: {
                HStack(spacing: 10) {
                    switch item.source {
                    case .photos(_, let asset):
                        VaultThumbnail(asset: asset).frame(width: 72, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                    case .play(let play, _, _):
                        HighlightRowPicture(play: play, width: 72, height: 44)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).lineLimit(2)
                        Text(item.date.formatted(date: .abbreviated, time: .shortened) + " · " + FilmStudy.label(item.duration))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            #if os(iOS)
            .contextMenu {
                if case let .play(play, _, session?) = item.source {
                    Button(role: .destructive) {
                        question = MediaRemoveQuestion(picks: [.highlight(session: session, key: play.key)],
                                                       from: zh ? "比赛录像" : "the game film")
                    } label: { Label(zh ? "从比赛录像移出…" : "Remove from the Game Film…", systemImage: "minus.circle") }
                }
            }
            #endif
            Button(zh ? "制作视频" : "Post") { posting = item }
                .buttonStyle(.bordered)
                .fixedSize()
                .accessibilityIdentifier("media.videoPost")
        }
    }

    private func makeReel(_ session: UUID) {
        guard let id = data.makeAthleteReel(athlete: student, session: session, chinese: zh) else { return }
        #if os(macOS)
        FilmDeskRouting.openReel(id, data: data, openWindow: openWindow)
        #else
        exportReel = data.studyReel(id)
        #endif
    }
}

private struct AthleteVideoPost: View {
    let student: Student
    let item: AthleteVideo
    @Environment(\.dismiss) private var dismiss
    @State private var asset: AVAsset?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        if let asset {
            #if os(macOS)
            VideoPostComposerMac(student: student, source: asset, postSessionID: item.sessionID, postGameID: item.gameID)
            #else
            VideoPostComposer(student: student, clip: .asset(asset), postSessionID: item.sessionID, postGameID: item.gameID)
            #endif
        } else {
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            VStack(spacing: 16) {
                if failed {
                    Text(zh ? "暂时无法读取视频。" : "The video is unavailable right now.")
                    Button(zh ? "重试" : "Retry") { attempt += 1 }
                } else {
                    ProgressView(zh ? "正在准备视频…" : "Preparing video…")
                }
                Button(zh ? "取消" : "Cancel") { dismiss() }
            }
            .padding(32)
            .task(id: attempt) {
                failed = false
                let result: AVAsset?
                switch item.source {
                case .photos(_, let photo): result = await VideoPost.asset(for: photo)
                case .play(let play, let film, _):
                    let file = await FilmPreviews.prepare(FilmEvidence(film: film, cut: play.chosen.cut))
                    result = file.map { AVURLAsset(url: $0) }
                }
                guard !Task.isCancelled else { return }
                asset = result
                failed = result == nil
            }
        }
    }
}
