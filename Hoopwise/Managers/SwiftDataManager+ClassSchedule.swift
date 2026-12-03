import Foundation

// MARK: - A class's calendar: its writers (4 Dec 2026)
extension SwiftDataManager {

    /// More sessions on the class's weekdays after its last one: `weeks` more
    /// weeks, or `count` more sessions. Created through SessionCreation (one
    /// series), never on a day the class already has a session. A class that
    /// follows the Guide then has its phases matched and the new sessions
    /// filled. Returns how many were added.
    @discardableResult
    func extendSchedule(programId: UUID, weeks: Int? = nil, sessions count: Int? = nil, now: Date = Date()) -> Int {
        guard var program = programs.first(where: { $0.id == programId }), !program.recurringDays.isEmpty else { return 0 }
        let cal = Calendar.current
        let mine = sessionEvents.filter { $0.programId == programId }
        let taken = Set(mine.map { cal.startOfDay(for: $0.startTime) })
        let today = cal.startOfDay(for: now)
        let afterLast = mine.map(\.startTime).max()
            .flatMap { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) }
        let time = program.defaultSessionTime.map { cal.dateComponents([.hour, .minute], from: $0) }
        let starts = ClassSchedule.newStarts(weekdays: program.recurringDays,
                                             hour: time?.hour ?? 18, minute: time?.minute ?? 30,
                                             weeks: weeks, count: count,
                                             from: max(afterLast ?? today, today), taken: taken, now: now, calendar: cal)
        guard !starts.isEmpty else { return 0 }
        let seriesId = UUID()
        for start in starts {
            createSession(SessionCreation.Intent(
                group: .program(programId),
                start: start,
                durationMinutes: max(15, program.defaultSessionDurationMinutes),
                seriesId: seriesId,
                createdByCoachId: program.coachId ?? loggedInCoachId))
        }
        // A class with an end date now runs to its last session.
        if let end = program.endDate, let last = starts.last, end < last {
            if let fresh = programs.first(where: { $0.id == programId }) { program = fresh }
            program.endDate = cal.startOfDay(for: last)
            updateProgram(program)
        }
        if program.skillTargets?.guide != nil {
            alignGuidePhases(programId: programId, now: now)
            fillGuideSessions(programId: programId, now: now)
        }
        return starts.count
    }

    /// The class's phases numbered 1…n oldest first. The Guide's alignment
    /// kept the old phases' numbers and numbered its own after their COUNT, so
    /// a class read 1, 3, 5, 6, 6, 7, 7. Idempotent; writes only what differs.
    @discardableResult
    func normalizePhaseNumbers(programId: UUID) -> Int {
        let ordered = ClassSchedule.chronological(microCycles.filter { $0.programId == programId },
                                                  sessions: sessionEvents.filter { $0.programId == programId })
        var changed = 0
        for (i, phase) in ordered.enumerated() where phase.phaseNumber != i + 1 {
            var p = phase
            p.phaseNumber = i + 1
            updateMicroCycle(p)
            changed += 1
        }
        return changed
    }

    /// How many more sessions the class's pathway needs on the calendar to
    /// reach its end (20 held a phase), 0 when it has them or follows none.
    func guideSessionsNeeded(programId: UUID, now: Date = Date()) -> Int {
        guard let guide = programs.first(where: { $0.id == programId })?.skillTargets?.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) else { return 0 }
        let total = Guide.shared.ages.sessionsPerPhase
        let held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: programId,
                                             pathway: guide.pathwayKey, phase: guide.phase, now: now)
        let upcoming = sessionEvents.filter { $0.programId == programId && GuidePhaseAlignment.isUpcoming($0, now: now) }.count
        let phasesLeft = max(0, pathway.phases.count - guide.phase + 1)
        return max(0, phasesLeft * total - min(held, total) - upcoming)
    }
}
