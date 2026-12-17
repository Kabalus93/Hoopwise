import Foundation
import AVFoundation
import Observation
import Photos

// SIDE BY SIDE (17 Dec 2026 — multicam; Services/GameAngles.swift). The
// angle on screen is the MASTER (its own ClipPlayback with the coaching
// player's controls); every other angle is a FOLLOWER: muted, no controls,
// kept on the same moment of the game. Four times a second each follower is
// brought in line with the master — playing or paused, the speed, and its
// place (`master.time + delta`, the angles' start difference on the clock):
// put back when it drifts more than a couple of frames while playing, or
// any at all while paused (so scrubbing and frame steps follow). An angle
// that was not rolling at that moment waits, paused.
@MainActor
@Observable
final class AngleSyncPlayback {
    struct Follower: Identifiable {
        let filmId: UUID
        let playback: ClipPlayback
        /// Seconds to add to the master's time for this angle's.
        var delta: Double
        var id: UUID { filmId }
    }

    private(set) var followers: [Follower] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private weak var master: ClipPlayback?
    /// A newer `follow` (or `stop`) overtakes one still loading its angles.
    @ObservationIgnored private var generation = 0

    /// Starts following `master` with these angles (asset + delta).
    func follow(_ master: ClipPlayback, angles: [(filmId: UUID, asset: AVAsset, delta: Double)]) async {
        stop()
        let mine = generation
        self.master = master
        var out: [Follower] = []
        for angle in angles {
            let playback = ClipPlayback()
            await playback.load(angle.asset)
            playback.pause()
            playback.setMuted(true)
            out.append(Follower(filmId: angle.filmId, playback: playback, delta: angle.delta))
        }
        guard mine == generation else {
            for follower in out { follower.playback.stop() }
            return
        }
        followers = out
        sync()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
    }

    func stop() {
        generation += 1
        timer?.invalidate()
        timer = nil
        for follower in followers { follower.playback.stop() }
        followers = []
    }

    /// Where a follower should be for the master at `time`, nil when that
    /// angle was not rolling then.
    nonisolated static func target(masterTime time: Double, delta: Double, duration: Double) -> Double? {
        let t = time + delta
        guard t >= 0, duration <= 0 || t <= duration else { return nil }
        return t
    }

    /// How far a follower may drift before it is put back.
    nonisolated static func tolerance(playing: Bool, frame: Double) -> Double {
        playing ? max(2.5 * frame, 0.08) : max(0.5 * frame, 0.01)
    }

    private func sync() {
        guard let master else { return }
        for follower in followers {
            let p = follower.playback
            guard p.duration > 0 else { continue }
            guard let target = Self.target(masterTime: master.time, delta: follower.delta, duration: p.duration) else {
                if p.isPlaying { p.pause() }
                continue
            }
            if p.speed != master.speed { p.setSpeed(master.speed) }
            if abs(p.time - target) > Self.tolerance(playing: master.isPlaying, frame: p.frame) { p.seek(to: target) }
            if master.isPlaying, !p.isPlaying { p.play() }
            if !master.isPlaying, p.isPlaying { p.pause() }
        }
    }
}

/// The footage of a session's angles, loaded once each from Photos.
@MainActor
@Observable
final class AngleFootage {
    private(set) var assets: [UUID: AVAsset] = [:]
    private(set) var missing: Set<UUID> = []
    @ObservationIgnored private var loading: Set<UUID> = []

    func load(_ film: StudyFilm) async -> AVAsset? {
        if let asset = assets[film.id] { return asset }
        #if DEBUG
        // A demo film made as a file (never Photos).
        if let demo = ReelComposition.debugAssets[film.media.localId] { assets[film.id] = demo; return demo }
        #endif
        guard !loading.contains(film.id) else { return nil }
        loading.insert(film.id)
        defer { loading.remove(film.id) }
        guard await PhotoVault.requestAccess(), let found = PhotoVault.assets(for: [film.media]).first?.asset,
              let loaded = await VideoPost.asset(for: found) else {
            missing.insert(film.id)
            return nil
        }
        missing.remove(film.id)
        assets[film.id] = loaded
        return loaded
    }
}

