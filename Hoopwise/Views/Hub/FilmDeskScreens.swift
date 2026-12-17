import SwiftUI

// THE FILM DESK ON THE iPAD (18 Dec 2026 — Direction B, step 7's last line):
// the same shared views as the Mac (Shared/Film/FilmDeskWindow.swift and
// FilmDeskReel*), full screen, in REGULAR width. Compact width (the iPhone, a
// narrow Split View) keeps today's screens: FilmCutScreen, GameFilmScreen and
// the reel's watch screen (sheet B12: "iPhone unchanged").

/// The desk filling the screen: no navigation bar, tab bar or status bar —
/// its own Back closes it.
struct FilmDeskHost: View {
    let target: FilmWindowTarget

    var body: some View {
        FilmWindow(target: target)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .navigationBarBackButtonHidden()
    }
}

/// A film: the desk on the iPad, the phone's screens in compact width.
struct FilmScreen: View {
    let filmId: UUID
    var cutId: UUID? = nil
    @Environment(\.horizontalSizeClass) private var sizeClass
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        if sizeClass == .regular {
            FilmDeskHost(target: FilmWindowTarget(film: filmId, cut: cutId))
        } else if dataManager.studyFilm(filmId)?.game != nil {
            GameFilmScreen(filmId: filmId)
        } else {
            FilmCutScreen(filmId: filmId)
        }
    }
}

extension FilmWindowTarget {
    /// A reel in the desk's Reel view; its Film side starts on the first clip's film.
    @MainActor
    static func reel(_ id: UUID, data: DataManager) -> FilmWindowTarget {
        FilmWindowTarget(film: data.studyReel(id)?.clips.first?.filmId ?? id, reel: id, view: .reel)
    }
}
