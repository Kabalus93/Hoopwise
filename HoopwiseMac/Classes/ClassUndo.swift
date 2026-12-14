import Foundation

/// A class's records as they stood before a bulk change (a cycle planned,
/// phases reordered, a recurring drill or a series laid over a phase, targets
/// or level saved), so Edit ▸ Undo can put them back in one step. Undo
/// deletes the sessions and phases the change created (nothing was held in
/// them yet), writes back the sessions and phases it changed — dates, phase
/// link and plan; a session's games, marks and photo are never touched
/// (keepLiveFields) — and the class's targets and level.
struct ClassSnapshot {
    let programId: UUID
    let program: Program?
    let phases: [UUID: MicroCycle]
    let sessions: [UUID: SessionEvent]

    @MainActor
    init(_ data: DataManager, programId: UUID) {
        self.programId = programId
        program = data.programs.first { $0.id == programId }
        phases = Dictionary(data.microCycles.filter { $0.programId == programId }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Sessions of the class, and any session a phase of it holds.
        let phaseIds = Set(phases.keys)
        let mine = data.sessionEvents.filter { $0.programId == programId || $0.microCycleId.map(phaseIds.contains) == true }
        sessions = Dictionary(mine.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// True when undoing this deletes something (sessions or phases created
    /// since), which a redo could not bring back with the same records.
    @MainActor
    func createdSince(_ data: DataManager) -> Bool {
        let now = ClassSnapshot(data, programId: programId)
        return now.sessions.keys.contains { sessions[$0] == nil } || now.phases.keys.contains { phases[$0] == nil }
    }

    @MainActor
    func restore(_ data: DataManager) {
        let now = ClassSnapshot(data, programId: programId)
        // Created since: gone again (their phases first lose them).
        for session in now.sessions.values where sessions[session.id] == nil {
            data.deleteSessionEvent(session)
        }
        for phase in now.phases.values where phases[phase.id] == nil {
            data.deleteMicroCycle(phase)
        }
        // Changed since: as they were.
        for (id, old) in sessions {
            guard let current = data.sessionEvents.first(where: { $0.id == id }) else { continue }
            if current.startTime != old.startTime || current.endTime != old.endTime || current.date != old.date
                || current.microCycleId != old.microCycleId || current.curriculum != old.curriculum {
                var back = current
                back.date = old.date
                back.startTime = old.startTime
                back.endTime = old.endTime
                back.microCycleId = old.microCycleId
                back.curriculum = old.curriculum
                data.updateSessionEvent(back, keepLiveFields: true)
            }
        }
        for (id, old) in phases {
            guard let current = data.microCycles.first(where: { $0.id == id }) else { continue }
            if current.startDate != old.startDate || current.endDate != old.endDate || current.phaseNumber != old.phaseNumber
                || current.durationWeeks != old.durationWeeks {
                var back = current
                back.startDate = old.startDate
                back.endDate = old.endDate
                back.phaseNumber = old.phaseNumber
                back.durationWeeks = old.durationWeeks
                data.updateMicroCycle(back)
            }
        }
        if let old = program, var current = data.programs.first(where: { $0.id == programId }),
           current.skillTargets != old.skillTargets {
            current.skillTargets = old.skillTargets
            current.updatedAt = Date()
            data.updateProgram(current)
        }
    }

    /// Registers the change made since this snapshot as one undo step named
    /// `name`. A change that only rewrote records can be redone; one that
    /// created records is undone only (a redo would need them back by id).
    @MainActor
    func registerUndo(_ undoManager: UndoManager?, data: DataManager, name: String) {
        guard let undoManager else { return }
        let redoable = !createdSince(data)
        undoManager.registerUndo(withTarget: data) { dm in
            let after = ClassSnapshot(dm, programId: programId)
            restore(dm)
            if redoable { after.registerUndo(undoManager, data: dm, name: name) }
        }
        undoManager.setActionName(name)
    }
}
