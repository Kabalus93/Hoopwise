import Foundation

// Lifted from Hoopwise/Views/Coaching/LiveCourt.swift (14 Dec 2026) so the
// native Mac game window reads a press the same way. Unchanged.

/// What a press on a card means. Pure, so it can be tested.
enum CourtGesture {
    enum Outcome: Equatable {
        case bucket(assist: UUID?)
        /// The player lost the ball to `by` (their steal, the player's turnover).
        case steal(by: UUID, team: UUID)
        /// The player lost the ball to a team with no players in the app (a
        /// Game Day opponent's score pad): their turnover, nobody's steal.
        case lost(to: UUID)
        case miss
        case rebound
        case nothing
    }

    /// A press that moves more than this before the hold completes is a drag.
    static let dragThreshold: CGFloat = 10

    static func outcome(scheme: GameScoringScheme, moved: Bool, held: Bool, team: UUID,
                        target: (player: UUID, team: UUID)?, reboundOpen: Bool,
                        pad: UUID? = nil) -> Outcome {
        if moved {
            if let target {
                return target.team == team ? .bucket(assist: target.player) : .steal(by: target.player, team: target.team)
            }
            if let pad, pad != team { return .lost(to: pad) }
            // Let go away from every card: a completed hold is still a basket.
            return scheme == .classic || held ? .bucket(assist: nil) : .nothing
        }
        if held { return .bucket(assist: nil) }
        if reboundOpen { return .rebound }
        return scheme == .classic ? .bucket(assist: nil) : .miss
    }
}
