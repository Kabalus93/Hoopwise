import SwiftUI

// Building athletes' cards for sharing and printing (both apps): the photo
// background, one card, a session's or a class's cards, the month's words.

/// What fills the background of a cut-out photo on a shared or printed card
/// (20 Nov 2026, Luther: the level colour is shown in the app; before sharing
/// or printing the coach chooses to keep it or pick one colour).
enum CardBackdrop: Equatable {
    /// Each athlete's skill level colour (in the card's program).
    case level
    /// One colour for every card.
    case color(String)
}

extension DataManager {
    /// The athlete's card for this month (Services/AthleteCardFacts.swift).
    /// `levelProgram` = the group whose level colours the photo (nil = their
    /// primary program). `shared` = the card leaves the app (share image, A4):
    /// the athlete's drawn face stands in for the photo where they chose it
    /// (DrawnFacePlace .cardShared, else .cardInApp).
    func athleteCard(for original: Student, coachLine: String = "", backdrop: CardBackdrop = .level,
                     levelProgram: UUID? = nil, now: Date = Date(),
                     period: AthleteCardFacts.Period = .live,
                     blend: SkillBlend.ClassBlend? = nil, shared: Bool = false) -> AthleteCardFacts {
        let student = withStoredFace(original).showingDrawnFace(in: shared ? .cardShared : .cardInApp)
        // The athlete's own organization's name and logo (ORGANIZATIONS.md).
        let organization = organizationScope.of(student)
        let academy = ProgramGuideStore.academyName(for: organization).trimmingCharacters(in: .whitespacesAndNewlines)
        let backdropHex: String
        switch backdrop {
        case .level: backdropHex = photoBackdropHex(for: student.id, program: levelProgram)
        case .color(let hex): backdropHex = hex
        }
        // The class's blend the levels were built from (classBlends), when it
        // covers this athlete — the card is drawn in `body` (profile, Quick
        // Peep), and working the blend out again read every session on every
        // draw: ~97 ms a card at the coach's size, ~39 ms with it (audit).
        let cached = blend ?? AthleteCardFacts.comparisonClass(of: student, in: programs).flatMap { program in
            program.enrolledStudentIds.contains(student.id) ? classBlends[program.id] : nil
        }
        var facts = AthleteCardFacts.make(
            student: student, players: players, programs: programs, sessions: sessionEvents, drills: drills,
            categoryHex: ageCategory(for: student)?.colorHex ?? "#007AFF",
            coach: coach.name, academy: academy, coachLine: coachLine, backdropHex: backdropHex,
            blend: cached, now: now, period: period)
        facts.organizationId = organization
        return facts
    }

    /// The class an athlete's card is compared with (as AthleteCardFacts picks it).
    private func cardProgramId(of student: Student) -> UUID? {
        AthleteCardFacts.comparisonClass(of: student, in: programs)?.id
    }

    /// A class's blended skills (Services/SkillBlend.swift), worked out once
    /// for a whole sheet of cards.
    func skillBlend(for program: Program, now: Date = Date()) -> SkillBlend.ClassBlend {
        SkillBlend.make(members: program.enrolledStudentIds,
                        evaluations: Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a }),
                        sessions: sessionEvents, now: now)
    }

    /// Cards for everyone a session expects, plus anyone marked at it — the
    /// roster the session page shows (its stored roster is often empty and
    /// the program's enrolment stands in).
    /// A sheet's cards are all ONE month: the one chosen, else the month just
    /// ended through the 7th.
    func athleteCards(forSession session: SessionEvent, backdrop: CardBackdrop = .level,
                      month: Date? = nil) -> [AthleteCardFacts] {
        var ids = AttendanceMath.expectedIds(of: session, programs: programs)
        for id in session.actualAttendeeIds + session.excusedAbsences + session.unexcusedAbsences where !ids.contains(id) {
            ids.append(id)
        }
        return ids.compactMap { id in students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName < $1.primaryDisplayName }
            .map { athleteCard(for: $0, backdrop: backdrop, levelProgram: session.programId,
                               period: month.map { .month($0) } ?? .byDate, shared: true) }
    }

    /// Cards for a program's enrolled athletes.
    func athleteCards(forProgram program: Program, backdrop: CardBackdrop = .level,
                      month: Date? = nil) -> [AthleteCardFacts] {
        let blend = skillBlend(for: program)
        return program.enrolledStudentIds.compactMap { id in students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName < $1.primaryDisplayName }
            // The class's blend only for cards whose class this is (an
            // athlete whose own class is another one is compared there).
            .map { student in
                athleteCard(for: student, backdrop: backdrop, levelProgram: program.id,
                            period: month.map { .month($0) } ?? .byDate,
                            blend: cardProgramId(of: student) == program.id ? blend : nil, shared: true)
            }
    }
}

enum AthleteCardMonth {
    static func label(_ date: Date, chinese: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: chinese ? "zh_CN" : "en_US")
        f.dateFormat = chinese ? "yyyy年M月" : "MMMM yyyy"
        return f.string(from: date)
    }
}

