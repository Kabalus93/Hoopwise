import Foundation

/// READ-ONLY: charges the audit's billing bugs may have made (7 Dec 2026).
/// Nothing here writes — it lists, for the coach to check and refund by hand.
///
/// What can be found in the stored data:
/// · BEFORE THEY EXISTED (audit #2, likely): an unexcused absence, charged, on
///   a session held before the athlete's record was created — they cannot have
///   been expected there; it came from a roster read later. (Seeded demo data,
///   whose past sessions were written after its athletes, shows up here too.)
/// · BEFORE THEY FIRST CAME (audit #2, possible): a run of charged unexcused
///   absences opening an athlete's history in a class, before their first
///   session there marked present or excused, on sessions whose stored roster
///   did not name them — what a late enrolment looked like.
/// What cannot be found: a refund that was later undone (audit #1 — nothing
/// recorded the refund) and a connector add left unmarked (audit #8 — the
/// inferred absence it caused is stored like any other).
enum ChargeAudit {

    enum Reason: String, Equatable {
        case beforeRecord, beforeFirstAttendance
    }

    struct Suspect: Identifiable, Equatable {
        var id: String { "\(studentId)-\(sessionId)" }
        let studentId: UUID
        let sessionId: UUID
        let sessionStart: Date
        let contractNumber: Int
        let reason: Reason
    }

    static func suspects(sessions: [SessionEvent], students: [Student], contracts: [Contract]) -> [Suspect] {
        var out: [Suspect] = []
        let byId = Dictionary(students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let held = sessions.filter { !SessionLifecycle.didNotHappen($0) }.sorted { $0.startTime < $1.startTime }

        func chargedContract(_ studentId: UUID, _ sessionId: UUID) -> Contract? {
            contracts.first { $0.studentId == studentId && $0.bundleSessionIds.contains(sessionId) }
        }

        for (studentId, student) in byId {
            var seen = Set<UUID>()
            // Per class, in date order: absences before the first present / excused.
            var openingRun: [UUID: Bool] = [:]   // programId → still in the opening run
            for session in held {
                let absent = session.unexcusedAbsences.contains(studentId)
                let came = session.actualAttendeeIds.contains(studentId) || session.excusedAbsences.contains(studentId)
                let program = session.programId
                if came, let program { openingRun[program] = false }
                guard absent, let contract = chargedContract(studentId, session.id) else { continue }
                if session.startTime < student.createdAt {
                    out.append(Suspect(studentId: studentId, sessionId: session.id, sessionStart: session.startTime,
                                       contractNumber: contract.contractNumber, reason: .beforeRecord))
                    seen.insert(session.id)
                    continue
                }
                guard let program, openingRun[program] ?? true, !session.attendeeIds.contains(studentId),
                      !seen.contains(session.id) else { continue }
                out.append(Suspect(studentId: studentId, sessionId: session.id, sessionStart: session.startTime,
                                   contractNumber: contract.contractNumber, reason: .beforeFirstAttendance))
            }
        }
        // A "possible" run of one is ordinary (a first class missed): only runs of two or more.
        let possible = Dictionary(grouping: out.filter { $0.reason == .beforeFirstAttendance }, by: \.studentId)
        return out.filter { $0.reason == .beforeRecord || (possible[$0.studentId]?.count ?? 0) >= 2 }
            .sorted { ($0.studentId.uuidString, $0.sessionStart) < ($1.studentId.uuidString, $1.sessionStart) }
    }
}
