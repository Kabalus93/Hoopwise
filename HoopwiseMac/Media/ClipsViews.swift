import AVFoundation
import SwiftUI
import PhotosUI
import Photos
import UniformTypeIdentifiers

// CLIPS (LEDGER PLN-038…046): footage NAMED in Photos (never copied), kept on
// a private session — and, through ClipOwner, on a media drill, a play or a
// studied player. Add from Photos, from Files (imported into Photos so the
// iPhone and iPad see it) or by dropping files; open one to study it in the
// coaching player with its note, moments and trim.

/// The clips of an owner as rows: thumbnail, length, note, moments.
struct ClipsList: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let owner: ClipOwner
    let canEdit: Bool
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickerShown = false
    @State private var importing = false
    @State private var viewing: SessionClip?
    @State private var dropTargeted = false
    /// Several clips picked (click, ⌘-click) to remove at once (18 Dec 2026).
    @State private var selected: Set<UUID> = []

    private var clips: [SessionClip] { data.clips(of: owner) }

    var body: some View {
        let clips = clips
        let available = Set(PhotoVault.assets(for: clips.map(\.media)).map(\.entry))
        // A clip of a film kept as a file (FilmFiles.swift) is here when its file is.
        let missing = clips.filter { clip in
            FilmPreviews.local(clip) == nil && !available.contains(clip.media)
                && !FilmFiles.hasLinkedSource(clip.media) && FilmFiles.url(for: clip.media) == nil
        }.count
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                ClipRow(clip: clip, number: index + 1)
                    .padding(2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(selected.contains(clip.id) ? 0.18 : 0)))
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { viewing = clip }
                    .onTapGesture {
                        if NSEvent.modifierFlags.contains(.command) {
                            if selected.contains(clip.id) { selected.remove(clip.id) } else { selected.insert(clip.id) }
                        } else {
                            selected = selected == [clip.id] ? [] : [clip.id]
                        }
                    }
                    .contextMenu {
                        Button(tr("Open", "打开")) { viewing = clip }
                        if canEdit {
                            Button(tr("Move Earlier", "前移")) { edit(tr("Move Clip", "移动片段")) { SessionClips.moving(clip.id, by: -1, in: &$0) } }
                                .disabled(index == 0)
                            Button(tr("Move Later", "后移")) { edit(tr("Move Clip", "移动片段")) { SessionClips.moving(clip.id, by: 1, in: &$0) } }
                                .disabled(index == clips.count - 1)
                            Divider()
                            Button(selected.contains(clip.id) && selected.count > 1
                                   ? tr("Remove \(selected.count) Clips (Stay in Photos)", "移除 \(selected.count) 个片段（照片中保留）")
                                   : tr("Remove (Stays in Photos)", "移除（照片中保留）"), role: .destructive) {
                                let ids = selected.contains(clip.id) ? selected : [clip.id]
                                edit(tr("Remove Clips", "移除片段")) { $0.removeAll { ids.contains($0.id) } }
                                selected = []
                            }
                        }
                    }
            }
            if clips.isEmpty {
                Text(tr("No clips yet. Add footage from Photos or Files, or drop video files here.",
                        "还没有片段。从照片或文件添加，或把视频文件拖到这里。"))
                    .font(.mac(.callout)).foregroundStyle(.tertiary)
            }
            if missing > 0 {
                Text(tr("\(missing) not in Photos on this Mac yet", "\(missing) 个还没同步到这台 Mac 的照片"))
                    .font(.mac(.caption)).foregroundStyle(.orange)
            }
            if canEdit {
                HStack {
                    Button(tr("Add from Photos…", "从照片添加…")) { pickerShown = true }
                    Button(tr("Add from Files…", "从文件添加…")) { importing = true }
                    Spacer()
                    if clips.count > 1 {
                        Button(tr("Select All", "全选")) { selected = Set(clips.map(\.id)) }
                    }
                    if !selected.isEmpty {
                        Button(tr("Remove \(selected.count) Selected", "移除已选 \(selected.count) 个"), role: .destructive) {
                            let ids = selected
                            edit(tr("Remove Clips", "移除片段")) { $0.removeAll { ids.contains($0.id) } }
                            selected = []
                        }
                        .accessibilityIdentifier("clips.removeSelected")
                    }
                }
                .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: dropTargeted ? 2 : 0))
        .dropDestination(for: URL.self) { urls, _ in
            guard canEdit else { return false }
            importFiles(urls); return true
        } isTargeted: { dropTargeted = $0 }
        .photosPicker(isPresented: $pickerShown, selection: $picked, matching: .any(of: [.videos, .images]), photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            add(localIds: ids)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .image], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { importFiles(urls) }
        }
        .sheet(item: $viewing) { clip in
            ClipViewer(owner: owner, startClip: clip.id, canEdit: canEdit).environmentObject(data)
        }
    }

    private func importFiles(_ urls: [URL]) {
        Task {
            let scoped = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
            let ids = await VaultFileImport.importIntoPhotos(urls)
            for (url, on) in scoped where on { url.stopAccessingSecurityScopedResource() }
            add(localIds: ids)
        }
    }

    private func add(localIds: [String]) {
        guard !localIds.isEmpty else { return }
        let entries = PhotoVault.entries(localIds: localIds)
        edit(tr("Add Clips", "添加片段")) { $0 = SessionClips.adding(entries, to: $0) }
    }

    private func edit(_ action: String, _ change: (inout [SessionClip]) -> Void) {
        let before = data.clips(of: owner)
        data.setClips(of: owner, change)
        let owner = owner
        undoManager?.registerUndo(withTarget: data) { dm in dm.setClips(of: owner) { $0 = before } }
        undoManager?.setActionName(action)
    }
}

private extension SessionClips {
    static func moving(_ id: UUID, by step: Int, in clips: inout [SessionClip]) {
        clips = moving(id, by: step, in: clips)
    }
}

/// One clip: its thumbnail (from Photos), number, note and moments.
private struct ClipRow: View {
    let clip: SessionClip
    let number: Int
    @State private var thumb: NSImage?
    @State private var length: Double?

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                if let thumb { Image(nsImage: thumb).resizable().scaledToFill() }
                if let length { Text(ClipTime.label(length)).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                    .padding(3).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 3)).padding(3) }
            }
            .frame(width: 96, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Clip \(number)", "片段 \(number)")).font(.mac(.body).weight(.medium))
                if let note = clip.note, !note.isEmpty { Text(note).font(.mac(.callout)).foregroundStyle(.secondary).lineLimit(2) }
                let moments = clip.moments ?? []
                if !moments.isEmpty || clip.trim != nil {
                    Text(([clip.trim != nil ? tr("Trimmed", "已修剪") : nil]
                          + moments.prefix(3).map { "\(ClipTime.label($0.time)) \($0.name)" }).compactMap { $0 }.joined(separator: " · "))
                        .font(.mac(.caption)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
        }
        .task(id: clip) {
            if clip.media.file != nil || FilmPreviews.local(clip) != nil {
                thumb = await FilmFiles.thumbnail(clip.media, side: 200, local: FilmPreviews.local(clip)).map { NSImage(cgImage: $0, size: .zero) }
                if let trim = clip.trim { length = trim.end - trim.start }
                return
            }
            guard let asset = PhotoVault.assets(for: [clip.media]).first?.asset else { return }
            thumb = await PhotoVault.image(asset, side: 200)
            if asset.mediaType == .video { length = asset.duration }
        }
    }
}

/// Study one clip: the coaching player, ‹ › between clips, what to look for,
/// moments (K marks the frame on screen), trim to the marked loop.
struct ClipViewer: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let owner: ClipOwner
    let startClip: UUID
    let canEdit: Bool

    @State private var current: UUID?
    @State private var playback = ClipPlayback()
    @State private var note = ""
    @State private var photo: NSImage?
    @State private var isVideo = true
    @State private var naming = false
    @State private var momentName = ""
    /// A trimmed clip shown whole for now (view state; nothing stored).
    @State private var showsWhole = false

    private var clips: [SessionClip] { data.clips(of: owner) }
    private var clip: SessionClip? { clips.first { $0.id == (current ?? startClip) } }

    var body: some View {
        let clips = clips
        let index = clips.firstIndex { $0.id == clip?.id } ?? 0
        VStack(spacing: 0) {
            HStack {
                Text(tr("Clip \(index + 1) of \(clips.count)", "片段 \(index + 1)/\(clips.count)")).font(.headline)
                Spacer()
                Button { show(clips[index - 1].id) } label: { Image(systemName: "chevron.left") }
                    .disabled(index == 0).help(tr("Previous clip (⌘[)", "上一个（⌘[）")).keyboardShortcut("[")
                Button { show(clips[index + 1].id) } label: { Image(systemName: "chevron.right") }
                    .disabled(index >= clips.count - 1).help(tr("Next clip (⌘])", "下一个（⌘]）")).keyboardShortcut("]")
                Button(tr("Done", "完成")) { saveNote(); dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
            Divider()
            HStack(alignment: .top, spacing: 16) {
                Group {
                    if isVideo {
                        CoachingPlayer(playback: playback, marks: (clip?.moments ?? []).map(\.time))
                    } else if let photo {
                        Image(nsImage: photo).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        ContentUnavailableView(tr("Not on This Mac Yet", "还没同步到这台 Mac"), systemImage: "icloud.and.arrow.down",
                                               description: Text(tr("iCloud Photos brings it over when it can.", "iCloud 照片同步后即可查看。")))
                    }
                }
                .frame(minWidth: 520, maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("What to look for", "要看什么")).font(.headline)
                    TextField(tr("Note", "备注"), text: $note, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(3...8)
                        .disabled(!canEdit)
                        .onSubmit(saveNote)
                    if isVideo {
                        HStack {
                            Text(tr("Moments", "时刻")).font(.headline)
                            Spacer()
                            if canEdit {
                                Button(tr("Mark", "标记")) { momentName = ""; naming = true }
                                    .keyboardShortcut("k", modifiers: [])
                                    .help(tr("Mark the frame on screen — or the A–B loop (K)", "标记当前画面或 A–B 循环（K）"))
                                Menu(tr("Trim", "修剪")) {
                                    Button(tr("Start Here", "从这里开始")) { trim(start: playback.time, end: nil) }
                                    Button(tr("End Here", "到这里结束")) { trim(start: nil, end: playback.time) }
                                    if let loop = playback.loop {
                                        Button(tr("Trim to the Marked Loop", "修剪为标记的循环")) { trim(start: loop.lowerBound, end: loop.upperBound); playback.clearLoop() }
                                    }
                                    if clip?.trim != nil {
                                        Divider()
                                        Button(tr("Remove the Trim", "取消修剪")) { setTrim(nil) }
                                    }
                                }
                                .fixedSize()
                            }
                        }
                        if let trim = clip?.trim {
                            HStack(spacing: 6) {
                                Image(systemName: "scissors").foregroundStyle(.orange)
                                Text(showsWhole ? tr("Showing the whole clip", "正在显示整段")
                                                : tr("Trimmed to \(ClipTime.label(trim.start))–\(ClipTime.label(trim.end))", "已修剪为 \(ClipTime.label(trim.start))–\(ClipTime.label(trim.end))"))
                                    .font(.callout).foregroundStyle(.secondary)
                                Spacer()
                                Button(showsWhole ? tr("Back to the Trimmed Part", "回到修剪的部分") : tr("Show the Whole Clip", "显示整段")) {
                                    showsWhole.toggle()
                                    if let clip { loadMovie(clip) }
                                }
                                .accessibilityIdentifier("\(owner.idPrefix).player.trim.whole")
                            }
                        }
                        ForEach(clip?.moments ?? []) { m in
                            HStack {
                                Button { m.end.map { playback.repeatStretch(m.time...$0) } ?? playback.jump(to: m.time) } label: {
                                    Text(ClipMoments.label(m)).monospacedDigit()
                                }
                                .buttonStyle(.link)
                                Spacer()
                                if canEdit {
                                    Button { removeMoment(m.id) } label: { Image(systemName: "minus.circle") }
                                        .buttonStyle(.borderless).accessibilityLabel(tr("Delete \(m.name)", "删除\(m.name)"))
                                }
                            }
                        }
                        if (clip?.moments ?? []).isEmpty {
                            Text(tr("Mark a frame with K, or a stretch with A, B then K.", "按 K 标记画面，或按 A、B 再按 K 标记一段。"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .frame(width: 280)
            }
            .padding(16)
        }
        .frame(minWidth: 880, minHeight: 600)
        .onAppear { show(startClip) }
        .onDisappear { saveNote(); playback.stop() }
        .alert(tr("Name this moment", "给这个时刻命名"), isPresented: $naming) {
            TextField(tr("Name", "名称"), text: $momentName)
            Button(tr("Add", "添加")) { addMoment() }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        }
    }

    private func show(_ id: UUID) {
        saveNote()
        current = id
        showsWhole = false
        guard let clip = clips.first(where: { $0.id == id }) else { return }
        note = clip.note ?? ""
        playback.stop()
        photo = nil
        loadMovie(clip)
    }

    private func loadMovie(_ clip: SessionClip) {
        let whole = showsWhole
        Task {
            guard current == clip.id, whole == showsWhole else { return }
            if !whole, let file = FilmPreviews.local(clip) {
                isVideo = true
                await playback.load(AVURLAsset(url: file), trim: clip.trim, sourceOffset: clip.trim?.start ?? 0)
                return
            }
            if clip.media.file != nil || clip.media.parts != nil {
                isVideo = true
                if let av = await FilmFiles.video(clip.media), current == clip.id, whole == showsWhole {
                    FilmPreviews.sourceOpened(clip.media, asset: av)
                    await playback.load(av, trim: whole ? nil : clip.trim)
                }
                return
            }
            guard let asset = PhotoVault.assets(for: [clip.media]).first?.asset else { isVideo = false; return }
            if asset.mediaType == .video {
                isVideo = true
                if let av = await VideoPost.asset(for: asset), current == clip.id, whole == showsWhole {
                    FilmPreviews.sourceOpened(clip.media, asset: av)
                    await playback.load(av, trim: whole ? nil : clip.trim)
                }
            } else {
                isVideo = false
                photo = await PhotoVault.fullImage(asset)
            }
        }
    }

    private func saveNote() {
        guard canEdit, let clip, (clip.note ?? "") != note else { return }
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        data.setClips(of: owner) { clips in
            if let i = clips.firstIndex(where: { $0.id == clip.id }) { clips[i].note = text.isEmpty ? nil : text }
        }
    }

    private func edit(_ action: String, _ change: (inout [SessionClip]) -> Void) {
        let before = data.clips(of: owner)
        data.setClips(of: owner, change)
        let owner = owner
        undoManager?.registerUndo(withTarget: data) { dm in dm.setClips(of: owner) { $0 = before } }
        undoManager?.setActionName(action)
    }

    private func addMoment() {
        guard let clip else { return }
        let loop = playback.loop
        guard let m = ClipMoments.moment(name: momentName, note: nil, time: loop?.lowerBound ?? playback.time, end: loop?.upperBound,
                                         duration: playback.duration, frame: playback.frame) else { return }
        edit(tr("Add Moment", "添加时刻")) { $0 = SessionClips.setting(m, onClip: clip.id, in: $0) }
    }

    private func removeMoment(_ id: UUID) {
        guard let clip else { return }
        edit(tr("Delete Moment", "删除时刻")) { $0 = SessionClips.removing(moment: id, fromClip: clip.id, in: $0) }
    }

    private func trim(start: Double?, end: Double?) {
        let currentTrim = clip?.trim
        let s = start ?? currentTrim?.start ?? 0
        let e = end ?? currentTrim?.end ?? playback.duration
        setTrim(ClipMoments.trim(start: s, end: e, duration: playback.duration, frame: playback.frame))
    }

    private func setTrim(_ trim: ClipTrim?) {
        guard let clip else { return }
        edit(trim == nil ? tr("Remove Trim", "取消修剪") : tr("Trim", "修剪")) { $0 = SessionClips.setting(trim: trim, onClip: clip.id, in: $0) }
        if trim == nil { loadMovie(SessionClip(id: clip.id, media: clip.media)) } else { playback.setTrim(trim) }
    }
}
