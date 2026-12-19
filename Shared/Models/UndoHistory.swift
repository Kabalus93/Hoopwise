import Foundation

/// Undo and redo as a list of states before each change (the film desk's
/// Film view keeps its films' states, as the Reel view keeps its reel's).
/// Pure; 50 steps kept. A `key` folds a run of the same small change (typing
/// a title letter by letter) into one step.
nonisolated struct UndoHistory<State: Equatable>: Equatable {
    static var limit: Int { 50 }
    private(set) var undoStack: [State] = []
    private(set) var redoStack: [State] = []
    private var lastKey: String?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Before a change: remember how things were.
    mutating func record(_ before: State, key: String? = nil) {
        if let key, key == lastKey, canUndo { return }
        undoStack.append(before)
        if undoStack.count > Self.limit { undoStack.removeFirst(undoStack.count - Self.limit) }
        redoStack.removeAll()
        lastKey = key
    }

    /// The state to go back to (`now` goes on the redo list).
    mutating func undo(from now: State) -> State? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(now)
        lastKey = nil
        return previous
    }

    mutating func redo(from now: State) -> State? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(now)
        lastKey = nil
        return next
    }
}
