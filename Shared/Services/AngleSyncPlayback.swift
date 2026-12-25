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
    /// iCloud download of a film, 0…1, while Photos reports one.
    private(set) var progress: [UUID: Double] = [:]
    /// Photos' own reason a film could not be opened.
    private(set) var problems: [UUID: String] = [:]
    /// A load already under way — a second caller waits for the same one
    /// (it used to get nil and give up, leaving its screen on "Opening…").
    @ObservationIgnored private var inFlight: [UUID: (token: UUID, task: Task<AVAsset?, Never>)] = [:]

    func load(_ film: StudyFilm) async -> AVAsset? {
        if let asset = assets[film.id] { return asset }
        #if DEBUG
        // A demo film made as a file (never Photos).
        if let demo = ReelComposition.debugAssets[film.media.localId] { assets[film.id] = demo; return demo }
        #endif
        if let running = inFlight[film.id] { return await running.task.value }
        let id = film.id, media = film.media, token = UUID()
        let task = Task { @MainActor [weak self] () -> AVAsset? in
            guard let self else { return nil }
            defer { if self.inFlight[id]?.token == token { self.inFlight[id] = nil; self.progress[id] = nil } }
            self.problems[id] = nil
            self.missing.remove(id)
            // From Photos or from Files (FilmFiles.swift).
            let result = await FilmFiles.load(media) { value in
                Task { @MainActor [weak self] in
                    guard let self, self.inFlight[id]?.token == token else { return }
                    self.progress[id] = value
                }
            }
            switch result {
            case .success(let loaded):
                self.assets[id] = loaded
                FilmPreviews.sourceOpened(media, asset: loaded)
                // On this device now: its highlights can get their pictures.
                SwiftDataManager.shared.highlightFootageArrived(film: id)
                return loaded
            case .failure(let problem):
                if problem.notHere { self.missing.insert(id) }
                else if !problem.cancelled { self.problems[id] = problem.message }
                return nil
            }
        }
        inFlight[film.id] = (token, task)
        return await task.value
    }

    /// Stops loading a film (its screen went), so the download isn't left running.
    func cancel(_ filmId: UUID) {
        inFlight[filmId]?.task.cancel()
        inFlight[filmId] = nil
        progress[filmId] = nil
    }

    /// Clears a failed film so `load` tries Photos again.
    func forget(_ filmId: UUID) {
        problems[filmId] = nil
        missing.remove(filmId)
    }
}

