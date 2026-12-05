import Foundation

// THE GAME PAGE — THIS SESSION ONLY (5 Dec 2026, Luther: "class-wide findings
// on a single game's page … decide what belongs on the game page and what
// belongs on the class page"). What happened in this session's games, each
// player's numbers a game against THEIR OWN usual, and who was present and
// never got on. No class-wide findings: those are on the class page
// (Services/ClassInsights.swift). Pure.
//
// · A player's USUAL = their numbers a game over their games BEFORE this
//   session — the latest ten, in any class — and it needs five; under five
//   there is no usual (a dash), never a guess.
// · A number STANDS OUT (the page's one accent) when it is a point or more
//   away from the usual AND half the usual or more away.
// · Turnovers show only where they were counted, and their usual only over
//   earlier games that counted them.

enum SessionGameSummary {
    static let usualGames = 10
    static let minimumUsualGames = 5

    enum Stat: String, CaseIterable, Identifiable {
        case points, rebounds, assists, steals, turnovers, fouls
        var id: String { rawValue }

        func title(chinese zh: Bool) -> String {
            switch self {
            case .points: zh ? "得分" : "PTS"
            case .rebounds: zh ? "篮板" : "REB"
            case .assists: zh ? "助攻" : "AST"
            case .steals: zh ? "抢断" : "STL"
            case .turnovers: zh ? "失误" : "TO"
            case .fouls: zh ? "犯规" : "PF"
            }
        }
    }

    struct Row: Identifiable, Equatable {
        var id: UUID { playerId }
        let playerId: UUID
        /// Games played in this session, and the earlier games the usual stands on.
        let games: Int
        let usualGames: Int
        /// A game, this session; nil = not counted (turnovers).
        let now: [Stat: Double]
        /// A game, usually; empty under the floor.
        let usual: [Stat: Double]
        let standsOut: Set<Stat>
    }

    struct Report: Equatable {
        var rows: [Row] = []
        var games = 0
        /// Marked present at this session and in none of its games.
        var presentNotPlayed: [UUID] = []
        /// Turnovers were counted in one of this session's games.
        var countsTurnovers = false
        /// Fouls were counted in one of this session's games.
        var countsFouls = false
    }

    private struct Tally {
        var games = 0, points = 0, rebounds = 0, assists = 0, steals = 0
        var turnovers = 0, turnoverGames = 0
        var fouls = 0, foulGames = 0

        mutating func add(_ game: SessionGame, _ player: UUID) {
            games += 1
            let line = game.stats(for: player)
            points += line?.points ?? 0
            rebounds += line?.rebounds ?? 0
            assists += line?.assists ?? 0
            steals += line?.steals ?? 0
            if game.countsTurnovers { turnoverGames += 1; turnovers += line?.turnovers ?? 0 }
            if game.countsFouls { foulGames += 1; fouls += line?.fouls ?? 0 }
        }

        var perGame: [Stat: Double] {
            guard games > 0 else { return [:] }
            let n = Double(games)
            var out: [Stat: Double] = [.points: Double(points) / n, .rebounds: Double(rebounds) / n,
                                       .assists: Double(assists) / n, .steals: Double(steals) / n]
            if turnoverGames > 0 { out[.turnovers] = Double(turnovers) / Double(turnoverGames) }
            if foulGames > 0 { out[.fouls] = Double(fouls) / Double(foulGames) }
            return out
        }
    }

    static func standsOut(now: Double, usual: Double) -> Bool {
        abs(now - usual) >= max(1, 0.5 * usual)
    }

    /// `excluding` = staff coaches playing along (never a row).
    static func make(session: SessionEvent, sessions: [SessionEvent], excluding: Set<UUID> = []) -> Report {
        var report = Report()
        let played = session.games.filter(GameStatsReport.played)
        report.games = played.count
        report.countsTurnovers = played.contains(where: \.countsTurnovers)
        report.countsFouls = played.contains(where: \.countsFouls)
        guard !played.isEmpty else { return report }

        var tonight: [UUID: Tally] = [:]
        for game in played {
            for player in game.participants.keys where !excluding.contains(player) {
                tonight[player, default: Tally()].add(game, player)
            }
        }

        // Every earlier game of tonight's players, newest first.
        var before: [UUID: [(date: Date, game: SessionGame)]] = [:]
        for other in sessions where other.id != session.id && other.startTime < session.startTime
            && !SessionLifecycle.didNotHappen(other) {
            for game in other.games where GameStatsReport.played(game) {
                for player in game.participants.keys where tonight[player] != nil {
                    before[player, default: []].append((other.startTime, game))
                }
            }
        }

        for (player, tally) in tonight {
            var usual = Tally()
            for item in (before[player] ?? []).sorted(by: { $0.date > $1.date }).prefix(usualGames) {
                usual.add(item.game, player)
            }
            let now = tally.perGame
            let typical = usual.games >= minimumUsualGames ? usual.perGame : [:]
            var out = Set<Stat>()
            for stat in Stat.allCases {
                if let a = now[stat], let b = typical[stat], standsOut(now: a, usual: b) { out.insert(stat) }
            }
            report.rows.append(Row(playerId: player, games: tally.games, usualGames: usual.games,
                                   now: now, usual: typical, standsOut: out))
        }
        // Who stood out most first, then the scorers; the same order every time.
        report.rows.sort { a, b in
            if a.standsOut.count != b.standsOut.count { return a.standsOut.count > b.standsOut.count }
            let x = a.now[.points] ?? 0, y = b.now[.points] ?? 0
            return x != y ? x > y : a.playerId.uuidString < b.playerId.uuidString
        }

        if !session.actualAttendeeIds.isEmpty {
            report.presentNotPlayed = session.actualAttendeeIds.filter { tonight[$0] == nil && !excluding.contains($0) }
        }
        return report
    }
}
