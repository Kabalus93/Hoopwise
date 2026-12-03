import SwiftUI
import PhotosUI
import Photos
import AVKit

// A SESSION'S CLIPS ON SCREEN (3 Dec 2026, Luther — Models/SessionClips.swift).
// On a PRIVATE session's Plan tab, where a group session has its plays: a card
// of the videos and photos the coach picked from Photos for this session, and a
// viewer that plays them one after another while coaching. The footage stays in
// Photos; the session keeps the list (setSessionClips), so the iPad and the Mac
// show the same clips through iCloud Photos.

struct SessionClipsCard: View {
    let sessionId: UUID
    var canEdit = true
    @EnvironmentObject var dataManager: DataManager
    @State private var picked: [PhotosPickerItem] = []
    @State private var importingFiles = false
    @State private var opened: SessionClip?
    @State private var access = PhotoVault.hasAccess

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var clips: [SessionClip] {
        dataManager.sessionEvents.first { $0.id == sessionId }?.curriculum.clips ?? []
    }

    var body: some View {
        let found = access ? SessionClipAssets.resolve(clips) : []
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Label {
                    Text((isChinese ? "视频片段" : "Clips").uppercased()).font(.caption2.weight(.bold)).monospaced()
                } icon: {
                    Image(systemName: "film.stack").font(.caption)
                }
                .foregroundStyle(Color.accentColor)
                if !clips.isEmpty {
                    Text("· \(clips.count)").font(.caption2.weight(.bold)).monospaced().foregroundStyle(Color.accentColor)
                }
                Spacer()
                if canEdit {
                    VaultAddButton(picked: $picked, importingFiles: $importingFiles,
                                   matching: .any(of: [.videos, .images]), identifier: "session.clips.add")
                }
            }
            if clips.isEmpty {
                Text(isChinese
                     ? "这节课要用的视频：你保存或录屏的片段，也可以是照片。用 + 从“照片”添加，上课时在这里打开；通过 iCloud 照片，你的其他设备上也能看到。"
                     : "Footage for this session: clips you saved or screen-recorded, or photos. Add them from Photos with +, open them here while you coach. Through iCloud Photos they show on your other devices too.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !access {
                Button { Task { access = await PhotoVault.requestAccess() } } label: {
                    Label(isChinese ? "允许访问照片以查看" : "Allow access to Photos to see them", systemImage: "lock").font(.subheadline)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(found.enumerated()), id: \.element.clip.id) { index, item in
                            Button { opened = item.clip } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    VaultThumbnail(asset: item.asset, side: 340)
                                        .frame(width: 168, height: 108)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(alignment: .topLeading) {
                                            Text("\(index + 1)")
                                                .font(.caption2.weight(.bold).monospacedDigit())
                                                .foregroundStyle(.white)
                                                .frame(minWidth: 20, minHeight: 20)
                                                .background(Circle().fill(.black.opacity(0.55)))
                                                .padding(6)
                                        }
                                    if let note = item.clip.trimmedNote {
                                        Text(note)
                                            .font(.caption).foregroundStyle(.primary)
                                            .lineLimit(2).multilineTextAlignment(.leading)
                                            .frame(width: 168, alignment: .leading)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("session.clips.clip")
                        }
                    }
                }
                if found.count < clips.count {
                    let missing = clips.count - found.count
                    Text(isChinese ? "有 \(missing) 个还不在这台设备的“照片”里（iCloud 照片同步后出现）。"
                                   : "\(missing) not in Photos on this device yet (they appear once iCloud Photos has them).")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("session.clips.missing")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.clips")
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            file(ids)
        }
        .vaultFileImport(isPresented: $importingFiles) { ids in file(ids) }
        .sheet(item: $opened) { clip in
            NavigationStack { SessionClipViewer(sessionId: sessionId, start: clip.id, canEdit: canEdit) }
                .environmentObject(dataManager)
                .presentationSizing(.page)
        }
        .task { if !clips.isEmpty && !access { access = await PhotoVault.requestAccess() } }
    }

    private func file(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            access = await PhotoVault.requestAccess()
            let new = PhotoVault.entries(localIds: ids, sessionId: sessionId)
            dataManager.setSessionClips(sessionId: sessionId) { $0 = SessionClips.adding(new, to: $0) }
        }
    }
}

/// The clips that are in Photos on this device, in the session's order.
enum SessionClipAssets {
    static func resolve(_ clips: [SessionClip]) -> [(clip: SessionClip, asset: PHAsset)] {
        let assets = PhotoVault.assets(for: clips.map(\.media))
        let byEntry = Dictionary(assets.map { ($0.entry.id, $0.asset) }, uniquingKeysWith: { a, _ in a })
        return clips.compactMap { clip in byEntry[clip.media.id].map { (clip, $0) } }
    }
}

/// The session's clips one at a time, large: a video plays (and loops) as soon
/// as it is on screen, ‹ › and the strip underneath move between them, the
/// line under the picture is what to look for.
struct SessionClipViewer: View {
    let sessionId: UUID
    var canEdit = true
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var current: UUID
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?
    @State private var image: UIImage?
    @State private var note = ""
    @State private var confirmingRemove = false
    @FocusState private var noteFocused: Bool

    init(sessionId: UUID, start: UUID, canEdit: Bool = true) {
        self.sessionId = sessionId
        self.canEdit = canEdit
        _current = State(initialValue: start)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var clips: [SessionClip] {
        dataManager.sessionEvents.first { $0.id == sessionId }?.curriculum.clips ?? []
    }

    var body: some View {
        let found = SessionClipAssets.resolve(clips)
        let index = found.firstIndex { $0.clip.id == current }
        VStack(spacing: 12) {
            ZStack {
                Color.black
                if let player {
                    VideoPlayer(player: player)
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityIdentifier("session.clips.stage")

            if canEdit {
                TextField(isChinese ? "要看什么（可选）" : "What to look for (optional)", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.body)
                    .focused($noteFocused)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
                    .onChange(of: noteFocused) { _, focused in if !focused { saveNote() } }
                    .onSubmit { saveNote() }
                    .accessibilityIdentifier("session.clips.note")
            } else if !note.isEmpty {
                Text(note).font(.body).frame(maxWidth: .infinity, alignment: .leading)
            }

            if found.count > 1 {
                HStack(spacing: 10) {
                    step("chevron.left", to: index.map { $0 - 1 }, in: found)
                        .accessibilityIdentifier("session.clips.previous")
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(found, id: \.clip.id) { item in
                                    Button { show(item.clip.id) } label: {
                                        VaultThumbnail(asset: item.asset)
                                            .frame(width: 84, height: 56)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.accentColor, lineWidth: item.clip.id == current ? 3 : 0))
                                    }
                                    .buttonStyle(.plain)
                                    .id(item.clip.id)
                                }
                            }
                        }
                        .onChange(of: current) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                    step("chevron.right", to: index.map { $0 + 1 }, in: found)
                        .accessibilityIdentifier("session.clips.next")
                }
            }
        }
        .padding()
        .navigationTitle(index.map { isChinese ? "片段 \($0 + 1) / \(found.count)" : "Clip \($0 + 1) of \(found.count)" }
                         ?? (isChinese ? "视频片段" : "Clips"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isChinese ? "完成" : "Done") { saveNote(); dismiss() }
            }
            if canEdit {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { move(-1) } label: { Label(isChinese ? "往前移" : "Move earlier", systemImage: "arrow.left") }
                            .disabled(clips.first?.id == current)
                        Button { move(1) } label: { Label(isChinese ? "往后移" : "Move later", systemImage: "arrow.right") }
                            .disabled(clips.last?.id == current)
                        Button(role: .destructive) { confirmingRemove = true } label: {
                            Label(isChinese ? "从这节课移出（“照片”中保留）" : "Remove from this session (stays in Photos)",
                                  systemImage: "minus.circle")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityIdentifier("session.clips.more")
                }
            }
        }
        .confirmationDialog(isChinese ? "从这节课移出？" : "Remove from this session?",
                            isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button(isChinese ? "移出" : "Remove", role: .destructive) { remove(found) }
        } message: {
            Text(isChinese ? "它仍保留在“照片”App 中。" : "It stays in your Photos library.")
        }
        .task(id: current) { await load() }
        .onDisappear { player?.pause() }
    }

    private func step(_ symbol: String, to target: Int?, in found: [(clip: SessionClip, asset: PHAsset)]) -> some View {
        let valid = target.map { found.indices.contains($0) } ?? false
        return Button { if let target, valid { show(found[target].clip.id) } } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold))
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .disabled(!valid)
        .opacity(valid ? 1 : 0.35)
    }

    private func show(_ id: UUID) {
        guard id != current else { return }
        saveNote()
        current = id
    }

    private func load() async {
        player?.pause()
        player = nil; looper = nil; image = nil
        note = clips.first { $0.id == current }?.note ?? ""
        guard let clip = clips.first(where: { $0.id == current }),
              let asset = PhotoVault.assets(for: [clip.media]).first?.asset else { return }
        let shown = current
        if asset.mediaType == .video {
            guard let av = await VideoPost.asset(for: asset), shown == current else { return }
            let queue = AVQueuePlayer()
            looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(asset: av))
            player = queue
            queue.play()
        } else {
            let picture = await PhotoVault.fullImage(asset)
            if shown == current { image = picture }
        }
    }

    private func saveNote() {
        let id = current
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        dataManager.setSessionClips(sessionId: sessionId) { list in
            guard let i = list.firstIndex(where: { $0.id == id }) else { return }
            list[i].note = text.isEmpty ? nil : text
        }
    }

    private func move(_ step: Int) {
        let id = current
        dataManager.setSessionClips(sessionId: sessionId) { $0 = SessionClips.moving(id, by: step, in: $0) }
    }

    private func remove(_ found: [(clip: SessionClip, asset: PHAsset)]) {
        let id = current
        let next = found.first { $0.clip.id != id }?.clip.id
        player?.pause()
        dataManager.setSessionClips(sessionId: sessionId) { $0.removeAll { $0.id == id } }
        if let next { current = next } else { dismiss() }
    }
}
