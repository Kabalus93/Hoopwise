import Foundation
import AVFoundation
import Observation
import CoreGraphics

// Lifted from Hoopwise/Views/Components/CoachingVideoPlayer.swift (14 Dec 2026)
// so the native Mac app plays clips the same way. Unchanged.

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

    // Stored moments use source seconds even when playing a standalone cut.
    private(set) var sourceOffset: Double = 0
    func load(_ asset: AVAsset, trim: ClipTrim? = nil, sourceOffset: Double = 0) async {
        stop()
        let mine = generation
        // Every clip opens silent, also the next one in the same viewer.
        isMuted = true
        let length = (try? await asset.load(.duration))?.seconds ?? 0
        let rate = (try? await asset.loadTracks(withMediaType: .video).first?.load(.nominalFrameRate)) ?? 30
        // Stopped or overtaken while the footage was being read.
        guard mine == generation else { return }
        self.sourceOffset = sourceOffset
        duration = length.isFinite ? max(0, length) + sourceOffset : 0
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
                self.time = ClipPlayback.clamped(now.seconds + self.sourceOffset, to: self.duration)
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
                self.player.seek(to: CMTime(seconds: max(0, from - self.sourceOffset), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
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
        player.seek(to: CMTime(seconds: max(0, target - sourceOffset), preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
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
        sourceOffset = 0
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

