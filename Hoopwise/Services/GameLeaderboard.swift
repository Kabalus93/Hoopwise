import Foundation

// THE LEADERBOARD (29 Nov 2026, Luther: "a stats leader page would be nice on
// the game page … keep the game records and under set a leaderboard with games
// played, minutes played, points, rebounds, assists, steals, blocks, field goal
// percentage"). One row per player over the games in scope. Pure.
//
// Counting rules are the Games tab's: a game counts once played
// (GameStatsReport.played), sessions that did not happen are left out, a
// player played a game when they are among its PARTICIPANTS (a stat line, the
// floor of the teams that played, or a substitution after the start).
//
// MINUTES = time ON THE COURT with the clock running (29 Nov 2026, Luther),
// counted on the live screen (`SessionGame.secondsOnCourt`). Only games timed
// that way count; a player with none shows "—". The column is always the
// average a timed game (3 Dec 2026) — never a guess from the game's length.
//
// FIELD GOALS: only games that count misses (`tracksShots`) have attempts;
// made = baskets made in those games. A player without such a game has no
// percentage ("—"), never 0 %.
//
// TURNOVERS (5 Dec 2026): only games where one was recorded count them — a
// player without such a game shows "—", never 0. Per game = over those games.
// The column has no leader mark (the most turnovers is no lead).
//
// FOULS (6 Dec 2026): the same rule — only games where one was recorded, "—"
// otherwise, no leader mark.

enum GameLeaderboard {
    enum Column: String, CaseIterable, Identifiable {
        case games, minutes, points, rebounds, assists, steals, blocks, turnovers, fouls, fieldGoal
        var id: String { rawValue }

        func title(chinese: Bool) -> String {
            switch self {
            case .games: chinese ? "场次" : "GP"
            case .minutes: chinese ? "分钟" : "MIN"
            case .points: chinese ? "得分" : "PTS"
            case .rebounds: chinese ? "篮板" : "REB"
            case .assists: chinese ? "助攻" : "AST"
            case .steals: chinese ? "抢断" : "STL"
            case .blocks: chinese ? "盖帽" : "BLK"
            case .turnovers: chinese ? "失误" : "TO"
            case .fouls: chinese ? "犯规" : "PF"
            case .fieldGoal: chinese ? "命中率" : "FG%"
            }
        }

        func long(chinese: Bool) -> String {
            switch self {
            case .games: chinese ? "比赛场次" : "Games played"
            case .minutes: chinese ? "比赛时间" : "Minutes"
            case .points: chinese ? "得分" : "Points"
            case .rebounds: chinese ? "篮板" : "Rebounds"
            case .assists: chinese ? "助攻" : "Assists"
            case .steals: chinese ? "抢断" : "Steals"
            case .blocks: chinese ? "盖帽" : "Blocks"
            case .turnovers: chinese ? "失误" : "Turnovers"
            case .fouls: chinese ? "犯规" : "Fouls"
            case .fieldGoal: chinese ? "投篮命中率" : "Field goal %"
            }
        }

        /// Counting stats change with Per game | Totals; GP, MIN and FG% do not.
        var perGameApplies: Bool { self != .games && self != .fieldGoal && self != .minutes }
    }

    struct Row: Identifiable, Equatable {
        var id: UUID { playerId }
        let playerId: UUID
        var games = 0
        /// Seconds on the court in timed games, and how many were timed.
        var seconds = 0
        var timedGames = 0
        var points = 0
        var rebounds = 0
        var assists = 0
        var steals = 0
        var blocks = 0
        /// Turnovers, and the games that counted them.
        var turnovers = 0
        var turnoverGames = 0
        /// Fouls, and the games that counted them.
        var fouls = 0
        var foulGames = 0
        var made = 0
        var attempts = 0

        var fieldGoal: Double? { attempts > 0 ? Double(made) / Double(attempts) : nil }

        /// The number a column shows (per game or total).
        func value(_ c: Column, perGame: Bool) -> Double? {
            let n = Double(max(games, 1))
            func scaled(_ v: Int) -> Double { perGame ? Double(v) / n : Double(v) }
            switch c {
            case .games: return Double(games)
            case .minutes:
                // Always the AVERAGE a game (3 Dec 2026, Luther: "should not be
                // total minutes but average minutes played per game") — over the
                // games that were timed, in Totals too.
                guard timedGames > 0 else { return nil }
                return Double(seconds) / 60 / Double(timedGames)
            case .points: return scaled(points)
            case .rebounds: return scaled(rebounds)
            case .assists: return scaled(assists)
            case .steals: return scaled(steals)
            case .blocks: return scaled(blocks)
            case .turnovers:
                guard turnoverGames > 0 else { return nil }
                return perGame ? Double(turnovers) / Double(turnoverGames) : Double(turnovers)
            case .fouls:
                guard foulGames > 0 else { return nil }
                return perGame ? Double(fouls) / Double(foulGames) : Double(fouls)
            case .fieldGoal: return fieldGoal
            }
        }
    }

    /// Every player who took part in a played game of these sessions.
    static func rows(sessions: [SessionEvent], excluding: Set<UUID> = []) -> [Row] {
        var out: [UUID: Row] = [:]
        for session in sessions where !SessionLifecycle.didNotHappen(session) {
            for game in session.games where GameStatsReport.played(game) {
                for player in game.participants.keys where !excluding.contains(player) {
                    var row = out[player] ?? Row(playerId: player)
                    row.games += 1
                    if let timed = game.secondsOnCourt, !timed.isEmpty {
                        row.seconds += timed[player] ?? 0
                        row.timedGames += 1
                    }
                    if game.countsTurnovers {
                        row.turnoverGames += 1
                        row.turnovers += game.stats(for: player)?.turnovers ?? 0
                    }
                    if game.countsFouls {
                        row.foulGames += 1
                        row.fouls += game.stats(for: player)?.fouls ?? 0
                    }
                    if let line = game.stats(for: player) {
                        row.points += line.points
                        row.rebounds += line.rebounds
                        row.assists += line.assists
                        row.steals += line.steals
                        row.blocks += line.blocks
                    }
                    if let shot = game.shooting(for: player), shot.attempts > 0 {
                        row.made += shot.made
                        row.attempts += shot.attempts
                    }
                    out[player] = row
                }
            }
        }
        return Array(out.values)
    }

    /// Highest first; a player without a value (no FG%) goes last. Ties by
    /// games, then by points, then by id — the same order every time.
    static func sorted(_ rows: [Row], by column: Column, perGame: Bool) -> [Row] {
        rows.sorted { a, b in
            let x = a.value(column, perGame: perGame), y = b.value(column, perGame: perGame)
            switch (x, y) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                if a.games != b.games { return a.games > b.games }
                if a.points != b.points { return a.points > b.points }
                return a.playerId.uuidString < b.playerId.uuidString
            }
        }
    }

    /// The best value of a column, to mark its leader(s). Nil when nobody has
    /// one, when it is zero, or when everyone has it (a tie for all is no lead).
    static func best(_ rows: [Row], _ column: Column, perGame: Bool) -> Double? {
        guard column != .turnovers, column != .fouls else { return nil }
        let values = rows.compactMap { $0.value(column, perGame: perGame) }
        guard let top = values.max(), top > 0, values.contains(where: { $0 < top - 0.0001 }) else { return nil }
        return top
    }

    /// Whether any game in scope was timed on the court.
    static func timesCourt(_ sessions: [SessionEvent]) -> Bool {
        sessions.contains { s in !SessionLifecycle.didNotHappen(s) && s.games.contains { !($0.secondsOnCourt ?? [:]).isEmpty } }
    }

    /// Whether any game in scope counts misses (else the FG% column says why it is empty).
    static func tracksShots(_ sessions: [SessionEvent]) -> Bool {
        sessions.contains { s in !SessionLifecycle.didNotHappen(s) && s.games.contains { GameStatsReport.played($0) && $0.tracksShots == true } }
    }
}
