import SwiftUI

// Small play views both apps draw the same way (moved from Hoopwise/Views/
// Plays/JournalPlaysScreen.swift and JournalPlayEditors.swift, 14 Dec 2026):
// a play's contents line, its thumbnail, and the kind and court pickers.

/// "3 steps · 2 wrinkles · 2 variations".
struct JournalPlayContents: View {
    let play: JournalPlay

    var body: some View {
        let steps = play.conceptPart?.sortedSteps.count ?? 0
        let wrinkles = play.parts(.wrinkle).count
        let variations = play.parts(.variation).count
        // Game footage filed on the play (PlayFootage.swift).
        let clips = PlayFootageStore.shared.clips(for: play.planRef.key).count
        let parts: [Text] = [
            JText("\(steps) steps"),
            wrinkles > 0 ? JText("\(wrinkles) wrinkles") : nil,
            variations > 0 ? JText("\(variations) variations") : nil,
            clips > 0 ? Text(Image(systemName: "film")) + Text(verbatim: " \(clips)") : nil,
        ].compactMap { $0 }
        return parts.dropFirst().reduce(parts[0]) { line, part in line + Text(verbatim: " · ") + part }
    }
}

/// A diagram on its own white panel, like a figure in the game plan.
struct JournalPlayThumbnail: View {
    let diagram: JournalPlayDiagram?
    let court: JournalCourtKind
    var width: CGFloat = 84
    var height: CGFloat = 72

    var body: some View {
        JournalPlayDiagramView(diagram: diagram ?? JournalPlayDiagram(), court: court, compact: true)
            .padding(2)
            .frame(width: width, height: height)
            .background(JPalette.courtTile, in: .rect(cornerRadius: JRadius.tile - 4))
    }
}

/// What a play does: every kind, under its group's name where a group has
/// several.
struct JournalPlayCategoryPicker: View {
    @Binding var selection: JournalPlayCategory

    var body: some View {
        Picker(selection: $selection) {
            ForEach(JournalPlayGroup.allCases) { group in
                if group.kinds.count > 1 {
                    Section {
                        ForEach(group.kinds) { kind in
                            JText(kind.label).tag(kind)
                        }
                    } header: {
                        JText(group.title)
                    }
                } else if let kind = group.kinds.first {
                    JText(kind.label).tag(kind)
                }
            }
        } label: {
            JText("What it does")
        }
        .accessibilityIdentifier("plays.kindPicker")
    }
}

struct JournalPlayCourtPicker: View {
    @Binding var selection: JournalCourtKind

    var body: some View {
        Picker(selection: $selection) {
            ForEach(JournalCourtKind.allCases) { court in
                JText(court.label).tag(court)
            }
        } label: {
            JText("Court")
        }
    }
}
