import SwiftUI

/// Roll-call marks as the iPhone takes them (LEDGER SPG-026): shown at once,
/// held, and written in ONE call — setStudentAttendanceStates, which charges
/// through the one redemption authority — 0.6 s after the last mark, when the
/// page goes, or when the app leaves the front. Every change is one undo step.
@MainActor @Observable
final class SessionMarks {
    private(set) var pending: [UUID: AttendanceMark] = [:]
    @ObservationIgnored private var sessionId: UUID?
    @ObservationIgnored private weak var data: DataManager?
    @ObservationIgnored private var task: Task<Void, Never>?

    func bind(sessionId: UUID, data: DataManager) {
        if self.sessionId != sessionId { flush() }
        self.sessionId = sessionId
        self.data = data
    }

    /// The session as the coach sees it: stored marks with pending ones over.
    func applied(to session: SessionEvent) -> SessionEvent {
        guard !pending.isEmpty else { return session }
        var copy = session
        for (id, mark) in pending {
            copy.actualAttendeeIds.removeAll { $0 == id }
            copy.excusedAbsences.removeAll { $0 == id }
            copy.unexcusedAbsences.removeAll { $0 == id }
            switch mark {
            case .present: copy.actualAttendeeIds.append(id)
            case .excused: copy.excusedAbsences.append(id)
            case .absent: copy.unexcusedAbsences.append(id)
            case .unmarked: break
            }
        }
        return copy
    }

    /// Sets marks (as shown on `shown`), registering the way back as one undo.
    func set(_ new: [UUID: AttendanceMark], on shown: SessionEvent, undo: UndoManager?, actionName: String) {
        guard !new.isEmpty else { return }
        let before = Dictionary(uniqueKeysWithValues: new.keys.map { ($0, shown.attendanceMark(for: $0)) })
        guard before != new else { return }
        pending.merge(new) { _, b in b }
        schedule()
        undo?.registerUndo(withTarget: self) { marks in
            let current = marks.sessionId.flatMap { id in marks.data?.sessionEvents.first { $0.id == id } }
                .map { marks.applied(to: $0) } ?? shown
            marks.set(before, on: current, undo: undo, actionName: actionName)
        }
        undo?.setActionName(actionName)
    }

    /// Drops pending marks for athletes leaving the session — written after
    /// the removal they would mark (and charge) them again.
    func discard(_ ids: Set<UUID>) {
        for id in ids { pending.removeValue(forKey: id) }
    }

    func flush() {
        task?.cancel(); task = nil
        guard !pending.isEmpty, let sessionId, let data else { return }
        let states = pending.mapValues(\.triState)
        pending = [:]
        data.setStudentAttendanceStates(sessionId: sessionId, states: states)
    }

    private func schedule() {
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }
}

/// What the key window's session allows — the toolbar's ⋯ menu and the menu
/// bar's Session menu read the same list.
struct SessionCommands {
    let sessionId: UUID
    var select: (SessionTab) -> Void
    var current: SessionTab
    var editDetails: () -> Void
    var versions: () -> Void
    var delete: () -> Void
    var markAllPresent: (() -> Void)? = nil
    var addAthletes: (() -> Void)? = nil
    var useClassRoster: (() -> Void)? = nil
    var complete: (() -> Void)? = nil
    var completeTitle = ""
    var skip: (() -> Void)? = nil
    var skipTitle = ""
    var reopen: (() -> Void)? = nil
    var reopenTitle = ""
}

extension FocusedValues {
    @Entry var sessionCommands: SessionCommands?
}

/// Menu bar ▸ Session (SPEC.md §5): shown always, enabled with a session in
/// the key window.
struct SessionMenu: Commands {
    @FocusedValue(\.sessionCommands) private var session
    @FocusedValue(\.planCommands) private var plan

    var body: some Commands {
        CommandMenu(tr("Session", "课程")) {
            ForEach(Array(SessionTab.available.enumerated()), id: \.element) { index, tab in
                Button(tab.title) { session?.select(tab) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
                    .disabled(session == nil)
            }
            Divider()
            Button(tr("Add Drills…", "添加训练…")) { plan?.addDrills?() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(plan?.addDrills == nil)
            Button(tr("Generate Plan…", "生成计划…")) { plan?.generate?() }
                .keyboardShortcut("g", modifiers: [.command, .option])
                .disabled(plan?.generate == nil)
            Button(tr("Show Plan Balance", "显示计划平衡")) { plan?.toggleBalance() }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(plan == nil)
            Divider()
            Button(tr("Edit Details…", "编辑详情…")) { session?.editDetails() }
                .keyboardShortcut("l")
                .disabled(session == nil)
            Button(tr("Add Athletes…", "添加学员…")) { session?.addAthletes?() }
                .disabled(session?.addAthletes == nil)
            Button(tr("Use the Class Roster…", "恢复为本班名单…")) { session?.useClassRoster?() }
                .disabled(session?.useClassRoster == nil)
            Button(tr("Mark All Present…", "全部到场…")) { session?.markAllPresent?() }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(session?.markAllPresent == nil)
            Divider()
            Button(session?.complete == nil ? tr("Complete Session", "结束课程") : session!.completeTitle) { session?.complete?() }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
                .disabled(session?.complete == nil)
            Button(session?.skip == nil ? tr("Skip Session…", "跳过课程…") : session!.skipTitle) { session?.skip?() }
                .disabled(session?.skip == nil)
            Button(session?.reopen == nil ? tr("Mark Scheduled", "标记为未开始") : session!.reopenTitle) { session?.reopen?() }
                .disabled(session?.reopen == nil)
            Divider()
            Button(tr("Restore Earlier Version…", "恢复早前版本…")) { session?.versions() }
                .disabled(session == nil)
            Divider()
            Button(tr("Delete Session…", "删除课程…")) { session?.delete() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(session == nil)
        }
    }
}
