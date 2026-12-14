import Foundation

/// When a reminder written on a session is due (lifted from the iPhone's
/// session Notes tab, 14 Dec 2026, so both apps use one rule): before the
/// class's next session (an hour ahead of it), tomorrow at 09:00, or in a week.
enum SessionReminderDue {
    enum Choice: Hashable, CaseIterable { case beforeNextClass, tomorrow, nextWeek }

    /// The class's next session that will happen, at least an hour from now
    /// and after this one ends.
    static func nextSession(after session: SessionEvent, in sessions: [SessionEvent], now: Date = Date()) -> SessionEvent? {
        guard let programId = session.programId else { return nil }
        let after = max(session.endTime, now.addingTimeInterval(3600))
        return sessions
            .filter { $0.programId == programId && $0.startTime > after && !SessionLifecycle.didNotHappen($0) }
            .min { $0.startTime < $1.startTime }
    }

    static func date(_ choice: Choice, session: SessionEvent, sessions: [SessionEvent], now: Date = Date(),
                     calendar cal: Calendar = .current) -> Date {
        let tomorrowMorning = cal.date(bySettingHour: 9, minute: 0, second: 0,
                                       of: cal.date(byAdding: .day, value: 1, to: now) ?? now) ?? now
        switch choice {
        case .beforeNextClass:
            return nextSession(after: session, in: sessions, now: now).map { $0.startTime.addingTimeInterval(-3600) } ?? tomorrowMorning
        case .tomorrow:
            return tomorrowMorning
        case .nextWeek:
            return cal.date(byAdding: .day, value: 6, to: tomorrowMorning) ?? tomorrowMorning
        }
    }
}
