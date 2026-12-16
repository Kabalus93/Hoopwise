import Foundation
import SwiftData
import Combine

// MARK: - The coach's changes to the Guide's weekly sheet (16 Dec 2026 —
// Models/Guide/GuideWeeklyEdits.swift)
//
// One SDDrillMedia row (kind "guideWeekly", no drill). Read into
// GuideWeeklyEditStore at launch and after every sync refresh;
// `setGuideWeeklyEdit` is THE writer.
extension SwiftDataManager {

    private func guideWeeklyRows() -> [SDDrillMedia] {
        let kind = GuideWeeklyEdits.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// Reads the changes into GuideWeeklyEditStore (publishing when they differ).
    func loadGuideWeeklyEdits() {
        let edits = GuideWeeklyEdits.merged(guideWeeklyRows().compactMap { GuideWeeklyEdits.decode(caption: $0.caption) })
        guard edits != GuideWeeklyEditStore.shared.edits else { return }
        GuideWeeklyEditStore.shared.set(edits)
        objectWillChange.send()
    }

    /// THE writer: sets one place's change (`.guide` = back to the Guide's)
    /// on the STORED changes, folding every row into one.
    func setGuideWeeklyEdit(_ place: String, _ replacement: GuideWeeklyReplacement) {
        let rows = guideWeeklyRows()
        var edits = GuideWeeklyEdits.merged(rows.compactMap { GuideWeeklyEdits.decode(caption: $0.caption) })
        var r = replacement
        r.editedAt = Date()
        edits[place] = r
        let caption = GuideWeeklyEdits.caption(GuideWeeklyEditsRecord(edits: edits))
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        if let row = rows.first {
            row.caption = caption
            row.updatedAt = Date()
        } else {
            let row = SDDrillMedia(caption: caption)
            row.kindRaw = GuideWeeklyEdits.kind
            modelContext.insert(row)
        }
        do { try modelContext.save() } catch { debugLog("❌ setGuideWeeklyEdit: \(error)") }
        loadGuideWeeklyEdits()
    }
}
