import Foundation

// MARK: - Which organization? (11 Dec 2026, ORGANIZATIONS.md)
//
// THE ONE AUTHORITY. Every screen, output and the Claude connector ask here;
// nothing re-derives it. It is pure: built from the complete lists, it reads
// nothing else and writes nothing.
//
// The rules:
//   • An EMPTY organizationId means the HOME organization — the one in
//     Settings before there were two. Every record made before 11 Dec 2026
//     holds nothing, so nothing had to be rewritten.
//   • An id that names no organization this device knows also reads as home
//     (and `OrganizationIntegrity` counts it). A record is never hidden
//     because of a value nobody can choose.
//   • Athletes, classes, teams, venues and staff coaches carry their own.
//     Everything else FOLLOWS:
//       session  → its class → its team (curriculum.teamId) → its own field
//                  (a one-off) → home
//       contract → its class → its athlete → home
//       phase    → its class
//       reminder → its session → its tagged athletes → its class → nil
//                  (nil = it belongs to both and shows in both)
//   • The coach's own staff row (the one matching the profile) belongs to
//     BOTH organizations (Luther, 11 Dec 2026: "you appear in both").
//
// NEVER read `organizationId == nil` anywhere else.

struct OrganizationScope {

    /// The home organization's id (today's identity row).
    static let home = OrganizationStore.recordId

    /// The organizations this device knows (home first).
    let known: Set<UUID>
    private let programOrg: [UUID: UUID]
    private let teamOrg: [UUID: UUID]
    private let studentOrg: [UUID: UUID]
    private let sessionOrg: [UUID: UUID]
    /// The coach's own staff row(s) — in every organization.
    private let ownStaffIds: Set<UUID>

    init(known: Set<UUID> = [OrganizationScope.home],
         students: [Student] = [], programs: [Program] = [], teams: [Team] = [],
         sessions: [SessionEvent] = [], ownStaffIds: Set<UUID> = []) {
        var known = known
        known.insert(Self.home)
        self.known = known
        func resolve(_ id: UUID?) -> UUID {
            guard let id, known.contains(id) else { return Self.home }
            return id
        }
        let programOrg = Dictionary(programs.map { ($0.id, resolve($0.organizationId)) }, uniquingKeysWith: { a, _ in a })
        let teamOrg = Dictionary(teams.map { ($0.id, resolve($0.organizationId)) }, uniquingKeysWith: { a, _ in a })
        self.programOrg = programOrg
        self.teamOrg = teamOrg
        self.studentOrg = Dictionary(students.map { ($0.id, resolve($0.organizationId)) }, uniquingKeysWith: { a, _ in a })
        self.sessionOrg = Dictionary(sessions.map { s in
            (s.id, Self.sessionOrganization(s, programOrg: programOrg, teamOrg: teamOrg, resolve: resolve))
        }, uniquingKeysWith: { a, _ in a })
        self.ownStaffIds = ownStaffIds
    }

    private static func sessionOrganization(_ s: SessionEvent, programOrg: [UUID: UUID], teamOrg: [UUID: UUID],
                                            resolve: (UUID?) -> UUID) -> UUID {
        if let p = s.programId, let org = programOrg[p] { return org }
        if let t = s.curriculum.teamId, let org = teamOrg[t] { return org }
        return resolve(s.organizationId)
    }

    // MARK: Reading

    func resolve(_ id: UUID?) -> UUID {
        guard let id, known.contains(id) else { return Self.home }
        return id
    }

    func of(_ student: Student) -> UUID { studentOrg[student.id] ?? resolve(student.organizationId) }
    func of(student id: UUID) -> UUID { studentOrg[id] ?? Self.home }
    func of(_ program: Program) -> UUID { programOrg[program.id] ?? resolve(program.organizationId) }
    func of(program id: UUID) -> UUID { programOrg[id] ?? Self.home }
    func of(_ team: Team) -> UUID { teamOrg[team.id] ?? resolve(team.organizationId) }
    func of(team id: UUID) -> UUID { teamOrg[id] ?? Self.home }
    func of(_ location: Location) -> UUID { resolve(location.organizationId) }

    func of(_ session: SessionEvent) -> UUID {
        sessionOrg[session.id] ?? Self.sessionOrganization(session, programOrg: programOrg, teamOrg: teamOrg, resolve: resolve)
    }
    func of(session id: UUID) -> UUID? { sessionOrg[id] }

    func of(_ contract: Contract) -> UUID {
        if let p = contract.programId, let org = programOrg[p] { return org }
        return of(student: contract.studentId)
    }

    func of(_ phase: MicroCycle) -> UUID { of(program: phase.programId) }

    /// nil = the coach's own row: it belongs to every organization.
    func of(_ coach: StaffCoach) -> UUID? {
        ownStaffIds.contains(coach.id) ? nil : resolve(coach.organizationId)
    }

    /// The organizations a reminder belongs to; empty = both.
    func of(_ reminder: Reminder) -> Set<UUID> {
        if let s = reminder.sessionId, let org = sessionOrg[s] { return [org] }
        let tagged = Set(reminder.taggedStudentIds.compactMap { studentOrg[$0] })
        if !tagged.isEmpty { return tagged }
        if let p = reminder.programId, let org = programOrg[p] { return [org] }
        return []
    }
}

// MARK: - What this device shows

/// Which organization the screens show: one, or all of them. A DEVICE
/// setting (the iPad may show one while the phone shows both), not synced.
/// It starts on `.all`, so the first launch looks exactly like before.
enum OrganizationSelection: Equatable, Hashable {
    case all
    case only(UUID)

    /// The demo copy on the Mac shares the real app's preferences (CLAUDE.md),
    /// so a demo store keeps its own key.
    static var key: String {
        #if DEBUG
        if ScreenshotStore.url != nil { return "organization.selection.demo" }
        #endif
        return "organization.selection"
    }

    static var stored: OrganizationSelection {
        let raw = UserDefaults.standard.string(forKey: key) ?? "all"
        if let id = UUID(uuidString: raw) { return .only(id) }
        return .all
    }

    static func store(_ selection: OrganizationSelection) {
        switch selection {
        case .all: UserDefaults.standard.set("all", forKey: key)
        case .only(let id): UserDefaults.standard.set(id.uuidString, forKey: key)
        }
    }

    /// One the device no longer knows (deleted elsewhere) shows everything.
    func normalized(known: Set<UUID>) -> OrganizationSelection {
        if case .only(let id) = self, !known.contains(id) { return .all }
        return self
    }

    func includes(_ organization: UUID) -> Bool {
        switch self {
        case .all: return true
        case .only(let id): return id == organization
        }
    }

    /// For the things that belong to several (a reminder) or to every
    /// organization (an empty set, the coach's own staff row).
    func includes(any organizations: Set<UUID>) -> Bool {
        if organizations.isEmpty { return true }
        switch self {
        case .all: return true
        case .only(let id): return organizations.contains(id)
        }
    }

    var organization: UUID? {
        if case .only(let id) = self { return id }
        return nil
    }
}

extension Notification.Name {
    /// The selection or the list of organizations changed.
    static let hoopwiseOrganizationChanged = Notification.Name("hoopwiseOrganizationChanged")
}

// MARK: - The projection the screens read

/// The lists as the current selection shows them. ONLY SCREENS read this.
/// Writers, automation, the reconciler, redemption, the census and exports
/// read the complete lists (`cachedStudents`, `sessionEvents` …) — a test
/// fails if any file under Managers/ or Services/ reads `scoped`.
struct OrganizationProjection {
    var selection: OrganizationSelection = .all
    var scope = OrganizationScope()
    var students: [Student] = []
    var programs: [Program] = []
    var sessionEvents: [SessionEvent] = []
    var contracts: [Contract] = []
    var microCycles: [MicroCycle] = []
    var staffCoaches: [StaffCoach] = []
    var locations: [Location] = []
    var teams: [Team] = []
    var reminders: [Reminder] = []

    /// True when every list is the complete one (one organization, or Both).
    var showsAll: Bool { selection == .all }

    static func make(selection: OrganizationSelection, scope: OrganizationScope,
                     students: [Student], programs: [Program], sessionEvents: [SessionEvent],
                     contracts: [Contract], microCycles: [MicroCycle], staffCoaches: [StaffCoach],
                     locations: [Location], teams: [Team], reminders: [Reminder]) -> OrganizationProjection {
        let selection = selection.normalized(known: scope.known)
        guard case .only = selection else {
            return OrganizationProjection(selection: .all, scope: scope, students: students, programs: programs,
                                    sessionEvents: sessionEvents, contracts: contracts, microCycles: microCycles,
                                    staffCoaches: staffCoaches, locations: locations, teams: teams, reminders: reminders)
        }
        return OrganizationProjection(
            selection: selection, scope: scope,
            students: students.filter { selection.includes(scope.of($0)) },
            programs: programs.filter { selection.includes(scope.of($0)) },
            sessionEvents: sessionEvents.filter { selection.includes(scope.of($0)) },
            contracts: contracts.filter { selection.includes(scope.of($0)) },
            microCycles: microCycles.filter { selection.includes(scope.of($0)) },
            staffCoaches: staffCoaches.filter { c in scope.of(c).map { selection.includes($0) } ?? true },
            locations: locations.filter { selection.includes(scope.of($0)) },
            teams: teams.filter { selection.includes(scope.of($0)) },
            reminders: reminders.filter { selection.includes(any: scope.of($0)) })
    }
}
