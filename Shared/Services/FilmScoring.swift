import Foundation

// SCORING A GAME FROM FILM (18 Dec 2026, Luther: "videos that I just recorded
// without really paying attention to the app … I want to be able to say, oh,
// here's a made basket. By who? This is a turnover by who? … at the top the
// video, at the bottom the game engine … a game timer that I could hit to say
// that the game is running or paused"). Pure.
//
// Everything the coach logs is stamped with a MOMENT OF THE VIDEO:
// · a stat is an ordinary GameStatAction whose `at` = the film's start + the
//   video second (exactly what a game camera's film reads, so highlights cut
//   themselves);
// · a SUBSTITUTION is (video second, team, in, out);
// · the GAME CLOCK is the stretches of video during which it ran;
// · points typed on a team with no players (a Game Day's opponent pad).
// The game is REBUILT from those in video order, so logging out of order —
// scrubbing back to add a rebound — leaves the score, the minutes on court and
// the plus-minus right. `state(at:)` is the game AT A MOMENT of the video (what
// the board shows); `rebuilt` is the whole game (what is stored).

/// What a game scored from film keeps beside its stats (inside the games
/// JSON, written only on such a game — no schema change; an older build
/// ignores it and keeps the stats it already reads).
nonisolated struct FilmScoreRecord: Codable, Hashable, Sendable {
    /// The film the game is scored from (a Film Study film of the session).
    var filmId: UUID
    /// Video second 0 on the clock the stats are stamped with.
    var start: Date
    /// Each team's players as the film starts — the floor first, then the
    /// bench — and how many start.
    var lineups: [UUID: [UUID]]
    var starters: [UUID: Int]
    /// The common bench as the film starts (nil = each team's own bench).
    var commonBench: [UUID]?
    /// When the game clock ran, in video seconds.
    var clock: [ClockRun] = []
    var subs: [Sub] = []
    var pad: [PadPoints] = []
    var continuousTimeline: Bool?

    /// Keep the scored block intact. Earlier takes move the video origin back,
    /// so existing event dates still point to exactly the same frames.
    func extended(from original: FilmSequence?, to timeline: FilmSequence) -> Self? {
        guard timeline.liveGame == nil, original?.liveGame == nil,
              original?.id == nil || original?.id == filmId,
              !((continuousTimeline == true) && original == nil),
              Set(timeline.parts.map(\.source)).count == timeline.parts.count,
              timeline.parts.allSatisfy({ $0.duration.isFinite && $0.duration > 0 }),
              let index = timeline.parts.firstIndex(where: { $0.source == (original?.parts.first?.source ?? filmId) })
        else { return nil }
        if let original {
            guard !original.parts.isEmpty, timeline.parts[index...].starts(with: original.parts) else { return nil }
        }
        let shift = timeline.parts.prefix(index).reduce(0.0) { $0 + $1.duration }
        var result = self
        result.filmId = timeline.id
        result.continuousTimeline = true
        result.start = start.addingTimeInterval(-shift)
        for i in clock.indices {
            result.clock[i].from += shift
            result.clock[i].to = clock[i].to.map { $0 + shift }
        }
        for i in subs.indices { result.subs[i].time += shift }
        for i in pad.indices { result.pad[i].time += shift }
        return result
    }

    nonisolated struct ClockRun: Codable, Hashable, Sendable {
        var from: Double
        /// Nil = still running (until it is stopped).
        var to: Double?
    }

    nonisolated struct Sub: Codable, Hashable, Sendable, Identifiable {
        var id = UUID()
        var time: Double
        var team: UUID
        var playerIn: UUID
        var playerOut: UUID
    }

    /// Points on a team without players (an opponent's score pad).
    nonisolated struct PadPoints: Codable, Hashable, Sendable, Identifiable {
        var id = UUID()
        var time: Double
        var team: UUID
        var points: Int
    }
}

nonisolated enum FilmScoring {

    // MARK: Starting

    /// The game made ready to be scored from `film`: its teams as they stand
    /// now are the lineups at video second 0.
    static func begin(_ game: SessionGame, filmId: UUID, start: Date, continuous: Bool = false) -> SessionGame {
        var g = game
        var lineups: [UUID: [UUID]] = [:], starters: [UUID: Int] = [:]
        for team in g.teams {
            lineups[team.id] = team.playerIds
            starters[team.id] = g.onCourtCount(of: team)
        }
        g.film = FilmScoreRecord(filmId: filmId, start: start, lineups: lineups, starters: starters,
                                 commonBench: g.commonBench)
        if continuous { g.film?.continuousTimeline = true }
        if g.status == .setup || g.status == .ready { g.status = .inProgress }
        if g.startedAt == nil { g.startedAt = start }
        return rebuilt(g)
    }

    // MARK: Time

    /// The video second a stat happened at.
    static func time(of action: GameStatAction, in record: FilmScoreRecord) -> Double {
        action.at.timeIntervalSince(record.start)
    }

    static func date(at seconds: Double, in record: FilmScoreRecord) -> Date {
        record.start.addingTimeInterval(seconds)
    }

    /// The runs in order, each closed: an open run ends at `openEnd`.
    static func runs(_ record: FilmScoreRecord, openEnd: Double) -> [ClosedRange<Double>] {
        record.clock.sorted { $0.from < $1.from }.compactMap { run in
            let to = run.to ?? max(run.from, openEnd)
            return to > run.from ? run.from...to : nil
        }
    }

    /// Seconds the game clock ran between two video moments.
    static func clockSeconds(from a: Double, to b: Double, in record: FilmScoreRecord, openEnd: Double) -> Double {
        guard b > a else { return 0 }
        return runs(record, openEnd: openEnd).reduce(0) { sum, r in
            sum + max(0, min(b, r.upperBound) - max(a, r.lowerBound))
        }
    }

    /// The game clock at a video moment.
    static func gameClock(at t: Double, in record: FilmScoreRecord) -> Double {
        clockSeconds(from: -.greatestFiniteMagnitude, to: t, in: record, openEnd: t)
    }

    /// The clock is running at this moment of the video.
    static func isRunning(at t: Double, in record: FilmScoreRecord) -> Bool {
        record.clock.contains { run in run.from <= t && (run.to.map { t < $0 } ?? true) }
    }

    /// The clock button at a moment: started (a run from here) or stopped (the
    /// run holding this moment ends here). Starting inside a run changes
    /// nothing; a run started before a later one ends where that one begins.
    static func togglingClock(_ record: FilmScoreRecord, at t: Double) -> FilmScoreRecord {
        var r = record
        var runs = r.clock.sorted { $0.from < $1.from }
        if let i = runs.firstIndex(where: { $0.from <= t && ($0.to.map { t < $0 } ?? true) }) {
            if t - runs[i].from < 0.05 { runs.remove(at: i) } else { runs[i].to = t }
        } else {
            let next = runs.first { $0.from > t }?.from
            runs.append(FilmScoreRecord.ClockRun(from: t, to: next))
        }
        r.clock = runs.sorted { $0.from < $1.from }
        return r
    }

    /// An open run closed at `t` (leaving the screen; a quarter's buzzer).
    static func stoppingClock(_ record: FilmScoreRecord, at t: Double) -> FilmScoreRecord {
        var r = record
        for i in r.clock.indices where r.clock[i].to == nil && r.clock[i].from <= t {
            r.clock[i].to = max(r.clock[i].from, t)
        }
        r.clock.removeAll { ($0.to ?? .greatestFiniteMagnitude) - $0.from < 0.05 }
        return r
    }

    /// The video moment the game clock reaches `seconds`, when it does.
    static func moment(whenClockReaches seconds: Double, in record: FilmScoreRecord, openEnd: Double) -> Double? {
        var run = 0.0
        for r in runs(record, openEnd: openEnd) {
            let length = r.upperBound - r.lowerBound
            if run + length >= seconds { return r.lowerBound + (seconds - run) }
            run += length
        }
        return nil
    }

    // MARK: The game, rebuilt

    private enum Item {
        case stat(GameStatAction)
        case sub(FilmScoreRecord.Sub)
        case pad(FilmScoreRecord.PadPoints)
    }

    /// The whole game (what is stored): every stat, sub and pad point.
    static func rebuilt(_ game: SessionGame) -> SessionGame {
        replay(game, until: nil)
    }

    /// The game as it stood at this moment of the video (what the board shows).
    static func state(_ game: SessionGame, at t: Double) -> SessionGame {
        replay(game, until: t)
    }

    private static func replay(_ stored: SessionGame, until limit: Double?) -> SessionGame {
        guard let record = stored.film else { return stored }
        var g = stored
        // From the film's first second: no stats, the lineups as they started.
        for id in g.teamScores.keys { g.teamScores[id] = 0 }
        for team in g.teams where g.teamScores[team.id] == nil { g.teamScores[team.id] = 0 }
        g.playerStats = []
        g.baskets = []
        g.stealLog = nil
        g.subbedIds = []
        g.benchTeams = nil
        g.commonBench = record.commonBench
        g.quarterEnds = nil
        for i in g.teams.indices {
            if let lineup = record.lineups[g.teams[i].id] { g.teams[i].playerIds = lineup }
            if let s = record.starters[g.teams[i].id] { g.teams[i].starters = s }
        }

        // Everything in video order (a substitution before a stat at the same
        // moment: the coach subbed, then logged).
        var items: [(time: Double, rank: Int, seq: Int, item: Item)] = []
        for (i, e) in (stored.events ?? []).enumerated() { items.append((time(of: e, in: record), 2, i, .stat(e))) }
        for (i, s) in record.subs.enumerated() { items.append((s.time, 0, i, .sub(s))) }
        for (i, p) in record.pad.enumerated() { items.append((p.time, 1, i, .pad(p))) }
        items.sort { ($0.time, $0.rank, $0.seq) < ($1.time, $1.rank, $1.seq) }

        let lastItem = items.last?.time ?? 0
        // The whole game ends at its last stat, sub or clock stop; an open
        // run (still running) ends there too.
        let openEnd = limit ?? max(lastItem, record.clock.map { $0.to ?? $0.from }.max() ?? 0)
        var seconds: [UUID: Double] = [:]
        var plusMinus: [UUID: Int] = [:]
        var events: [GameStatAction] = []
        var cursor = -Double.greatestFiniteMagnitude
        var endedQuarters = Set<Int>()

        func credit(to t: Double) {
            let run = clockSeconds(from: cursor, to: t, in: record, openEnd: openEnd)
            if run > 0 { for p in g.floorPlayers.keys { seconds[p, default: 0] += run } }
            cursor = max(cursor, t)
        }
        func scored(_ team: UUID, _ points: Int) {
            for (p, t) in g.floorPlayers { plusMinus[p, default: 0] += t == team ? points : -points }
        }
        // Quarters by time end where the clock reaches each boundary.
        func closeTimeQuarters(upTo t: Double) {
            guard let p = g.periods, p.mode == .time else { return }
            let clock = gameClock(at: t, in: record)
            let done = min(p.count, Int(clock) / max(1, p.quarterSeconds))
            for q in stride(from: 1, through: max(0, done), by: 1) where !endedQuarters.contains(q) {
                endedQuarters.insert(q)
                g.noteQuarterEnd(q, scores: g.teamScores)
            }
        }

        for entry in items {
            // Adding a fractional video time to a Date and subtracting the
            // origin can round up by a fraction of a microsecond.
            if let limit, entry.time - limit > 0.000001 { break }
            credit(to: entry.time)
            closeTimeQuarters(upTo: entry.time)
            switch entry.item {
            case .stat(var action):
                let clock = gameClock(at: entry.time, in: record)
                action.clock = Int(clock)
                if g.periods != nil { action.period = g.quarter(at: Int(clock)) }
                if action.kind == .miss, g.tracksShots != true { g.tracksShots = true }
                if action.kind == .miss, action.shotValue == nil { action.shotValue = g.basketValue }
                let before = g.topScore
                action.apply(to: &g)
                if case .points(let n) = action.kind { scored(action.teamId, n) }
                if let p = g.periods, p.mode == .points, g.topScore > before {
                    let q = p.quarter(clock: 0, topScore: before)
                    if g.topScore >= q * p.points && !endedQuarters.contains(q) {
                        endedQuarters.insert(q)
                        g.noteQuarterEnd(q, scores: g.teamScores)
                    }
                }
                events.append(action)
            case .sub(let s):
                guard let team = g.teams.first(where: { $0.id == s.team }) else { continue }
                g.substitute(in: s.playerIn, out: s.playerOut, team: s.team, onCourt: g.onCourtCount(of: team))
            case .pad(let p):
                g.teamScores[p.team] = max(0, g.score(for: p.team) + p.points)
                scored(p.team, p.points)
            }
        }
        if let limit { credit(to: limit); closeTimeQuarters(upTo: limit) } else { credit(to: openEnd); closeTimeQuarters(upTo: openEnd) }

        // Events stored in video order, each with its clock and quarter; the
        // ones past the moment shown are still there (the board shows the
        // moment, the history every stat).
        let shownIds = Set(events.map(\.basketId))
        let rest = (stored.events ?? []).filter { !shownIds.contains($0.basketId) }
        let all = events + rest
        g.events = all.isEmpty ? nil : all
        g.secondsOnCourt = seconds.isEmpty ? nil : seconds.mapValues { Int($0.rounded()) }
        g.plusMinus = plusMinus.isEmpty ? nil : plusMinus
        g.clockSeconds = Int(gameClock(at: limit ?? openEnd, in: record))
        return g
    }

    // MARK: What the board's changes mean

    /// The board changed the game shown at `t` (a substitution, a pad score,
    /// a planned sub answered): what it means for the stored game. The
    /// stored game comes back rebuilt.
    static func applying(board new: SessionGame, shown old: SessionGame, to stored: SessionGame, at t: Double) -> SessionGame {
        guard var record = stored.film else { return stored }
        var g = stored
        // Substitutions: a team's floor changed.
        for team in new.teams {
            guard let before = old.teams.first(where: { $0.id == team.id }) else { continue }
            let was = Array(before.playerIds.prefix(old.onCourtCount(of: before)))
            let now = Array(team.playerIds.prefix(new.onCourtCount(of: team)))
            let ins = now.filter { !was.contains($0) }
            let outs = was.filter { !now.contains($0) }
            for (i, o) in zip(ins, outs) {
                record.subs.append(FilmScoreRecord.Sub(time: t, team: team.id, playerIn: i, playerOut: o))
            }
        }
        // Points on a team without players.
        for team in new.teams where team.playerIds.isEmpty {
            let delta = new.score(for: team.id) - old.score(for: team.id)
            if delta != 0 { record.pad.append(FilmScoreRecord.PadPoints(time: t, team: team.id, points: delta)) }
        }
        if new.plannedSubsDone != old.plannedSubsDone { g.plannedSubsDone = new.plannedSubsDone }
        g.film = record
        g.updatedAt = Date()
        return rebuilt(g)
    }

    /// A stat logged at video second `t`.
    static func logging(_ action: GameStatAction, at t: Double, basketValue: Int, to stored: SessionGame) -> SessionGame {
        guard let record = stored.film else { return stored }
        var g = stored
        var a = action
        a.at = date(at: t, in: record)
        if a.kind == .miss, a.shotValue == nil { a.shotValue = basketValue }
        g.events = (g.events ?? []) + [a]
        g.updatedAt = Date()
        return rebuilt(g)
    }

    // Keep the event identity and exact timestamp so corrections update the
    // same highlight and replay later possessions against the new score.
    static func correcting(_ original: GameStatAction, player: UUID, team: UUID,
                           kind: GameStatAction.Kind, partner: UUID?, partnerTeam: UUID?,
                           shotValue: Int?, in stored: SessionGame) -> SessionGame? {
        guard stored.film != nil, stored.status != .completed,
              let index = stored.events?.firstIndex(of: original) else { return nil }
        var action = GameStatAction(playerId: player, teamId: team, kind: kind)
        action.at = original.at
        action.basketId = original.basketId
        action.stealId = original.stealId
        action.movedEarlier = original.movedEarlier
        if kind == .miss { action.shotValue = shotValue }
        if let partner {
            guard partner != player, let partnerTeam else { return nil }
            switch kind {
            case .points where team == partnerTeam: action.assistId = partner
            case .steal where team != partnerTeam:
                action.counterpartId = partner
                action.counterpartTeamId = partnerTeam
            default: return nil
            }
        }
        var game = stored
        game.events?[index] = action
        game.updatedAt = Date()
        return rebuilt(game)
    }

    // MARK: Undo

    /// What was logged, newest last — what Undo takes back.
    enum Logged: Hashable {
        case correction(GameStatAction)
        case stat(UUID)      // the action's basketId
        case sub(UUID)
        case pad(UUID)
        case clock(FilmScoreRecord)   // the clock as it was before
    }

    static func undoing(_ logged: Logged, in stored: SessionGame) -> SessionGame {
        guard var record = stored.film else { return stored }
        var g = stored
        switch logged {
        case .correction(let before):
            if let index = g.events?.firstIndex(where: { $0.basketId == before.basketId }) {
                g.events?[index] = before
            }
        case .stat(let id): g.events?.removeAll { $0.basketId == id }
        case .sub(let id): record.subs.removeAll { $0.id == id }
        case .pad(let id): record.pad.removeAll { $0.id == id }
        case .clock(let before): record.clock = before.clock
        }
        if g.events?.isEmpty == true { g.events = nil }
        g.film = record
        return rebuilt(g)
    }

    // MARK: Words

    /// "Q2 · 3:21" — the game clock at a moment (a quarter's time left by
    /// time; elapsed otherwise).
    static func clockLabel(_ game: SessionGame, at t: Double, chinese: Bool) -> String {
        guard let record = game.film else { return "0:00" }
        let clock = Int(gameClock(at: t, in: record))
        func mmss(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
        if let p = game.periods, p.mode == .time {
            let q = min(p.count, clock / max(1, p.quarterSeconds) + 1)
            let left = max(0, q * p.quarterSeconds - clock)
            return GamePeriods.label(q, chinese: chinese) + " · " + mmss(left)
        }
        if let p = game.periods {
            return GamePeriods.label(p.quarter(clock: clock, topScore: game.topScore), chinese: chinese) + " · " + mmss(clock)
        }
        return mmss(clock)
    }
}
