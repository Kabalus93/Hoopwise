#if DEBUG
import SwiftUI
import AVFoundation
import Photos
import os

// DEBUG: a game film on the simulator (17 Dec 2026). The simulator has no
// camera and no gimbal, so this makes what a game camera would leave behind:
// a 60-second synthetic film in Photos, a sample-season game whose stats are
// stamped inside it, and the game film — then cuts its highlights the same
// way the camera does. DEMO STORE ONLY (HOOPWISE_SCREENSHOT_STORE / the
// simulator marker): it writes stats into a sample game.
//
// HOOPWISE_SHOT=gameFilm (+ HOOPWISE_GAMEFILM_DEMO=1 makes it; =angles makes
// two angles of one game, the second to be lined up by sound; =clear removes
// the demo films) opens the film page. HOOPWISE_SHOT=gameCamera opens the
// camera screen on the newest session.
@MainActor
enum GameFilmDemo {
    static let log = Logger(subsystem: "hoopwise.mac", category: "gameFilm")
    static let title = "Demo game film"

    static func run(_ mode: String, dm: DataManager) async -> UUID? {
        guard ScreenshotStore.isActive else { log.log("gameFilm demo: not the demo store"); return nil }
        if mode == "clear" {
            for film in dm.studyFilms where film.title.hasPrefix(title) || film.title.hasPrefix(anglesTitle) { dm.deleteFilm(film.id) }
            return nil
        }
        if mode == "angles" { return await runAngles(dm: dm) }
        if let existing = dm.studyFilms.first(where: { $0.title == title }) { return existing.id }
        guard let session = dm.sessionEvents.filter({ !$0.games.isEmpty }).max(by: { $0.startTime < $1.startTime }),
              var game = session.games.first else { log.log("gameFilm demo: no session with games"); return nil }
        // The film starts now; the stats land inside its 60 s.
        let start = Date()
        let blue = game.teams.first?.id ?? UUID(), other = game.teams.dropFirst().first?.id ?? UUID()
        let us = game.teams.first?.playerIds ?? [], them = game.teams.dropFirst().first?.playerIds ?? []
        guard us.count >= 2, !them.isEmpty else { log.log("gameFilm demo: teams too small"); return nil }
        func action(_ kind: GameStatAction.Kind, _ player: UUID, _ team: UUID, at seconds: Double, assist: UUID? = nil) -> GameStatAction {
            var a = GameStatAction(playerId: player, teamId: team, kind: kind)
            a.assistId = assist
            a.at = start.addingTimeInterval(seconds)
            a.clock = Int(seconds)
            return a
        }
        game.events = [
            action(.points(2), us[0], blue, at: 14, assist: us[1]),
            action(.rebound, them[0], other, at: 20),
            action(.steal, us[1], blue, at: 27),
            action(.points(2), us[1], blue, at: 31),
            action(.block, them[0], other, at: 40),
            action(.points(3), us[0], blue, at: 47),
            action(.miss, them[0], other, at: 52),
            action(.rebound, us[1], blue, at: 53),
            action(.points(2), us[1], blue, at: 54, assist: us[0])
        ]
        dm.updateSessionGame(inSessionId: session.id, game: game)
        guard await PhotoVault.requestAccess() else { log.log("gameFilm demo: no Photos access"); return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-game-film.mov")
        await makeFilm(seconds: 60, to: url)
        guard let local = await VaultFileImport.importIntoPhotos([url]).first,
              let media = PhotoVault.entries(localIds: [local], sessionId: session.id).first else {
            log.log("gameFilm demo: could not save the film"); return nil
        }
        let info = GameFilmInfo(sessionId: session.id, start: start, cameraName: "iPhone (demo)",
                                settings: GameFilmSettings(lead: 8, tail: 3))
        let film = StudyFilm(media: media, title: title, kind: .game, duration: 60, game: info)
        dm.addFilm(film)
        dm.reconcileHighlights(film: film.id)
        log.log("gameFilm demo: \(dm.studyFilm(film.id)?.cuts.count ?? 0, privacy: .public) highlights")
        return film.id
    }

    static let anglesTitle = "Demo two angles"

    /// MULTICAM: two films of one sample game — a gimbal one and a corner one
    /// that started 1.3 s later but was filed as if it started with the
    /// gimbal (only the video's date — `alignedBy: "date"`), both with the
    /// same clicks (bounces) on their sound. The film page lines the corner up
    /// by sound (it should find +1.3 s). Logs what it made.
    static func runAngles(dm: DataManager) async -> UUID? {
        if let existing = dm.studyFilms.first(where: { $0.title.hasPrefix(anglesTitle) && $0.game?.cameraAngle.mount == .gimbal }) {
            return existing.id
        }
        guard let session = dm.sessionEvents.filter({ !$0.games.isEmpty }).max(by: { $0.startTime < $1.startTime }),
              var game = session.games.first else { log.log("gameFilm demo: no session with games"); return nil }
        let start = Date()
        let blue = game.teams.first?.id ?? UUID(), other = game.teams.dropFirst().first?.id ?? UUID()
        let us = game.teams.first?.playerIds ?? [], them = game.teams.dropFirst().first?.playerIds ?? []
        guard us.count >= 2, !them.isEmpty else { log.log("gameFilm demo: teams too small"); return nil }
        func action(_ kind: GameStatAction.Kind, _ player: UUID, _ team: UUID, at seconds: Double, assist: UUID? = nil) -> GameStatAction {
            var a = GameStatAction(playerId: player, teamId: team, kind: kind)
            a.assistId = assist
            a.at = start.addingTimeInterval(seconds)
            a.clock = Int(seconds)
            return a
        }
        game.events = [
            action(.points(2), us[0], blue, at: 16, assist: us[1]),
            action(.steal, us[1], blue, at: 27),
            action(.points(2), us[1], blue, at: 31),
            action(.block, them[0], other, at: 40),
            action(.points(3), us[0], blue, at: 49, assist: us[1])
        ]
        dm.updateSessionGame(inSessionId: session.id, game: game)
        guard await PhotoVault.requestAccess() else { log.log("gameFilm demo: no Photos access"); return nil }
        // Bounces through the game, the same for both cameras.
        // Irregular, like a game (bounces on a grid look alike shifted by a
        // whole second, and the sound would rightly refuse them).
        var bounces: [Double] = []
        var seed: UInt64 = 99
        var t = 1.0
        while t < 58 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            t += 0.35 + Double(seed >> 40) / Double(1 << 24) * 1.1
            bounces.append(t)
        }
        let late = 1.3
        let a = FileManager.default.temporaryDirectory.appendingPathComponent("demo-angle-gimbal.mov")
        let b = FileManager.default.temporaryDirectory.appendingPathComponent("demo-angle-corner.mov")
        await makeFilm(seconds: 60, to: a, tint: UIColor(red: 0.72, green: 0.5, blue: 0.3, alpha: 1), clicks: bounces)
        await makeFilm(seconds: 58, to: b, tint: UIColor(red: 0.25, green: 0.45, blue: 0.7, alpha: 1),
                       clicks: bounces.map { $0 - late }.filter { $0 > 0 }, clockOffset: late)
        let ids = await VaultFileImport.importIntoPhotos([a, b])
        guard ids.count == 2 else { log.log("gameFilm demo: could not save the films"); return nil }
        let media = PhotoVault.entries(localIds: ids, sessionId: session.id)
        guard media.count == 2 else { return nil }
        let settings = GameFilmSettings(lead: 8, tail: 3)
        let gimbal = dm.fileGameFilm(media: media[0], sessionId: session.id, start: start, duration: 60,
                                     angle: GameCameraAngle(mount: .gimbal, confirmed: true), offset: 0, settings: settings)
        // Filed as if it started with the gimbal: only its date says when.
        dm.fileGameFilm(media: media[1], sessionId: session.id, start: start, duration: 58,
                        angle: GameCameraAngle(mount: .tripod, place: .corner, confirmed: true), offset: 0,
                        settings: settings, alignedBy: "date")
        for film in dm.gameFilms(ofSession: session.id) where !film.title.hasPrefix(anglesTitle) {
            dm.setFilm(film.id) { $0.title = anglesTitle + " · " + ($0.game?.cameraAngle.label(chinese: false) ?? "") }
        }
        log.log("gameFilm demo: two angles, \(dm.gamePlays(ofSession: session.id).count, privacy: .public) plays")
        return gimbal
    }

    /// A court-coloured film with a ball crossing and the seconds written
    /// large; with `clicks`, a sound track of bounces at those seconds.
    /// `clockOffset` = the game's seconds shown on the picture are the film's
    /// seconds plus this (a camera that started later).
    static func makeFilm(seconds: Int, to url: URL, tint: UIColor = UIColor(red: 0.72, green: 0.5, blue: 0.3, alpha: 1),
                         clicks: [Double]? = nil, clockOffset: Double = 0) async {
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return }
        let size = CGSize(width: 1280, height: 720)
        let fps = 10
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height])
        writer.add(input)
        let rate = 44_100.0
        var audio: AVAssetWriterInput?
        if clicks != nil {
            let sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96_000])
            writer.add(sound)
            audio = sound
        }
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let perFrame = Int(rate) / fps
        for i in 0..<(seconds * fps) {
            if let audio, let clicks {
                while !audio.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
                if let buffer = soundBuffer(from: i * perFrame, count: perFrame, rate: rate, clicks: clicks) { audio.append(buffer) }
            }
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
            guard let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { break }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                let t = Double(i) / Double(fps)
                ctx.setFillColor(tint.cgColor)
                ctx.fill(CGRect(origin: .zero, size: size))
                let bx = size.width / 2 + sin(t / 3) * 500
                ctx.setFillColor(UIColor.orange.cgColor)
                ctx.fillEllipse(in: CGRect(x: bx - 30, y: 300 + abs(sin(t * 3)) * 200, width: 60, height: 60))
                UIGraphicsPushContext(ctx)
                ctx.saveGState()
                ctx.translateBy(x: 0, y: size.height)
                ctx.scaleBy(x: 1, y: -1)
                let game = t + clockOffset
                let text = String(format: "%02d.%d s", Int(game), Int((game * 10).truncatingRemainder(dividingBy: 10))) as NSString
                text.draw(at: CGPoint(x: 40, y: 30), withAttributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 96, weight: .bold),
                                                                      .foregroundColor: UIColor.white])
                ctx.restoreGState()
                UIGraphicsPopContext()
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        audio?.markAsFinished()
        await writer.finishWriting()
    }

    /// `count` samples of room hum with a bounce at each click (seconds).
    static func soundBuffer(from first: Int, count: Int, rate: Double, clicks: [Double]) -> CMSampleBuffer? {
        var samples = [Float](repeating: 0, count: count)
        for k in 0..<count {
            let n = first + k
            samples[k] = Float(sin(Double(n) * 0.031)) * 0.01
        }
        let from = Double(first) / rate, to = Double(first + count) / rate
        for click in clicks where click + 0.03 >= from && click <= to {
            let at = Int(click * rate)
            for k in 0..<count {
                let since = first + k - at
                guard since >= 0, since < 1300 else { continue }
                samples[k] += Float(0.7 * (1 - Double(since) / 1300) * sin(Double(since) * 0.9))
            }
        }
        var asbd = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                                               mFormatFlags: kLinearPCMFormatFlagIsFloat | kLinearPCMFormatFlagIsPacked,
                                               mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
                                               mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                             magicCookie: nil, extensions: nil, formatDescriptionOut: &format) == noErr,
              let format else { return nil }
        let bytes = count * 4
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: bytes,
                                                 flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block else { return nil }
        samples.withUnsafeBytes { raw in
            _ = CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        }
        var buffer: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format,
                                                             sampleCount: count,
                                                             presentationTimeStamp: CMTime(value: CMTimeValue(first), timescale: CMTimeScale(rate)),
                                                             packetDescriptions: nil, sampleBufferOut: &buffer)
        return buffer
    }
}

/// The gallery host: makes (or finds) the demo film, then shows its page.
struct GameFilmDemoPage: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var filmId: UUID?
    @State private var done = false

    var body: some View {
        NavigationStack {
            if let filmId {
                GameFilmScreen(filmId: filmId)
            } else {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(done ? "No game film (set HOOPWISE_GAMEFILM_DEMO=1 on the demo store)" : "Making the demo game film…")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task {
            let mode = ProcessInfo.processInfo.environment["HOOPWISE_GAMEFILM_DEMO"] ?? ""
            if mode == "1" || mode == "clear" || mode == "angles" { filmId = await GameFilmDemo.run(mode, dm: dataManager) }
            if filmId == nil { filmId = dataManager.studyFilms.first { $0.game != nil }?.id }
            done = true
        }
    }
}
#endif
