import Foundation

// ADVANCED STATS (8 Dec 2026, Luther, from a table of what each stat tells a
// coach and what to do about it: "do the rest … work out an intelligent and
// coherent data handling"). Every number here is worked out from the game
// ledger's lines (Services/GameLedger.swift) — nothing new is recorded. Pure.
//
// NOT HERE, on purpose (Luther): free throws (TS%, FT rate) and the type of a
// steal (dribble or pass) are not recorded.
//
// EACH NUMBER HAS A FLOOR, and under it says what is missing instead of a
// value: a youth game is eight minutes, and a ratio of three shots is noise.
// · shots: `minimumShots` attempts, in games that count misses;
// · plays (shots + assists + turnovers): `minimumPlays`;
// · a-minute numbers: `minimumMinutes` on a running clock;
// · counts a game: `minimumGames`;
// · consistency: `consistencyGames`; fatigue: enough shots on both sides of
//   the player's own median minutes, and the long games really longer.
//
// WHAT THE SKILL GRAPH TAKES FROM THIS (SkillBlend), and what it does not:
// · turnovers read PER PLAY (ball security, for Ball handling and Passing);
// · assists against turnovers and stocks against fouls, each as a share, for
//   GAME IQ at half weight (9 Dec 2026, Luther) — the same events asked how
//   well judged, not how many;
// · every rebound, offensive or defensive, for Defense in full and for
//   Footwork & athleticism at a quarter. The KIND of a rebound is a number to
//   read here, not a different skill.
// Points per shot, usage, shot share − point share, EFF, plus-minus,
// consistency and fatigue are for the coach to read: they are the shooting
// percentage and the counts said another way, a role, or too noisy.

enum AdvancedStats {
    static let minimumGames = SkillBlend.minimumGames
    static let minimumShots = 10
    static let minimumPlays = 10
    static let minimumMinutes = 10.0
    static let minimumTeamPlays = 20
    static let minimumPairs = 5
    static let consistencyGames = 8
    /// The long games' minutes over the short games', before fatigue is read.
    static let fatigueSpread = 1.25

    enum Metric: String, CaseIterable, Identifiable {
        case pointsPerShot, usage, shotVsPoint, assistTurnover, turnoverRate, passFirst
        case stocks, stocksPerFoul, foulProjection
        case rebounds, offensiveRebounds, defensiveRebounds
        case efficiency, plusMinus, assistedShare, stolenShare, consistency, fatigue
        var id: String { rawValue }

        /// The numbers a class table can sort by (one value each).
        static let tabled: [Metric] = [.pointsPerShot, .usage, .assistTurnover, .turnoverRate, .passFirst,
                                       .stocks, .stocksPerFoul, .offensiveRebounds, .defensiveRebounds, .efficiency, .plusMinus]

        func title(chinese zh: Bool) -> String {
            switch self {
            case .pointsPerShot: zh ? "每次出手得分" : "Points per shot"
            case .usage: zh ? "球权占比" : "Usage share"
            case .shotVsPoint: zh ? "出手占比 − 得分占比" : "Shot share − point share"
            case .assistTurnover: zh ? "助攻失误比" : "AST / TO"
            case .turnoverRate: zh ? "失误率" : "TO rate"
            case .passFirst: zh ? "传球倾向" : "Pass-first index"
            case .stocks: zh ? "抢断 + 盖帽" : "Stocks (STL + BLK)"
            case .stocksPerFoul: zh ? "抢断盖帽 / 犯规" : "Stocks / fouls"
            case .foulProjection: zh ? "整场犯规预估" : "Fouls in a full game"
            case .rebounds: zh ? "篮板" : "Rebounds"
            case .offensiveRebounds: zh ? "进攻篮板" : "Offensive rebounds"
            case .defensiveRebounds: zh ? "防守篮板" : "Defensive rebounds"
            case .efficiency: zh ? "效率值" : "Efficiency (EFF)"
            case .plusMinus: zh ? "正负值" : "Plus-minus"
            case .assistedShare: zh ? "接传球得分占比" : "Baskets off a pass"
            case .stolenShare: zh ? "被断的失误占比" : "Turnovers that were steals"
            case .consistency: zh ? "稳定性" : "Consistency"
            case .fatigue: zh ? "体能下滑" : "Fatigue drop"
            }
        }

        /// A short column head for a table.
        func short(chinese zh: Bool) -> String {
            switch self {
            case .pointsPerShot: zh ? "每投得分" : "PPS"
            case .usage: zh ? "球权" : "USG"
            case .shotVsPoint: zh ? "出手−得分" : "SH−PT"
            case .assistTurnover: zh ? "助攻失误" : "AST/TO"
            case .turnoverRate: zh ? "失误率" : "TO%"
            case .passFirst: zh ? "传球" : "PASS"
            case .stocks: zh ? "断+帽" : "STK"
            case .stocksPerFoul: zh ? "断帽/犯" : "STK/PF"
            case .foulProjection: zh ? "犯规" : "PF/G"
            case .rebounds: zh ? "篮板" : "REB"
            case .offensiveRebounds: zh ? "前板" : "OREB"
            case .defensiveRebounds: zh ? "后板" : "DREB"
            case .efficiency: zh ? "效率" : "EFF"
            case .plusMinus: "+/−"
            case .assistedShare: zh ? "接传" : "AST'D"
            case .stolenShare: zh ? "被断" : "STOLEN"
            case .consistency: zh ? "稳定" : "CONS"
            case .fatigue: zh ? "体能" : "FAT"
            }
        }

        func formula(chinese zh: Bool) -> String {
            switch self {
            case .pointsPerShot: zh ? "得分（每球按 2 分）÷ 出手" : "Points (two a basket) ÷ shots"
            case .usage: zh ? "（出手 + 失误）÷ 全队（出手 + 失误）" : "(Shots + TO) ÷ team (shots + TO)"
            case .shotVsPoint: zh ? "占全队出手 % − 占全队得分 %" : "% of team shots − % of team baskets"
            case .assistTurnover: zh ? "助攻 ÷ 失误" : "Assists ÷ turnovers"
            case .turnoverRate: zh ? "失误 ÷（出手 + 助攻 + 失误）" : "TO ÷ (shots + assists + TO)"
            case .passFirst: zh ? "助攻 ÷ 出手" : "Assists ÷ shots"
            case .stocks: zh ? "（抢断 + 盖帽）÷ 上场分钟" : "(STL + BLK) ÷ minutes"
            case .stocksPerFoul: zh ? "（抢断 + 盖帽）÷ 犯规" : "(STL + BLK) ÷ fouls"
            case .foulProjection: zh ? "犯规 ÷ 分钟 × 比赛时长" : "Fouls ÷ minutes × game length"
            case .rebounds: zh ? "篮板 ÷ 上场分钟" : "Rebounds ÷ minutes"
            case .offensiveRebounds: zh ? "本队投丢后抢到的篮板" : "Rebounds after their own team's miss"
            case .defensiveRebounds: zh ? "对方投丢后抢到的篮板" : "Rebounds after the other team's miss"
            case .efficiency: zh ? "得分 + 篮板 + 助攻 + 抢断 + 盖帽 − 投丢 − 失误，每场（计时的比赛也按每分钟）" : "PTS + REB + AST + STL + BLK − misses − TO, a game (and a minute where timed)"
            case .plusMinus: zh ? "在场时本队得分 − 对方得分" : "Team points − opponent points while on court"
            case .assistedShare: zh ? "有助攻的进球 ÷ 全部进球" : "Baskets with an assist ÷ their baskets"
            case .stolenShare: zh ? "被抢断的失误 ÷ 全部失误" : "Turnovers taken by a named opponent ÷ turnovers"
            case .consistency: zh ? "每场进球数的波动" : "How much baskets a game swing"
            case .fatigue: zh ? "上场多的比赛 对比 上场少的比赛" : "Their long games against their short games"
            }
        }

        /// What it shows about the player.
        func shows(chinese zh: Bool) -> String {
            switch self {
            case .pointsPerShot: zh ? "得分效率" : "How efficiently they score"
            case .usage: zh ? "进攻有多少经过这名球员" : "How much of the offense runs through them"
            case .shotVsPoint: zh ? "是浪费球权还是用得太少" : "Whether they waste possessions or underuse them"
            case .assistTurnover: zh ? "持球时的决策质量" : "Decision quality with the ball"
            case .turnoverRate: zh ? "有多少回合以丢球结束" : "How often their plays end in a giveaway"
            case .passFirst: zh ? "更像得分手还是组织者" : "Whether they play as a scorer or a creator"
            case .stocks: zh ? "防守的破坏力" : "How disruptive they are on defense"
            case .stocksPerFoul: zh ? "冒险防守是否划算" : "Whether their gambles pay off"
            case .foulProjection: zh ? "犯规麻烦的风险" : "Foul-trouble risk"
            case .rebounds: zh ? "拼抢和卡位" : "Effort and positioning"
            case .offensiveRebounds: zh ? "冲抢二次进攻" : "Second-chance effort"
            case .defensiveRebounds: zh ? "卡位习惯" : "Box-out habits"
            case .efficiency: zh ? "整体产出" : "Overall production"
            case .plusMinus: zh ? "在场时球队的净胜分（样本小时噪音大）" : "How the team does with them on the floor (noisy in small samples)"
            case .assistedShare: zh ? "靠队友创造还是自己创造" : "Whether teammates create their shots or they do"
            case .stolenShare: zh ? "丢球是被断还是自己失误" : "Whether the ball is taken from them or given away"
            case .consistency: zh ? "可靠程度" : "Reliability"
            case .fatigue: zh ? "体能上限" : "Conditioning limit"
            }
        }
    }

    // MARK: One player's numbers

    struct Numbers: Equatable {
        var games = 0
        var timedGames = 0
        var minutes = 0.0
        var points = 0

        // Shots (games that count misses).
        var shotGames = 0
        var made = 0
        var attempts = 0
        var shotPoints = 0.0          // standard points in those games
        var shotAssists = 0
        var teamAttempts = 0
        var shotBaskets = 0.0
        var teamShotBaskets = 0.0
        var plays = 0                 // shots + turnovers
        var teamPlays = 0
        var evenPlays = 0.0           // an even share of the team's plays

        // Turnovers (games that counted them).
        var turnoverGames = 0
        var turnovers = 0
        var turnoverAssists = 0
        var turnoversStolen = 0
        // Turnovers and shots together.
        var securityPlays = 0         // shots + assists + turnovers
        var securityTurnovers = 0

        // Defense.
        var steals = 0, blocks = 0
        var timedStocks = 0
        var foulGames = 0
        var fouls = 0
        var foulStocks = 0
        var timedFouls = 0
        var timedFoulMinutes = 0.0
        var timedFoulGameMinutes = 0.0
        var timedFoulGames = 0
        var stealsNamed = 0

        // Rebounds.
        var rebounds = 0
        var timedRebounds = 0
        var kindGames = 0
        var kindRebounds = 0          // every rebound in the games that can tell
        var offensive = 0
        var defensive = 0
        var kindMinutes = 0.0
        var kindTimedOffensive = 0
        var kindTimedDefensive = 0

        // Production.
        var efficiencyGames = 0
        var efficiency = 0.0
        var efficiencyMinutes = 0.0
        var efficiencyTimed = 0.0
        var plusMinusGames = 0
        var plusMinus = 0
        var loggedBaskets = 0
        var assistedBaskets = 0
        var assists = 0

        // Game by game.
        var basketsByGame: [Double] = []
        var fatigue: Fatigue?

        // MARK: The values (nil under the floor)

        var pointsPerShot: Double? { attempts >= minimumShots ? shotPoints / Double(attempts) : nil }
        var usage: Double? { teamPlays >= minimumTeamPlays && plays > 0 ? Double(plays) / Double(teamPlays) : nil }
        var usageEven: Double? { teamPlays >= minimumTeamPlays ? evenPlays / Double(teamPlays) : nil }
        var shotShare: Double? { teamAttempts >= minimumTeamPlays ? Double(attempts) / Double(teamAttempts) : nil }
        var pointShare: Double? { teamAttempts >= minimumTeamPlays && teamShotBaskets > 0 ? shotBaskets / teamShotBaskets : nil }
        var shotVsPoint: Double? {
            guard attempts >= minimumShots, let shotShare, let pointShare else { return nil }
            return shotShare - pointShare
        }
        /// Nil under the floor, and when there is no turnover to divide by
        /// (`assistTurnoverIsClean` then says "n : 0").
        var assistTurnover: Double? {
            turnoverAssists + turnovers >= minimumPairs && turnovers > 0 ? Double(turnoverAssists) / Double(turnovers) : nil
        }
        var assistTurnoverIsClean: Bool { turnoverGames > 0 && turnovers == 0 && turnoverAssists >= minimumPairs }
        var turnoverRate: Double? { securityPlays >= minimumPlays ? Double(securityTurnovers) / Double(securityPlays) : nil }
        var passFirst: Double? { attempts >= minimumShots ? Double(shotAssists) / Double(attempts) : nil }
        var stocksPerMinute: Double? { minutes >= minimumMinutes ? Double(timedStocks) / minutes : nil }
        var stocksPerGame: Double? { games >= minimumGames ? Double(steals + blocks) / Double(games) : nil }
        var stocksPerFoul: Double? { foulStocks + fouls >= minimumPairs && fouls > 0 ? Double(foulStocks) / Double(fouls) : nil }
        var stocksPerFoulIsClean: Bool { foulGames > 0 && fouls == 0 && foulStocks >= minimumPairs }
        /// Fouls at this rate over a whole game of the length they play.
        var foulProjection: Double? {
            guard timedFoulMinutes >= minimumMinutes, timedFoulGames > 0 else { return nil }
            return Double(timedFouls) / timedFoulMinutes * (timedFoulGameMinutes / Double(timedFoulGames))
        }
        var reboundsPerMinute: Double? { minutes >= minimumMinutes ? Double(timedRebounds) / minutes : nil }
        var reboundsPerGame: Double? { games >= minimumGames ? Double(rebounds) / Double(games) : nil }
        var offensivePerGame: Double? { kindGames >= minimumGames ? Double(offensive) / Double(kindGames) : nil }
        var defensivePerGame: Double? { kindGames >= minimumGames ? Double(defensive) / Double(kindGames) : nil }
        var offensivePerMinute: Double? { kindMinutes >= minimumMinutes ? Double(kindTimedOffensive) / kindMinutes : nil }
        var defensivePerMinute: Double? { kindMinutes >= minimumMinutes ? Double(kindTimedDefensive) / kindMinutes : nil }
        var efficiencyPerGame: Double? { efficiencyGames >= minimumGames ? efficiency / Double(efficiencyGames) : nil }
        var efficiencyPerMinute: Double? { efficiencyMinutes >= minimumMinutes ? efficiencyTimed / efficiencyMinutes : nil }
        var plusMinusPerGame: Double? { plusMinusGames >= minimumGames ? Double(plusMinus) / Double(plusMinusGames) : nil }
        var assistedShare: Double? { loggedBaskets >= minimumPairs ? Double(assistedBaskets) / Double(loggedBaskets) : nil }
        var stolenShare: Double? { turnovers >= 3 ? Double(turnoversStolen) / Double(turnovers) : nil }

        /// Baskets a game: the average and how far a game usually lands from it.
        var consistency: (mean: Double, deviation: Double, index: Double)? {
            guard basketsByGame.count >= consistencyGames else { return nil }
            let n = Double(basketsByGame.count)
            let mean = basketsByGame.reduce(0, +) / n
            let variance = basketsByGame.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
            // Counts of a few baskets swing by chance alone (variance ≈ mean):
            // the index is how much more than that they swing.
            return (mean, variance.squareRoot(), mean > 0 ? variance / mean : 0)
        }

        /// The one number a class table shows and sorts by.
        func value(_ metric: Metric) -> Double? {
            switch metric {
            case .pointsPerShot: pointsPerShot
            case .usage: usage
            case .shotVsPoint: shotVsPoint
            case .assistTurnover: assistTurnover
            case .turnoverRate: turnoverRate
            case .passFirst: passFirst
            case .stocks: stocksPerMinute ?? stocksPerGame
            case .stocksPerFoul: stocksPerFoul
            case .foulProjection: foulProjection
            case .rebounds: reboundsPerMinute ?? reboundsPerGame
            case .offensiveRebounds: offensivePerGame
            case .defensiveRebounds: defensivePerGame
            case .efficiency: efficiencyPerGame
            case .plusMinus: plusMinusPerGame
            case .assistedShare: assistedShare
            case .stolenShare: stolenShare
            case .consistency: consistency?.index
            case .fatigue: fatigue?.drop
            }
        }
    }

    /// Their long games against their short games (split at their own median
    /// minutes): points per shot, and the turnover rate where it can be read.
    struct Fatigue: Equatable {
        var shortMinutes = 0.0, longMinutes = 0.0
        var shortPointsPerShot = 0.0, longPointsPerShot = 0.0
        var shortTurnoverRate: Double?, longTurnoverRate: Double?
        /// Points per shot lost in the long games (positive = a drop).
        var drop: Double { shortPointsPerShot - longPointsPerShot }
    }

    static func numbers(_ lines: [GameLedger.Line]) -> Numbers {
        var n = Numbers()
        for line in lines.sorted(by: { $0.date < $1.date }) {
            n.games += 1
            n.points += line.points
            n.basketsByGame.append(line.baskets)
            n.steals += line.steals; n.blocks += line.blocks
            n.rebounds += line.rebounds
            n.assists += line.assists
            n.loggedBaskets += line.loggedBaskets
            n.assistedBaskets += line.assistedBaskets
            n.stealsNamed += line.stealsNamed
            let counted = line.timed && line.minutes > 0
            if counted {
                n.timedGames += 1
                n.minutes += line.minutes
                n.timedStocks += line.steals + line.blocks
                n.timedRebounds += line.rebounds
                if let pm = line.plusMinus { n.plusMinusGames += 1; n.plusMinus += pm }
            }
            if let attempts = line.attempts, let made = line.made {
                n.shotGames += 1
                n.made += made; n.attempts += attempts
                n.shotPoints += line.standardPoints
                n.shotAssists += line.assists
                n.teamAttempts += line.teamAttempts ?? 0
                n.shotBaskets += line.baskets
                n.teamShotBaskets += line.teamBaskets
                let mine = attempts + (line.turnovers ?? 0)
                let team = (line.teamAttempts ?? 0) + (line.teamTurnovers ?? 0)
                n.plays += mine; n.teamPlays += team
                n.evenPlays += line.evenShare * Double(team)
                if let lost = line.turnovers {
                    n.securityPlays += attempts + line.assists + lost
                    n.securityTurnovers += lost
                }
                let good: Int = line.rebounds + line.assists + line.steals + line.blocks
                let bad: Int = (line.missed ?? 0) + (line.turnovers ?? 0)
                let game: Double = line.standardPoints + Double(good) - Double(bad)
                n.efficiencyGames += 1
                n.efficiency += game
                if counted { n.efficiencyMinutes += line.minutes; n.efficiencyTimed += game }
            }
            if let lost = line.turnovers {
                n.turnoverGames += 1
                n.turnovers += lost
                n.turnoverAssists += line.assists
                n.turnoversStolen += min(lost, line.turnoversStolen)
            }
            if let fouls = line.fouls {
                n.foulGames += 1
                n.fouls += fouls
                n.foulStocks += line.steals + line.blocks
                if counted {
                    n.timedFoulGames += 1
                    n.timedFouls += fouls
                    n.timedFoulMinutes += line.minutes
                    n.timedFoulGameMinutes += line.gameMinutes
                }
            }
            if let offensive = line.offensiveRebounds, let defensive = line.defensiveRebounds {
                n.kindGames += 1
                n.kindRebounds += line.rebounds
                n.offensive += offensive; n.defensive += defensive
                if counted {
                    n.kindMinutes += line.minutes
                    n.kindTimedOffensive += offensive; n.kindTimedDefensive += defensive
                }
            }
        }
        n.fatigue = fatigue(lines)
        return n
    }

    static func fatigue(_ lines: [GameLedger.Line]) -> Fatigue? {
        let usable = lines.filter { $0.timed && $0.minutes > 0 && $0.attempts != nil }.sorted { $0.minutes < $1.minutes }
        guard usable.count >= 4 else { return nil }
        let half = usable.count / 2
        let short = Array(usable.prefix(half)), long = Array(usable.suffix(usable.count - half))
        func mean(_ list: [GameLedger.Line]) -> Double { list.reduce(0) { $0 + $1.minutes } / Double(max(1, list.count)) }
        let shortMinutes = mean(short), longMinutes = mean(long)
        guard shortMinutes > 0, longMinutes >= fatigueSpread * shortMinutes else { return nil }
        func shots(_ list: [GameLedger.Line]) -> (points: Double, attempts: Int) {
            (list.reduce(0) { $0 + $1.standardPoints }, list.reduce(0) { $0 + ($1.attempts ?? 0) })
        }
        let a = shots(short), b = shots(long)
        guard a.attempts >= minimumShots, b.attempts >= minimumShots else { return nil }
        func turnoverRate(_ list: [GameLedger.Line]) -> Double? {
            let counted = list.filter { $0.turnovers != nil }
            let plays = counted.reduce(0) { $0 + ($1.attempts ?? 0) + $1.assists + ($1.turnovers ?? 0) }
            guard plays >= minimumPlays else { return nil }
            return Double(counted.reduce(0) { $0 + ($1.turnovers ?? 0) }) / Double(plays)
        }
        return Fatigue(shortMinutes: shortMinutes, longMinutes: longMinutes,
                       shortPointsPerShot: a.points / Double(a.attempts), longPointsPerShot: b.points / Double(b.attempts),
                       shortTurnoverRate: turnoverRate(short), longTurnoverRate: turnoverRate(long))
    }

    // MARK: The class

    /// The class's average of each number, where `SkillBlend.minimumPeers`
    /// athletes or more have it.
    static func average(_ all: [Numbers]) -> [Metric: Double] {
        var out: [Metric: Double] = [:]
        for metric in Metric.allCases {
            let values = all.compactMap { $0.value(metric) }
            if values.count >= SkillBlend.minimumPeers { out[metric] = values.reduce(0, +) / Double(values.count) }
        }
        return out
    }

    // MARK: In words

    /// One line of the athlete's data page.
    struct Row: Identifiable, Equatable {
        var id: Metric { metric }
        let metric: Metric
        /// The number as shown ("1.08", "24%", "—").
        let value: String
        /// The class's, as shown; nil without one.
        let classValue: String?
        /// What it stands on ("34 shots · 8 games"), or what is missing.
        let basis: String
        /// What to do about it, when the number crosses a line.
        let read: String?
        /// The number crossed a line worth acting on.
        let flagged: Bool
        let hasValue: Bool
    }

    private typealias Read = (text: String, flagged: Bool)

    private static func two(_ v: Double) -> String { String(format: "%.2f", v) }
    private static func one(_ v: Double) -> String { String(format: "%.1f", v) }
    private static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    private static func signed(_ v: Double, _ f: (Double) -> String) -> String { (v >= 0 ? "+" : "−") + f(abs(v)) }
    private static func count(_ n: Int, _ en: String, _ zh: String, chinese: Bool) -> String {
        chinese ? "\(n) \(zh)" : "\(n) \(en)\(n == 1 ? "" : "s")"
    }

    /// How a number is printed.
    static func text(_ metric: Metric, _ v: Double) -> String {
        switch metric {
        case .pointsPerShot, .assistTurnover, .passFirst, .stocksPerFoul: two(v)
        case .usage, .turnoverRate, .assistedShare, .stolenShare: pct(v)
        case .shotVsPoint: signed(v * 100) { String(Int($0.rounded())) }
        case .stocks, .rebounds: two(v)
        case .foulProjection, .offensiveRebounds, .defensiveRebounds, .efficiency, .consistency: one(v)
        case .plusMinus: signed(v, one)
        case .fatigue: signed(-v, two)
        }
    }

    /// Every number of the table for one athlete, with the class's beside it
    /// and — where it crosses a line — what a coach does about it.
    static func rows(_ n: Numbers, classAverage: [Metric: Double] = [:], chinese zh: Bool) -> [Row] {
        func games(_ k: Int) -> String { count(k, "game", "场", chinese: zh) }
        func need(_ have: Int, _ want: Int, _ en: String, _ cn: String) -> String {
            zh ? "需要 \(want) \(cn)，现有 \(have)" : "Needs \(want) \(en), has \(have)"
        }
        let noShots = zh ? "还没有记录出手的比赛" : "No game counts misses yet"
        let noShotsHint = zh ? "还没有记录出手的比赛（把「投篮」设为命中 + 不中，或在球场板上点球员记不中）"
                             : "No game counts misses yet (set Shots to Makes + misses, or tap a player on the court board for a miss)"
        let noTurnovers = zh ? "还没有记录过失误的比赛" : "No game has recorded a turnover yet"
        let noFouls = zh ? "还没有记录过犯规的比赛" : "No game has recorded a foul yet"
        let noClock = zh ? "还没有计时的比赛" : "No game was timed on the court yet"
        func classText(_ m: Metric) -> String? { classAverage[m].map { text(m, $0) } }

        var out: [Row] = []
        func add(_ m: Metric, value: Double?, shown: String? = nil, basis: String, missing: String,
                 read: Read? = nil) {
            let has = value != nil || shown != nil
            out.append(Row(metric: m, value: shown ?? value.map { text(m, $0) } ?? "—",
                           classValue: has ? classText(m) : nil,
                           basis: has ? basis : missing, read: has ? read?.text : nil,
                           flagged: has && (read?.flagged ?? false), hasValue: has))
        }

        // Points per shot.
        let shotBasis = zh ? "\(n.attempts) 次出手 · \(games(n.shotGames))" : "\(n.attempts) shots · \(games(n.shotGames))"
        let shotMissing = n.shotGames == 0 ? noShots : need(n.attempts, minimumShots, "shots", "次出手")
        add(.pointsPerShot, value: n.pointsPerShot, basis: shotBasis,
            missing: n.shotGames == 0 ? noShotsHint : shotMissing, read: n.pointsPerShot.flatMap { v -> Read? in
            if v < 0.9 { return (zh ? "低于 0.9：练选择出手（少投有人防守的球和远距离两分）。" : "Below 0.9: work on shot selection (fewer contested or long twos).", true) }
            if v > 1.1 { return (zh ? "高于 1.1：多给球。" : "Above 1.1: give them more touches.", true) }
            return nil
        })

        // Usage.
        let usageBasis: String = {
            let even = n.usageEven.map { zh ? " · 平均应占 \(pct($0))" : " · an even share is \(pct($0))" } ?? ""
            return (zh ? "全队 \(n.teamPlays) 个回合中的 \(n.plays) 个" : "\(n.plays) of the team's \(n.teamPlays) plays") + even
        }()
        add(.usage, value: n.usage, basis: usageBasis,
            missing: n.shotGames == 0 ? noShots : need(n.teamPlays, minimumTeamPlays, "team plays", "个全队回合"),
            read: n.usage.flatMap { v -> Read? in
                guard let even = n.usageEven, even > 0 else { return nil }
                if v >= 1.4 * even { return (zh ? "远高于平均：对照你想要的角色；太高就教分享球。" : "Well above an even share: compare it with the role you want; too high, teach them to move the ball.", true) }
                if v <= 0.6 * even { return (zh ? "远低于平均：有能力的话，为这名球员设计战术。" : "Well below an even share: if they are capable, run plays for them.", true) }
                return nil
            })

        // Shot share − point share.
        add(.shotVsPoint, value: n.shotVsPoint,
            basis: (n.shotShare.map { zh ? "出手占 \(pct($0))" : "\(pct($0)) of the shots" } ?? "")
                + (n.pointShare.map { zh ? " · 进球占 \(pct($0))" : " · \(pct($0)) of the baskets" } ?? ""),
            missing: n.shotGames == 0 ? noShots : need(n.attempts, minimumShots, "shots", "次出手"),
            read: n.shotVsPoint.flatMap { v -> Read? in
                if v >= 0.05 { return (zh ? "为正：在找出手，练出手选择。" : "Positive: they are hunting shots; work on shot IQ.", true) }
                if v <= -0.05 { return (zh ? "为负：鼓励多出手。" : "Negative: tell them to shoot more.", true) }
                return nil
            })

        // AST / TO.
        let pairBasis = zh ? "\(n.turnoverAssists) 助攻 · \(n.turnovers) 失误 · \(games(n.turnoverGames))"
                           : "\(n.turnoverAssists) assists · \(n.turnovers) turnovers · \(games(n.turnoverGames))"
        add(.assistTurnover, value: n.assistTurnover, shown: n.assistTurnoverIsClean ? "\(n.turnoverAssists) : 0" : nil,
            basis: pairBasis,
            missing: n.turnoverGames == 0 ? noTurnovers : need(n.turnoverAssists + n.turnovers, minimumPairs, "assists + turnovers", "次助攻加失误"),
            read: n.assistTurnover.flatMap { v -> Read? in
                v < 1 ? (zh ? "低于 1：练决策（2 打 1、3 打 2、读协防），限制运球次数。" : "Below 1: decision drills (2-on-1, 3-on-2, reading help defense) and limited dribbles.", true) : nil
            })

        // TO rate.
        add(.turnoverRate, value: n.turnoverRate,
            basis: zh ? "\(n.securityPlays) 个回合中 \(n.securityTurnovers) 次失误" : "\(n.securityTurnovers) of \(n.securityPlays) plays",
            missing: n.turnoverGames == 0 ? noTurnovers : n.shotGames == 0 ? noShots : need(n.securityPlays, minimumPlays, "plays", "个回合"),
            read: n.turnoverRate.flatMap { v -> Read? in
                v > 0.2 ? (zh ? "高于 20%：练护球（压迫下运球、转身、传球假动作）。" : "Above 20%: ball security work (handling under pressure, pivoting, pass fakes).", true) : nil
            })

        // Pass-first.
        add(.passFirst, value: n.passFirst,
            basis: zh ? "\(n.shotAssists) 助攻 · \(n.attempts) 次出手" : "\(n.shotAssists) assists · \(n.attempts) shots",
            missing: shotMissing,
            read: n.passFirst.flatMap { v -> Read? in
                guard let c = classAverage[.passFirst], c > 0 else { return nil }
                if v >= 1.5 * c { return (zh ? "组织者：对照位置；可以鼓励多得分。" : "A creator: check it against their position; push them to score more if that is the role.", false) }
                if v <= 0.5 * c { return (zh ? "得分手：对照位置；可以教多看场上。" : "A scorer: check it against their position; teach them to see the floor if that is the role.", false) }
                return nil
            })

        // Stocks.
        let stocksValue = n.stocksPerMinute ?? n.stocksPerGame
        add(.stocks, value: stocksValue,
            shown: n.stocksPerMinute.map { (zh ? "每分钟 " : "") + two($0) + (zh ? "" : " a min") }
                ?? n.stocksPerGame.map { (zh ? "每场 " : "") + one($0) + (zh ? "" : " a game") },
            basis: zh ? "\(n.steals) 抢断 · \(n.blocks) 盖帽 · \(games(n.games))" : "\(n.steals) steals · \(n.blocks) blocks · \(games(n.games))",
            missing: need(n.games, minimumGames, "games", "场"),
            read: stocksValue.flatMap { v -> Read? in
                guard let c = classAverage[.stocks], c > 0 else { return nil }
                if v >= 1.5 * c { return (zh ? "高：围绕这名球员安排防守角色。" : "High: build defensive roles around them.", false) }
                if v <= 0.5 * c { return (zh ? "低：练防守姿势、积极性和预判。" : "Low: work on stance, effort and anticipation.", true) }
                return nil
            })

        // Stocks / fouls.
        add(.stocksPerFoul, value: n.stocksPerFoul, shown: n.stocksPerFoulIsClean ? "\(n.foulStocks) : 0" : nil,
            basis: zh ? "\(n.foulStocks) 抢断盖帽 · \(n.fouls) 犯规 · \(games(n.foulGames))" : "\(n.foulStocks) stocks · \(n.fouls) fouls · \(games(n.foulGames))",
            missing: n.foulGames == 0 ? noFouls : need(n.foulStocks + n.fouls, minimumPairs, "stocks + fouls", "次抢断盖帽加犯规"),
            read: n.stocksPerFoul.flatMap { v -> Read? in
                v < 1 ? (zh ? "低于 1：伸手和补防太晚。教垂直起跳、移动脚步、手收回来。" : "Below 1: reaching and late contests. Teach verticality, moving the feet, hands back.", true) : nil
            })

        // Fouls in a full game.
        add(.foulProjection, value: n.foulProjection,
            basis: zh ? "\(n.timedFouls) 犯规 · \(Int(n.timedFoulMinutes.rounded())) 分钟" : "\(n.timedFouls) fouls in \(Int(n.timedFoulMinutes.rounded())) minutes",
            missing: n.foulGames == 0 ? noFouls : n.timedFoulGames == 0 ? noClock : need(Int(n.timedFoulMinutes), Int(minimumMinutes), "timed minutes", "分钟（计时）"),
            read: n.foulProjection.flatMap { v -> Read? in
                v >= 4 ? (zh ? "按这个速度整场会到 4 次以上：留不在场上。先练站位，再给时间。" : "At this rate a full game reaches 4 or more: they cannot stay on the floor. Fix positioning before minutes.", true) : nil
            })

        // Rebounds, and their kinds.
        let reboundValue = n.reboundsPerMinute ?? n.reboundsPerGame
        add(.rebounds, value: reboundValue,
            shown: n.reboundsPerMinute.map { (zh ? "每分钟 " : "") + two($0) + (zh ? "" : " a min") }
                ?? n.reboundsPerGame.map { (zh ? "每场 " : "") + one($0) + (zh ? "" : " a game") },
            basis: zh ? "\(n.rebounds) 篮板 · \(games(n.games))" : "\(n.rebounds) rebounds · \(games(n.games))",
            missing: need(n.games, minimumGames, "games", "场"))
        let unknown = max(0, n.kindRebounds - n.offensive - n.defensive)
        let kindBasis = (zh ? "进攻 \(n.offensive) · 防守 \(n.defensive)" : "\(n.offensive) offensive · \(n.defensive) defensive")
            + (unknown > 0 ? (zh ? " · 不明 \(unknown)" : " · \(unknown) unknown") : "") + " · " + games(n.kindGames)
        let kindMissing = n.kindGames == 0
            ? (zh ? "还没有能分辨的比赛：要有记录的投丢，篮板才分得出进攻还是防守" : "No game can tell yet: a rebound's kind is read from the missed shot before it")
            : need(n.kindGames, minimumGames, "games", "场")
        add(.offensiveRebounds, value: n.offensivePerGame,
            shown: n.offensivePerGame.map { (zh ? "每场 " : "") + one($0) + (zh ? "" : " a game") },
            basis: kindBasis, missing: kindMissing,
            read: n.offensivePerGame.flatMap { v -> Read? in
                guard let c = classAverage[.offensiveRebounds], c > 0, v <= 0.5 * c else { return nil }
                return (zh ? "低：练冲抢的时机和纪律。" : "Low: crashing discipline — when to go and when to get back.", false)
            })
        add(.defensiveRebounds, value: n.defensivePerGame,
            shown: n.defensivePerGame.map { (zh ? "每场 " : "") + one($0) + (zh ? "" : " a game") },
            basis: kindBasis, missing: kindMissing,
            read: n.defensivePerGame.flatMap { v -> Read? in
                guard let c = classAverage[.defensiveRebounds], c > 0, v <= 0.5 * c else { return nil }
                return (zh ? "低：练卡位习惯。" : "Low: box-out habits.", true)
            })

        // EFF.
        add(.efficiency, value: n.efficiencyPerGame,
            shown: n.efficiencyPerGame.map { g in
                (zh ? "每场 " : "") + one(g) + (zh ? "" : " a game") + (n.efficiencyPerMinute.map { (zh ? " · 每分钟 " : " · ") + two($0) + (zh ? "" : " a min") } ?? "")
            },
            basis: (zh ? "\(games(n.efficiencyGames))（记录出手的比赛）" : "\(games(n.efficiencyGames)) that count misses"),
            missing: n.shotGames == 0 ? noShots : need(n.efficiencyGames, minimumGames, "games that count misses", "场记录出手的比赛"),
            read: n.efficiencyPerGame.map { _ -> Read in (zh ? "用来排轮换，不用来评判一场比赛。" : "Use it to rank the rotation, not to judge one game.", false) })

        // Plus-minus.
        let plusMinusTotal = signed(Double(n.plusMinus)) { String(Int($0)) }
        add(.plusMinus, value: n.plusMinusPerGame,
            shown: n.plusMinusPerGame.map { signed($0, one) + (zh ? " / 场" : " a game") },
            basis: zh ? "\(games(n.plusMinusGames))（计时）· 合计 \(plusMinusTotal)" : "\(games(n.plusMinusGames)) timed · \(plusMinusTotal) in all",
            missing: n.plusMinusGames == 0 ? noClock : need(n.plusMinusGames, minimumGames, "timed games", "场计时比赛"),
            read: n.plusMinusPerGame.map { _ -> Read in (zh ? "队伍常换、样本小：只看，不计入技能图。" : "Teams are reshuffled and samples small: read it, it never moves the skill graph.", false) })

        // Off a pass.
        add(.assistedShare, value: n.assistedShare,
            basis: zh ? "\(n.loggedBaskets) 个进球中 \(n.assistedBaskets) 个有助攻" : "\(n.assistedBaskets) of \(n.loggedBaskets) baskets",
            missing: need(n.loggedBaskets, minimumPairs, "logged baskets", "个有记录的进球"))

        // Stolen or given away.
        add(.stolenShare, value: n.stolenShare,
            basis: zh ? "\(n.turnovers) 次失误中 \(n.turnoversStolen) 次被断，\(max(0, n.turnovers - n.turnoversStolen)) 次自己丢"
                      : "\(n.turnoversStolen) of \(n.turnovers) taken by an opponent, \(max(0, n.turnovers - n.turnoversStolen)) on their own",
            missing: n.turnoverGames == 0 ? noTurnovers : need(n.turnovers, 3, "turnovers", "次失误"),
            read: n.stolenShare.flatMap { v -> Read? in
                if v >= 0.6 { return (zh ? "多数是被断：练低重心运球、用身体护球、抬头。" : "Mostly taken from them: a low, tight handle, protecting the ball with the body, eyes up.", false) }
                if v <= 0.3 { return (zh ? "多数是自己丢：练传球前的脚步和读传球路线。" : "Mostly given away: footwork before passing and reading the passing lane.", false) }
                return nil
            })

        // Consistency.
        let steady = n.consistency
        add(.consistency, value: steady?.index,
            shown: steady.map { c in
                let word = c.index <= 1.5 ? (zh ? "稳定" : "Steady") : c.index >= 2.5 ? (zh ? "起伏大" : "Up and down") : (zh ? "正常" : "Normal")
                return "\(word) · \(one(c.mean)) ± \(one(c.deviation))"
            },
            basis: zh ? "每场进球数 · \(games(n.games))" : "Baskets a game · \(games(n.games))",
            missing: need(n.games, consistencyGames, "games", "场"),
            read: steady.flatMap { c -> Read? in
                c.index >= 2.5 ? (zh ? "波动大：看心态、准备和对手水平，不只是技术。" : "High variance: look at mindset, preparation or opponent level, not only skills.", true) : nil
            })

        // Fatigue.
        add(.fatigue, value: n.fatigue?.drop,
            shown: n.fatigue.map { f in
                (zh ? "每投得分 " : "PPS ") + two(f.shortPointsPerShot) + " → " + two(f.longPointsPerShot)
            },
            basis: n.fatigue.map { f in
                let turnovers: String = {
                    guard let a = f.shortTurnoverRate, let b = f.longTurnoverRate else { return "" }
                    return (zh ? " · 失误率 " : " · TO rate ") + pct(a) + " → " + pct(b)
                }()
                return (zh ? "上场 \(one(f.shortMinutes)) 分钟的比赛 → \(one(f.longMinutes)) 分钟的比赛" : "Games of \(one(f.shortMinutes)) min → games of \(one(f.longMinutes)) min") + turnovers
            } ?? "",
            missing: zh ? "需要上场时间明显不同的计时比赛，两边各有 \(minimumShots) 次出手" : "Needs timed games with clearly different minutes, and \(minimumShots) shots on each side",
            read: n.fatigue.flatMap { f -> Read? in
                f.drop >= 0.2 ? (zh ? "上场久了效率下滑：练体能，缩短每次上场的时间。" : "Efficiency drops with heavy minutes: conditioning work and shorter shifts.", true) : nil
            })

        return out
    }

    // MARK: Who took the ball from whom

    struct StealPairs: Equatable {
        /// Opponents this player took the ball from, most often first.
        var tookFrom: [(player: UUID, count: Int)] = []
        /// Opponents who took it from this player.
        var lostTo: [(player: UUID, count: Int)] = []

        static func == (a: StealPairs, b: StealPairs) -> Bool {
            a.tookFrom.map(\.player) == b.tookFrom.map(\.player) && a.tookFrom.map(\.count) == b.tookFrom.map(\.count)
                && a.lostTo.map(\.player) == b.lostTo.map(\.player) && a.lostTo.map(\.count) == b.lostTo.map(\.count)
        }
    }

    static func stealPairs(for player: UUID, sessions: [SessionEvent]) -> StealPairs {
        var took: [UUID: Int] = [:], lost: [UUID: Int] = [:]
        for session in sessions where !SessionLifecycle.didNotHappen(session) {
            for game in session.games where GameStatsReport.played(game) {
                for steal in game.stealLog ?? [] {
                    if steal.stealerId == player { took[steal.loserId, default: 0] += 1 }
                    if steal.loserId == player { lost[steal.stealerId, default: 0] += 1 }
                }
            }
        }
        func ordered(_ d: [UUID: Int]) -> [(player: UUID, count: Int)] {
            d.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.uuidString < $1.key.uuidString }.map { ($0.key, $0.value) }
        }
        return StealPairs(tookFrom: ordered(took), lostTo: ordered(lost))
    }
}
