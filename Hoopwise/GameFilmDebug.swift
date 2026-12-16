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
// HOOPWISE_SHOT=gameFilm (+ HOOPWISE_GAMEFILM_DEMO=1 makes it; =clear removes
// the demo films) opens the film page. HOOPWISE_SHOT=gameCamera opens the
// camera screen on the newest session.
@MainActor
enum GameFilmDemo {
    static let log = Logger(subsystem: "hoopwise.mac", category: "gameFilm")
    static let title = "Demo game film"

    static func run(_ mode: String, dm: DataManager) async -> UUID? {
        guard ScreenshotStore.isActive else { log.log("gameFilm demo: not the demo store"); return nil }
        if mode == "clear" {
            for film in dm.studyFilms where film.title == title { dm.deleteFilm(film.id) }
            return nil
        }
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

    /// A court-coloured film with a ball crossing and the seconds written large.
    static func makeFilm(seconds: Int, to url: URL) async {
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
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for i in 0..<(seconds * fps) {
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
                ctx.setFillColor(UIColor(red: 0.72, green: 0.5, blue: 0.3, alpha: 1).cgColor)
                ctx.fill(CGRect(origin: .zero, size: size))
                let bx = size.width / 2 + sin(t / 3) * 500
                ctx.setFillColor(UIColor.orange.cgColor)
                ctx.fillEllipse(in: CGRect(x: bx - 30, y: 300 + abs(sin(t * 3)) * 200, width: 60, height: 60))
                UIGraphicsPushContext(ctx)
                ctx.saveGState()
                ctx.translateBy(x: 0, y: size.height)
                ctx.scaleBy(x: 1, y: -1)
                let text = String(format: "%02d.%d s", Int(t), Int((t * 10).truncatingRemainder(dividingBy: 10))) as NSString
                text.draw(at: CGPoint(x: 40, y: 30), withAttributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 96, weight: .bold),
                                                                      .foregroundColor: UIColor.white])
                ctx.restoreGState()
                UIGraphicsPopContext()
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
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
            if mode == "1" || mode == "clear" { filmId = await GameFilmDemo.run(mode, dm: dataManager) }
            if filmId == nil { filmId = dataManager.studyFilms.first { $0.game != nil }?.id }
            done = true
        }
    }
}
#endif
