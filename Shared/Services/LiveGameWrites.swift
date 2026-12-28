import Foundation

// Lifted from Hoopwise/Views/Coaching/SessionGamesTabView.swift (14 Dec 2026)
// so the native Mac game window writes the same way. Unchanged.

/// The live game's store writes, batched: the latest copy of each game is
/// held and written 0.6 s after the last change (`flush` writes at once).
/// Each write is still the field-level `updateSessionGame` — only that game's
/// entry — so nothing else of the session is touched.
@MainActor
final class LiveGameWrites {
    private var pending: [UUID: (game: SessionGame, sessionId: UUID)] = [:]
    private var order: [UUID] = []
    private weak var dataManager: DataManager?
    private var task: Task<Void, Never>?
    static let delay: UInt64 = 600_000_000

    func schedule(_ game: SessionGame, sessionId: UUID, dataManager: DataManager) {
        self.dataManager = dataManager
        if pending[game.id] == nil { order.append(game.id) }
        pending[game.id] = (game, sessionId)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// A refresh during the debounce window must not roll back the next tap.
    func overlay(on games: [SessionGame], sessionId: UUID) -> [SessionGame] {
        games.map { game in
            guard let write = pending[game.id], write.sessionId == sessionId else { return game }
            return write.game
        }
    }

    /// A game about to be deleted: its waiting write is dropped.
    func discard(_ id: UUID) {
        pending[id] = nil
        order.removeAll { $0 == id }
    }

    func flush() {
        task?.cancel()
        task = nil
        guard let dataManager, !pending.isEmpty else { return }
        let writes = order.compactMap { pending[$0] }
        pending = [:]
        order = []
        for write in writes { dataManager.updateSessionGame(inSessionId: write.sessionId, game: write.game) }
    }
}
