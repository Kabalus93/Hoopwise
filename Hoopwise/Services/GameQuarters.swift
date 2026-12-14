import Foundation

/// A GAME SPLIT BY QUARTER (14 Dec 2026, Luther: "make sure the stats per
/// players can be split per quarter"). Pure: read from the game's history
/// (`SessionGame.events`), where every stat logged on the live screen since
/// this build carries the quarter it was logged in (`GameStatAction.period`).
/// A stat logged before that has no quarter and is not split. A team without
/// players (a Game Day's score pad) has no events: its quarters come from the
/// scores kept at each quarter's end (`SessionGame.quarterEnds`).
enum GameQuarters {
    /// One player's numbers in one quarter.
    struct Line: Hashable {
        var points = 0
        var rebounds = 0
        var assists = 0
        var steals = 0
        var blocks = 0
        var turnovers = 0
        var fouls = 0
        /// Field goals (free throws apart when +1 is a free throw).
        var fieldGoals = ShotTally()
        var freeThrows = ShotTally()

        var isEmpty: Bool {
            points + rebounds + assists + steals + blocks + turnovers + fouls == 0
                && fieldGoals.attempts == 0 && freeThrows.attempts == 0
        }

        static func + (a: Line, b: Line) -> Line {
            Line(points: a.points + b.points, rebounds: a.rebounds + b.rebounds, assists: a.assists + b.assists,
                 steals: a.steals + b.steals, blocks: a.blocks + b.blocks, turnovers: a.turnovers + b.turnovers,
                 fouls: a.fouls + b.fouls, fieldGoals: a.fieldGoals + b.fieldGoals, freeThrows: a.freeThrows + b.freeThrows)
        }
    }

    /// One quarter: each team's points and each player's line.
    struct Quarter: Hashable {
        let number: Int
        var teamPoints: [UUID: Int] = [:]
        var lines: [UUID: Line] = [:]
        /// Which team each player was on when they recorded a stat.
        var teams: [UUID: UUID] = [:]
    }

    /// The game has quarters and at least one stat knows its quarter.
    static func isSplit(_ game: SessionGame) -> Bool {
        game.periods != nil && (game.events ?? []).contains { $0.period != nil }
    }

    /// The quarters played (1 … the last one with anything in it, at least
    /// the ones the game has ended). Empty when the game is not split.
    static func quarters(of game: SessionGame) -> [Quarter] {
        guard let periods = game.periods else { return [] }
        let events = (game.events ?? []).filter { $0.period != nil }
        let last = max(events.compactMap(\.period).max() ?? 0,
                       (game.quarterEnds ?? []).map(\.quarter).max() ?? 0)
        guard last > 0 else { return [] }
        _ = periods
        let count = last
        var result = (1...count).map { Quarter(number: $0) }

        for e in events {
            guard let q = e.period, q >= 1, q <= count else { continue }
            add(e, game: game, to: &result[q - 1])
        }

        // Teams with no players (the score pad): from the scores kept at each
        // quarter's end; what came after the last one is the quarter being
        // (or last) played.
        let padTeams = game.teams.filter { $0.playerIds.isEmpty }.map(\.id)
        if !padTeams.isEmpty {
            let ends = (game.quarterEnds ?? []).sorted { $0.quarter < $1.quarter }
            for team in padTeams {
                var before = 0
                for end in ends where end.quarter >= 1 && end.quarter <= count {
                    let total = end.scores[team] ?? before
                    result[end.quarter - 1].teamPoints[team] = max(0, total - before)
                    before = total
                }
                let lastEnded = ends.last?.quarter ?? 0
                if lastEnded < count {
                    result[lastEnded].teamPoints[team] = max(0, game.score(for: team) - before)
                }
            }
        }
        return result
    }

    private static func add(_ e: GameStatAction, game: SessionGame, to q: inout Quarter) {
        func line(_ id: UUID, team: UUID, _ change: (inout Line) -> Void) {
            var l = q.lines[id] ?? Line()
            change(&l)
            q.lines[id] = l
            if q.teams[id] == nil { q.teams[id] = team }
        }
        switch e.kind {
        case .points(let n):
            q.teamPoints[e.teamId, default: 0] += n
            line(e.playerId, team: e.teamId) { l in
                l.points += n
                if n == 1 && game.oneIsFreeThrow { l.freeThrows.made += 1; l.freeThrows.attempts += 1 }
                else { l.fieldGoals.made += 1; l.fieldGoals.attempts += 1 }
            }
            if let a = e.assistId { line(a, team: e.teamId) { $0.assists += 1 } }
        case .miss:
            let value = e.shotValue ?? game.basketValue
            line(e.playerId, team: e.teamId) { l in
                if value == 1 && game.oneIsFreeThrow { l.freeThrows.attempts += 1 } else { l.fieldGoals.attempts += 1 }
            }
        case .rebound: line(e.playerId, team: e.teamId) { $0.rebounds += 1 }
        case .block: line(e.playerId, team: e.teamId) { $0.blocks += 1 }
        case .foul: line(e.playerId, team: e.teamId) { $0.fouls += 1 }
        case .steal:
            line(e.playerId, team: e.teamId) { $0.steals += 1 }
            // A steal naming who lost the ball counts their turnover too.
            if let loser = e.counterpartId, let loserTeam = e.counterpartTeamId {
                line(loser, team: loserTeam) { $0.turnovers += 1 }
            }
        case .turnover:
            // Named after a steal ("taken from?"): the steal is already counted.
            line(e.playerId, team: e.teamId) { $0.turnovers += 1 }
        }
    }
}
