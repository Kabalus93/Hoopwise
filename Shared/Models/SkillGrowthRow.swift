import Foundation

// Lifted from Hoopwise/Views/Components/SkillGrowthCard.swift (14 Dec 2026) so
// the native Mac app reads skill growth the same way. Unchanged.

/// One skill's path, pure — also what the progress report prints.
nonisolated struct SkillGrowthRow: Identifiable, Hashable, Sendable {
    let axis: DrillAttribute
    let first: Int
    let now: Int
    let ratings: [Int]
    var id: String { axis.rawValue }
    var change: Int { now - first }

    /// Every skill rated at both ends, biggest gain first (ties in the
    /// octagon's order).
    static func rows(_ skills: SkillsEvaluation) -> [SkillGrowthRow] {
        guard skills.baseline != nil else { return [] }
        return DrillAttribute.allCases.compactMap { axis -> SkillGrowthRow? in
            let series = skills.series(axis).map(\.rating)
            guard let first = series.first, let now = skills.rating(axis), series.count >= 2 else { return nil }
            return SkillGrowthRow(axis: axis, first: first, now: now, ratings: series)
        }
    }
}
