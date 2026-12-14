import SwiftUI
import PhotosUI
import Photos
import AVFoundation
import UniformTypeIdentifiers

// THE MEDIA VAULT on the Mac (LEDGER ATH-020, CMP-060…065, CMP-069): an
// athlete's photos and videos — named in the coach's Photos library, never
// copied (VaultPhoto, synced in the athlete's media JSON). The card: count,
// Make a Post (newest photo), See All, Add ▸ From Photos… / From Files…, files
// dropped from Finder, the newest twelve. A photo opens on a page of its own
// with the faces Vision finds (click one to make it the athlete's — posters
// use it), Make a Post with Their Stats, Share, Remove from Vault (stays in
// Photos). A video plays in the coaching player with Make a Video with Their
// Stats. Adding and removing are undoable.
//
// The DEVELOPMENT build never writes to Photos (it shares the coach's real
// library): files are not imported and no Hoopwise album is filed there.

/// Whether this build may write to the Photos library.
enum VaultPhotosWrites {
    static var allowed: Bool {
        #if HOOPWISE_MACDEV
        false
        #else
        true
        #endif
    }
}

struct AthleteMediaSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let student: Student
    /// Fewer controls in the Quick Peep.
    var compact = false

    @State private var picked: [PhotosPickerItem] = []
    @State private var pickerShown = false
    @State private var importing = false
    @State private var opened: VaultPhoto?
    @State private var showingAll = false
    @State private var posting: PostStart?
    @State private var access = PhotoVault.hasAccess
    @State private var dropTargeted = false
    @State private var removing: VaultPhoto?

    struct PostStart: Identifiable { let id = UUID(); let image: NSImage? }

    private var entries: [VaultPhoto] { VaultPhoto.ordered(student.mediaAssets.vault) }

    var body: some View {
        let entries = entries
        let shown = access ? PhotoVault.assets(for: Array(entries.prefix(12))) : []
        CardSection(title: entries.isEmpty ? tr("Media", "照片与视频") : tr("Media · \(entries.count)", "照片与视频 · \(entries.count)"),
                    id: "athlete.media") {
            HStack(spacing: 8) {
                if !entries.isEmpty && access {
                    Button { makePost() } label: { Label(tr("Make a Post…", "制作图片…"), systemImage: "wand.and.stars") }
                        .help(tr("A post with their stats on their newest photo", "用最新的照片加上数据制作图片"))
                        .accessibilityIdentifier("media.quickPost")
                }
                if !entries.isEmpty {
                    Button(tr("See All", "全部")) { showingAll = true }.accessibilityIdentifier("media.all")
                }
                Menu {
                    Button(tr("From Photos…", "从照片…")) { pickerShown = true }
                    Button(tr("From Files…", "从文件…")) { importing = true }
                        .disabled(!VaultPhotosWrites.allowed)
                } label: { Label(tr("Add", "添加"), systemImage: "plus") }
                .fixedSize()
                .help(VaultPhotosWrites.allowed
                      ? tr("Add from Photos, or files from Finder (they are imported into Photos)", "从照片添加，或从访达添加文件（会导入照片）")
                      : tr("Add from Photos. Files are imported into Photos only in the release app.", "从照片添加。文件只在正式版中导入照片。"))
                .accessibilityIdentifier("media.add")
            }
            .controlSize(.small)
        } content: {
            Group {
                if !access && !entries.isEmpty {
                    Button { Task { access = await PhotoVault.requestAccess() } } label: {
                        Label(tr("Allow Access to Photos to See Them", "允许访问照片以查看"), systemImage: "lock")
                    }
                    .accessibilityIdentifier("media.access")
                } else if entries.isEmpty {
                    Text(tr("Photos and videos you shot of this athlete. Add them here, drop files from Finder, or file a session's photos from the session's Actions ▸ Add Session Photos to Athletes.",
                            "你给这位学员拍的照片和视频。在这里添加，从访达拖入文件，或在课程的“操作 ▸ 把课堂照片加给学员”里选。"))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(shown, id: \.entry.id) { item in
                                Button { opened = item.entry } label: { VaultThumb(entry: item.entry, side: compact ? 76 : 96) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(tr("Open", "打开")) { opened = item.entry }
                                        Divider()
                                        Button(tr("Remove from Vault…", "从照片库中移出…"), role: .destructive) { removing = item.entry }
                                    }
                                    .accessibilityIdentifier("media.photo")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    if shown.count < min(entries.count, 12) {
                        Text(tr("Some photos are still syncing or were deleted from Photos.", "有些照片还在同步或已从照片中删除。"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(dropTargeted ? 0.16 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(dropTargeted ? Color.accentColor : .clear, lineWidth: 2))
            .dropDestination(for: URL.self) { urls, _ in
                guard VaultPhotosWrites.allowed else { return false }
                importFiles(urls)
                return true
            } isTargeted: { dropTargeted = $0 && VaultPhotosWrites.allowed }
        }
        .photosPicker(isPresented: $pickerShown, selection: $picked, matching: .any(of: [.images, .videos]), photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            guard !ids.isEmpty else { return }
            Task {
                access = await PhotoVault.requestAccess()
                add(PhotoVault.entries(localIds: ids), localIds: ids)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: VaultFileImport.types, allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            importFiles(urls)
        }
        .sheet(item: $opened) { entry in VaultItemPage(studentId: student.id, entry: entry) }
        .sheet(isPresented: $showingAll) { AthleteMediaGrid(studentId: student.id) }
        .sheet(item: $posting) { start in AthletePostSheet(studentId: student.id, initialPhoto: start.image) }
        .confirmationDialog(tr("Remove from this athlete's media?", "从这位学员的照片中移出？"),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Remove", "移出"), role: .destructive) { if let r = removing { data.removeFromVault(r, of: student.id, undoManager: undoManager) } }
        } message: {
            Text(tr("It stays in your Photos library. Edit ▸ Undo puts it back.", "照片仍保留在“照片”App 中。编辑 ▸ 撤销可放回。"))
        }
        .task { if !entries.isEmpty && !access { access = await PhotoVault.requestAccess() } }
        // The face index: each photo looked at once (Vision, on this Mac), so a
        // poster knows which photo holds the best close-up.
        .task(id: entries.filter { $0.facesChecked != true }.count) {
            guard access, !entries.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1.5))
            await FaceIndex.index(studentId: student.id, vault: entries, dataManager: data)
        }
    }

    /// Their newest photo into the post composer.
    private func makePost() {
        guard let asset = PhotoVault.assets(for: entries).first(where: { $0.asset.mediaType == .image })?.asset else {
            posting = PostStart(image: nil)
            return
        }
        Task { posting = PostStart(image: await PhotoVault.fullImage(asset)) }
    }

    private func add(_ new: [VaultPhoto], localIds: [String]) {
        data.addToVault(new, of: student.id, undoManager: undoManager)
        if VaultPhotosWrites.allowed { PhotoVault.file(localIds: localIds, inAlbumFor: student.primaryDisplayName) }
    }

    /// Files from Finder: imported into Photos first (release app only), so
    /// they reach the iPhone and iPad like any vault photo.
    private func importFiles(_ urls: [URL]) {
        guard VaultPhotosWrites.allowed, !urls.isEmpty else { return }
        Task {
            let ids = await VaultFileImport.importIntoPhotos(urls)
            access = PhotoVault.hasAccess
            add(PhotoVault.entries(localIds: ids), localIds: ids)
        }
    }
}

extension DataManager {
    /// Adds to an athlete's vault (never the same photo twice); one undo step.
    @MainActor
    func addToVault(_ new: [VaultPhoto], of studentId: UUID, undoManager: UndoManager?) {
        guard !new.isEmpty else { return }
        let before = students.first { $0.id == studentId }?.mediaAssets.vault ?? []
        addToVaults(new, studentIds: [studentId])
        undoManager?.registerUndo(withTarget: self) { dm in dm.setVault(studentId: studentId) { $0 = before } }
        undoManager?.setActionName(tr("Add Media", "添加照片"))
    }

    /// Takes a photo out of an athlete's vault (it stays in Photos); one undo step.
    @MainActor
    func removeFromVault(_ entry: VaultPhoto, of studentId: UUID, undoManager: UndoManager?) {
        let before = students.first { $0.id == studentId }?.mediaAssets.vault ?? []
        setVault(studentId: studentId) { $0.removeAll { $0.id == entry.id } }
        undoManager?.registerUndo(withTarget: self) { dm in dm.setVault(studentId: studentId) { $0 = before } }
        undoManager?.setActionName(tr("Remove from Vault", "移出照片"))
    }
}

// MARK: - The whole vault

/// Every photo and video, newest first (CMP-063); double-click opens one.
struct AthleteMediaGrid: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let studentId: UUID
    @State private var opened: VaultPhoto?
    @State private var selection: String?

    private var student: Student? { data.students.first { $0.id == studentId } }

    var body: some View {
        let items = PhotoVault.assets(for: VaultPhoto.ordered(student?.mediaAssets.vault ?? []))
        VStack(spacing: 0) {
            HStack {
                Text(tr("Media · \(student?.primaryDisplayName ?? "")", "照片与视频 · \(student?.primaryDisplayName ?? "")")).font(.headline)
                Text("\(items.count)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8)], spacing: 8) {
                    ForEach(items, id: \.entry.id) { item in
                        VaultThumb(entry: item.entry, side: 132)
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(selection == item.entry.id.uuidString ? Color.accentColor : .clear, lineWidth: 3))
                            .overlay(alignment: .bottomLeading) {
                                if let date = item.entry.takenAt {
                                    Text(date.formatted(.dateTime.day().month(.abbreviated)))
                                        .font(.caption2).foregroundStyle(.white).padding(4)
                                        .shadow(radius: 2)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { opened = item.entry }
                            .onTapGesture { selection = item.entry.id.uuidString }
                            .contextMenu {
                                Button(tr("Open", "打开")) { opened = item.entry }
                                Divider()
                                Button(tr("Remove from Vault", "从照片库中移出"), role: .destructive) {
                                    data.removeFromVault(item.entry, of: studentId, undoManager: undoManager)
                                }
                            }
                            .accessibilityIdentifier("media.vault.photo")
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 880, height: 680)
        .sheet(item: $opened) { entry in VaultItemPage(studentId: studentId, entry: entry) }
    }
}

// MARK: - One photo or video

/// A photo (faces, Make a Post, Share, Remove) or a video (the coaching
/// player, Make a Video, Remove) — CMP-064, CMP-065, CMP-069.
struct VaultItemPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let studentId: UUID
    let entry: VaultPhoto

    @State private var asset: PHAsset?
    @State private var resolved = false
    @State private var image: NSImage?
    @State private var faces: [VaultFace] = []
    @State private var facesLooked = false
    @State private var shareURL: URL?
    @State private var playback = ClipPlayback()
    @State private var avAsset: AVAsset?
    @State private var posting = false
    @State private var composingVideo = false
    @State private var confirmingRemove = false

    private var isVideo: Bool { asset?.mediaType == .video }
    private var student: Student? { data.students.first { $0.id == studentId } }
    /// The stored entry (it changes when a face is chosen).
    private var stored: VaultPhoto { student?.mediaAssets.vault.first { $0.id == entry.id } ?? entry }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(isVideo ? tr("Video", "视频") : tr("Photo", "照片")).font(.headline)
                if let date = entry.takenAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened) + (isVideo ? " · " + VideoTime.text(asset?.duration ?? 0) : ""))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let shareURL, !isVideo {
                    ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                }
                Menu {
                    Button(tr("Remove from Vault (Stays in Photos)…", "从照片库中移出（照片保留）…"), role: .destructive) { confirmingRemove = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityIdentifier("media.photo.more")
                Button(tr("Done", "完成")) { playback.stop(); dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(16)
            Divider()
            HStack(spacing: 12) {
                if !isVideo && faces.count > 1 {
                    Text(tr("Click the athlete's face — posters use it.", "点一下学员的脸——制作图片时会用它。"))
                        .font(.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("media.face.hint")
                }
                Spacer()
                if isVideo {
                    Button { playback.pause(); composingVideo = true } label: {
                        Label(tr("Make a Video with Their Stats…", "加上数据制作视频…"), systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(avAsset == nil)
                    .accessibilityIdentifier("media.makeVideo")
                } else {
                    Button { posting = true } label: {
                        Label(tr("Make a Post with Their Stats…", "加上数据制作图片…"), systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(image == nil)
                    .accessibilityIdentifier("media.makePost")
                }
            }
            .padding(12)
        }
        .frame(width: 900, height: 720)
        .task { await load() }
        .onDisappear { playback.stop() }
        .sheet(isPresented: $posting) { AthletePostSheet(studentId: studentId, initialPhoto: image) }
        .sheet(isPresented: $composingVideo) {
            if let avAsset, let student { VideoPostComposerMac(student: student, source: avAsset) }
        }
        .confirmationDialog(tr("Remove from this athlete's media?", "从这位学员的照片中移出？"),
                            isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button(tr("Remove", "移出"), role: .destructive) {
                data.removeFromVault(entry, of: studentId, undoManager: undoManager)
                playback.stop()
                dismiss()
            }
        } message: {
            Text(isVideo ? tr("The video stays in your Photos library.", "视频仍保留在“照片”App 中。")
                         : tr("The photo stays in your Photos library.", "照片仍保留在“照片”App 中。"))
        }
    }

    @ViewBuilder
    private var content: some View {
        if !resolved {
            ProgressView()
        } else if asset == nil {
            ContentUnavailableView(tr("Not on This Mac Yet", "还没同步到这台 Mac"), systemImage: "icloud.and.arrow.down",
                                   description: Text(tr("iCloud Photos brings it over when it can — or it was deleted from Photos.",
                                                        "iCloud 照片同步后即可查看——或者它已从照片中删除。")))
        } else if isVideo {
            if avAsset != nil { CoachingPlayer(playback: playback) } else { ProgressView() }
        } else if let image {
            Image(nsImage: image).resizable().scaledToFit()
                .overlay { faceMarks }
                .accessibilityIdentifier("media.photo.image")
        } else {
            ProgressView()
        }
    }

    private func load() async {
        asset = PhotoVault.assets(for: [entry]).first?.asset
        resolved = true
        guard let asset else { return }
        if asset.mediaType == .video {
            if let av = await VideoPost.asset(for: asset) {
                avAsset = av
                await playback.load(av)
            }
        } else {
            image = await PhotoVault.fullImage(asset)
            if let image, let jpeg = image.jpegData(compressionQuality: 0.92) {
                let name = "\(student?.primaryDisplayName ?? "Photo") \(entry.takenAt.map { $0.formatted(.iso8601.year().month().day()) } ?? "").jpg"
                shareURL = ExportFiles.write(jpeg, name: name)
            }
            if let cg = image?.uprightCGImage {
                faces = await Task.detached(priority: .userInitiated) { FaceIndex.faces(in: cg) }.value
            }
            facesLooked = true
        }
    }

    /// The faces on the photo: the one posters use ringed in the accent colour
    /// with the athlete's name; a click on another makes it theirs.
    @ViewBuilder
    private var faceMarks: some View {
        if faces.count > 1 {
            GeometryReader { geo in
                let chosen = stored.face?.rect ?? faces.first?.rect
                ForEach(faces.indices, id: \.self) { i in
                    let f = faces[i]
                    let r = CGRect(x: f.rect.minX * geo.size.width, y: f.rect.minY * geo.size.height,
                                   width: f.rect.width * geo.size.width, height: f.rect.height * geo.size.height)
                    let on = chosen.map { overlap($0, f.rect) > 0.5 } ?? false
                    Button { choose(f) } label: {
                        RoundedRectangle(cornerRadius: r.width * 0.2)
                            .strokeBorder(on ? Color.accentColor : .white.opacity(0.85),
                                          style: StrokeStyle(lineWidth: on ? 3 : 1.5, dash: on ? [] : [5, 4]))
                            .background(Color.white.opacity(0.001))
                            .overlay(alignment: .bottom) {
                                if on, let name = student?.primaryDisplayName {
                                    Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(Color.accentColor))
                                        .fixedSize().offset(y: 22)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
                    .help(on ? tr("Used for posters", "制作图片时使用") : tr("Use this face", "用这张脸"))
                    .accessibilityIdentifier(on ? "media.face.chosen" : "media.face")
                }
            }
        }
    }

    private func overlap(_ a: CGRect, _ b: CGRect) -> Double {
        let i = a.intersection(b)
        guard !i.isNull, a.width * a.height > 0 else { return 0 }
        return (i.width * i.height) / min(a.width * a.height, b.width * b.height)
    }

    private func choose(_ face: VaultFace) {
        var mine = face
        mine.byCoach = true
        if let asset { mine.pixels = face.rect.height * Double(asset.pixelHeight) }
        let before = student?.mediaAssets.vault ?? []
        data.setVault(studentId: studentId) { list in
            guard let i = list.firstIndex(where: { $0.id == entry.id }) else { return }
            list[i].face = mine
            list[i].facesChecked = true
        }
        let id = studentId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setVault(studentId: id) { $0 = before } }
        undoManager?.setActionName(tr("Choose Face", "选择面孔"))
    }
}
