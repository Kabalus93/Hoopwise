import SwiftUI
import PhotosUI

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
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        #if os(macOS)
        trigger.sheet(isPresented: $choosing) { picker.frame(width: 520, height: 480) }
        #else
        if sizeClass == .regular {
            trigger.fullScreenCover(isPresented: $choosing) { picker }
        }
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
                        guard let id = data.makeSessionReel(session: session.id, replays: films.count > 1, chinese: zh) else { return }
                        #if os(macOS)
                        FilmDeskRouting.openReel(id, data: data, openWindow: openWindow)
                        #else
                        reel = data.studyReel(id)
                        #endif
                    }
                }
            }.buttonStyle(.bordered)
            #if os(iOS)
            .fullScreenCover(item: $opened) { film in FilmDeskHost(target: FilmWindowTarget(film: film.id)) }
            .fullScreenCover(item: $reel) { item in FilmDeskHost(target: .reel(item.id, data: data)) }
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
