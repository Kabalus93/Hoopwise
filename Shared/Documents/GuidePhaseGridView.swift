import SwiftUI

// The phase grid on screen (22 Dec 2026). Mac and iPad share GuidePhaseGridPlanner.

struct GuidePhaseGridTarget: Hashable, Identifiable, Codable {
    var age: String
    var track: String
    var phase: Int
    var programId: UUID?
    var id: String { "\(programId?.uuidString ?? "guide")|\(age)|\(track)|\(phase)" }
}

struct GuidePhaseGridScreen: View {
    @Environment(\.dismiss) private var dismiss
    let target: GuidePhaseGridTarget
    var embedded: Bool = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Group {
            if embedded {
                GuidePhaseGridPlanner(target: target)
            } else {
                NavigationStack {
                    GuidePhaseGridPlanner(target: target)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(zh ? "完成" : "Done") { dismiss() }
                            }
                        }
                }
            }
        }
        #if os(iOS)
        .presentationSizing(.page)
        #endif
        .accessibilityIdentifier("phaseGrid.screen")
    }
}
