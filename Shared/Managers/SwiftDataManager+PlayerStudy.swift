import Foundation
import SwiftData
import Combine

// MARK: - Player Study (9 Dec 2026 — Models/PlayerStudy.swift)
//
// One SDDrillMedia row a studied player (kind "playerStudy", no drill). Read
// into PlayerStudyStore at launch and after every sync refresh;
// `setStudyPlayer` is THE writer of a player's record and `setStudyClips` the
// writer of one aspect's clips (through it).
extension SwiftDataManager {

    /// Every study row, the most recently written first.
    private func studyRows() -> [SDDrillMedia] {
        let kind = PlayerStudy.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    /// The rows of one player, the most recently written first (two only when
    /// two devices wrote the same new player before syncing).
    private func studyRows(of id: UUID) -> [SDDrillMedia] {
        studyRows().filter { PlayerStudy.decode(caption: $0.caption)?.id == id }
    }

    /// Reads every studied player into PlayerStudyStore (publishing a change
    /// when something differs).
    func loadPlayerStudy() {
        var records: [StudyPlayer] = []
        var portraits: [UUID: Data] = [:]
        for row in studyRows() {
            guard let player = PlayerStudy.decode(caption: row.caption) else { continue }
            // The newest row of a player leads, its portrait with it.
            if !records.contains(where: { $0.id == player.id }),
               let face = PlayerStudy.decodePortrait(row.remoteURL) {
                portraits[player.id] = face
            }
            records.append(player)
        }
        let players = PlayerStudy.listed(records)
        let store = PlayerStudyStore.shared
        guard players != store.players || portraits != store.portraits else { return }
        store.set(players, portraits: portraits)
        FilmPreviews.schedule(self)
        objectWillChange.send()
    }

    /// The studied players, by name.
    var studyPlayers: [StudyPlayer] { PlayerStudyStore.shared.players }

    func studyPlayer(_ id: UUID) -> StudyPlayer? { PlayerStudyStore.shared.player(id) }

    /// A new studied player (with a portrait already prepared, when there is
    /// one — `PlayerStudy.preparedPortrait`).
    func addStudyPlayer(_ player: StudyPlayer, portrait: Data? = nil) {
        guard studyRows(of: player.id).isEmpty else { return }
        let row = SDDrillMedia(id: player.id, remoteURL: PlayerStudy.storedPortrait(portrait),
                               caption: PlayerStudy.caption(player))
        row.kindRaw = PlayerStudy.kind
        modelContext.insert(row)
        do { try modelContext.save() } catch { debugLog("❌ addStudyPlayer: \(error)") }
        loadPlayerStudy()
    }

    /// THE writer of a studied player: `change` edits the STORED record (what
    /// another device added since this page opened is never dropped), and a
    /// player's rows are folded into one.
    func setStudyPlayer(_ id: UUID, _ change: (inout StudyPlayer) -> Void) {
        let rows = studyRows(of: id)
        guard let row = rows.first, let stored = PlayerStudy.decode(caption: row.caption) else { return }
        var player = stored
        change(&player)
        // A player keeps its identity whatever the change did.
        player.id = stored.id
        guard player != stored || rows.count > 1 else { return }
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        row.caption = PlayerStudy.caption(player)
        row.updatedAt = Date()
        do { try modelContext.save() } catch { debugLog("❌ setStudyPlayer: \(error)") }
        loadPlayerStudy()
    }

    /// The player's portrait (a prepared JPEG), or none.
    func setStudyPortrait(_ id: UUID, _ jpeg: Data?) {
        guard let row = studyRows(of: id).first else { return }
        let stored = PlayerStudy.storedPortrait(jpeg)
        guard row.remoteURL != stored else { return }
        row.remoteURL = stored
        row.updatedAt = Date()
        do { try modelContext.save() } catch { debugLog("❌ setStudyPortrait: \(error)") }
        loadPlayerStudy()
    }

    /// Removes the player with their aspects, cues and the list of their
    /// clips. The footage stays in Photos.
    func deleteStudyPlayer(_ id: UUID) {
        let rows = studyRows(of: id)
        guard !rows.isEmpty else { return }
        for row in rows { modelContext.delete(row) }
        do { try modelContext.save() } catch { debugLog("❌ deleteStudyPlayer: \(error)") }
        loadPlayerStudy()
    }

    /// The clips of one aspect of a studied player.
    func studyClips(player: UUID, aspect: UUID) -> [SessionClip] {
        PlayerStudyStore.shared.clips(player: player, aspect: aspect)
    }

    /// The writer of one aspect's clips — what the clips card and the viewer
    /// call (`ClipOwner.study`).
    func setStudyClips(player: UUID, aspect: UUID, _ change: (inout [SessionClip]) -> Void) {
        setStudyPlayer(player) { record in
            guard let i = record.aspects.firstIndex(where: { $0.id == aspect }) else { return }
            change(&record.aspects[i].clips)
        }
    }
}
