import Foundation

// Lifted from Hoopwise/Views/Coaching/GroupFitCard.swift (14 Dec 2026) so the
// native Mac class page reads group fit the same way. Unchanged.

enum GroupFit {
    enum Reason: Equatable { case older(AgeGroup), top, bottom }
    struct Signal: Identifiable, Equatable {
        let studentId: UUID
        let reasons: [Reason]
        var id: UUID { studentId }
    }

    private static let order: [AgeGroup] = [.u6, .u8, .u10, .u12, .u14, .u16, .u18, .adult]

    /// The band an age belongs in (the age on 1 September of the school
    /// year, so it does not flip on a birthday mid-season).
    static func band(forAge age: Int) -> AgeGroup {
        switch age {
        case ..<6: return .u6
        case 6...7: return .u8
        case 8...9: return .u10
        case 10...11: return .u12
        case 12...13: return .u14
        case 14...15: return .u16
        case 16...17: return .u18
        default: return .adult
        }
    }

    /// Older first, then the top of the group, then the bottom; members in
    /// the order given. An athlete playing UP (younger than the band) is the
    /// coach's choice and is not listed.
    static func signals(programAge: AgeGroup, members: [(id: UUID, age: Int?)],
                        tiers: [UUID: SkillTier]) -> [Signal] {
        let here = order.firstIndex(of: programAge) ?? 0
        var out: [Signal] = []
        for member in members {
            var reasons: [Reason] = []
            if let age = member.age {
                let theirs = band(forAge: age)
                if (order.firstIndex(of: theirs) ?? 0) > here { reasons.append(.older(theirs)) }
            }
            switch tiers[member.id] {
            case .best: reasons.append(.top)
            case .bottom: reasons.append(.bottom)
            default: break
            }
            if !reasons.isEmpty { out.append(Signal(studentId: member.id, reasons: reasons)) }
        }
        func rank(_ s: Signal) -> Int {
            if s.reasons.contains(where: { if case .older = $0 { return true } else { return false } }) { return 0 }
            return s.reasons.contains(.top) ? 1 : 2
        }
        return out.enumerated().sorted { a, b in
            rank(a.element) != rank(b.element) ? rank(a.element) < rank(b.element) : a.offset < b.offset
        }.map(\.element)
    }
}
