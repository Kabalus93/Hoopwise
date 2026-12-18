import Foundation

extension SessionEvent {
    /// The lines of the notes the coach wrote — the app's own markers
    /// ("Skipped:", "Auto-closed:", plan moves, make-ups) left out. What the
    /// Plan's notes card shows (18 Dec 2026).
    var coachNoteLines: [String] {
        let markers = ["Skipped:", SessionLifecycle.autoCloseMarkerPrefix.trimmingCharacters(in: .whitespaces),
                       SessionPlanShift.movedMarker, SessionPlanShift.makeUpPrefix.trimmingCharacters(in: .whitespaces)]
        return (notes ?? "").split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            return line.isEmpty || markers.contains(where: { line.hasPrefix($0) }) ? nil : line
        }
    }
}
