import Foundation

// WHAT A GAME RECAP SAYS (8 Dec 2026, Luther: "Highlight should be for each
// team's stat leader. If the same player leads in more than one category do
// not repeat the card, just mention it. Be aware of record-breaking
// performances on the team level and individual level — most points, most
// rebounds, triple-double, double-double and other outstanding achievements.
// The page is consulted live by athletes right after the game, or I read it
// out to them."). Pure: the view hands it the game, the class's earlier
// games and how to name people.

nonisolated enum RecapStat: String, CaseIterable, Hashable {
    case points, rebounds, assists, steals, blocks

    func value(_ s: SessionPlayerStats) -> Int {
        switch self {
        case .points: s.points
        case .rebounds: s.rebounds
        case .assists: s.assists
        case .steals: s.steals
        case .blocks: s.blocks
        }
    }

    func short(chinese zh: Bool) -> String {
        switch self {
        case .points: zh ? "得分" : "PTS"
        case .rebounds: zh ? "篮板" : "REB"
        case .assists: zh ? "助攻" : "AST"
        case .steals: zh ? "抢断" : "STL"
        case .blocks: zh ? "盖帽" : "BLK"
        }
    }

    func noun(_ n: Int, chinese zh: Bool) -> String {
        if zh { return short(chinese: true) }
        switch self {
        case .points: return n == 1 ? "point" : "points"
        case .rebounds: return n == 1 ? "rebound" : "rebounds"
        case .assists: return n == 1 ? "assist" : "assists"
        case .steals: return n == 1 ? "steal" : "steals"
        case .blocks: return n == 1 ? "block" : "blocks"
        }
    }

    /// The least a single-game number must reach to count as a record or a
    /// career high (a "record" of one rebound is noise).
    var recordFloor: Int { self == .points ? 6 : 3 }
    var careerFloor: Int { self == .points ? 4 : 2 }
}

nonisolated enum GameRecapFacts {

    // MARK: Leaders

    struct Leader: Equatable {
        let playerId: UUID
        /// Categories this player leads their team in (alone or tied).
        var leads: [RecapStat]
        /// Of those, the ones another teammate shares.
        var shared: [RecapStat]
    }

    /// The player-of-the-game weighting (the recap's crown, and tie-breaks).
    static func contribution(_ s: SessionPlayerStats) -> Double {
        Double(s.points) + Double(s.rebounds) * 1.2 + Double(s.assists) * 1.5 + Double(s.steals + s.blocks) * 1.5
    }

    /// Each category's leader on a team: the highest number above zero. A tie
    /// goes to the tied player with the better game overall and is marked
    /// shared — so a team's leaders never become its whole roster. ONE entry
    /// per player whatever they lead — most categories first, then points.
    static func leaders(of lines: [SessionPlayerStats]) -> [Leader] {
        var byPlayer: [UUID: Leader] = [:]
        var order: [UUID] = []
        for stat in RecapStat.allCases {
            guard let best = lines.map({ stat.value($0) }).max(), best > 0 else { continue }
            let top = lines.filter { stat.value($0) == best }
                .sorted { contribution($0) != contribution($1) ? contribution($0) > contribution($1) : $0.playerId.uuidString < $1.playerId.uuidString }
            guard let line = top.first else { continue }
            if byPlayer[line.playerId] == nil {
                byPlayer[line.playerId] = Leader(playerId: line.playerId, leads: [], shared: [])
                order.append(line.playerId)
            }
            byPlayer[line.playerId]?.leads.append(stat)
            if top.count > 1 { byPlayer[line.playerId]?.shared.append(stat) }
        }
        let points = Dictionary(lines.map { ($0.playerId, $0.points) }, uniquingKeysWith: max)
        return order.compactMap { byPlayer[$0] }.sorted {
            $0.leads.count != $1.leads.count ? $0.leads.count > $1.leads.count
                : (points[$0.playerId] ?? 0) > (points[$1.playerId] ?? 0)
        }
    }

    /// Where a number stands among everyone in the game (1 = the most;
    /// ties share a place).
    static func rank(_ stat: RecapStat, _ value: Int, in lines: [SessionPlayerStats]) -> Int {
        1 + lines.filter { stat.value($0) > value }.count
    }

    // MARK: Team comparison

    struct Comparison: Identifiable {
        var id: String { label }
        let label: String
        let left: Double
        let right: Double
        let text: (left: String, right: String)
        /// Fewer is better (turnovers, fouls).
        var lowerIsBetter = false
    }

    static func comparison(game: SessionGame, left: GameTeam, right: GameTeam, chinese zh: Bool) -> [Comparison] {
        let l = lines(of: left, in: game), r = lines(of: right, in: game)
        func sum(_ lines: [SessionPlayerStats], _ k: KeyPath<SessionPlayerStats, Int>) -> Int { lines.reduce(0) { $0 + $1[keyPath: k] } }
        var out: [Comparison] = []
        if game.tracksShots == true {
            func fg(_ team: [SessionPlayerStats]) -> (Int, Int) {
                team.reduce((0, 0)) { acc, line in
                    let s = game.shooting(for: line.playerId) ?? (0, 0)
                    return (acc.0 + s.made, acc.1 + s.attempts)
                }
            }
            let a = fg(l), b = fg(r)
            if a.1 + b.1 > 0 {
                let pa = a.1 > 0 ? Double(a.0) / Double(a.1) : 0, pb = b.1 > 0 ? Double(b.0) / Double(b.1) : 0
                out.append(Comparison(label: zh ? "投篮命中率" : "Field goal %", left: pa, right: pb,
                                      text: ("\(Int((pa * 100).rounded()))%", "\(Int((pb * 100).rounded()))%")))
            }
        }
        let rows: [(String, KeyPath<SessionPlayerStats, Int>, Bool)] = [
            (zh ? "篮板" : "Rebounds", \.rebounds, false),
            (zh ? "助攻" : "Assists", \.assists, false),
            (zh ? "抢断" : "Steals", \.steals, false),
            (zh ? "盖帽" : "Blocks", \.blocks, false),
        ] + (game.countsTurnovers ? [(zh ? "失误" : "Turnovers", \SessionPlayerStats.turnovers, true)] : [])
          + (game.countsFouls ? [(zh ? "犯规" : "Fouls", \SessionPlayerStats.fouls, true)] : [])
        for (label, key, lower) in rows {
            let a = sum(l, key), b = sum(r, key)
            out.append(Comparison(label: label, left: Double(a), right: Double(b), text: ("\(a)", "\(b)"), lowerIsBetter: lower))
        }
        // Baskets off a pass, each side — only with enough logged baskets.
        let bl = game.baskets.filter { $0.teamId == left.id }, br = game.baskets.filter { $0.teamId == right.id }
        if bl.count + br.count >= 6 {
            func share(_ b: [GameBasket]) -> Double { b.isEmpty ? 0 : Double(b.filter { $0.assisterId != nil }.count) / Double(b.count) }
            let a = share(bl), b = share(br)
            out.append(Comparison(label: zh ? "传球得分占比" : "Baskets off a pass", left: a, right: b,
                                  text: ("\(Int((a * 100).rounded()))%", "\(Int((b * 100).rounded()))%")))
        }
        return out
    }

    static func lines(of team: GameTeam, in game: SessionGame) -> [SessionPlayerStats] {
        game.participantLines.filter { game.participants[$0.playerId] == team.id || (game.participants[$0.playerId] == nil && team.playerIds.contains($0.playerId)) }
    }

    /// A team's record in this session up to and including this game,
    /// matched by its name (the colour) — "2–1 today".
    static func sessionRecord(of team: GameTeam, through game: SessionGame, in games: [SessionGame]) -> (wins: Int, losses: Int)? {
        var w = 0, l = 0
        let pool = games.filter { $0.id != game.id && $0.gameNumber < game.gameNumber && $0.status == .completed } + [game]
        for g in pool {
            let active = g.activeTeams.isEmpty ? g.teams : g.activeTeams
            guard active.count == 2, let me = active.first(where: { $0.name == team.name }),
                  let other = active.first(where: { $0.id != me.id }) else { continue }
            let a = g.score(for: me.id), b = g.score(for: other.id)
            if a > b { w += 1 } else if b > a { l += 1 }
        }
        return w + l > 0 ? (w, l) : nil
    }

    // MARK: Achievements

    enum Kind: Int, Comparable {
        case classRecord, tripleDouble, teamRecord, doubleDouble, careerHigh, perfectShooting,
             firstPoints, fullStatSheet, everyoneScored, connection
        static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
    }

    struct Achievement: Identifiable {
        let id = UUID()
        let kind: Kind
        /// Whose it is: a player, else a team.
        var playerId: UUID?
        var teamId: UUID?
        /// The big figure ("12", "4/4", "×3") and what it counts ("PTS").
        let figure: String
        let unit: String
        /// The orange line ("NO.1 · CLASS RECORD").
        let title: String
        /// One sentence a coach can read out.
        let detail: String
    }

    /// Everything outstanding about this game, most remarkable first.
    /// `history` = the class's earlier played games (any session).
    static func achievements(game: SessionGame, history: [SessionGame], name: (UUID) -> String,
                             teamName: (GameTeam) -> String, chinese zh: Bool) -> [Achievement] {
        var out: [Achievement] = []
        let lines = game.participantLines
        let earlierLines = history.flatMap(\.participantLines)
        let enoughHistory = history.count >= 5

        // Individual numbers: class records, then career highs.
        var claimed = Set<String>()
        for stat in RecapStat.allCases {
            guard enoughHistory, let best = lines.map({ stat.value($0) }).max(), best >= stat.recordFloor else { continue }
            let old = earlierLines.map { stat.value($0) }.max() ?? 0
            guard best > old else { continue }
            let holders = lines.filter { stat.value($0) == best }
            guard holders.count == 1, let h = holders.first else { continue }
            claimed.insert("\(h.playerId)\(stat)")
            out.append(Achievement(kind: .classRecord, playerId: h.playerId, figure: "\(best)", unit: stat.short(chinese: zh),
                                   title: zh ? "第一 · 班级纪录" : "NO.1 · CLASS RECORD",
                                   detail: old > 0
                                       ? (zh ? "单场\(stat.short(chinese: true))新纪录，比原纪录 \(old) 多 \(best - old)"
                                             : "Most \(stat.noun(2, chinese: false)) in a game in this class · old record \(old)")
                                       : (zh ? "本班单场\(stat.short(chinese: true))最高" : "Most \(stat.noun(2, chinese: false)) in a game in this class")))
        }
        for line in lines {
            let mine = history.compactMap { g in g.participantLines.first { $0.playerId == line.playerId } }
            // Double- and triple-doubles.
            let tens = RecapStat.allCases.filter { $0.value(line) >= 10 }
            if tens.count >= 2 {
                let parts = tens.map { "\($0.value(line)) \($0.short(chinese: zh))" }.joined(separator: " · ")
                let triple = tens.count >= 3
                out.append(Achievement(kind: triple ? .tripleDouble : .doubleDouble, playerId: line.playerId,
                                       figure: tens.map { "\($0.value(line))" }.joined(separator: "·"), unit: tens.map { $0.short(chinese: zh) }.joined(separator: "·"),
                                       title: triple ? (zh ? "三双" : "TRIPLE-DOUBLE") : (zh ? "两双" : "DOUBLE-DOUBLE"),
                                       detail: parts))
            }
            // Career highs (not where a class record already says it).
            if mine.count >= 3 {
                for stat in RecapStat.allCases where !claimed.contains("\(line.playerId)\(stat)") {
                    let v = stat.value(line), old = mine.map { stat.value($0) }.max() ?? 0
                    guard v >= stat.careerFloor, v > old else { continue }
                    out.append(Achievement(kind: .careerHigh, playerId: line.playerId, figure: "\(v)", unit: stat.short(chinese: zh),
                                           title: zh ? "个人新高" : "CAREER HIGH",
                                           detail: zh ? "比之前最好的 \(old) 多 \(v - old) · 共 \(mine.count + 1) 场"
                                                      : "↑ \(v - old) on their best of \(old) · \(mine.count) earlier games"))
                }
                // First points in a game, after games without any.
                if line.points > 0, mine.count >= 2, mine.allSatisfy({ $0.points == 0 }) {
                    out.append(Achievement(kind: .firstPoints, playerId: line.playerId, figure: "\(line.points)", unit: zh ? "得分" : "PTS",
                                           title: zh ? "首次得分" : "FIRST POINTS",
                                           detail: zh ? "第 \(mine.count + 1) 场比赛里第一次得分" : "Their first points, in game \(mine.count + 1)"))
                }
            }
            // Perfect shooting.
            if let s = game.shooting(for: line.playerId), s.made >= 3, s.made == s.attempts {
                out.append(Achievement(kind: .perfectShooting, playerId: line.playerId, figure: "\(s.made)/\(s.attempts)", unit: zh ? "投篮" : "FG",
                                       title: zh ? "百发百中" : "PERFECT SHOOTING",
                                       detail: zh ? "\(s.attempts) 投全中" : "Made every one of \(s.attempts) shots"))
            }
            // Something in every column.
            if RecapStat.allCases.allSatisfy({ $0.value(line) > 0 }) {
                out.append(Achievement(kind: .fullStatSheet, playerId: line.playerId, figure: "5", unit: zh ? "项" : "OF 5",
                                       title: zh ? "全面开花" : "FILLED THE STAT SHEET",
                                       detail: RecapStat.allCases.map { "\($0.value(line)) \($0.short(chinese: zh))" }.joined(separator: " · ")))
            }
        }

        // Team level.
        let active = game.activeTeams.isEmpty ? game.teams : game.activeTeams
        if active.count == 2, !game.gameType.isIndividual {
            let pastTeamGames = history.filter { g in
                let a = g.activeTeams.isEmpty ? g.teams : g.activeTeams
                return a.count == 2 && !g.gameType.isIndividual
            }
            if pastTeamGames.count >= 5 {
                let oldScore = pastTeamGames.flatMap { g in (g.activeTeams.isEmpty ? g.teams : g.activeTeams).map { g.score(for: $0.id) } }.max() ?? 0
                let oldMargin = pastTeamGames.map { g -> Int in
                    let a = g.activeTeams.isEmpty ? g.teams : g.activeTeams
                    return abs(g.score(for: a[0].id) - g.score(for: a[1].id))
                }.max() ?? 0
                let oldAssists = pastTeamGames.flatMap { g in
                    (g.activeTeams.isEmpty ? g.teams : g.activeTeams).map { t in Self.lines(of: t, in: g).reduce(0) { $0 + $1.assists } }
                }.max() ?? 0
                let scores = active.map { game.score(for: $0.id) }
                if let i = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[i] >= 8, scores[i] > oldScore, scores[0] != scores[1] {
                    out.append(Achievement(kind: .teamRecord, teamId: active[i].id, figure: "\(scores[i])", unit: zh ? "得分" : "PTS",
                                           title: zh ? "球队纪录 · 单场得分" : "TEAM RECORD · POINTS",
                                           detail: zh ? "本班球队单场最高分，原纪录 \(oldScore)" : "Most points by a team in this class · old mark \(oldScore)"))
                }
                let margin = abs(scores[0] - scores[1])
                if margin >= 6, margin > oldMargin, let w = scores[0] > scores[1] ? active.first : active.last {
                    out.append(Achievement(kind: .teamRecord, teamId: w.id, figure: "+\(margin)", unit: zh ? "分差" : "MARGIN",
                                           title: zh ? "球队纪录 · 最大分差" : "TEAM RECORD · BIGGEST WIN",
                                           detail: zh ? "本班最大分差胜利，原纪录 \(oldMargin) 分" : "Biggest win in this class · old mark \(oldMargin)"))
                }
                let teamAssists = active.map { t in Self.lines(of: t, in: game).reduce(0) { $0 + $1.assists } }
                if let i = teamAssists.indices.max(by: { teamAssists[$0] < teamAssists[$1] }), teamAssists[i] >= 4,
                   teamAssists[i] > oldAssists, teamAssists[0] != teamAssists[1] {
                    out.append(Achievement(kind: .teamRecord, teamId: active[i].id, figure: "\(teamAssists[i])", unit: zh ? "助攻" : "AST",
                                           title: zh ? "球队纪录 · 助攻" : "TEAM RECORD · ASSISTS",
                                           detail: zh ? "本班球队单场最多助攻，原纪录 \(oldAssists)" : "Most team assists in this class · old mark \(oldAssists)"))
                }
            }
            // Everyone on a team scored.
            for team in active {
                let mine = Self.lines(of: team, in: game)
                if mine.count >= 3, mine.allSatisfy({ $0.points > 0 }) {
                    out.append(Achievement(kind: .everyoneScored, teamId: team.id, figure: "\(mine.count)/\(mine.count)", unit: zh ? "人得分" : "SCORED",
                                           title: zh ? "全员得分" : "EVERYONE SCORED",
                                           detail: zh ? "\(teamName(team))每位上场队员都有得分" : "Every player on \(teamName(team)) scored"))
                }
            }
        }

        // The game's strongest connection.
        let pairs = Dictionary(grouping: game.baskets.compactMap { b in b.assisterId.map { "\($0)>\(b.scorerId)" } }, by: { $0 })
        if let (key, list) = pairs.max(by: { $0.value.count < $1.value.count }), list.count >= 3 {
            let ids = key.split(separator: ">").compactMap { UUID(uuidString: String($0)) }
            if ids.count == 2 {
                out.append(Achievement(kind: .connection, playerId: ids[0], figure: "×\(list.count)", unit: zh ? "助攻" : "AST",
                                       title: zh ? "最佳搭档" : "BEST CONNECTION",
                                       detail: "\(name(ids[0])) → \(name(ids[1]))"))
            }
        }
        return out.sorted { $0.kind < $1.kind }
    }
}
