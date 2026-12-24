import Foundation
import SwiftData

// MARK: - Game films (17 Dec 2026 — Models/GameFilm.swift, Services/GameHighlights.swift)
//
// A game camera's film is a Film Study film; its highlights are its cuts.
// The writers here go through the film's one writer (`setFilm`) and Film
// Study's reels and copies — never around them.
extension SwiftDataManager {

    /// Reuse the ledger when extending a film score. Beginning again would
    /// replace its starting lineups, substitutions, clock and opponent points.
    func gameForScoring(_ game: SessionGame, on film: StudyFilm) -> SessionGame? {
        guard let info = film.game else { return nil }
        guard let record = game.film else {
            return FilmScoring.begin(game, filmId: film.id, start: info.effectiveStart, continuous: info.sequence != nil)
        }
        if record.filmId == film.id { return game }
        guard let source = studyFilm(record.filmId), let timeline = info.sequence,
              source.game?.sessionId == info.sessionId, timeline.id == film.id,
              let updated = record.extended(from: source.game?.sequence, to: timeline) else { return nil }
        var result = game
        result.film = updated
        result.updatedAt = Date()
        return result
    }

    /// The games of the session a film filmed.
    func games(of film: StudyFilm) -> [SessionGame] {
        guard let id = film.game?.sessionId else { return [] }
        return cachedSessionEvents.first { $0.id == id }?.games ?? []
    }

    /// The game films of a session, newest first.
    func gameFilms(ofSession id: UUID) -> [StudyFilm] {
        studyFilms.filter { $0.game?.sessionId == id }
    }

    /// Files a film into the game: makes it a game film of the session, cuts
    /// its highlights, and in Copies mode saves the clips to the athletes.
    /// The one way a game film is made — the coach's own camera after Stop, a
    /// guest's film arriving on the iPad, a film picked from Photos. `id` = the
    /// guest's offer id, so a film sent twice is filed once.
    @discardableResult
    func fileGameFilm(id: UUID = UUID(), media: VaultPhoto, sessionId: UUID, start: Date, duration: Double,
                      angle: GameCameraAngle, offset: Double, settings: GameFilmSettings, tracked: Bool = false,
                      alignedBy: String = "clock", games: [SessionGame]? = nil) -> UUID {
        if studyFilm(id) != nil { return id }
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        let session = cachedSessionEvents.first { $0.id == sessionId }
        let day = (session?.startTime ?? start).formatted(.dateTime.day().month(.abbreviated)
            .locale(Locale(identifier: chinese ? "zh_CN" : "en_GB")))
        let title = (session?.title ?? (chinese ? "比赛录像" : "Game film")) + " · " + day + " · " + angle.label(chinese: chinese)
        let info = GameFilmInfo(sessionId: sessionId, start: start, cameraName: angle.label(chinese: chinese),
                                clockOffset: offset, settings: settings, tracked: tracked, angle: angle,
                                alignedBy: alignedBy)
        let film = StudyFilm(id: id, media: media, title: title, kind: .game, duration: duration, game: info)
        addFilm(film)
        reconcileHighlights(film: film.id, games: games)
        if settings.highlights == .copies {
            Task { await makeGameCopies(session: sessionId) }
        }
        return film.id
    }

    /// Works a film's highlights out from the games (`games` = the scorer's
    /// own copy when the camera has one; else the store's).
    func reconcileHighlights(film id: UUID, games: [SessionGame]? = nil) {
        guard let film = studyFilm(id), film.game != nil else { return }
        guard let cuts = GameHighlights.reconcile(film, games: games ?? self.games(of: film)) else { return }
        setFilm(id) { $0.cuts = cuts }
        scheduleHighlightFrames()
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
            // Pictures for the highlights this device has the footage of.
            self.scheduleHighlightFrames()
        }
    }

    /// A film saved a moment ago may not have its iCloud Photos id yet (the
    /// other devices find it by that id): the device holding it fills it in.
    private func fillCloudId(film: StudyFilm) {
        guard film.media.file == nil, film.media.cloudId == nil, PhotoVault.hasAccess,
              let cloud = PhotoVault.entries(localIds: [film.media.localId]).first?.cloudId else { return }
        setFilm(film.id) { $0.media.cloudId = cloud }
    }

    /// A film moved against the game (seconds added to its start on the
    /// clock — lined up by hand, or by sound with `by: "sound"`); its
    /// untouched highlights follow.
    func lineUp(film id: UUID, by seconds: Double, how: String = "hand") {
        guard seconds != 0 || how != "hand" else { return }
        setFilm(id) { film in
            guard var info = film.game else { return }
            info.alignment = (info.alignment ?? 0) + seconds
            info.alignedBy = how
            film.game = info
        }
        reconcileHighlights(film: id)
    }

    /// Lines every angle of a session up against the best one by their
    /// sound (Services/AngleAlignment.swift): a film with no measured clock
    /// always, a clock-placed one only when the sound clearly disagrees. Each
    /// film is tried once per run. What it did, in words.
    func lineUpBySound(session sessionId: UUID) async -> [String] {
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        let films = gameAngles(ofSession: sessionId).filter { $0.game?.sequence == nil }
        guard films.count > 1 else { return [] }
        // The reference: the best angle the clock placed, else the best.
        guard let reference = films.first(where: { $0.game?.needsLineUp == false }) ?? films.first,
              let refInfo = reference.game,
              let refAsset = await FilmFiles.video(reference.media) else { return [] }
        var said: [String] = []
        for film in films where film.id != reference.id && !SoundLineUp.tried.contains(film.id) {
            guard let info = film.game, let asset = await FilmFiles.video(film.media) else { continue }
            SoundLineUp.tried.insert(film.id)
            let delta = info.filmTime(of: refInfo.effectiveStart)
            let clock = !info.needsLineUp
            guard let fix = await AngleAlignment.correction(reference: refAsset, referenceDuration: reference.duration,
                                                            other: asset, otherDuration: film.duration,
                                                            delta: delta, clockMeasured: clock) else {
                if !clock {
                    said.append(chinese ? "\(info.cameraAngle.label(chinese: true))：声音对不上，请手动对齐"
                                        : "\(info.cameraAngle.label(chinese: false)): the sound could not line it up — line it up by hand")
                }
                continue
            }
            lineUp(film: film.id, by: fix, how: "sound")
            let words = String(format: "%+.2f s", fix)
            said.append(chinese ? "\(info.cameraAngle.label(chinese: true)) 已按声音对齐（\(words)）"
                                : "\(info.cameraAngle.label(chinese: false)) lined up by sound (\(words))")
        }
        return said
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

    // MARK: Plays across angles (multicam — Services/GameAngles.swift)

    /// A session's game films, best angle first.
    func gameAngles(ofSession id: UUID) -> [StudyFilm] { GameAngles.films(studyFilms, session: id) }

    /// A session's plays, each seen from every angle that filmed it.
    func gamePlays(ofSession id: UUID) -> [GamePlay] { GameAngles.plays(gameAngles(ofSession: id)) }

    /// A play moved: every angle moves by the same seconds (they share one
    /// clock), and each is the coach's now.
    func nudge(play: GamePlay, by seconds: Double) {
        for angle in play.angles { nudge(cut: angle.cut.id, in: angle.filmId, by: seconds) }
    }

    /// A play placed so its stat is at `time` seconds into `filmId` (the frame
    /// on screen in that angle).
    func place(play: GamePlay, inFilm filmId: UUID, at time: Double) {
        guard let film = studyFilm(filmId), let angle = play.angle(in: filmId) else { return }
        let lead = film.game?.settings.lead ?? 12
        nudge(play: play, by: (time - lead) - angle.cut.start)
    }

    /// A play taken out of every angle for good (its stat stays).
    func hide(play: GamePlay) {
        for angle in play.angles { hideHighlight(cut: angle.cut.id, in: angle.filmId) }
    }

    /// The coach picks the angle a play plays from (nil = back to the app's).
    func chooseAngle(play: GamePlay, film chosen: UUID?) {
        for angle in play.angles {
            let mark: Bool? = angle.filmId == chosen ? true : nil
            guard angle.cut.angleChosen != mark else { continue }
            setFilm(angle.filmId) { film in
                guard let i = film.cuts.firstIndex(where: { $0.id == angle.cut.id }) else { return }
                film.cuts[i].angleChosen = mark
            }
        }
    }

    /// The session's highlight reel: its best plays, each from its angle;
    /// with `replays`, the biggest again from another angle at half speed.
    /// Reopen the edited version until the source selection changes.
    @discardableResult
    func makeSessionReel(session sessionId: UUID, replays: Bool = true, chinese: Bool) -> UUID? {
        let films = gameAngles(ofSession: sessionId)
        guard let first = films.first else { return nil }
        let games = self.games(of: first)
        let items = GameAngles.reel(films, games: games, replays: replays)
        guard !items.isEmpty else { return nil }
        let title = (chinese ? "精彩集锦 · " : "Highlights · ") + sessionFilmTitle(first, chinese: chinese)
        return makeHighlightReel(source: sessionId.uuidString, title: title, items: items, films: films, games: games, chinese: chinese)
    }

    /// A reel of one athlete's plays in a session, each from its angle.
    @discardableResult
    func makeAthleteReel(athlete: Student, session sessionId: UUID, chinese: Bool) -> UUID? {
        let films = gameAngles(ofSession: sessionId)
        guard let first = films.first else { return nil }
        let plays = GameAngles.plays(of: athlete.id, in: GameAngles.plays(films))
        guard !plays.isEmpty else { return nil }
        let items = plays.map { GameAngles.ReelItem(play: $0.key, filmId: $0.chosen.filmId, cut: $0.chosen.cut, speed: 1, replay: false) }
        let title = athlete.primaryName(chinese: chinese) + " · " + sessionFilmTitle(first, chinese: chinese)
        return makeHighlightReel(source: sessionId.uuidString + athlete.id.uuidString, title: title, items: items, films: films, games: games(of: first), chinese: chinese)
    }

    /// Older generated reels stored their session and optional athlete in
    /// the revision prefix. Recover missing roles without rewriting the edit.
    func highlightExportSource(_ id: UUID) -> StudyReel? {
        guard var reel = studyReel(id) else { return nil }
        guard reel.clips.contains(where: { $0.highlightKinds == nil }),
              let prefix = reel.sourceRevision?.prefix(while: { $0 != "|" }),
              let session = UUID(uuidString: String(prefix.prefix(36))) else { return reel }
        let player = UUID(uuidString: String(prefix.dropFirst(36).prefix(36)))
        let films = gameAngles(ofSession: session)
        guard let first = films.first else { return reel }
        let index = HighlightIndex(films: films, games: games(of: first))
        var roles: [UUID: [HighlightKind]] = [:]
        for play in GameAngles.plays(films) {
            let kinds = index.kinds(play, player: player)
            for angle in play.angles { roles[angle.cut.id] = HighlightKind.allCases.filter(kinds.contains) }
        }
        for i in reel.clips.indices where reel.clips[i].highlightKinds == nil {
            if let cut = reel.clips[i].cutId { reel.clips[i].highlightKinds = roles[cut] }
        }
        return reel
    }

    /// Media uses the complete chosen set, one angle per possession, in game order.
    func makeMediaReel(plays: [GamePlay], films: [StudyFilm], games: [SessionGame], player: Student?,
                       index: HighlightIndex, selected: Set<HighlightKind>, chinese: Bool) -> UUID? {
        guard let first = films.first, let session = first.game?.sessionId else { return nil }
        let types = HighlightKind.allCases.filter(selected.contains)
        let label = types.map { $0.title(chinese) }.joined(separator: " + ")
        let who = player?.primaryName(chinese: chinese) ?? (chinese ? "精彩集锦" : "Highlights")
        let title = [who, label, sessionFilmTitle(first, chinese: chinese)].filter { !$0.isEmpty }.joined(separator: " · ")
        let source = session.uuidString + (player?.id.uuidString ?? "") + types.map(\.rawValue).joined(separator: "+")
        var kinds: [UUID: [HighlightKind]] = [:]
        let items = plays.map { play in
            let roles = index.kinds(play, player: player?.id)
            kinds[play.chosen.cut.id] = HighlightKind.allCases.filter(roles.contains)
            return GameAngles.ReelItem(play: play.key, filmId: play.chosen.filmId, cut: play.chosen.cut, speed: 1, replay: false)
        }
        return makeHighlightReel(source: source, title: title, items: items, films: films, games: games,
                                 chinese: chinese, kinds: kinds, index: index)
    }

    /// The session part of a game film's title ("U10 Development · 17 Dec").
    func sessionFilmTitle(_ film: StudyFilm, chinese: Bool) -> String {
        let angle = film.game.map { " · " + $0.cameraAngle.label(chinese: chinese) } ?? ""
        if !angle.isEmpty, film.title.hasSuffix(angle) { return String(film.title.dropLast(angle.count)) }
        return film.title
    }

    private func makeHighlightReel(source: String, title: String, items: [GameAngles.ReelItem], films: [StudyFilm],
                                   games: [SessionGame], chinese: Bool, kinds: [UUID: [HighlightKind]] = [:],
                                   index: HighlightIndex? = nil) -> UUID? {
        let byId = Dictionary(films.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let clips = items.compactMap { item -> ReelClip? in
            guard let film = byId[item.filmId] else { return nil }
            var clip = ReelClip(cut: item.cut, of: film)
            let words = index?.title(item.cut, chinese: chinese, name: shortName)
                ?? GameHighlights.title(of: item.cut, in: film, games: games, chinese: chinese, name: shortName)
            clip.name = item.replay ? (chinese ? "回放 · " : "Replay · ") + words : words
            clip.highlightKinds = kinds[item.cut.id]
            clip.speed = item.speed
            clip.sound = !item.replay
            return clip
        }
        guard !clips.isEmpty else { return nil }
        // A changed source produces a new draft. Preserve the previous timeline,
        // including splits, drawings and voiceover, even for namesakes.
        let revision = source + items.map { item in
            let cut = item.cut
            return "|\(item.filmId)/\(cut.id)/\(cut.start)/\(cut.end)/\(item.speed)/\(cut.trimmedName ?? "")"
        }.joined()
        if let existing = studyReels.first(where: { $0.sourceRevision == revision }) {
            if existing.clips.contains(where: { clip in
                guard let id = clip.cutId, let roles = kinds[id] else { return false }
                return clip.highlightKinds != roles
            }) {
                setReel(existing.id) { reel in
                    for i in reel.clips.indices {
                        if let id = reel.clips[i].cutId, let roles = kinds[id] { reel.clips[i].highlightKinds = roles }
                    }
                }
            }
            return existing.id
        }
        var reel = StudyReel(title: title, clips: clips)
        reel.sourceRevision = revision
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

    /// COPIES MODE: each athlete named in a play gets its clip — from the
    /// play's angle — as a video in Photos and in their media (Film Study's
    /// athlete filing), one after another. An athlete who already has a copy
    /// of the play, from any angle, is skipped.
    func makeGameCopies(session sessionId: UUID) async {
        let athletes = Dictionary(students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for play in gamePlays(ofSession: sessionId) {
            let chosen = play.chosen
            guard let film = studyFilm(chosen.filmId) else { continue }
            for player in play.players {
                guard let athlete = athletes[player] else { continue }
                let has = play.angles.contains { angle in
                    studyFilm(angle.filmId)?.cut(angle.cut.id)?.tags
                        .contains { $0.kind == .athlete && $0.ref == player.uuidString && $0.copy != nil } ?? false
                }
                guard !has else { continue }
                guard var copy = await FilmCopy.make(from: film.media, start: chosen.cut.start, end: chosen.cut.end,
                                                     album: athlete.name) else { continue }
                copy.takenAt = film.media.takenAt
                addToVaults([copy], studentIds: [player])
                setFilm(chosen.filmId) { stored in
                    guard let c = stored.cuts.firstIndex(where: { $0.id == chosen.cut.id }) else { return }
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
        for film in gameAngles(ofSession: sessionId) { setFilm(film.id) { $0.game?.copiesMade = true } }
    }
}

/// The films tried against the sound this run (each once).
@MainActor
enum SoundLineUp {
    static var tried: Set<UUID> = []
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
