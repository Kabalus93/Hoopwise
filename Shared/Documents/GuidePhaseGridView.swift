import SwiftUI

// The phase grid on screen (22 Dec 2026). Mac and iPad share GuidePhaseGridPlanner.

struct GuidePhaseGridTarget: Hashable, Identifiable, Codable {
    var age: String
    var track: String
    var phase: Int
    var programId: UUID?
    var id: String { "\(programId?.uuidString ?? "guide")|\(age)|\(track)|\(phase)" }
}

/// The phase the Guide opens on: the last one planned, else a class that follows the Guide, else U10 C.
enum GuidePhaseGridMemory {
    private static let key = "guide.phaseGrid.lastTarget"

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
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func remembered() -> GuidePhaseGridTarget? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(GuidePhaseGridTarget.self, from: data)
    }
}

/// Hub and the Mac Guide place open here: the phase grid.
struct GuideLandingScreen: View {
    @EnvironmentObject private var data: DataManager

    var body: some View {
        GuidePhaseGridScreen(target: GuidePhaseGridMemory.preferred(data: data), embedded: true)
    }
}

struct GuidePhaseGridScreen: View {
    @Environment(\.dismiss) private var dismiss
    let target: GuidePhaseGridTarget
    var embedded: Bool = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Group {
            if embedded {
                GuidePhaseGridPlanner(target: target, embedded: true)
            } else {
                NavigationStack {
                    GuidePhaseGridPlanner(target: target)
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(zh ? "完成" : "Done") { dismiss() }
                            }
                        }
                }
            }
        }
        .accessibilityIdentifier("phaseGrid.screen")
    }
}

extension View {
    /// Opens the phase plan. On iPad regular width it is a full-screen page so
    /// the grid, Language, and every session column stay on screen. Compact
    /// width keeps the sheet.
    func presentingPhaseGrid(isPresented: Binding<Bool>, target: GuidePhaseGridTarget?) -> some View {
        modifier(PhaseGridPresentation(isPresented: isPresented, target: target))
    }
}

private struct PhaseGridPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let target: GuidePhaseGridTarget?
    @EnvironmentObject private var data: DataManager
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var usesFullScreen: Bool {
        #if os(iOS)
        // nil is treated as full screen: the first frame of a cover can
        // arrive before the size class is resolved, and a sheet would stick.
        sizeClass != .compact
        #else
        false
        #endif
    }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(
                get: { isPresented && !usesFullScreen },
                set: { if !$0 { isPresented = false } }
            )) {
                screen
                    #if os(iOS)
                    .presentationSizing(.page)
                    #endif
            }
            #if os(iOS)
            .fullScreenCover(isPresented: Binding(
                get: { isPresented && usesFullScreen },
                set: { if !$0 { isPresented = false } }
            )) {
                screen
            }
            #endif
    }

    @ViewBuilder
    private var screen: some View {
        if let target {
            GuidePhaseGridScreen(target: target)
                .environmentObject(data)
        }
    }
}
