import Foundation
import SwiftData
import Combine

// MARK: - A play's game footage (8 Dec 2026 — Models/JournalPlays/PlayFootage.swift)
//
// One SDDrillMedia row a play (kind "playFootage", no drill). Read into
// PlayFootageStore at launch and after every sync refresh; `setPlayClips` is
// THE writer.
extension SwiftDataManager {

    private func footageRows() -> [SDDrillMedia] {
        let kind = PlayFootage.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        // Oldest first: the first device's order leads when two rows meet.
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// Reads every play's footage into PlayFootageStore (publishing a change
    /// when it differs).
    func loadPlayFootage() {
        let records = footageRows().compactMap { PlayFootage.decode(caption: $0.caption) }
        guard records != PlayFootageStore.shared.records else { return }
        PlayFootageStore.shared.set(records)
        FilmPreviews.schedule(self)
        objectWillChange.send()
    }

    /// The footage of the play named `key` (its plan key).
    func playClips(_ key: String) -> [SessionClip] { PlayFootageStore.shared.clips(for: key) }

    /// THE writer: edits the STORED list of that play (footage added on
    /// another device is never dropped), folds a play's rows into one, and
    /// removes the row when the list is empty.
    func setPlayClips(_ key: String, _ change: (inout [SessionClip]) -> Void) {
        let rows = footageRows().filter { row in
            PlayFootage.decode(caption: row.caption).map { PlayFootage.sameKey($0.key, key) } ?? false
        }
        let stored = PlayFootage.merged(rows.compactMap { PlayFootage.decode(caption: $0.caption) })
        var clips = stored
        change(&clips)
        guard clips != stored || rows.count > 1 else { return }
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        if clips.isEmpty {
            if let row = rows.first { modelContext.delete(row) }
        } else if let row = rows.first {
            // The row keeps the key it was written with.
            let kept = PlayFootage.decode(caption: row.caption)?.key ?? key
            row.caption = PlayFootage.caption(PlayFootageRecord(key: kept, clips: clips))
            row.updatedAt = Date()
        } else {
            let row = SDDrillMedia(caption: PlayFootage.caption(PlayFootageRecord(key: key, clips: clips)))
            row.kindRaw = PlayFootage.kind
            modelContext.insert(row)
        }
        do { try modelContext.save() } catch { debugLog("❌ setPlayClips: \(error)") }
        loadPlayFootage()
    }
}
