import Foundation

// THE BOX SCORE AS NUMBERS (9 Dec 2026, Luther, after a 3v3 to 100 between the
// coaches: "I'd like a way to export stats in a sheet post games … let each
// coach profile keep track of their performances in different formats of
// games. 3v3, 4v4, 5v5 … as adults they might be interested in knowing their
// advanced stats. nothing too crazy but something decent").
//
// One player's numbers over ONE game or SEVERAL — what the stats sheet prints
// and what a coach's profile shows by format. Pure. It stands on the game
// ledger (GameLedger) and the same sums the advanced stats use
// (AdvancedStats.Numbers), so a number here is the number everywhere else.
//
// TWO THINGS DIFFER FROM THE ATHLETES' ADVANCED PAGE, on purpose:
// · NO FLOORS. That page hides a number until it stands on enough games (it
//   advises a coach about a child). This is a stat sheet for the people who
//   played: every number is shown with what it was counted from, from the
//   first game on.
// · "Not recorded" still stays "–", never 0: shots only in a game that counted
//   misses, turnovers and fouls only where one was recorded, minutes and
//   plus-minus only where the clock ran, a rebound's kind only where the
//   history holds a miss.

extension SessionGame {
    /// THE FORMAT: players a side on the floor (3 = 3v3). What the teams on
    /// court show — their starters — and, where that says nothing, the format
    /// chosen at setup. (The setup's chip alone is not trusted: it keeps its
    /// last value, so three a side under a chip still reading 5v5 is a 3v3.)
    /// Nil for a game without teams or with more than five a side.
    var sideSize: Int? {
        guard !gameType.isIndividual else { return nil }
        let onCourt = activeTeams.isEmpty ? teams : activeTeams
        let floor = onCourt.map { min($0.starters ?? $0.playerIds.count, $0.playerIds.count) }.max() ?? 0
        if (1...5).contains(floor) { return floor }
        if let chosen = playersPerSide, (1...5).contains(chosen) { return chosen }
        return nil
    }
}

enum GameBox {

    /// "3v3".
    static func formatLabel(_ side: Int) -> String { "\(side)v\(side)" }

    // MARK: One player

    struct Line: Identifiable, Equatable {
        let playerId: UUID
        var id: UUID { playerId }
        /// Their team, when every game counted had them on the same one.
        var teamId: UUID?
        var numbers = AdvancedStats.Numbers()
        var wins = 0
        var losses = 0
        /// Three-pointers and free throws over the games that counted them.
        var threes: ShotTally?
        var freeThrows: ShotTally?

        var games: Int { numbers.games }
        var points: Int { numbers.points }
        var rebounds: Int { numbers.rebounds }
        var assists: Int { numbers.assists }
        var steals: Int { numbers.steals }
        var blocks: Int { numbers.blocks }

        /// Minutes on the court, where the clock ran.
        var minutes: Double? { numbers.timedGames > 0 ? numbers.minutes : nil }
        var made: Int? { numbers.shotGames > 0 ? numbers.made : nil }
        var attempts: Int? { numbers.shotGames > 0 ? numbers.attempts : nil }
        var fieldGoalShare: Double? { numbers.attempts > 0 ? Double(numbers.made) / Double(numbers.attempts) : nil }
        var turnovers: Int? { numbers.turnoverGames > 0 ? numbers.turnovers : nil }
        var fouls: Int? { numbers.foulGames > 0 ? numbers.fouls : nil }
        var offensive: Int? { numbers.kindGames > 0 ? numbers.offensive : nil }
        var defensive: Int? { numbers.kindGames > 0 ? numbers.defensive : nil }

        /// Points (two a basket) for every shot taken.
        var pointsPerShot: Double? { numbers.attempts > 0 ? numbers.shotPoints / Double(numbers.attempts) : nil }
        /// Their share of their team's plays (shots + turnovers).
        var usage: Double? { numbers.teamPlays > 0 ? Double(numbers.plays) / Double(numbers.teamPlays) : nil }
        /// What an even share would have been (their court time, else one of the players).
        var usageEven: Double? { numbers.teamPlays > 0 ? numbers.evenPlays / Double(numbers.teamPlays) : nil }
        /// Assists and turnovers in the games that counted turnovers.
        var assistTurnover: (assists: Int, turnovers: Int)? {
            numbers.turnoverGames > 0 ? (numbers.turnoverAssists, numbers.turnovers) : nil
        }
        /// Turnovers for every play that ended with them (shots + assists + turnovers).
        var turnoverRate: Double? {
            numbers.securityPlays > 0 ? Double(numbers.securityTurnovers) / Double(numbers.securityPlays) : nil
        }
        /// PTS + REB + AST + STL + BLK − missed shots − turnovers, in the games that counted misses.
        var efficiency: Double? { numbers.efficiencyGames > 0 ? numbers.efficiency : nil }
        var efficiencyPerGame: Double? { numbers.efficiencyGames > 0 ? numbers.efficiency / Double(numbers.efficiencyGames) : nil }
        var plusMinus: Int? { numbers.plusMinusGames > 0 ? numbers.plusMinus : nil }
        /// Of their logged baskets, the share that came off a pass.
        var assistedShare: Double? {
            numbers.loggedBaskets > 0 ? Double(numbers.assistedBaskets) / Double(numbers.loggedBaskets) : nil
        }

        /// A game, on average.
        func perGame(_ total: Int) -> Double { games > 0 ? Double(total) / Double(games) : 0 }

        /// The recap's weighting — who had the best game overall.
        var contribution: Double {
            Double(points) + Double(rebounds) * 1.2 + Double(assists) * 1.5 + Double(steals + blocks) * 1.5
        }

        var hasStats: Bool {
            points + rebounds + assists + steals + blocks + (attempts ?? 0) + (turnovers ?? 0) + (fouls ?? 0) > 0
        }

        func value(_ stat: RecapStat) -> Int {
            switch stat {
            case .points: points
            case .rebounds: rebounds
            case .assists: assists
            case .steals: steals
            case .blocks: blocks
            }
        }
    }

    /// A player's numbers over these ledger lines (one a game).
    static func line(_ playerId: UUID, _ lines: [GameLedger.Line]) -> Line {
        var out = Line(playerId: playerId)
        out.numbers = AdvancedStats.numbers(lines)
        out.wins = lines.filter { $0.won == true }.count
        out.losses = lines.filter { $0.won == false }.count
        let threes = lines.compactMap(\.threes)
        if !threes.isEmpty { out.threes = threes.reduce(ShotTally(), +) }
        let freeThrows = lines.compactMap(\.freeThrows)
        if !freeThrows.isEmpty { out.freeThrows = freeThrows.reduce(ShotTally(), +) }
        let teams = Set(lines.map(\.teamId))
        out.teamId = teams.count == 1 ? teams.first : nil
        return out
    }

    // MARK: By format (a coach's profile)

    struct Formats: Equatable {
        /// Every game.
        var all: Line
        /// 3 → their 3v3 games. Only formats they have played.
        var bySide: [Int: Line]
        /// Games whose format the teams do not show (no teams, more than five a side).
        var other: Line?

        var sides: [Int] { bySide.keys.sorted() }
    }

    static func formats(_ playerId: UUID, _ lines: [GameLedger.Line]) -> Formats {
        let known = Dictionary(grouping: lines.filter { $0.side != nil }, by: { $0.side ?? 0 })
        let unknown = lines.filter { $0.side == nil }
        return Formats(all: line(playerId, lines),
                       bySide: known.mapValues { line(playerId, $0) },
                       other: unknown.isEmpty ? nil : line(playerId, unknown))
    }

    // MARK: The sheet

    enum Column: String, CaseIterable, Identifiable {
        case games, minutes, points, fieldGoals, fieldGoalShare, threes, freeThrows, rebounds, reboundKinds
        case assists, steals, blocks, turnovers, fouls
        case pointsPerShot, usage, assistTurnover, efficiency, plusMinus

        var id: String { rawValue }

        /// Worked out from the counted stats — left off a sheet without advanced stats.
        var isAdvanced: Bool {
            switch self {
            case .reboundKinds, .pointsPerShot, .usage, .assistTurnover, .efficiency, .plusMinus: true
            default: false
            }
        }

        func header(chinese zh: Bool) -> String {
            switch self {
            case .games: zh ? "场次" : "GP"
            case .minutes: zh ? "时间" : "MIN"
            case .points: zh ? "得分" : "PTS"
            case .fieldGoals: zh ? "投篮" : "FG"
            case .fieldGoalShare: zh ? "命中率" : "FG%"
            case .threes: zh ? "三分" : "3PT"
            case .freeThrows: zh ? "罚球" : "FT"
            case .rebounds: zh ? "篮板" : "REB"
            case .reboundKinds: zh ? "前-后" : "O-D"
            case .assists: zh ? "助攻" : "AST"
            case .steals: zh ? "抢断" : "STL"
            case .blocks: zh ? "盖帽" : "BLK"
            case .turnovers: zh ? "失误" : "TO"
            case .fouls: zh ? "犯规" : "PF"
            case .pointsPerShot: zh ? "每投" : "PPS"
            case .usage: zh ? "球权" : "USG"
            case .assistTurnover: zh ? "助失比" : "AST/TO"
            case .efficiency: zh ? "效率" : "EFF"
            case .plusMinus: "+/−"
            }
        }

        /// What the footnote says about an advanced column.
        func note(chinese zh: Bool) -> String? {
            switch self {
            case .reboundKinds: zh ? "前-后 = 进攻篮板-防守篮板" : "O-D offensive – defensive rebounds"
            case .pointsPerShot: zh ? "每投 = 每次出手得分（每球按 2 分）" : "PPS points per shot (two a basket)"
            case .usage: zh ? "球权 = 占本队出手与失误的比例" : "USG share of the team's shots and turnovers"
            case .assistTurnover: zh ? "助失比 = 助攻 ÷ 失误" : "AST/TO assists per turnover"
            case .efficiency: zh ? "效率 = 得分 + 篮板 + 助攻 + 抢断 + 盖帽 − 投丢 − 失误"
                                 : "EFF = PTS + REB + AST + STL + BLK − missed shots − turnovers"
            case .plusMinus: zh ? "+/− = 在场时本队净胜分" : "+/− the team's margin while on court"
            default: nil
            }
        }
    }

    struct Group: Identifiable, Equatable {
        var id: String
        /// Nil = everyone in one table (no two fixed teams).
        var teamId: UUID?
        var name = ""
        var colorHex = ""
        /// One game: the team's score.
        var score: Int?
        /// One game: whether it won (nil = a draw, or no two teams).
        var won: Bool?
        /// Several games: its record over them.
        var wins = 0
        var losses = 0
        var lines: [Line]
        /// The team's sums (its shares and plus-minus mean nothing and are not printed).
        var total: Line
    }

    struct Result: Identifiable, Equatable {
        struct Side: Equatable { var name: String; var colorHex: String; var score: Int }
        let id: UUID
        var number: Int
        var left: Side
        var right: Side
    }

    struct Leader: Identifiable, Equatable {
        var id: String { stat.rawValue }
        let stat: RecapStat
        let playerId: UUID
        let value: Int
        /// Someone else has the same number.
        var tied = false
    }

    struct Sheet: Equatable {
        /// The games counted, in order.
        var gameIds: [UUID] = []
        var gameNumbers: [Int] = []
        /// The format when every game shares it.
        var side: Int?
        /// One game: how long it ran, start to end.
        var lengthMinutes: Int?
        var groups: [Group] = []
        /// Each two-team game's score.
        var results: [Result] = []
        var columns: [Column] = []
        var leaders: [Leader] = []
        /// The best game overall (the recap's crown).
        var mvp: UUID?

        var isEmpty: Bool { groups.allSatisfy(\.lines.isEmpty) }
        var players: Int { groups.reduce(0) { $0 + $1.lines.count } }
    }

    /// The sheet for these games of one session. Games never played are left
    /// out. With one game — or several between the same two teams with nobody
    /// changing side — each team has its own table; otherwise everyone is in
    /// one, most points first.
    static func sheet(games: [SessionGame], in session: SessionEvent, advanced: Bool = true) -> Sheet {
        let played = games.filter(GameStatsReport.played).sorted { $0.gameNumber < $1.gameNumber }
        var sheet = Sheet()
        guard !played.isEmpty else { return sheet }
        sheet.gameIds = played.map(\.id)
        sheet.gameNumbers = played.map(\.gameNumber)
        let sides = Set(played.map(\.sideSize))
        sheet.side = sides.count == 1 ? sides.first ?? nil : nil
        if played.count == 1, let start = played[0].startedAt, let end = played[0].endedAt, end > start {
            sheet.lengthMinutes = max(1, Int(end.timeIntervalSince(start) / 60))
        }

        let ledger = played.flatMap { GameLedger.lines(of: $0, in: session) }
        let byPlayer = Dictionary(grouping: ledger, by: \.playerId)
        let everyone = byPlayer.map { line($0.key, $0.value) }.sorted(by: ahead)

        // Scores, game by game.
        func courtTeams(_ g: SessionGame) -> [GameTeam] { g.activeTeams.isEmpty ? g.teams : g.activeTeams }
        for game in played where !game.gameType.isIndividual {
            let teams = courtTeams(game)
            guard teams.count == 2 else { continue }
            sheet.results.append(Result(id: game.id, number: game.gameNumber,
                                        left: .init(name: teams[0].name, colorHex: teams[0].colorHex, score: game.score(for: teams[0].id)),
                                        right: .init(name: teams[1].name, colorHex: teams[1].colorHex, score: game.score(for: teams[1].id))))
        }

        // Two fixed teams?
        let first = courtTeams(played[0])
        let pair = Set(first.map(\.id))
        let fixedTeams = !played[0].gameType.isIndividual && first.count == 2
            && played.allSatisfy { !$0.gameType.isIndividual && Set(courtTeams($0).map(\.id)) == pair }
            && everyone.allSatisfy { $0.teamId.map(pair.contains) == true }
        if fixedTeams {
            for team in first {
                var group = Group(id: team.id.uuidString, teamId: team.id, name: team.name, colorHex: team.colorHex,
                                  lines: everyone.filter { $0.teamId == team.id },
                                  total: line(team.id, ledger.filter { $0.teamId == team.id }))
                for game in played {
                    guard let other = courtTeams(game).first(where: { $0.id != team.id }) else { continue }
                    let mine = game.score(for: team.id), theirs = game.score(for: other.id)
                    if mine > theirs { group.wins += 1 } else if theirs > mine { group.losses += 1 }
                }
                if played.count == 1 {
                    group.score = played[0].score(for: team.id)
                    group.won = group.wins + group.losses == 0 ? nil : group.wins > 0
                }
                sheet.groups.append(group)
            }
        } else {
            sheet.groups = [Group(id: "all", lines: everyone, total: line(UUID(), ledger))]
        }

        // Columns: only what at least one player has.
        var columns: [Column] = []
        if played.count > 1 { columns.append(.games) }
        if everyone.contains(where: { $0.minutes != nil }) { columns.append(.minutes) }
        columns.append(.points)
        let shots = everyone.contains { $0.attempts != nil }
        if shots { columns += [.fieldGoals, .fieldGoalShare] }
        // By kind of shot (13 Dec 2026): only kinds somebody took.
        if everyone.contains(where: { ($0.threes?.attempts ?? 0) > 0 }) { columns.append(.threes) }
        if everyone.contains(where: { ($0.freeThrows?.attempts ?? 0) > 0 }) { columns.append(.freeThrows) }
        columns.append(.rebounds)
        if played.count == 1, everyone.contains(where: { ($0.offensive ?? 0) + ($0.defensive ?? 0) > 0 }) { columns.append(.reboundKinds) }
        columns += [.assists, .steals, .blocks]
        let turnovers = everyone.contains { $0.turnovers != nil }
        if turnovers { columns.append(.turnovers) }
        if everyone.contains(where: { $0.fouls != nil }) { columns.append(.fouls) }
        if shots { columns.append(.pointsPerShot) }
        if everyone.contains(where: { $0.usage != nil }) { columns.append(.usage) }
        if turnovers { columns.append(.assistTurnover) }
        if shots { columns.append(.efficiency) }
        if everyone.contains(where: { $0.plusMinus != nil }) { columns.append(.plusMinus) }
        sheet.columns = advanced ? columns : columns.filter { !$0.isAdvanced }

        // Leaders: the most of each, above zero; a tie goes to the better game overall.
        for stat in RecapStat.allCases {
            guard let best = everyone.map({ $0.value(stat) }).max(), best > 0 else { continue }
            let top = everyone.filter { $0.value(stat) == best }
            guard let holder = top.max(by: { $0.contribution < $1.contribution }) else { continue }
            sheet.leaders.append(Leader(stat: stat, playerId: holder.playerId, value: best, tied: top.count > 1))
        }
        sheet.mvp = everyone.filter(\.hasStats).max { $0.contribution < $1.contribution }?.playerId
        return sheet
    }

    /// Most points first, then the better game overall; the id settles the rest.
    private static func ahead(_ a: Line, _ b: Line) -> Bool {
        if a.points != b.points { return a.points > b.points }
        if a.contribution != b.contribution { return a.contribution > b.contribution }
        return a.playerId.uuidString < b.playerId.uuidString
    }

    // MARK: Words

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    static func signed(_ n: Int) -> String { n > 0 ? "+\(n)" : (n < 0 ? "−\(-n)" : "0") }

    /// Whole when it is whole, else one decimal.
    static func number(_ v: Double) -> String {
        let rounded = (v * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded))" : String(format: "%.1f", rounded)
    }

    /// Assists for every turnover: "2.5", "5:0" with no turnover to divide by.
    static func assistTurnover(_ pair: (assists: Int, turnovers: Int)?) -> String {
        guard let pair else { return "–" }
        if pair.turnovers == 0 { return pair.assists > 0 ? "\(pair.assists):0" : "–" }
        return String(format: "%.1f", Double(pair.assists) / Double(pair.turnovers))
    }

    /// A cell of the sheet. `total` = a team's sums: shares, minutes and
    /// plus-minus mean nothing there and print empty.
    static func text(_ column: Column, _ line: Line, total: Bool = false) -> String {
        switch column {
        case .games: return total ? "" : "\(line.games)"
        case .minutes: return total ? "" : line.minutes.map { "\(Int($0.rounded()))" } ?? "–"
        case .points: return "\(line.points)"
        case .fieldGoals:
            guard let made = line.made, let attempts = line.attempts, attempts > 0 else { return "–" }
            return "\(made)/\(attempts)"
        case .fieldGoalShare: return line.fieldGoalShare.map(percent) ?? "–"
        case .threes: return line.threes.flatMap { $0.attempts > 0 ? $0.text : nil } ?? "–"
        case .freeThrows: return line.freeThrows.flatMap { $0.attempts > 0 ? $0.text : nil } ?? "–"
        case .rebounds: return "\(line.rebounds)"
        case .reboundKinds:
            guard let o = line.offensive, let d = line.defensive else { return "–" }
            return "\(o)-\(d)"
        case .assists: return "\(line.assists)"
        case .steals: return "\(line.steals)"
        case .blocks: return "\(line.blocks)"
        case .turnovers: return line.turnovers.map { "\($0)" } ?? "–"
        case .fouls: return line.fouls.map { "\($0)" } ?? "–"
        case .pointsPerShot: return line.pointsPerShot.map { String(format: "%.2f", $0) } ?? "–"
        case .usage: return total ? "" : line.usage.map(percent) ?? "–"
        case .assistTurnover: return assistTurnover(line.assistTurnover)
        case .efficiency: return line.efficiency.map(number) ?? "–"
        case .plusMinus: return total ? "" : line.plusMinus.map(signed) ?? "–"
        }
    }

    /// Whether a cell holds nothing worth the eye (a zero or a dash) — the
    /// sheet prints those faint.
    static func isQuiet(_ column: Column, _ line: Line) -> Bool {
        switch column {
        case .points: line.points == 0
        case .rebounds: line.rebounds == 0
        case .assists: line.assists == 0
        case .steals: line.steals == 0
        case .blocks: line.blocks == 0
        case .turnovers: (line.turnovers ?? 0) == 0
        case .fouls: (line.fouls ?? 0) == 0
        case .assistTurnover: (line.assistTurnover?.assists ?? 0) == 0
        default: text(column, line) == "–"
        }
    }
}
