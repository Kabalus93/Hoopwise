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
/// How the live screen orders a team's floor (14 Dec 2026, Luther: "make it
/// an option … fixed (doesn't change during the game) or dynamic (continues
/// predicting and arranging during the game)"). Chosen on the setup page,
/// stored on the game (`SessionGame.floorOrder`), remembered on the device.
enum FloorOrder: String, CaseIterable, Identifiable, Sendable {
    /// The lineup as set up — no prediction.
    case lineup
    /// Busiest first, decided when the game appears and kept for it.
    case fixed
    /// Busiest first, worked out again as the game goes — what each player
    /// has done in this game counts too. Moves only once the coach has
    /// stopped tapping for a moment, never under a finger.
    case dynamic

    var id: String { rawValue }
    static let defaultsKey = "game.floorOrder"

    /// The game's choice; a game made before the choice is fixed.
    init(game: SessionGame) { self = game.floorOrder.flatMap(FloorOrder.init(rawValue:)) ?? .fixed }

    func title(chinese: Bool) -> String {
        switch self {
        case .lineup:  return chinese ? "按阵容" : "Lineup"
        case .fixed:   return chinese ? "预测 · 固定" : "Predicted · fixed"
        case .dynamic: return chinese ? "预测 · 实时" : "Predicted · live"
        }
    }

    func explanation(chinese: Bool) -> String {
        switch self {
        case .lineup:
            return chinese ? "球员按阵容顺序排列，比赛中不变。" : "Players stay in the lineup's order."
        case .fixed:
            return chinese ? "按以往比赛预测，最可能有数据的球员排在最上面；整场比赛顺序不变。"
                           : "Most likely to get stats on top, from their past games. The order stays for the whole game."
        case .dynamic:
            return chinese ? "按以往比赛和本场表现，比赛中持续重新排列；你停下来几秒后才移动，不会在手指下移动。"
                           : "Most likely to get stats on top, from past games and this one, rearranged as the game goes — only after a pause in your taps."
        }
    }
}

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

    /// Things recorded for each player in the game being played (a basket
    /// counted once, whatever it was worth).
    static func live(_ game: SessionGame) -> [UUID: Double] {
        var out: [UUID: Double] = [:]
        for st in game.playerStats {
            let baskets = Double(st.points) / Double(max(1, game.basketValue))
            let rest: Int = st.misses + st.rebounds + st.assists + st.steals + st.blocks
            let mistakes: Int = st.turnovers + st.fouls
            out[st.playerId, default: 0] += baskets + Double(rest) + Double(mistakes)
        }
        return out
    }

    /// DYNAMIC: what a player is expected to do in a game (their history,
    /// the group's middle without one) plus what they have done in this one.
    static func dynamic(history: [UUID: Double], game: SessionGame) -> [UUID: Double] {
        let now = live(game)
        let middle = median(Array(history.values))
        let everyone = Set(game.teams.flatMap(\.playerIds) + (game.commonBench ?? []))
            .union(now.keys).union(history.keys)
        var out: [UUID: Double] = [:]
        for id in everyone { out[id] = (history[id] ?? middle) + (now[id] ?? 0) }
        return out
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
