import SwiftUI

enum FilmDeskRouting {
    /// A reel opens in the desk's Reel view. The desk's Film side starts on
    /// its first clip's film.
    @MainActor
    static func openReel(_ id: UUID, data: DataManager, openWindow: OpenWindowAction) {
        let film = data.studyReel(id)?.clips.first?.filmId ?? id
        openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film, reel: id, view: .reel))
    }

}
