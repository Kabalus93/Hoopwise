import Foundation
import Photos

// A video brought in as a session's game film (the Media tab's GAME FILM +,
// 19 Dec 2026): from Photos (named, never copied) or from Files (kept in
// iCloud Drive › Hoopsidian › Game Film — FilmFiles.swift). Placed on the game's
// clock by the video's own date, as a handheld angle. A video already filed
// for the session gives back its film.
@MainActor
enum GameFilmImport {
    struct Problem: LocalizedError {
        let errorDescription: String?
        static var unreadable: Problem {
            Problem(errorDescription: LocalizationManager.shared.currentLanguage == .chinese ? "读不到这段视频" : "That video could not be read")
        }
    }

    static func fromPhotos(_ localId: String, session: SessionEvent, data: DataManager) async throws -> UUID {
        guard await PhotoVault.requestAccess(),
              let media = PhotoVault.entries(localIds: [localId], sessionId: session.id).first,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject else {
            throw Problem.unreadable
        }
        return file(media, shot: asset.creationDate, duration: asset.duration, session: session, data: data)
    }

    static func fromFiles(_ url: URL, session: SessionEvent, data: DataManager) async throws -> UUID {
        let filed = try await FilmFiles.file(url, sessionId: session.id)
        return file(filed.media, shot: filed.shot, duration: filed.duration, session: session, data: data)
    }

    private static func file(_ media: VaultPhoto, shot: Date?, duration: Double, session: SessionEvent,
                             data: DataManager) -> UUID {
        if let existing = data.gameAngles(ofSession: session.id).first(where: { $0.media.sameAsset(as: media) }) {
            return existing.id
        }
        var angle = GameCameraAngle(mount: .handheld)
        angle.confirmed = true
        return data.fileGameFilm(media: media, sessionId: session.id, start: shot ?? session.startTime,
                                 duration: duration, angle: angle, offset: 0,
                                 settings: GameCameraSettings.load().film, alignedBy: "date")
    }
}
