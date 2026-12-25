import Foundation
import AVFoundation
import Photos

// HIGHLIGHT FRAMES — taking them (19 Dec 2026; Models/HighlightFrames.swift
// says what they are). Only from footage that is ON THIS DEVICE: a Photos
// video asked for with no network, a Files film already downloaded, a DEBUG
// demo file. A game film is gigabytes — a picture never pulls one down from
// iCloud; the device that has it makes the pictures and they sync.

enum HighlightFrameMaker {

    /// The film's video, only if this device holds it.
    static func localVideo(_ media: VaultPhoto) async -> AVAsset? {
        #if DEBUG
        if let demo = ReelComposition.debugAssets[media.localId] { return demo }
        #endif
        if let parts = media.parts { return try? await FilmFiles.joined(parts, localOnly: true, progress: { _ in }) }
        if media.file != nil {
            return await Task.detached(priority: .utility) { () -> AVAsset? in
                guard let url = FilmFiles.url(for: media), FilmFiles.isDownloaded(url) else { return nil }
                return AVURLAsset(url: url)
            }.value
        }
        // Never asks for access from here (a background job).
        guard PhotoVault.hasAccess, let asset = PhotoVault.assets(for: [media]).first?.asset else { return nil }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        // This asset can also supply a persistent full-quality cut.
        options.deliveryMode = .highQualityFormat
        options.version = .current
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { av, _, _ in
                continuation.resume(returning: av)
            }
        }
    }

    /// One picture a cut, at the film seconds given (a time the film does
    /// not reach gives none).
    static func frames(from asset: AVAsset, at times: [(cut: UUID, time: Double)]) async -> [UUID: HighlightFrame] {
        await Task.detached(priority: .utility) { () -> [UUID: HighlightFrame] in
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: HighlightFrames.side, height: HighlightFrames.side)
            // A frame near the moment is enough, and far quicker than the exact one.
            let tolerance = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = tolerance
            generator.requestedTimeToleranceAfter = tolerance
            var out: [UUID: HighlightFrame] = [:]
            for item in times {
                if Task.isCancelled { break }
                let at = CMTime(seconds: max(0, item.time), preferredTimescale: 600)
                guard let picture = try? await generator.image(at: at).image,
                      let jpeg = HighlightFrames.jpeg(picture) else { continue }
                out[item.cut] = HighlightFrame(at: item.time, jpeg: jpeg)
            }
            return out
        }.value
    }
}

/// Runs the frame-taking once things are quiet (a film filed, its highlights
/// worked out, a film scored stat by stat) — at most every `longest` seconds
/// while changes keep coming, so a game scored from film is not uploaded
/// again after every stat.
@MainActor
final class HighlightFrameJob {
    static let shared = HighlightFrameJob()
    static let quiet = 4.0
    static let longest = 45.0
    /// A film this device does not hold is asked about again after this long.
    static let retryAfter = 600.0

    private var pending: Task<Void, Never>?
    private var first: Date?
    private var last = Date.distantPast
    private var notHere: [UUID: Date] = [:]
    /// Cuts (at the time wanted) the film gave no picture for.
    var failed: Set<String> = []

    func schedule(_ work: @escaping @MainActor () async -> Void) {
        let now = Date()
        last = now
        if first == nil { first = now }
        guard pending == nil else { return }
        pending = Task { @MainActor in
            while let started = self.first {
                try? await Task.sleep(for: .seconds(1))
                let now = Date()
                guard now.timeIntervalSince(self.last) >= Self.quiet
                        || now.timeIntervalSince(started) >= Self.longest else { continue }
                self.first = nil
                await work()
            }
            self.pending = nil
        }
    }

    func mayTry(_ film: UUID) -> Bool {
        guard let since = notHere[film] else { return true }
        return Date().timeIntervalSince(since) >= Self.retryAfter
    }

    func markNotHere(_ film: UUID) { notHere[film] = Date() }

    /// The film is on this device now (a screen just opened it).
    func arrived(_ film: UUID) { notHere[film] = nil }

    static func failKey(_ cut: UUID, _ time: Double) -> String { "\(cut)|\(Int((time * 10).rounded()))" }
}
