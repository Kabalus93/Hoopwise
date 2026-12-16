import SwiftUI

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

// MARK: - Live game stat entry (October 2026, Luther — field use)
//
// One team at a time, every player on screen with no scrolling. The player's
// ROW is the points target: tap = a basket at the selected value; press and
// DRAG to a teammate's row = the basket plus that teammate's assist (a line
// follows the finger; letting go anywhere else = the basket alone). Rebound,
// steal and block are fixed, colour-coded buttons on the right of the row.
// Mistakes are fixed with Undo (the last action, whatever it was) — a hold on
// the row would collide with starting a drag. REB/STL/BLK still remove one on
// a hold (StatPressButton).
//
// STEALS AND TURNOVERS (5 Dec 2026, Luther: "when recording a steal, drag a line
// to the player who lost the ball, the same way assists work. That gives the
// defender a steal and the ball-handler a turnover. Make it skippable for loose
// balls and deflections … add a separate TO button"). With both teams on
// screen (iPad, Mac): press STL and DRAG onto the opponent who lost the ball —
// an orange line follows the finger; a tap, or a drag let go anywhere else, is
// the steal alone. On a phone (one team on screen) a steal is followed for a
// few seconds by "Taken from?" with the other team's players; ignoring it is
// the steal alone. TO is a turnover on their own.

/// One logged stat, so Undo can reverse exactly what was done.
struct GameStatAction: Hashable, Codable {
    enum Kind: Hashable, Codable {
        case points(Int)
        case rebound, steal, block
        /// A missed shot (only in a game that counts them).
        case miss
        /// The ball lost.
        case turnover
        /// A personal foul (the court board's island).
        case foul
    }
    let playerId: UUID
    let teamId: UUID
    let kind: Kind
    /// The passer credited with an assist on a basket.
    var assistId: UUID? = nil
    /// The basket's entry in the game's log (points only), so Undo removes
    /// exactly the one it added.
    var basketId = UUID()
    /// THE OTHER PLAYER OF A STEAL, and their team. On a `.steal`: who lost
    /// the ball (their turnover is counted with it). On a `.turnover`: who
    /// took it — their steal is ALREADY counted (the phone asks "taken
    /// from?" after the steal), so this adds the turnover and the link only.
    var counterpartId: UUID? = nil
    var counterpartTeamId: UUID? = nil
    /// A miss's value — the value selected on the strip (1 = a free throw in
    /// a game whose standard basket is 2 or 3). Nil on everything else.
    var shotValue: Int? = nil
    /// The steal's entry in the game's log, so Undo removes exactly it.
    var stealId = UUID()
    /// When it was logged, and the game clock then (the history's times).
    var at = Date()
    var clock: Int? = nil
    /// The quarter it was logged in (14 Dec 2026; games with quarters only)
    /// — what splits a player's stats by quarter (GameQuarters).
    var period: Int? = nil
    /// "THAT WAS EARLIER" (17 Dec 2026, the game camera): seconds the coach
    /// moved this stat back after logging it late — `at` already holds the
    /// moved time; this says it was moved (the film page lists it to check).
    /// Optional key, written only when set; older builds ignore it.
    var movedEarlier: Int? = nil

    private var stat: StatType {
        switch kind {
        case .points(let n): return .points(n)
        case .rebound: return .rebound
        case .steal: return .steal
        case .block: return .block
        case .miss: return .miss
        case .turnover: return .turnover
        case .foul: return .foul
        }
    }

    /// The steal this action links, when it names both players.
    private var steal: GameSteal? {
        guard let other = counterpartId, let otherTeam = counterpartTeamId else { return nil }
        switch kind {
        case .steal: return GameSteal(id: stealId, stealerId: playerId, loserId: other, teamId: teamId, loserTeamId: otherTeam)
        case .turnover: return GameSteal(id: stealId, stealerId: other, loserId: playerId, teamId: otherTeam, loserTeamId: teamId)
        default: return nil
        }
    }

    func apply(to game: inout SessionGame) {
        if let steal {
            if kind == .steal { game.addSteal(steal) } else { game.attributeSteal(steal) }
            return
        }
        game.addStat(stat, for: playerId, teamId: teamId)
        if kind == .miss, let shotValue { game.noteMissValue(shotValue, for: playerId, delta: 1) }
        if let assistId { game.addStat(.assist, for: assistId, teamId: teamId) }
        if case .points(let n) = kind {
            game.baskets.append(GameBasket(id: basketId, scorerId: playerId, assisterId: assistId,
                                           points: n, teamId: teamId))
        }
    }

    func undo(on game: inout SessionGame) {
        if let steal {
            let logged = game.stealLog?.contains { $0.id == steal.id } == true
            if kind == .steal {
                // Still linked: the steal and the turnover go together. The
                // link already taken back by hand: the steal alone.
                if logged { game.removeSteal(id: steal.id) } else { game.removeStat(.steal, for: playerId, teamId: teamId) }
            } else if logged {
                game.removeAttribution(id: steal.id)
            }
            return
        }
        if kind == .miss { game.noteMissValue(shotValue ?? game.basketValue, for: playerId, delta: -1) }
        game.removeStat(stat, for: playerId, teamId: teamId)
        if let assistId { game.removeStat(.assist, for: assistId, teamId: teamId) }
        game.baskets.removeAll { $0.id == basketId }
    }
}
