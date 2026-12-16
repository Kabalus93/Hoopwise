import Foundation
import SwiftData

// MARK: - Game films (17 Dec 2026 — Models/GameFilm.swift, Services/GameHighlights.swift)
//
// A game camera's film is a Film Study film; its highlights are its cuts.
// The writers here go through the film's one writer (`setFilm`) and Film
// Study's reels and copies — never around them.
extension SwiftDataManager {

    /// The games of the session a film filmed.
    func games(of film: StudyFilm) -> [SessionGame] {
        guard let id = film.game?.sessionId else { return [] }
        return cachedSessionEvents.first { $0.id == id }?.games ?? []
    }

    /// The game films of a session, newest first.
    func gameFilms(ofSession id: UUID) -> [StudyFilm] {
        studyFilms.filter { $0.game?.sessionId == id }
    }

    /// Works a film's highlights out from the games (`games` = the scorer's
    /// own copy when the camera has one; else the store's).
    func reconcileHighlights(film id: UUID, games: [SessionGame]? = nil) {
        guard let film = studyFilm(id), film.game != nil else { return }
        guard let cuts = GameHighlights.reconcile(film, games: games ?? self.games(of: film)) else { return }
        setFilm(id) { $0.cuts = cuts }
    }

    /// Every game film's highlights brought in line with its games (a stat
    /// edited on another device, a late stat moved earlier). Runs after a
    /// refresh, at most once every few seconds. Deterministic, so two devices
    /// doing it agree and write nothing new.
    func scheduleGameFilmReconcile() {
        GameFilmReconcile.shared.schedule { [weak self] in
            guard let self else { return }
            for film in self.studyFilms where film.game != nil {
                self.fillCloudId(film: film)
                self.reconcileHighlights(film: film.id)
            }
        }
    }

    /// A film saved a moment ago may not have its iCloud Photos id yet (the
    /// other devices find it by that id): the device holding it fills it in.
    private func fillCloudId(film: StudyFilm) {
        guard film.media.cloudId == nil, PhotoVault.hasAccess,
              let cloud = PhotoVault.entries(localIds: [film.media.localId]).first?.cloudId else { return }
        setFilm(film.id) { $0.media.cloudId = cloud }
    }

    /// The coach moved a highlight: its window shifts and it is his now.
    func nudge(cut cutId: UUID, in filmId: UUID, by seconds: Double) {
        setFilm(filmId) { film in
            guard let i = film.cuts.firstIndex(where: { $0.id == cutId }) else { return }
            let length = film.cuts[i].length
            let top = film.duration > 0 ? film.duration : film.cuts[i].end + seconds
            let start = min(max(0, film.cuts[i].start + seconds), max(0, top - length))
            film.cuts[i].start = start
            film.cuts[i].end = min(top, start + length)
            film.cuts[i].edited = true
        }
    }

    /// Takes a highlight out of the film for good (its stat stays).
    func hideHighlight(cut cutId: UUID, in filmId: UUID) {
        setFilm(filmId) { film in
            guard let cut = film.cut(cutId) else { return }
            if let key = cut.event {
                var hidden = film.game?.hidden ?? []
                if !hidden.contains(key) { hidden.append(key) }
                film.game?.hidden = hidden
            }
            film.cuts.removeAll { $0.id == cutId }
        }
    }

    /// The highlight placed so its play is at `time` (the frame on screen).
    func place(cut cutId: UUID, in filmId: UUID, at time: Double) {
        guard let film = studyFilm(filmId), let cut = film.cut(cutId) else { return }
        let lead = film.game?.settings.lead ?? 12
        nudge(cut: cutId, in: filmId, by: (time - lead) - cut.start)
    }

    /// A reel of the session's best plays (made, or remade with the same title).
    @discardableResult
    func makeSessionReel(film filmId: UUID, chinese: Bool) -> UUID? {
        guard let film = studyFilm(filmId) else { return nil }
        let games = self.games(of: film)
        let cuts = GameHighlights.reelCuts(film, games: games)
        guard !cuts.isEmpty else { return nil }
        let title = (chinese ? "精彩集锦 · " : "Highlights · ") + film.title
        return makeHighlightReel(title: title, film: film, cuts: cuts, games: games, chinese: chinese)
    }

    /// A reel of one athlete's plays in a film.
    @discardableResult
    func makeAthleteReel(athlete: Student, film filmId: UUID, chinese: Bool) -> UUID? {
        guard let film = studyFilm(filmId) else { return nil }
        let cuts = GameHighlights.cuts(of: athlete.id, in: film)
        guard !cuts.isEmpty else { return nil }
        let title = athlete.primaryName(chinese: chinese) + " · " + film.title
        return makeHighlightReel(title: title, film: film, cuts: cuts, games: games(of: film), chinese: chinese)
    }

    private func makeHighlightReel(title: String, film: StudyFilm, cuts: [FilmCut], games: [SessionGame],
                                   chinese: Bool) -> UUID {
        let clips = cuts.map { cut -> ReelClip in
            var clip = ReelClip(cut: cut, of: film)
            clip.name = GameHighlights.title(of: cut, in: film, games: games, chinese: chinese, name: shortName)
            clip.sound = true
            return clip
        }
        if let existing = studyReels.first(where: { $0.title == title }) {
            setReel(existing.id) { $0.clips = clips }
            return existing.id
        }
        let reel = StudyReel(title: title, clips: clips)
        addReel(reel)
        return reel.id
    }

    /// What an app-made highlight shows, for the film's clip lists (nil for
    /// the coach's own cuts, which keep their name).
    func highlightTitle(_ cut: FilmCut, in film: StudyFilm, chinese: Bool) -> String? {
        guard cut.isAuto, cut.trimmedName == nil else { return nil }
        return GameHighlights.title(of: cut, in: film, games: games(of: film), chinese: chinese, name: shortName)
    }

    /// A short name for a player in a highlight's words (an athlete, else a
    /// coach who played).
    func shortName(_ id: UUID) -> String {
        if let student = students.first(where: { $0.id == id }) {
            return student.primaryName(chinese: LocalizationManager.shared.currentLanguage == .chinese)
        }
        if let coach = staffCoaches.first(where: { $0.id == id }) { return coach.name }
        return "—"
    }

    /// COPIES MODE: each athlete named in a highlight gets the clip as a video
    /// in Photos and in their media (Film Study's athlete filing), one after
    /// another. Athletes who already have it are skipped.
    func makeGameCopies(film filmId: UUID) async {
        guard let film = studyFilm(filmId) else { return }
        let athletes = Dictionary(students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for cut in film.cuts where cut.isAuto {
            for player in cut.players ?? [] {
                guard let athlete = athletes[player],
                      !(studyFilm(filmId)?.cut(cut.id)?.tags.contains { $0.kind == .athlete && $0.ref == player.uuidString && $0.copy != nil } ?? true)
                else { continue }
                guard var copy = await FilmCopy.make(from: film.media, start: cut.start, end: cut.end, album: athlete.name) else { continue }
                copy.takenAt = film.media.takenAt
                addToVaults([copy], studentIds: [player])
                setFilm(filmId) { stored in
                    guard let c = stored.cuts.firstIndex(where: { $0.id == cut.id }) else { return }
                    var tag = FilmTag(kind: .athlete, ref: player.uuidString, aspect: nil, label: athlete.name, copy: copy)
                    if let t = stored.cuts[c].tags.firstIndex(where: { $0.sameTarget(as: tag) }) {
                        tag.label = stored.cuts[c].tags[t].label
                        stored.cuts[c].tags[t] = tag
                    } else {
                        stored.cuts[c].tags.append(tag)
                    }
                }
            }
        }
        setFilm(filmId) { $0.game?.copiesMade = true }
    }
}

/// Runs the highlights' reconcile a moment after the last refresh asked.
@MainActor
final class GameFilmReconcile {
    static let shared = GameFilmReconcile()
    private var pending: Task<Void, Never>?

    /// Coalesced, never restarted (a restarting wait starves on a busy launch).
    func schedule(_ work: @escaping @MainActor () -> Void) {
        guard pending == nil else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            pending = nil
            work()
        }
    }
}
