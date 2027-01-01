import CoreGraphics
import Foundation

/// Mac calendar multi-select (click, ⌘-click, ⇧-click, marquee) and which of
/// a selection can take Skip or Delete. Pure: the calendar view applies the
/// result; skip and delete still go through DataManager.
nonisolated enum CalendarSessionSelection {

    struct State: Equatable {
        var ids: Set<UUID>
        var anchor: UUID?

        static let empty = State(ids: [], anchor: nil)

        init(ids: Set<UUID> = [], anchor: UUID? = nil) {
            self.ids = ids
            self.anchor = anchor
        }
    }

    /// Click selects one. ⌘-click adds or takes away. ⇧-click takes the
    /// range from the anchor in `ordered` (visible sessions, start-time
    /// order). ⌘⇧-click adds that range to the current selection.
    static func click(_ id: UUID, state: State, ordered: [UUID],
                      command: Bool, shift: Bool) -> State {
        if shift, let range = range(from: state.anchor ?? state.ids.first, to: id, in: ordered) {
            if command {
                return State(ids: state.ids.union(range), anchor: state.anchor ?? range.first)
            }
            return State(ids: range, anchor: state.anchor ?? range.first)
        }
        if command {
            var ids = state.ids
            if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
            return State(ids: ids, anchor: id)
        }
        return State(ids: [id], anchor: id)
    }

    /// Right-click on a session outside the selection selects only that one,
    /// as Calendar.app does. Right-click inside a multi-selection keeps it.
    static func rightClick(_ id: UUID, state: State) -> State {
        if state.ids.contains(id) { return state }
        return State(ids: [id], anchor: id)
    }

    static func selectAll(_ ordered: [UUID]) -> State {
        State(ids: Set(ordered), anchor: ordered.first)
    }

    /// Axis-aligned rectangle from the marquee's start to its current corner.
    static func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
               width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// True when the two rectangles share any area or edge — a session the
    /// marquee touches.
    static func touches(_ a: CGRect, _ b: CGRect) -> Bool {
        a.minX <= b.maxX && a.maxX >= b.minX && a.minY <= b.maxY && a.maxY >= b.minY
    }

    static func hitsSession(_ point: CGPoint, frames: [UUID: CGRect]) -> Bool {
        frames.values.contains { $0.contains(point) }
    }

    /// Every session whose drawn frame the marquee touches.
    static func ids(touching rect: CGRect, frames: [UUID: CGRect]) -> Set<UUID> {
        Set(frames.compactMap { id, frame in touches(rect, frame) ? id : nil })
    }

    /// Marquee replaces the selection, unless ⌘ or ⇧ was held when it
    /// started — then the touched sessions are added.
    static func marquee(_ hit: Set<UUID>, state: State, adding: Bool, ordered: [UUID]) -> State {
        let ids = adding ? state.ids.union(hit) : hit
        let anchor: UUID?
        if adding {
            anchor = state.anchor ?? ordered.first { ids.contains($0) }
        } else {
            anchor = ordered.first { ids.contains($0) }
        }
        return State(ids: ids, anchor: ids.isEmpty ? nil : anchor)
    }

    private static func range(from anchor: UUID?, to id: UUID, in ordered: [UUID]) -> Set<UUID>? {
        guard let anchor,
              let a = ordered.firstIndex(of: anchor),
              let b = ordered.firstIndex(of: id) else { return nil }
        return Set(ordered[min(a, b)...max(a, b)])
    }
}

/// Skip is the action that marks a session as not happening
/// (`SessionLifecycle.skip`). Delete removes the record. A mixed selection
/// applies the action to those that can take it and names the rest.
enum CalendarBulkSessionActions {

    struct Partition: Equatable {
        var apply: [UUID]
        var leftOut: [UUID]
    }

    /// Skip is allowed from scheduled, in progress, and completed.
    /// Already skipped or cancelled sessions are left out.
    static func canSkip(_ session: SessionEvent) -> Bool {
        SessionLifecycle.isAllowed(.skip(.other), from: session.status)
    }

    /// Every stored session can be deleted; the existing delete path refunds.
    static func canDelete(_ session: SessionEvent) -> Bool { true }

    static func partitionSkip(_ sessions: [SessionEvent]) -> Partition {
        var apply: [UUID] = []
        var leftOut: [UUID] = []
        for session in sessions {
            if canSkip(session) { apply.append(session.id) } else { leftOut.append(session.id) }
        }
        return Partition(apply: apply, leftOut: leftOut)
    }

    static func partitionDelete(_ sessions: [SessionEvent]) -> Partition {
        Partition(apply: sessions.map(\.id), leftOut: [])
    }

    /// Sessions the selection named that are no longer in the store.
    static func missing(selected: Set<UUID>, found: [SessionEvent]) -> [UUID] {
        let have = Set(found.map(\.id))
        return selected.filter { !have.contains($0) }.sorted { $0.uuidString < $1.uuidString }
    }
}
