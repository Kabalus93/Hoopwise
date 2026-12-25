import SwiftUI
import PhotosUI
import Photos
import AVKit

// A SESSION'S CLIPS ON SCREEN (3 Dec 2026, Luther — Models/SessionClips.swift).
// On a PRIVATE session's Plan tab, where a group session has its plays: a card
// of the videos and photos the coach picked from Photos for this session, and a
// viewer that plays them one after another while coaching. The footage stays in
// Photos; the session keeps the list (setSessionClips), so the iPad and the Mac
// show the same clips through iCloud Photos. A MEDIA DRILL (Models/MediaDrill.
// swift) keeps its clips the same way and shows the same card and viewer on
// its page — `ClipOwner` says whose clips these are.

struct ClipsCard: View {
    let owner: ClipOwner
    var canEdit = true
    @EnvironmentObject var dataManager: DataManager
    @State private var picked: [PhotosPickerItem] = []
    @State private var opened: SessionClip?
    @State private var access = PhotoVault.hasAccess
    @State private var offlineFiles = Set<URL>()
    /// Select several to remove at once (18 Dec 2026).
    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var question: MediaRemoveQuestion?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var clips: [SessionClip] { dataManager.clips(of: owner) }
    private var fromWords: String {
        switch owner {
        case .session: return isChinese ? "这节课" : "this session"
        case .drill: return isChinese ? "这个训练" : "this drill"
        case .play: return isChinese ? "这套战术" : "this play"
        case .study: return isChinese ? "这项研究" : "this study"
        }
    }
    private var id: String { owner.idPrefix }
    private var title: String {
        if case .play = owner { return isChinese ? "比赛录像" : "Game footage" }
        return isChinese ? "视频片段" : "Clips"
    }
    private var emptyText: String {
        switch owner {
        case .session:
            return isChinese
                ? "这节课要用的视频：你保存或录屏的片段，也可以是照片。用 + 从“照片”添加，上课时在这里打开；通过 iCloud 照片，你的其他设备上也能看到。"
                : "Footage for this session: clips you saved or screen-recorded, or photos. Add them from Photos with +, open them here while you coach. Through iCloud Photos they show on your other devices too."
        case .drill:
            return isChinese
                ? "这个训练的视频：用 + 从“照片”添加。视频仍在“照片”里，通过 iCloud 照片在你的其他设备上也能看到。"
                : "This drill's footage: add clips from Photos with +. They stay in Photos and show on your other devices through iCloud Photos."
        case .play:
            return isChinese
                ? "用 + 从“照片”添加这套战术的比赛短片，看它在场上真正跑出来的样子：可拖动、慢放、逐帧、循环一段。"
                : "Add short clips of this play from Photos with + to study it as it really ran: scrub, slow down, step by frame, loop a moment."
        case .study:
            return isChinese
                ? "这一项的片段：你录屏或保存的比赛画面。用 + 从“照片”添加，打开后可拖动、慢放、逐帧、循环一段；视频仍在“照片”里，通过 iCloud 照片在你的其他设备上也能看到。"
                : "Clips of this part of the player's game: footage you screen-recorded or saved. Add them from Photos with +, then scrub, slow down, step by frame, loop a moment. They stay in Photos and show on your other devices through iCloud Photos."
        }
    }

    var body: some View {
        let found = SessionClipAssets.resolve(clips)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Label {
                    Text(title.uppercased()).font(.caption2.weight(.bold)).monospaced()
                } icon: {
                    Image(systemName: "film.stack").font(.caption)
                }
                .foregroundStyle(Color.accentColor)
                if !clips.isEmpty {
                    Text("· \(clips.count)").font(.caption2.weight(.bold)).monospaced().foregroundStyle(Color.accentColor)
                }
                Spacer()
                if canEdit && clips.count > 1 {
                    Button(selecting ? (isChinese ? "取消" : "Cancel") : (isChinese ? "选择" : "Select")) {
                        selecting.toggle()
                        selected = []
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("\(id).select")
                }
                if canEdit && !selecting {
                    VaultAddButton(picked: $picked,
                                   matching: .any(of: [.videos, .images]), identifier: "\(id).add")
                }
            }
            if clips.isEmpty {
                Text(emptyText)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !access && found.isEmpty {
                Button { Task { access = await PhotoVault.requestAccess() } } label: {
                    Label(isChinese ? "允许访问照片以查看" : "Allow access to Photos to see them", systemImage: "lock").font(.subheadline)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(found.enumerated()), id: \.element.clip.id) { index, item in
                            let on = selected.contains(item.clip.id)
                            Button {
                                if selecting {
                                    if on { selected.remove(item.clip.id) } else { selected.insert(item.clip.id) }
                                } else {
                                    opened = item.clip
                                }
                            } label: { tile(index, item.clip, item.asset, picked: on) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    if canEdit && !selecting {
                                        Button(role: .destructive) {
                                            question = MediaRemoveQuestion(picks: [.clip(owner: owner, clip: item.clip.id)], from: fromWords)
                                        } label: { Label(isChinese ? "移出（“照片”中保留）" : "Remove (stays in Photos)", systemImage: "minus.circle") }
                                        Button { selecting = true; selected = [item.clip.id] } label: {
                                            Label(isChinese ? "选择多个…" : "Select Several…", systemImage: "checkmark.circle")
                                        }
                                    }
                                }
                                .accessibilityIdentifier("\(id).clip")
                        }
                    }
                }
                if found.count < clips.count {
                    let missing = clips.count - found.count
                    Text(isChinese ? "有 \(missing) 个还不在这台设备的“照片”里（iCloud 照片同步后出现）。"
                                   : "\(missing) not in Photos on this device yet (they appear once iCloud Photos has them).")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("\(id).missing")
                }
                if selecting {
                    MediaSelectionBar(count: selected.count, total: clips.count,
                                      selectAll: { selected = Set(clips.map(\.id)) },
                                      selectNone: { selected = [] },
                                      remove: {
                                          question = MediaRemoveQuestion(
                                            picks: Set(selected.map { MediaPick.clip(owner: owner, clip: $0) }), from: fromWords)
                                      })
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
        .mediaRemoveDialog($question, dataManager: dataManager) { selected = []; selecting = false }
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            file(ids)
        }
        .sheet(item: $opened) { clip in
            NavigationStack { ClipViewer(owner: owner, start: clip.id, canEdit: canEdit) }
                .environmentObject(dataManager)
                .presentationSizing(.page)
        }
        .onReceive(NotificationCenter.default.publisher(for: FilmPreviews.didChange)) { _ in
            offlineFiles = Set(clips.compactMap { FilmPreviews.local($0) })
        }
        .task(id: clips) {
            offlineFiles = Set(clips.compactMap { FilmPreviews.local($0) })
            if !access && clips.contains(where: { $0.media.file == nil && FilmPreviews.local($0) == nil }) {
                access = await PhotoVault.requestAccess()
            }
        }
        #if DEBUG
        // HOOPWISE_CLIPS_OPEN=1: the first clip opens in the viewer by itself.
        .task(id: clips.count) {
            if opened == nil, ProcessInfo.processInfo.environment["HOOPWISE_CLIPS_OPEN"] == "1", let first = clips.first {
                try? await Task.sleep(for: .seconds(1))
                opened = first
            }
        }
        #endif
    }

    /// One clip in the strip: its picture (numbered; trimmed and how many
    /// moments), what to look for, and the moments marked in it — where the
    /// observations about this clip live.
    private func tile(_ index: Int, _ clip: SessionClip, _ asset: PHAsset?, picked: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Group {
                if let file = FilmPreviews.url(clip), offlineFiles.contains(file) {
                    FilmFileThumb(media: clip.media, side: 340, local: file)
                } else if let asset { VaultThumbnail(asset: asset, side: 340) }
                else { FilmFileThumb(media: clip.media, side: 340) }
            }
                .frame(width: 168, height: 108)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .mediaSelectable(selecting, picked: picked)
                .overlay(alignment: .topLeading) {
                    Text("\(index + 1)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Circle().fill(.black.opacity(0.55)))
                        .padding(6)
                }
                .overlay(alignment: .bottomLeading) { studyBadge(clip) }
            if let note = clip.trimmedNote {
                Text(note)
                    .font(.caption).foregroundStyle(.primary)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(width: 168, alignment: .leading)
            }
            if let marks = ClipMoments.summary(clip.allMoments) {
                Text(marks)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(3).multilineTextAlignment(.leading)
                    .frame(width: 168, alignment: .leading)
            }
        }
    }

    /// On a thumbnail: scissors when the clip is trimmed, and its moments' count.
    @ViewBuilder
    private func studyBadge(_ clip: SessionClip) -> some View {
        let count = clip.moments?.count ?? 0
        if count > 0 || clip.trim != nil {
            HStack(spacing: 4) {
                if clip.trim != nil {
                    Image(systemName: "scissors").font(.system(size: 9, weight: .bold))
                }
                if count > 0 {
                    Image(systemName: "bookmark.fill").font(.system(size: 9, weight: .bold))
                    Text("\(count)").font(.caption2.weight(.semibold).monospacedDigit())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Capsule().fill(.black.opacity(0.55)))
            .padding(5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(studyBadgeLabel(moments: count, trimmed: clip.trim != nil))
        }
    }

    private func studyBadgeLabel(moments: Int, trimmed: Bool) -> String {
        var parts: [String] = []
        if trimmed { parts.append(isChinese ? "已剪辑" : "trimmed") }
        if moments > 0 {
            parts.append(isChinese ? "\(moments) 个标记" : (moments == 1 ? "1 moment" : "\(moments) moments"))
        }
        return parts.joined(separator: isChinese ? "，" : ", ")
    }

    private func file(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            access = await PhotoVault.requestAccess()
            var session: UUID?
            if case .session(let sessionId) = owner { session = sessionId }
            let new = PhotoVault.entries(localIds: ids, sessionId: session)
            dataManager.setClips(of: owner) { $0 = SessionClips.adding(new, to: $0) }
        }
    }
}

/// A clip's picture: its Photos asset, or a frame of its film file.
struct ClipThumb: View {
    let media: VaultPhoto
    let asset: PHAsset?
    var side: CGFloat = 220
    var body: some View {
        if let asset { VaultThumbnail(asset: asset, side: side) } else { FilmFileThumb(media: media, side: side) }
    }
}

/// The clips that are in Photos on this device, in the session's order.
enum SessionClipAssets {
    /// A clip of a film kept as a file (FilmFiles.swift) comes with no Photos
    /// asset; its picture is drawn from the file.
    static func resolve(_ clips: [SessionClip]) -> [(clip: SessionClip, asset: PHAsset?)] {
        let assets = PhotoVault.hasAccess ? PhotoVault.assets(for: clips.map(\.media)) : []
        let byEntry = Dictionary(assets.map { ($0.entry.id, $0.asset) }, uniquingKeysWith: { a, _ in a })
        return clips.compactMap { clip -> (clip: SessionClip, asset: PHAsset?)? in
            if FilmPreviews.local(clip) != nil { return (clip, byEntry[clip.media.id]) }
            if clip.media.file != nil, FilmFiles.url(for: clip.media) != nil { return (clip, nil) }
            return byEntry[clip.media.id].map { (clip, $0) }
        }
    }
}

/// The clips one at a time, large. A video opens in the COACHING PLAYER
/// (CoachingVideoPlayer: scrub bar, frame steps, slow motion, a drag across
/// the picture) and loops; ‹ › and the strip underneath move between clips;
/// the line under the picture is what to look for. Under a video's player
/// sits the STUDY BAR (ClipMomentsViews.swift — 9 Dec 2026): the clip's trim
/// and its moments. A photo has neither.
struct ClipViewer: View {
    let owner: ClipOwner
    var canEdit = true
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var current: UUID
    @State private var video: AVAsset?
    @State private var image: UIImage?
    @State private var savingAsDrill: SessionClip?
    @State private var note = ""
    @State private var confirmingRemove = false
    /// The viewer's own playback, shared with the player: the study bar reads
    /// the frame on screen from it and sends the picture to a moment.
    @State private var playback = ClipPlayback()
    /// The whole clip is on screen for now although it is trimmed (a moment
    /// outside the trim was opened, or the coach asked). Never stored.
    @State private var showsWhole = false
    @State private var requestedMoment: ClipMoment?
    @State private var localTrim: ClipTrim?
    @State private var unavailable = false
    @State private var attempt = 0
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.verticalSizeClass) private var vertical
    @FocusState private var noteFocused: Bool

    init(owner: ClipOwner, start: UUID, canEdit: Bool = true) {
        self.owner = owner
        self.canEdit = canEdit
        _current = State(initialValue: start)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var clips: [SessionClip] { dataManager.clips(of: owner) }
    private var id: String { owner.idPrefix }

    var body: some View {
        let found = SessionClipAssets.resolve(clips)
        let index = found.firstIndex { $0.clip.id == current }
        let shown = clips.first { $0.id == current }
        let landscape = vertical == .compact
        let layout = landscape ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 12))
        layout {
            Group {
                if let video {
                    CoachingVideoPlayer(asset: video, identifier: "\(id).player", playback: playback,
                                        trim: showsWhole ? nil : shown?.trim,
                                        marks: (shown?.moments ?? []).map(\.time),
                                        condensed: horizontal == .compact || vertical == .compact,
                                        sourceOffset: localTrim?.start ?? 0)
                } else {
                    ZStack {
                        Color.black
                        if let image {
                            Image(uiImage: image).resizable().scaledToFit()
                        } else if unavailable {
                            Button(isChinese ? "重新加载片段" : "Retry loading clip") { attempt += 1 }.buttonStyle(.borderedProminent)
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(id).stage")

            if landscape {
                ScrollView {
                    clipDetails(found, index: index, shown: shown)
                }
                .scrollDismissesKeyboard(.interactively)
                .frame(width: 280)
            } else {
                clipDetails(found, index: index, shown: shown)
            }
        }
        .padding(landscape ? 6 : 16)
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
                        if canSaveAsDrill {
                            Button {
                                saveNote()
                                savingAsDrill = clips.first { $0.id == current }
                            } label: {
                                Label(isChinese ? "存为视频训练…" : "Save as a media drill…", systemImage: "square.and.arrow.down.on.square")
                            }
                        }
                        Button(role: .destructive) { confirmingRemove = true } label: {
                            Label(removeLabel, systemImage: "minus.circle")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityIdentifier("\(id).more")
                }
            }
        }
        .sheet(item: $savingAsDrill) { clip in
            MediaDrillForm(clips: [clip]).environmentObject(dataManager)
        }
        .confirmationDialog(removeTitle, isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button(isChinese ? "移出" : "Remove", role: .destructive) { remove(found) }
        } message: {
            Text(isChinese ? "它仍保留在“照片”App 中。" : "It stays in your Photos library.")
        }
        .onChange(of: current, initial: true) { _, id in note = clips.first { $0.id == id }?.note ?? "" }
        .task(id: "\(current)-\(attempt)") { await load() }
        .onChange(of: showsWhole) { _, whole in
            if whole && localTrim != nil { attempt += 1 }
        }
        .onChange(of: playback.duration) { _, duration in
            guard duration > 0, localTrim == nil, let moment = requestedMoment else { return }
            requestedMoment = nil
            if let range = ClipMoments.loop(of: moment, frame: playback.frame, duration: duration) {
                playback.repeatStretch(range)
            } else { playback.jump(to: moment.time) }
        }
        .onChange(of: shown?.trim) { _, trim in
            if localTrim != nil && trim != localTrim { attempt += 1 }
        }
    }

    private func clipDetails(_ found: [(clip: SessionClip, asset: PHAsset?)], index: Int?, shown: SessionClip?) -> some View {
        VStack(spacing: 12) {
            // A video's trim and moments (a photo has neither). Read-only,
            // the bar shows only when there is something to open: moments,
            // or a trim to look past.
            if video != nil, canEdit || !(shown?.moments ?? []).isEmpty || shown?.trim != nil {
                ClipStudyBar(owner: owner, clipId: current, canEdit: canEdit, playback: playback, showsWhole: $showsWhole, requestedMoment: $requestedMoment)
                    .id(current)
            }

            if canEdit {
                TextField(isChinese ? "要看什么（可选）" : "What to look for (optional)", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.body)
                    .focused($noteFocused)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
                    .onChange(of: noteFocused) { _, focused in if !focused { saveNote() } }
                    .onSubmit { saveNote() }
                    .accessibilityIdentifier("\(id).note")
            } else if !note.isEmpty {
                Text(note).font(.body).frame(maxWidth: .infinity, alignment: .leading)
            }

            if found.count > 1 {
                HStack(spacing: 10) {
                    step("chevron.left", to: index.map { $0 - 1 }, in: found)
                        .accessibilityIdentifier("\(id).previous")
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(found, id: \.clip.id) { item in
                                    Button { show(item.clip.id) } label: {
                                        Group {
                                            if let file = FilmPreviews.local(item.clip) {
                                                FilmFileThumb(media: item.clip.media, local: file)
                                            } else if let asset = item.asset { VaultThumbnail(asset: asset) }
                                            else { FilmFileThumb(media: item.clip.media) }
                                        }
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
                        .accessibilityIdentifier("\(id).next")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// A session's clip or a studied player's can become a media drill —
    /// the way footage reaches a session's plan.
    private var canSaveAsDrill: Bool {
        switch owner {
        case .session, .study: return true
        case .drill, .play: return false
        }
    }

    private var removeLabel: String {
        switch owner {
        case .session: return isChinese ? "从这节课移出（“照片”中保留）" : "Remove from this session (stays in Photos)"
        case .drill: return isChinese ? "从这个训练移出（“照片”中保留）" : "Remove from this drill (stays in Photos)"
        case .play: return isChinese ? "从这套战术移出（“照片”中保留）" : "Remove from this play (stays in Photos)"
        case .study: return isChinese ? "从这项研究移出（“照片”中保留）" : "Remove from this study (stays in Photos)"
        }
    }
    private var removeTitle: String {
        switch owner {
        case .session: return isChinese ? "从这节课移出？" : "Remove from this session?"
        case .drill: return isChinese ? "从这个训练移出？" : "Remove from this drill?"
        case .play: return isChinese ? "从这套战术移出？" : "Remove from this play?"
        case .study: return isChinese ? "从这项研究移出？" : "Remove from this study?"
        }
    }

    private func step(_ symbol: String, to target: Int?, in found: [(clip: SessionClip, asset: PHAsset?)]) -> some View {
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
        // The picture goes first: the old clip's player must never be handed
        // the next clip's trim and moments.
        video = nil
        image = nil
        requestedMoment = nil
        showsWhole = false
        current = id
    }

    private func load() async {
        video = nil; image = nil
        unavailable = false
        localTrim = nil
        defer { if !Task.isCancelled && video == nil && image == nil { unavailable = true } }
        guard let clip = clips.first(where: { $0.id == current }) else { return }
        let shown = current
        if !showsWhole, let file = FilmPreviews.local(clip) {
            localTrim = clip.trim
            video = AVURLAsset(url: file)
            return
        }
        if clip.media.file != nil || clip.media.parts != nil {
            // A clip of a film kept as a file (FilmFiles.swift).
            guard let av = await FilmFiles.video(clip.media), !Task.isCancelled, shown == current else { return }
            FilmPreviews.sourceOpened(clip.media, asset: av)
            video = av
            return
        }
        guard let asset = PhotoVault.assets(for: [clip.media]).first?.asset else { return }
        if asset.mediaType == .video {
            guard let av = await VideoPost.asset(for: asset), !Task.isCancelled, shown == current else { return }
            FilmPreviews.sourceOpened(clip.media, asset: av)
            video = av
        } else {
            let picture = await PhotoVault.fullImage(asset)
            if !Task.isCancelled, shown == current { image = picture }
        }
    }

    private func saveNote() {
        let id = current
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        dataManager.setClips(of: owner) { list in
            guard let i = list.firstIndex(where: { $0.id == id }) else { return }
            list[i].note = text.isEmpty ? nil : text
        }
    }

    private func move(_ step: Int) {
        let id = current
        dataManager.setClips(of: owner) { $0 = SessionClips.moving(id, by: step, in: $0) }
    }

    private func remove(_ found: [(clip: SessionClip, asset: PHAsset?)]) {
        let id = current
        let next = found.first { $0.clip.id != id }?.clip.id
        let undo = dataManager.remove([.clip(owner: owner, clip: id)])
        MediaUndoCenter.shared.offer(undo, message: isChinese ? "已移出 1 个片段" : "Removed 1 clip", dataManager: dataManager)
        if let next { current = next } else { dismiss() }
    }
}
