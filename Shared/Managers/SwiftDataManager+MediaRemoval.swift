import Foundation

// MARK: - Taking media back out (18 Dec 2026 — Models/MediaRemoval.swift)
//
// Every removal goes through the existing writers (setVault, setClips,
// hideHighlight / setFilm, updateSessionGame) and hands back how to undo it.
// Nothing is deleted from Photos.
extension SwiftDataManager {

    /// What a removal took, so Undo can put it back.
    struct MediaUndo {
        var vault: [(student: UUID, entries: [VaultPhoto])] = []
        /// Entries a move added to other athletes (Undo takes them off again).
        var moved: [(student: UUID, entries: Set<UUID>)] = []
        var clips: [(owner: ClipOwner, removed: [MediaRemoval.IndexedClip])] = []
        var cuts: [(film: UUID, cut: FilmCut)] = []
        /// Games whose stats went: the game before and after.
        var games: [(session: UUID, before: SessionGame, after: SessionGame)] = []
        var isEmpty: Bool { vault.isEmpty && moved.isEmpty && clips.isEmpty && cuts.isEmpty && games.isEmpty }
    }

    // MARK: Athletes' media

    /// Takes entries out of an athlete's media; returns what went.
    @discardableResult
    func removeFromVault(studentId: UUID, entries ids: Set<UUID>) -> [VaultPhoto] {
        guard let vault = students.first(where: { $0.id == studentId })?.mediaAssets.vault else { return [] }
        let removed = MediaRemoval.removing(ids, from: vault).removed
        guard !removed.isEmpty else { return [] }
        setVault(studentId: studentId) { $0 = MediaRemoval.removing(ids, from: $0).kept }
        return removed
    }

    /// Files entries under other athletes and takes them off this one.
    func moveVaultEntries(_ ids: Set<UUID>, from source: UUID, to targets: [UUID]) -> MediaUndo {
        var undo = MediaUndo()
        guard let vault = students.first(where: { $0.id == source })?.mediaAssets.vault else { return undo }
        let picked = vault.filter { ids.contains($0.id) }
        guard !picked.isEmpty else { return undo }
        for target in targets where target != source {
            let before = Set(students.first { $0.id == target }?.mediaAssets.vault.map(\.id) ?? [])
            setVault(studentId: target) { $0 = MediaRemoval.adding(picked, to: $0) }
            let after = Set(students.first { $0.id == target }?.mediaAssets.vault.map(\.id) ?? [])
            let added = after.subtracting(before)
            if !added.isEmpty { undo.moved.append((target, added)) }
        }
        let removed = removeFromVault(studentId: source, entries: ids)
        if !removed.isEmpty { undo.vault.append((source, removed)) }
        // The athletes' Photos albums follow.
        for target in targets {
            if let name = students.first(where: { $0.id == target })?.primaryDisplayName {
                PhotoVault.file(localIds: picked.map(\.localId), inAlbumFor: name)
            }
        }
        return undo
    }

    // MARK: Clips

    @discardableResult
    func removeClips(_ ids: Set<UUID>, of owner: ClipOwner) -> [MediaRemoval.IndexedClip] {
        let removed = MediaRemoval.removing(clips: ids, from: clips(of: owner)).removed
        guard !removed.isEmpty else { return [] }
        setClips(of: owner) { $0 = MediaRemoval.removing(clips: ids, from: $0).kept }
        return removed
    }

    // MARK: Highlights

    /// The stats behind these highlights (what "also remove the stats"
    /// would take out), counted once.
    func highlightStats(keys: Set<String>, session sessionId: UUID) -> [GameFilmEvent] {
        var seen = Set<String>()
        var out: [GameFilmEvent] = []
        for play in gamePlays(ofSession: sessionId) where keys.contains(play.key) {
            guard let film = studyFilm(play.chosen.filmId) else { continue }
            for event in GameHighlights.stats(of: play.chosen.cut, in: film, games: games(of: film))
            where seen.insert(event.key).inserted {
                out.append(event)
            }
        }
        return out
    }

    /// Takes highlights out of every angle of a session's film. With
    /// `alsoStats`, the stats they were cut for are taken back too (the
    /// coach asked); by default the stats stay.
    func removeHighlights(keys: Set<String>, session sessionId: UUID, alsoStats: Bool) -> MediaUndo {
        var undo = MediaUndo()
        let plays = gamePlays(ofSession: sessionId).filter { keys.contains($0.key) }
        guard !plays.isEmpty else { return undo }
        let statKeys = alsoStats ? Set(highlightStats(keys: keys, session: sessionId).map(\.key)) : []
        for play in plays {
            for angle in play.angles {
                undo.cuts.append((angle.filmId, angle.cut))
                hideHighlight(cut: angle.cut.id, in: angle.filmId)
            }
        }
        if !statKeys.isEmpty, let session = sessionEvents.first(where: { $0.id == sessionId }) {
            for game in session.games {
                var changed = game
                guard changed.removeEvents(keys: statKeys) else { continue }
                updateSessionGame(inSessionId: sessionId, game: changed)
                undo.games.append((sessionId, game, changed))
            }
            for film in gameAngles(ofSession: sessionId) { reconcileHighlights(film: film.id) }
        }
        return undo
    }

    // MARK: A selection

    /// Removes everything picked; one Undo for all of it.
    func remove(_ picks: Set<MediaPick>, alsoStats: Bool = false) -> MediaUndo {
        var undo = MediaUndo()
        var vault: [UUID: Set<UUID>] = [:]
        var clipIds: [ClipOwner: Set<UUID>] = [:]
        var highlights: [UUID: Set<String>] = [:]
        for pick in picks {
            switch pick {
            case .vault(let student, let entry): vault[student, default: []].insert(entry)
            case .clip(let owner, let clip): clipIds[owner, default: []].insert(clip)
            case .highlight(let session, let key): highlights[session, default: []].insert(key)
            }
        }
        for (student, ids) in vault {
            let removed = removeFromVault(studentId: student, entries: ids)
            if !removed.isEmpty { undo.vault.append((student, removed)) }
        }
        for (owner, ids) in clipIds {
            let removed = removeClips(ids, of: owner)
            if !removed.isEmpty { undo.clips.append((owner, removed)) }
        }
        for (session, keys) in highlights {
            let done = removeHighlights(keys: keys, session: session, alsoStats: alsoStats)
            undo.cuts += done.cuts
            undo.games += done.games
        }
        return undo
    }

    /// Puts back what a removal took. A game changed since the removal is
    /// left as it is (its stats are not rewound over newer ones).
    func undo(_ undo: MediaUndo) {
        for (student, entries) in undo.vault {
            setVault(studentId: student) { $0 = MediaRemoval.restoring(entries, into: $0) }
        }
        for (student, ids) in undo.moved {
            setVault(studentId: student) { $0.removeAll { ids.contains($0.id) } }
        }
        for (owner, removed) in undo.clips {
            setClips(of: owner) { $0 = MediaRemoval.restoring(clips: removed, into: $0) }
        }
        for (session, before, after) in undo.games {
            let current = sessionEvents.first { $0.id == session }?.games.first { $0.id == before.id }
            if current == after { updateSessionGame(inSessionId: session, game: before) }
        }
        let byFilm = Dictionary(grouping: undo.cuts, by: \.film)
        for (filmId, items) in byFilm {
            let keys = Set(items.compactMap(\.cut.event))
            setFilm(filmId) { film in
                if var hidden = film.game?.hidden {
                    hidden.removeAll { keys.contains($0) }
                    film.game?.hidden = hidden.isEmpty ? nil : hidden
                }
                for item in items where film.cut(item.cut.id) == nil { film.cuts.append(item.cut) }
                film.cuts.sort { $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start < $1.start }
            }
            reconcileHighlights(film: filmId)
        }
    }
}
