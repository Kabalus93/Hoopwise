import SwiftUI
import PhotosUI
import Photos

// ADD SESSION PHOTOS TO ATHLETES on the Mac (LEDGER CMP-071, SPG-019,
// EXT-004): the photos and videos shot from 30 minutes before the session to
// an hour after it (read from Photos), Choose from Library for any others;
// click to pick (⌘A picks all), then who is in them — the session's athletes
// (present once roll call started, else expected) — then "Add N photos to M
// athletes". One undo step. The photos stay in Photos; only the index changes.

struct SessionPhotosSheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID

    @State private var access = PhotoVault.hasAccess
    @State private var assets: [PHAsset] = []
    @State private var loaded = false
    @State private var picked: Set<String> = []
    @State private var who: Set<UUID> = []
    @State private var filed: String?
    @State private var libraryPick: [PhotosPickerItem] = []
    @State private var libraryShown = false

    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }

    /// Who can be in them: present once roll call started, else expected.
    static func athletes(of session: SessionEvent, in data: DataManager) -> [Student] {
        let present = Set(session.actualAttendeeIds)
        let ids = present.isEmpty ? Set(AttendanceMath.expectedIds(of: session, programs: data.programs)) : present
        return data.students.filter { ids.contains($0.id) }.sorted { $0.primaryDisplayName < $1.primaryDisplayName }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Add Session Photos to Athletes", "把课堂照片加给学员")).font(.headline)
                    if let session {
                        Text(session.title + " · " + session.startTime.shown(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if access {
                    Button { libraryShown = true } label: { Label(tr("Choose from Library…", "从图库选择…"), systemImage: "photo.badge.plus") }
                        .accessibilityIdentifier("classPhotos.library")
                }
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            page(session).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 900, height: 700)
        .photosPicker(isPresented: $libraryShown, selection: $libraryPick, matching: .any(of: [.images, .videos]), photoLibrary: .shared())
        .onChange(of: libraryPick) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            libraryPick = []
            guard !ids.isEmpty else { return }
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            var extra: [PHAsset] = []
            fetched.enumerateObjects { a, _, _ in extra.append(a) }
            let known = Set(assets.map(\.localIdentifier))
            assets = extra.filter { !known.contains($0.localIdentifier) } + assets
            picked.formUnion(ids)
            loaded = true
        }
        .task { await load(asking: false) }
    }

    @ViewBuilder
    private func page(_ session: SessionEvent?) -> some View {
        if session == nil {
            ContentUnavailableView(tr("No Session", "没有课程"), systemImage: "calendar.badge.exclamationmark")
        } else if !access {
            ContentUnavailableView {
                Label(tr("Photos Access Needed", "需要访问照片"), systemImage: "photo.on.rectangle")
            } description: {
                Text(tr("Hoopsidian reads the photos shot during this session; they stay in your Photos library.",
                        "Hoopsidian 读取这节课期间拍的照片，照片本身留在“照片”App 中。"))
            } actions: {
                Button(tr("Allow Access", "允许访问")) { Task { await load(asking: true) } }.buttonStyle(.borderedProminent)
            }
        } else if loaded && assets.isEmpty {
            ContentUnavailableView {
                Label(tr("No Photos from This Session", "这节课期间没有照片"), systemImage: "photo")
            } description: {
                Text(tr("Photos and videos shot from 30 minutes before the session to an hour after it appear here by themselves. You can also choose any from your library.",
                        "开始前 30 分钟到结束后 1 小时内拍的照片和视频会自动出现在这里。也可以从照片图库里选。"))
            } actions: {
                Button(tr("Choose from Library…", "从图库选择…")) { libraryShown = true }.buttonStyle(.borderedProminent)
            }
            .accessibilityIdentifier("classPhotos.empty")
        } else if let session {
            content(session)
        }
    }

    private func content(_ session: SessionEvent) -> some View {
        let athletes = Self.athletes(of: session, in: data)
        return VStack(spacing: 0) {
            HStack {
                Text(tr("Pick the photos, then who is in them — they appear in each athlete's Media. The photos stay in your Photos library.",
                        "选出照片，再选照片里的学员——它们会出现在学员资料的“照片与视频”里。照片本身留在“照片”App 中。"))
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(picked.count == assets.count ? tr("Pick None", "全不选") : tr("Pick All", "全选")) {
                    picked = picked.count == assets.count ? [] : Set(assets.map(\.localIdentifier))
                }
                .keyboardShortcut("a")
                .disabled(assets.isEmpty)
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], spacing: 6) {
                    ForEach(assets, id: \.localIdentifier) { asset in
                        let on = picked.contains(asset.localIdentifier)
                        Button {
                            if on { picked.remove(asset.localIdentifier) } else { picked.insert(asset.localIdentifier) }
                        } label: {
                            AssetTile(asset: asset, side: 120)
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.title3).foregroundStyle(on ? Color.accentColor : .white)
                                        .shadow(radius: 2).padding(6)
                                }
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 3))
                                .opacity(on ? 1 : 0.85)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("classPhotos.photo")
                    }
                }
                .padding(.horizontal, 20)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(tr("Who's in them?", "照片里有谁？")).font(.headline)
                    Spacer()
                    Button(who.count == athletes.count ? tr("Nobody", "清除") : tr("Everyone", "全部")) {
                        who = who.count == athletes.count ? [] : Set(athletes.map(\.id))
                    }
                    .controlSize(.small)
                    .disabled(athletes.isEmpty)
                }
                if athletes.isEmpty {
                    Text(tr("Nobody is on this session's roster.", "这节课的名单上没有学员。")).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(athletes) { s in
                            let on = who.contains(s.id)
                            Button {
                                if on { who.remove(s.id) } else { who.insert(s.id) }
                            } label: {
                                VStack(spacing: 4) {
                                    AthleteAvatar(student: s, program: session.programId, size: 46)
                                        .overlay(Circle().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 3).padding(-3))
                                    Text(s.primaryDisplayName).font(.caption).lineLimit(1).frame(width: 70)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .accessibilityIdentifier("classPhotos.athlete")
                        }
                    }
                }
                HStack {
                    if let filed { Label(filed, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    Spacer()
                    Button(tr("Add \(plural(picked.count, "photo")) to \(plural(who.count, "athlete"))",
                              "把 \(picked.count) 张照片加入 \(who.count) 位学员")) { file(athletes) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(picked.isEmpty || who.isEmpty)
                        .accessibilityIdentifier("classPhotos.add")
                }
            }
            .padding(16)
        }
    }

    private func load(asking: Bool) async {
        if asking || PhotoVault.hasAccess { access = await PhotoVault.requestAccess() }
        guard access, let session else { return }
        assets = PhotoVault.photos(during: session)
        loaded = true
    }

    private func file(_ athletes: [Student]) {
        let ids = assets.map(\.localIdentifier).filter { picked.contains($0) }
        let entries = PhotoVault.entries(localIds: ids, sessionId: sessionId)
        let targets = Array(who)
        let before = Dictionary(uniqueKeysWithValues: targets.map { id in
            (id, data.students.first { $0.id == id }?.mediaAssets.vault ?? [])
        })
        data.addToVaults(entries, studentIds: targets)
        undoManager?.registerUndo(withTarget: data) { dm in
            for (id, vault) in before { dm.setVault(studentId: id) { $0 = vault } }
        }
        undoManager?.setActionName(tr("Add Session Photos", "添加课堂照片"))
        if VaultPhotosWrites.allowed {
            for s in athletes where who.contains(s.id) { PhotoVault.file(localIds: ids, inAlbumFor: s.primaryDisplayName) }
        }
        filed = tr("Added to \(plural(targets.count, "athlete"))", "已加入 \(targets.count) 位学员的照片")
        picked = []
        who = []
    }
}

/// A Photos asset as a square tile (a video marked with its length).
struct AssetTile: View {
    let asset: PHAsset
    var side: CGFloat = 120
    @State private var image: NSImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 8).fill(.quaternary)
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            if asset.mediaType == .video {
                HStack(spacing: 3) {
                    Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                    Text(VideoTime.text(asset.duration)).font(.caption2.weight(.semibold)).monospacedDigit()
                }
                .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.55))).padding(5)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: asset.localIdentifier) { image = await PhotoVault.image(asset, side: side * 2) }
    }
}
