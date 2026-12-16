import Foundation

// A team's rules every screen shares (lifted from Hoopwise/Views/Hub/
// TeamScreens.swift and TeamPlayerPage.swift, 14 Dec 2026, for the native Mac
// app; the iPhone and iPad call these and show the same thing): who is on a
// team, how a team is written, a play's first breakdown, the practice record,
// a position workout.

/// A team's members resolved: athletes, then organization coaches.
struct TeamRoster {
    let athletes: [Student]
    let coaches: [StaffCoach]
    var count: Int { athletes.count + coaches.count }

    @MainActor
    init(team: Team, dataManager: DataManager) {
        athletes = team.playerIds.compactMap { id in dataManager.students.first { $0.id == id } }
        coaches = team.playerIds.compactMap { id in dataManager.staffCoaches.first { $0.id == id } }
    }

    /// Everyone as display players (coaches as `asGuestPlayer`).
    @MainActor
    func everyone(_ dataManager: DataManager) -> [Student] {
        athletes + coaches.map { $0.asGuestPlayer(dataManager: dataManager) }
    }
}

extension ActivityType {
    /// The skills a role can need — the library's types without the warm-up,
    /// games and rule options.
    static var skills: [ActivityType] { allCases.filter { ![.warmup, .games, .rules].contains($0) } }
}

/// THE way a team is changed: the stored team, edited, stamped, written.
enum TeamStore {
    @MainActor
    static func update(_ teamId: UUID, in dataManager: DataManager, _ change: (inout Team) -> Void) {
        guard var team = dataManager.teams.first(where: { $0.id == teamId }) else { return }
        change(&team)
        team.updatedAt = Date()
        dataManager.updateTeam(team)
    }
}

extension PlayBreakdown {
    /// "Break it down": a role for each number of the play's first step on
    /// offense, else 1–5.
    static func starting(play: JournalPlay?, ref: SessionPlayRef) -> PlayBreakdown {
        let numbers = play?.conceptPart?.sortedSteps.first?.diagram.offense.map(\.number).sorted() ?? []
        let roles = (numbers.isEmpty ? Array(1...5) : numbers).map { PlayBreakdown.Role(number: $0) }
        return PlayBreakdown(playName: play?.name ?? ref.name, roles: roles)
    }

    /// The breakdown with `role` put in its place (added in number order).
    func setting(_ role: Role) -> PlayBreakdown {
        var b = self
        if let i = b.roles.firstIndex(where: { $0.number == role.number }) {
            b.roles[i] = role
        } else {
            b.roles.append(role)
            b.roles.sort { $0.number < $1.number }
        }
        return b
    }
}

/// Team practices a person was expected at (roster or team coach) or marked
/// at, that happened and have begun. Never billed — this is the record.
@MainActor
func teamPractices(of memberId: UUID, in dataManager: DataManager) -> [SessionEvent] {
    dataManager.sessionEvents
        .filter { session in
            session.sessionType == .teamPractice
                && !SessionLifecycle.didNotHappen(session)
                && session.startTime <= Date()
                && (session.attendeeIds.contains(memberId)
                    || session.curriculum.coachIds.contains(memberId)
                    || session.actualAttendeeIds.contains(memberId)
                    || session.excusedAbsences.contains(memberId))
        }
        .sorted { $0.startTime > $1.startTime }
}

/// Whether a member was at a team practice: marked present, or — a coach,
/// who takes no roll call — on the session as a coach or in one of its
/// games. A recorded absence says no. (16 Dec 2026: a team of coaches read
/// "0 of 2 attended".)
func wasAtTeamPractice(_ session: SessionEvent, _ memberId: UUID) -> Bool {
    if session.actualAttendeeIds.contains(memberId) { return true }
    if session.excusedAbsences.contains(memberId) || session.unexcusedAbsences.contains(memberId) { return false }
    if session.games.contains(where: { GameStatsReport.played($0) && $0.participants[memberId] != nil }) { return true }
    return session.curriculum.coachIds.contains(memberId)
}

extension SwiftDataManager {
    /// A POSITION WORKOUT: a team practice (never billed) with only that
    /// athlete, the chosen drills as Skills, the plays when asked.
    @discardableResult
    func schedulePositionWorkout(team: Team, athlete: Student, start: Date, minutes: Int, venue: String,
                                 drillIds: [UUID], drillMinutes: Int, plays: [SessionPlayRef]?,
                                 chinese: Bool) -> SessionCreationResult {
        var curriculum = SessionCurriculum()
        curriculum.teamId = team.id
        curriculum.skillDrillIds = drillIds
        curriculum.skillsMinutes = max(drillMinutes, 10)
        curriculum.warmupMinutes = 0
        curriculum.gameMinutes = 0
        if let plays { curriculum.plays = plays }
        let place = venue.trimmingCharacters(in: .whitespacesAndNewlines)
        return createSession(SessionCreation.Intent(
            group: .unassigned,
            sessionType: .teamPractice,
            start: start,
            durationMinutes: minutes,
            title: chinese ? "\(athlete.primaryDisplayName) · 个人训练" : "\(athlete.primaryDisplayName) · Position workout",
            location: place.isEmpty ? nil : place,
            roster: [athlete.id],
            curriculum: curriculum,
            createdByCoachId: loggedInCoachId))
    }
}
