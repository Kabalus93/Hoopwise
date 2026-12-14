import SwiftUI

// A REEL in its own window (SPEC.md §4.12; LEDGER FLM-050…097): the editor
// the iPad uses (Shared/Film/ReelEditorViews.swift — picture with drawings,
// transport, the inspector for what is selected, the timeline Moments · Draw ·
// Film · Voice, mark-up over the paused picture, voice-over, export, send),
// sized to the window. Cutting a clip opens the film's own window.

struct ReelTarget: Codable, Hashable {
    var reel: UUID
}

struct ReelEditorWindow: View {
    static let id = "reelEditor"
    @EnvironmentObject private var data: DataManager
    let target: ReelTarget

    var body: some View {
        NavigationStack {
            ReelEditorScreen(reelId: target.reel)
        }
        .frame(minWidth: 1100, minHeight: 760)
    }
}
