import Foundation
import UserNotifications

/// Settings ▸ Session Reminders: a stamped notification some minutes before
/// each of the next ten scheduled sessions ("session-<id>"). Lifted from the
/// iOS settings view so both apps share it (Mac native rebuild, 14 Dec 2026).
enum SessionReminderScheduler {
    static func schedule(sessions: [SessionEvent], minutesBefore: Int) {
        let center = UNUserNotificationCenter.current()
        let upcomingSessions = sessions.filter { $0.date > Date() && $0.status == .scheduled }

        for session in upcomingSessions.prefix(10) {
            let content = UNMutableNotificationContent()
            let minutes = minutesBefore
            let isChinese = LocalizationManager.shared.currentLanguage == .chinese
            content.sound = .default
            NotificationCard.stamp(content, kind: .upcoming,
                                   headline: isChinese ? "\(minutes) 分钟后上课" : "Session in \(minutes) minutes",
                                   detail: "\(session.title) · \(NotificationCard.time(session.startTime))")

            let triggerDate = session.startTime.addingTimeInterval(-Double(minutesBefore * 60))
            guard triggerDate > Date() else { continue }

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)

            let request = UNNotificationRequest(identifier: "session-\(session.id)", content: content, trigger: trigger)
            center.add(request)
        }
    }

    /// Cancels only THESE reminders ("session-<id>"). It used to remove every
    /// pending request — the coach's own reminders and the next-cycle reminder
    /// with them — whenever Session Reminders was switched off.
    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier)
                .filter { $0.hasPrefix("session-") && !$0.hasPrefix("session-start-") }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}
