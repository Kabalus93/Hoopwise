import Foundation

// MULTICAM — ONE GAME, SEVERAL ANGLES (17 Dec 2026, Luther: "can we do
// multicam? say for example two iphones running hoopwise contribute two
// different angles"). Pure.
//
// Every camera's film is its own game film with its own highlight cuts
// (GameHighlights — deterministic per film and stat). Here the films of one
// session are read TOGETHER:
// · Every film knows its first frame on the scorer's clock (`effectiveStart`),
//   so a moment in one angle is the same moment in every other one.
// · A PLAY is one highlight seen from every angle that filmed it: the cuts of
//   the different films that show the same stat. They are matched by the stat
//   (the cut's `event`), and when a camera started late and its clip begins
//   with a later stat, by the clip's time on the clock (half the shorter clip
//   overlapping).
// · THE ANGLE A PLAY PLAYS FROM: the coach's pick (`FilmCut.angleChosen`),
//   else the best-ranked angle (gimbal, tripod, handheld) whose clip is whole
//   — a camera that started late or stopped early does not win with a
//   clipped one.
nonisolated struct GamePlay: Identifiable, Hashable, Sendable {
    /// One angle of a play.
    struct Angle: Hashable, Sendable {
        let filmId: UUID
        let cut: FilmCut
        let angle: GameCameraAngle
        /// The clip on the scorer's clock.
        let from: Date
        let to: Date
        var length: Double { to.timeIntervalSince(from) }
    }

    /// The stat the play is known by (its first angle's).
    let key: String
    /// Best-ranked first.
    var angles: [Angle]

    var id: String { key }

    /// Everyone credited, in any angle.
    var players: [UUID] {
        var seen = Set<UUID>()
        return angles.flatMap { $0.cut.players ?? [] }.filter { seen.insert($0).inserted }
    }

    /// When it happened (its earliest clip start, on the scorer's clock).
    var time: Date { angles.map(\.from).min() ?? .distantPast }

    /// The angle it plays from.
    var chosen: Angle {
        if let picked = angles.first(where: { $0.cut.angleChosen == true }) { return picked }
        let longest = angles.map(\.length).max() ?? 0
        return angles.first { $0.length >= longest - 0.5 } ?? angles[0]
    }

    /// The other angles, best first.
    var others: [Angle] { angles.filter { $0.filmId != chosen.filmId } }

    /// The coach picked the angle.
    var picked: Bool { angles.contains { $0.cut.angleChosen == true } }

    func angle(in film: UUID) -> Angle? { angles.first { $0.filmId == film } }
}

nonisolated enum GameAngles {
    /// How much two clips must overlap (of the shorter) to be the same play.
    static let overlap = 0.5
    /// A replay in the session reel plays at this speed.
    static let replaySpeed = 0.5
    /// Plays worth a replay from another angle (GameHighlights.score).
    static let replayScore = 4
    static let mostReplays = 6

    /// A session's game films, best angle first (then the earliest).
    static func films(_ all: [StudyFilm], session: UUID) -> [StudyFilm] {
        all.filter { $0.game?.sessionId == session }.sorted { a, b in
            let ra = a.game?.cameraAngle.rank ?? 9, rb = b.game?.cameraAngle.rank ?? 9
            if ra != rb { return ra < rb }
            let sa = a.game?.effectiveStart ?? .distantPast, sb = b.game?.effectiveStart ?? .distantPast
            return sa == sb ? a.id.uuidString < b.id.uuidString : sa < sb
        }
    }

    /// The same moment in another angle: seconds into `to` for `t` seconds
    /// into `from` (outside 0…duration when that camera was not rolling).
    static func time(_ t: Double, from: StudyFilm, to: StudyFilm) -> Double {
        guard let a = from.game, let b = to.game else { return t }
        return b.filmTime(of: a.effectiveStart.addingTimeInterval(t))
    }

    /// Was the other angle rolling at that moment?
    static func covers(_ film: StudyFilm, at t: Double) -> Bool {
        t >= 0 && (film.duration <= 0 || t <= film.duration)
    }

    /// The plays of a session's films (`films` in any order), in the order
    /// they happened.
    static func plays(_ films: [StudyFilm]) -> [GamePlay] {
        let ordered = films.sorted { a, b in
            let ra = a.game?.cameraAngle.rank ?? 9, rb = b.game?.cameraAngle.rank ?? 9
            return ra == rb ? a.id.uuidString < b.id.uuidString : ra < rb
        }
        // The aligned version supersedes the raw camera clock for the same event.
        var aligned: [String: UUID] = [:]
        for film in films.sorted(by: { $0.createdAt < $1.createdAt }) where film.game?.sequence?.liveGame != nil {
            for cut in film.cuts where cut.isAuto {
                if let event = cut.event { aligned[event] = film.id }
            }
        }
        let sequences = Set(films.filter { $0.game?.sequence != nil }.map(\.id))
        var plays: [GamePlay] = []
        var byEvent: [String: Int] = [:]
        for film in ordered {
            guard let info = film.game else { continue }
            // A clip cut by hand and credited to players (FilmCredits) is a
            // play of its own: one angle, never matched with another camera's.
            for cut in film.cuts where isCredited(cut) {
                plays.append(GamePlay(key: cut.id.uuidString, angles: [
                    GamePlay.Angle(filmId: film.id, cut: cut, angle: info.cameraAngle,
                                   from: info.sequence?.recordedDate(at: cut.start) ?? info.effectiveStart.addingTimeInterval(cut.start),
                                   to: info.sequence?.recordedDate(at: cut.end, ending: true) ?? info.effectiveStart.addingTimeInterval(cut.end))]))
            }
            let autos = film.cuts.filter { $0.isAuto && $0.event != nil }.sorted { $0.start < $1.start }
            for cut in autos {
                let angle = GamePlay.Angle(filmId: film.id, cut: cut, angle: info.cameraAngle,
                                           from: info.sequence?.recordedDate(at: cut.start) ?? info.effectiveStart.addingTimeInterval(cut.start),
                                           to: info.sequence?.recordedDate(at: cut.end, ending: true) ?? info.effectiveStart.addingTimeInterval(cut.end))
                let key = cut.event ?? cut.id.uuidString
                if let preferred = aligned[key], preferred != film.id { continue }
                if let i = byEvent[key], plays[i].angle(in: film.id) == nil {
                    plays[i].angles.append(angle)
                } else if info.sequence == nil, let i = match(angle, in: plays, film: film.id, excluding: sequences) {
                    plays[i].angles.append(angle)
                    byEvent[key] = byEvent[key] ?? i
                } else {
                    plays.append(GamePlay(key: key, angles: [angle]))
                    byEvent[key] = plays.count - 1
                }
            }
        }
        return plays.sorted { $0.time == $1.time ? $0.key < $1.key : $0.time < $1.time }
    }

    /// The coach's own clip, credited to someone on the clip card.
    static func isCredited(_ cut: FilmCut) -> Bool { !cut.isAuto && !(cut.players ?? []).isEmpty }

    /// A play the clip overlaps enough (one this film has no angle in yet).
    private static func match(_ angle: GamePlay.Angle, in plays: [GamePlay], film: UUID, excluding: Set<UUID>) -> Int? {
        var best: (index: Int, share: Double)?
        for (i, play) in plays.enumerated() where play.angle(in: film) == nil && !play.angles.contains(where: { isCredited($0.cut) || excluding.contains($0.filmId) }) {
            for other in play.angles {
                let shared = min(angle.to, other.to).timeIntervalSince(max(angle.from, other.from))
                let shorter = min(angle.length, other.length)
                guard shorter > 0, shared > 0 else { continue }
                let share = shared / shorter
                if share >= overlap, share > (best?.share ?? 0) { best = (i, share) }
            }
        }
        return best?.index
    }

    /// An athlete's plays.
    static func plays(of athlete: UUID, in plays: [GamePlay]) -> [GamePlay] {
        plays.filter { $0.players.contains(athlete) }
    }

    /// A reel item: a play's clip from one angle, at a speed.
    struct ReelItem: Hashable, Sendable {
        let play: String
        let filmId: UUID
        let cut: FilmCut
        let speed: Double
        let replay: Bool
    }

    /// The session reel: the best plays in the order they happened, each from
    /// its angle; with `replays`, the biggest ones again from another angle at
    /// half speed.
    static func reel(_ films: [StudyFilm], games: [SessionGame], replays: Bool,
                     limit: Int = GameHighlights.reelLength) -> [ReelItem] {
        var score: [UUID: Int] = [:]
        for film in films {
            guard let info = film.game else { continue }
            for p in GameHighlights.plan(filmId: film.id, info: info, duration: film.duration, games: games) {
                score[p.id] = p.score
            }
        }
        let all = plays(films)
        // A clip the coach credited by hand is worth a place and a replay.
        func worth(_ play: GamePlay) -> Int {
            play.angles.map { isCredited($0.cut) ? replayScore : (score[$0.cut.id] ?? 1) }.max() ?? 1
        }
        let best = all.sorted { (worth($0), $1.time) > (worth($1), $0.time) }.prefix(limit)
            .sorted { $0.time < $1.time }
        var out: [ReelItem] = []
        var replayed = 0
        for play in best {
            let chosen = play.chosen
            out.append(ReelItem(play: play.key, filmId: chosen.filmId, cut: chosen.cut, speed: 1, replay: false))
            if replays, replayed < mostReplays, worth(play) >= replayScore, let other = play.others.first {
                out.append(ReelItem(play: play.key, filmId: other.filmId, cut: other.cut, speed: replaySpeed, replay: true))
                replayed += 1
            }
        }
        return out
    }
}
