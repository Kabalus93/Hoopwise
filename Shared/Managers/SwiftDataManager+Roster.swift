import Foundation

// MARK: - Roster writers: session level and class level (4 Dec 2026)
//
// The rules are in Services/RosterImpact.swift. Every mark goes through
// setStudentAttendanceStates (the one redemption authority), every enrolment
// through addStudentEnrollment / removeStudentEnrollment. No game is touched.
extension SwiftDataManager {

    /// SESSION LEVEL — puts athletes on ONE session's roster. The class and its
    /// other sessions are untouched. The stored roster starts from who is
    /// expected now (an empty roster means "the class's enrolment"), so adding
    /// one person never leaves only them expected. Marked present only when
    /// the session has started (`RosterImpact.hasStarted`).
    func addStudentsToSessionOnly(sessionId: UUID, studentIds: [UUID], now: Date = Date()) {
        guard !studentIds.isEmpty, let session = sessionEvents.first(where: { $0.id == sessionId }) else { return }
        var roster = AttendanceMath.expectedIds(of: session, programs: programs)
        for id in studentIds where !roster.contains(id) { roster.append(id) }
        setStoredRoster(sessionId: sessionId, roster)
        guard RosterImpact.hasStarted(session, now: now), !SessionLifecycle.didNotHappen(session) else { return }
        setStudentAttendanceStates(sessionId: sessionId,
                                   states: Dictionary(studentIds.map { ($0, .present) }, uniquingKeysWith: { a, _ in a }))
    }

    /// SESSION LEVEL — the session's roster becomes `roster` (Manage Students).
    /// Anyone taken off has their mark here cleared; their games stay.
    func setSessionRoster(sessionId: UUID, to roster: [UUID]) {
        guard let session = sessionEvents.first(where: { $0.id == sessionId }) else { return }
        let before = AttendanceMath.expectedIds(of: session, programs: programs)
        let removed = before.filter { !roster.contains($0) }
        setStoredRoster(sessionId: sessionId, roster)
        clearMarks(of: removed, on: sessionId)
    }

    /// SESSION LEVEL — takes athletes off one session; their mark there is
    /// cleared, their games stay.
    func removeStudentsFromSessionOnly(sessionId: UUID, studentIds: [UUID]) {
        guard let session = sessionEvents.first(where: { $0.id == sessionId }) else { return }
        let gone = Set(studentIds)
        setSessionRoster(sessionId: sessionId,
                         to: AttendanceMath.expectedIds(of: session, programs: programs).filter { !gone.contains($0) })
    }

    /// CLASS LEVEL — the class's roster becomes `ids` through the enrolment
    /// writers (so each athlete's own class pointer stays in step); its
    /// upcoming sessions follow (ProgramSessionSync), and a removed athlete's
    /// marks on those upcoming sessions are cleared. Sessions already held or
    /// under way, their marks and every game are untouched.
    func setClassRoster(programId: UUID, to ids: [UUID], now: Date = Date()) {
        guard let program = programs.first(where: { $0.id == programId }) else { return }
        let before = Set(program.enrolledStudentIds)
        let after = Set(ids)
        let removed = program.enrolledStudentIds.filter { !after.contains($0) }
        for id in removed { removeStudentEnrollment(studentId: id, programId: programId) }
        for id in ids where !before.contains(id) { addStudentEnrollment(studentId: id, programId: programId) }
        guard !removed.isEmpty else { return }
        for session in ProgramSessionSync.upcoming(of: programId, in: sessionEvents, now: now) {
            clearMarks(of: removed, on: session.id)
        }
    }

    /// CLASS LEVEL from a session — the athletes join the class (every upcoming
    /// session) AND this session, marked present here when it has started.
    func addStudentsToClassAndSession(sessionId: UUID, programId: UUID, studentIds: [UUID], now: Date = Date()) {
        guard !studentIds.isEmpty else { return }
        for id in studentIds where !(programs.first { $0.id == programId }?.enrolledStudentIds.contains(id) ?? false) {
            addStudentEnrollment(studentId: id, programId: programId)
        }
        addToUpcomingRosters(studentIds: studentIds, programId: programId, current: sessionId)
        addStudentsToSessionOnly(sessionId: sessionId, studentIds: studentIds, now: now)
    }

    // MARK: Helpers

    /// The session's stored roster, written alone (field-level, a revision
    /// first). The roster is not a live field, so a whole-session save from a
    /// page's copy would put an old one back — callers re-read the session.
    private func setStoredRoster(sessionId: UUID, _ roster: [UUID]) {
        guard let session = sessionEvents.first(where: { $0.id == sessionId }), session.attendeeIds != roster else { return }
        var copy = session
        copy.attendeeIds = roster
        copy.updatedAt = Date()
        updateSessionEvent(copy, keepLiveFields: true)
    }

    /// Clears `ids`' marks on one session and RETURNS what it charged them.
    /// Clearing a mark alone never refunds (unmarked ≠ a correction); taking
    /// someone OFF a session does — like deleting a session, the charge would
    /// otherwise outlive the record that explained it. The screens say so
    /// before the coach confirms.
    private func clearMarks(of ids: [UUID], on sessionId: UUID) {
        guard let session = sessionEvents.first(where: { $0.id == sessionId }) else { return }
        let marked = ids.filter { RosterImpact.hasMark($0, in: session) }
        if !marked.isEmpty {
            setStudentAttendanceStates(sessionId: sessionId,
                                       states: Dictionary(marked.map { ($0, .unmarked) }, uniquingKeysWith: { a, _ in a }))
        }
        for id in ids where contracts.contains(where: { $0.studentId == id && $0.bundleSessionIds.contains(sessionId) }) {
            refundSessionToBundle(sessionId: sessionId, studentId: id)
        }
    }
}
