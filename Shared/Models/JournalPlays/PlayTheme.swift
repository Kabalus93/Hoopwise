import SwiftUI
import Observation

// PLAY DRAWING THEMES (7 Dec 2026, Luther: "add this style to hoopwise play
// editor as a theme that can be picked in the play editor setting / coach
// board. one would be original Hoopsidian style and the other be this style
// let's call it classic").
//
// Hoopsidian — the app's own look: players in blue rings, dashed circles where
//   they end up, ink lines, zigzag dribbles, the court in soft lines that
//   follow light and dark.
// Classic — a club coaching sheet's look (his "Reacción a balón interior"
//   sheet, measured): the court on white paper in black with its full
//   markings and a firm frame, players as bold numbers with only the ball
//   handler circled, lines in navy (or the step's key actions navy and the
//   rest black), wave dribbles, notched arrowheads.
//
// One choice for the device (UserDefaults `plays.theme`), read by every
// court a play is drawn on: the editor, the Coach board, drill drawings, the
// play page and its playback, thumbnails, the Home card. A printed play sheet
// chooses its own style (Classic unless the coach picks Hoopsidian).
enum PlayTheme: String, CaseIterable, Identifiable, Sendable {
    case hoopwise, classic

    var id: String { rawValue }

    /// Name (through jp — see JournalPlayStringsAdded).
    var label: JPString {
        switch self {
        case .hoopwise: "Hoopsidian"
        case .classic: "Classic"
        }
    }

    var summary: JPString {
        switch self {
        case .hoopwise: "Players in blue rings, the app's own colours."
        case .classic: "A coaching sheet: black court on white, bold numbers, navy lines."
        }
    }
}

/// The device's theme. Observable, so a court redraws when it changes —
/// and only then (an @AppStorage on Home redrew it forever; see CLAUDE.md).
@Observable
final class PlayThemeStore {
    static let shared = PlayThemeStore()
    static let key = "plays.theme"

    var theme: PlayTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: Self.key) }
    }

    private init() {
        theme = UserDefaults.standard.string(forKey: Self.key).flatMap(PlayTheme.init(rawValue:)) ?? .hoopwise
    }
}

/// "Style ▸ Hoopsidian / Classic" — the same menu in the editor's top bar, the
/// Coach board, the play page and the Plays library.
struct PlayThemeMenu: View {
    var compactLabel = false

    var body: some View {
        let store = PlayThemeStore.shared
        Menu {
            Picker(selection: Binding(get: { store.theme }, set: { store.theme = $0 })) {
                ForEach(PlayTheme.allCases) { theme in
                    Text(verbatim: jp(theme.label)).tag(theme)
                }
            } label: { EmptyView() }
            .pickerStyle(.inline)
            Text(verbatim: jp(store.theme.summary))
        } label: {
            Label { Text(verbatim: compactLabel ? jp("Style") : jp("Style") + " · " + jp(store.theme.label)) }
                icon: { Image(systemName: "paintpalette") }
        }
        .accessibilityIdentifier("plays.theme")
    }
}
