import SwiftUI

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

struct FilmScreen: View {
    let filmId: UUID
    var cutId: UUID? = nil

    var body: some View {
        FilmDeskHost(target: FilmWindowTarget(film: filmId, cut: cutId))
    }
}

extension FilmWindowTarget {
    /// A reel in the desk's Reel view; its Film side starts on the first clip's film.
    @MainActor
    static func reel(_ id: UUID, data: DataManager) -> FilmWindowTarget {
        FilmWindowTarget(film: data.studyReel(id)?.clips.first?.filmId ?? id, reel: id, view: .reel)
    }
}
