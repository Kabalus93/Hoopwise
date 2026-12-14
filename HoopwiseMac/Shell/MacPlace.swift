import SwiftUI

/// English or Chinese, by the app's own language switch (Q15).
@MainActor
func tr(_ english: String, _ chinese: String) -> String {
    LocalizationManager.shared.currentLanguage == .chinese ? chinese : english
}

/// The places in the sidebar (SPEC.md §3). Each one appears once its screen
/// is built — `MacPlace.built` grows screen by screen, so the sidebar never
/// offers a place that isn't there.
enum MacPlace: String, CaseIterable, Identifiable, Codable {
    case today, calendar, athletes, classes, teams, revenue, staff
    case plays, drills, film, guide, glossary

    var id: String { rawValue }

    enum Section: CaseIterable {
        case today, people, library
        var title: String {
            switch self {
            case .today: tr("Today", "今天")
            case .people: tr("People", "人员")
            case .library: tr("Library", "资料库")
            }
        }
    }

    var section: Section {
        switch self {
        case .today, .calendar: .today
        case .athletes, .classes, .teams, .revenue, .staff: .people
        case .plays, .drills, .film, .guide, .glossary: .library
        }
    }

    var title: String {
        switch self {
        case .today: tr("Today", "今天")
        case .calendar: tr("Calendar", "日历")
        case .athletes: tr("Athletes", "学员")
        case .classes: tr("Classes", "训练班")
        case .teams: tr("Teams", "球队")
        case .revenue: tr("Revenue & Clients", "收入与私教")
        case .staff: tr("Staff & Venues", "教练与场馆")
        case .plays: tr("Plays", "战术")
        case .drills: tr("Drills", "训练")
        case .film: tr("Film", "录像")
        case .guide: tr("Guide", "训练指南")
        case .glossary: tr("Glossary", "术语词典")
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .calendar: "calendar"
        case .athletes: "person.2"
        case .classes: "rectangle.stack.person.crop"
        case .teams: "tshirt"
        case .revenue: "chart.line.uptrend.xyaxis"
        case .staff: "building.2"
        case .plays: "sportscourt"
        case .drills: "figure.basketball"
        case .film: "film.stack"
        case .guide: "map"
        case .glossary: "character.book.closed"
        }
    }

    /// ⌘1 … ⌘9, ⌘0 (SPEC.md §6; Q10 keeps the coach's habit for the first three).
    var shortcut: KeyEquivalent? {
        switch self {
        case .today: "1"
        case .calendar: "2"
        case .athletes: "3"
        case .classes: "4"
        case .teams: "5"
        case .revenue: "6"
        case .plays: "7"
        case .drills: "8"
        case .film: "9"
        case .guide: "0"
        case .staff, .glossary: nil
        }
    }

    /// Places whose screen is built and checked (PROGRESS.md).
    static let built: [MacPlace] = [.today, .calendar, .athletes, .classes, .teams, .revenue, .staff, .plays, .drills, .film, .guide, .glossary]
}
