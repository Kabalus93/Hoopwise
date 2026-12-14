import Foundation

// Lifted from Hoopwise/Views/Coaching/FlightySessionRootView.swift (14 Dec 2026)
// so the native Mac class list groups the same way. Unchanged.

/// Where a program is listed: under its first weekday, or — with no
/// weekday — under Private lessons or No fixed day. A program without a
/// day used to be filed under SATURDAY, so every private client's program
/// read as a Saturday class (23 Nov 2026, Luther).
nonisolated enum ProgramListGroup: Hashable {
    case day(Weekday), privateLessons, noFixedDay

    func title(chinese: Bool) -> String {
        switch self {
        case .day(let d): chinese ? ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.rawValue - 1] : d.displayName
        case .privateLessons: chinese ? "私教课" : "Private lessons"
        case .noFixedDay: chinese ? "没有固定上课日" : "No fixed day"
        }
    }

    static func of(_ program: Program) -> ProgramListGroup {
        if let day = program.recurringDays.first { return .day(day) }
        return SessionPrivacy.isPrivate(program) ? .privateLessons : .noFixedDay
    }
}
