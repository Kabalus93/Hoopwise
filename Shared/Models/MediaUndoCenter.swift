import Foundation
import Observation

// THE ONE UNDO AFTER A REMOVAL (18 Dec 2026; shared since 19 Dec 2026 so the
// film desk and the reel views offer it too — Luther: "ability to delete clips
// and video and undo stuff should be built in at every step and it should be
// foolproof"). The iPhone / iPad show it as a toast (`.mediaUndoToast()`,
// Hoopwise/Views/Components/MediaSelection.swift) wherever a removal can land.

/// The one Undo after a removal, shown wherever `.mediaUndoToast()` is.
@Observable
final class MediaUndoCenter {
    static let shared = MediaUndoCenter()

    struct Item: Identifiable {
        let id = UUID()
        let message: String
        let undo: () -> Void
    }

    private(set) var item: Item?

    func offer(_ message: String, undo: @escaping () -> Void) {
        item = Item(message: message, undo: undo)
    }

    func performUndo() {
        let current = item
        item = nil
        current?.undo()
    }

    func dismiss(_ id: UUID) { if item?.id == id { item = nil } }
}

