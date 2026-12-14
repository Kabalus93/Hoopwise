import Foundation

/// WHO GETS THE MOST TAPS GOES ON TOP (14 Dec 2026, Luther: "predict from the
/// beginning of the game the players who are more likely to get stats so while
/// scoring live I don't need to search too long … the ones less likely to
/// score move to the bottom"). Pure.
///
/// A player's ACTIVITY is how many things the coach records for them in a
/// game — baskets, misses, rebounds, assists, steals, blocks, turnovers,
/// fouls — over their recent games (the skill graph's window: the last eight
/// weeks, or the latest ten). Few games are pulled toward the group's
/// middle, so one big game does not put a newcomer on top. A player with no
/// games sits in the middle.
///
/// The order is decided ONCE, when the game appears: the live screen keeps
/// it for the whole game (a sub takes the place of the player who went off),
/// so cards never move under the coach's finger.
enum CourtOrder {
    /// Games of the group's middle a player's own record is weighed against.
    static let priorGames = 3.0

    /// Things recorded for a player in one game.
    static func events(_ line: GameLedger.Line) -> Double {
        let shots: Double = line.baskets + Double(line.missed ?? 0)
        let counted: Int = line.rebounds + line.assists + line.steals + line.blocks
        let mistakes: Int = (line.turnovers ?? 0) + (line.fouls ?? 0)
        return shots + Double(counted) + Double(mistakes)
    }

    /// Expected events a game for every player with a recent game, leaving
    /// out the game being played.
    static func activity(lines: [UUID: [GameLedger.Line]], excludingGame: UUID? = nil,
                         now: Date = Date()) -> [UUID: Double] {
        var raw: [UUID: (sum: Double, games: Double)] = [:]
        for (player, all) in lines {
            let mine = GameLedger.recent(all.filter { $0.gameId != excludingGame }, now: now)
            guard !mine.isEmpty else { continue }
            raw[player] = (mine.reduce(0) { $0 + events($1) }, Double(mine.count))
        }
        guard !raw.isEmpty else { return [:] }
        let middle = median(raw.values.map { $0.sum / $0.games })
        return raw.mapValues { ($0.sum + middle * priorGames) / ($0.games + priorGames) }
    }

    /// The floor's slots (indices into `ids`) from the most active player to
    /// the least. Ties and players without games keep the lineup's order;
    /// players without games count as the group's middle.
    static func order(_ ids: [UUID], activity: [UUID: Double]) -> [Int] {
        let known = ids.compactMap { activity[$0] }
        let middle = known.isEmpty ? 0 : median(known)
        return ids.indices.sorted { a, b in
            let x = activity[ids[a]] ?? middle, y = activity[ids[b]] ?? middle
            return x != y ? x > y : a < b
        }
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}
