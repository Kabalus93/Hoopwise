import Foundation
import SwiftData
import Combine
import AVFoundation
import Photos

// MARK: - Film Study (10 Dec 2026 — Models/FilmStudy.swift)
//
// One SDDrillMedia row a film (kind "studyFilm", no drill). Read into
// FilmStudyStore at launch and after every sync refresh. `setFilm` is THE
// writer of a film's record; `saveCut` writes a cut AND files it where its
// tags say — through the writers those places already have (setPlayClips,
// setDrillClips, setStudyClips, addToVaults), never around them.
extension SwiftDataManager {

    /// Every film row, the most recently written first.
    private func filmRows() -> [SDDrillMedia] {
        let kind = FilmStudy.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func filmRows(of id: UUID) -> [SDDrillMedia] {
        filmRows().filter { FilmStudy.decode(caption: $0.caption)?.id == id }
    }

    /// Reads every film into FilmStudyStore (publishing only a change).
    func loadFilms() {
        defer { FilmPreviews.schedule(self) }
        let films = FilmStudy.listed(filmRows().compactMap { FilmStudy.decode(caption: $0.caption) })
        guard films != FilmStudyStore.shared.films else { return }
        FilmStudyStore.shared.set(films)
        objectWillChange.send()
    }

    var studyFilms: [StudyFilm] { FilmStudyStore.shared.films }

    func studyFilm(_ id: UUID) -> StudyFilm? { FilmStudyStore.shared.film(id) }

    /// A new film.
    func addFilm(_ film: StudyFilm) {
        guard filmRows(of: film.id).isEmpty else { return }
        let row = SDDrillMedia(id: film.id, caption: FilmStudy.caption(film))
        row.kindRaw = FilmStudy.kind
        modelContext.insert(row)
        do { try modelContext.save() } catch { debugLog("❌ addFilm: \(error)") }
        loadFilms()
    }

    /// THE writer of a film: `change` edits the STORED record, the id is kept
    /// and a film's rows (two devices before syncing) are folded into one.
    func setFilm(_ id: UUID, _ change: (inout StudyFilm) -> Void) {
        let rows = filmRows(of: id)
        guard let row = rows.first, let stored = FilmStudy.decode(caption: row.caption) else { return }
        var film = stored
        change(&film)
        film.id = stored.id
        guard film != stored || rows.count > 1 else { return }
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        row.caption = FilmStudy.caption(film)
        row.updatedAt = Date()
        do { try modelContext.save() } catch { debugLog("❌ setFilm: \(error)") }
        loadFilms()
        // New or moved highlights want their pictures (19 Dec 2026).
        if film.cuts != stored.cuts {
            scheduleHighlightFrames()
        }
    }

    /// Removes the film from Film Study. The video stays in Photos and every
    /// clip already filed stays where it is.
    func deleteFilm(_ id: UUID) {
        let rows = filmRows(of: id)
        guard !rows.isEmpty else { return }
        for row in rows { modelContext.delete(row) }
        do { try modelContext.save() } catch { debugLog("❌ deleteFilm: \(error)") }
        loadFilms()
        deleteHighlightFrames(film: id)
    }

    // MARK: Cuts and filing

    /// Saves a cut (new or changed) and files it: a linked clip on every
    /// play, drill and studied player it is tagged with (taken out of those
    /// it lost), a copy in the media of every athlete newly tagged.
    func saveCut(_ cut: FilmCut, in filmId: UUID) {
        guard let film = studyFilm(filmId) else { return }
        let old = film.cut(cut.id)
        let previousName = old?.trimmedName
        let change = FilmStudy.changes(from: old?.tags ?? [], to: cut.tags)
        // An athlete tag keeps the copy it already has.
        var saved = cut
        for i in saved.tags.indices where saved.tags[i].kind == .athlete {
            if let kept = old?.tags.first(where: { $0.sameTarget(as: saved.tags[i]) })?.copy { saved.tags[i].copy = kept }
        }
        setFilm(filmId) { $0 = FilmStudy.setting(saved, in: $0) }
        scheduleHighlightFrames()
        guard let updated = studyFilm(filmId) else { return }
        let clip = saved.clip(of: updated)
        for tag in change.removed where tag.isLinked { unfile(cut: cut.id, from: tag) }
        for tag in saved.tags where tag.isLinked { file(clip, previousName: previousName, to: tag) }
        // Linked cuts are indexed directly in AthleteVideoLibrary and synced by FilmPreviews.
        guard !FilmFiles.hasLinkedSource(updated.media) else { return }
        for tag in saved.tags where tag.kind == .athlete && tag.copy == nil {
            makeCopy(of: saved, film: updated, for: tag)
        }
    }

    /// Takes the cut out of the film and out of every play, drill and studied
    /// player it was filed in. An athlete's copy stays in their media.
    func deleteCut(_ cutId: UUID, in filmId: UUID) {
        guard let cut = studyFilm(filmId)?.cut(cutId) else { return }
        for tag in cut.tags where tag.isLinked { unfile(cut: cutId, from: tag) }
        setFilm(filmId) { $0.cuts.removeAll { $0.id == cutId } }
    }

    private func file(_ clip: SessionClip, previousName: String?, to tag: FilmTag) {
        let upsert: (inout [SessionClip]) -> Void = { $0 = FilmStudy.upsert(clip, previousName: previousName, in: $0) }
        switch tag.kind {
        case .play: setPlayClips(tag.ref, upsert)
        case .drill: if let id = tag.uuid { setDrillClips(id, upsert) }
        case .study: if let id = tag.uuid, let aspect = tag.aspect { setStudyClips(player: id, aspect: aspect, upsert) }
        case .athlete: break
        }
    }

    private func unfile(cut id: UUID, from tag: FilmTag) {
        let remove: (inout [SessionClip]) -> Void = { $0 = FilmStudy.removing(cut: id, from: $0) }
        switch tag.kind {
        case .play: setPlayClips(tag.ref, remove)
        case .drill: if let drill = tag.uuid { setDrillClips(drill, remove) }
        case .study: if let player = tag.uuid, let aspect = tag.aspect { setStudyClips(player: player, aspect: aspect, remove) }
        case .athlete: break
        }
    }

    /// Exports the cut as a new video in Photos › Hoopsidian › <athlete>, files
    /// it in the athlete's media and remembers it on the tag.
    private func makeCopy(of cut: FilmCut, film: StudyFilm, for tag: FilmTag) {
        guard let athleteId = tag.uuid else { return }
        let key = FilmStudyStore.copyKey(cut: cut.id, athlete: tag.ref)
        let store = FilmStudyStore.shared
        guard !store.copying.contains(key) else { return }
        store.copying.insert(key)
        store.failed.remove(key)
        let name = students.first { $0.id == athleteId }?.name ?? tag.label
        Task { @MainActor in
            let made = await FilmCopy.make(from: film.media, start: cut.start, end: cut.end, album: name)
            store.copying.remove(key)
            guard var copy = made else {
                store.failed.insert(key)
                return
            }
            copy.takenAt = film.media.takenAt
            addToVaults([copy], studentIds: [athleteId])
            // The copy as the vault keeps it, on the tag (only while the tag
            // is still there).
            setFilm(film.id) { stored in
                guard let c = stored.cuts.firstIndex(where: { $0.id == cut.id }),
                      let t = stored.cuts[c].tags.firstIndex(where: { $0.sameTarget(as: tag) }) else { return }
                stored.cuts[c].tags[t].copy = copy
            }
        }
    }

    /// An athlete's copy made again (after one failed).
    func retryCopy(cut cutId: UUID, athlete ref: String, in filmId: UUID) {
        guard let film = studyFilm(filmId), let cut = film.cut(cutId),
              let tag = cut.tags.first(where: { $0.kind == .athlete && $0.ref == ref }), tag.copy == nil else { return }
        makeCopy(of: cut, film: film, for: tag)
    }
}

/// An athlete's copy of a cut: the part of the film exported as a new video
/// in Photos (Hoopsidian › <athlete>), the film itself untouched.
@MainActor
enum FilmCopy {
    static func make(from media: VaultPhoto, start: Double, end: Double, album: String) async -> VaultPhoto? {
        // The film from Photos or Files; the copy itself goes to Photos (an
        // athlete's media is Photos-based).
        guard await PhotoVault.requestAccess(),
              let source = await FilmFiles.video(media),
              let export = AVAssetExportSession(asset: source, presetName: AVAssetExportPresetHighestQuality) else { return nil }
        export.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                       end: CMTime(seconds: end, preferredTimescale: 600))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("film-cut-\(UUID().uuidString).mp4")
        do {
            try await export.export(to: url, as: .mp4)
        } catch {
            debugLog("🎞️ film copy export: \(error)")
            return nil
        }
        defer { try? FileManager.default.removeItem(at: url) }
        let ids = await VaultFileImport.importIntoPhotos([url])
        guard let local = ids.first else { return nil }
        PhotoVault.file(localIds: [local], inAlbumFor: album)
        return PhotoVault.entries(localIds: [local]).first
    }
}

extension SwiftDataManager {
    /// Keep a self-contained snapshot on each film so removing the first example
    /// never orphans the others, even when they came from different sessions.
    func updateTopic(_ id: UUID, review: FilmReview) {
        let ids = studyFilms.filter { film in
            film.cuts.contains { $0.review?.player == review.player && ($0.review?.topicID ?? $0.id) == id }
        }.map(\.id)
        for filmID in ids {
            setFilm(filmID) { film in
                for i in film.cuts.indices {
                    let cut = film.cuts[i]
                    guard cut.review?.player == review.player, (cut.review?.topicID ?? cut.id) == id else { continue }
                    film.cuts[i].review = review
                }
            }
        }
    }

    @discardableResult
    func saveEvidence(_ cut: FilmCut, in filmID: UUID) -> Bool {
        guard var review = cut.review, let film = studyFilm(filmID) else { return false }
        let topic = review.topicID ?? cut.id
        if film.cuts.contains(where: {
            $0.id != cut.id && $0.review?.player == review.player && ($0.review?.topicID ?? $0.id) == topic
                && abs($0.start - cut.start) < 0.001 && abs($0.end - cut.end) < 0.001
        }) { return true }
        review.topicID = topic
        var item = cut
        item.review = review
        saveCut(item, in: filmID)
        guard studyFilm(filmID)?.cut(item.id)?.review == review else { return false }
        updateTopic(topic, review: review)
        return true
    }
}
