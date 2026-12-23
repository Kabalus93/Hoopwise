import SwiftUI

enum GuidePhaseGridWindow {
    static let id = "phasePlan"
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
        GuidePhaseGridMemory.preferred(data: data)
    }

    static func remember(_ target: GuidePhaseGridTarget) {
        GuidePhaseGridMemory.remember(target)
    }

    static func remembered() -> GuidePhaseGridTarget? {
        GuidePhaseGridMemory.remembered()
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
