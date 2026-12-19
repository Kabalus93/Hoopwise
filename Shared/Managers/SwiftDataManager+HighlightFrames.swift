import Foundation
import SwiftData

// MARK: - Highlight frames (19 Dec 2026 — Models/HighlightFrames.swift)
//
// One SDDrillMedia row a film (kind "studyFilmFrames", no drill). Read into
// HighlightFrameStore at launch and after every sync refresh;
// `addHighlightFrames` is THE writer. `scheduleHighlightFrames` takes the
// pictures this device can take (its own footage only) once things are quiet.
extension SwiftDataManager {

    /// Every frames row, the most recently written first.
    private func frameRows() -> [SDDrillMedia] {
        let kind = HighlightFrames.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func frameRows(of film: UUID) -> [SDDrillMedia] {
        frameRows().filter { HighlightFrames.decode(caption: $0.caption)?.film == film }
    }

    /// Reads every film's frames into HighlightFrameStore (an unchanged store is not read again).
    func loadHighlightFrames() {
        let rows = frameRows()
        let stamps = Dictionary(rows.map { ($0.id, $0.updatedAt) }, uniquingKeysWith: { max($0, $1) })
        let store = HighlightFrameStore.shared
        guard stamps != store.stamps else { return }
        store.stamps = stamps
        store.set(HighlightFrames.merged(rows.compactMap { HighlightFrames.decode(caption: $0.caption) }))
    }

    /// THE writer: adds pictures to a film's stored ones, keeps only cuts the
    /// film still has (within the row's budget) and folds a film's rows
    /// (two devices before syncing) into one.
    func addHighlightFrames(_ new: [UUID: HighlightFrame], film filmId: UUID) {
        guard let film = studyFilm(filmId) else { return }
        let rows = frameRows(of: filmId)
        var frames = HighlightFrames.merged(rows.compactMap { HighlightFrames.decode(caption: $0.caption) })[filmId] ?? [:]
        for (cut, frame) in new { frames[cut] = frame }
        let set = HighlightFrameSet(film: filmId, frames: HighlightFrames.kept(frames, film: film))
        if let row = rows.first {
            guard HighlightFrames.decode(caption: row.caption) != set || rows.count > 1 else { return }
            for extra in rows.dropFirst() { modelContext.delete(extra) }
            row.caption = HighlightFrames.caption(set)
            row.updatedAt = Date()
        } else {
            guard !set.frames.isEmpty else { return }
            let row = SDDrillMedia(caption: HighlightFrames.caption(set))
            row.kindRaw = HighlightFrames.kind
            modelContext.insert(row)
        }
        do { try modelContext.save() } catch { debugLog("❌ addHighlightFrames: \(error)") }
        loadHighlightFrames()
    }

    /// The film left Film Study: its pictures go with it.
    func deleteHighlightFrames(film filmId: UUID) {
        let rows = frameRows(of: filmId)
        guard !rows.isEmpty else { return }
        for row in rows { modelContext.delete(row) }
        do { try modelContext.save() } catch { debugLog("❌ deleteHighlightFrames: \(error)") }
        loadHighlightFrames()
    }

    /// Takes the pictures still missing from the game films this device
    /// holds, once things are quiet.
    func scheduleHighlightFrames() {
        guard !isEphemeralTestInstance else { return }
        HighlightFrameJob.shared.schedule { [weak self] in await self?.makeHighlightFrames() }
    }

    /// The film just reached this device (a screen opened it): its pictures
    /// can be taken now.
    func highlightFootageArrived(film id: UUID) {
        HighlightFrameJob.shared.arrived(id)
        guard let film = studyFilm(id),
              !HighlightFrames.needed(film, have: HighlightFrameStore.shared.frames(of: id)).isEmpty else { return }
        scheduleHighlightFrames()
    }

    private func makeHighlightFrames() async {
        let job = HighlightFrameJob.shared
        // Every film (19 Dec 2026): a clip cut by hand gets its picture too.
        for film in studyFilms where !film.cuts.isEmpty {
            // Read again: an earlier film's writing may have taken a while.
            guard let current = studyFilm(film.id) else { continue }
            let wanted = HighlightFrames.needed(current, have: HighlightFrameStore.shared.frames(of: current.id))
                .map { (cut: $0.id, time: HighlightFrames.time(of: $0, in: current)) }
                .filter { !job.failed.contains(HighlightFrameJob.failKey($0.cut, $0.time)) }
            guard !wanted.isEmpty, job.mayTry(current.id) else { continue }
            guard let asset = await HighlightFrameMaker.localVideo(current.media) else {
                job.markNotHere(current.id)
                continue
            }
            let made = await HighlightFrameMaker.frames(from: asset, at: wanted)
            for item in wanted where made[item.cut] == nil {
                job.failed.insert(HighlightFrameJob.failKey(item.cut, item.time))
            }
            debugLog("🖼️ highlight frames \(current.title): \(made.count) of \(wanted.count)")
            if !made.isEmpty { addHighlightFrames(made, film: current.id) }
        }
    }
}
