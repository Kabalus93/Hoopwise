import Foundation
import AVFoundation
import Photos
import Observation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// A REEL AS ONE VIDEO (Film Study, 10 Dec 2026). `ReelComposition.build`
// lays the reel's segments (ReelTimeline) on one AVMutableComposition: each
// clip's part of its film at its speed, each freeze as one frame held for its
// hold, the film's sound only where a clip has it on, the voice-over on its
// own track. Every film is turned upright and fitted (or filled) into one
// picture size. The editor plays it (ReelPlayback); the export (step 4)
// renders the same composition with the drawings burned in.

@MainActor
enum ReelComposition {
    struct Built {
        let composition: AVMutableComposition
        let videoComposition: AVMutableVideoComposition
        let duration: Double
        let renderSize: CGSize
    }

    /// The film behind every clip of the reel, by the clip's media (resolved on
    /// this device; a film not in Photos here is left out).
    #if DEBUG
    /// DEBUG: films given directly (the export self-check), by media localId.
    static var debugAssets: [String: AVAsset] = [:]
    #endif

    static func assets(for reel: StudyReel, cache: [String: AVAsset] = [:]) async -> [String: AVAsset] {
        var out = cache
        #if DEBUG
        for (key, asset) in debugAssets where out[key] == nil { out[key] = asset }
        #endif
        for clip in reel.clips where out[clip.media.localId] == nil {
            // From Photos or from Files (FilmFiles.swift).
            guard let av = await FilmFiles.video(clip.media) else { continue }
            out[clip.media.localId] = av
        }
        return out
    }

    /// Rebase only the working copy. A stored cut starts at zero while
    /// the saved reel and its freeze frames use original film timestamps.
    static func resolved(_ reel: StudyReel, cache: [String: AVAsset] = [:]) async -> (StudyReel, [String: AVAsset]) {
        var viewing = reel
        var sources = cache.filter { !$0.key.hasPrefix("preview:") }
        for i in viewing.clips.indices {
            let clip = viewing.clips[i]
            let file = FilmPreviews.url(media: clip.media, start: clip.start, end: clip.end)
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            let key = "preview:" + file.lastPathComponent
            sources[key] = AVURLAsset(url: file)
            viewing.clips[i].media.localId = key
            viewing.clips[i].start = 0
            viewing.clips[i].end = clip.end - clip.start
            viewing.clips[i].freezes = clip.freezes.map { freeze in
                var copy = freeze
                copy.at -= clip.start
                return copy
            }
        }
        return (viewing, await assets(for: viewing, cache: sources))
    }

    static func build(_ reel: StudyReel, assets: [String: AVAsset], render: CGSize, fill: Bool = false,
                      voice: URL? = nil, sourceRanges: [ClosedRange<Double>]? = nil) async throws -> Built {
        let timeline = ReelTimeline(reel)
        let composition = AVMutableComposition()
        #if os(macOS)
        FilmFiles.retainAccess(from: Array(assets.values), on: composition)
        #endif
        guard let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "Reel", code: 1)
        }
        let sound = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
        let scale: CMTimeScale = 600
        var cursor = CMTime.zero
        var frameRate: Float = 30

        for segment in timeline.segments {
            let clip = reel.clips[segment.clip]
            let length = CMTime(seconds: segment.length, preferredTimescale: scale)
            guard length > .zero else { continue }
            guard let asset = assets[clip.media.localId],
                  let source = try? await asset.loadTracks(withMediaType: .video).first else {
                // A film not on this device: black for its time.
                video.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: length))
                cursor = cursor + length
                continue
            }
            let total = (try? await asset.load(.duration))?.seconds ?? 0
            let natural = (try? await source.load(.naturalSize)) ?? render
            let preferred = (try? await source.load(.preferredTransform)) ?? .identity
            let rate = (try? await source.load(.nominalFrameRate)) ?? 30
            if rate > 0 { frameRate = max(frameRate, min(rate, 60)) }
            let frame = 1.0 / Double(rate > 0 ? rate : 30)
            let transform = fill ? VideoPost.fill(natural: natural, preferred: preferred, into: render)
                                 : fit(natural: natural, preferred: preferred, into: render)
            layer.setTransform(transform, at: cursor)

            let piece: CMTimeRange
            switch segment.kind {
            case .film(let from, let to):
                let a = max(0, min(from, total)), b = max(a, min(to, total))
                piece = CMTimeRange(start: CMTime(seconds: a, preferredTimescale: scale),
                                    end: CMTime(seconds: b, preferredTimescale: scale))
            case .freeze(_, let at):
                let a = max(0, min(at, max(0, total - frame)))
                piece = CMTimeRange(start: CMTime(seconds: a, preferredTimescale: scale),
                                    duration: CMTime(seconds: frame, preferredTimescale: scale))
            }
            guard piece.duration > .zero else {
                video.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: length))
                cursor = cursor + length
                continue
            }
            do {
                try video.insertTimeRange(piece, of: source, at: cursor)
                video.scaleTimeRange(CMTimeRange(start: cursor, duration: piece.duration), toDuration: length)
            } catch {
                video.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: length))
            }
            if case .film = segment.kind, clip.sound, let sound,
               let audio = try? await asset.loadTracks(withMediaType: .audio).first {
                if (try? sound.insertTimeRange(piece, of: audio, at: cursor)) != nil {
                    sound.scaleTimeRange(CMTimeRange(start: cursor, duration: piece.duration), toDuration: length)
                }
            }
            cursor = cursor + length
        }

        // The voice's asset is KEPT while its track is inserted: a track whose
        // asset was released inserts nothing (-11800 / -12780). Until 17 Dec
        // 2026 the asset was made inline and released, the error swallowed,
        // and every voice-over was missing from playback and exports.
        let voiceAsset = voice.map { AVURLAsset(url: $0) }
        if let voiceAsset, let place = reel.voice,
           let track = try? await voiceAsset.loadTracks(withMediaType: .audio).first,
           let voiceTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let voiceLength = (try? await voiceAsset.load(.duration)) ?? .zero
            if let sourceRanges {
                // The first retained narration sample may follow a silent lead-in.
                // Subsequent slices are contiguous because narration is one take.
                var cursor = 0.0
                for span in sourceRanges {
                    defer { cursor += span.upperBound - span.lowerBound }
                    let from = max(span.lowerBound, place.start)
                    let to = min(span.upperBound, place.start + voiceLength.seconds)
                    guard to > from else { continue }
                    let start = CMTime(seconds: from - place.start, preferredTimescale: scale)
                    let end = CMTimeMinimum(voiceLength, CMTime(seconds: to - place.start, preferredTimescale: scale))
                    guard end > start else { continue }
                    let at = CMTime(seconds: cursor + (from - span.lowerBound), preferredTimescale: scale)
                    let insertion = voiceTrack.timeRange.end
                    try voiceTrack.insertTimeRange(CMTimeRange(start: start, end: end), of: track, at: insertion)
                    if at > insertion {
                        voiceTrack.insertEmptyTimeRange(CMTimeRange(start: insertion, end: at))
                    }
                }
            } else {
                let room = CMTime(seconds: max(0, timeline.duration - place.start), preferredTimescale: scale)
                let span = CMTimeMinimum(voiceLength, room)
                if span > .zero {
                    // In at 0:00, then an empty range before it pushes it to its
                    // place (an empty track takes nothing past its end).
                    let at = CMTime(seconds: place.start, preferredTimescale: scale)
                    do {
                        try voiceTrack.insertTimeRange(CMTimeRange(start: .zero, duration: span), of: track, at: .zero)
                        if at > .zero { voiceTrack.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: at)) }
                    } catch {
                        debugLog("🎙️ voice-over not placed: \(error)")
                    }
                }
            }
        }

        // An empty track (no clip with its sound on) makes an export fail
        // (-11838): take it out.
        for track in composition.tracks where track.segments.isEmpty || track.timeRange.duration == .zero {
            composition.removeTrack(track)
        }
        let instruction = AVMutableVideoCompositionInstruction()
        // The instruction covers the composition exactly (scaled pieces round).
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)
        instruction.layerInstructions = [layer]
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = render
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(frameRate.rounded()))
        videoComposition.instructions = [instruction]
        return Built(composition: composition, videoComposition: videoComposition,
                     duration: composition.duration.seconds, renderSize: render)
    }

    /// The picture the editor plays in (19 Dec 2026, Luther: "better
    /// framing" — an upright phone film sat small in a wide box): upright
    /// when most of the reel's time is upright footage, else wide.
    static func shape(of reel: StudyReel, assets: [String: AVAsset]) async -> CGSize {
        var upright = 0.0, wide = 0.0
        for clip in reel.clips {
            guard let asset = assets[clip.media.localId],
                  let track = try? await asset.loadTracks(withMediaType: .video).first else { continue }
            let natural = (try? await track.load(.naturalSize)) ?? .zero
            let preferred = (try? await track.load(.preferredTransform)) ?? .identity
            let r = CGRect(origin: .zero, size: natural).applying(preferred)
            let length = max(0.1, abs(clip.end - clip.start))
            if abs(r.height) > abs(r.width) { upright += length } else { wide += length }
        }
        return upright > wide ? CGSize(width: 1080, height: 1920) : ReelPlayback.render
    }

    /// The transform that turns a track upright and fits it inside `render`,
    /// centred (black bars where the shapes differ).
    nonisolated static func fit(natural: CGSize, preferred: CGAffineTransform, into render: CGSize) -> CGAffineTransform {
        let oriented = CGRect(origin: .zero, size: natural).applying(preferred)
        let upright = preferred.concatenating(CGAffineTransform(translationX: -oriented.minX, y: -oriented.minY))
        let w = abs(oriented.width), h = abs(oriented.height)
        guard w > 0, h > 0 else { return preferred }
        let s = min(render.width / w, render.height / h)
        return upright
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: (render.width - w * s) / 2, y: (render.height - h * s) / 2))
    }
}

/// The reel playing in the editor: one AVPlayer over the composition, rebuilt
/// when the reel changes (keeping where it was).
@MainActor
@Observable
final class ReelPlayback {
    let player = AVPlayer()
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var isMuted = false
    private(set) var loading = true
    /// The films not in Photos on this device.
    private(set) var missing = 0
    /// The picture's shape for this reel (ReelComposition.shape).
    private(set) var frameSize: CGSize = ReelPlayback.render
    /// Width over height of `frameSize`.
    var aspect: CGFloat { frameSize.width / max(1, frameSize.height) }
    /// Repeat this part of the reel while playing.
    var loop: ClosedRange<Double>?
    /// Seconds a frame lasts on the reel.
    let frame = 1.0 / 30

    @ObservationIgnored private var assets: [String: AVAsset] = [:]
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var built: StudyReel?
    @ObservationIgnored private var statusWatch: NSKeyValueObservation?

    static let render = CGSize(width: 1920, height: 1080)

    /// Loads (or reloads) the reel; the playhead stays where it was.
    func load(_ reel: StudyReel, voice: URL?) async {
        guard reel != built || player.currentItem == nil else { return }
        generation += 1
        let mine = generation
        let keep = time
        let wasPlaying = isPlaying
        let (viewing, loaded) = await ReelComposition.resolved(reel, cache: assets)
        guard mine == generation else { return }
        assets = loaded
        missing = viewing.clips.filter { assets[$0.media.localId] == nil }.count
        debugLog("🎞️ reel load: \(reel.clips.count) clips, \(missing) not on this device, access \(PhotoVault.hasAccess)")
        let shape = await ReelComposition.shape(of: viewing, assets: assets)
        guard mine == generation else { return }
        if shape != frameSize { frameSize = shape }
        guard let made = try? await ReelComposition.build(viewing, assets: assets, render: shape, voice: voice),
              mine == generation else { loading = false; return }
        built = reel
        let item = AVPlayerItem(asset: made.composition)
        #if !targetEnvironment(simulator)
        // The simulator cannot show a composed picture (-12784, or a black
        // "ready" item): there the clips play without the fitting step.
        item.videoComposition = made.videoComposition
        #endif
        item.audioTimePitchAlgorithm = .timeDomain
        if let observer { player.removeTimeObserver(observer) }
        player.replaceCurrentItem(with: item)
        player.isMuted = isMuted
        // A safety net: if the composed picture cannot be played (the
        // simulator never can, -12784), play the clips without the
        // fitting step rather than nothing.
        let composition = made.composition
        statusWatch = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed, item.videoComposition != nil else { return }
            debugLog("🎞️ reel item failed: \(String(describing: item.error)) — retrying unfitted")
            DispatchQueue.main.async { self?.playPlain(composition, replacing: item) }
        }
        // … and if it never becomes ready (the iPhone simulator stalls).
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, self.player.currentItem === item, item.status != .readyToPlay else { return }
            debugLog("🎞️ reel item not ready after 3 s — playing unfitted")
            self.playPlain(composition, replacing: item)
        }
        player.actionAtItemEnd = .pause
        duration = made.duration
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] now in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.time = min(max(0, now.seconds), self.duration)
                if self.isPlaying, let loop = self.loop, self.time >= loop.upperBound {
                    self.seek(to: loop.lowerBound)
                } else if self.isPlaying, self.time >= self.duration - 0.02 {
                    self.isPlaying = false
                }
            }
        }
        loading = false
        seek(to: min(keep, duration))
        if wasPlaying { play() }
    }

    /// The clips without the fitting step, in place of an item that cannot play.
    private func playPlain(_ composition: AVComposition, replacing item: AVPlayerItem) {
        guard player.currentItem === item else { return }
        let plain = AVPlayerItem(asset: composition)
        plain.audioTimePitchAlgorithm = .timeDomain
        let at = time
        let wasPlaying = isPlaying
        player.replaceCurrentItem(with: plain)
        seek(to: at)
        if wasPlaying { player.rate = 1 }
    }

    func play() {
        guard player.currentItem != nil, duration > 0 else { return }
        if time >= duration - 0.05 { seek(to: loop?.lowerBound ?? 0) }
        player.rate = 1
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func toggle() { isPlaying ? pause() : play() }

    func seek(to seconds: Double) {
        let t = min(max(0, seconds), max(0, duration))
        time = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func step(_ frames: Int) {
        pause()
        seek(to: time + Double(frames) * frame)
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        player.isMuted = muted
    }

    func stop() {
        pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        player.replaceCurrentItem(with: nil)
        built = nil
        generation += 1
    }
}
