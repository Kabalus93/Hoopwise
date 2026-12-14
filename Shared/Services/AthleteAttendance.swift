import Foundation

/// AN ATHLETE'S ATTENDANCE, READ FROM THE SESSIONS (12 Dec 2026, Luther: Qí
/// Dōng Dōng was present on 4 November, the Quick Peep said 11 attended, the
/// Attendance History page listed 3 in eleven months).
///
/// That page read `bundleSessionIds` of the athlete's newest contract — the
/// sessions CHARGED to it. A group enrolment with no balance is never charged,
/// so the list held only what a launch-time rewrite (deleted October 2026)
/// had last put there. The marks on the sessions are the record; this reads
/// them, the same way the Quick Peep and AttendanceMath do.
///
/// Pure. One entry per session that has STARTED and HAPPENED (skipped and
/// cancelled sessions are not attendance) where the athlete has a mark, or
/// was expected and has none:
///   • present / excused / absent — the recorded mark;
///   • absent (inferred) — unmarked once roll call started (AttendanceInference);
///   • not marked — expected, roll call not taken for them. Only from the
///     athlete's first mark on (or `since`), so classes held before they
///     joined do not show up as gaps.
enum AthleteAttendance {

    struct Entry: Identifiable, Equatable {
        let session: SessionEvent
        /// What the coach sees (an unmarked athlete reads absent once roll
        /// call started) — the control's position.
        let mark: AttendanceMark
        /// What is stored.
        let recorded: AttendanceMark
        var id: UUID { session.id }
        var isInferred: Bool { recorded == .unmarked && mark == .absent }
        var needsMark: Bool { mark == .unmarked }

        static func == (a: Entry, b: Entry) -> Bool {
            a.session.id == b.session.id && a.mark == b.mark && a.recorded == b.recorded
        }
    }

    struct Totals: Equatable {
        var present = 0, excused = 0, absent = 0, notMarked = 0
        /// Present over every recorded mark (AttendanceMath's rule: unmarked
        /// and inferred absences are not in it). Nil with nothing recorded.
        var rate: Int?
    }

    /// Newest first.
    static func entries(for studentId: UUID,
                        sessions: [SessionEvent],
                        programs: [Program],
                        since: Date? = nil,
                        include: (SessionEvent) -> Bool = { _ in true },
                        now: Date = Date()) -> [Entry] {
        let happened = sessions.filter {
            $0.startTime <= now && !SessionLifecycle.didNotHappen($0) && include($0)
        }
        let firstMark = happened
            .filter { $0.attendanceMark(for: studentId) != .unmarked }
            .map(\.startTime).min()
        let from: Date? = [firstMark, since].compactMap { $0 }.min()

        var result: [Entry] = []
        for session in happened {
            let recorded = session.attendanceMark(for: studentId)
            if recorded == .unmarked {
                guard session.endTime <= now,
                      let from, session.startTime >= Calendar.current.startOfDay(for: from),
                      AttendanceMath.expectedIds(of: session, programs: programs).contains(studentId)
                else { continue }
            }
            result.append(Entry(session: session,
                                mark: session.effectiveAttendanceMark(for: studentId),
                                recorded: recorded))
        }
        return result.sorted { $0.session.startTime > $1.session.startTime }
    }

    static func totals(_ entries: [Entry]) -> Totals {
        var t = Totals()
        for entry in entries {
            switch entry.mark {
            case .present:  t.present += 1
            case .excused:  t.excused += 1
            case .absent:   t.absent += 1
            case .unmarked: t.notMarked += 1
            }
        }
        let recorded = entries.filter { $0.recorded != .unmarked }
        let present = recorded.filter { $0.recorded == .present }.count
        t.rate = recorded.isEmpty ? nil : Int((Double(present) / Double(recorded.count) * 100).rounded())
        return t
    }
}
