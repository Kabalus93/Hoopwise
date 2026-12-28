import SwiftUI
import PhotosUI
import AVKit
import Photos

// What the film screens shared by the iPhone/iPad and the Mac need on both:
// where a film is cut (the Mac opens a window; the iPad pushes a page), and the
// panes and pages they sit on (the iPad's film-room glass; the Mac's quiet
// panes).

/// A film to cut — opened as a window on the Mac.
struct FilmCutTarget: Codable, Hashable {
    static let windowId = "filmCut"
    var film: UUID
    var cut: UUID? = nil
    var reel: UUID? = nil
    var startAt: Double? = nil
}

extension View {
    /// A film page's background (the iPad's film room; nothing on the Mac).
    @ViewBuilder
    func reelPage() -> some View {
        #if canImport(UIKit)
        self.filmRoomPage()
        #else
        self
        #endif
    }

    /// A panel of the reel editor.
    @ViewBuilder
    func reelPane(cornerRadius: CGFloat) -> some View {
        #if canImport(UIKit)
        self.filmGlass(.regular, in: .rect(cornerRadius: cornerRadius))
        #else
        self.background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: cornerRadius))
        #endif
    }

    /// A sheet's size on the Mac (a sheet there has no size of its own).
    @ViewBuilder
    func macSheetSize(width: CGFloat, height: CGFloat) -> some View {
        #if canImport(UIKit)
        self
        #else
        self.frame(width: width, height: height)
        #endif
    }
}

#if os(macOS)
/// Use AppKit directly. Creating the SwiftUI AVKit bridge can abort during
/// Swift metadata initialization on macOS, before playback even starts.
struct FilmVideoPlayer: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        guard view.player !== player else { return }
        view.player?.pause()
        view.player = player
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}
#else
struct FilmVideoPlayer: View {
    let player: AVPlayer
    var body: some View { VideoPlayer(player: player) }
}
#endif

#if !canImport(UIKit)
import AVFoundation
import Photos

/// The picture of a player (the Mac's; the iPhone's is a UIViewRepresentable
/// of the same name in the app).
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}

/// A Photos item as a square thumbnail, a video marked with its length (the
/// Mac's; the iPhone's lives with the media vault).
struct VaultThumbnail: View {
    let asset: PHAsset
    var side: CGFloat = 220
    @State private var image: NSImage?

    var body: some View {
        FilmFill.rest
            .overlay {
                if let image { Image(nsImage: image).resizable().scaledToFill() }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                        Text(FilmStudy.length(asset.duration)).font(.caption2.weight(.semibold).monospacedDigit())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(5)
                }
            }
            .task(id: asset.localIdentifier) { image = await PhotoVault.image(asset, side: side) }
    }
}
#endif

/// Rank sessions as a unit. Independent imports retain their own identity.
struct FilmLibraryGroup: Identifiable {
    let films: [StudyFilm]
    let date: Date
    var id: UUID { films[0].game?.sessionId ?? films[0].id }

    static func grouped(_ films: [StudyFilm], sessions: [SessionEvent]) -> [Self] {
        let dates = Dictionary(sessions.map { ($0.id, $0.startTime) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(grouping: films, by: { $0.game?.sessionId ?? $0.id }).map { key, list in
            let ordered = list[0].game == nil ? list : GameAngles.films(list, session: key)
            let first = ordered[0]
            let date = dates[key] ?? first.game?.start ?? first.media.takenAt ?? first.createdAt
            return Self(films: ordered, date: date)
        }.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }
}

struct ClassFilmArchive: View {
    @EnvironmentObject private var data: DataManager
    let programID: UUID
    let openFilm: (StudyFilm) -> Void
    let openReel: (UUID) -> Void
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let sessions = data.sessionEvents.filter { $0.programId == programID }
        let ids = Set(sessions.map(\.id))
        let films = data.studyFilms.filter { film in film.game.map { ids.contains($0.sessionId) } ?? false }
        let groups = FilmLibraryGroup.grouped(films, sessions: sessions)
        if !groups.isEmpty {
            DisclosureGroup {
                ForEach(groups) { group in
                    HStack {
                        Button { openFilm(group.films[0]) } label: {
                            Label(group.date.formatted(date: .abbreviated, time: .shortened), systemImage: "film")
                        }
                        Spacer()
                        if !GameAngles.plays(group.films).isEmpty {
                            Button(zh ? "本节集锦" : "Session highlights") {
                                if let id = data.makeSessionReel(session: group.id, replays: group.films.count > 1, chinese: zh) {
                                    openReel(id)
                                }
                            }.buttonStyle(.bordered)
                        }
                    }.padding(.vertical, 5)
                }
            } label: {
                Label(zh ? "录像与集锦 · \(groups.count)" : "Films & highlights · \(groups.count)", systemImage: "play.rectangle.on.rectangle")
                    .font(.headline)
            }.padding(14).background(.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// Enter the desk with the destination already set for consecutive cuts.
struct CutForDestination: View {
    let tag: FilmTag
    @EnvironmentObject private var data: DataManager
    @State private var choosing = false
    @State private var search = ""
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        #if os(macOS)
        trigger.sheet(isPresented: $choosing) { picker.frame(width: 520, height: 480) }
        #else
        trigger.fullScreenCover(isPresented: $choosing) { picker }
        #endif
    }

    private var trigger: some View {
        Button { search = ""; choosing = true } label: {
            Label(zh ? "剪片段" : "Cut clip", systemImage: "scissors")
        }.buttonStyle(.bordered)
    }

    private var picker: some View {
        NavigationStack {
            List {
                ForEach(data.studyFilms.sorted { $0.createdAt > $1.createdAt }.filter {
                    search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                }) { film in
                    let target = FilmWindowTarget(film: film.id, destination: tag)
                    #if os(macOS)
                    Button { choosing = false; openWindow(id: FilmWindow.id, value: target) } label: {
                        source(film)
                    }.buttonStyle(.plain)
                    #else
                    NavigationLink { FilmDeskHost(target: target) } label: { source(film) }
                    #endif
                }
            }
            .overlay {
                if data.studyFilms.isEmpty {
                    Text(zh ? "请先在录像库导入视频" : "Import a video in Library first.").foregroundStyle(.secondary)
                }
            }
            .searchable(text: $search)
            .navigationTitle(tag.label)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(zh ? "完成" : "Done") { choosing = false } } }
        }
    }

    private func source(_ film: StudyFilm) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(film.title).font(.headline)
            let date = film.game?.start ?? film.media.takenAt ?? film.createdAt
            Text(date.formatted(date: .abbreviated, time: .standard) + " · " + FilmStudy.length(film.duration))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

struct SessionFilmActions: View {
    @EnvironmentObject private var data: DataManager
    @State private var highlightRequest: HighlightRequest?
    let session: SessionEvent
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    @State private var opened: StudyFilm?
    @State private var reel: StudyReel?
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let films = data.gameAngles(ofSession: session.id)
        if let first = films.first {
            HStack {
                if films.count == 1 {
                    Button { cut(first) } label: { Label(zh ? "剪辑比赛录像" : "Cut game film", systemImage: "scissors") }
                } else {
                    Menu(zh ? "选择录像" : "Choose recording") {
                        ForEach(films) { film in
                            let time = (film.game?.start ?? film.createdAt).formatted(date: .omitted, time: .standard)
                            Button(film.title + " · " + time) { cut(film) }
                        }
                    }.fixedSize()
                }
                Spacer()
                if !GameAngles.plays(films).isEmpty {
                    Button(zh ? "本节集锦" : "Session highlights") {
                        highlightRequest = HighlightRequest(player: nil)
                    }
                }
            }.buttonStyle(.bordered)
            .highlightPicker($highlightRequest, films: films, games: session.games, data: data) { id in
                #if os(macOS)
                FilmDeskRouting.openReel(id, data: data, openWindow: openWindow)
                #else
                reel = data.studyReel(id)
                #endif
            }
            #if os(iOS)
            .fullScreenCover(item: $opened) { film in FilmDeskHost(target: FilmWindowTarget(film: film.id)) }
            .fullScreenCover(item: $reel) { item in
                FilmDeskHost(target: .reel(item.id, data: data))
            }
            #endif
        }
    }

    private func cut(_ film: StudyFilm) {
        #if os(macOS)
        openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id))
        #else
        opened = film
        #endif
    }
}

struct FilmRename: ViewModifier {
    @EnvironmentObject private var data: DataManager
    @Binding var film: StudyFilm?
    @State private var title = ""
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var cleaned: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    func body(content: Content) -> some View {
        content
            .onChange(of: film?.id) { _, _ in title = film?.title ?? "" }
            .alert(zh ? "重命名录像" : "Rename recording", isPresented: Binding(
                get: { film != nil }, set: { if !$0 { film = nil } }
            ), presenting: film) { item in
                TextField(zh ? "名称" : "Title", text: $title)
                Button(zh ? "保存" : "Save") {
                    let next = cleaned
                    if !next.isEmpty { data.setFilm(item.id) { $0.title = next } }
                }.disabled(cleaned.isEmpty)
                Button(zh ? "取消" : "Cancel", role: .cancel) {}
            }
    }
}

struct PlayReferencePhoto: View {
    let key: String
    @EnvironmentObject private var data: DataManager
    @State private var picked: [PhotosPickerItem] = []
    @State private var failed = false
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) {
            Label(zh ? "添加参考图" : "Add reference image", systemImage: "photo.badge.plus")
                .labelStyle(.iconOnly).frame(minWidth: 32, minHeight: 32)
        }
        .help(zh ? "添加战术参考图" : "Add a reference image to this play")
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            let ids = items.compactMap(\.itemIdentifier)
            Task {
                guard !ids.isEmpty, await PhotoVault.requestAccess() else { failed = true; return }
                let entries = PhotoVault.entries(localIds: ids)
                data.setPlayClips(key) { $0 = SessionClips.adding(entries, to: $0) }
                failed = entries.count != items.count
            }
        }
        .alert(zh ? "部分图片无法读取，请检查照片访问权限。" : "Some images were unavailable. Check Photos access.", isPresented: $failed) {
            Button(zh ? "好" : "OK", role: .cancel) {}
        }
    }
}

extension HighlightKind {
    var tint: Color {
        switch self {
        case .scoring: .green
        case .assists: .blue
        case .steals: .orange
        case .blocks: .purple
        case .moves: .teal
        }
    }
}

struct HighlightRequest: Identifiable {
    let id = UUID()
    let player: Student?
}

extension View {
    func highlightPicker(_ request: Binding<HighlightRequest?>, films: [StudyFilm], games: [SessionGame],
                         data: DataManager, open: @escaping (UUID) -> Void) -> some View {
        modifier(HighlightPicker(request: request, films: films, games: games, data: data, open: open))
    }
}

/// Wait for the sheet to close before presenting the editor on touch devices.
private struct HighlightPicker: ViewModifier {
    @Binding var request: HighlightRequest?
    let films: [StudyFilm]
    let games: [SessionGame]
    let data: DataManager
    let open: (UUID) -> Void
    @State private var pending: UUID?

    func body(content: Content) -> some View {
        content.sheet(item: $request, onDismiss: {
            if let pending { self.pending = nil; open(pending) }
        }) { item in
            HighlightChooser(request: item, films: films, games: games) { pending = $0 }
                .environmentObject(data)
        }
    }
}

private struct HighlightChooser: View {
    let request: HighlightRequest
    let films: [StudyFilm]
    let games: [SessionGame]
    let open: (UUID) -> Void
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<HighlightKind> = []
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let player = request.player
        let index = HighlightIndex(films: films, games: games)
        let plays = GameAngles.plays(films).filter { play in player.map { play.players.contains($0.id) } ?? true }
        let groups = plays.map { index.kinds($0, player: player?.id) }
        let included = plays.indices.filter { selected.isEmpty || !groups[$0].isDisjoint(with: selected) }
        NavigationStack {
            List {
                Section {
                    HighlightChoices(groups: groups, selection: $selected)
                } footer: {
                    Text(tr("Choose one or more types. Each play appears once.", "可多选，同一回合只收录一次。"))
                }
            }
            .navigationTitle(player?.primaryName(chinese: zh) ?? tr("Session highlights", "本节集锦"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel", "取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Open reel (\(included.count))", "打开集锦（\(included.count)）")) {
                        guard let id = data.makeMediaReel(plays: included.map { plays[$0] }, films: films,
                                                           games: games, player: player, index: index,
                                                           selected: selected, chinese: zh) else { return }
                        open(id)
                        dismiss()
                    }.disabled(included.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .macSheetSize(width: 440, height: 370)
    }
}

struct HighlightChoices: View {
    let groups: [Set<HighlightKind>]
    @Binding var selection: Set<HighlightKind>
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        choice(nil, count: groups.count)
        ForEach(HighlightKind.allCases, id: \.self) { kind in
            let count = groups.filter { $0.contains(kind) }.count
            if count > 0 { choice(kind, count: count) }
        }
    }

    private func choice(_ kind: HighlightKind?, count: Int) -> some View {
        let checked = kind.map { selection.contains($0) } ?? selection.isEmpty
        return Button {
            if let kind { selection.formSymmetricDifference([kind]) }
            else { selection = [] }
        } label: {
            HStack {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                if let kind { Circle().fill(kind.tint).frame(width: 8, height: 8) }
                Text(kind?.title(zh) ?? tr("All highlights", "全部集锦"))
                Spacer()
                Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
            }.frame(minHeight: 32).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// A single observation can span sessions. The session view only lists its own examples.
struct CoachingReviews: View {
    @EnvironmentObject private var data: DataManager
    var player: UUID? = nil
    var session: UUID? = nil
    @State private var expanded = false
    @State private var showDiscussed = false
    @State private var openTopics: Set<UUID> = []
    @State private var playing: EvidenceSelection?
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    @State private var opened: FilmEvidence?
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let items = ReviewTopic.list(data.studyFilms, player: player, session: session)
        let pending = items.filter { $0.review.discussedAt == nil }
        let done = items.filter { $0.review.discussedAt != nil }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                DisclosureGroup {
                    ForEach(pending.prefix(expanded ? pending.count : 3)) { item in row(item) }
                    if pending.count > 3 {
                        Button(expanded ? (zh ? "收起" : "Show less") : (zh ? "查看全部" : "Show all")) { expanded.toggle() }
                    }
                    if !done.isEmpty {
                        DisclosureGroup(zh ? "已沟通 · \(done.count)" : "Discussed · \(done.count)", isExpanded: $showDiscussed) {
                            ForEach(done) { item in row(item) }
                        }
                    }
                } label: {
                    HStack {
                        Label(zh ? "教练复盘" : "Coaching review", systemImage: "text.bubble").font(.headline)
                        Spacer()
                        Text(zh ? "待沟通 \(pending.count)" : "\(pending.count) to discuss")
                            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16).background(.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityIdentifier("film.coachingReviews")
            .sheet(item: $playing) { EvidencePlayer(selection: $0) }
            #if os(iOS)
            .fullScreenCover(item: $opened) { item in
                FilmDeskHost(target: FilmWindowTarget(film: item.film.id, cut: item.cut.id))
            }
            #endif
        }
    }

    private func row(_ topic: ReviewTopic) -> some View {
        let review = topic.review
        let person = player == nil ? data.shortName(review.player) + " · " : ""
        let count = topic.clips.count
        return VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text(person + review.kind.title(zh)).font(.subheadline.weight(.semibold))
            Text(review.note).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            HStack {
                Button { playing = EvidenceSelection(items: topic.clips) } label: {
                    Label(zh ? "播放 \(count) 段" : (count == 1 ? "Play clip" : "Play \(count) clips"), systemImage: "play.fill")
                }
                Spacer()
                Button(review.discussedAt == nil ? (zh ? "标记已沟通" : "Mark discussed") : (zh ? "重新跟进" : "Reopen")) {
                    var updated = topic.attachment
                    updated.discussedAt = review.discussedAt == nil ? Date() : nil
                    data.updateTopic(topic.id, review: updated)
                }.help(zh ? "适用于所有课次中的同一复盘" : "Applies to this point across all sessions")
            }.buttonStyle(.bordered).font(.subheadline)
            DisclosureGroup(zh ? "证据片段" : "Evidence", isExpanded: Binding(get: { openTopics.contains(topic.id) }, set: {
                if $0 { openTopics.insert(topic.id) } else { openTopics.remove(topic.id) }
            })) {
                VStack(alignment: .leading, spacing: 8) {
                    PrepareClips(items: topic.clips)
                    ForEach(topic.clips) { clip in
                        HStack {
                            Button {
                                playing = EvidenceSelection(items: topic.clips, index: topic.clips.firstIndex { $0.id == clip.id } ?? 0)
                            } label: {
                                Label(FilmStudy.label(clip.cut.start) + " – " + FilmStudy.label(clip.cut.end), systemImage: "play.circle")
                            }
                            Text(clip.film.title + " · " + clip.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).lineLimit(2).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                #if os(macOS)
                                openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: clip.film.id, cut: clip.cut.id))
                                #else
                                opened = clip
                                #endif
                            } label: { Label(zh ? "编辑原片" : "Edit original", systemImage: "scissors").labelStyle(.iconOnly) }
                        }
                    }
                }.padding(.top, 6)
            }
        }.padding(.vertical, 4)
    }
}

struct EvidenceSelection: Identifiable {
    let id = UUID()
    let items: [FilmEvidence]
    var index = 0
}

struct EvidencePlayer: View {
    let selection: EvidenceSelection
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIndex: Int?
    private var index: Int { selectedIndex ?? selection.index }
    @State private var retry = 0
    @State private var player: AVPlayer?
    @State private var failed = false
    @State private var progress = 0.0
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var item: FilmEvidence { selection.items[index] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(item.cut.name).font(.headline).lineLimit(2)
                Spacer()
                Button(zh ? "完成" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let review = item.cut.review {
                ViewThatFits(in: .vertical) {
                    Text(review.note).fixedSize(horizontal: false, vertical: true)
                    ScrollView { Text(review.note).frame(maxWidth: .infinity, alignment: .leading) }
                }.frame(maxHeight: 76, alignment: .topLeading)
            }
            ZStack {
                Color.black
                if let player { FilmVideoPlayer(player: player) }
                else if failed {
                    VStack {
                        Text(zh ? "无法准备片段，请检查原录像和本机空间。" : "Clip unavailable. Check the original recording and device storage.")
                        Button(zh ? "重试" : "Retry") { retry += 1 }
                    }.foregroundStyle(.white)
                } else {
                    VStack {
                        if progress > 0 && progress < 1 { ProgressView(value: progress).frame(maxWidth: 240) }
                        else { ProgressView() }
                        Text(progress > 0 && progress < 1 ? (zh ? "正在下载原录像" : "Downloading recording") : (zh ? "正在准备片段…" : "Preparing clip…"))
                    }.foregroundStyle(.white)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 12))
            HStack {
                Button { selectedIndex = index - 1 } label: { Image(systemName: "chevron.left") }.disabled(index == 0)
                Text("\(index + 1) / \(selection.items.count)").monospacedDigit()
                Button { selectedIndex = index + 1 } label: { Image(systemName: "chevron.right") }.disabled(index + 1 >= selection.items.count)
                Spacer()
                Text(item.date.formatted(date: .abbreviated, time: .omitted) + " · " + FilmStudy.label(item.cut.start))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding()
        #if os(macOS)
        .frame(minWidth: 580, idealWidth: 810, minHeight: 420, idealHeight: 580)
        #endif
        .task(id: "\(index)-\(retry)") {
            player?.pause()
            player = nil
            failed = false
            progress = 0
            let current = item
            guard let url = await FilmPreviews.prepare(current, progress: { value in
                Task { @MainActor in if current.id == item.id { progress = value } }
            }) else { if !Task.isCancelled { failed = true }; return }
            guard !Task.isCancelled else { return }
            let av = AVPlayer(url: url)
            player = av
            av.play()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { event in
            guard let playing = player?.currentItem, event.object as? AVPlayerItem === playing else { return }
            player = nil
            failed = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { event in
            guard let playing = player?.currentItem, event.object as? AVPlayerItem === playing else { return }
            if index + 1 < selection.items.count { selectedIndex = index + 1 }
        }
        .onDisappear { player?.pause(); player = nil }
    }
}

struct PrepareClips: View {
    let items: [FilmEvidence]
    @State private var working = false
    @State private var ready = 0
    @State private var tried = false
    @State private var playing: EvidenceSelection?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var key: String { items.map { FilmPreviews.url($0).lastPathComponent }.joined() }
    var body: some View {
        if !items.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack { clipActions }
                VStack(alignment: .leading, spacing: 8) { clipActions }
            }
            .sheet(item: $playing) { EvidencePlayer(selection: $0) }
            .onReceive(NotificationCenter.default.publisher(for: FilmPreviews.didChange)) { _ in
                ready = items.filter { FilmPreviews.ready($0) }.count
            }
            .task(id: key + String(working)) {
                ready = items.filter { FilmPreviews.ready($0) }.count
                guard working else { return }
                for item in items where !FilmPreviews.ready(item) {
                    if Task.isCancelled { return }
                    _ = await FilmPreviews.prepare(item)
                    guard !Task.isCancelled else { return }
                    ready = items.filter { FilmPreviews.ready($0) }.count
                }
                tried = true
                working = false
            }
            if tried && !working && ready < items.count {
                Text(zh ? "部分片段不可用，请检查原录像和存储空间。" : "Some clips are unavailable. Check the source recordings and storage.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var clipActions: some View {
        Button {
            let downloaded = items.filter { FilmPreviews.ready($0) }
            if !downloaded.isEmpty { playing = EvidenceSelection(items: downloaded) }
        } label: {
            Label(zh ? "播放本机片段" : "Play offline", systemImage: "play.fill")
        }
        .disabled(ready == 0)
        .accessibilityIdentifier("film.playOffline")
        if ready < items.count {
            Button(working ? (zh ? "取消" : "Cancel") : (zh ? "从原片准备" : "Prepare from source")) { working.toggle() }
                .buttonStyle(.bordered)
        }
        if working { ProgressView().controlSize(.small) }
        Text(zh ? "本机可用 \(ready)/\(items.count)" : "\(ready)/\(items.count) on this device")
            .font(.caption).foregroundStyle(.secondary)
    }
}

/// Shared by the Mac and iPad. Already scored games keep their live ledger.
struct ScoreFilmSetup: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let session: SessionEvent
    let initial: UUID?
    var initialGame: UUID? = nil
    let start: (UUID, UUID?) -> Void
    @State private var selected = Set<UUID>()
    @State private var choseRecordings = false
    @State private var gameID: UUID?
    @State private var preview = false
    @State private var anchor: UUID?
    @State private var seconds = ""
    @State private var preparing = false
    @State private var cancelled = false
    @State private var error: String?
    @State private var picked: [PhotosPickerItem] = []
    @State private var files = false
    @State private var linkInPlace = false
    @State private var linked: StudyFilm?
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var films: [StudyFilm] {
        data.gameAngles(ofSession: session.id).filter { $0.game?.sequence == nil }.sorted {
            let a = $0.game?.start ?? $0.createdAt, b = $1.game?.start ?? $1.createdAt
            return a == b ? $0.createdAt < $1.createdAt : a < b
        }
    }
    private var chosen: [StudyFilm] { films.filter { selected.contains($0.id) } }
    private var game: SessionGame? { session.games.first { $0.id == gameID } }
    private var events: [GameStatAction] { (game?.events ?? []).sorted { $0.at < $1.at } }
    private var resume: UUID? { game?.film?.filmId }
    private var original: StudyFilm? { resume.flatMap { data.studyFilm($0) } }
    private var required: Set<UUID> {
        guard let resume else { return [] }
        return Set(original?.game?.sequence?.parts.map(\.source) ?? [resume])
    }
    private var extending: Bool { resume != nil && !selected.subtracting(required).isEmpty }

    private func resetSelection() {
        if resume != nil { selected = required }
        else if let id = initial, films.contains(where: { $0.id == id }) { selected = [id] }
        else { selected = [] }
    }

    private var live: Bool {
        guard let game, game.film == nil else { return false }
        return !events.isEmpty || !game.playerStats.isEmpty || game.teamScores.values.contains { $0 != 0 }
            || (game.status != .setup && game.status != .ready)
    }
    private var plan: FilmSequence {
        let parts = chosen.map { FilmSequence.Part(source: $0.id, date: $0.game?.start ?? $0.createdAt, duration: $0.duration) }
        return FilmSequence(id: UUID(), parts: parts, liveGame: live ? gameID : nil)
    }
    private var offset: Double? {
        guard let anchor else { return 0 }
        guard let event = events.first(where: { $0.basketId == anchor }),
              let t = Double(seconds.replacingOccurrences(of: ",", with: ".")), t.isFinite else { return nil }
        return plan.correction(for: event.at, at: t)
    }
    private var linkedCount: Int {
        var sequence = plan
        sequence.correction = offset ?? 0
        return events.filter { sequence.position(of: $0.at) != nil }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(zh ? "从录像记分" : "Score from film").font(.title2.bold())
            Picker(zh ? "记分目标" : "Score for", selection: $gameID) {
                Text(zh ? "新建比赛" : "Set up a new game").tag(nil as UUID?)
                ForEach(session.games.filter { !$0.gameType.isIndividual }) { g in
                    Text(gameLabel(g)).tag(Optional(g.id))
                }
            }.pickerStyle(.menu).disabled(preparing)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if resume != nil {
                        Text(original == nil
                             ? (zh ? "找不到原录像" : "Original timeline unavailable")
                             : (zh ? "已记分的录像已锁定。可在前后添加录像，保留原比分。" : "Scored recordings are locked. Add earlier or later recordings to keep the saved score."))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    sources
                    if live { syncOptions }
                    if let error { Text(error).foregroundStyle(.red) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.disabled(preparing)
            Divider()
            HStack {
                Button(zh ? "取消" : "Cancel") { cancelled = true; dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if preparing { ProgressView().controlSize(.small) }
                Button(actionTitle) { Task { await proceed() } }.disabled(preparing)
                    .buttonStyle(.borderedProminent)
                    .disabled((resume != nil && original == nil) || selected.isEmpty || offset == nil || (live && linkedCount == 0))
                    .accessibilityIdentifier("filmScore.newGame")
            }
        }
        .padding(22)
        .interactiveDismissDisabled(preparing)
        .sheet(isPresented: $preview) {
            ScoreSyncPreview(parts: chosen.map { FilmSourcePart(source: $0.id, media: $0.media, duration: $0.duration) }, seconds: $seconds)
        }
        .onAppear {
            if gameID == nil && selected.isEmpty {
                gameID = initialGame
                resetSelection()
            }
        }
        .onChange(of: gameID) { old, _ in
            if session.games.first(where: { $0.id == old })?.film != nil {
                choseRecordings = false
                resetSelection()
            } else if resume != nil {
                if choseRecordings { selected.formUnion(required) } else { resetSelection() }
            }
            anchor = nil; seconds = ""; error = nil
        }
        .onChange(of: selected) { _, _ in seconds = ""; error = nil }
        .onChange(of: anchor) { _, _ in seconds = "" }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await importSources(items, []) }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: FilmFiles.types, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await importSources([], urls, link: linkInPlace) } }
        }
        #if os(macOS)
        .frame(width: 590, height: 610)
        #else
        .fullScreenCover(item: $linked) { film in FilmDeskHost(target: FilmWindowTarget(film: film.id)) }
        #endif
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(zh ? "录像" : "Recordings").font(.headline)
                Spacer()
                PhotosPicker(selection: $picked, matching: .videos, photoLibrary: .shared()) { Text(zh ? "照片" : "Photos") }
                Button(zh ? "文件" : "Files") { linkInPlace = false; files = true }.accessibilityIdentifier("filmScore.pickFile")
                #if os(macOS)
                Button(zh ? "关联原文件…" : "Link in Place…") { linkInPlace = true; files = true }
                    .help(zh ? "原录像留在硬盘上，仅同步剪出的片段。" : "Leave originals on the drive and sync only the clips.")
                    .accessibilityIdentifier("filmScore.link")
                #endif
            }
            Text(zh ? "按拍摄时间拼接，自动跳过停录时段。请选择同一机位的连续录像。" : "Select successive recordings from one camera. Breaks are skipped.").font(.callout).foregroundStyle(.secondary)
            let all = Set(films.map(\.id))
            if !all.isEmpty {
                HStack {
                    Text(zh ? "已选 \(chosen.count) / \(films.count)" : "\(chosen.count) of \(films.count) selected")
                        .font(.subheadline.monospacedDigit())
                    Spacer()
                    Button(zh ? "全选录像" : "Select all recordings") {
                        choseRecordings = true
                        selected = all.union(required)
                    }
                        .disabled(all.isSubset(of: selected))
                        .accessibilityIdentifier("filmScore.selectAll")
                    Button(zh ? "重置" : "Reset") {
                        choseRecordings = false
                        selected = required
                    }.disabled(selected == required)
                }.buttonStyle(.bordered)
            }
            ForEach(films) { film in
                let locked = required.contains(film.id)
                let checked = selected.contains(film.id)
                Button {
                    choseRecordings = true
                    if checked { selected.remove(film.id) } else { selected.insert(film.id) }
                } label: {
                    HStack {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .font(.title3).foregroundStyle(Color.accentColor)
                        if locked { Image(systemName: "lock.fill").font(.caption) }
                        VStack(alignment: .leading) {
                            Text(film.title).lineLimit(2)
                            Text((film.game?.start ?? film.createdAt).formatted(date: .abbreviated, time: .standard))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(FilmStudy.length(film.duration)).monospacedDigit()
                    }.padding(9).background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .disabled(locked)
                    .accessibilityAddTraits(checked ? .isSelected : [])
                    .accessibilityIdentifier("filmScore.recording.\(film.id)")
            }
            Text((zh ? "时间线" : "Timeline") + " · " + FilmStudy.length(plan.duration)).font(.headline)
            if !plan.joins.isEmpty {
                Text((zh ? "分段起点 " : "Part starts at ") + plan.joins.map { FilmStudy.label($0) }.joined(separator: " · ")).font(.caption)
            }
        }
    }

    private var syncOptions: some View {
        VStack(alignment: .leading, spacing: 9) {
            Divider()
            Text(zh ? "对齐现场记分" : "Sync live score").font(.headline)
            Text(zh ? "保留原比分和换人记录。选择一个已知回合，输入它在拼接录像中的秒数。" : "Keep the live score and substitutions. Match a play to its time in seconds on the joined video.").font(.callout)
            Picker(zh ? "对齐依据" : "Match", selection: $anchor) {
                Text(zh ? "拍摄时间" : "Recording clock").tag(nil as UUID?)
                ForEach(events, id: \.basketId) { event in
                    Text(event.at.formatted(date: .omitted, time: .standard) + " · " + GameHighlights.describe(event, chinese: zh, name: data.shortName)).tag(Optional(event.basketId))
                }
            }.pickerStyle(.menu)
            if anchor != nil {
                Button(zh ? "在录像中定位回合" : "Find play in video") { preview = true }.disabled(chosen.isEmpty)
                TextField(zh ? "录像秒数，例如 83.5" : "Video seconds, e.g. 83.5", text: $seconds).textFieldStyle(.roundedBorder)
            }
            if events.isEmpty { Text(zh ? "没有带时间的回合，无法对齐。" : "No timestamped plays to match.") }
            else if offset != nil { Text(zh ? "匹配 \(linkedCount) / \(events.count) 个回合" : "\(linkedCount) of \(events.count) plays fall inside the recordings") }
        }
    }
    private var actionTitle: String {
        if extending { return zh ? "添加录像并继续" : "Add recordings & resume" }
        if resume != nil { return zh ? "继续记分" : "Resume game" }
        if live { return zh ? "关联并复盘" : "Link & review" }
        return game == nil ? (zh ? "设置队伍" : "Set up teams") : (zh ? "开始记分" : "Start scoring")
    }
    private func gameLabel(_ g: SessionGame) -> String {
        let score = g.teams.map { String(g.score(for: $0.id)) }.joined(separator: " – ")
        let name = zh ? "第 \(g.gameNumber) 场" : "Game \(g.gameNumber)"
        return name + " · " + score + " · " + (g.film == nil ? g.status.displayName : (zh ? "录像记分" : "Film score"))
    }

    private func importSources(_ items: [PhotosPickerItem], _ urls: [URL], link: Bool = false) async {
        preparing = true
        defer { preparing = false }
        do {
            for item in items {
                guard !cancelled else { return }
                guard let id = item.itemIdentifier, await PhotoVault.requestAccess(),
                      let media = PhotoVault.entries(localIds: [id], sessionId: session.id).first,
                      let asset = PhotoVault.assets(for: [media]).first?.asset else { throw FilmFiles.FileError.unreadable }
                include(media, asset.creationDate, asset.duration)
            }
            for url in urls {
                guard !cancelled else { return }
                #if os(macOS)
                if link {
                    let filed = try await FilmFiles.link(url, sessionId: session.id)
                    include(filed.media, filed.shot, filed.duration)
                    continue
                }
                #endif
                let filed = try await FilmFiles.file(url, sessionId: session.id)
                include(filed.media, filed.shot, filed.duration)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func include(_ media: VaultPhoto, _ date: Date?, _ duration: Double) {
        choseRecordings = true
        if let match = films.first(where: { $0.media.sameAsset(as: media) }) { selected.insert(match.id); return }
        let id = data.fileGameFilm(media: media, sessionId: session.id, start: date ?? session.startTime,
                                   duration: duration, angle: GameCameraAngle(mount: .handheld, confirmed: true),
                                   offset: 0, settings: GameFilmSettings(), alignedBy: "date")
        selected.insert(id)
    }

    private func proceed() async {
        if let resume, !extending { dismiss(); start(resume, gameID); return }
        error = nil
        let list = chosen
        guard let first = list.first, let info = first.game, list.count == selected.count else {
            error = zh ? "缺少原录像。" : "A required recording is missing. Restore the original to extend this game."
            return
        }
        guard list.allSatisfy({ $0.duration.isFinite && $0.duration > 0 }) else {
            error = zh ? "请先打开时长未知的录像。" : "Open recordings with unknown duration first."
            return
        }
        if list.count == 1 && !live {
            preparing = true
            defer { preparing = false }
            guard await FilmFiles.video(first.media) != nil else {
                error = zh ? "无法打开录像，请检查原文件。" : "Cannot open the recording. Check the original file."
                return
            }
            guard !cancelled else { return }
            dismiss()
            start(first.id, gameID)
            return
        }
        var sequence = plan
        sequence.correction = offset ?? 0
        if extending, game?.film?.extended(from: original?.game?.sequence, to: sequence) == nil {
            error = zh ? "请保留原录像的顺序和时长，仅在前后添加。" : "Keep the scored recordings together and unchanged. Add takes before or after them."
            return
        }
        let overlapping = zip(sequence.parts, sequence.parts.dropFirst()).contains { a, b in
            b.date.timeIntervalSince(a.date) < a.duration - 1
        }
        guard !overlapping else {
            error = zh ? "录像时间重叠，请只选一个机位。" : "Recordings overlap. Select consecutive takes from one camera."
            return
        }
        preparing = true
        defer { preparing = false }
        var media = VaultPhoto(localId: "sequence:" + sequence.id.uuidString, addedAt: Date(), takenAt: info.start, sessionId: session.id)
        media.parts = list.map { FilmSourcePart(source: $0.id, media: $0.media, duration: $0.duration) }
        do { _ = try await FilmFiles.joined(media.parts ?? [], localOnly: false, progress: { _ in }) }
        catch { self.error = error.localizedDescription; return }
        guard !cancelled else { return }
        #if os(macOS)
        if extending, let gameID, GameWindow.isOpen(gameID) {
            error = zh ? "请先关闭该场比赛的记分窗口，再添加录像。" : "Close this game’s scoring window to save its latest plays, then try again."
            return
        }
        #endif
        let existing = data.gameAngles(ofSession: session.id).first { $0.game?.sequence?.parts == sequence.parts && $0.game?.sequence?.liveGame == sequence.liveGame && $0.game?.sequence?.correction == sequence.correction }
        let id: UUID
        if let existing { id = existing.id }
        else {
            var gameInfo = GameFilmInfo(sessionId: session.id, start: info.start, cameraName: "Timeline",
                                        settings: info.settings, angle: info.cameraAngle, alignedBy: "sequence")
            gameInfo.sequence = sequence
            let title = session.title + " · " + (zh ? "时间线" : "Timeline") + " · " + info.start.formatted(date: .abbreviated, time: .shortened)
            id = sequence.id
            data.addFilm(StudyFilm(id: id, media: media, title: title, duration: sequence.duration, game: gameInfo))
        }
        guard let saved = data.studyFilm(id) else { error = zh ? "无法保存时间线" : "Could not save timeline"; return }
        if live {
            data.reconcileHighlights(film: id, games: session.games)
            #if os(macOS)
            dismiss()
            openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: id))
            #else
            linked = saved
            #endif
        } else { dismiss(); start(id, gameID) }
    }
}

struct MediaIndicator: View {
    var student: Student? = nil
    var session: SessionEvent? = nil

    var body: some View {
        let store = FilmStudyStore.shared
        let athleteMedia = student.map { !$0.mediaAssets.vault.isEmpty || store.mediaPlayers.contains($0.id) } ?? false
        let sessionMedia = session.map { !$0.curriculum.clips.isEmpty || $0.attendancePhotoPath != nil || store.mediaSessions.contains($0.id) } ?? false
        if athleteMedia || sessionMedia {
            let label = LocalizationManager.shared.currentLanguage == .chinese ? "有照片或录像" : "Media available"
            Image(systemName: "photo.on.rectangle.angled")
                .font(.caption).foregroundStyle(Color.accentColor)
                .accessibilityLabel(label).help(label)
        }
    }
}

/// One mark range shared by the transport, scoring shortcuts and the note editor.
struct ScoreClipDraft {
    var range = FilmDeskRange()
    var player: UUID?
    var kind: FilmReview.Kind?
    var attached: FilmReview?
    var note = ""
    var feedback = ""
    var previewEnd: Double?

    /// Both instant and edited clips use the same filing and review rules.
    @MainActor func persist(in filmId: UUID, duration: Double, data: DataManager) -> Bool {
        guard let id = player, let range = range.valid(duration: duration) else { return false }
        let name = data.shortName(id)
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let cut: FilmCut
        if let kind {
            guard attached != nil || !text.isEmpty else { return false }
            let point = attached ?? FilmReview(player: id, kind: kind, note: text)
            guard point.player == id, point.kind == kind else { return false }
            cut = point.cut(start: range.start, end: range.end, playerName: name, chinese: zh)
        } else {
            let credits = [FilmCredit(player: id, act: .move)]
            let title = text.isEmpty ? FilmCredits.name(credits, chinese: zh, name: data.shortName) : text
            cut = FilmCredits.applied(credits, to: FilmDeskCutting.newCut(name: title, range: range, tags: [], result: nil))
        }
        if cut.review == nil { data.saveCut(cut, in: filmId) }
        let saved = cut.review == nil ? data.studyFilm(filmId)?.cut(cut.id) != nil : data.saveEvidence(cut, in: filmId)
        return saved
    }

    @MainActor mutating func mark(_ start: Bool, playback: ClipPlayback, selected: UUID?) {
        previewEnd = nil
        feedback = ""
        if start {
            range.markIn(at: playback.time)
        } else {
            playback.pause()
            range.markOut(at: playback.time)
            if player == nil { player = selected }
        }
    }
}

struct ScoreClipEditor: View {
    @EnvironmentObject private var data: DataManager
    let filmId: UUID
    let playback: ClipPlayback
    let game: SessionGame
    @Binding var draft: ScoreClipDraft
    @FocusState private var writing: Bool
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var text: String { draft.note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var players: [UUID] {
        FilmCredits.people(present: [], expected: [], onTeams: game.teams.flatMap(\.playerIds) + (game.commonBench ?? []))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(zh ? "片段类型" : "Clip type", selection: $draft.kind) {
                Text(zh ? "精彩片段" : "Highlight").tag(nil as FilmReview.Kind?)
                ForEach([FilmReview.Kind.improve, .observation], id: \.self) { kind in
                    Text(kind.title(zh)).tag(Optional(kind))
                }
            }.pickerStyle(.segmented).labelsHidden()
            HStack {
                Picker(zh ? "球员" : "Player", selection: $draft.player) {
                    Text(zh ? "选择球员" : "Choose player").tag(nil as UUID?)
                    ForEach(players, id: \.self) { id in Text(data.shortName(id)).tag(Optional(id)) }
                }.labelsHidden().pickerStyle(.menu)
                Spacer()
                Button {
                    guard let times = draft.range.valid(duration: playback.duration) else { return }
                    playback.clearLoop()
                    playback.seek(to: times.start)
                    draft.previewEnd = times.end
                    playback.play()
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label(zh ? "预览" : "Preview", systemImage: "play.fill")
                        Image(systemName: "play.fill")
                    }
                }
                .accessibilityLabel(zh ? "预览" : "Preview")
                .disabled(draft.range.valid(duration: playback.duration) == nil)
                Button(zh ? "保存" : "Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.player == nil || (draft.kind != nil && draft.attached == nil && text.isEmpty) || draft.range.valid(duration: playback.duration) == nil)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("filmScore.saveClip")
            }
            if let player = draft.player, let kind = draft.kind {
                ReviewTopicPicker(player: player, kind: kind, attached: $draft.attached)
            }
            if draft.attached == nil {
                TextField(draft.kind == nil ? (zh ? "片段名称（选填）" : "Highlight title (optional)")
                          : (zh ? "想和球员讨论什么？" : "What should you discuss with this player?"),
                          text: $draft.note, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(1...3).focused($writing)
                    .onChange(of: writing) { _, active in if active { playback.pause() } }
            }
            if draft.kind != nil {
                Text(zh ? "保存到球员档案和本节课的复盘中，不加入集锦。" : "Saved to the player’s profile and session reviews. Excluded from highlights.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onChange(of: draft.player) { _, _ in draft.attached = nil }
        .onChange(of: draft.kind) { _, _ in draft.attached = nil }
        .padding(10).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private func save() {
        guard let id = draft.player else { return }
        let name = data.shortName(id)
        guard draft.persist(in: filmId, duration: playback.duration, data: data) else {
            draft.feedback = zh ? "保存失败" : "Could not save clip"
            return
        }
        playback.pause()
        draft = ScoreClipDraft(feedback: (zh ? "已保存 · " : "Saved · ") + name)
    }
}

struct ScoringFilmTools: View {
    @EnvironmentObject private var data: DataManager
    let film: StudyFilm
    let playback: ClipPlayback
    @Binding var draft: ScoreClipDraft
    var selected: UUID? = nil
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    let openEditor: (FilmWindowTarget) -> Void
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    var body: some View {
        HStack(spacing: 8) {
            Button(zh ? "入点 I" : "In  I") { draft.mark(true, playback: playback, selected: selected) }
                #if os(iOS)
                .keyboardShortcut("i", modifiers: [])
                #endif
                .accessibilityIdentifier("filmScore.in")
            Button(zh ? "出点 O" : "Out  O") { draft.mark(false, playback: playback, selected: selected) }
                #if os(iOS)
                .keyboardShortcut("o", modifiers: [])
                #endif
                .accessibilityIdentifier("filmScore.out")
            if !draft.range.isEmpty {
                Button { draft = ScoreClipDraft() } label: { Image(systemName: "xmark.circle") }
                    .accessibilityLabel(zh ? "清除选区" : "Clear range")
            }
            Spacer(minLength: 0)
            if let sequence = film.game?.sequence, sequence.parts.count > 1 {
                let starts = [0.0] + sequence.joins
                let current = starts.filter { $0 <= playback.time }.count
                Menu(zh ? "第 \(current) / \(starts.count) 段" : "Part \(current) of \(starts.count)") {
                    ForEach(starts.indices, id: \.self) { i in
                        Button("\(i + 1) · " + FilmStudy.label(starts[i])) {
                            playback.pause()
                            playback.seek(to: starts[i])
                        }
                    }
                }.fixedSize()
            }
            Menu {
                Button {
                    playback.pause()
                    let position = FilmWindowTarget(film: film.id, startAt: playback.time)
                    #if os(macOS)
                    openWindow(id: FilmWindow.id, value: position)
                    #else
                    openEditor(position)
                    #endif
                } label: { Label(zh ? "打开录像编辑器" : "Open full editor", systemImage: "arrow.up.right.square") }
                let cuts = (data.studyFilm(film.id) ?? film).cutsInOrder
                if !cuts.isEmpty {
                    Section(zh ? "回看片段" : "Replay clip") {
                        ForEach(cuts) { cut in
                            Button(FilmStudy.label(cut.start) + " · " + cut.name) {
                                playback.clearLoop()
                                playback.seek(to: cut.start)
                                draft.previewEnd = cut.end
                                draft.feedback = cut.review.map { cut.name + " · " + $0.note } ?? cut.name
                                playback.play()
                            }
                        }
                    }
                }
            } label: { Label(zh ? "片段" : "Clips", systemImage: "film.stack").labelStyle(.iconOnly) }
            .fixedSize()
            .help(zh ? "回看片段或打开编辑器" : "Replay clips or open the full editor")
        }.buttonStyle(.bordered)
        .onChange(of: playback.time) { _, time in
            if let end = draft.previewEnd, time >= end {
                draft.previewEnd = nil
                playback.pause()
                playback.seek(to: end)
            }
        }
        .onChange(of: playback.isPlaying) { _, playing in if !playing { draft.previewEnd = nil } }
        if let start = draft.range.inPoint {
            Text(FilmStudy.label(start) + " – " + (draft.range.outPoint.map { FilmStudy.label($0) } ?? "…"))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        if !draft.feedback.isEmpty { Text(draft.feedback).font(.callout).lineLimit(2).help(draft.feedback) }
    }
}

private struct ScoreSyncPreview: View {
    let parts: [FilmSourcePart]
    @Binding var seconds: String
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var issue: String?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 14) {
            Text(zh ? "暂停在所选回合发生的瞬间" : "Pause at the selected play").font(.headline)
            if let player {
                FilmVideoPlayer(player: player)
            } else if let issue {
                Text(issue).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
            HStack {
                Button(zh ? "取消" : "Cancel") { dismiss() }
                Spacer()
                Button(zh ? "使用当前时间" : "Use current frame") {
                    guard let player else { return }
                    player.pause()
                    let t = player.currentTime().seconds
                    guard t.isFinite else { return }
                    seconds = String(format: "%.3f", t)
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(player == nil)
            }
        }
        .padding(18).macSheetSize(width: 720, height: 500)
        .onDisappear { player?.pause() }
        .task {
            do {
                let movie = try await FilmFiles.joined(parts, localOnly: false, progress: { _ in })
                player = AVPlayer(playerItem: AVPlayerItem(asset: movie))
            } catch { issue = error.localizedDescription }
        }
    }
}

struct HighlightBadges: View {
    let kinds: Set<HighlightKind>
    var body: some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let ordered = HighlightKind.allCases.filter { kinds.contains($0) }
        HStack(spacing: 4) {
            ForEach(ordered, id: \.self) { kind in
                Circle().fill(kind.tint).frame(width: 8, height: 8)
            }
            Text(ordered.map { $0.title(zh) }.joined(separator: " · ")).font(.caption.bold()).lineLimit(1)
        }
    }
}
