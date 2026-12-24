import XCTest
@testable import Hoopwise

/// The widgets' snapshot (24 Dec 2026): the agenda follows the day being
/// shown. The stored "today" list used to be answered whatever the date, so a
/// widget kept yesterday's sessions after midnight until the app wrote again.
@MainActor
final class WidgetSnapshotTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func day(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func session(_ title: String, _ start: Date) -> NextUpSession {
        NextUpSession(id: UUID(), title: title, start: start, end: start.addingTimeInterval(5400))
    }

    /// Written on the 24th at 20:00: one class already over, one tomorrow,
    /// one on the 26th inside the 48 hours.
    private var snapshot: NextUpSnapshot {
        let over = session("Over", day(24, 9))
        let tomorrow = session("Tomorrow", day(25, 9))
        let after = session("After", day(26, 9))
        return NextUpSnapshot(generatedAt: day(24, 20), sessions: [tomorrow, after],
                              todaySessions: [over], tomorrowSessions: [tomorrow])
    }

    func testTheDayItWasWrittenKeepsFinishedSessions() {
        XCTAssertEqual(snapshot.agendaToday(at: day(24, 21), calendar: calendar).map(\.title), ["Over"])
        XCTAssertEqual(snapshot.agendaTomorrow(at: day(24, 21), calendar: calendar).map(\.title), ["Tomorrow"])
    }

    func testPastMidnightTomorrowBecomesToday() {
        XCTAssertEqual(snapshot.agendaToday(at: day(25, 0), calendar: calendar).map(\.title), ["Tomorrow"])
        XCTAssertEqual(snapshot.agendaTomorrow(at: day(25, 0), calendar: calendar).map(\.title), ["After"])
    }

    func testDaysLaterNothingOldIsShown() {
        XCTAssertTrue(snapshot.agendaToday(at: day(28, 8), calendar: calendar).isEmpty)
        XCTAssertTrue(snapshot.agendaTomorrow(at: day(28, 8), calendar: calendar).isEmpty)
    }
}
