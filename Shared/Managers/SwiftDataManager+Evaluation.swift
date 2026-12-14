import Foundation

extension SwiftDataManager {
    /// THE save of a coach's evaluation (both apps; lifted from the iPhone's
    /// evaluation card, 14 Dec 2026): the edited ratings, with the one they
    /// replace kept in the history. An athlete with no player record yet gets
    /// one. Every rating here was set skill by skill (`swept`).
    func saveEvaluation(_ edited: SkillsEvaluation, for studentId: UUID) {
        let existing = player(for: studentId)
        var updated = existing ?? Player(studentId: studentId)
        var skills = edited
        skills.swept = true
        skills.recordEvaluation(replacing: updated.skills)
        updated.skills = skills
        updated.updatedAt = Date()
        if existing == nil { addPlayer(updated) } else { updatePlayer(updated) }
    }
}
