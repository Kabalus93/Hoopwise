import SwiftUI
import AVKit
import AVFoundation
import Photos

// A VIDEO IN THE VAULT and its composer (26 Nov 2026). The vault takes videos
// as well as photos (the same index; the clip stays in Photos). A video opens
// here: it plays, and "Make a video with their stats" opens the composer —
// pick the overlay, the numbers, the frame and the part of the clip; the
// preview plays the overlay exactly as it will be exported.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

// MARK: - One video

struct VaultVideoView: View {
    let studentId: UUID
    let entry: VaultPhoto
    let asset: PHAsset
    var pushed = false
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    /// The coaching player, as on the Mac (19 Dec 2026, Luther: "On all video
    /// players make scrubbing the finger on the screen scrub through the
    /// film" — the system player's picture could not be dragged through).
    @State private var video: AVAsset?
    @State private var playback = ClipPlayback()
    @State private var composing = false
    @State private var confirmingRemove = false

    var body: some View {
        VStack(spacing: 16) {
            Group {
                if let video {
                    CoachingVideoPlayer(asset: video, identifier: "media.video.player", playback: playback)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let date = entry.takenAt {
                Text(date.formatted(date: .abbreviated, time: .shortened) + " · " + VideoTime.text(asset.duration))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button { playback.pause(); composing = true } label: {
                Label(isChinese ? "加上数据制作视频" : "Make a video with their stats", systemImage: "wand.and.stars")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("media.makeVideo")
        }
        .padding()
        .navigationTitle(isChinese ? "视频" : "Video")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !pushed {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button(role: .destructive) { confirmingRemove = true } label: {
                        Label(isChinese ? "从照片库中移出（视频保留）" : "Remove from vault (stays in Photos)", systemImage: "minus.circle")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog(isChinese ? "从这位学员的照片中移出？" : "Remove from this athlete's media?",
                            isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button(isChinese ? "移出" : "Remove", role: .destructive) {
                let undo = dataManager.remove([.vault(student: studentId, entry: entry.id)])
                MediaUndoCenter.shared.offer(undo, message: isChinese ? "已移出 1 个视频" : "Removed 1 video",
                                             dataManager: dataManager)
                dismiss()
            }
        } message: {
            Text(isChinese ? "视频仍保留在“照片”App 中。" : "The video stays in your Photos library.")
        }
        .task {
            if let av = await VideoPost.asset(for: asset) { video = av }
        }
        .onDisappear { playback.pause() }
        .fullScreenCover(isPresented: $composing) {
            if let student = dataManager.students.first(where: { $0.id == studentId }) {
                VideoPostComposer(student: student, clip: .photos(asset)).environmentObject(dataManager)
            }
        }
    }
}

// VideoTime lives with the overlays in Shared/Documents/VideoOverlayTemplates.swift.

// MARK: - The composer

struct VideoPostComposer: View {
    enum Clip {
        case photos(PHAsset)
        case asset(AVAsset)
    }

    let student: Student
    let clip: Clip
    var postSessionID: UUID? = nil
    var postGameID: UUID? = nil
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var source: AVAsset?
    @State private var total: Double = 0
    @State private var start: Double = 0
    @State private var length: Double = 15
    @State private var template: VideoOverlayTemplate = .neonFrame
    @State private var crop = CropEditor()
    @State private var collage = CollageEditor()
    @State private var stats: AthletePostFacts.Source = .lastGame
    @State private var aspect: VideoPostAspect = .story
    @State private var cut: VideoPost.Cut?
    @State private var player = AVPlayer()
    @State private var overlay: CALayer?
    @State private var exporting = false
    @State private var failed: String?
    @State private var sharing: URL?

    private var chinese: Bool { AreaLanguage.isChinese(.playerCard) }

    var facts: AthletePostFacts {
        let program = dataManager.programs.first { $0.id == student.programId }
        var f = AthletePostFacts.make(student: student, jersey: dataManager.player(for: student.id)?.jerseyNumber,
                                      colorHex: program?.colorHex ?? "#2A78D6",
                                      academy: ProgramGuideStore.academyName(for: dataManager.organizationScope.of(student)),
                                      sessions: dataManager.sessionEvents, source: stats, chinese: chinese,
                                      sessionID: postSessionID, gameID: postGameID)
        f.organizationId = dataManager.organizationScope.of(student)
        #if DEBUG
        if !f.hasStats, ProcessInfo.processInfo.environment["HOOPWISE_POST_SAMPLE"] == "1" { f = AthletePostDebug.sample(f) }
        #endif
        return f
    }

    /// The lengths offered: what fits in the clip, up to a minute.
    private var lengths: [Double] {
        let options: [Double] = [10, 15, 30, 60].filter { $0 < min(total, VideoPost.longest) }
        return options + [min(total, VideoPost.longest)]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                let wide = bounds.size.width > bounds.size.height
                let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
                layout {
                    preview
                        .frame(height: wide ? nil : bounds.size.height * 0.46)
                    ScrollView {
                        controls.disabled(exporting)
                    }
                    .frame(width: wide ? bounds.size.width * 0.48 : nil)
                }
            }
            .padding()
            .navigationTitle(isChinese ? "制作视频" : "Make a video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done") { player.pause(); dismiss() } }
            }
            .background { VideoSharePresenter(file: $sharing) }
        }
        .task { await load() }
        .onChange(of: start) { _, _ in recut() }
        .onChange(of: length) { _, value in start = min(start, max(0, total - value)); recut() }
        .onChange(of: aspect) { _, _ in recut() }
        .onChange(of: template) { _, _ in rebuildOverlay() }
        .onChange(of: stats) { _, _ in rebuildOverlay() }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { note in
            guard !crop.active, (note.object as? AVPlayerItem) === player.currentItem else { return }
            player.seek(to: .zero)
            player.play()
        }
        .onDisappear { player.pause(); cutTask?.cancel(); collage.cancel() }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if !facts.hasStats {
                Text(isChinese ? "这段时间没有比赛数据 — 换一个范围，或先记录比赛。"
                               : "No game stats for this — try another range, or score a game first.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            templateStrip
            if template == .finalFour {
                CollageControls(editor: collage, zh: isChinese, update: rebuildOverlay)
            }
            VStack(spacing: 8) {
                Picker(isChinese ? "数据" : "Stats", selection: $stats) {
                    ForEach(AthletePostFacts.Source.allCases) { Text($0.videoTitle(chinese: isChinese, sessionID: postSessionID, gameID: postGameID)).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("videoPost.source")
                Picker("", selection: $aspect) {
                    ForEach(VideoPostAspect.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("videoPost.aspect")
            }
            trim
            if let cut, max(cut.extra.width, cut.extra.height) > 0.5 {
                ReframeControls(editor: crop, player: player, cut: cut, changed: applyCrop)
            }
            consentLine
            Button(action: export) {
                Group {
                    if exporting {
                        HStack(spacing: 10) { ProgressView().tint(.white); Text(isChinese ? "正在生成视频…" : "Making the video…") }
                    } else {
                        Label(isChinese ? "分享视频" : "Share video", systemImage: "square.and.arrow.up")
                    }
                }
                .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .disabled(cut == nil || exporting || collage.busy || (template == .finalFour && collage.result.tiles.isEmpty))
            .accessibilityIdentifier("videoPost.share")
            if let failed {
                Text(failed).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    // MARK: Parts

    private var preview: some View {
        let size = aspect.size
        return GeometryReader { geo in
            let scale = min(geo.size.width / size.width, geo.size.height / size.height)
            ZStack {
                Color.black
                if cut != nil {
                    VideoPostPreview(player: player, overlay: overlay, renderSize: size)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(width: size.width * scale, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            // A sideways drag scrubs the preview; it plays on when let go.
            .modifier(ReframeSurface(editor: crop, player: player, cut: cut, changed: applyCrop))
            .allowsHitTesting(!exporting)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isChinese ? "预览" : "Preview")
        .accessibilityIdentifier("videoPost.preview")
    }

    private var templateStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(VideoOverlayTemplate.allCases) { t in
                        let on = template == t
                        Button { template = t } label: {
                            Label(t.title(chinese: isChinese), systemImage: t.symbol)
                                .font(.subheadline.weight(on ? .semibold : .regular))
                                .padding(.horizontal, 14).frame(minHeight: 38)
                                .foregroundStyle(on ? Color.white : Color.primary)
                                .background(Capsule().fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .id(t)
                        .accessibilityIdentifier("videoPost.template.\(t.rawValue)")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .onAppear { proxy.scrollTo(template, anchor: .center) }
            .onChange(of: template) { _, t in withAnimation { proxy.scrollTo(t, anchor: .center) } }
        }
    }

    @ViewBuilder private var trim: some View {
        if total > 0 {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isChinese ? "片段" : "Clip").font(.subheadline.weight(.semibold))
                    Text("\(VideoTime.text(start)) – \(VideoTime.text(min(total, start + length)))")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        ForEach(lengths, id: \.self) { l in
                            Button(VideoTime.text(l)) { length = l }
                        }
                    } label: {
                        Label(VideoTime.text(min(length, total)), systemImage: "timer").font(.subheadline)
                    }
                    .accessibilityIdentifier("videoPost.length")
                }
                if total - length > 0.5 {
                    Slider(value: $start, in: 0...max(0, total - length))
                        .accessibilityIdentifier("videoPost.start")
                }
            }
        }
    }

    private var consentLine: some View {
        let mayPost = dataManager.mayPublishMedia(for: student.id)
        return Label(mayPost ? (isChinese ? "已记录肖像发布同意，可以公开发布。" : "Publication consent on record — fine to post publicly.")
                             : (isChinese ? "没有记录肖像发布同意：只发给家长，不要公开发布。" : "No publication consent on record — share with the family, don't post publicly."),
                     systemImage: mayPost ? "checkmark.seal" : "exclamationmark.triangle")
            .font(.footnote)
            .foregroundStyle(mayPost ? Color.green : Color.orange)
    }

    // MARK: Work

    private func load() async {
        switch clip {
        case .photos(let asset): source = await VideoPost.asset(for: asset)
        case .asset(let av): source = av
        }
        guard let source else { failed = isChinese ? "无法读取这段视频。" : "This video could not be read."; return }
        aspect = await VideoPostAspect.suggested(for: source)
        total = (try? await source.load(.duration).seconds) ?? 0
        guard total > 0 else { failed = isChinese ? "无法读取这段视频。" : "This video could not be read."; return }
        length = postSessionID == nil ? min(15, total) : min(total, VideoPost.longest)
        recut()
    }

    @State private var cutTask: Task<Void, Never>?

    private func recut() {
        guard let source else { return }
        crop.active = false
        cutTask?.cancel()
        collage.cancel()
        cut = nil
        failed = nil
        let s = start, l = length, a = aspect
        cutTask = Task {
            // Let a dragged slider settle.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            guard let c = try? await VideoPost.cut(source, start: s, length: l, aspect: a) else {
                if !Task.isCancelled { failed = isChinese ? "无法截取这段视频。" : "This part of the clip could not be cut." }
                return
            }
            guard !Task.isCancelled else { return }
            c.apply(crop.paths[c.aspect] ?? CropPath())
            cut = c
            let item = AVPlayerItem(asset: c.composition)
            item.videoComposition = c.videoComposition
            player.replaceCurrentItem(with: item)
            player.isMuted = true
            rebuildOverlay()
            player.play()
        }
    }

    private func rebuildOverlay() {
        guard let cut else { return }
        collage.cancel()
        if template == .finalFour {
            guard let source else { return }
            collage.prepare(source: source, start: start, duration: cut.duration, done: displayOverlay)
        } else {
            displayOverlay()
        }
    }

    private func applyCrop() {
        guard let cut else { return }
        cut.apply(crop.paths[cut.aspect] ?? CropPath())
        player.currentItem?.videoComposition = cut.videoComposition.copy() as? AVVideoComposition
        crop.seek(player, crop.seconds)
    }

    private func displayOverlay() {
        guard let cut else { return }
        overlay = VideoOverlay.layer(template, facts: facts, size: cut.renderSize, duration: cut.duration, collage: collage.result)
        if crop.active { crop.seek(player, crop.seconds) }
        else { player.seek(to: .zero); player.play() }
    }

    private func export() {
        guard let cut else { return }
        #if targetEnvironment(simulator)
        // The Simulator's renderer crashes in the video compositor's overlay
        // pass (AVVideoCompositionCoreAnimationTool); devices and the Mac run it.
        failed = "Video export doesn't run in the Simulator — use a device or the Mac."
        return
        #endif
        exporting = true
        failed = nil
        player.pause()
        let layer = VideoOverlay.layer(template, facts: facts, size: cut.renderSize, duration: cut.duration, collage: collage.result)
        let name = "\(student.primaryDisplayName) \(template.rawValue)"
        Task {
            do {
                let url = try await VideoPost.export(cut, overlay: layer, name: name)
                sharing = url
            } catch {
                failed = (isChinese ? "视频生成失败：" : "Couldn't make the video: ") + error.localizedDescription
            }
            exporting = false
        }
    }
}

// MARK: - The preview: the player with the overlay riding its clock

struct VideoPostPreview: UIViewRepresentable {
    let player: AVPlayer
    let overlay: CALayer?
    let renderSize: CGSize

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ v: PreviewView, context: Context) {
        v.playerLayer.player = player
        v.renderSize = renderSize
        v.show(overlay, item: player.currentItem)
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        var renderSize: CGSize = CGSize(width: 1080, height: 1920) { didSet { setNeedsLayout() } }
        private var sync: AVSynchronizedLayer?
        private weak var shown: CALayer?

        func show(_ overlay: CALayer?, item: AVPlayerItem?) {
            guard overlay !== shown || sync?.playerItem !== item else { return }
            sync?.removeFromSuperlayer()
            sync = nil
            shown = overlay
            guard let overlay, let item else { return }
            let s = AVSynchronizedLayer(playerItem: item)
            s.addSublayer(overlay)
            layer.addSublayer(s)
            sync = s
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let sync, let overlay = shown, renderSize.width > 0 else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sync.frame = bounds
            let scale = min(bounds.width / renderSize.width, bounds.height / renderSize.height)
            overlay.anchorPoint = .zero
            overlay.bounds = CGRect(origin: .zero, size: renderSize)
            overlay.position = CGPoint(x: (bounds.width - renderSize.width * scale) / 2,
                                       y: (bounds.height - renderSize.height * scale) / 2)
            overlay.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            CATransaction.commit()
        }
    }
}

private struct VideoSharePresenter: UIViewControllerRepresentable {
    @Binding var file: URL?
    final class Host: UIViewController {
        var active: URL?
    }
    func makeUIViewController(context: Context) -> Host { Host() }
    func updateUIViewController(_ host: Host, context: Context) {
        guard let file, host.active == nil, host.view.window != nil else { return }
        host.active = file
        let controller = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = host.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY, width: 1, height: 1)
        controller.completionWithItemsHandler = { [weak host] _, _, _, _ in
            Task { @MainActor in
                self.file = nil
                host?.active = nil
                try? FileManager.default.removeItem(at: file)
            }
        }
        host.present(controller, animated: true)
    }
}
