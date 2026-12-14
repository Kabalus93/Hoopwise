import SwiftUI

// Lifted from Hoopwise/Views/Students/ContractViews.swift (14 Dec 2026) so the
// native Mac app reads contracts the same way. Unchanged.

// MARK: - Screen helpers

extension DataManager {
    /// An athlete's contracts as every screen lists them.
    func contractLines(for studentId: UUID) -> [ContractStanding.Line] {
        ContractStanding.lines(for: studentId, contracts: contracts,
                               sessions: sessionEvents, programs: programs)
    }

    /// The contract that speaks for an athlete where one number is shown.
    func headlineContract(for studentId: UUID) -> Contract? {
        contractsByStudentId[studentId]
    }

    func headlineLine(for studentId: UUID) -> ContractStanding.Line? {
        headlineContract(for: studentId).map(contractLine(for:))
    }

    /// One contract as it stands now (the stored copy when there is one).
    func contractLine(for contract: Contract) -> ContractStanding.Line {
        ContractStanding.line(for: storedContract(contract), sessions: sessionEvents,
                              programs: programs, contracts: contracts)
    }
}

extension ContractStanding.Line {
    /// Orange when the coach should look (low or used up), red when expired.
    var tint: Color {
        if isExpired { return .red }
        return needsRenewal ? .orange : .accentColor
    }
}

