import Foundation

// GAME ANALYTICS, REWRITTEN (29 Nov 2026, Luther: "rewrite analytics from
// the ground up to be strictly useful and insightful. no noise").
//
// The Games tab used to show a summary line, a story, folded panes of
// numbers, three display styles and a second list of "insights". It is now
// ONE short list of FINDINGS, at most `maximum`, each:
//   · a headline a coach can check against memory (real counts, not a model),
//   · what it rests on ("From 9 games"), and how far to trust it,
//   · ONE thing to do about it.
// A finding exists only when it crosses its threshold AND there is something
// to do; everything else is left out. Pure: the view only draws it.
//
// Scope is always the PROGRAM's games (a group's patterns, not one class's).
// Readers below reuse the counting rules everywhere else uses:
// GameStatsReport.played, participants, GameImpact (results, pairs, rating v
// games, training), GameChemistry (passes), and the court time / plus-minus
// the live screen counts.

enum GameAnalytics {
    enum Kind: String {
        case unplayed, playingTime, onCourt, results, mismatch, carrying, passing,
             shotSelection, shootMore, quiet, training, pair
    }

    enum Tone { case good, concern, neutral }

    enum Trust: Int {
        case early = 1, firming, solid
        static func from(games: Int) -> Trust { games >= 20 ? .solid : (games >= 10 ? .firming : .early) }
        func title(chinese: Bool) -> String {
            switch self {
            case .early: chinese ? "初步" : "Early read"
            case .firming: chinese ? "渐趋稳定" : "Firming up"
            case .solid: chinese ? "可靠" : "Solid"
            }
        }
    }

    struct Finding: Identifiable, Equatable {
        var id: String
        let kind: Kind
        let tone: Tone
        let headline: String
        /// The evidence in a sentence (numbers the coach can check).
        let detail: String
        /// The one thing to do.
        let action: String
        let players: [UUID]
        /// "From 9 games".
        let basis: String
        let trust: Trust
        /// A rating to look at again (opens the athlete's sliders).
        var reevaluate: UUID? = nil
        /// Higher comes first.
        let priority: Double
    }

    struct Inputs {
        var sessions: [SessionEvent]
        var roster: [UUID]
        var evaluations: [UUID: SkillsEvaluation] = [:]
        /// Plan minutes per skill of each session (PlanCoverage.minutes).
        var trained: [UUID: [DrillAttribute: Double]] = [:]
        var excluding: Set<UUID> = []
        var chinese = false
        var name: (UUID) -> String = { _ in "" }
    }

    struct Report: Equatable {
        var findings: [Finding] = []
        /// Played games and classes with games, in the program.
        var games = 0
        var sessions = 0
        /// What is missing before more can be said (empty when nothing is).
        var waiting: String = ""
    }

    static let maximum = 4

    // Thresholds, in one place.
    static let timedGamesNeeded = 3
    static let minutesShareFlag = 0.5          // half the group's minutes a game or less
    static let onCourtMinutesNeeded = 30.0     // a player's timed minutes before plus-minus speaks
    static let onCourtPer10Flag = 3.0          // points per 10 minutes
    static let passLoggedNeeded = 10
    static let shotsNeeded = 15

    static func make(_ input: Inputs) -> Report {
        let zh = input.chinese
        let name = input.name
        let happened = input.sessions.filter { !SessionLifecycle.didNotHappen($0) }
        let played = happened.flatMap { s in s.games.filter(GameStatsReport.played) }
        var report = Report(games: played.count,
                            sessions: happened.filter { $0.games.contains(where: GameStatsReport.played) }.count)
        guard !played.isEmpty else { return report }
        var out: [Finding] = []
        func games(_ n: Int) -> String { zh ? "基于 \(n) 场比赛" : "From \(n) game\(n == 1 ? "" : "s")" }
        func list(_ ids: [UUID]) -> String {
            let names = ids.prefix(3).map(name)
            let more = ids.count > 3 ? (zh ? " 等 \(ids.count) 人" : " and \(ids.count - 3) more") : ""
            return names.joined(separator: zh ? "、" : ", ") + more
        }

        // Per player: games, court seconds in timed games, plus-minus seconds.
        struct Tally { var games = 0, timedGames = 0, seconds = 0, pm = 0, pmSeconds = 0 }
        var tally: [UUID: Tally] = [:]
        var timedGames = 0
        for g in played {
            let timed = !(g.secondsOnCourt ?? [:]).isEmpty
            if timed { timedGames += 1 }
            for p in g.participants.keys where !input.excluding.contains(p) {
                var t = tally[p] ?? Tally()
                t.games += 1
                if timed, let s = g.secondsOnCourt {
                    t.timedGames += 1
                    t.seconds += s[p] ?? 0
                    if let pm = g.plusMinus { t.pm += pm[p] ?? 0; t.pmSeconds += s[p] ?? 0 }
                }
                tally[p] = t
            }
        }

        // 1 · ROSTERED, NOT PLAYING — the first thing a coach would want fixed.
        let sessionsWithGames = report.sessions
        let unplayed = input.roster.filter { tally[$0] == nil && !input.excluding.contains($0) }
        if sessionsWithGames >= 2, !unplayed.isEmpty {
            out.append(Finding(
                id: "unplayed", kind: .unplayed, tone: .concern,
                headline: zh ? "\(list(unplayed)) 还没上场打过比赛" : "\(list(unplayed)) \(unplayed.count == 1 ? "hasn't" : "haven't") played a game yet",
                detail: zh ? "已经在 \(sessionsWithGames) 次课里打了 \(played.count) 场比赛。"
                           : "\(played.count) games have been played over \(sessionsWithGames) sessions.",
                action: zh ? "下一场让他们首发。" : "Put them in the next game's starting lineup.",
                players: Array(unplayed.prefix(3)), basis: games(played.count), trust: .solid, priority: 100))
        }

        // 2 · PLAYING TIME — from court time, never from the game's length.
        if timedGames >= timedGamesNeeded {
            let perGame = tally.filter { $0.value.timedGames >= 2 }
                .mapValues { Double($0.seconds) / 60 / Double($0.timedGames) }
            if perGame.count >= 4 {
                let median = perGame.values.sorted()[perGame.count / 2]
                let short = perGame.filter { median > 0 && $0.value <= median * minutesShareFlag }
                    .sorted { $0.value != $1.value ? $0.value < $1.value : $0.key.uuidString < $1.key.uuidString }
                if let first = short.first {
                    let ids = short.map(\.key)
                    let mins = String(format: "%.1f", first.value), group = String(format: "%.1f", median)
                    out.append(Finding(
                        id: "playingTime", kind: .playingTime, tone: .concern,
                        headline: zh ? "\(name(first.key)) 每场只在场上 \(mins) 分钟，全队中位数是 \(group) 分钟"
                                     : "\(name(first.key)) is on court \(mins) minutes a game; the group's middle is \(group)",
                        detail: ids.count > 1
                            ? (zh ? "上场时间不到一半的还有 \(list(Array(ids.dropFirst())))。" : "Also under half: \(list(Array(ids.dropFirst()))).")
                            : (zh ? "按计时进行时在场上的时间。" : "Time on the court while the clock ran."),
                        action: zh ? "给更长的轮换，或让替补更早换上。" : "Give longer turns, or bring the bench on earlier.",
                        players: Array(ids.prefix(3)), basis: games(timedGames), trust: .from(games: timedGames),
                        priority: 90))
                }
            }
        }

        // 3 · ON-COURT IMPACT (plus-minus a 10 minutes) — where the clock was
        // timed; otherwise who their teams win with (GameImpact).
        let onCourt = tally.filter { Double($0.value.pmSeconds) / 60 >= onCourtMinutesNeeded }
            .mapValues { Double($0.pm) / (Double($0.pmSeconds) / 600) }
        var impactSpoke = false
        if onCourt.count >= 4 {
            let ordered = onCourt.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.uuidString < $1.key.uuidString }
            if let best = ordered.first, best.value >= onCourtPer10Flag {
                let v = String(format: "%+.1f", best.value)
                out.append(Finding(
                    id: "onCourt.best", kind: .onCourt, tone: .good,
                    headline: zh ? "\(name(best.key)) 在场时，球队每 10 分钟净胜 \(v) 分"
                                 : "With \(name(best.key)) on court, their team is \(v) points every 10 minutes",
                    detail: zh ? "在场 \(Int(Double(tally[best.key]?.pmSeconds ?? 0) / 60)) 分钟的得失分差。队友是谁没有算进去。"
                               : "The score while they were on the floor, over \(Int(Double(tally[best.key]?.pmSeconds ?? 0) / 60)) minutes. Who they played with is not allowed for.",
                    action: zh ? "分队时把他和较弱的队员放在一起，让两队更均衡。" : "When you split teams, put them with weaker players to even the game.",
                    players: [best.key], basis: games(timedGames), trust: .from(games: timedGames), priority: 70))
                impactSpoke = true
            }
            if let worst = ordered.last, worst.value <= -onCourtPer10Flag, worst.key != ordered.first?.key {
                let v = String(format: "%+.1f", worst.value)
                out.append(Finding(
                    id: "onCourt.worst", kind: .onCourt, tone: .concern,
                    headline: zh ? "\(name(worst.key)) 在场时，球队每 10 分钟 \(v) 分"
                                 : "With \(name(worst.key)) on court, their team is \(v) points every 10 minutes",
                    detail: zh ? "得失分差，在场 \(Int(Double(tally[worst.key]?.pmSeconds ?? 0) / 60)) 分钟。可能是位置、对位或队友的问题。"
                               : "The score while they were on the floor, over \(Int(Double(tally[worst.key]?.pmSeconds ?? 0) / 60)) minutes. It can be the role, the match-up or the teammates.",
                    action: zh ? "看一场他的比赛：给他一个简单明确的任务（卡位、防一个人）。" : "Watch one of their games and give them one clear job (box out, guard one player).",
                    players: [worst.key], basis: games(timedGames), trust: .from(games: timedGames), priority: 68))
                impactSpoke = true
            }
        }

        let impact = GameImpact.report(sessions: input.sessions, trained: input.trained,
                                       evaluations: input.evaluations, excluding: input.excluding)
        if !impactSpoke, impact.hasResults {
            let named = impact.impact.filter { $0.games >= GameImpact.minimumPlayerGames }
            if let top = named.max(by: { $0.worth < $1.worth }), top.worth >= 0.3, top.wins > top.losses {
                out.append(Finding(
                    id: "results.best", kind: .results, tone: .good,
                    headline: zh ? "\(name(top.playerId)) 所在的队赢了 \(top.games) 场中的 \(top.wins) 场"
                                 : "\(name(top.playerId))'s teams have won \(top.wins) of \(top.games)",
                    detail: zh ? "把队友的强弱考虑进去后，仍是最能帮球队赢球的人。" : "Even allowing for who was on the team with them, the one who helps a team win most.",
                    action: zh ? "分队时把他算作强点，分在较弱的一边。" : "Count them as a strength when you split teams; put them on the weaker side.",
                    players: [top.playerId], basis: games(impact.games.count), trust: .from(games: impact.games.count), priority: 60))
            }
        }

        // 4 · RATING V GAMES — the coach's sliders against what games show.
        for m in impact.mismatches.prefix(1) {
            let axis = m.axis.title(chinese: zh)
            out.append(Finding(
                id: "mismatch." + m.id, kind: .mismatch, tone: .neutral,
                headline: m.playsAbove
                    ? (zh ? "\(name(m.playerId)) 的\(axis)比打分高：比赛里排第 \(m.rank)/\(m.of)" : "\(name(m.playerId)) plays above their \(axis.lowercased()) rating — \(ordinal(m.rank)) of \(m.of) in games")
                    : (zh ? "\(name(m.playerId)) 的\(axis)打分 \(m.rating)，比赛里只排第 \(m.rank)/\(m.of)" : "\(name(m.playerId)) is rated \(m.rating) at \(axis.lowercased()) but is \(ordinal(m.rank)) of \(m.of) in games"),
                detail: zh ? "打分和比赛数据差了半个队伍以上。" : "The rating and the games put them half the group apart.",
                action: zh ? "重新看一下这项打分。" : "Look at that rating again.",
                players: [m.playerId], basis: games(played.count), trust: .from(games: played.count),
                reevaluate: m.playerId, priority: 55))
        }

        // 5 · ONE PLAYER CARRYING THE SCORING.
        if let d = impact.watch.dependence {
            out.append(Finding(
                id: "carrying", kind: .carrying, tone: .concern,
                headline: zh ? "\(name(d.top)) 一个人打进了 \(pct(d.topShare)) 的球" : "\(name(d.top)) scores \(pct(d.topShare)) of all baskets",
                detail: zh ? "前两名合计 \(pct(d.topTwoShare))。" : "The top two together: \(pct(d.topTwoShare)).",
                action: zh ? "加一条规则：投篮前每个人都要碰到球，或者新的得分手进球算双倍。" : "Add a rule: everyone touches it before a shot, or a basket by a new scorer counts double.",
                players: [d.top], basis: games(d.games), trust: .from(games: d.games), priority: 52))
        }

        // 6 · BALL MOVEMENT — only when it calls for something.
        let chem = GameChemistry.summary(sessions: input.sessions, excluding: input.excluding)
        if chem.baskets >= passLoggedNeeded, chem.assistedShare < 0.25 {
            out.append(Finding(
                id: "passing", kind: .passing, tone: .concern,
                headline: zh ? "只有 \(pct(chem.assistedShare)) 的进球来自传球" : "Only \(pct(chem.assistedShare)) of baskets come off a pass",
                detail: zh ? "记录了 \(chem.baskets) 个进球。大多是个人单打。" : "\(chem.baskets) logged baskets — mostly one player going alone.",
                action: zh ? "下次比赛规定：投篮前至少三次传球。" : "Next game: three passes before a shot.",
                players: [], basis: games(chem.games), trust: .from(games: chem.games), priority: 45))
        }

        // 7 · SHOOTING — only from games that counted misses.
        let shots = GameStatsReport.shooting(sessions: input.sessions, excluding: input.excluding)
            .filter { $0.attempts >= shotsNeeded }
        if shots.count >= 3 {
            let made = shots.reduce(0) { $0 + $1.made }, att = shots.reduce(0) { $0 + $1.attempts }
            let group = Double(made) / Double(max(1, att))
            let perGameAttempts = shots.map { Double($0.attempts) / Double(max(1, $0.games)) }
            let busy = perGameAttempts.sorted()[perGameAttempts.count / 2]
            // Takes many and makes few.
            if let wild = shots.enumerated()
                .filter({ perGameAttempts[$0.offset] > busy && $0.element.share <= group - 0.15 })
                .min(by: { $0.element.share < $1.element.share })?.element {
                out.append(Finding(
                    id: "shotSelection", kind: .shotSelection, tone: .concern,
                    headline: zh ? "\(name(wild.playerId)) 投得多、进得少：\(pct(wild.share))（\(wild.made)/\(wild.attempts)）"
                                 : "\(name(wild.playerId)) shoots a lot and makes \(pct(wild.share)) (\(wild.made) of \(wild.attempts))",
                    detail: zh ? "全队命中率 \(pct(group))。" : "The group makes \(pct(group)).",
                    action: zh ? "练习选择投篮：只投篮下和空位。" : "Work on shot choice: shots at the rim and open looks only.",
                    players: [wild.playerId], basis: games(wild.games), trust: .from(games: wild.games), priority: 40))
            }
            // Makes many and hardly shoots.
            if let shy = shots.enumerated()
                .filter({ perGameAttempts[$0.offset] < busy && $0.element.share >= group + 0.15 })
                .max(by: { $0.element.share < $1.element.share })?.element {
                out.append(Finding(
                    id: "shootMore", kind: .shootMore, tone: .good,
                    headline: zh ? "\(name(shy.playerId)) 命中 \(pct(shy.share))，但出手很少" : "\(name(shy.playerId)) makes \(pct(shy.share)) but rarely shoots",
                    detail: zh ? "全队命中率 \(pct(group))；\(shy.made)/\(shy.attempts)。" : "The group makes \(pct(group)); \(shy.made) of \(shy.attempts).",
                    action: zh ? "鼓励他多出手。" : "Tell them to shoot more.",
                    players: [shy.playerId], basis: games(shy.games), trust: .from(games: shy.games), priority: 38))
            }
        }

        // 8 · ON THE FLOOR, NOTHING HAPPENING.
        if !impact.watch.quiet.isEmpty {
            let ids = impact.watch.quiet
            out.append(Finding(
                id: "quiet", kind: .quiet, tone: .concern,
                headline: zh ? "\(list(ids)) 打了 \(GameImpact.minimumPlayerGames) 场以上，没有任何数据" : "\(list(ids)) \(ids.count == 1 ? "has" : "have") played \(GameImpact.minimumPlayerGames)+ games without a single stat",
                detail: zh ? "没有得分、篮板、助攻、抢断或盖帽。" : "No point, rebound, assist, steal or block.",
                action: zh ? "给他们一个能完成的任务：每次都去抢篮板。" : "Give them one job they can do: crash the boards every shot.",
                players: Array(ids.prefix(3)), basis: games(played.count), trust: .from(games: played.count), priority: 35))
        }

        // 9 · DID TRAINING SHOW UP IN GAMES.
        for t in impact.transfer where t.direction != 0 {
            let axis = t.axis.title(chinese: zh)
            out.append(Finding(
                id: "training." + t.id, kind: .training, tone: t.direction > 0 ? .good : .concern,
                headline: t.direction > 0
                    ? (zh ? "练了\(axis)，比赛里也看到了" : "The \(axis.lowercased()) work is showing in games")
                    : (zh ? "练了\(axis)，比赛里还没看到" : "The \(axis.lowercased()) work isn't showing in games yet"),
                detail: zh ? "最近 \(t.classes) 次课 \(pct(t.share)) 的时间在练；比赛数字从 \(number(t.before)) 到 \(number(t.now))。"
                           : "\(pct(t.share)) of the last \(t.classes) sessions went on it; the game number went from \(number(t.before)) to \(number(t.now)).",
                action: t.direction > 0 ? (zh ? "保持，再加一点难度。" : "Keep it, and make it a little harder.")
                                        : (zh ? "在比赛里加一条用到这项技术的规则。" : "Add a game rule that makes them use it."),
                players: [], basis: games(played.count), trust: .from(games: played.count), priority: 30))
            break
        }

        // 10 · A PAIR THAT LOSES TOGETHER.
        if impact.hasResults, let pair = impact.pairs
            .filter({ $0.games >= GameImpact.minimumPairGames && $0.losses >= $0.wins + 3 })
            .min(by: { $0.margin < $1.margin }) {
            out.append(Finding(
                id: "pair", kind: .pair, tone: .concern,
                headline: zh ? "\(name(pair.first)) 和 \(name(pair.second)) 同队时 \(pair.wins) 胜 \(pair.losses) 负"
                             : "\(name(pair.first)) and \(name(pair.second)) together: \(pair.wins) won, \(pair.losses) lost",
                detail: zh ? "\(pair.games) 场同队。队里其他人是谁没有算进去。" : "\(pair.games) games on the same team. Who else was on it is not allowed for.",
                action: zh ? "下次分开分队，看看会不会不同。" : "Split them next time and see if it changes.",
                players: [pair.first, pair.second], basis: games(pair.games), trust: .from(games: pair.games), priority: 25))
        }

        report.findings = Array(out.sorted { $0.priority != $1.priority ? $0.priority > $1.priority : $0.id < $1.id }.prefix(maximum))
        if report.findings.isEmpty {
            report.waiting = waitingNote(games: played.count, timed: timedGames, results: impact.games.count, zh: zh)
        }
        return report
    }

    /// What more would let analytics speak.
    static func waitingNote(games: Int, timed: Int, results: Int, zh: Bool) -> String {
        if results < GameImpact.minimumGames || timed < timedGamesNeeded {
            return zh
                ? "目前没有需要你处理的。两队对抗打满 \(GameImpact.minimumGames) 场（现在 \(results) 场）、开着比赛计时打满 \(timedGamesNeeded) 场（现在 \(timed) 场）后，这里会说出谁的上场时间太少、谁在场时球队更好，以及该怎么调整。"
                : "Nothing needs you right now. After \(GameImpact.minimumGames) games between two teams (\(results) so far) and \(timedGamesNeeded) with the game clock running (\(timed) so far), this will say who is short of court time, who makes their team better on the floor, and what to change."
        }
        return zh ? "\(games) 场比赛里没有需要你处理的情况。" : "Nothing in \(games) games needs your attention."
    }

    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    static func number(_ v: Double) -> String { v >= 1 ? String(format: "%.1f", v) : String(format: "%.2f", v) }
    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (1, let t) where t != 11: suffix = "st"
        case (2, let t) where t != 12: suffix = "nd"
        case (3, let t) where t != 13: suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}
