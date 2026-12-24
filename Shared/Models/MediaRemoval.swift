import Foundation

// TAKING MEDIA BACK OUT (18 Dec 2026, Luther: "I still lack the ability to
// delete from hoopwise footage … it feels like once added it's sealed in. I
// can only do it one media at the time"). Pure: what a removal takes and how
// it is put back. REMOVE NEVER DELETES FROM PHOTOS — the footage stays in the
// library; Hoopsidian only forgets it (his answer: "remove"). A highlight's
// STAT is left alone unless the coach asks for it to go too (the default
// keeps it — GameHighlights.stats says which stats a highlight stands for).

/// One thing picked on a media page.
nonisolated enum MediaPick: Hashable, Sendable {
    /// A photo or video in an athlete's media.
    case vault(student: UUID, entry: UUID)
    /// A clip of a session, drill, play or studied player.
    case clip(owner: ClipOwner, clip: UUID)
    /// A game-film highlight (a play, every angle) of a session, by its key.
    case highlight(session: UUID, key: String)

    var isHighlight: Bool { if case .highlight = self { return true } else { return false } }
    var isVault: Bool { if case .vault = self { return true } else { return false } }
}

nonisolated enum MediaRemoval {

    // MARK: An athlete's media

    /// The vault without the entries named; what went, in the vault's order.
    static func removing(_ ids: Set<UUID>, from vault: [VaultPhoto]) -> (kept: [VaultPhoto], removed: [VaultPhoto]) {
        var kept: [VaultPhoto] = [], removed: [VaultPhoto] = []
        for entry in vault {
            if ids.contains(entry.id) { removed.append(entry) } else { kept.append(entry) }
        }
        return (kept, removed)
    }

    /// Puts removed entries back (Undo): never twice — an entry already there
    /// by id or by the same Photos asset is left out.
    static func restoring(_ removed: [VaultPhoto], into vault: [VaultPhoto]) -> [VaultPhoto] {
        var out = vault
        for entry in removed where !out.contains(where: { $0.id == entry.id || $0.sameAsset(as: entry) }) {
            out.append(entry)
        }
        return out
    }

    /// Entries filed to another athlete: the same photo, a new id, the
    /// session and face kept; an athlete who already has it gets nothing.
    static func adding(_ entries: [VaultPhoto], to vault: [VaultPhoto]) -> [VaultPhoto] {
        var out = vault
        for entry in entries where !out.contains(where: { $0.sameAsset(as: entry) }) {
            var copy = entry
            copy.id = UUID()
            // A face found for one athlete is not the next one's.
            copy.face = nil
            copy.facesChecked = nil
            out.append(copy)
        }
        return out
    }

    /// The vault in the groups the media page shows: one per session it was
    /// filed from (newest session first), then what was added by hand.
    struct VaultGroup: Hashable, Identifiable {
        /// nil = added by hand (or the session is gone).
        let sessionId: UUID?
        let entries: [VaultPhoto]
        var id: String { sessionId?.uuidString ?? "byHand" }
    }

    static func groups(_ vault: [VaultPhoto], sessionDate: (UUID) -> Date?) -> [VaultGroup] {
        var bySession: [UUID: [VaultPhoto]] = [:]
        var byHand: [VaultPhoto] = []
        for entry in vault {
            if let id = entry.sessionId, sessionDate(id) != nil {
                bySession[id, default: []].append(entry)
            } else {
                byHand.append(entry)
            }
        }
        var out = bySession
            .map { VaultGroup(sessionId: $0.key, entries: VaultPhoto.ordered($0.value)) }
            .sorted { (sessionDate($0.sessionId!) ?? .distantPast, $0.id) > (sessionDate($1.sessionId!) ?? .distantPast, $1.id) }
        if !byHand.isEmpty { out.append(VaultGroup(sessionId: nil, entries: VaultPhoto.ordered(byHand))) }
        return out
    }

    // MARK: Clips

    /// The clips without the ones named, and each removed clip with the
    /// place it held (Undo puts it back there).
    static func removing(clips ids: Set<UUID>, from list: [SessionClip]) -> (kept: [SessionClip], removed: [IndexedClip]) {
        var kept: [SessionClip] = [], removed: [IndexedClip] = []
        for (i, clip) in list.enumerated() {
            if ids.contains(clip.id) { removed.append(IndexedClip(index: i, clip: clip)) } else { kept.append(clip) }
        }
        return (kept, removed)
    }

    struct IndexedClip: Hashable, Sendable {
        let index: Int
        let clip: SessionClip
    }

    /// Removed clips back where they were (as near as the list now allows);
    /// a clip already there (same id or asset) is not added twice.
    static func restoring(clips removed: [IndexedClip], into list: [SessionClip]) -> [SessionClip] {
        var out = list
        for item in removed.sorted(by: { $0.index < $1.index })
        where !out.contains(where: { $0.id == item.clip.id || $0.media.sameAsset(as: item.clip.media) }) {
            out.insert(item.clip, at: min(max(0, item.index), out.count))
        }
        return out
    }

    // MARK: Words

    /// "12 photos and videos", "1 highlight", "3 clips".
    static func count(_ n: Int, of kind: Kind, chinese: Bool) -> String {
        if chinese {
            switch kind {
            case .media: return "\(n) 个照片和视频"
            case .clips: return "\(n) 个片段"
            case .highlights: return "\(n) 个精彩片段"
            case .items: return "\(n) 项"
            }
        }
        switch kind {
        case .media: return n == 1 ? "1 photo or video" : "\(n) photos and videos"
        case .clips: return n == 1 ? "1 clip" : "\(n) clips"
        case .highlights: return n == 1 ? "1 highlight" : "\(n) highlights"
        case .items: return n == 1 ? "1 item" : "\(n) items"
        }
    }

    enum Kind { case media, clips, highlights, items }

    /// What a selection holds, for the Remove button and its question.
    static func describe(_ picks: Set<MediaPick>, chinese: Bool) -> String {
        let vault = picks.filter(\.isVault).count
        let highlights = picks.filter(\.isHighlight).count
        let clips = picks.count - vault - highlights
        let kinds = [vault > 0, clips > 0, highlights > 0].filter { $0 }.count
        if kinds > 1 { return count(picks.count, of: .items, chinese: chinese) }
        if highlights > 0 { return count(highlights, of: .highlights, chinese: chinese) }
        if clips > 0 { return count(clips, of: .clips, chinese: chinese) }
        return count(vault, of: .media, chinese: chinese)
    }
}

// MARK: - A highlight's stats

extension GameHighlights {
    /// The stats a highlight was cut for: the planned group of stats behind
    /// the clip (several same-team plays can be one clip), else the one it
    /// names. What "Also remove the stat" takes out.
    static func stats(of cut: FilmCut, in film: StudyFilm, games: [SessionGame]) -> [GameFilmEvent] {
        guard let info = film.game else { return [] }
        let all = events(info, games: games)
        if let planned = plan(filmId: film.id, info: info, duration: film.duration, games: games)
            .first(where: { $0.id == cut.id }) {
            return planned.events
        }
        guard let key = cut.event else { return [] }
        return all.filter { $0.key == key }
    }
}

extension SessionGame {
    /// The game with these stats taken back (each undone, then dropped from
    /// the history — what the history editor's Delete does). True when
    /// anything changed.
    @discardableResult
    mutating func removeEvents(keys: Set<String>) -> Bool {
        guard let list = events else { return false }
        var changed = false
        for index in list.indices.reversed() where keys.contains(list[index].basketId.uuidString) {
            removeEvent(at: index)
            changed = true
        }
        return changed
    }
}
