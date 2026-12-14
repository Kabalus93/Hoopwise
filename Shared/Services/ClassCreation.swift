import Foundation

// NEW CLASS, written once (lifted from Hoopwise/Views/Coaching/
// AddProgramOnboardingView.swift, 14 Dec 2026, so the native Mac's New Class
// sheet creates a class exactly as the iPhone's flow does): the dates a class
// puts on the calendar, its name when none is typed, the class as saved, and
// creation by plan — the Guide, your own phases (CyclePlanner), or session by
// session.

enum ClassCreation {
    enum Plan: String { case guide, cycle, none }

    /// Without an end date, this many weeks go on the calendar now; more are
    /// added from the class page.
    static let openEndedHorizonWeeks = 12

    struct Draft {
        var type: ProgramType = .group
        var ageGroup: AgeGroup = .u10
        var customName = ""
        /// The venue's (or school's) name, for the automatic name.
        var placeName: String?
        var startDate = Date()
        var endDate = Date()
        var hasEndDate = false
        var recurringDays: [Weekday] = []
        var sessionTime = Date()
        var sessionDurationMinutes = 60
        var locationId: UUID?
        var locationName: String?
        var schoolId: UUID?
        var studentIds: [UUID] = []
        var plan: Plan = .none
        var track = "C"
        var coachId: UUID?
        var organization: UUID?

        var isPrivate: Bool { type == .privateSessions }
        var isCamp: Bool { type == .clinic }
        var hasFixedEnd: Bool { isCamp || (hasEndDate && !isPrivate) }
        var effectiveEndDate: Date {
            if hasFixedEnd { return endDate }
            return Calendar.current.date(byAdding: .weekOfYear, value: ClassCreation.openEndedHorizonWeeks, to: startDate) ?? startDate
        }
        /// No weekday picked means every day ONLY for a camp; a private client
        /// with no regular slot books lessons one by one.
        var runsEveryDay: Bool { recurringDays.isEmpty && isCamp }
        var createsNoSessions: Bool { recurringDays.isEmpty && !isCamp }
        /// Whether this kind is asked how it is planned.
        var asksPlan: Bool { ![.privateSessions, .coachWorkshop, .clinic].contains(type) }

        /// The days the class meets, from its start (today for a private
        /// client) to its end (or the open-ended horizon).
        var sessionDates: [Date] {
            guard !createsNoSessions else { return [] }
            let cal = Calendar.current
            let first = cal.startOfDay(for: isPrivate ? Date() : startDate)
            let last = cal.startOfDay(for: isPrivate
                ? (cal.date(byAdding: .weekOfYear, value: ClassCreation.openEndedHorizonWeeks, to: first) ?? first)
                : effectiveEndDate)
            guard last >= first else { return [] }
            let wanted = Set(recurringDays.map(\.rawValue))
            var out: [Date] = []
            var d = first
            while d <= last {
                if runsEveryDay || wanted.contains(cal.component(.weekday, from: d)) { out.append(d) }
                guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
                d = next
            }
            return out
        }

        var autoName: String {
            let parts = [placeName, type == .coachWorkshop ? nil : ageGroup.rawValue]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
            return parts.isEmpty ? type.displayName : parts.joined(separator: " · ")
        }

        /// The class as it will be saved.
        func program(id: UUID) -> Program {
            let cal = Calendar.current
            let weeks = max(1, cal.dateComponents([.weekOfYear], from: startDate, to: effectiveEndDate).weekOfYear ?? 1)
            let days: [Weekday] = runsEveryDay
                ? Array(Set(sessionDates.compactMap { Weekday(rawValue: cal.component(.weekday, from: $0)) })).sorted { $0.rawValue < $1.rawValue }
                : recurringDays.sorted { $0.rawValue < $1.rawValue }
            let trimmed = customName.trimmingCharacters(in: .whitespaces)
            let age: AgeGroup = type == .coachWorkshop ? .adult : ageGroup
            return Program(
                id: id,
                name: trimmed.isEmpty ? autoName : trimmed,
                programType: type,
                ageGroup: age,
                durationWeeks: weeks,
                enrolledStudentIds: studentIds,
                coachId: coachId,
                createdByCoachId: coachId,
                status: .active,
                mascot: .eagle,
                startDate: isPrivate ? cal.startOfDay(for: Date()) : startDate,
                endDate: hasFixedEnd ? endDate : nil,
                recurringDays: days,
                defaultSessionTime: createsNoSessions ? nil : sessionTime,
                defaultSessionDurationMinutes: sessionDurationMinutes,
                locationId: type == .school ? nil : locationId,
                locationName: type == .school ? nil : locationName,
                schoolId: type == .school ? schoolId : nil,
                usesPhases: asksPlan && plan != .none
            )
        }
    }

    /// The Guide's age id for an age group, when the Guide has a programme.
    static func guideAge(for group: AgeGroup) -> String? {
        let id = group.rawValue.uppercased()
        return Guide.shared.pathways.contains { $0.age == id } ? id : nil
    }

    /// The Guide level a training level (1…5) points at. A suggestion only.
    static func suggestedTrack(level: Int) -> String {
        level <= 2 ? "C" : (level == 3 ? "B" : "A")
    }
}

extension SwiftDataManager {
    /// Creates a class from a draft: the class, then its sessions by the plan
    /// chosen — your own phases (CyclePlanner: phases over the dates, their
    /// sessions, a first plan each), the Guide (sessions, then the Guide's
    /// phases and fill), or session by session. `level` = the training level
    /// the cycle planner starts from.
    @discardableResult
    func createClass(_ draft: ClassCreation.Draft, level: Int) -> Program {
        var program = draft.program(id: UUID())
        program.organizationId = SwiftDataManager.storedOrganization(draft.organization)
        addProgram(program)
        let chosen: ClassCreation.Plan = draft.asksPlan ? draft.plan : .none
        switch chosen {
        case .cycle:
            let input = CyclePlanner.Input(program: program, start: draft.startDate, target: draft.effectiveEndDate,
                                           level: level, emphasis: [])
            let planned = CyclePlanner.plan(input)
            if planned.isEmpty {
                createClassSessions(program, draft: draft)
            } else {
                CyclePlanner.apply(planned, input: input, dataManager: self, includePast: true)
            }
        case .guide:
            createClassSessions(program, draft: draft)
            if let age = ClassCreation.guideAge(for: draft.ageGroup) {
                followGuide(programId: program.id, age: age, track: draft.track, phase: 1, replacePlanned: false)
            }
        case .none:
            createClassSessions(program, draft: draft)
        }
        return programs.first { $0.id == program.id } ?? program
    }

    /// One session per date, through the one creation service: one series,
    /// the class's venue and roster, the phase from the date.
    private func createClassSessions(_ program: Program, draft: ClassCreation.Draft) {
        let cal = Calendar.current
        let time = cal.dateComponents([.hour, .minute], from: draft.sessionTime)
        let seriesId = UUID()
        for date in draft.sessionDates {
            let start = cal.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: date) ?? date
            createSession(SessionCreation.Intent(
                group: .program(program.id),
                start: start,
                durationMinutes: draft.sessionDurationMinutes,
                title: program.name,
                seriesId: seriesId,
                createdByCoachId: loggedInCoachId))
        }
    }
}
