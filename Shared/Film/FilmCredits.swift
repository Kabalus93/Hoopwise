import Foundation

// WHO DID WHAT IN A CLIP (19 Dec 2026, Luther: "make the New clip pop up …
// more practical for the purpose it serves with bubble profile of the players
// marked present in the session. Tapping on one of them opens … attribute a
// basket (1, 2, 3), an assist or a highlight move"). Pure.
//
// On a GAME FILM the clip card shows the session's players as bubbles instead
// of "Filed under" and Make · Miss · TO · Foul. A credited clip is that
// player's highlight (`FilmCut.players`), so it is in their reel and the
// session's (GameAngles.plays); its name is said for it until the coach types
// one. Never written into the box score — scoring from film does that.

nonisolated enum FilmCredits {
    /// One act a player: the same act again takes it off, another replaces it.
    static func toggled(_ credits: [FilmCredit], player: UUID, act: FilmCreditAct) -> [FilmCredit] {
        var out = credits
        if let i = out.firstIndex(where: { $0.player == player }) {
            if out[i].act == act { out.remove(at: i) } else { out[i].act = act }
        } else {
            out.append(FilmCredit(player: player, act: act))
        }
        return out
    }

    static func act(of player: UUID, in credits: [FilmCredit]) -> FilmCreditAct? {
        credits.first { $0.player == player }?.act
    }

    /// Baskets, then assists, then moves: "Chén 2 pts · ast Wú · Lǐ move".
    static func name(_ credits: [FilmCredit], chinese: Bool, name: (UUID) -> String) -> String {
        let order: [FilmCreditAct] = [.three, .two, .one, .assist, .move]
        let sorted = credits.enumerated().sorted { a, b in
            let ia = order.firstIndex(of: a.element.act) ?? 9, ib = order.firstIndex(of: b.element.act) ?? 9
            return ia == ib ? a.offset < b.offset : ia < ib
        }.map(\.element)
        return sorted.map { credit -> String in
            let who = name(credit.player)
            if let n = credit.act.points { return chinese ? "\(who) 得\(n)分" : "\(who) \(n) pt\(n == 1 ? "" : "s")" }
            switch credit.act {
            case .assist: return chinese ? "\(who) 助攻" : "ast \(who)"
            default: return chinese ? "\(who) 精彩动作" : "\(who) move"
            }
        }.joined(separator: " · ")
    }

    /// A basket in it = a make (for Find's result filter); else nil.
    static func result(_ credits: [FilmCredit]) -> FilmResult? {
        credits.contains { $0.act.points != nil } ? .make : nil
    }

    /// The cut carrying these credits: its players follow them (a highlight
    /// the app made keeps the players its stats gave it).
    static func applied(_ credits: [FilmCredit], to cut: FilmCut) -> FilmCut {
        var out = cut
        out.credits = credits.isEmpty ? nil : credits
        guard !cut.isAuto else { return out }
        var seen = Set<UUID>()
        let players = credits.map(\.player).filter { seen.insert($0).inserted }
        out.players = players.isEmpty ? nil : players
        return out
    }

    /// The bubbles: who was there (the roll call, else everyone expected), then
    /// anyone else on a game's team (a coach who played), each once.
    static func people(present: [UUID], expected: [UUID], onTeams: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ((present.isEmpty ? expected : present) + onTeams).filter { seen.insert($0).inserted }
    }
}
