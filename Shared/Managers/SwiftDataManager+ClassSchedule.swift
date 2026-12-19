import Foundation

// MARK: - A class's calendar: its writers (4 Dec 2026)
extension SwiftDataManager {

    /// More sessions on the class's weekdays after its last one: `weeks` more
    /// weeks, or `count` more sessions. Created through SessionCreation (one
    /// series), never on a day the class already has a session. A class that
    /// follows the Guide then has its phases matched and the new sessions
    /// filled. Returns how many were added.
    @discardableResult
    func extendSchedule(programId: UUID, weeks: Int? = nil, sessions count: Int? = nil, until: Date? = nil, now: Date = Date()) -> Int {
        guard var program = programs.first(where: { $0.id == programId }), !program.recurringDays.isEmpty else { return 0 }
        let cal = Calendar.current
        let mine = sessionEvents.filter { $0.programId == programId }
        let taken = Set(mine.map { cal.startOfDay(for: $0.startTime) })
        let today = cal.startOfDay(for: now)
        let afterLast = mine.map(\.startTime).max()
            .flatMap { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) }
        let time = program.defaultSessionTime.map { cal.dateComponents([.hour, .minute], from: $0) }
        let from = max(afterLast ?? today, today)
        // Up to a date (Edit Class moved the end later): whole weeks to it,
        // then nothing past that day.
        var spanWeeks = weeks
        if let until, weeks == nil, count == nil {
            let days = cal.dateComponents([.day], from: from, to: cal.startOfDay(for: until)).day ?? -1
            guard days >= 0 else { return 0 }
            spanWeeks = days / 7 + 1
        }
        var starts = ClassSchedule.newStarts(weekdays: program.recurringDays,
                                             hour: time?.hour ?? 18, minute: time?.minute ?? 30,
                                             weeks: spanWeeks, count: count,
                                             from: from, taken: taken, now: now, calendar: cal)
        if let until { starts = starts.filter { cal.startOfDay(for: $0) <= cal.startOfDay(for: until) } }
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

    /// New weekdays for a class with no phases: one session on each added day
    /// from today to the class's last scheduled session (twelve weeks when it
    /// has none ahead), at its time and length. Nothing in the past, never a
    /// day twice.
    @discardableResult
    func addDaySessions(programId: UUID, days: Set<Weekday>, now: Date = Date()) -> Int {
        guard !days.isEmpty, let program = programs.first(where: { $0.id == programId }) else { return 0 }
        let cal = Calendar.current
        let mine = sessionEvents.filter { $0.programId == programId }
        let today = cal.startOfDay(for: now)
        let lastAhead = mine.filter { ClassSchedule.isAhead($0, now: now) }.map(\.startTime).max()
        let until = lastAhead ?? cal.date(byAdding: .weekOfYear, value: 12, to: today) ?? today
        let weeks = max(1, Int(((cal.dateComponents([.day], from: today, to: cal.startOfDay(for: until)).day ?? 0) + 7) / 7))
        let time = program.defaultSessionTime.map { cal.dateComponents([.hour, .minute], from: $0) }
        let starts = ClassSchedule.newStarts(weekdays: Array(days), hour: time?.hour ?? 18, minute: time?.minute ?? 30,
                                             weeks: weeks, from: today,
                                             taken: Set(mine.map { cal.startOfDay(for: $0.startTime) }), now: now, calendar: cal)
            .filter { cal.startOfDay(for: $0) <= cal.startOfDay(for: until) }
        let seriesId = UUID()
        for start in starts {
            createSession(SessionCreation.Intent(
                group: .program(programId), start: start,
                durationMinutes: max(15, program.defaultSessionDurationMinutes),
                seriesId: seriesId, createdByCoachId: program.coachId ?? loggedInCoachId))
        }
        return starts.count
    }

    /// After the class's weekdays changed (sessions added, removed or moved):
    /// a class on the Guide has its phases matched and its sessions filled
    /// again, so new sessions are not left empty inside phases of 21.
    func guideFollowsScheduleChange(programId: UUID) {
        guard programs.first(where: { $0.id == programId })?.skillTargets?.guide != nil else { return }
        alignGuidePhases(programId: programId)
        fillGuideSessions(programId: programId)
    }

    /// Upcoming sessions (scheduled, not started) of the class that fall
    /// outside `start…end` (calendar days, inclusive) — what Edit Class asks
    /// about when its dates move in.
    func upcomingSessions(programId: UUID, outsideStart start: Date?, end: Date?, now: Date = Date()) -> [SessionEvent] {
        let cal = Calendar.current
        return upcomingScheduledSessions(programId: programId, now: now).filter { s in
            let day = cal.startOfDay(for: s.startTime)
            if let start, day < cal.startOfDay(for: start) { return true }
            if let end, day > cal.startOfDay(for: end) { return true }
            return false
        }
    }

    /// Scheduled sessions of the class that have not started: what archiving
    /// asks about.
    func upcomingScheduledSessions(programId: UUID, now: Date = Date()) -> [SessionEvent] {
        sessionEvents.filter { $0.programId == programId && $0.status == .scheduled && $0.startTime > now }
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

// MARK: - Ending a class (19 Dec 2026, Luther: "some classes eventually end …
// just end it and it is archived in classes and they no longer appear in the
// calendar moving forward")

extension SwiftDataManager {
    /// What ending a class does, said before it is done.
    struct ClassEnding {
        /// Sessions that have not started yet: removed from the calendar.
        let ahead: Int
        /// Sessions that started or happened: kept, with their attendance,
        /// games, notes and charges.
        let held: Int
    }

    /// The class's sessions still to come — scheduled, or skipped / cancelled
    /// ahead of time. A session under way or done is never one of them.
    func sessionsAheadForEnding(programId: UUID, now: Date = Date()) -> [SessionEvent] {
        sessionEvents.filter {
            $0.programId == programId && $0.startTime > now
                && ($0.status == .scheduled || SessionLifecycle.didNotHappen($0))
        }
    }

    func classEnding(programId: UUID, now: Date = Date()) -> ClassEnding {
        let ahead = sessionsAheadForEnding(programId: programId, now: now)
        let aheadIds = Set(ahead.map(\.id))
        let held = sessionEvents.filter { $0.programId == programId && !aheadIds.contains($0.id) }.count
        return ClassEnding(ahead: ahead.count, held: held)
    }

    /// END THE CLASS in one step: its sessions still to come leave the
    /// calendar (deleteSessionEvent — anything one consumed is returned), the
    /// class is ARCHIVED (out of the class list, the pickers, attention and
    /// Spotlight; in Archived Classes, where Restore brings it back) and its
    /// end date becomes today when it was later or open. Everything that
    /// happened stays: sessions, attendance, games, enrolment, contracts.
    /// Returns how many sessions were removed.
    @discardableResult
    func endClass(programId: UUID, now: Date = Date()) -> Int {
        guard var program = programs.first(where: { $0.id == programId }) else { return 0 }
        let ahead = sessionsAheadForEnding(programId: programId, now: now)
        for session in ahead { deleteSessionEvent(session) }
        program.status = .archived
        if program.endDate.map({ $0 > now }) ?? true { program.endDate = now }
        program.updatedAt = now
        updateProgram(program)
        CyclePlanner.cancelReminder(programId: programId)
        return ahead.count
    }
}
