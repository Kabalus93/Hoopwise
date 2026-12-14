import Foundation

/// A class's training level 1–5 in words (both apps; lifted from the iPhone's
/// ProgramLevelCard and CyclePlannerSheet, which call it). The plan generator
/// reads the level to choose which library ages a session draws from.
enum TrainingLevel {
    static func name(_ level: Int, chinese: Bool) -> String {
        switch level {
        case 1: return chinese ? "打基础" : "Foundations"
        case 2: return chinese ? "发展中" : "Developing"
        case 4: return chinese ? "进阶" : "Advanced"
        case 5: return chinese ? "精英" : "Elite"
        default: return chinese ? "符合年龄" : "On age"
        }
    }

    /// "Draws on U10, U8" — the library ages a level reads, most first.
    static func window(_ level: Int, ageGroup: AgeGroup, chinese: Bool) -> String {
        let age = DrillPlanGenerator.libraryAge(for: ageGroup)
        let ages = DrillPlanGenerator.ageWeights(age: age, level: level)
            .sorted { $0.value > $1.value }.map(\.key.rawValue)
        return (chinese ? "取材 " : "Draws on ") + ages.joined(separator: ", ")
    }

    /// What a cycle planned at this level takes its phases from.
    static func cycleFootnote(_ level: Int, ageGroup: AgeGroup, chinese: Bool) -> String {
        let age = ageGroup.rawValue
        switch level {
        case 4...5: return chinese ? "高于 \(age) 的水平：采用更高年龄段的阶段安排和训练。" : "Above \(age): phases and activities from the next age group up."
        case ...1: return chinese ? "打基础：采用更低年龄段的阶段安排。" : "Foundations: phases from the age group below."
        default: return chinese ? "按 \(age) 年龄段安排。" : "Phases for \(age)."
        }
    }
}
