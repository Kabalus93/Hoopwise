import Foundation
import AVFoundation
import Accelerate

// LINING ANGLES UP BY SOUND (17 Dec 2026 — multicam). Every camera hears the
// same game: the ball on the floor, whistles, shoes, voices. Each film's
// sound is turned into ONSETS — how much louder it is than a moment ago,
// every 10 ms — and one film's onsets slide over the other's until they
// match best (normalised cross-correlation, Accelerate). That gives how far
// apart the two films really are.
//
// · A film with NO measured clock (added from Photos, `alignedBy == "date"`):
//   searched ±60 s around what its own date says; applied when the match is
//   clear.
// · A film the clock placed: searched ±1 s, and applied only when the sound
//   disagrees with the clock by more than ¼ s (the clock is good to a few
//   hundredths; sound crosses a 28 m court in up to ~80 ms, so it is not
//   finer — it is what rescues a film the clock never placed).
// · A match counts only when it is clear: its correlation at least
//   `minimumScore` and at least `minimumMargin` × the best one elsewhere.
// Deterministic: the same two films give the same answer on every device.
nonisolated enum AngleAlignment {
    /// Onsets every 10 ms.
    static let hop = 0.01
    static let sampleRate = 8000.0
    /// How much of the reference is compared.
    static let window = 120.0
    static let shortestWindow = 20.0
    static let searchWithoutClock = 60.0
    static let searchWithClock = 1.0
    static let clockTrusted = 0.25
    static let minimumScore: Float = 0.2
    static let minimumMargin: Float = 1.3
    /// Peaks closer than this to the best are the same peak.
    static let peakWidth = 10

    struct Match: Equatable {
        /// Where the reference fits in the other (in onsets).
        let index: Int
        let score: Float
        let runnerUp: Float
        var isClear: Bool { score >= minimumScore && score >= runnerUp * minimumMargin }
    }

    // MARK: Pure

    /// Onsets of mono samples: RMS per `hop`, the rise from one to the next
    /// (never negative).
    static func onsets(_ samples: [Float], rate: Double = sampleRate, hop: Double = hop) -> [Float] {
        let size = max(1, Int(rate * hop))
        let count = samples.count / size
        guard count > 1 else { return [] }
        var rms = [Float](repeating: 0, count: count)
        samples.withUnsafeBufferPointer { buffer in
            for i in 0..<count {
                var value: Float = 0
                vDSP_rmsqv(buffer.baseAddress! + i * size, 1, &value, vDSP_Length(size))
                rms[i] = value
            }
        }
        var out = [Float](repeating: 0, count: count)
        for i in 1..<count { out[i] = max(0, rms[i] - rms[i - 1]) }
        return out
    }

    /// Where `reference` fits best inside `other` (longer): the normalised
    /// correlation at each place, the best, and the best clear of it.
    static func match(reference: [Float], in other: [Float]) -> Match? {
        let n = reference.count
        guard n >= 10, other.count >= n else { return nil }
        // The reference with mean 0, standard deviation 1.
        var mean: Float = 0, sd: Float = 0
        vDSP_normalize(reference, 1, nil, 1, &mean, &sd, vDSP_Length(n))
        guard sd > 0 else { return nil }
        var ref = [Float](repeating: 0, count: n)
        vDSP_normalize(reference, 1, &ref, 1, &mean, &sd, vDSP_Length(n))
        // Sliding sums of the other, for each window's spread.
        let places = other.count - n + 1
        var products = [Float](repeating: 0, count: places)
        // vDSP_conv with a positive filter stride correlates.
        vDSP_conv(other, 1, ref, 1, &products, 1, vDSP_Length(places), vDSP_Length(n))
        var sum = [Double](repeating: 0, count: other.count + 1)
        var squares = [Double](repeating: 0, count: other.count + 1)
        for i in 0..<other.count {
            sum[i + 1] = sum[i] + Double(other[i])
            squares[i + 1] = squares[i] + Double(other[i]) * Double(other[i])
        }
        var scores = [Float](repeating: 0, count: places)
        let size = Double(n)
        for i in 0..<places {
            let s = sum[i + n] - sum[i]
            let q = squares[i + n] - squares[i]
            let variance = max(0, q / size - (s / size) * (s / size))
            let spread = variance.squareRoot()
            scores[i] = spread > 1e-9 ? Float(Double(products[i]) / (size * spread)) : 0
        }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] || (scores[$0] == scores[$1] && $0 > $1) }) else { return nil }
        var runnerUp: Float = 0
        for i in scores.indices where abs(i - best) > peakWidth { runnerUp = max(runnerUp, scores[i]) }
        return Match(index: best, score: scores[best], runnerUp: max(runnerUp, 0.0001))
    }

    /// What the sound says: seconds to add to the other film's start, nil
    /// when the match is not clear. `referenceStart` = where the compared part
    /// starts in the reference, `otherStart` = where the searched part starts
    /// in the other, `delta` = the other's time minus the reference's as the
    /// film starts said.
    static func correction(match: Match, referenceStart: Double, otherStart: Double, delta: Double) -> Double? {
        guard match.isClear else { return nil }
        // The reference's first onset is at `otherStart + index × hop` in the other.
        let actual = otherStart + Double(match.index) * hop - referenceStart
        // A larger delta = the other started earlier: its start moves back.
        return delta - actual
    }

    /// How much of the reference to compare: at most `window`, and short
    /// enough to leave room to slide it a quarter of the overlap each way
    /// (or the whole search, when there is room) — compared whole, it could
    /// only be tried in one place.
    static func window(overlap: Double, search: Double) -> Double? {
        let margin = min(search, overlap / 4)
        let length = min(window, max(shortestWindow, overlap - 2 * margin))
        return length <= overlap ? length : nil
    }

    /// Whether a correction is applied: always for a film with no clock, only
    /// a real disagreement for a clock-placed one.
    static func applies(_ correction: Double, clockMeasured: Bool) -> Bool {
        clockMeasured ? abs(correction) > clockTrusted : true
    }

    // MARK: Reading the sound

    /// Mono samples at `sampleRate` of a stretch of a film (nil: no sound).
    static func samples(_ asset: AVAsset, from start: Double, length: Double) async -> [Float]? {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, start), preferredTimescale: 600),
                                       duration: CMTime(seconds: max(0, length), preferredTimescale: 600))
        guard reader.startReading() else { return nil }
        var out: [Float] = []
        out.reserveCapacity(Int(length * sampleRate))
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            var chunk = [Float](repeating: 0, count: bytes / MemoryLayout<Float>.size)
            chunk.withUnsafeMutableBytes { raw in
                _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: raw.baseAddress!)
            }
            out.append(contentsOf: chunk)
        }
        return reader.status == .failed ? nil : out
    }

    /// Lines `other` up against `reference` by their sound. `delta` = the
    /// other's time minus the reference's as their starts say now;
    /// `clockMeasured` = the other was placed by a measured clock.
    /// Seconds to add to the other's start, nil when the sound cannot say.
    static func correction(reference: AVAsset, referenceDuration: Double, other: AVAsset, otherDuration: Double,
                           delta: Double, clockMeasured: Bool) async -> Double? {
        let search = clockMeasured ? searchWithClock : searchWithoutClock
        // The part both filmed, by what the starts say.
        let from = max(0, -delta)
        let to = min(referenceDuration, otherDuration - delta)
        let overlap = to - from
        guard overlap >= shortestWindow else { return nil }
        guard let span = window(overlap: overlap, search: search) else { return nil }
        let length = span
        let refStart = from + (overlap - length) / 2
        let otherStart = max(0, refStart + delta - search)
        let otherEnd = min(otherDuration, refStart + delta + length + search)
        let otherLength = otherEnd - otherStart
        guard otherLength >= length else { return nil }
        guard let refSamples = await samples(reference, from: refStart, length: length),
              let otherSamples = await samples(other, from: otherStart, length: otherLength) else { return nil }
        guard let found = match(reference: onsets(refSamples), in: onsets(otherSamples)),
              let fix = correction(match: found, referenceStart: refStart, otherStart: otherStart, delta: delta),
              applies(fix, clockMeasured: clockMeasured) else { return nil }
        return fix
    }
}
