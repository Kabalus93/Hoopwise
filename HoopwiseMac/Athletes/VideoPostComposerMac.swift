import SwiftUI
import AVFoundation
import AppKit
import UniformTypeIdentifiers

// A VIDEO POST on the Mac (LEDGER CMP-070): a clip from the athlete's media
// with an animated overlay (Lower third, Score bug, Title card,
// Count-up, Cinema, Neon — Shared/Documents/VideoOverlayTemplates.swift, the
// iPhone's own), the stats range, the frame (9:16 · 4:5 · 1:1 · 16:9), the part of
// the clip (start + length, at most a minute). The preview plays the overlay
// on the clip's clock exactly as it is burnt into the export (.mp4), which is
// saved with a panel or shared. Nothing is written to Photos.

struct VideoPostComposerMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let student: Student
    let source: AVAsset
    var postSessionID: UUID? = nil
    var postGameID: UUID? = nil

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
    @State private var made: URL?
    @State private var saving = false
    @State private var cutTask: Task<Void, Never>?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var chinese: Bool { AreaLanguage.isChinese(.playerCard) }

    var facts: AthletePostFacts {
        let program = data.programs.first { $0.id == student.programId }
        var f = AthletePostFacts.make(student: student, jersey: data.player(for: student.id)?.jerseyNumber,
                                      colorHex: program?.colorHex ?? "#2A78D6",
                                      academy: ProgramGuideStore.academyName(for: data.organizationScope.of(student)),
                                      sessions: data.sessionEvents, source: stats, chinese: chinese,
                                      sessionID: postSessionID, gameID: postGameID)
        f.organizationId = data.organizationScope.of(student)
        return f
    }

    /// The lengths offered: what fits in the clip, up to a minute.
    private var lengths: [Double] {
        let options: [Double] = [10, 15, 30, 60].filter { $0 < min(total, VideoPost.longest) }
        return options + [min(total, VideoPost.longest)]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 18) {
                preview
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Form {
                    Picker(tr("Overlay", "叠加样式"), selection: $template) {
                        ForEach(VideoOverlayTemplate.allCases) { t in
                            Label(t.title(chinese: zh), systemImage: t.symbol).tag(t)
                        }
                    }
                    .pickerStyle(.inline)
                    .accessibilityIdentifier("videoPost.template")
                    if template == .finalFour {
                        CollageControls(editor: collage, zh: zh, update: rebuildOverlay)
                    }
                    Picker(tr("Stats", "数据"), selection: $stats) {
                        ForEach(AthletePostFacts.Source.allCases) { Text($0.videoTitle(chinese: zh, sessionID: postSessionID, gameID: postGameID)).tag($0) }
                    }
                    .accessibilityIdentifier("videoPost.source")
                    if !facts.hasStats {
                        Text(tr("No game stats for this — try another range, or score a game first.", "这段时间没有比赛数据 — 换一个范围，或先记录比赛。"))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Picker(tr("Frame", "比例"), selection: $aspect) {
                        ForEach(VideoPostAspect.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("videoPost.aspect")
                    if total > 0 {
                        LabeledContent(tr("Part", "片段")) {
                            Text("\(VideoTime.text(start)) – \(VideoTime.text(min(total, start + length)))").monospacedDigit()
                        }
                        Picker(tr("Length", "时长"), selection: $length) {
                            ForEach(lengths, id: \.self) { Text(VideoTime.text($0)).tag($0) }
                        }
                        .accessibilityIdentifier("videoPost.length")
                        if total - length > 0.5 {
                            Slider(value: $start, in: 0...max(0, total - length)) { Text(tr("Starts at", "开始于")) }
                                .accessibilityIdentifier("videoPost.start")
                        }
                    }
                    if let cut, max(cut.extra.width, cut.extra.height) > 0.5 {
                        ReframeControls(editor: crop, player: player, cut: cut, changed: applyCrop)
                    }
                    consentLine
                }
                .formStyle(.grouped)
                .disabled(exporting)
                .frame(width: 320)
            }
            .padding(16)
            Divider()
            HStack(spacing: 12) {
                if let failed { Text(failed).font(.callout).foregroundStyle(.red).lineLimit(2) }
                if exporting { ProgressView().controlSize(.small); Text(tr("Making the video…", "正在生成视频…")).foregroundStyle(.secondary) }
                Spacer()
                Button(tr("Save Video…", "存储视频…")) { export(then: .save) }
                    .disabled(cut == nil || exporting || collage.busy || (template == .finalFour && collage.result.tiles.isEmpty))
                    .accessibilityIdentifier("videoPost.save")
                if let made {
                    ShareLink(item: made) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                        .accessibilityIdentifier("videoPost.share")
                } else {
                    Button(tr("Make for Sharing", "生成以分享")) { export(then: .share) }
                        .disabled(cut == nil || exporting || collage.busy || (template == .finalFour && collage.result.tiles.isEmpty))
                        .accessibilityIdentifier("videoPost.share")
                }
                Button(tr("Done", "完成")) { player.pause(); dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 1040, height: 760)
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
        .fileExporter(isPresented: $saving, document: MovieFile(url: made), contentType: .mpeg4Movie,
                      defaultFilename: "\(student.primaryDisplayName) \(template.rawValue).mp4") { result in
            if case .failure(let error) = result { failed = error.localizedDescription }
        }
    }

    private var preview: some View {
        let size = aspect.size
        return GeometryReader { geo in
            let scale = min(geo.size.width / size.width, geo.size.height / size.height)
            ZStack {
                Color.black
                if cut != nil {
                    VideoPostPreviewMac(player: player, overlay: overlay, renderSize: size)
                } else {
                    ProgressView()
                }
            }
            .frame(width: size.width * scale, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            // A sideways drag scrubs the preview; it plays on when let go.
            .modifier(ReframeSurface(editor: crop, player: player, cut: cut, changed: applyCrop))
            .allowsHitTesting(!exporting)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .help(tr("Click to play from the start · drag across to scrub", "点击从头播放 · 横向拖动快速浏览"))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Preview", "预览"))
        .accessibilityIdentifier("videoPost.preview")
    }

    private var consentLine: some View {
        let may = data.mayPublishMedia(for: student.id)
        return Label(may ? tr("Publication consent on record — fine to post publicly.", "已记录肖像发布同意，可以公开发布。")
                         : tr("No publication consent on record — share with the family, don't post publicly.", "没有记录肖像发布同意：只发给家长，不要公开发布。"),
                     systemImage: may ? "checkmark.seal" : "exclamationmark.triangle")
            .font(.callout).foregroundStyle(may ? Color.green : Color.orange)
    }

    // MARK: Work

    private func load() async {
        aspect = await VideoPostAspect.suggested(for: source)
        total = (try? await source.load(.duration).seconds) ?? 0
        guard total > 0 else { failed = tr("This video could not be read.", "无法读取这段视频。"); return }
        length = postSessionID == nil ? min(15, total) : min(total, VideoPost.longest)
        recut()
    }

    private func recut() {
        crop.active = false
        cutTask?.cancel()
        collage.cancel()
        cut = nil
        failed = nil
        made = nil
        let s = start, l = length, a = aspect, src = source
        cutTask = Task {
            // Let a dragged slider settle.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            do {
                let c = try await VideoPost.cut(src, start: s, length: l, aspect: a)
                guard !Task.isCancelled else { return }
                c.apply(crop.paths[c.aspect] ?? CropPath())
                cut = c
                let item = AVPlayerItem(asset: c.composition)
                item.videoComposition = c.videoComposition
                player.replaceCurrentItem(with: item)
                player.isMuted = true
                rebuildOverlay()
            } catch {
                failed = tr("This part of the clip could not be cut.", "无法截取这段视频。")
            }
        }
    }

    private func rebuildOverlay() {
        guard let cut else { return }
        made = nil
        collage.cancel()
        if template == .finalFour {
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
        made = nil
    }

    private func displayOverlay() {
        guard let cut else { return }
        overlay = VideoOverlay.layer(template, facts: facts, size: cut.renderSize, duration: cut.duration, collage: collage.result)
        if crop.active { crop.seek(player, crop.seconds) }
        else { player.seek(to: .zero); player.play() }
    }

    private enum After { case save, share }

    private func export(then after: After) {
        guard let cut else { return }
        exporting = true
        failed = nil
        player.pause()
        let layer = VideoOverlay.layer(template, facts: facts, size: cut.renderSize, duration: cut.duration, collage: collage.result)
        let name = "\(student.primaryDisplayName) \(template.rawValue)"
        Task {
            do {
                made = try await VideoPost.export(cut, overlay: layer, name: name)
                if after == .save { saving = true }
            } catch {
                failed = tr("Couldn't make the video: ", "视频生成失败：") + error.localizedDescription
            }
            exporting = false
        }
    }
}

/// The exported movie for the save panel.
struct MovieFile: FileDocument {
    static var readableContentTypes: [UTType] { [.mpeg4Movie] }
    let url: URL?
    init(url: URL?) { self.url = url }
    init(configuration: ReadConfiguration) throws { url = nil }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try FileWrapper(url: url, options: .immediate)
    }
}

/// The player with the overlay riding its clock (an AVSynchronizedLayer). The
/// overlay is built top-left at the export's size and scaled into the view.
struct VideoPostPreviewMac: NSViewRepresentable {
    let player: AVPlayer
    let overlay: CALayer?
    let renderSize: CGSize

    func makeNSView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.playerLayer.player = player
        return v
    }

    func updateNSView(_ v: PreviewView, context: Context) {
        v.playerLayer.player = player
        v.renderSize = renderSize
        v.show(overlay, item: player.currentItem)
    }

    final class PreviewView: NSView {
        let playerLayer = AVPlayerLayer()
        var renderSize = CGSize(width: 1080, height: 1920) { didSet { needsLayout = true } }
        private var sync: AVSynchronizedLayer?
        private weak var shown: CALayer?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer = CALayer()
            layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspect
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        // Top-left, like the overlay and the export's flipped holder.
        override var isFlipped: Bool { true }

        func show(_ overlay: CALayer?, item: AVPlayerItem?) {
            guard overlay !== shown || sync?.playerItem !== item else { return }
            sync?.removeFromSuperlayer()
            sync = nil
            shown = overlay
            guard let overlay, let item else { return }
            let s = AVSynchronizedLayer(playerItem: item)
            s.isGeometryFlipped = true
            s.addSublayer(overlay)
            layer?.addSublayer(s)
            sync = s
            needsLayout = true
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            if let sync, let overlay = shown, renderSize.width > 0 {
                sync.frame = bounds
                let scale = min(bounds.width / renderSize.width, bounds.height / renderSize.height)
                overlay.anchorPoint = .zero
                overlay.bounds = CGRect(origin: .zero, size: renderSize)
                overlay.position = CGPoint(x: (bounds.width - renderSize.width * scale) / 2,
                                           y: (bounds.height - renderSize.height * scale) / 2)
                overlay.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            }
            CATransaction.commit()
        }
    }
}
