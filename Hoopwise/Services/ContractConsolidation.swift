import Foundation

/// ONE GROUP ENROLMENT PER ATHLETE (12 Dec 2026, Luther: "why do so many
/// students have 2 to 3 contracts? consolidate them into one if that doesn't
/// compromise data. keep them separate if it's private + group").
///
/// WHERE THEY CAME FROM: every launch ran `ensureDefaultContractsForAllStudents`,
/// which made an "Auto-created tracking contract" (group, no balance) for any
/// athlete it found without one. On a fresh install, or for an athlete just
/// synced from another device, the athlete arrives from iCloud before their
/// contract does — so each device made its own. A copy of the iPhone's store
/// (11 Dec 2026) held 229 contracts for 183 athletes: 29 athletes with two or
/// three group contracts, made at the same minutes (13 and 20 February, then
/// one a launch for athletes added in November). The launch sweep is gone.
///
/// WHAT IS MERGED, and nothing else: an athlete's GROUP contracts with NO
/// SESSION BALANCE (`bundleSize == 0`). They carry no money — no price, no
/// balance to charge — so two of them say the same thing twice. Private
/// contracts are never touched (two bundles are two purchases), and a group
/// contract WITH a balance is never merged (it is money the family paid).
///
/// NOTHING IS LOST: the survivor takes the union of every list (charged
/// session ids — legacy on a no-balance contract, kept anyway —, payments,
/// consent entries), the earliest joined date and handover dates, every
/// distinct note, a class when it had none. Only then are the others deleted.
///
/// THE SAME ON EVERY DEVICE: the survivor is the EARLIEST created, ties broken
/// by the smallest id — fields every device reads alike — so two devices
/// running this at once keep the same record and never delete each other's.
/// A device that has not received some of the rows yet picks among those it
/// has; the globally earliest is never deleted by anyone.
enum ContractConsolidation {

    struct Merge: Equatable {
        /// The survivor with everything folded in — what is written.
        var survivor: Contract
        /// The records folded into it — what is deleted after the write.
        var removed: [Contract]
    }

    /// Whether a contract is an enrolment record that can be merged.
    static func isMergeable(_ contract: Contract) -> Bool {
        contract.kind == .group && contract.bundleSize == 0
    }

    /// The merges to make, one per athlete with two or more mergeable
    /// contracts. Pure: decides, writes nothing.
    static func plan(_ contracts: [Contract]) -> [Merge] {
        let byStudent = Dictionary(grouping: contracts.filter(isMergeable), by: \.studentId)
        return byStudent.keys.sorted { $0.uuidString < $1.uuidString }.compactMap { studentId in
            let group = (byStudent[studentId] ?? []).sorted(by: survivorFirst)
            guard group.count > 1, let first = group.first else { return nil }
            let rest = Array(group.dropFirst())
            return Merge(survivor: merged(first, with: rest), removed: rest)
        }
    }

    /// The order every device agrees on: earliest created, then smallest id.
    static func survivorFirst(_ a: Contract, _ b: Contract) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    /// The survivor with the others folded in.
    static func merged(_ survivor: Contract, with others: [Contract]) -> Contract {
        var result = survivor
        for other in others {
            // Lists: union, the survivor's order first.
            for id in other.bundleSessionIds where !result.bundleSessionIds.contains(id) {
                result.bundleSessionIds.append(id)
            }
            for payment in other.payments where !result.payments.contains(where: { $0.id == payment.id }) {
                result.payments.append(payment)
            }
            for entry in other.consents where !result.consents.contains(where: { $0.id == entry.id }) {
                result.consents.append(entry)
            }
            // The earliest of each date that says when something happened.
            result.enrollmentDate = min(result.enrollmentDate, other.enrollmentDate)
            result.signedDate = earliest(result.signedDate, other.signedDate)
            result.jerseyGivenDate = earliest(result.jerseyGivenDate, other.jerseyGivenDate)
            result.ballGivenDate = earliest(result.ballGivenDate, other.ballGivenDate)
            // What the survivor lacks, the first other that has it gives.
            if result.programId == nil { result.programId = other.programId }
            if result.createdByCoachId == nil { result.createdByCoachId = other.createdByCoachId }
            if result.manualStatus == nil { result.manualStatus = other.manualStatus }
            if result.validityMonths == 0 { result.validityMonths = other.validityMonths }
            result.notes = joinedNotes(result.notes, other.notes)
        }
        result.payments.sort { $0.date < $1.date }
        result.consents.sort { $0.date < $1.date }
        return result
    }

    private static func earliest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (x?, y?): return min(x, y)
        default: return a ?? b
        }
    }

    /// Every distinct paragraph once, in the order met.
    static func joinedNotes(_ a: String?, _ b: String?) -> String? {
        var parts: [String] = []
        for text in [a, b] {
            let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if parts.contains(where: { $0 == trimmed || $0.contains(trimmed) }) { continue }
            if let index = parts.firstIndex(where: { trimmed.contains($0) }) {
                parts[index] = trimmed
                continue
            }
            parts.append(trimmed)
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}

// MARK: - When it runs

extension ContractConsolidation {
    private static var pending: Task<Void, Never>?
    private static var lastRun: Date?

    /// After every cache refresh (both refresh paths), debounced 3 s and at
    /// most once in 5 minutes — an import can bring the other device's copy
    /// at any time, and folding it in is idempotent.
    static func schedule(dataManager: DataManager) {
        pending?.cancel()
        pending = Task { @MainActor [weak dataManager] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, let dataManager else { return }
            if let lastRun, Date().timeIntervalSince(lastRun) < 5 * 60 { return }
            lastRun = Date()
            dataManager.consolidateGroupContracts()
        }
    }
}
