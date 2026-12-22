import SwiftUI

enum GuidePhaseGridWindow {
    static let id = "phasePlan"
    private static let memoryKey = "guide.phaseGrid.lastTarget"

    @MainActor
    static func open(_ target: GuidePhaseGridTarget) {
        remember(target)
        NotificationCenter.default.post(name: .macOpenPhasePlan, object: target)
    }

    @MainActor
    static func openPreferred(data: DataManager) {
        open(preferred(data: data))
    }

    @MainActor
    static func preferred(data: DataManager) -> GuidePhaseGridTarget {
        if let stored = remembered(), Guide.shared.pathway(age: stored.age, track: stored.track) != nil {
            if stored.programId == nil || data.programs.contains(where: { $0.id == stored.programId }) {
                return stored
            }
        }
        if let program = data.programs.first(where: { $0.skillTargets?.guide != nil }),
           let guide = program.skillTargets?.guide {
            return GuidePhaseGridTarget(age: guide.age, track: guide.track, phase: guide.phase, programId: program.id)
        }
        if Guide.shared.pathway(age: "U10", track: "C") != nil {
            return GuidePhaseGridTarget(age: "U10", track: "C", phase: 1, programId: nil)
        }
        let path = Guide.shared.pathways.first
        return GuidePhaseGridTarget(age: path?.age ?? "U10", track: path?.track ?? "C", phase: 1, programId: nil)
    }

    static func remember(_ target: GuidePhaseGridTarget) {
        if let data = try? JSONEncoder().encode(target) {
            UserDefaults.standard.set(data, forKey: memoryKey)
        }
    }

    static func remembered() -> GuidePhaseGridTarget? {
        guard let data = UserDefaults.standard.data(forKey: memoryKey) else { return nil }
        return try? JSONDecoder().decode(GuidePhaseGridTarget.self, from: data)
    }
}

/// The phase-plan window. Planning itself is `GuidePhaseGridPlanner`, shared with the iPad.
struct GuidePhaseGridMac: View {
    static let id = GuidePhaseGridWindow.id
    let target: GuidePhaseGridTarget

    var body: some View {
        GuidePhaseGridPlanner(target: target)
    }
}
