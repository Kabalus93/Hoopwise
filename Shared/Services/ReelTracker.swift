import Foundation
import AVFoundation
import CoreGraphics
import Vision

// FOLLOW AN ATHLETE (19 Dec 2026, Luther: "a spotlight that I can shine on an
// athlete and track him to show his motion"). The coach draws a box round the
// athlete on a paused frame; Vision's object tracker follows that box frame
// by frame through the reel's own picture (the composition the editor plays,
// so the box lands where it was drawn) until the clip ends, a few seconds
// pass, or the tracker loses them. On the device; nothing leaves it.

enum ReelTracker {
    /// The longest a follow runs, reel seconds.
    static let longest: Double = 12
    /// Samples a second.
    static let rate: Double = 12

    /// Follows the box (0…1, top-left origin, of the editor's picture) from
    /// `start` to `until`. Returns the path, the first sample at `start`;
    /// empty when the film is not on this device.
    @MainActor
    static func follow(_ reel: StudyReel, box: CGRect, from start: Double, until: Double,
                       progress: @escaping @MainActor (Double) -> Void) async -> [ReelTrackPoint] {
        let assets = await ReelComposition.assets(for: reel)
        guard !assets.isEmpty else { return [] }
        let shape = await ReelComposition.shape(of: reel, assets: assets)
        guard let built = try? await ReelComposition.build(reel, assets: assets, render: shape) else { return [] }
        let end = min(until, start + longest, built.duration)
        guard end > start + 0.1 else { return [] }
        nonisolated(unsafe) let asset: AVAsset = built.composition
        nonisolated(unsafe) let composition: AVVideoComposition = built.videoComposition
        return await Task.detached(priority: .userInitiated) {
            await run(asset: asset, composition: composition, box: box, start: start, end: end, progress: progress)
        }.value
    }

    private static func run(asset: AVAsset, composition: AVVideoComposition, box: CGRect, start: Double, end: Double,
                            progress: @escaping @MainActor (Double) -> Void) async -> [ReelTrackPoint] {
        let generator = AVAssetImageGenerator(asset: asset)
        #if !targetEnvironment(simulator)
        generator.videoComposition = composition
        #endif
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        let tolerance = CMTime(seconds: 0.5 / rate, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var out = [ReelTrackPoint(t: start, x: box.minX, y: box.minY, w: box.width, h: box.height)]
        // Vision's normalised space has its origin at the bottom left.
        var observation = VNDetectedObjectObservation(boundingBox: flip(box))
        let handler = VNSequenceRequestHandler()
        var misses = 0
        let steps = Int(((end - start) * rate).rounded(.down))
        guard steps > 0 else { return out }
        for i in 1...steps {
            if Task.isCancelled { break }
            let t = start + Double(i) / rate
            guard let picture = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image else { continue }
            let request = VNTrackObjectRequest(detectedObjectObservation: observation)
            request.trackingLevel = .accurate
            do { try handler.perform([request], on: picture) } catch { break }
            guard let found = request.results?.first as? VNDetectedObjectObservation else { break }
            if found.confidence < 0.3 {
                misses += 1
                if misses >= 4 { break }
                continue
            }
            misses = 0
            observation = found
            let r = flip(found.boundingBox)
            out.append(ReelTrackPoint(t: t, x: r.minX, y: r.minY, w: r.width, h: r.height))
            let share = Double(i) / Double(steps)
            await progress(share)
        }
        return smoothed(out)
    }

    private static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    /// A light moving average so the light glides instead of shivering; the
    /// size settles to the first box's (players do not grow).
    static func smoothed(_ points: [ReelTrackPoint]) -> [ReelTrackPoint] {
        guard points.count > 2, let first = points.first else { return points }
        var out: [ReelTrackPoint] = []
        for i in points.indices {
            let window = points[max(0, i - 2)...min(points.count - 1, i + 2)]
            let n = Double(window.count)
            let cx = window.map { $0.x + $0.w / 2 }.reduce(0, +) / n
            let cy = window.map { $0.y + $0.h / 2 }.reduce(0, +) / n
            let w = (first.w + window.map(\.w).reduce(0, +) / n) / 2
            let h = (first.h + window.map(\.h).reduce(0, +) / n) / 2
            out.append(ReelTrackPoint(t: points[i].t, x: cx - w / 2, y: cy - h / 2, w: w, h: h))
        }
        return out
    }
}
