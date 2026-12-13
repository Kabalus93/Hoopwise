import Foundation

// THE GAME LEDGER (8 Dec 2026, Luther: "consolidate the app's data pool and
// how / where it's used … work out an intelligent and coherent data handling").
//
// ONE reading of every played game: a LINE per player per game, holding
// everything the live screen recorded for them and the team totals a share is
// worked out against. Pure. The skill graph (SkillBlend), the leaderboard and
// the advanced stats (AdvancedStats) read these lines; before this each of
// them walked the sessions with its own tally and its own idea of what a game
// held.
//
// WHAT A LINE NEVER GUESSES — every "not recorded" stays nil, never zero:
// · shots (made / attempts) only in a game that counts misses;
// · turnovers and fouls only in a game where one was recorded;
// · minutes only in a game the clock timed on the court;
// · the KIND of a rebound only in a game whose history holds a missed shot.
//
// OFFENSIVE OR DEFENSIVE REBOUND (Luther: "offensive versus defensive rebound
// is great, add that interpretation from the misses"). Nothing new is tapped:
// the game's history is in order, so a rebound belongs to the latest missed
// shot before it. The rebounder's team missed = OFFENSIVE; the other team
// missed = DEFENSIVE. A basket, a turnover, a steal or another rebound in
// between ends that miss (the ball was settled another way), and a rebound
// with no open miss before it has no kind — it stays a rebound, counted as
// before. A block or a foul leaves the miss open.

extension SessionGame {
    struct ReboundKinds: Equatable {
        var offensive = 0
        var defensive = 0
    }

    /// Each player's rebounds by kind, read from the game's history. Nil when
    /// the history holds no missed shot — the game cannot tell (a makes-only
    /// game, or one played before the history was kept).
    var reboundKinds: [UUID: ReboundKinds]? {
        guard let events, events.contains(where: { $0.kind == .miss }) else { return nil }
        var out: [UUID: ReboundKinds] = [:]
        var missedBy: UUID?
        for event in events {
            switch event.kind {
            case .miss:
                missedBy = event.teamId
            case .rebound:
                guard let team = missedBy else { continue }
                if team == event.teamId {
                    out[event.playerId, default: ReboundKinds()].offensive += 1
                } else {
                    out[event.playerId, default: ReboundKinds()].defensive += 1
                }
                missedBy = nil
            case .points, .turnover, .steal:
                missedBy = nil
            case .block, .foul:
                break
            }
        }
        return out
    }
}

enum GameLedger {

    /// One player in one played game.
    struct Line: Equatable, Identifiable {
        var id: String { "\(gameId.uuidString)|\(playerId.uuidString)" }
        let playerId: UUID
        let teamId: UUID
        let gameId: UUID
        let sessionId: UUID
        let programId: UUID?
        let date: Date
        /// Players a side in this game (3 = 3v3), when the teams show it.
        var side: Int?

        /// The clock ran on the court: `minutes` is their time on the floor
        /// and `gameMinutes` the timed length of the game.
        var timed = false
        var minutes = 0.0
        var gameMinutes = 0.0

        var points = 0
        /// Points ÷ the game's basket value: a basket is a basket, whatever
        /// it was worth that day.
        var baskets = 0.0
        var assists = 0
        var rebounds = 0
        var steals = 0
        var blocks = 0

        /// Nil in a game that only counts makes.
        var made: Int?
        var attempts: Int?
        /// Three-pointers and free throws, made of taken (13 Dec 2026). Nil
        /// where the game does not count misses (free throws also where +1
        /// is not a free throw).
        var threes: ShotTally?
        var freeThrows: ShotTally?
        /// Nil in a game where nobody counted them.
        var turnovers: Int?
        var fouls: Int?
        /// Nil in a game that cannot tell the kind of a rebound.
        var offensiveRebounds: Int?
        var defensiveRebounds: Int?

        /// Of their steals, how many name who lost the ball; of their
        /// turnovers, how many were taken by a named opponent.
        var stealsNamed = 0
        var turnoversStolen = 0
        /// Their baskets in the basket log, and how many came off a pass.
        var loggedBaskets = 0
        var assistedBaskets = 0
        var plusMinus: Int?
        /// Nil without a result between two teams.
        var won: Bool?

        // THEIR TEAM, THIS GAME — what a share is a share of.
        var teamBaskets = 0.0
        var teamAttempts: Int?
        var teamTurnovers: Int?
        /// An EVEN share of the team's plays for this player: their minutes
        /// over the team's player-minutes where the clock ran, else one over
        /// the players who played for the team.
        var evenShare = 0.0

        var missed: Int? {
            guard let made, let attempts else { return nil }
            return max(0, attempts - made)
        }

        /// Baskets as standard points (two a basket), so games played for
        /// ones, twos or threes add up.
        var standardPoints: Double { baskets * 2 }
    }

    /// Every line of these sessions, by player. Sessions that did not happen
    /// and games never played are left out; `excluding` = staff coaches
    /// playing along.
    static func lines(sessions: [SessionEvent], now: Date = .distantFuture,
                      excluding: Set<UUID> = []) -> [UUID: [Line]] {
        var out: [UUID: [Line]] = [:]
        for session in sessions where session.startTime <= now && !SessionLifecycle.didNotHappen(session) {
            for game in session.games where GameStatsReport.played(game) {
                for line in lines(of: game, in: session) where !excluding.contains(line.playerId) {
                    out[line.playerId, default: []].append(line)
                }
            }
        }
        return out
    }

    /// One game's lines.
    static func lines(of game: SessionGame, in session: SessionEvent) -> [Line] {
        let participants = game.participants
        let timedSeconds = game.timedSeconds
        let timed = timedSeconds > 0
        let countsTurnovers = game.countsTurnovers
        let countsFouls = game.countsFouls
        let tracksShots = game.tracksShots == true
        let kinds = game.reboundKinds
        let side = game.sideSize
        let value = Double(max(1, game.basketValue))

        // The result, when two teams met.
        var winner: UUID?
        var decided = false
        if !game.gameType.isIndividual {
            let playing = game.activeTeamIds.isEmpty ? game.teams.map(\.id) : game.activeTeamIds
            let scores = playing.map { ($0, game.score(for: $0)) }
            if scores.count == 2, scores[0].1 != scores[1].1 {
                decided = true
                winner = scores[0].1 > scores[1].1 ? scores[0].0 : scores[1].0
            }
        }

        // Team totals.
        var teamBaskets: [UUID: Double] = [:]
        var teamAttempts: [UUID: Int] = [:]
        var teamTurnovers: [UUID: Int] = [:]
        var teamMinutes: [UUID: Double] = [:]
        var teamPlayers: [UUID: Int] = [:]
        for (player, team) in participants {
            teamPlayers[team, default: 0] += 1
            if timed { teamMinutes[team, default: 0] += Double(game.secondsOnCourt?[player] ?? 0) / 60 }
            let stats = game.stats(for: player)
            teamBaskets[team, default: 0] += Double(stats?.points ?? 0) / value
            if tracksShots, let shots = game.shooting(for: player) { teamAttempts[team, default: 0] += shots.attempts }
            if countsTurnovers { teamTurnovers[team, default: 0] += stats?.turnovers ?? 0 }
        }

        var out: [Line] = []
        for (player, team) in participants.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            var line = Line(playerId: player, teamId: team, gameId: game.id, sessionId: session.id,
                            programId: session.programId, date: session.startTime)
            line.side = side
            line.timed = timed
            if timed {
                line.minutes = Double(game.secondsOnCourt?[player] ?? 0) / 60
                line.gameMinutes = Double(timedSeconds) / 60
            }
            if let stats = game.stats(for: player) {
                line.points = stats.points
                line.baskets = Double(stats.points) / value
                line.assists = stats.assists
                line.rebounds = stats.rebounds
                line.steals = stats.steals
                line.blocks = stats.blocks
            }
            if let shots = game.shooting(for: player) { line.made = shots.made; line.attempts = shots.attempts }
            line.threes = game.threes(for: player)
            line.freeThrows = game.freeThrows(for: player)
            if countsTurnovers { line.turnovers = game.stats(for: player)?.turnovers ?? 0 }
            if countsFouls { line.fouls = game.stats(for: player)?.fouls ?? 0 }
            if let kinds {
                // Never more of a kind than the stat line has rebounds (one
                // taken back by hand is taken from the history's count too).
                let mine = kinds[player] ?? SessionGame.ReboundKinds()
                let offensive = min(mine.offensive, line.rebounds)
                line.offensiveRebounds = offensive
                line.defensiveRebounds = min(mine.defensive, line.rebounds - offensive)
            }
            for steal in game.stealLog ?? [] {
                if steal.stealerId == player { line.stealsNamed += 1 }
                if steal.loserId == player { line.turnoversStolen += 1 }
            }
            for basket in game.baskets where basket.scorerId == player {
                line.loggedBaskets += 1
                if basket.assisterId != nil { line.assistedBaskets += 1 }
            }
            line.plusMinus = timed ? game.plusMinus?[player] : nil
            if decided { line.won = winner == team }

            line.teamBaskets = teamBaskets[team] ?? 0
            line.teamAttempts = tracksShots ? teamAttempts[team] ?? 0 : nil
            line.teamTurnovers = countsTurnovers ? teamTurnovers[team] ?? 0 : nil
            if timed, let total = teamMinutes[team], total > 0 {
                line.evenShare = line.minutes / total
            } else {
                line.evenShare = 1 / Double(max(1, teamPlayers[team] ?? 1))
            }
            out.append(line)
        }
        return out
    }

    // MARK: Which games count as "recent"

    /// The games a reading stands on (the skill graph's rule, used by every
    /// reader of recent form): those of the last eight weeks, or the latest
    /// ten when that is more. Newest first.
    static func recent(_ lines: [Line], now: Date = Date(), calendar: Calendar = .current,
                       windowDays: Int = SkillBlend.windowDays, latest: Int = SkillBlend.recentGames) -> [Line] {
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? now
        let ordered = lines.sorted { $0.date > $1.date }
        let inWindow = ordered.filter { $0.date >= start }
        return inWindow.count >= latest ? inWindow : Array(ordered.prefix(latest))
    }
}
