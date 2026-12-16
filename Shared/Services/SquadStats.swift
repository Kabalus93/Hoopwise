import Foundation

// STAT CARDS FOR EVERY PLAYER, COACHES INCLUDED, AND A TEAM'S NUMBERS
// (16 Dec 2026, Luther, on the Mac team page: "I need every coach to also
// have their own stats cards, it's interesting to know and keeps the
// competitiveness … make sure there is a difference between an individual's
// stat in a 3v3 vs a 5v5. it should tell … we have developed so far a bunch
// of data analysis to tell who is who and how one performs. use them fully on
// coaches and teams"). Pure.
//
// A GROUP = some players' game-ledger lines: a team's members over the team's
// own sessions (its practices and Game Days), or a coach and everyone they
// played with (the coach's profile).
//
// FORMATS NEVER MIX. Every number on a card is inside ONE format (3v3, 5v5 …;
// "Other" = games whose teams do not show one): 30 points a game in a 3v3 to
// 100 and 8 in a ten-minute 5v5 are different games, and an average over both
// describes neither. A card shows the format chosen and the player's other
// formats as rows under it; where their SHARE of the team's scoring moves
// between formats by eight points or more, the card says so in a line.
//
// LEADS AND RECORDS (the recap's language — gold = a lead, orange = a record):
// a stat's leader in a format is marked only when somebody is behind; a team
// record is the best single game in that format, from three games played.
//
// THE BADGE FROM GAMES. An athlete keeps their badge (ratings + data,
// PlayerBadges). A coach has no ratings, so their animal is read from games
// alone: the trait where they stand furthest above the group, in the group's
// own spread, within one format (three games each, three players). Under
// three quarters of a spread = the Octopus. The reason says the numbers.

enum SquadStats {

    /// Games whose teams do not show a format.
    static let otherFormat = -1
    /// Shots before a shooting number is ranked, marked or read for a badge.
    static let minimumShots = 10
    /// Games in a format before its records are kept.
    static let recordGames = 3
    static let badgeGames = 3
    static let badgeGroup = 3
    static let badgeEdge = 0.75
    /// How far a player's share of the scoring must move between formats
    /// before the card says so, and the games each format needs.
    static let tellShift = 0.08
    static let tellGames = 2

    static func formatKey(_ side: Int?) -> Int { side ?? otherFormat }

    /// "3v3", "Other".
    static func formatLabel(_ key: Int, chinese zh: Bool) -> String {
        key == otherFormat ? (zh ? "其他" : "Other") : GameBox.formatLabel(key)
    }

    // MARK: - The numbers a card shows and a list is sorted by

    enum Stat: String, CaseIterable, Identifiable, Sendable {
        case overall, points, rebounds, assists, steals, blocks, defense, shooting, plusMinus
        var id: String { rawValue }

        /// The stats a lead is marked on.
        static let marked: [Stat] = [.points, .rebounds, .assists, .steals, .blocks, .shooting, .plusMinus]
        /// What a list can be sorted by.
        static let sorts: [Stat] = [.overall, .points, .rebounds, .assists, .defense, .shooting, .plusMinus]
        /// What a team record is kept for.
        static let recorded: [Stat] = [.points, .rebounds, .assists, .steals, .blocks]

        func title(chinese zh: Bool) -> String {
            switch self {
            case .overall: zh ? "比赛评分" : "Game score"
            case .points: zh ? "得分" : "Points"
            case .rebounds: zh ? "篮板" : "Rebounds"
            case .assists: zh ? "助攻" : "Assists"
            case .steals: zh ? "抢断" : "Steals"
            case .blocks: zh ? "盖帽" : "Blocks"
            case .defense: zh ? "抢断 + 盖帽" : "Steals + blocks"
            case .shooting: zh ? "命中率" : "Shooting"
            case .plusMinus: zh ? "正负值" : "Plus-minus"
            }
        }

        func short(chinese zh: Bool) -> String {
            switch self {
            case .overall: zh ? "评分" : "SCORE"
            case .points: zh ? "得分" : "PTS"
            case .rebounds: zh ? "篮板" : "REB"
            case .assists: zh ? "助攻" : "AST"
            case .steals: zh ? "抢断" : "STL"
            case .blocks: zh ? "盖帽" : "BLK"
            case .defense: zh ? "抢+盖" : "STK"
            case .shooting: zh ? "命中" : "FG%"
            case .plusMinus: "+/−"
            }
        }

        /// What a "game score" is made of (the recap's weighting).
        static func gameScoreNote(chinese zh: Bool) -> String {
            zh ? "比赛评分 = 得分 + 篮板 ×1.2 + 助攻 ×1.5 + 抢断和盖帽 ×1.5，取每场平均。"
               : "Game score = points + rebounds ×1.2 + assists ×1.5 + steals and blocks ×1.5, a game."
        }

        /// Whether a value earns a place in the order: nothing recorded ranks nobody.
        func ranks(_ v: Double) -> Bool { self == .plusMinus || v > 0 }

        /// The value a game over these games (nil = not counted).
        func value(_ l: GameBox.Line) -> Double? {
            guard l.games > 0 else { return nil }
            switch self {
            case .overall: return l.contribution / Double(l.games)
            case .points: return l.perGame(l.points)
            case .rebounds: return l.perGame(l.rebounds)
            case .assists: return l.perGame(l.assists)
            case .steals: return l.perGame(l.steals)
            case .blocks: return l.perGame(l.blocks)
            case .defense: return l.perGame(l.steals + l.blocks)
            case .shooting:
                guard let attempts = l.attempts, attempts >= SquadStats.minimumShots else { return nil }
                return l.fieldGoalShare
            case .plusMinus:
                guard let pm = l.plusMinus, l.numbers.plusMinusGames > 0 else { return nil }
                return Double(pm) / Double(l.numbers.plusMinusGames)
            }
        }

        /// One game's value, for a record.
        func single(_ l: GameLedger.Line) -> Int? {
            switch self {
            case .points: l.points
            case .rebounds: l.rebounds
            case .assists: l.assists
            case .steals: l.steals
            case .blocks: l.blocks
            default: nil
            }
        }

        /// The smallest single game worth calling a record.
        var recordFloor: Int {
            switch self {
            case .points: 6
            case .rebounds: 4
            case .assists, .steals: 3
            default: 2
            }
        }

        /// How a value is written on a card ("18.2", "48%", "+3.1").
        func text(_ v: Double) -> String {
            switch self {
            case .shooting: return GameBox.percent(v)
            case .plusMinus:
                let r = (v * 10).rounded() / 10
                return (r > 0 ? "+" : (r < 0 ? "−" : "")) + String(format: "%.1f", abs(r))
            default: return String(format: "%.1f", v)
            }
        }
    }

    // MARK: - Records

    struct Record: Identifiable, Equatable {
        var id: String { "\(format)|\(stat.rawValue)" }
        let stat: Stat
        let format: Int
        let value: Int
        /// Everyone who reached it (a tie shares it), the first to reach it first.
        let holders: [UUID]
        /// When it was first reached.
        let date: Date
    }

    /// One of a player's formats on a card.
    struct FormatLine: Identifiable, Equatable {
        var id: Int { format }
        let format: Int
        let line: GameBox.Line
    }

    // MARK: - A group of players

    struct Group {
        /// Every player's lines, one a game.
        let lines: [UUID: [GameLedger.Line]]
        /// Formats anyone played: sides ascending, Other last.
        let formats: [Int]
        /// Distinct games per format.
        let gamesByFormat: [Int: Int]
        /// The newest game per format.
        let latestByFormat: [Int: Date]
        private let byFormat: [Int: [UUID: GameBox.Line]]
        private let linesByFormat: [Int: [UUID: [GameLedger.Line]]]

        init(lines: [UUID: [GameLedger.Line]]) {
            self.lines = lines
            var grouped: [Int: [UUID: [GameLedger.Line]]] = [:]
            var games: [Int: Set<UUID>] = [:]
            var latest: [Int: Date] = [:]
            for (player, list) in lines {
                for line in list {
                    let key = SquadStats.formatKey(line.side)
                    grouped[key, default: [:]][player, default: []].append(line)
                    games[key, default: []].insert(line.gameId)
                    latest[key] = max(latest[key] ?? .distantPast, line.date)
                }
            }
            latestByFormat = latest
            var boxes: [Int: [UUID: GameBox.Line]] = [:]
            for (format, players) in grouped {
                var out: [UUID: GameBox.Line] = [:]
                for (player, list) in players { out[player] = GameBox.line(player, list) }
                boxes[format] = out
            }
            byFormat = boxes
            linesByFormat = grouped
            gamesByFormat = games.mapValues(\.count)
            formats = grouped.keys.sorted { a, b in
                if a == SquadStats.otherFormat { return false }
                if b == SquadStats.otherFormat { return true }
                return a < b
            }
        }

        var isEmpty: Bool { formats.isEmpty }

        /// The format most games were played in (a tie: the one played most
        /// recently, then the bigger side).
        var mainFormat: Int? {
            formats.max { a, b in
                let ga = gamesByFormat[a] ?? 0, gb = gamesByFormat[b] ?? 0
                if ga != gb { return ga < gb }
                let la = latestByFormat[a] ?? .distantPast, lb = latestByFormat[b] ?? .distantPast
                if la != lb { return la < lb }
                return a < b
            }
        }

        /// The format a page opens on: the one asked for when it is played, else the main one.
        func format(_ asked: Int) -> Int? {
            formats.contains(asked) ? asked : mainFormat
        }

        func line(_ player: UUID, format: Int) -> GameBox.Line? { byFormat[format]?[player] }

        /// Who played in a format.
        func players(in format: Int) -> Set<UUID> { Set(byFormat[format]?.keys.map { $0 } ?? []) }

        /// A player's formats, most games first (a tie: the one they played
        /// most recently, then the bigger side).
        func formats(of player: UUID) -> [FormatLine] {
            func latest(_ f: Int) -> Date { linesByFormat[f]?[player]?.map(\.date).max() ?? .distantPast }
            return formats.compactMap { f in line(player, format: f).map { FormatLine(format: f, line: $0) } }
                .sorted { a, b in
                    if a.line.games != b.line.games { return a.line.games > b.line.games }
                    let la = latest(a.format), lb = latest(b.format)
                    if la != lb { return la > lb }
                    return a.format > b.format
                }
        }

        /// `players` ranked by a stat in a format: those with a value first,
        /// best first (fewer is never better here); the rest after, as given.
        /// A zero ranks nobody (plus-minus aside).
        func ranked(_ players: [UUID], format: Int, by stat: Stat) -> [UUID] {
            let valued = players.enumerated().compactMap { i, p -> (UUID, Double, Int)? in
                guard let l = line(p, format: format), let v = stat.value(l), stat.ranks(v) else { return nil }
                return (p, v, i)
            }
            .sorted { a, b in a.1 != b.1 ? a.1 > b.1 : a.2 < b.2 }
            let first = valued.map(\.0)
            return first + players.filter { !first.contains($0) }
        }

        /// A player's place when `players` are ranked by `stat` (nil = unranked).
        func rank(_ player: UUID, among players: [UUID], format: Int, by stat: Stat) -> Int? {
            guard let l = line(player, format: format), let v = stat.value(l), stat.ranks(v) else { return nil }
            return ranked(players, format: format, by: stat).firstIndex(of: player).map { $0 + 1 }
        }

        /// Each player's leads in a format — only where somebody is behind.
        func leaders(format: Int) -> [UUID: Set<Stat>] {
            var out: [UUID: Set<Stat>] = [:]
            let players = byFormat[format] ?? [:]
            for stat in Stat.marked {
                let values = players.compactMap { p, l in stat.value(l).map { (p, $0) } }
                guard let top = values.map(\.1).max(), values.contains(where: { $0.1 < top - 1e-9 }) else { continue }
                for (p, v) in values where v >= top - 1e-9 { out[p, default: []].insert(stat) }
            }
            return out
        }

        /// The best single games in a format (from `recordGames` games played).
        func records(format: Int) -> [Record] {
            guard (gamesByFormat[format] ?? 0) >= SquadStats.recordGames,
                  let players = linesByFormat[format] else { return [] }
            var out: [Record] = []
            for stat in Stat.recorded {
                var best = 0
                var reached: [(UUID, Date)] = []
                for (player, list) in players {
                    for l in list {
                        guard let v = stat.single(l) else { continue }
                        if v > best { best = v; reached = [(player, l.date)] } else if v == best { reached.append((player, l.date)) }
                    }
                }
                guard best >= stat.recordFloor, !reached.isEmpty else { continue }
                let ordered = reached.sorted { $0.1 < $1.1 }
                var holders: [UUID] = []
                for (p, _) in ordered where !holders.contains(p) { holders.append(p) }
                out.append(Record(stat: stat, format: format, value: best, holders: holders, date: ordered[0].1))
            }
            return out
        }

        /// Their share of their teams' baskets in a format (nil = no baskets).
        func scoringShare(_ player: UUID, format: Int) -> Double? {
            guard let list = linesByFormat[format]?[player] else { return nil }
            let team = list.reduce(0) { $0 + $1.teamBaskets }
            guard team > 0 else { return nil }
            return list.reduce(0) { $0 + $1.baskets } / team
        }

        /// The line that says how a player differs between their two most
        /// played formats — only when their share of the scoring moves.
        func tell(_ player: UUID, chinese zh: Bool) -> String? {
            let played = formats(of: player).filter { $0.line.games >= SquadStats.tellGames && $0.format != SquadStats.otherFormat }
            guard played.count >= 2 else { return nil }
            let pair = Array(played.prefix(2)).sorted { $0.format < $1.format }
            guard let a = scoringShare(player, format: pair[0].format),
                  let b = scoringShare(player, format: pair[1].format),
                  abs(a - b) >= SquadStats.tellShift else { return nil }
            let fa = SquadStats.formatLabel(pair[0].format, chinese: zh), fb = SquadStats.formatLabel(pair[1].format, chinese: zh)
            return zh ? "\(fa) 占全队得分 \(GameBox.percent(a))，\(fb) 占 \(GameBox.percent(b))"
                      : "\(GameBox.percent(a)) of the team's scoring in \(fa), \(GameBox.percent(b)) in \(fb)"
        }

        // MARK: The badge from games

        enum Trait: CaseIterable {
            case pointGuard, shooter, playmaker, finisher, rebounder, defender

            var archetype: PlayerArchetype {
                switch self {
                case .pointGuard: .pointGuard
                case .shooter: .shooter
                case .playmaker: .playmaker
                case .finisher: .finisher
                case .rebounder: .rebounder
                case .defender: .defender
                }
            }

            /// Shares sit on a smaller scale than counts a game.
            var isShare: Bool { self == .pointGuard || self == .shooter }

            func value(_ l: GameBox.Line) -> Double? {
                guard l.games >= SquadStats.badgeGames else { return nil }
                let n = l.numbers
                switch self {
                case .pointGuard:
                    guard n.turnoverGames >= SquadStats.badgeGames, n.turnoverAssists + n.turnovers >= 5 else { return nil }
                    return Double(n.turnoverAssists) / Double(n.turnoverAssists + n.turnovers)
                case .shooter:
                    guard n.attempts >= SquadStats.minimumShots else { return nil }
                    return n.shotPoints / Double(n.attempts)
                case .playmaker: return l.perGame(l.assists)
                case .finisher: return n.basketsByGame.reduce(0, +) / Double(max(1, n.basketsByGame.count))
                case .rebounder: return l.perGame(l.rebounds)
                case .defender: return l.perGame(l.steals + l.blocks)
                }
            }

            func reason(_ mine: Double, _ group: Double, chinese zh: Bool) -> String {
                func one(_ v: Double) -> String { String(format: "%.1f", v) }
                switch self {
                case .pointGuard:
                    return zh ? "控球稳：助攻占助攻加失误的 \(GameBox.percent(mine))（全组 \(GameBox.percent(group))）"
                              : "Takes care of the ball: \(GameBox.percent(mine)) of their assists and turnovers are assists (the group: \(GameBox.percent(group)))"
                case .shooter:
                    return zh ? "投篮突出：每次出手 \(String(format: "%.2f", mine)) 分（全组 \(String(format: "%.2f", group))）"
                              : "Shooting stands out: \(String(format: "%.2f", mine)) points a shot (the group: \(String(format: "%.2f", group)))"
                case .playmaker:
                    return zh ? "助攻突出：场均 \(one(mine))（全组 \(one(group))）" : "Assists stand out: \(one(mine)) a game (the group: \(one(group)))"
                case .finisher:
                    return zh ? "得分突出：场均进 \(one(mine)) 球（全组 \(one(group))）" : "Scoring stands out: \(one(mine)) baskets a game (the group: \(one(group)))"
                case .rebounder:
                    return zh ? "篮板突出：场均 \(one(mine))（全组 \(one(group))）" : "Rebounds stand out: \(one(mine)) a game (the group: \(one(group)))"
                case .defender:
                    return zh ? "抢断加盖帽突出：场均 \(one(mine))（全组 \(one(group))）"
                              : "Steals and blocks stand out: \(one(mine)) a game (the group: \(one(group)))"
                }
            }
        }

        /// The animal a player's games give in a format, with why. Nil =
        /// fewer than three games, or too small a group to compare with.
        func badge(_ player: UUID, format: Int, chinese zh: Bool) -> (archetype: PlayerArchetype, reason: String)? {
            guard let players = byFormat[format], let mine = players[player], mine.games >= SquadStats.badgeGames else { return nil }
            var best: (Trait, Double, Double, Double)?    // trait, edge, mine, group mean
            var compared = false
            for trait in Trait.allCases {
                let values = players.values.compactMap { trait.value($0) }
                guard values.count >= SquadStats.badgeGroup, let own = trait.value(mine) else { continue }
                compared = true
                let mean = values.reduce(0, +) / Double(values.count)
                let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
                let floor = trait.isShare ? 0.05 : max(0.15 * abs(mean), 0.25)
                let edge = (own - mean) / max(variance.squareRoot(), floor)
                if best == nil || edge > best!.1 + 1e-9 { best = (trait, edge, own, mean) }
            }
            guard compared else { return nil }
            guard let best, best.1 >= SquadStats.badgeEdge else {
                return (.allRounder, zh ? "没有单项远超全组——样样都参与" : "Nothing stands far above the group — a hand in everything")
            }
            return (best.0.archetype, best.0.reason(best.2, best.3, chinese: zh))
        }
    }

    // MARK: - A team

    /// The team's own sessions that happened: its practices and Game Days.
    static func sessions(of teamId: UUID, in all: [SessionEvent]) -> [SessionEvent] {
        all.filter { $0.curriculum.teamId == teamId && !SessionLifecycle.didNotHappen($0) }
    }

    /// The team's members over the team's games.
    static func group(teamId: UUID, members: Set<UUID>, sessions all: [SessionEvent], now: Date = Date()) -> Group {
        let lines = GameLedger.lines(sessions: sessions(of: teamId, in: all), now: now)
        return Group(lines: lines.filter { members.contains($0.key) })
    }

    /// How many of the roster were there: marked present, on the session as
    /// a coach, or in one of its games.
    static func there(_ session: SessionEvent, roster: Set<UUID>) -> Int {
        var ids = Set(session.actualAttendeeIds).union(session.curriculum.coachIds)
        for game in session.games where GameStatsReport.played(game) { ids.formUnion(game.participants.keys) }
        return ids.intersection(roster).count
    }

    // MARK: Results

    struct Result: Identifiable, Equatable {
        struct Side: Equatable {
            var name: String
            var colorHex: String
            var score: Int
        }
        enum Kind: Equatable {
            /// The team against an opponent with no players in the app.
            case gameDay(score: GameDayScore, opponent: String, home: Bool)
            /// Two teams of our own players.
            case scrimmage(sides: [Side])
        }
        let id: String
        let sessionId: UUID
        let date: Date
        let kind: Kind
        /// Players a side, nil = not shown.
        let format: Int?
        var isGameDay: Bool { if case .gameDay = kind { true } else { false } }
    }

    /// Every result of the team's sessions, newest first: a Game Day as one
    /// result (its periods added up), each game among ourselves on its own.
    static func results(teamId: UUID, sessions all: [SessionEvent], chinese zh: Bool, now: Date = Date()) -> [Result] {
        var out: [Result] = []
        for session in sessions(of: teamId, in: all) where session.startTime <= now {
            let plan = session.curriculum.gamePlan ?? GamePlan()
            if session.sessionType == .game, let score = GameDay.score(of: session) {
                let first = session.games.first { $0.teams.contains { $0.id == GamePlan.opponentTeamId } && GameStatsReport.played($0) }
                out.append(Result(id: "day|\(session.id)", sessionId: session.id, date: session.startTime,
                                  kind: .gameDay(score: score, opponent: plan.opponentName(chinese: zh), home: plan.isHome),
                                  format: first?.sideSize))
            }
            for game in session.games.sorted(by: { $0.gameNumber < $1.gameNumber })
            where GameStatsReport.played(game) && !game.gameType.isIndividual
                && !game.teams.contains(where: { $0.id == GamePlan.opponentTeamId }) {
                let teams = (game.activeTeams.isEmpty ? game.teams : game.activeTeams).prefix(2)
                guard teams.count == 2 else { continue }
                let sides = teams.map { Result.Side(name: GameTeam.localizedColorName($0.name), colorHex: $0.colorHex, score: game.score(for: $0.id)) }
                out.append(Result(id: "game|\(game.id)", sessionId: session.id, date: session.startTime.addingTimeInterval(Double(game.gameNumber)),
                                  kind: .scrimmage(sides: sides), format: game.sideSize))
            }
        }
        return out.sorted { $0.date > $1.date }
    }

    /// The team's record against opponents.
    struct TeamRecord: Equatable {
        var wins = 0, losses = 0, ties = 0
        var pointsFor = 0, pointsAgainst = 0
        var games: Int { wins + losses + ties }
        var forPerGame: Double { games > 0 ? Double(pointsFor) / Double(games) : 0 }
        var againstPerGame: Double { games > 0 ? Double(pointsAgainst) / Double(games) : 0 }
        /// "4–1", "4–1–1".
        var text: String { ties > 0 ? "\(wins)–\(losses)–\(ties)" : "\(wins)–\(losses)" }
    }

    /// Finished Game Days, every format together (key nil) and by format.
    static func record(_ results: [Result]) -> (all: TeamRecord, byFormat: [Int: TeamRecord]) {
        var all = TeamRecord()
        var byFormat: [Int: TeamRecord] = [:]
        for result in results {
            guard case .gameDay(let score, _, _) = result.kind, score.isFinal else { continue }
            func add(_ r: inout TeamRecord) {
                if score.won { r.wins += 1 } else if score.tied { r.ties += 1 } else { r.losses += 1 }
                r.pointsFor += score.ours
                r.pointsAgainst += score.theirs
            }
            add(&all)
            add(&byFormat[formatKey(result.format), default: TeamRecord()])
        }
        return (all, byFormat)
    }

    // MARK: Who plays well together

    struct Together: Equatable {
        /// Passer → scorer, strongest first (two assists or more).
        var duos: [GameChemistry.Duo] = []
        /// Two players on the same side who win together (four games).
        var pairs: [GameImpact.Pair] = []
        /// Whose sides win, with who they played with and against allowed for
        /// (from `GameImpact.minimumGames` games between two of our sides).
        var winners: [GameImpact.PlayerImpact] = []
        /// Games between two sides of our own players.
        var sideGames = 0
        var isEmpty: Bool { duos.isEmpty && pairs.isEmpty && winners.isEmpty }
    }

    static func together(teamId: UUID, members: Set<UUID>, sessions all: [SessionEvent]) -> Together {
        let mine = sessions(of: teamId, in: all)
        var out = Together()
        out.duos = Array(GameChemistry.summary(sessions: mine).duos
            .filter { members.contains($0.passer) && members.contains($0.scorer) && $0.count >= 2 }
            .prefix(3))
        let games = GameImpact.teamGames(in: mine)
        out.sideGames = games.count
        out.pairs = Array(GameImpact.pairs(games)
            .filter { members.contains($0.first) && members.contains($0.second) && $0.wins > $0.losses }
            .sorted { a, b in
                let ra = Double(a.wins) / Double(max(1, a.games)), rb = Double(b.wins) / Double(max(1, b.games))
                return ra != rb ? ra > rb : (a.margin != b.margin ? a.margin > b.margin : a.id < b.id)
            }
            .prefix(2))
        if games.count >= GameImpact.minimumGames {
            let ratings = GameImpact.ratings(games)
            out.winners = Array(GameImpact.impact(games, ratings: ratings)
                .filter { members.contains($0.playerId) && $0.games >= GameImpact.minimumPlayerGames && $0.worth > 0 }
                .sorted { $0.worth != $1.worth ? $0.worth > $1.worth : $0.playerId.uuidString < $1.playerId.uuidString }
                .prefix(3))
        }
        return out
    }
}
