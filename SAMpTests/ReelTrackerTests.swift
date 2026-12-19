import XCTest
import AVFoundation
import CoreGraphics
@testable import Hoopwise

/// FOLLOW AN ATHLETE (19 Dec 2026): Vision's tracker follows a box through the
/// reel's picture. A made-up film — a white square crossing a dark court from
/// left to right — must be followed across.
@MainActor
final class ReelTrackerTests: XCTestCase {

    func testAFollowedSquareMovesAcross() async throws {
        let url = try await Self.movingSquareFilm()
        let asset = AVURLAsset(url: url)
        let media = VaultPhoto(localId: "test-track-\(UUID().uuidString)", addedAt: Date())
        ReelComposition.debugAssets[media.localId] = asset
        defer { ReelComposition.debugAssets[media.localId] = nil }
        let reel = StudyReel(title: "Track", clips: [ReelClip(media: media, start: 0, end: 3)])

        // The square starts at x 0.1…0.2 of the width, y 0.4…0.6.
        let path = await ReelTracker.follow(reel, box: CGRect(x: 0.08, y: 0.36, width: 0.14, height: 0.28),
                                            from: 0.1, until: 2.9) { _ in }
        XCTAssertGreaterThan(path.count, 5, "the tracker gave up at once")
        guard let first = path.first, let last = path.last else { return }
        XCTAssertGreaterThan(last.x - first.x, 0.3, "the light did not follow the square across: \(path.map(\.x))")
        XCTAssertEqual(last.y, first.y, accuracy: 0.1)

        // Between samples the spotlight slides.
        let mark = ReelDrawing(kind: .spotlight, points: [], start: first.t, end: last.t)
        var followed = mark
        followed.track = path
        let mid = followed.following(at: (first.t + last.t) / 2).box
        XCTAssertGreaterThan(mid.minX, first.x)
        XCTAssertLessThan(mid.minX, last.x)
    }

    func testAnOlderMarkReadsWithoutATrack() throws {
        let json = ##"{"id":"6B1D4A2C-1111-4222-8333-944455556666","kind":"spotlight","points":[{"x":0.1,"y":0.2},{"x":0.3,"y":0.4}],"color":"#FFD60A"}"##
        let d = try JSONDecoder().decode(ReelDrawing.self, from: Data(json.utf8))
        XCTAssertNil(d.track)
        XCTAssertEqual(d.following(at: 3).box, d.box)
    }

    /// 3 s, 320 × 180, 30 fps: a white square moving from x 0.1 to 0.8.
    static func movingSquareFilm() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("track-\(UUID().uuidString).mov")
        let size = CGSize(width: 320, height: 180)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let frames = 90
        for i in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32ARGB, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
            ctx.setFillColor(CGColor(red: 0.45, green: 0.3, blue: 0.18, alpha: 1))
            ctx.fill(CGRect(origin: .zero, size: size))
            let x = 0.1 + 0.7 * Double(i) / Double(frames - 1)
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: x * size.width, y: 0.4 * size.height, width: 0.1 * size.width, height: 0.2 * size.height))
            ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.9, alpha: 1))
            ctx.fill(CGRect(x: x * size.width + 8, y: 0.4 * size.height + 8, width: 0.1 * size.width - 16, height: 0.2 * size.height - 16))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }
}
