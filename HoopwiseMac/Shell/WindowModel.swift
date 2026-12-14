import SwiftUI

/// Something a window can show on its own (WindowGroup(for:)), or the main
/// window's detail can show. Codable so windows restore on relaunch.
enum MacRoute: Hashable, Codable {
    case session(UUID)
    case athlete(UUID)
    /// A game being scored (its own window, full-screen capable).
    case game(session: UUID, game: UUID)

    /// The shared deep-link route, when there is one built on the Mac.
    init?(_ route: AppRoute) {
        switch route {
        case .session(let id): self = .session(id)
        case .athlete(let id): self = .athlete(id)
        default: return nil
        }
    }
}

/// What the main window's detail column shows.
enum MacDestination: Hashable, Codable {
    case place(MacPlace)
    case route(MacRoute)
}

/// One main window's state: where it is, where it has been, what floats over
/// it. Each window has its own (tabs and windows are independent).
@MainActor @Observable
final class WindowModel {
    var destination: MacDestination?
    private(set) var back: [MacDestination] = []
    private(set) var forward: [MacDestination] = []
    var paletteShown = false
    var inspectorShown = true
    /// File ▸ New Session from anywhere: the calendar opens and asks.
    var pendingNewSession = false
    /// File ▸ New Athlete from anywhere: Athletes opens and asks.
    var pendingNewAthlete = false
    /// File ▸ New ▸ Class from anywhere: Classes opens and asks.
    var pendingNewClass = false
    var pendingNewPlay = false
    var pendingNewDrill = false
    var pendingNewTeam = false
    /// An athlete asked for by a link, the palette or another page: Athletes
    /// opens with them selected.
    var pendingAthlete: UUID?

    /// Shows an athlete on the Athletes page.
    func showAthlete(_ id: UUID) {
        pendingAthlete = id
        go(.place(.athletes))
    }

    /// Moves to a destination, keeping history (Go ▸ Back / Forward, ⌘[ ⌘]).
    func go(_ next: MacDestination?) {
        guard next != destination else { return }
        if let current = destination { back.append(current) }
        if back.count > 50 { back.removeFirst(back.count - 50) }
        forward.removeAll()
        destination = next
    }

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func goBack() {
        guard let previous = back.popLast() else { return }
        if let current = destination { forward.append(current) }
        destination = previous
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        if let current = destination { back.append(current) }
        destination = next
    }

    // Restoration: the destination as a string in @SceneStorage.
    var storedDestination: String {
        get {
            guard let destination, let data = try? JSONEncoder().encode(destination) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
        set {
            guard let data = newValue.data(using: .utf8),
                  let value = try? JSONDecoder().decode(MacDestination.self, from: data) else { return }
            destination = value
        }
    }
}

extension FocusedValues {
    /// The key main window's model, for the menu bar's commands.
    @Entry var windowModel: WindowModel?
}

/// The main window that was key last: a link, Spotlight result or Siri request
/// goes there, also when HoopWise is not in front (no window is key then).
@MainActor
enum MainWindowRegistry {
    static weak var lastActive: WindowModel?
}
