import Foundation

// Lifted from Hoopwise/Views/Coaching/LiveCourt.swift (14 Dec 2026) so the
// native Mac app reads the same device settings. Unchanged.

/// How a tap on a player is read.
enum GameScoringScheme: String, CaseIterable, Identifiable {
    /// Tap = miss, hold = basket (the court board's own scheme).
    case tapMiss
    /// Tap = basket; misses come from the MISS button.
    case classic

    var id: String { rawValue }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .tapMiss: zh ? "点击 = 不中" : "Tap = miss"
        case .classic: zh ? "经典" : "Classic"
        }
    }

    func detail(chinese zh: Bool) -> String {
        switch self {
        case .tapMiss:
            zh ? "点击球员 = 投篮不中（接着点抢到篮板的人）· 按住 = 进球 · 拖到队友 = 助攻 · 拖到对手 = 抢断"
               : "Tap a player = a miss (then tap who got the rebound) · hold = a basket · drag onto a teammate = assist · onto an opponent = steal"
        case .classic:
            zh ? "点击球员 = 进球 · 把「不中」拖到投篮的人 · 拖到队友 = 助攻 · 拖到对手 = 抢断"
               : "Tap a player = a basket · drag MISS onto the shooter · drag onto a teammate = assist · onto an opponent = steal"
        }
    }
}

/// Settings → Game scoring (device settings — they follow the coach's hand,
/// not the team).
enum GameScoringSettings {
    static let schemeKey = "game.scoring.scheme"
    static let holdKey = "game.scoring.hold"
    static let hapticsKey = "game.scoring.haptics"
    /// The ids of the first games shown with the hint line.
    static let hintKey = "game.scoring.hintGames"

    static let defaultHold = 0.3
    static let holdRange: ClosedRange<Double> = 0.2...0.6
    /// How long "Rebound?" waits after a miss.
    static let reboundSeconds = 5.0
    /// The hint line shows for the coach's first games on the board.
    static let hintGames = 3
    /// A player with this many fouls is out (FIBA); shown in red, not enforced.
    static let foulOut = 5
    /// From this many team fouls in a period the other team shoots (FIBA).
    static let teamFoulPenalty = 5

    static var scheme: GameScoringScheme {
        GameScoringScheme(rawValue: UserDefaults.standard.string(forKey: schemeKey) ?? "") ?? .tapMiss
    }
    static var hold: Double { clampHold(UserDefaults.standard.object(forKey: holdKey) as? Double ?? defaultHold) }
    static func clampHold(_ value: Double) -> Double { min(holdRange.upperBound, max(holdRange.lowerBound, value)) }
    static var haptics: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }

    /// Whether the hint line shows for this game: one of the coach's first
    /// three games on the board (the game is remembered on first sight).
    static func showsHint(gameId: UUID, defaults: UserDefaults = .standard) -> Bool {
        var seen = defaults.stringArray(forKey: hintKey) ?? []
        if seen.contains(gameId.uuidString) { return true }
        guard seen.count < hintGames else { return false }
        seen.append(gameId.uuidString)
        defaults.set(seen, forKey: hintKey)
        return true
    }
}

