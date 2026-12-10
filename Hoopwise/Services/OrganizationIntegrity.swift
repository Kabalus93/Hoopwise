import Foundation

// MARK: - The organizations census (11 Dec 2026, ORGANIZATIONS.md)
//
// REPORT ONLY, like SessionIntegrity: counts what belongs where and lists
// what does not add up. It repairs nothing — a cross-organization link is the
// coach's to decide (Luther, 11 Dec 2026: an athlete belongs to ONE
// organization), so it is shown, never "fixed" behind his back.

struct OrganizationCensus: Equatable {
    struct Count: Equatable {
        var athletes = 0, classes = 0, sessions = 0, contracts = 0
        var teams = 0, venues = 0, coaches = 0
    }
    /// Organization id → what belongs to it.
    var counts: [UUID: Count] = [:]
    /// Records naming an organization this device does not know (they read
    /// as home).
    var unknownIds = 0
    /// An athlete on the roster of a class of another organization.
    var athletesInOtherOrganizationsClasses: [String] = []
    /// A contract whose class is in another organization than its athlete.
    var contractsAcrossOrganizations: [String] = []
    /// A team whose roster holds athletes of another organization.
    var teamsWithOtherAthletes: [String] = []

    var isClean: Bool {
        unknownIds == 0 && athletesInOtherOrganizationsClasses.isEmpty
            && contractsAcrossOrganizations.isEmpty && teamsWithOtherAthletes.isEmpty
    }
}

enum OrganizationIntegrity {

    static func census(scope: OrganizationScope, students: [Student], programs: [Program],
                       sessions: [SessionEvent], contracts: [Contract], teams: [Team],
                       locations: [Location], coaches: [StaffCoach]) -> OrganizationCensus {
        var census = OrganizationCensus()
        func bump(_ org: UUID, _ change: (inout OrganizationCensus.Count) -> Void) {
            var c = census.counts[org] ?? .init()
            change(&c)
            census.counts[org] = c
        }
        func unknown(_ id: UUID?) { if let id, !scope.known.contains(id) { census.unknownIds += 1 } }

        let studentName = Dictionary(students.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for s in students { unknown(s.organizationId); bump(scope.of(s)) { $0.athletes += 1 } }
        for p in programs { unknown(p.organizationId); bump(scope.of(p)) { $0.classes += 1 } }
        for e in sessions { unknown(e.organizationId); bump(scope.of(e)) { $0.sessions += 1 } }
        for c in contracts { bump(scope.of(c)) { $0.contracts += 1 } }
        for t in teams { unknown(t.organizationId); bump(scope.of(t)) { $0.teams += 1 } }
        for l in locations { unknown(l.organizationId); bump(scope.of(l)) { $0.venues += 1 } }
        for c in coaches {
            unknown(c.organizationId)
            if let org = scope.of(c) { bump(org) { $0.coaches += 1 } }
        }

        for p in programs {
            let org = scope.of(p)
            for id in p.enrolledStudentIds where studentName[id] != nil && scope.of(student: id) != org {
                census.athletesInOtherOrganizationsClasses.append("\(studentName[id]!) on \(p.name)")
            }
        }
        for c in contracts {
            guard let p = c.programId, programs.contains(where: { $0.id == p }) else { continue }
            if scope.of(program: p) != scope.of(student: c.studentId) {
                census.contractsAcrossOrganizations.append("\(studentName[c.studentId] ?? "?") · contract \(c.id.uuidString.prefix(8))")
            }
        }
        for t in teams {
            let org = scope.of(t)
            if t.playerIds.contains(where: { studentName[$0] != nil && scope.of(student: $0) != org }) {
                census.teamsWithOtherAthletes.append(t.name)
            }
        }
        return census
    }

    /// Readable report (DEBUG hook and tests).
    static func report(_ census: OrganizationCensus, names: [UUID: String]) -> String {
        var lines = ["Organizations census — \(Date())"]
        for (id, c) in census.counts.sorted(by: { (names[$0.key] ?? "") < (names[$1.key] ?? "") }) {
            lines.append("\(names[id] ?? id.uuidString): \(c.athletes) athletes, \(c.classes) classes, \(c.sessions) sessions, \(c.contracts) contracts, \(c.teams) teams, \(c.venues) venues, \(c.coaches) coaches")
        }
        lines.append("Unknown organization ids: \(census.unknownIds)")
        lines.append("Athletes on another organization's class: \(census.athletesInOtherOrganizationsClasses.count)")
        lines += census.athletesInOtherOrganizationsClasses.map { "  • \($0)" }
        lines.append("Contracts across organizations: \(census.contractsAcrossOrganizations.count)")
        lines += census.contractsAcrossOrganizations.map { "  • \($0)" }
        lines.append("Teams with another organization's athletes: \(census.teamsWithOtherAthletes.count)")
        lines += census.teamsWithOtherAthletes.map { "  • \($0)" }
        return lines.joined(separator: "\n")
    }
}
