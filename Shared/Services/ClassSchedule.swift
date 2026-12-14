import Foundation

// MARK: - A class's calendar (4 Dec 2026, the class-page audit)
//
// What is next, how far the class is scheduled, and the dates more weeks would
// add. Until this a class created without an end date got twelve weeks of
// sessions and nothing ever said they were running out; a class following the
// Guide needs 80 held sessions and could only be told "the phase needs N more
// sessions on the calendar" with no way to add them. Pure — the writer is
// SwiftDataManager.extendSchedule.
enum ClassSchedule {

    struct Summary {
        /// The session on now, else the next one to start.
        var next: SessionEvent?
        /// Sessions that can still be held (on now or scheduled, not skipped).
        var upcoming = 0
        /// When the last of them starts.
        var last: Date?
    }

    static func isAhead(_ s: SessionEvent, now: Date) -> Bool {
        (s.status == .scheduled || s.status == .inProgress) && !SessionLifecycle.didNotHappen(s) && s.endTime > now
    }

    static func summary(programId: UUID, sessions: [SessionEvent], now: Date = Date()) -> Summary {
        let ahead = sessions.filter { $0.programId == programId && isAhead($0, now: now) }
            .sorted { $0.startTime < $1.startTime }
        return Summary(next: ahead.first, upcoming: ahead.count, last: ahead.last?.startTime)
    }

    /// The start times `weeks` more weeks (or `count` more sessions) would add:
    /// the class's weekdays at its time of day, from `from` on, never on a day
    /// that already has a session of the class (`taken`, starts of day), never
    /// in the past.
    static func newStarts(weekdays: [Weekday], hour: Int, minute: Int, weeks: Int? = nil, count: Int? = nil,
                          from: Date, taken: Set<Date>, now: Date = Date(),
                          calendar cal: Calendar = .current) -> [Date] {
        let wanted = Set(weekdays.map(\.rawValue))
        guard !wanted.isEmpty, weeks != nil || count != nil else { return [] }
        var out: [Date] = []
        var day = cal.startOfDay(for: from)
        let lastDay = weeks.flatMap { cal.date(byAdding: .day, value: max($0, 1) * 7 - 1, to: day) }
        // A year and a half is the most one call lays out.
        for _ in 0..<550 {
            if let lastDay, day > lastDay { break }
            if let count, out.count >= count { break }
            if wanted.contains(cal.component(.weekday, from: day)), !taken.contains(day),
               let start = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day), start > now {
                out.append(start)
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }

    /// Phases oldest first: by start date, a dateless phase by its earliest
    /// session, phases with neither last in their stored order.
    static func chronological(_ phases: [MicroCycle], sessions: [SessionEvent]) -> [MicroCycle] {
        var firstSession: [UUID: Date] = [:]
        for s in sessions {
            guard let id = s.microCycleId else { continue }
            firstSession[id] = min(firstSession[id] ?? s.startTime, s.startTime)
        }
        func key(_ p: MicroCycle) -> Date { p.startDate ?? firstSession[p.id] ?? .distantFuture }
        return phases.sorted { a, b in
            let (ka, kb) = (key(a), key(b))
            if ka != kb { return ka < kb }
            if a.phaseNumber != b.phaseNumber { return a.phaseNumber < b.phaseNumber }
            return a.id.uuidString < b.id.uuidString
        }
    }
}
