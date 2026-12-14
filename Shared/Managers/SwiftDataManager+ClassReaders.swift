import Foundation

// Readers of a class page that both apps show the same way (lifted from the
// iPhone's views, 14 Dec 2026).

extension SwiftDataManager {
    struct PhaseBalance {
        /// The phase's sessions that happen, and those with a plan.
        let sessions: [SessionEvent]
        let planned: [SessionEvent]
        /// Minutes each skill gets across the planned sessions.
        let minutes: [DrillAttribute: Double]
        let target: [DrillAttribute: Double]?
    }

    /// PHASE BALANCE (lifted from PhaseCoverageCard): everything a phase's
    /// sessions' plans train, against the phase focus and the class's goals.
    /// One of the Guide's own phases is held against the coach's targets only.
    func phaseBalance(program: Program, phase: MicroCycle) -> PhaseBalance {
        let sessions = sessionEvents.filter { $0.microCycleId == phase.id && !SessionLifecycle.didNotHappen($0) }
        let planned = sessions.filter { $0.curriculum.totalDrillCount > 0 }
        var minutes: [DrillAttribute: Double] = [:]
        for session in planned {
            for (axis, v) in PlanCoverage.minutes(of: session.curriculum, drills: drills,
                                                  playProfile: { PlanCoverage.playProfile($0, teams: self.teams) }) {
                minutes[axis, default: 0] += v
            }
        }
        let guidePhase = program.skillTargets?.guide?.guidePhaseIds.values.contains(phase.id) ?? false
        let target = PlanCoverage.target(phaseFocus: guidePhase ? [] : phase.focus, skillTargets: program.skillTargets)
        return PhaseBalance(sessions: sessions, planned: planned, minutes: minutes, target: target)
    }

    /// GROUP FIT (lifted from GroupFitCard): who is older than the class's
    /// band, or at the top or bottom of its level. Group classes only.
    func groupFit(of program: Program) -> [GroupFit.Signal] {
        guard !SessionPrivacy.isPrivate(program) else { return [] }
        let members = program.enrolledStudentIds.compactMap { id in students.first { $0.id == id } }
        return GroupFit.signals(programAge: program.ageGroup,
                                members: members.map { ($0.id, $0.ageAtSchoolYearStart()) },
                                tiers: skillTiers.byProgram[program.id] ?? [:])
    }
}

// MARK: - Edit Class (lifted from EditProgramView, 14 Dec 2026)

extension SwiftDataManager {
    /// What moving a class's start or end means for its sessions.
    struct ClassDateChange: Identifiable {
        let id = UUID()
        /// Upcoming sessions now before the start or after the end.
        let outside: [SessionEvent]
        /// The end moved later and the class can add sessions up to it.
        let extendTo: Date?
    }

    func classDateChange(from old: Program, to new: Program, removingUpcoming: Bool) -> ClassDateChange? {
        guard !removingUpcoming, new.status != .archived else { return nil }
        let cal = Calendar.current
        func day(_ d: Date?) -> Date? { d.map { cal.startOfDay(for: $0) } }
        let startLater = day(new.startDate).map { n in day(old.startDate).map { n > $0 } ?? true } ?? false
        let endEarlier = day(new.endDate).map { n in day(old.endDate).map { n < $0 } ?? true } ?? false
        let outside = upcomingSessions(programId: new.id,
                                       outsideStart: startLater ? new.startDate : nil,
                                       end: endEarlier ? new.endDate : nil)
        var extendTo: Date?
        if let n = day(new.endDate), let o = day(old.endDate), n > o, !new.recurringDays.isEmpty,
           new.skillTargets?.guide != nil || !microCycles.contains(where: { $0.programId == new.id }) {
            let last = sessionEvents.filter { $0.programId == new.id }.map(\.startTime).max()
            if last.map({ cal.startOfDay(for: $0) < n }) ?? true, n >= cal.startOfDay(for: Date()) { extendTo = n }
        }
        guard !outside.isEmpty || extendTo != nil else { return nil }
        return ClassDateChange(outside: outside, extendTo: extendTo)
    }

    /// Before a class is saved: archiving with sessions ahead may remove
    /// them; an archived class's "plan the next cycle" reminder goes.
    func prepareClassSave(programId: UUID, removingUpcoming: Bool, archiving: Bool) {
        if removingUpcoming {
            for session in upcomingScheduledSessions(programId: programId) { deleteSessionEvent(session) }
        }
        if archiving { CyclePlanner.cancelReminder(programId: programId) }
    }

    /// Weekdays added get their upcoming sessions; weekdays removed lose their
    /// future sessions, whose plans flow to the sessions that remain. A class
    /// on the Guide is re-matched and filled.
    func applyWeekdayChange(programId: UUID, added: [Weekday], removed: [Weekday]) {
        let mine = { self.sessionEvents.filter { $0.programId == programId }.map(\.id) }
        let before = Set(mine())
        if !added.isEmpty { backfillSessions(forProgramId: programId, addedDays: Set(added)) }
        if !removed.isEmpty {
            // The sessions just made take plans but are not part of the plan
            // sequence ("Do both" handed every other plan to nobody).
            cancelFutureSessions(forProgramId: programId, removedDays: Set(removed), fresh: Set(mine()).subtracting(before))
        }
        guideFollowsScheduleChange(programId: programId)
    }

    func removeSessions(_ sessions: [SessionEvent]) {
        for s in sessions { deleteSessionEvent(s) }
    }
}

// MARK: - Phases (lifted from AddPhaseOnboardingView, 14 Dec 2026)

extension SwiftDataManager {
    /// A hand-added phase: the day after the class's LATEST phase ends, never
    /// before today (inclusive windows — three weeks are 21 days), numbered
    /// after the others; its sessions on the class's weekdays, none in the past.
    @discardableResult
    func addPhase(to programId: UUID, title: String, focus: [TrainingFocus], weeks: Int,
                  note: String?, objectives: [String], intensity: Int = 3, volume: Int = 3) -> MicroCycle {
        let cal = Calendar.current
        let existing = microCycles.filter { $0.programId == programId }
        let today = cal.startOfDay(for: Date())
        let afterLast = existing.compactMap(\.endDate).max()
            .flatMap { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) }
        let startDate = max(afterLast ?? today, today)
        let endDate = cal.date(byAdding: .day, value: weeks * 7 - 1, to: startDate) ?? startDate
        let phase = MicroCycle(
            programId: programId,
            phaseNumber: (existing.map(\.phaseNumber).max() ?? 0) + 1,
            title: title,
            focus: focus,
            durationWeeks: weeks,
            description: note,
            objectives: objectives,
            // No "suggested drills" (the Parent Guide printed a category's
            // first four as the phase's examples).
            suggestedDrillIds: [],
            startDate: startDate,
            endDate: endDate,
            intensity: intensity,
            volume: volume
        )
        addMicroCycle(phase)
        _ = materializeSessions(for: phase, includePast: false)
        _ = normalizePhaseNumbers(programId: programId)
        return phase
    }
}
