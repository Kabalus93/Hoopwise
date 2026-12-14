import Foundation

/// A contract's TERMS as a form edits them — kind, price, bundle, purchase
/// date, the group balance, payments, travel, notes — and the ONE rule for
/// writing them onto the STORED contract (iOS Edit Terms and the Mac's).
/// Editing in place keeps what a form does not show: the signed / jersey /
/// ball dates, the consent ledger, validity months, session length.
struct ContractTerms {
    var kind: ContractKind
    var enrollmentDate: Date
    var pricePerSession: Double
    var bundleSize: Int
    var bundlePurchaseDate: Date
    var programId: UUID?
    var notes: String
    var payments: [ContractPayment]
    var travelFeeAmount: Double
    var travelFeeBasis: TravelFeeBasis
    /// Group only: whether the contract carries a prepaid session balance, and
    /// how many sessions are left on it.
    var groupHasBalance: Bool
    var groupRemaining: Int

    init(existing: Contract?, kind: ContractKind? = nil, now: Date = Date()) {
        self.kind = existing?.kind ?? kind ?? .privatePayPerSession
        enrollmentDate = existing?.enrollmentDate ?? now
        pricePerSession = existing?.pricePerSession ?? 0
        bundleSize = max(existing?.bundleSize ?? 10, 1)
        bundlePurchaseDate = existing?.bundlePurchaseDate ?? existing?.enrollmentDate ?? now
        programId = existing?.programId
        notes = existing?.notes ?? ""
        payments = existing?.payments ?? []
        travelFeeAmount = existing?.travelFeeAmount ?? 0
        travelFeeBasis = existing?.travelFeeBasis ?? .perContract
        let groupBalance = existing.flatMap { $0.kind == .group ? $0.bundleRedemptionsRemaining : nil }
        groupHasBalance = groupBalance != nil
        groupRemaining = groupBalance ?? 10
    }

    var canSave: Bool {
        switch kind {
        case .privatePayPerSession: return pricePerSession > 0
        case .privateBundle: return pricePerSession > 0 && bundleSize > 0
        case .group: return !groupHasBalance || groupRemaining >= 0
        }
    }

    /// Sessions the contract has already deducted — the floor for a bundle's
    /// size. A group contract that had no balance carries only legacy entries,
    /// which do not count.
    static func usedSessions(of existing: Contract?) -> Int {
        guard let existing, existing.hasSessionBalance else { return 0 }
        return existing.bundleSessionIds.count
    }

    /// These terms written onto `stored` (the contract as it is in the store
    /// NOW — a Refund or a charge made since the form opened stays).
    /// `wasBalance` = the contract carried a session balance before.
    func applied(to stored: Contract, wasBalance: Bool, now: Date = Date()) -> Contract {
        var contract = stored
        contract.kind = kind
        contract.enrollmentDate = enrollmentDate
        contract.notes = notes.isEmpty ? nil : notes
        contract.travelFeeBasis = travelFeeBasis
        contract.updatedAt = now
        switch kind {
        case .privatePayPerSession:
            contract.pricePerSession = pricePerSession
            contract.bundleSize = 0
            contract.bundlePurchaseDate = nil
            contract.programId = nil
            contract.payments = payments
            contract.travelFeeAmount = travelFeeAmount
        case .privateBundle:
            contract.pricePerSession = pricePerSession
            contract.bundleSize = bundleSize
            contract.bundlePurchaseDate = bundlePurchaseDate
            contract.programId = nil
            contract.payments = payments
            contract.travelFeeAmount = travelFeeAmount
        case .group:
            contract.pricePerSession = 0
            contract.payments = []
            contract.travelFeeAmount = 0
            contract.programId = groupHasBalance ? programId : nil
            if groupHasBalance {
                // Starting a balance: entries left over from before it existed
                // are not deductions from it.
                if !wasBalance { contract.bundleSessionIds = [] }
                contract.bundleSize = contract.bundleSessionIds.count + groupRemaining
                contract.bundlePurchaseDate = contract.bundlePurchaseDate ?? enrollmentDate
            } else {
                contract.bundleSize = 0
                contract.bundlePurchaseDate = nil
            }
        }
        return contract
    }
}

extension SwiftDataManager {
    /// THE writer of a contract's terms: a new contract (numbered after the
    /// athlete's others) or the stored one edited in place.
    @discardableResult
    func saveContractTerms(_ terms: ContractTerms, studentId: UUID, existing: Contract?) -> Contract {
        let nextNumber = (contracts.filter { $0.studentId == studentId }.map(\.contractNumber).max() ?? 0) + 1
        let base = existing.map { storedContract($0) } ?? Contract(
            studentId: studentId,
            contractNumber: nextNumber,
            createdByCoachId: loggedInCoachId)
        let contract = terms.applied(to: base, wasBalance: existing?.hasSessionBalance == true)
        if existing == nil { addContract(contract) } else { updateContract(contract) }
        return contract
    }

    /// What goes with a contract, said before it goes. Attendance marks stay
    /// on the sessions; the charges and payments recorded on it do not.
    func contractDeleteMessage(_ existing: Contract, chinese: Bool) -> String {
        let stored = storedContract(existing)
        let used = stored.hasSessionBalance ? stored.bundleSessionIds.count : 0
        let paid = stored.payments.count
        var parts: [String] = []
        if used > 0 { parts.append(chinese ? "已扣的 \(used) 节" : "the \(used) \(used == 1 ? "session" : "sessions") used") }
        if paid > 0 { parts.append(chinese ? "\(paid) 笔付款" : "\(paid) \(paid == 1 ? "payment" : "payments") (they leave Revenue)") }
        let lost = parts.isEmpty ? "" : (chinese ? "随之删除：" + parts.joined(separator: "、") + "。"
                                                : "Goes with it: " + parts.joined(separator: " and ") + ". ")
        return lost + (chinese ? "课程上的考勤记录保留。无法撤销。"
                               : "Attendance marks stay on the sessions. This cannot be undone.")
    }
}

// MARK: - Reclassify

extension SwiftDataManager {
    /// The private contracts that become group billing when only `keeping`
    /// stay private clients (Revenue ▸ Reclassify Contracts).
    func contractsToReclassify(keeping: Set<UUID>) -> [Contract] {
        contracts.filter { $0.kind.isPrivate && !keeping.contains($0.studentId) }
    }

    /// THE writer of Reclassify: each contract to flip becomes a group
    /// contract with no bundle, no price and no charged sessions.
    func reclassifyPrivateContracts(keeping: Set<UUID>, now: Date = Date()) {
        for contract in contractsToReclassify(keeping: keeping) {
            var updated = contract
            updated.kind = .group
            updated.bundleSize = 0
            updated.bundleSessionIds = []
            updated.pricePerSession = 0
            updated.bundlePurchaseDate = nil
            updated.updatedAt = now
            updateContract(updated)
        }
    }
}
