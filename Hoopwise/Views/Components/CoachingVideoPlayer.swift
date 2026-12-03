import SwiftUI
import AVFoundation

// THE COACHING PLAYER (3 Dec 2026, Luther: "since this is for coaching
// purpose, make the viewer have a scrub bar where I can slow the video down
// and scrub in more than one direction"). A clip is studied, not watched: a
// wide scrub bar that lands on the exact frame both ways, a frame back and a
// frame on, slow motion (¼× and ½×), and a drag across the picture itself
// that moves through a few seconds slowly. The clip loops.

/// One clip's playback: where it is, how fast it runs, exact seeking.
@Observable
final class ClipPlayback {
    let player = AVPlayer()
    private(set) var duration: Double = 0
    /// Seconds from the start — what the scrub bar shows.
    private(set) var time: Double = 0
    private(set) var isPlaying = false
    private(set) var speed: Double = 1
    /// One frame of this clip, in seconds.
    private(set) var frame: Double = 1.0 / 30

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var wanted: Double?

    static let speeds: [Double] = [0.25, 0.5, 1]

    func load(_ asset: AVAsset) async {
        stop()
        let length = (try? await asset.load(.duration))?.seconds ?? 0
        let rate = (try? await asset.loadTracks(withMediaType: .video).first?.load(.nominalFrameRate)) ?? 30
        duration = length.isFinite ? max(0, length) : 0
        frame = ClipPlayback.frameLength(rate: Double(rate))
        time = 0
        let item = AVPlayerItem(asset: asset)
        // Slow motion keeps the sound's pitch.
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] now in
            MainActor.assumeIsolated {
                guard let self, !self.seeking, self.wanted == nil else { return }
                self.time = ClipPlayback.clamped(now.seconds, to: self.duration)
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // The clip loops, at the speed it was running.
                guard let self, self.isPlaying else { return }
                self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                self.player.rate = Float(self.speed)
            }
        }
        play()
    }

    func play() {
        guard player.currentItem != nil else { return }
        if duration > 0, time >= duration - frame { seek(to: 0) }
        isPlaying = true
        player.rate = Float(speed)
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    func toggle() { isPlaying ? pause() : play() }

    func setSpeed(_ value: Double) {
        speed = value
        if isPlaying { player.rate = Float(value) }
    }

    /// Lands exactly on `seconds` (no keyframe snapping), forwards or back.
    /// While a seek is running the newest request waits and replaces any
    /// older one, so a fast drag never queues up.
    func seek(to seconds: Double) {
        let target = ClipPlayback.clamped(seconds, to: duration)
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
    }

    // MARK: The arithmetic (pure — ClipPlaybackTests)

    nonisolated static func clamped(_ seconds: Double, to duration: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        return min(max(0, seconds), max(0, duration))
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
    nonisolated static func label(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds.isFinite ? seconds : 0) * 10).rounded())
        return "\(tenths / 600):" + String(format: "%02d", (tenths / 10) % 60) + ".\(tenths % 10)"
    }

    nonisolated static func speedLabel(_ speed: Double) -> String {
        switch speed {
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
/// ".speed.<n>", ".time").
struct CoachingVideoPlayer: View {
    let asset: AVAsset
    var identifier = "clip.player"
    @State private var playback = ClipPlayback()
    @State private var dragStart: Double?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                PlayerSurface(player: playback.player)
                    .contentShape(Rectangle())
                    .onTapGesture { playback.toggle() }
                    // A drag across the picture moves through the clip slowly,
                    // either way; it stops on the frame under the finger.
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                if dragStart == nil { dragStart = playback.time; playback.pause() }
                                playback.seek(to: ClipPlayback.dragged(from: dragStart ?? 0, translation: value.translation.width,
                                                                       width: geo.size.width, duration: playback.duration))
                            }
                            .onEnded { _ in dragStart = nil }
                    )
                    .overlay(alignment: .topLeading) {
                        if playback.speed != 1 {
                            Text(ClipPlayback.speedLabel(playback.speed))
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(.black.opacity(0.55)))
                                .padding(10)
                        }
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityIdentifier("\(identifier).picture")

            ClipScrubBar(time: playback.time, duration: playback.duration) { seconds in
                playback.pause()
                playback.seek(to: seconds)
            }
            .accessibilityIdentifier("\(identifier).scrub")

            HStack(spacing: 12) {
                Text(ClipPlayback.label(playback.time) + " / " + ClipPlayback.label(playback.duration))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("\(identifier).time")
                Spacer(minLength: 4)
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
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    ForEach(ClipPlayback.speeds, id: \.self) { speed in
                        let on = playback.speed == speed
                        Button { playback.setSpeed(speed) } label: {
                            Text(ClipPlayback.speedLabel(speed))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .frame(minWidth: 40, minHeight: 36)
                                .foregroundStyle(on ? Color.white : Color.primary)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("\(identifier).speed.\(Int(speed * 100))")
                    }
                }
            }
        }
        .task(id: ObjectIdentifier(asset)) { await playback.load(asset) }
        .onDisappear { playback.stop() }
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

/// The scrub bar: the whole width is the clip; touch or drag anywhere on it
/// and the picture goes to that moment, forwards or back.
struct ClipScrubBar: View {
    let time: Double
    let duration: Double
    let onScrub: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - 22)
            let share = duration > 0 ? CGFloat(min(max(0, time / duration), 1)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill)).frame(height: 6).padding(.horizontal, 11)
                Capsule().fill(Color.accentColor).frame(width: 11 + width * share, height: 6)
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
                        guard duration > 0 else { return }
                        onScrub(Double(min(max(0, (value.location.x - 11) / width), 1)) * duration)
                    }
            )
        }
        .frame(height: 36)
        .accessibilityElement()
        .accessibilityLabel(LocalizationManager.shared.currentLanguage == .chinese ? "进度" : "Position")
        .accessibilityValue(ClipPlayback.label(time))
        .accessibilityAdjustableAction { direction in
            let jump = max(0.5, duration / 20)
            onScrub(ClipPlayback.clamped(time + (direction == .increment ? jump : -jump), to: duration))
        }
    }
}
