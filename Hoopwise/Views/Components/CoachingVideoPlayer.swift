import SwiftUI
import AVFoundation

// THE COACHING PLAYER (3 Dec 2026, Luther: "since this is for coaching
// purpose, make the viewer have a scrub bar where I can slow the video down
// and scrub in more than one direction"). A clip is studied, not watched: a
// wide scrub bar that lands on the exact frame both ways, a frame back and a
// frame on, slow motion (¼× and ½×), and a drag across the picture itself
// that moves through a few seconds slowly. The clip loops.
//
// STUDY TOOLS (8 Dec 2026, Luther, game footage on a play: "being able to scrub
// through, slow down and other tools to study footage is very important"):
// ⅛× joins the speeds; LOOP A MOMENT — mark where it starts (A) and ends (B)
// and the clip repeats just that, shown on the scrub bar; ZOOM — pinch the
// picture (to 5×) to look at one player, drag to move around while zoomed
// (the drag scrubs again at 1×), double-tap to go back.
// SOUND IS OFF until the speaker button on the picture turns it on (key M).
//
// THE PART THAT PLAYS (9 Dec 2026, Player Study step 2 — Models/ClipMoments.
// swift): a clip may carry a TRIM, an in and an out point. The player then
// opens on the in point, repeats just that part, and the scrub bar covers it;
// every seek stays inside it. Times stay those of the WHOLE clip (the label
// reads "0:49.3 / 0:55.0" in a part that runs 0:42–0:55), so a moment's time
// means the same thing whatever the trim. The clip's MOMENTS are ticks on the
// scrub bar. Whoever shows the player hands it its own `ClipPlayback`, to
// read the frame on screen from and to send the picture to a moment.

/// One clip's playback: where it is, how fast it runs, exact seeking.
@Observable
final class ClipPlayback {
    let player = AVPlayer()
    private(set) var duration: Double = 0
    /// Seconds from the start — what the scrub bar shows.
    private(set) var time: Double = 0
    private(set) var isPlaying = false
    private(set) var speed: Double = 1
    /// Footage opens SILENT (Luther, 8 Dec 2026: "footage by default should
    /// be on mute. Add an unmute button") — a gym, a class, a clip found
    /// online with music on it. The speaker button turns the sound on.
    private(set) var isMuted = true
    /// One frame of this clip, in seconds.
    private(set) var frame: Double = 1.0 / 30

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var wanted: Double?
    /// Counts the clips loaded and stopped: a load that was overtaken (its
    /// view went, or the next clip started) gives up when it comes back from
    /// reading the footage. One playback now serves a whole viewer.
    @ObservationIgnored private var generation = 0

    static let speeds: [Double] = [0.125, 0.25, 0.5, 1]

    /// The moment being repeated: where it starts and ends, in seconds.
    /// Either end alone is a mark waiting for the other.
    private(set) var loopStart: Double?
    private(set) var loopEnd: Double?
    /// Both ends marked, far enough apart to play.
    var loop: ClosedRange<Double>? { ClipPlayback.loopRange(start: loopStart, end: loopEnd, frame: frame, duration: duration) }

    /// The clip's in and out points, when it has them (never the footage
    /// itself — two times).
    private(set) var trim: ClipTrim?
    /// The part that plays: a usable trim, else the whole clip.
    var window: ClosedRange<Double> { ClipMoments.window(trim, duration: duration, frame: frame) }
    var isTrimmed: Bool { ClipMoments.isTrimmed(trim, duration: duration, frame: frame) }
    /// What repeats while it plays: the marked moment, else the trimmed
    /// part. Nil = the whole clip, which repeats at its own end.
    private var repeated: ClosedRange<Double>? { loop ?? (isTrimmed ? window : nil) }

    func load(_ asset: AVAsset, trim: ClipTrim? = nil) async {
        stop()
        let mine = generation
        // Every clip opens silent, also the next one in the same viewer.
        isMuted = true
        let length = (try? await asset.load(.duration))?.seconds ?? 0
        let rate = (try? await asset.loadTracks(withMediaType: .video).first?.load(.nominalFrameRate)) ?? 30
        // Stopped or overtaken while the footage was being read.
        guard mine == generation else { return }
        duration = length.isFinite ? max(0, length) : 0
        frame = ClipPlayback.frameLength(rate: Double(rate))
        self.trim = trim
        time = window.lowerBound
        loopStart = nil
        loopEnd = nil
        let item = AVPlayerItem(asset: asset)
        player.isMuted = isMuted
        // Slow motion keeps the sound's pitch.
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] now in
            MainActor.assumeIsolated {
                guard let self, !self.seeking, self.wanted == nil else { return }
                self.time = ClipPlayback.clamped(now.seconds, to: self.duration)
                // The marked moment (else the trimmed part) repeats: past its
                // end, back to its start.
                if self.isPlaying, let part = self.repeated,
                   self.time >= part.upperBound || self.time < part.lowerBound - self.frame {
                    self.seek(to: part.lowerBound)
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // The clip loops, at the speed it was running.
                guard let self, self.isPlaying else { return }
                let from = self.repeated?.lowerBound ?? 0
                self.player.seek(to: CMTime(seconds: from, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                self.player.rate = Float(self.speed)
            }
        }
        // A trimmed clip opens on its in point.
        if window.lowerBound > 0 { seek(to: window.lowerBound) }
        play()
    }

    func play() {
        guard player.currentItem != nil else { return }
        if let part = repeated, time >= part.upperBound - frame || time < part.lowerBound { seek(to: part.lowerBound) }
        else if duration > 0, time >= duration - frame { seek(to: 0) }
        isPlaying = true
        player.rate = Float(speed)
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    func toggle() { isPlaying ? pause() : play() }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        player.isMuted = muted
    }

    func setSpeed(_ value: Double) {
        speed = value
        if isPlaying { player.rate = Float(value) }
    }

    /// Lands exactly on `seconds` (no keyframe snapping), forwards or back.
    /// While a seek is running the newest request waits and replaces any
    /// older one, so a fast drag never queues up.
    func seek(to seconds: Double) {
        // Inside the clip, and inside the part of it that plays.
        let target = ClipMoments.clamped(ClipPlayback.clamped(seconds, to: duration), to: window)
        time = target
        wanted = target
        if !seeking { chase() }
    }

    private func chase() {
        guard let target = wanted else { return }
        wanted = nil
        seeking = true
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.seeking = false
                if self.wanted != nil { self.chase() }
            }
        }
    }

    /// Marks where the repeated moment starts (the frame on screen). A start
    /// at or after the end drops the end.
    func markLoopStart() {
        loopStart = time
        if let end = loopEnd, end <= time + frame { loopEnd = nil }
    }

    /// Marks where it ends. An end at or before the start drops the start.
    func markLoopEnd() {
        loopEnd = time
        if let start = loopStart, start >= time - frame { loopStart = nil }
        if loop != nil, isPlaying { seek(to: loopStart ?? 0) }
    }

    func clearLoop() {
        loopStart = nil
        loopEnd = nil
    }

    /// The clip's in and out points change (nil = the whole clip again). A
    /// marked loop that no longer lies in the part is dropped, and a picture
    /// left outside it goes to the in point.
    func setTrim(_ new: ClipTrim?) {
        guard new != trim else { return }
        trim = new
        let part = window
        if let loop, loop.lowerBound < part.lowerBound - frame || loop.upperBound > part.upperBound + frame { clearLoop() }
        if time < part.lowerBound || time > part.upperBound { seek(to: part.lowerBound) }
    }

    /// Goes to one frame and stops there (a moment that is a single frame).
    /// Any marked loop is dropped: the coach asked for this frame.
    func jump(to seconds: Double) {
        pause()
        clearLoop()
        seek(to: seconds)
    }

    /// Repeats just this stretch (a moment with an end) — the same loop the
    /// A and B marks make, so ✕ clears it like any other.
    func repeatStretch(_ range: ClosedRange<Double>) {
        loopStart = range.lowerBound
        loopEnd = range.upperBound
        seek(to: range.lowerBound)
        play()
    }

    /// One frame back (−1) or on (+1); the clip stops there.
    func step(_ frames: Int) {
        pause()
        seek(to: ClipPlayback.stepped(from: time, frames: frames, frame: frame, duration: duration))
    }

    func stop() {
        player.pause()
        isPlaying = false
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        wanted = nil
        seeking = false
        player.replaceCurrentItem(with: nil)
        generation += 1
        // Nothing of this clip is left for the next one to be read against:
        // its length, its place, its trim and its marks (a trim or a moment
        // set while the next clip loads would be worked out from them).
        duration = 0
        time = 0
        trim = nil
        loopStart = nil
        loopEnd = nil
    }

    // MARK: The arithmetic (pure — ClipPlaybackTests)

    nonisolated static func clamped(_ seconds: Double, to duration: Double) -> Double {
        ClipTime.clamped(seconds, to: duration)
    }

    /// A frame's length; an unknown or absurd rate reads as 30 a second.
    nonisolated static func frameLength(rate: Double) -> Double {
        rate.isFinite && rate >= 1 && rate <= 240 ? 1 / rate : 1.0 / 30
    }

    /// `frames` frames from `time`, on the frame grid, inside the clip.
    nonisolated static func stepped(from time: Double, frames: Int, frame: Double, duration: Double) -> Double {
        guard frame > 0 else { return clamped(time, to: duration) }
        let index = (time / frame).rounded() + Double(frames)
        return clamped(index * frame, to: duration)
    }

    /// A drag across the picture: the whole width is `span` seconds (never
    /// more than the clip), so a finger's width is a few frames.
    nonisolated static func dragged(from start: Double, translation: CGFloat, width: CGFloat, duration: Double, span: Double = 4) -> Double {
        guard width > 0 else { return clamped(start, to: duration) }
        return clamped(start + Double(translation / width) * min(span, max(duration, 0)), to: duration)
    }

    /// "0:03.4" — tenths matter when a moment is being shown.
    nonisolated static func label(_ seconds: Double) -> String { ClipTime.label(seconds) }

    /// The moment to repeat: both ends marked, in order, at least two frames
    /// apart, inside the clip — else nil.
    nonisolated static func loopRange(start: Double?, end: Double?, frame: Double, duration: Double) -> ClosedRange<Double>? {
        ClipTime.loopRange(start: start, end: end, frame: frame, duration: duration)
    }

    /// A pinch on the picture: between 1× and `most`.
    nonisolated static func zoomed(_ base: CGFloat, by magnification: CGFloat, most: CGFloat = 5) -> CGFloat {
        guard base.isFinite, magnification.isFinite else { return 1 }
        return min(max(1, base * magnification), most)
    }

    /// How far a picture of `size` zoomed `zoom` times may be moved and
    /// still cover its frame.
    nonisolated static func panned(_ offset: CGSize, zoom: CGFloat, in size: CGSize) -> CGSize {
        let x = max(0, (zoom - 1) * size.width / 2), y = max(0, (zoom - 1) * size.height / 2)
        return CGSize(width: min(max(-x, offset.width), x), height: min(max(-y, offset.height), y))
    }

    nonisolated static func speedLabel(_ speed: Double) -> String {
        switch speed {
        case 0.125: return "⅛×"
        case 0.25: return "¼×"
        case 0.5: return "½×"
        default: return speed == speed.rounded() ? "\(Int(speed))×" : "\(speed)×"
        }
    }
}

/// The picture: an AVPlayerLayer, whole frame visible.
private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }
}

/// The picture with its controls under it. `identifier` prefixes the
/// accessibility ids ("<identifier>.play", ".scrub", ".back", ".forward",
/// ".speed.<n>", ".time"). `playback` belongs to whoever shows the player
/// (the clip viewer keeps one in its @State), which reads the frame on screen
/// from it and sends the picture to a moment; `trim` is the clip's in and
/// out points; `marks` its moments' times, ticked on the scrub bar.
struct CoachingVideoPlayer: View {
    let asset: AVAsset
    var identifier = "clip.player"
    let playback: ClipPlayback
    var trim: ClipTrim? = nil
    var marks: [Double] = []
    @State private var dragStart: Double?
    /// The picture's zoom (pinch) and where it has been moved to.
    @State private var zoom: CGFloat = 1
    @State private var zoomBase: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panBase: CGSize = .zero

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                PlayerSurface(player: playback.player)
                    .scaleEffect(zoom)
                    .offset(pan)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .background(Color.black)
                    .contentShape(Rectangle())
                    // Two taps: back to the whole picture (or in, to 2.5×).
                    .onTapGesture(count: 2) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            zoom = zoom > 1 ? 1 : 2.5
                            pan = .zero
                        }
                        zoomBase = zoom; panBase = pan
                    }
                    .onTapGesture { playback.toggle() }
                    // A drag across the picture moves through the clip slowly,
                    // either way; it stops on the frame under the finger.
                    // Zoomed in, the drag moves the picture instead.
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                if zoom > 1 {
                                    pan = ClipPlayback.panned(CGSize(width: panBase.width + value.translation.width,
                                                                     height: panBase.height + value.translation.height),
                                                              zoom: zoom, in: geo.size)
                                    return
                                }
                                if dragStart == nil { dragStart = playback.time; playback.pause() }
                                playback.seek(to: ClipPlayback.dragged(from: dragStart ?? 0, translation: value.translation.width,
                                                                       width: geo.size.width, duration: playback.duration))
                            }
                            .onEnded { _ in dragStart = nil; panBase = pan }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                zoom = ClipPlayback.zoomed(zoomBase, by: value.magnification)
                                pan = ClipPlayback.panned(panBase, zoom: zoom, in: geo.size)
                            }
                            .onEnded { _ in zoomBase = zoom; panBase = pan }
                    )
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            if playback.speed != 1 { badge(ClipPlayback.speedLabel(playback.speed)) }
                            if playback.loop != nil { badge(isChinese ? "循环" : "LOOP", symbol: "repeat") }
                            if playback.isTrimmed {
                                badge(ClipPlayback.label(playback.window.lowerBound) + "–" + ClipPlayback.label(playback.window.upperBound),
                                      symbol: "scissors")
                            }
                            if zoom > 1.01 { badge(String(format: "%.1f×", Double(zoom)), symbol: "plus.magnifyingglass") }
                        }
                        .padding(10)
                        .allowsHitTesting(false)
                    }
                    // Sound: off until asked for.
                    .overlay(alignment: .topTrailing) {
                        Button { playback.setMuted(!playback.isMuted) } label: {
                            Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(.black.opacity(playback.isMuted ? 0.55 : 0.35)))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut("m", modifiers: [])
                        .padding(8)
                        .accessibilityLabel(playback.isMuted ? (isChinese ? "打开声音" : "Unmute") : (isChinese ? "静音" : "Mute"))
                        .accessibilityIdentifier("\(identifier).mute")
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            // (A container: its identifier must not replace the sound button's.)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(identifier).picture")

            ClipScrubBar(time: playback.time, duration: playback.duration,
                        loopStart: playback.loopStart, loopEnd: playback.loopEnd,
                        window: playback.window, ticks: marks) { seconds in
                playback.pause()
                playback.seek(to: seconds)
            }
            .accessibilityIdentifier("\(identifier).scrub")

            // One row where it fits (iPad, Mac); on a phone the transport,
            // then the speeds and the loop marks under it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    timeLabel
                    Spacer(minLength: 4)
                    transport
                    Spacer(minLength: 4)
                    loopControls
                    speedControls
                }
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        timeLabel
                        Spacer(minLength: 4)
                        transport
                    }
                    HStack(spacing: 12) {
                        loopControls
                        Spacer(minLength: 4)
                        speedControls
                    }
                }
            }
        }
        .task(id: ObjectIdentifier(asset)) { await playback.load(asset, trim: trim) }
        .onChange(of: trim) { _, new in playback.setTrim(new) }
        .onDisappear { playback.stop() }
    }

    private var timeLabel: some View {
        // The end of the part that plays — the clip's own end when untrimmed.
        Text(ClipPlayback.label(playback.time) + " / " + ClipPlayback.label(playback.window.upperBound))
            .font(.footnote.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize()
            .accessibilityIdentifier("\(identifier).time")
    }

    private var transport: some View {
        HStack(spacing: 12) {
            control("backward.frame.fill", isChinese ? "后退一帧" : "Back one frame") { playback.step(-1) }
                .keyboardShortcut(",", modifiers: [])
                .accessibilityIdentifier("\(identifier).back")
            Button { playback.toggle() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3.weight(.bold))
                    .frame(width: 56, height: 46)
                    .foregroundStyle(.white)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(playback.isPlaying ? (isChinese ? "暂停" : "Pause") : (isChinese ? "播放" : "Play"))
            .accessibilityIdentifier("\(identifier).play")
            control("forward.frame.fill", isChinese ? "前进一帧" : "Forward one frame") { playback.step(1) }
                .keyboardShortcut(".", modifiers: [])
                .accessibilityIdentifier("\(identifier).forward")
        }
    }

    /// LOOP A MOMENT: A marks its start and B its end at the frame on
    /// screen; with both, the clip repeats just that until cleared.
    private var loopControls: some View {
        HStack(spacing: 4) {
            mark("A", on: playback.loopStart != nil, label: isChinese ? "循环起点" : "Loop starts here") { playback.markLoopStart() }
                .keyboardShortcut("a", modifiers: [])
                .accessibilityIdentifier("\(identifier).loop.start")
            mark("B", on: playback.loopEnd != nil, label: isChinese ? "循环终点" : "Loop ends here") { playback.markLoopEnd() }
                .keyboardShortcut("b", modifiers: [])
                .accessibilityIdentifier("\(identifier).loop.end")
            if playback.loopStart != nil || playback.loopEnd != nil {
                Button { playback.clearLoop() } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .frame(width: 32, height: 36)
                        .foregroundStyle(.secondary)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChinese ? "取消循环" : "Clear the loop")
                .accessibilityIdentifier("\(identifier).loop.clear")
            }
        }
    }

    private func mark(_ letter: String, on: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                if letter == "A" { Image(systemName: "repeat").font(.caption2.weight(.bold)) }
                Text(letter).font(.subheadline.weight(.bold))
            }
            .frame(minWidth: letter == "A" ? 46 : 36, minHeight: 36)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(on ? Color.orange : Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var speedControls: some View {
        HStack(spacing: 4) {
            ForEach(ClipPlayback.speeds, id: \.self) { speed in
                let on = playback.speed == speed
                Button { playback.setSpeed(speed) } label: {
                    Text(ClipPlayback.speedLabel(speed))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(minWidth: 38, minHeight: 36)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(identifier).speed.\(Int((speed * 1000).rounded()) % 10 == 0 ? Int(speed * 100) : 12)")
            }
        }
    }

    private func badge(_ text: String, symbol: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.caption2.weight(.bold)) }
            Text(text).font(.caption.weight(.bold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(.black.opacity(0.55)))
    }

    private func control(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// The scrub bar: the whole width is the part of the clip that plays (all of
/// it unless it is trimmed); touch or drag anywhere on it and the picture
/// goes to that moment, forwards or back.
struct ClipScrubBar: View {
    let time: Double
    let duration: Double
    /// The marked moment's ends (CoachingVideoPlayer's loop), drawn on the bar.
    var loopStart: Double? = nil
    var loopEnd: Double? = nil
    /// The part that plays, when the clip is trimmed (nil = the whole clip).
    var window: ClosedRange<Double>? = nil
    /// The clip's moments, ticked on the bar (those in the part that plays).
    var ticks: [Double] = []
    let onScrub: (Double) -> Void

    /// What the bar's width stands for.
    private var part: ClosedRange<Double> { window ?? 0...max(0, duration) }
    private var length: Double { part.upperBound - part.lowerBound }

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - 22)
            let share = CGFloat(ClipMoments.share(of: time, in: part))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill)).frame(height: 6).padding(.horizontal, 11)
                Capsule().fill(Color.accentColor).frame(width: 11 + width * share, height: 6)
                if length > 0 {
                    // The clip's moments.
                    ForEach(Array(ticks.enumerated()), id: \.offset) { _, tick in
                        if tick >= part.lowerBound, tick <= part.upperBound {
                            RoundedRectangle(cornerRadius: 1).fill(Color.primary.opacity(0.75))
                                .frame(width: 2, height: 14)
                                .offset(x: 11 + width * CGFloat(ClipMoments.share(of: tick, in: part)) - 1)
                        }
                    }
                    // The moment being repeated, and each mark on its own.
                    if let a = loopStart, let b = loopEnd, b > a {
                        let from = CGFloat(ClipMoments.share(of: a, in: part))
                        let to = CGFloat(ClipMoments.share(of: b, in: part))
                        RoundedRectangle(cornerRadius: 3).fill(Color.orange.opacity(0.55))
                            .frame(width: max(2, width * (to - from)), height: 12)
                            .offset(x: 11 + width * from)
                    }
                    ForEach([loopStart, loopEnd].compactMap { $0 }, id: \.self) { mark in
                        RoundedRectangle(cornerRadius: 1.5).fill(Color.orange)
                            .frame(width: 3, height: 20)
                            .offset(x: 11 + width * CGFloat(ClipMoments.share(of: mark, in: part)) - 1.5)
                    }
                }
                Circle().fill(Color.white)
                    .frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .offset(x: width * share)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard length > 0 else { return }
                        onScrub(ClipMoments.time(atShare: Double((value.location.x - 11) / width), in: part))
                    }
            )
        }
        .frame(height: 36)
        .accessibilityElement()
        .accessibilityLabel(LocalizationManager.shared.currentLanguage == .chinese ? "进度" : "Position")
        .accessibilityValue(ClipPlayback.label(time))
        .accessibilityAdjustableAction { direction in
            let jump = max(0.5, length / 20)
            onScrub(ClipMoments.clamped(time + (direction == .increment ? jump : -jump), to: part))
        }
    }
}
