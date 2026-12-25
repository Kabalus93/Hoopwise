import Foundation
import AVFoundation
import QuartzCore
import SwiftUI
import Photos
import os

// EXPORTING A REEL (Film Study step 4 — 10 Dec 2026). The same composition
// the editor plays (ReelComposition), at 16:9 (fitted), 9:16 or 1:1 (filled,
// centred), with the drawings BURNED IN as Core Animation layers timed to the
// reel — each mark appears when it does in the editor, arrows grow along
// their path, a zoom scales the picture — and the voice-over mixed in. The
// marks are the editor's own paths (ReelDrawingRenderer), so the video shows
// what the coach drew. The SIMULATOR cannot burn layers into a video (its
// Core Animation renderer crashes there): it exports without the drawings.

enum ReelAspect: String, CaseIterable, Identifiable {
    case wide, tall, square
    var id: String { rawValue }

    var size: CGSize {
        switch self {
        case .wide: return CGSize(width: 1920, height: 1080)
        case .tall: return CGSize(width: 1080, height: 1920)
        case .square: return CGSize(width: 1080, height: 1080)
        }
    }

    var fills: Bool { self != .wide }

    func title(chinese: Bool) -> String {
        switch self {
        case .wide: return "16:9"
        case .tall: return "9:16"
        case .square: return "1:1"
        }
    }
}

@MainActor
enum ReelExport {
    static var burnsDrawings: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    /// Writes the reel to a temporary .mp4.
    static func export(_ reel: StudyReel, aspect: ReelAspect, voice: URL?, sourceRanges: [ClosedRange<Double>]? = nil) async throws -> URL {
        let (reel, assets) = await ReelComposition.resolved(reel)
        guard !reel.clips.isEmpty, reel.clips.allSatisfy({ assets[$0.media.localId] != nil }) else {
            let message = LocalizationManager.shared.currentLanguage == .chinese
                ? "部分片段尚未下载，请等同步完成后再导出。" : "Some clips are unavailable. Wait for sync before exporting."
            throw NSError(domain: "Reel", code: 10, userInfo: [NSLocalizedDescriptionKey: message])
        }
        let built = try await ReelComposition.build(reel, assets: assets, render: aspect.size, fill: aspect.fills, voice: voice, sourceRanges: sourceRanges)
        let videoComposition = built.videoComposition.mutableCopy() as! AVMutableVideoComposition
        if burnsDrawings {
            let size = aspect.size
            let parent = CALayer()
            parent.frame = CGRect(origin: .zero, size: size)
            let videoLayer = CALayer()
            videoLayer.frame = parent.frame
            parent.addSublayer(videoLayer)
            let holder = CALayer()
            holder.frame = parent.frame
            holder.isGeometryFlipped = true
            parent.addSublayer(holder)
            // The marks were drawn on the editor's picture, which takes the
            // footage's shape (ReelComposition.shape — upright for phone film).
            let shape = await ReelComposition.shape(of: reel, assets: assets)
            let picture = pictureRect(in: size, fill: aspect.fills, ratio: shape.width / max(1, shape.height))
            addDrawings(of: reel, to: holder, picture: picture, duration: built.duration)
            addZooms(of: reel, to: videoLayer, size: size, picture: picture, duration: built.duration)
            videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parent)
        }
        let safe = reel.title.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "Reel" : safe).mp4")
        try? FileManager.default.removeItem(at: url)
        guard let session = AVAssetExportSession(asset: built.composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "Reel", code: 11)
        }
        session.videoComposition = videoComposition
        session.shouldOptimizeForNetworkUse = true
        do {
            try await session.export(to: url, as: .mp4)
        } catch {
            #if targetEnvironment(simulator)
            // The simulator cannot render a composed picture (-12784):
            // export the clips without the fitting step.
            try? FileManager.default.removeItem(at: url)
            guard let plain = AVAssetExportSession(asset: built.composition, presetName: AVAssetExportPresetHighestQuality) else { throw error }
            try await plain.export(to: url, as: .mp4)
            #else
            throw error
            #endif
        }
        return url
    }

    /// Where the 16:9 picture the marks were drawn on lands in the frame.
    static func pictureRect(in size: CGSize, fill: Bool, ratio: CGFloat = 16.0 / 9.0) -> CGRect {
        var w = size.width, h = size.width / ratio
        if fill {
            if h < size.height { h = size.height; w = h * ratio }
        } else if h > size.height {
            h = size.height; w = h * ratio
        }
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    /// When each mark shows, in reel seconds, and whether it draws itself on.
    static func schedule(_ reel: StudyReel) -> [(drawing: ReelDrawing, start: Double, end: Double, drawsOn: Bool)] {
        let timeline = ReelTimeline(reel)
        var out: [(ReelDrawing, Double, Double, Bool)] = []
        for clip in reel.clips {
            for freeze in clip.freezes {
                guard let range = timeline.range(ofFreeze: freeze.id) else { continue }
                let hold = range.upperBound - range.lowerBound
                for (d, at) in zip(freeze.drawings, Reels.appearances(count: freeze.drawings.count)) {
                    out.append((d, range.lowerBound + at * hold, range.upperBound, freeze.drawsOn))
                }
            }
        }
        for d in reel.drawings {
            guard let s = d.start, let e = d.end, e > s else { continue }
            out.append((d, s, e, true))
        }
        return out
    }

    private static func addDrawings(of reel: StudyReel, to holder: CALayer, picture: CGRect, duration: Double) {
        guard duration > 0 else { return }
        for item in schedule(reel) where item.drawing.kind != .zoom {
            if let track = item.drawing.track, track.count > 1 {
                holder.addSublayer(followLayer(item.drawing, track: track, picture: picture,
                                               from: item.start, to: item.end, duration: duration))
                continue
            }
            let group = CALayer()
            group.frame = picture
            group.opacity = 0
            for layer in layers(for: item.drawing, size: picture.size) {
                if item.drawsOn, let shape = layer as? CAShapeLayer, item.drawing.kind != .spotlight, shape.fillColor == nil || shape.fillColor == PlatformColor.clear.cgColor {
                    shape.strokeEnd = 1
                    let grow = CABasicAnimation(keyPath: "strokeEnd")
                    grow.fromValue = 0
                    grow.toValue = 1
                    grow.beginTime = AVCoreAnimationBeginTimeAtZero + item.start
                    grow.duration = 0.6
                    grow.fillMode = .backwards
                    grow.isRemovedOnCompletion = false
                    shape.add(grow, forKey: "grow")
                }
                group.addSublayer(layer)
            }
            group.add(visibility(from: item.start, to: item.end, total: duration), forKey: "show")
            holder.addSublayer(group)
        }
    }

    /// A followed athlete in the video: the dim and the ring move with the
    /// tracked path (a path keyframe per sample, on the reel's clock).
    private static func followLayer(_ d: ReelDrawing, track: [ReelTrackPoint], picture: CGRect,
                                    from: Double, to: Double, duration: Double) -> CALayer {
        let group = CALayer()
        group.frame = picture
        group.opacity = 0
        let size = picture.size
        let w = ReelDrawingRenderer.lineWidth(in: size)
        let color = PlatformColor(Color(hex: d.color))
        func ring(_ p: ReelTrackPoint) -> CGPath {
            CGPath(ellipseIn: CGRect(x: p.x * size.width, y: p.y * size.height,
                                     width: max(2, p.w * size.width), height: max(2, p.h * size.height)), transform: nil)
        }
        func hole(_ p: ReelTrackPoint) -> CGPath {
            let box = CGRect(x: p.x * size.width, y: p.y * size.height, width: p.w * size.width, height: p.h * size.height)
            let path = CGMutablePath()
            path.addRect(CGRect(origin: .zero, size: size))
            var t = ReelDrawingRenderer.scaledAbout(box, 1.25)
            path.addPath(CGPath(ellipseIn: box, transform: &t))
            return path
        }
        let dim = CAShapeLayer()
        dim.fillRule = .evenOdd
        dim.fillColor = PlatformColor.black.withAlphaComponent(0.42).cgColor
        dim.path = hole(track[0])
        let line = CAShapeLayer()
        line.fillColor = PlatformColor.clear.cgColor
        line.strokeColor = color.cgColor
        line.lineWidth = w * 0.9
        line.path = ring(track[0])
        for (layer, make) in [(dim, hole), (line, ring)] as [(CAShapeLayer, (ReelTrackPoint) -> CGPath)] {
            let move = CAKeyframeAnimation(keyPath: "path")
            move.values = track.map(make)
            move.keyTimes = track.map { NSNumber(value: max(0, min(1, $0.t / duration))) }
            move.calculationMode = .linear
            move.beginTime = AVCoreAnimationBeginTimeAtZero
            move.duration = duration
            move.isRemovedOnCompletion = false
            move.fillMode = .both
            layer.add(move, forKey: "follow")
            group.addSublayer(layer)
        }
        group.add(visibility(from: from, to: to, total: duration), forKey: "show")
        return group
    }

    /// Opacity 0 → 1 at `from`, → 0 after `to`, over the whole reel.
    private static func visibility(from: Double, to: Double, total: Double) -> CAKeyframeAnimation {
        let a = max(0, min(1, from / total)), b = max(a, min(1, to / total))
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0, 0, 1, 1, 0, 0]
        show.keyTimes = [0, NSNumber(value: max(0, a - 0.0001)), NSNumber(value: a), NSNumber(value: b),
                         NSNumber(value: min(1, b + 0.0001)), 1]
        show.calculationMode = .linear
        show.beginTime = AVCoreAnimationBeginTimeAtZero
        show.duration = total
        show.isRemovedOnCompletion = false
        show.fillMode = .both
        return show
    }

    /// One mark as layers, in a picture of this size (top-left origin).
    static func layers(for d: ReelDrawing, size: CGSize) -> [CALayer] {
        let color = PlatformColor(Color(hex: d.color))
        let w = ReelDrawingRenderer.lineWidth(in: size)
        switch d.kind {
        case .text:
            guard let at = d.points.first?.point(in: size) else { return [] }
            let words = (d.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return [] }
            let font = PlatformFont.systemFont(ofSize: max(14, size.width * 0.022), weight: .bold)
            let measured = (words as NSString).boundingRect(with: CGSize(width: size.width * 0.45, height: size.height),
                                                            options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
            let box = CALayer()
            box.frame = CGRect(x: at.x, y: at.y, width: measured.width + w * 5, height: measured.height + w * 3)
            box.backgroundColor = PlatformColor.black.withAlphaComponent(0.82).cgColor
            box.cornerRadius = w * 2.5
            let text = CATextLayer()
            text.string = NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: color])
            text.isWrapped = true
            text.contentsScale = 2
            text.frame = box.bounds.insetBy(dx: w * 2.5, dy: w * 1.5)
            box.addSublayer(text)
            return [box]
        case .spotlight:
            let glow = CAShapeLayer()
            glow.path = ReelDrawingRenderer.path(d, in: size).cgPath
            glow.fillColor = color.withAlphaComponent(0.32).cgColor
            glow.strokeColor = color.cgColor
            glow.lineWidth = w
            return [glow]
        case .zoom:
            return []
        default:
            let line = CAShapeLayer()
            line.path = ReelDrawingRenderer.path(d, in: size).cgPath
            line.fillColor = PlatformColor.clear.cgColor
            line.strokeColor = color.cgColor
            line.lineWidth = w
            line.lineCap = .round
            line.lineJoin = .round
            let dash = ReelDrawingRenderer.dash(d, in: size)
            if !dash.isEmpty { line.lineDashPattern = dash.map { NSNumber(value: Double($0)) } }
            var out: [CALayer] = [line]
            if let head = ReelDrawingRenderer.head(d, in: size) {
                let tip = CAShapeLayer()
                tip.path = head.cgPath
                if d.arrow == .screen {
                    tip.fillColor = PlatformColor.clear.cgColor
                    tip.strokeColor = color.cgColor
                    tip.lineWidth = w * 1.2
                    tip.lineCap = .round
                } else {
                    tip.fillColor = color.cgColor
                }
                out.append(tip)
            }
            return out
        }
    }

    /// A zoom scales the picture into its box while it shows.
    private static func addZooms(of reel: StudyReel, to videoLayer: CALayer, size: CGSize, picture: CGRect, duration: Double) {
        let zooms = schedule(reel).filter { $0.drawing.kind == .zoom }
        guard !zooms.isEmpty, duration > 0 else { return }
        var times: [NSNumber] = [0]
        var values: [CATransform3D] = [CATransform3DIdentity]
        for z in zooms.sorted(by: { $0.start < $1.start }) {
            let box = z.drawing.box
            guard box.width > 0.02, box.height > 0.02 else { continue }
            let scale = min(4, max(1, min(1 / box.width, 1 / box.height)))
            // The box's centre in the frame (the layer is not flipped: y up).
            let cx = picture.minX + box.midX * picture.width
            let cy = size.height - (picture.minY + box.midY * picture.height)
            let tx = (size.width / 2 - cx) * scale
            let ty = (size.height / 2 - cy) * scale
            let zoomed = CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1), CATransform3DMakeTranslation(tx, ty, 0))
            let ease = 0.35
            let a = z.start / duration, b = min(1, (z.start + ease) / duration)
            let c = max(b, (z.end - ease) / duration), d = min(1, z.end / duration)
            times += [NSNumber(value: a), NSNumber(value: b), NSNumber(value: c), NSNumber(value: d)]
            values += [CATransform3DIdentity, zoomed, zoomed, CATransform3DIdentity]
        }
        times.append(1)
        values.append(CATransform3DIdentity)
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = values.map { NSValue(caTransform3D: $0) }
        animation.keyTimes = times
        animation.beginTime = AVCoreAnimationBeginTimeAtZero
        animation.duration = duration
        animation.isRemovedOnCompletion = false
        animation.fillMode = .both
        videoLayer.add(animation, forKey: "zoom")
    }

    /// Puts a video into Photos (Hoopsidian › <album>); its local identifier.
    static func saveToPhotos(_ url: URL, album: String) async -> String? {
        let ids = await VaultFileImport.importIntoPhotos([url])
        guard let id = ids.first else { return nil }
        PhotoVault.file(localIds: [id], inAlbumNamed: album)
        return id
    }
}

#if DEBUG
/// HOOPWISE_REEL_EXPORT_CHECK=1 (run on the Mac — the simulator cannot burn
/// layers): makes a synthetic 4-second grey film in tmp (never Photos), a
/// reel with a freeze stop holding a yellow arrow, exports it at 16:9 and
/// 9:16, samples the frame in the freeze under the arrow's middle and logs
/// to hoopwise.mac / reel: "reel export <aspect> <seconds> s · arrow pixel r g b".
enum ReelExportCheck {
    static let log = Logger(subsystem: "hoopwise.mac", category: "reel")

    @MainActor
    static func run() async {
        do {
            let film = try await syntheticFilm()
            let media = VaultPhoto(localId: "debug-film", addedAt: Date())
            ReelComposition.debugAssets[media.localId] = AVURLAsset(url: film)
            let arrow = ReelDrawing(kind: .arrow, points: [ReelPoint(0.2, 0.7), ReelPoint(0.5, 0.5), ReelPoint(0.8, 0.3)],
                                    color: ReelColors.yellow, arrow: .cut)
            var clip = ReelClip(media: media, name: "Check", start: 0.5, end: 3.5)
            clip.freezes = [ReelFreeze(at: 1.5, hold: 2, drawings: [arrow], drawsOn: true)]
            let reel = StudyReel(title: "Reel check", clips: [clip],
                                 drawings: [ReelDrawing(kind: .circle, points: [ReelPoint(0.1, 0.1), ReelPoint(0.25, 0.3)],
                                                        color: ReelColors.red, start: 0, end: 1)])
            for aspect in [ReelAspect.wide, .tall] {
                let started = Date()
                let url = try await ReelExport.export(reel, aspect: aspect, voice: nil)
                let asset = AVURLAsset(url: url)
                let length = (try? await asset.load(.duration))?.seconds ?? 0
                // In the freeze (reel 1.0…3.0), well after the arrow drew on.
                let generator = AVAssetImageGenerator(asset: asset)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                let frame = try await generator.image(at: CMTime(seconds: 2.5, preferredTimescale: 600)).image
                let picture = ReelExport.pictureRect(in: aspect.size, fill: aspect.fills)
                let mid = CGPoint(x: picture.minX + 0.5 * picture.width, y: picture.minY + 0.5 * picture.height)
                let rgb = pixel(frame, at: mid, frameSize: aspect.size)
                let grey = pixel(frame, at: CGPoint(x: picture.minX + 0.5 * picture.width, y: picture.minY + 0.85 * picture.height), frameSize: aspect.size)
                log.notice("reel export \(aspect.rawValue, privacy: .public) \(String(format: "%.2f", length), privacy: .public) s in \(String(format: "%.1f", Date().timeIntervalSince(started)), privacy: .public) s · arrow pixel \(rgb, privacy: .public) · film pixel \(grey, privacy: .public)")
                try? FileManager.default.removeItem(at: url)
            }
        } catch {
            log.error("reel export failed: \(String(describing: error), privacy: .public)")
        }
        log.notice("reel export check done")
        exit(0)
    }

    /// HOOPWISE_REEL_VOICE_CHECK=1 (the Mac's film desk, step 7): a voice-over
    /// (a 2 s 440 Hz tone written as AAC like the recorder's, placed at reel
    /// 0.5 s) mixed into a 16:9 export of the synthetic film; reads the
    /// export's sound back and reports the loudest sample inside and outside
    /// the voice-over to stderr: "reel voice export … in <peak> out <peak>".
    @MainActor
    static func runVoice() async {
        do {
            let film = try await syntheticFilm()
            let media = VaultPhoto(localId: "debug-film", addedAt: Date())
            ReelComposition.debugAssets[media.localId] = AVURLAsset(url: film)
            let voiceURL = FileManager.default.temporaryDirectory.appendingPathComponent("debug-voice.m4a")
            try? FileManager.default.removeItem(at: voiceURL)
            // Written in its own scope: an AVAudioFile finishes the file when released.
            try {
                let format = AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1)!
                let file = try AVAudioFile(forWriting: voiceURL, settings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000,
                ])
                let frames = AVAudioFrameCount(22_050 * 2)
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
                buffer.frameLength = frames
                for i in 0..<Int(frames) { buffer.floatChannelData![0][i] = Float(0.5 * sin(2 * Double.pi * 440 * Double(i) / 22_050)) }
                try file.write(from: buffer)
            }()
            let written = (try? await AVURLAsset(url: voiceURL).load(.duration))?.seconds ?? 0
            FileHandle.standardError.write(Data(String(format: "reel voice file %.2f s\n", written).utf8))
            var reel = StudyReel(title: "Voice check", clips: [ReelClip(media: media, name: "Check", start: 0, end: 4)])
            reel.voice = ReelVoice(start: 0.5, length: 2)
            let url = try await ReelExport.export(reel, aspect: .wide, voice: voiceURL)
            let asset = AVURLAsset(url: url)
            let length = (try? await asset.load(.duration))?.seconds ?? 0
            let tracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
            var inside: Float = 0, outside: Float = 0
            if let track = tracks.first {
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
                    AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1,
                ])
                reader.add(output)
                reader.startReading()
                var t = 0.0
                while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
                    var length = 0
                    var pointer: UnsafeMutablePointer<Int8>?
                    CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
                    guard let pointer else { continue }
                    let count = length / MemoryLayout<Float>.size
                    pointer.withMemoryRebound(to: Float.self, capacity: count) { f in
                        for i in 0..<count {
                            let at = t + Double(i) / 22_050
                            let v = abs(f[i])
                            if at > 0.7 && at < 2.3 { inside = max(inside, v) } else if at < 0.4 || at > 2.7 { outside = max(outside, v) }
                        }
                    }
                    t += Double(count) / 22_050
                }
            }
            FileHandle.standardError.write(Data(String(format: "reel voice export %.2f s · %d sound track(s) · in %.3f out %.3f\n",
                                                       length, tracks.count, inside, outside).utf8))
            try? FileManager.default.removeItem(at: url)
        } catch {
            FileHandle.standardError.write(Data("reel voice export failed: \(error)\n".utf8))
        }
    }

    private static func pixel(_ image: CGImage, at point: CGPoint, frameSize: CGSize) -> String {
        let x = Int(point.x / frameSize.width * CGFloat(image.width))
        let y = Int(point.y / frameSize.height * CGFloat(image.height))
        var data = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "?" }
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return "\(data[0]) \(data[1]) \(data[2])"
    }

    /// A 4 s, 1280×720, 30 fps mid-grey film.
    private static func syntheticFilm() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reel-check-film.mov")
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1280, kCVPixelBufferHeightKey as String: 720,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for i in 0..<120 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) { memset(base, 0x80, CVPixelBufferGetDataSize(buffer)) }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }
}
#endif
