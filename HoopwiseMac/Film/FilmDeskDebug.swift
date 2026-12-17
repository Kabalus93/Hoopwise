#if DEBUG && HOOPWISE_MACDEV
import SwiftUI
import AVFoundation

/// HOOPWISE_MAC_DEMO_GAMEFILM=1 (demo store only): a GAME FILM from two cameras
/// for the film desk — the newest sample session with a game gets stats
/// stamped 4–18 s after "now", two 22-second films are made as files (never
/// Photos: a brown gimbal angle and a blue corner angle filed by its date only,
/// so it asks to be lined up) and filed as the game camera would
/// (`fileGameFilm`), which cuts the highlights. =clear removes them.
/// HOOPWISE_MAC_FILM_OPEN=gamedesk opens the gimbal angle in the desk.
@MainActor
enum MacGameFilmDemo {
    static let gimbalId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000F21A")!
    static let cornerId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000F21B")!
    static let gimbalMedia = VaultPhoto(localId: "demo-game-gimbal", cloudId: nil, addedAt: Date())
    static let cornerMedia = VaultPhoto(localId: "demo-game-corner", cloudId: nil, addedAt: Date())

    static func apply(data: DataManager) async {
        guard MacDevStore.isDemo, let mode = ProcessInfo.processInfo.environment["HOOPWISE_MAC_DEMO_GAMEFILM"] else { return }
        if mode == "clear" { data.deleteFilm(gimbalId); data.deleteFilm(cornerId); return }
        guard let a = try? await MacFilmDemo.makeFilm(name: "demo-game-gimbal", seconds: 22),
              let b = try? await MacFilmDemo.makeFilm(name: "demo-game-corner", seconds: 22, court: (0.24, 0.42, 0.62)) else { return }
        ReelComposition.debugAssets[gimbalMedia.localId] = AVURLAsset(url: a)
        ReelComposition.debugAssets[cornerMedia.localId] = AVURLAsset(url: b)
        guard data.studyFilm(gimbalId) == nil else { return }
        guard let session = data.sessionEvents.filter({ $0.games.contains { $0.teams.count >= 2 } }).max(by: { $0.startTime < $1.startTime }),
              var game = session.games.first(where: { $0.teams.count >= 2 }) else {
            FileHandle.standardError.write(Data("gameFilm demo: no session with a two-team game\n".utf8))
            return
        }
        let start = Date()
        let home = game.teams[0], away = game.teams[1]
        guard home.playerIds.count >= 2, let them = away.playerIds.first else { return }
        let us = home.playerIds
        func stat(_ kind: GameStatAction.Kind, _ player: UUID, _ team: UUID, _ s: Double, assist: UUID? = nil) -> GameStatAction {
            var a = GameStatAction(playerId: player, teamId: team, kind: kind)
            a.assistId = assist
            a.at = start.addingTimeInterval(s)
            a.clock = Int(s)
            return a
        }
        game.events = [
            stat(.points(2), us[0], home.id, 4, assist: us[1]),
            stat(.steal, us[1], home.id, 9),
            stat(.points(2), us[1], home.id, 11),
            stat(.block, them, away.id, 14),
            stat(.points(3), us[0], home.id, 18, assist: us[1]),
        ]
        data.updateSessionGame(inSessionId: session.id, game: game)
        let settings = GameFilmSettings(lead: 3, tail: 2)
        _ = data.fileGameFilm(id: gimbalId, media: gimbalMedia, sessionId: session.id, start: start, duration: 22,
                              angle: GameCameraAngle(mount: .gimbal, confirmed: true), offset: 0, settings: settings)
        _ = data.fileGameFilm(id: cornerId, media: cornerMedia, sessionId: session.id, start: start, duration: 22,
                              angle: GameCameraAngle(mount: .tripod, place: .corner, confirmed: true), offset: 0,
                              settings: settings, alignedBy: "date")
        let n = data.studyFilm(gimbalId)?.cuts.count ?? 0
        FileHandle.standardError.write(Data("gameFilm demo: two angles, \(n) highlights on the gimbal\n".utf8))
    }
}
#endif
