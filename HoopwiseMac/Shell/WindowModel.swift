import SwiftUI

/// Something a window can show on its own (WindowGroup(for:)), or the main
/// window's detail can show. Codable so windows restore on relaunch.
enum MacRoute: Hashable, Codable {
    case session(UUID)
    case athlete(UUID)
    /// A game being scored (its own window, full-screen capable).
    case game(session: UUID, game: UUID)
    /// A game scored from a film (18 Dec 2026): the same window, the film above.
    case filmScore(session: UUID, game: UUID, film: UUID)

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
    /// A team asked for by another page: Teams opens on it.
    var pendingTeam: UUID?
    /// Something asked for by a link, Spotlight or Siri that a place shows
    /// (a class, a coach, a play, a drill…): the place takes it on appearing.
    var pendingOpen: AppRoute?
    /// Edit ▸ Find Athlete…: Athletes opens with its search field focused.
    var pendingFind = false

    /// Shows a team's page.
    func showTeam(_ id: UUID) {
        pendingTeam = id
        go(.place(.teams))
    }

    /// Shows any route: sessions and athletes as before, everything else on
    /// its place's page. Films and reels open their own windows (the caller
    /// passes `openWindow`).
    func show(_ route: AppRoute) {
        switch route {
        case .session(let id): go(.route(.session(id)))
        case .athlete(let id): showAthlete(id)
        case .team(let id): showTeam(id)
        case .program: pendingOpen = route; go(.place(.classes))
        case .privateClient: pendingOpen = route; go(.place(.revenue))
        case .coach: pendingOpen = route; go(.place(.staff))
        case .play: pendingOpen = route; go(.place(.plays))
        case .drill: pendingOpen = route; go(.place(.drills))
        case .lexicon: pendingOpen = route; go(.place(.glossary))
        case .studyPlayer, .film, .reel: pendingOpen = route; go(.place(.film))
        }
    }

    /// The waiting route, when it is one `accept` takes; cleared then.
    func takeOpen<T>(_ accept: (AppRoute) -> T?) -> T? {
        guard let route = pendingOpen, let value = accept(route) else { return nil }
        pendingOpen = nil
        return value
    }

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
/// goes there, also when Hoopsidian is not in front (no window is key then).
@MainActor
enum MainWindowRegistry {
    static weak var lastActive: WindowModel?
}

/// A place shows what it was asked for (a link, Spotlight, Siri): on
/// appearing and whenever it is asked again. `take` answers whether the route
/// was one of its own.
private struct TakeOpen: ViewModifier {
    let model: WindowModel
    let take: (AppRoute) -> Bool
    func body(content: Content) -> some View {
        content
            .onAppear(perform: run)
            .onChange(of: model.pendingOpen) { _, _ in run() }
    }
    private func run() {
        if let route = model.pendingOpen, take(route) { model.pendingOpen = nil }
    }
}

extension View {
    func takingOpen(_ model: WindowModel, _ take: @escaping (AppRoute) -> Bool) -> some View {
        modifier(TakeOpen(model: model, take: take))
    }
}
