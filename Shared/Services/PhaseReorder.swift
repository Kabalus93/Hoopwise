import Foundation

// MARK: - Reordering a class's phases (4 Dec 2026, the class-page audit)
//
// Manage Phases lets the coach drag phases into a new order. Until now that
// re-anchored EVERY phase from the class's start date and shifted every
// session inside each phase with it — sessions already HELD included, so a
// drag could move last month's attendance to another week. The rule now:
//   · a phase with a session already held stays exactly where it is, and the
//     held phases keep their own order, first;
//   · the phases with nothing held take the coach's order after them, chained
//     from the day after the last held phase ends;
//   · only UPCOMING sessions move, and by whole weeks, so a class stays on its
//     weekdays.
// Pure — the writer is SwiftDataManager.reorderPhases.
enum PhaseReorder {

    struct Plan {
        /// Phases whose number or dates change, as they should be stored.
        var phases: [MicroCycle] = []
        /// Upcoming session → how far its start moves.
        var shifts: [UUID: TimeInterval] = [:]
    }

    /// The phase has a session that was held (linked to it, or unlinked and
    /// inside its dates).
    static func hasHeld(_ phase: MicroCycle, sessions: [SessionEvent], now: Date, calendar: Calendar = .current) -> Bool {
        sessions.contains { s in
            guard s.programId == phase.programId, GuidePhaseAlignment.isHeld(s, now: now) else { return false }
            if s.microCycleId == phase.id { return true }
            guard s.microCycleId == nil, let a = phase.startDate, let b = phase.endDate else { return false }
            return SessionIntegrity.phaseWindow(start: a, end: b, contains: s.startTime, calendar: calendar)
        }
    }

    /// `ordered` is the order the coach asked for (every phase of the class).
    static func plan(ordered: [MicroCycle], sessions: [SessionEvent], classStart: Date?,
                     now: Date = Date(), calendar cal: Calendar = .current) -> Plan {
        var plan = Plan()
        guard let programId = ordered.first?.programId else { return plan }
        let mine = sessions.filter { $0.programId == programId }
        let fixed = ClassSchedule.chronological(ordered.filter { hasHeld($0, sessions: mine, now: now, calendar: cal) },
                                                sessions: mine)
        let movable = ordered.filter { p in !fixed.contains { $0.id == p.id } }

        var number = 0
        var lastFixedEnd: Date?
        for phase in fixed {
            number += 1
            let heldEnd = mine.filter { $0.microCycleId == phase.id && GuidePhaseAlignment.isHeld($0, now: now) }.map(\.startTime).max()
            if let end = [phase.endDate, heldEnd].compactMap({ $0 }).max() {
                lastFixedEnd = max(lastFixedEnd ?? end, end)
            }
            if phase.phaseNumber != number {
                var p = phase
                p.phaseNumber = number
                plan.phases.append(p)
            }
        }

        var cursor: Date = {
            if let lastFixedEnd, let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: lastFixedEnd)) { return next }
            // The phases' own earliest start, not the class's: a class that
            // ran session by session for months and got phases later would be
            // chained back to its first day.
            return cal.startOfDay(for: movable.compactMap(\.startDate).min() ?? classStart ?? now)
        }()
        let week: TimeInterval = 7 * 86_400
        for phase in movable {
            number += 1
            let days = max(1, phase.durationWeeks) * 7
            let newStart = cursor
            let newEnd = cal.date(byAdding: .day, value: days - 1, to: newStart) ?? newStart
            if let oldStart = phase.startDate.map({ cal.startOfDay(for: $0) }) {
                // Whole weeks, so a Wednesday class stays on Wednesdays.
                let delta = (newStart.timeIntervalSince(oldStart) / week).rounded() * week
                if delta != 0 {
                    for s in mine where s.microCycleId == phase.id && GuidePhaseAlignment.isUpcoming(s, now: now)
                        && s.startTime.addingTimeInterval(delta) > now {
                        // Never into the past: it would be closed as held.
                        plan.shifts[s.id] = delta
                    }
                }
            }
            if phase.phaseNumber != number
                || phase.startDate.map({ cal.startOfDay(for: $0) }) != newStart
                || phase.endDate.map({ cal.startOfDay(for: $0) }) != newEnd {
                var p = phase
                p.phaseNumber = number
                p.startDate = newStart
                p.endDate = newEnd
                plan.phases.append(p)
            }
            cursor = cal.date(byAdding: .day, value: 1, to: newEnd) ?? newEnd
        }
        return plan
    }
}
