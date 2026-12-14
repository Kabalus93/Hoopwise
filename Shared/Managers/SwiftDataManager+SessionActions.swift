import Foundation

// A session's status changes as both apps offer them (14 Dec 2026, the native
// Mac rebuild; the same steps the iPhone page and the connector take). Each
// works on the STORED session, goes through SessionLifecycle and is written
// with keepLiveFields, so games, marks and the photo are never touched.
// Platform effects (Live Activity, haptics) stay with each app.
extension SwiftDataManager {
    /// Completes the session. One that never started (the app was not open
    /// during its window) is started first: .complete is legal only from in
    /// progress.
    @discardableResult
    func completeSession(id: UUID) -> Bool {
        guard var copy = sessionEvents.first(where: { $0.id == id }) else { return false }
        if copy.status == .scheduled { SessionLifecycle.apply(.start, to: &copy) }
        guard SessionLifecycle.apply(.complete, to: &copy) else { return false }
        updateSessionEvent(copy, keepLiveFields: true)
        return true
    }

    /// "Didn't happen": refunds what it consumed; the plan moves on.
    @discardableResult
    func skipSession(id: UUID, reason: SkipReason) -> Bool {
        guard var copy = sessionEvents.first(where: { $0.id == id }),
              SessionLifecycle.apply(.skip(reason), to: &copy) else { return false }
        updateSessionEvent(copy, keepLiveFields: true)
        return true
    }

    /// Back to scheduled (attendance kept; plans pulled back).
    @discardableResult
    func reopenSession(id: UUID) -> Bool {
        guard var copy = sessionEvents.first(where: { $0.id == id }),
              SessionLifecycle.apply(.resetToScheduled, to: &copy) else { return false }
        updateSessionEvent(copy, keepLiveFields: true)
        return true
    }

    /// A completed session already past its auto-close time: reopening it
    /// would only be closed again by itself, so it is not offered.
    nonisolated static func reopenWouldBeUndone(_ session: SessionEvent, now: Date = Date()) -> Bool {
        session.status == .completed
            && session.endTime.addingTimeInterval(TimeInterval(AttentionRules.autoCloseGraceHours * 3600)) < now
    }
}

/// Who a session's page lists, and what "All present" marks — one answer for
/// both apps (lifted from the iPhone session page).
enum SessionRoster {
    /// Everyone expected plus everyone marked, so a marked athlete never
    /// vanishes from the list.
    static func ids(of session: SessionEvent, programs: [Program]) -> Set<UUID> {
        var ids = Set(AttendanceMath.expectedIds(of: session, programs: programs))
        ids.formUnion(session.actualAttendeeIds)
        ids.formUnion(session.excusedAbsences)
        ids.formUnion(session.unexcusedAbsences)
        return ids
    }

    /// Whether roll call has started (anyone marked).
    static func rollCallStarted(_ session: SessionEvent) -> Bool {
        !session.actualAttendeeIds.isEmpty || !session.excusedAbsences.isEmpty || !session.unexcusedAbsences.isEmpty
    }

    /// Player of the session: those present once roll call started, else
    /// everyone listed.
    static func playerChoices(_ listed: [Student], session: SessionEvent) -> [Student] {
        guard rollCallStarted(session) else { return listed }
        let present = Set(session.actualAttendeeIds)
        return listed.filter { present.contains($0.id) }
    }

    /// "All present" marks everyone listed who is not present or excused
    /// (unmarked, or absent by inference); excused keep their excuse.
    static func toMarkPresent(_ listed: [Student], session: SessionEvent) -> [Student] {
        listed.filter {
            let mark = session.effectiveAttendanceMark(for: $0.id)
            return mark != .present && mark != .excused
        }
    }
}

/// "Guide phase 3 · …" for one of the Guide's own phases (its number IN THE
/// GUIDE), else "Phase 6 · …" (lifted from the iPhone session header).
enum SessionPhaseLine {
    static func text(_ phase: MicroCycle, program: Program?, chinese zh: Bool, separator: String = " · ") -> String {
        if let n = program?.skillTargets?.guide?.guidePhaseIds.first(where: { $0.value == phase.id })?.key {
            return (zh ? "指南第 \(n) 阶段" : "Guide phase \(n)") + separator + phase.title
        }
        return (zh ? "阶段 \(phase.phaseNumber)" : "Phase \(phase.phaseNumber)") + separator + phase.title
    }
}

enum SessionTimes {
    /// `time`'s hour and minute on `day` — moving a session's day keeps its
    /// clock times (Edit Details on both apps).
    static func moved(_ time: Date, to day: Date, calendar cal: Calendar = .current) -> Date {
        let t = cal.dateComponents([.hour, .minute], from: time)
        return cal.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: day) ?? time
    }
}

extension SwiftDataManager {
    /// Organization coaches playing in a scrimmage, game prep, team practice
    /// or game (curriculum.coachIds): never charged, never expected, no mark.
    func setSessionCoaches(sessionId: UUID, _ change: (inout [UUID]) -> Void) {
        guard var stored = sessionEvents.first(where: { $0.id == sessionId }) else { return }
        var ids = stored.curriculum.coachIds
        change(&ids)
        guard ids != stored.curriculum.coachIds else { return }
        stored.curriculum.coachIds = ids
        updateSessionEvent(stored, keepLiveFields: true)
    }
}

extension SwiftDataManager {
    /// Add Session (both apps; lifted from the iPhone's flow): one session on
    /// each of `days` at `start`'s clock time, one series when there are
    /// several, never a second session of the class at a day and time it
    /// already has; a class on the Guide is matched and filled afterwards.
    @discardableResult
    func addSessions(programId: UUID?, type: SessionType, days: [Date], start: Date, minutes: Int,
                     title: String, location: String?, organization: UUID?,
                     calendar cal: Calendar = .current) -> [SessionCreationResult] {
        let clock = cal.dateComponents([.hour, .minute], from: start)
        let group: SessionCreation.Group = programId.map { .program($0) } ?? .unassigned
        let seriesId: UUID? = days.count > 1 ? UUID() : nil
        let taken: Set<Date> = Set(programId.map { id in
            sessionEvents.filter { $0.programId == id && !SessionLifecycle.didNotHappen($0) }.map(\.startTime)
        } ?? [])
        var made: [SessionCreationResult] = []
        for day in days {
            let when = cal.date(bySettingHour: clock.hour ?? 18, minute: clock.minute ?? 0, second: 0, of: day) ?? day
            if days.count > 1, taken.contains(when) { continue }
            made.append(createSession(SessionCreation.Intent(
                group: group, sessionType: type, start: when, durationMinutes: minutes,
                title: title, location: location, seriesId: seriesId,
                createdByCoachId: loggedInCoachId, organization: organization)))
        }
        if let programId { guideFollowsScheduleChange(programId: programId) }
        return made
    }
}

extension SwiftDataManager {
    /// A team practice on each of `days` (both apps; lifted from the iPhone's
    /// Add Session): it belongs to no class (never billed, no enrolment), its
    /// roster is the team's athletes, its coaches the team's coaches, and the
    /// curriculum names the team so the plan shows the team's focus. One
    /// series when there are several.
    @discardableResult
    func addTeamPractices(team: Team, days: [Date], start: Date, minutes: Int, location: String?,
                          chinese: Bool, calendar cal: Calendar = .current) -> [SessionCreationResult] {
        let clock = cal.dateComponents([.hour, .minute], from: start)
        let athletes = team.playerIds.filter { id in students.contains { $0.id == id } }
        let coaches = team.playerIds.filter { id in staffCoaches.contains { $0.id == id } }
        let seriesId: UUID? = days.count > 1 ? UUID() : nil
        var made: [SessionCreationResult] = []
        for day in days {
            let when = cal.date(bySettingHour: clock.hour ?? 18, minute: clock.minute ?? 0, second: 0, of: day) ?? day
            var curriculum = SessionCurriculum()
            curriculum.teamId = team.id
            curriculum.coachIds = coaches
            made.append(createSession(SessionCreation.Intent(
                group: .unassigned,
                sessionType: .teamPractice,
                start: when,
                durationMinutes: minutes,
                title: chinese ? "\(team.name) 训练" : "\(team.name) Practice",
                location: location,
                roster: athletes,
                curriculum: curriculum,
                seriesId: seriesId,
                createdByCoachId: loggedInCoachId)))
        }
        return made
    }
}
