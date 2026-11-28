import Foundation

// THE STORY OF THE GAMES (28 Nov 2026, Luther on the reworked dashboard:
// "still not convinced" — "just lists of numbers, too many cards, numbers
// hard to trust"; wanted: "story first … but give me a way to change that
// within the app, reorganize or choose styles").
//
// Pure. Turns what GameImpact, GameChemistry and the shooting lines found
// into a few SENTENCES, each saying (1) what happened in words a coach can
// check against memory — "teams have won 6 of 7", never a model's number
// alone —, (2) what it means on the court, and (3) how many games it stands
// on and how far to trust it. The dashboard shows the strongest three in
// large type; the numbers sit under them, folded.

/// A part of the dashboard the coach can reorder or hide.
enum GameDashboardSection: String, CaseIterable, Identifiable {
    case impact, pairs, transfer, mismatch, watch, scoring, connections, shooting
    var id: String { rawValue }

    /// Read from RESULTS (the whole program) rather than counted stats.
    var isResult: Bool {
        switch self {
        case .impact, .pairs, .transfer, .mismatch, .watch: true
        case .scoring, .connections, .shooting: false
        }
    }

    func title(chinese: Bool) -> String {
        switch self {
        case .impact: chinese ? "谁让球队赢球" : "Who makes their team win"
        case .pairs: chinese ? "同队时的组合" : "Pairs on the same team"
        case .transfer: chinese ? "练的东西打出来了吗" : "Did training show up"
        case .mismatch: chinese ? "评分和比赛不一致" : "Rating and games disagree"
        case .watch: chinese ? "留意" : "Worth watching"
        case .scoring: chinese ? "接传球还是自己创造" : "Off a pass or self-created"
        case .connections: chinese ? "传球配合" : "Connections"
        case .shooting: chinese ? "投篮命中率" : "Shooting"
        }
    }

    var icon: String {
        switch self {
        case .impact: "trophy"
        case .pairs: "person.2"
        case .transfer: "arrow.triangle.turn.up.right.diamond"
        case .mismatch: "arrow.left.arrow.right"
        case .watch: "eye"
        case .scoring: "basketball"
        case .connections: "person.2.wave.2"
        case .shooting: "scope"
        }
    }
}

/// How the dashboard is laid out — the coach's choice, kept on the device.
enum GameDashboardStyle: String, CaseIterable, Identifiable {
    /// The takeaways in large type, the numbers folded under them.
    case story
    /// The takeaways alone.
    case brief
    /// Every section open, as cards.
    case detailed
    var id: String { rawValue }

    func title(chinese: Bool) -> String {
        switch self {
        case .story: chinese ? "先讲结论" : "Story"
        case .brief: chinese ? "只看结论" : "Brief"
        case .detailed: chinese ? "全部展开" : "Detailed"
        }
    }

    func detail(chinese: Bool) -> String {
        switch self {
        case .story: chinese ? "最重要的三句话，数字收在下面，点开再看。" : "The three things that matter, in words. The numbers are folded underneath."
        case .brief: chinese ? "只有那几句话，没有别的。" : "Only the sentences. Nothing else."
        case .detailed: chinese ? "每一部分都展开成卡片。" : "Every section open, as cards."
        }
    }
}

/// The coach's arrangement, stored as two short strings.
enum GameDashboardLayout {
    static let styleKey = "games.dashboard.style"
    static let orderKey = "games.dashboard.order"
    static let hiddenKey = "games.dashboard.hidden"

    /// The stored order, with unknown names dropped and sections this build
    /// added since put at the end in their usual place.
    static func order(from raw: String) -> [GameDashboardSection] {
        var seen = Set<GameDashboardSection>()
        var order = raw.split(separator: ",").compactMap { GameDashboardSection(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }
        order += GameDashboardSection.allCases.filter { !seen.contains($0) }
        return order
    }

    static func hidden(from raw: String) -> Set<GameDashboardSection> {
        Set(raw.split(separator: ",").compactMap { GameDashboardSection(rawValue: String($0)) })
    }

    static func raw(_ sections: [GameDashboardSection]) -> String { sections.map(\.rawValue).joined(separator: ",") }
    static func raw(_ sections: Set<GameDashboardSection>) -> String {
        GameDashboardSection.allCases.filter(sections.contains).map(\.rawValue).joined(separator: ",")
    }
}

enum GameStory {
    enum Tone: Equatable { case good, concern, neutral }

    /// How far a reading can be trusted, from the games it stands on.
    enum Trust: Int, Equatable {
        case early = 1, firming, solid
        static func from(games: Int) -> Trust { games >= 20 ? .solid : (games >= 10 ? .firming : .early) }
        func title(chinese: Bool) -> String {
            switch self {
            case .early: chinese ? "初步判断" : "Early read"
            case .firming: chinese ? "逐渐可靠" : "Firming up"
            case .solid: chinese ? "可靠" : "Solid"
            }
        }
    }

    struct Takeaway: Identifiable, Equatable {
        let id: String
        /// Where its numbers are — opened when the sentence is tapped.
        let section: GameDashboardSection
        let tone: Tone
        /// The sentence, in large type.
        let headline: String
        /// What it means on the court, or what to do with it.
        let meaning: String
        /// "From 7 games".
        let basis: String
        let trust: Trust
        /// Who it is about (photos).
        let players: [UUID]
        /// Higher comes first.
        let score: Double
    }

    /// Every sentence the data supports, strongest first.
    static func takeaways(report: GameImpact.Report, shooting: [GameStatsReport.ShootingLine],
                          chemistry: GameChemistry.Summary, hidden: Set<GameDashboardSection> = [],
                          chinese: Bool, name: (UUID) -> String) -> [Takeaway] {
        var found: [Takeaway] = []
        let zh = chinese
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        func num(_ v: Double) -> String { String(format: "%.1f", abs(v)) }
        func games(_ n: Int) -> String { zh ? "来自 \(n) 场比赛" : "From \(n) game\(n == 1 ? "" : "s")" }

        // 1 · Whose teams win, whose lose.
        if report.hasResults {
            let named = report.impact.filter { $0.games >= GameImpact.minimumPlayerGames }
            if let top = named.max(by: { $0.worth < $1.worth }), top.worth >= 0.3, top.wins > top.losses {
                found.append(Takeaway(
                    id: "impact.top.\(top.playerId)", section: .impact, tone: .good,
                    headline: zh ? "\(name(top.playerId)) 所在的队 \(top.games) 场赢了 \(top.wins) 场"
                                 : "\(name(top.playerId))'s teams have won \(top.wins) of \(top.games)",
                    meaning: zh ? "考虑了队友和对手之后，有这名队员的队每场大约多赢 \(num(top.worth)) 个球。分队时把这一点算进去。"
                                : "Allowing for teammates and opponents, a team is about \(num(top.worth)) baskets a game better with them on it. Count that when you split teams.",
                    basis: games(top.games), trust: .from(games: top.games), players: [top.playerId],
                    score: 3 + top.worth * min(1, Double(top.games) / 8)))
            }
            if let low = named.min(by: { $0.worth < $1.worth }), low.worth <= -0.3, low.losses > low.wins {
                found.append(Takeaway(
                    id: "impact.low.\(low.playerId)", section: .impact, tone: .concern,
                    headline: zh ? "\(name(low.playerId)) 所在的队 \(low.games) 场输了 \(low.losses) 场"
                                 : "\(name(low.playerId))'s teams have lost \(low.losses) of \(low.games)",
                    meaning: zh ? "考虑了队友和对手之后，有这名队员的队每场大约少赢 \(num(low.worth)) 个球。看看搭档是谁、在场上的任务是什么——换个角色或搭档可能就不同。"
                                : "Allowing for teammates and opponents, a team comes out about \(num(low.worth)) baskets a game behind with them on it. Look at who they play with and what they are asked to do — a different role or partner may change it.",
                    basis: games(low.games), trust: .from(games: low.games), players: [low.playerId],
                    score: 2.2 + abs(low.worth) * min(1, Double(low.games) / 8)))
            }

            // 2 · Pairs. The record is said as it is (won, lost — a draw
            // is neither); the margin is their team's plain average.
            func record(_ p: GameImpact.Pair) -> String {
                zh ? "\(p.games) 场 \(p.wins) 胜 \(p.losses) 负" : "\(p.wins) won, \(p.losses) lost in \(p.games) games"
            }
            if let best = report.pairs.first, best.margin >= 0.75, best.wins > best.losses {
                found.append(Takeaway(
                    id: "pair.best.\(best.id)", section: .pairs, tone: .good,
                    headline: zh ? "\(name(best.first)) 和 \(name(best.second)) 同队：\(record(best))"
                                 : "\(name(best.first)) and \(name(best.second)) on the same team: \(record(best))",
                    meaning: zh ? "两人同队时，球队平均每场多赢 \(num(best.margin)) 个球（没有扣除其他队友的影响）。值得再放在一起试试；训练分队时拆开才公平。"
                                : "Their team has come out \(num(best.margin)) baskets a game ahead on average. Who else was on the team is not allowed for — worth trying together again before relying on it; split them for fair teams in practice.",
                    basis: games(best.games), trust: .from(games: best.games), players: [best.first, best.second],
                    score: 2.4 + best.margin * 0.4))
            }
            if let worst = report.pairs.last, worst.margin <= -0.75, worst.losses > worst.wins {
                found.append(Takeaway(
                    id: "pair.worst.\(worst.id)", section: .pairs, tone: .concern,
                    headline: zh ? "\(name(worst.first)) 和 \(name(worst.second)) 同队：\(record(worst))"
                                 : "\(name(worst.first)) and \(name(worst.second)) on the same team: \(record(worst))",
                    meaning: zh ? "两人同队时，球队平均每场输 \(num(worst.margin)) 个球（没有扣除其他队友的影响）。试试把两人分到两边，或给其中一人不同的任务。"
                                : "Their team has come out \(num(worst.margin)) baskets a game behind on average. Who else was on the team is not allowed for. Try them on opposite teams, or give one of them a different job.",
                    basis: games(worst.games), trust: .from(games: worst.games), players: [worst.first, worst.second],
                    score: 2.3 + abs(worst.margin) * 0.4))
            }
        }

        // 3 · One player carrying the scoring.
        if let d = report.watch.dependence {
            found.append(Takeaway(
                id: "watch.dependence.\(d.top)", section: .watch, tone: .concern,
                headline: zh ? "\(name(d.top)) 一个人进了全队 \(pct(d.topShare)) 的球"
                             : "\(name(d.top)) makes \(pct(d.topShare)) of all the baskets",
                meaning: zh ? "前两名合计 \(pct(d.topTwoShare))。全队得分靠一个人——加一条分享球的规则（比如进球前必须传三次）能把得分分散开。"
                            : "The top two make \(pct(d.topTwoShare)). The group's scoring rests on one player — a rule that shares the ball (three passes before a shot) would spread it.",
                basis: games(d.games), trust: .from(games: d.games), players: [d.top],
                score: 2.6 + d.topShare))
        }

        // 4 · Did what was trained show up. Only a move that shows in the
        // numbers as printed: "0.1 before, 0.1 since" is not a finding.
        let value: (GameImpact.Transfer, Double) -> String = { t, v in
            t.metric == .offAPass ? pct(v) : String(format: "%.2f", v)
        }
        let moved = report.transfer.filter { $0.direction != 0 && value($0, $0.before) != value($0, $0.now) }
        if let t = moved.max(by: { abs(change($0)) != abs(change($1)) ? abs(change($0)) < abs(change($1)) : $0.id > $1.id }) {
            let skill = t.axis.title(chinese: zh)
            let metric: String = switch t.metric {
            case .offAPass: zh ? "接传球得分的比例" : "Baskets made off a pass"
            case .stocks: zh ? "每人每场抢断加盖帽" : "Steals and blocks a player a game"
            case .baskets: zh ? "每人每场进球" : "Baskets a player a game"
            }
            let up = t.direction > 0
            found.append(Takeaway(
                id: "transfer.\(t.axis.rawValue)", section: .transfer, tone: up ? .good : .concern,
                headline: up ? (zh ? "开始练\(skill)后，比赛里的数据上来了" : "\(skill): the game number is up since you trained it")
                             : (zh ? "练了\(skill)，比赛里的数据还没上来" : "\(skill): the game number has not moved up yet"),
                meaning: zh ? "\(metric)：之前的比赛 \(value(t, t.before))，最近的比赛 \(value(t, t.now))。最近有 \(t.classes) 节课练了这一项。\(up ? "" : "可以加一条逼出这项技术的比赛规则。")"
                            : "\(metric): \(value(t, t.before)) in earlier games, \(value(t, t.now)) in the latest. \(t.classes) recent class\(t.classes == 1 ? "" : "es") worked on it.\(up ? "" : " A game rule that forces the skill may help it carry over.")",
                basis: zh ? "对比之前和最近的比赛" : "Earlier games against the latest",
                trust: .early, players: [],
                score: 2.5 + min(1, abs(change(t)))))
        }

        // 5 · A rating the games disagree with.
        if let m = report.mismatches.first {
            let skill = m.axis.title(chinese: zh)
            found.append(Takeaway(
                id: "mismatch.\(m.id)", section: .mismatch, tone: .neutral,
                headline: m.playsAbove
                    ? (zh ? "\(name(m.playerId)) 的比赛表现高于\(skill)评分" : "\(name(m.playerId)) plays above their \(skill) rating")
                    : (zh ? "\(name(m.playerId)) 的\(skill)评分高于比赛表现" : "\(name(m.playerId))'s \(skill) rating is ahead of their games"),
                meaning: zh ? "评 \(m.rating) 分，比赛里在 \(m.of) 人中排第 \(m.rank)。\(m.playsAbove ? "也许该调高评分。" : "技术还没带进比赛，或评分该再看看。")"
                            : "Rated \(m.rating), but \(ordinal(m.rank)) of \(m.of) in games. \(m.playsAbove ? "The rating may be due a raise." : "The skill has not carried into games yet, or the rating is worth another look.")",
                basis: zh ? "评分对比比赛数据" : "The rating against game numbers",
                trust: .early, players: [m.playerId], score: 1.8))
        }

        // 6 · Players the games pass by.
        if !report.watch.quiet.isEmpty {
            let quiet = report.watch.quiet
            let names = quiet.prefix(4).map(name).joined(separator: zh ? "、" : ", ") + (quiet.count > 4 ? (zh ? " 等" : " and more") : "")
            let one = quiet.count == 1
            found.append(Takeaway(
                id: "watch.quiet", section: .watch, tone: .concern,
                headline: one
                    ? (zh ? "\(name(quiet[0])) 打了三场以上，还没有任何数据" : "\(name(quiet[0])) has no stat in any game so far")
                    : (zh ? "\(quiet.count) 名队员打了三场以上，还没有任何数据" : "\(quiet.count) players have no stat in any game so far"),
                meaning: zh ? "\(one ? "" : names + "。")三场以上没有记录到得分、篮板、助攻、抢断或盖帽，在场上还没参与进来。给\(one ? "这名队员" : "每人")一个明确的任务，也看看记分时有没有漏记。"
                            : "\(one ? "" : names + ". ")No basket, rebound, assist, steal or block recorded in three or more games. Give \(one ? "them" : "each") one clear job — and check nothing was missed while scoring.",
                basis: zh ? "上场三场或以上" : "Three games or more on the floor",
                trust: .early, players: Array(quiet.prefix(3)), score: 2.0 + min(1, Double(quiet.count) * 0.2)))
        }

        // 7 · Shooting (games that counted misses).
        let made = shooting.reduce(0) { $0 + $1.made }, attempts = shooting.reduce(0) { $0 + $1.attempts }
        if attempts >= 20 {
            let best = shooting.filter { $0.attempts >= 5 }.max {
                $0.share != $1.share ? $0.share < $1.share
                    : ($0.attempts != $1.attempts ? $0.attempts < $1.attempts : $0.playerId.uuidString > $1.playerId.uuidString)
            }
            let busiest = shooting.first
            var meaning = ""
            if let best {
                meaning += zh ? "最准：\(name(best.playerId)) \(best.made)/\(best.attempts)。" : "Most accurate: \(name(best.playerId)), \(best.made) of \(best.attempts). "
            }
            if let busiest, busiest.playerId != best?.playerId {
                meaning += zh ? "出手最多：\(name(busiest.playerId)) \(busiest.made)/\(busiest.attempts)。" : "Most shots: \(name(busiest.playerId)), \(busiest.made) of \(busiest.attempts)."
            }
            var shooters: [UUID] = []
            if let best { shooters.append(best.playerId) }
            if let busiest, !shooters.contains(busiest.playerId) { shooters.append(busiest.playerId) }
            let share = Double(made) / Double(attempts)
            found.append(Takeaway(
                id: "shooting", section: .shooting, tone: .neutral,
                headline: zh ? "全队投篮 \(attempts) 投 \(made) 中，命中率 \(pct(share))"
                             : "The group makes \(pct(share)) of its shots",
                meaning: meaning.trimmingCharacters(in: .whitespaces),
                basis: zh ? "\(attempts) 次出手" : "\(made) made of \(attempts) shots",
                trust: attempts >= 100 ? .solid : (attempts >= 50 ? .firming : .early),
                players: shooters,
                score: 1.5))
        }

        // 8 · How the baskets are made. The band is chosen on the
        // percentage as printed, so the words never contradict the number.
        if chemistry.baskets >= 10 {
            let share = chemistry.assistedShare
            let percent = Int((share * 100).rounded())
            let top = chemistry.duos.first?.count ?? 0
            let duo = top >= 2 ? chemistry.duos.filter { $0.count == top }.min { $0.id < $1.id } : nil
            var meaning: String
            switch percent {
            case ..<25: meaning = zh ? "大多数进球是自己创造的。想要更多配合，就练传切，并在比赛里给助攻加分。" : "Most baskets are self-created. For more team play, train pass-and-cut and reward the assist in games."
            case ..<40: meaning = zh ? "自己创造的进球比接传球的多。" : "More baskets are self-created than come off a pass."
            case ...60: meaning = zh ? "传球得分和自己创造大致各半。" : "About an even mix of passing and self-created scoring."
            default: meaning = zh ? "球在转移：大多数进球来自队友的传球。" : "The ball moves: most baskets come from a teammate's pass."
            }
            if let duo {
                meaning += zh ? " 最常见的配合：\(name(duo.passer)) → \(name(duo.scorer))（\(duo.count) 次）。"
                              : " Most frequent connection: \(name(duo.passer)) to \(name(duo.scorer)), \(duo.count) times."
            }
            found.append(Takeaway(
                id: "scoring", section: .scoring, tone: percent < 25 ? .concern : (percent > 60 ? .good : .neutral),
                headline: zh ? "\(percent)% 的进球来自队友传球" : "\(percent)% of baskets come off a pass",
                meaning: meaning,
                basis: zh ? "\(chemistry.baskets) 个有记录的进球" : "\(chemistry.baskets) logged baskets",
                trust: chemistry.baskets >= 60 ? .solid : (chemistry.baskets >= 25 ? .firming : .early),
                players: duo.map { [$0.passer, $0.scorer] } ?? [],
                score: 1.2 + (percent < 25 || percent > 60 ? 0.9 : 0)))
        }

        return found.filter { !hidden.contains($0.section) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.id < $1.id }
    }

    /// The few to show in large type: strongest first, one a section before
    /// any section speaks twice.
    static func lead(_ all: [Takeaway], count: Int = 3) -> [Takeaway] {
        var picked: [Takeaway] = [], used = Set<GameDashboardSection>()
        for t in all where picked.count < count && used.insert(t.section).inserted { picked.append(t) }
        for t in all where picked.count < count && !picked.contains(t) { picked.append(t) }
        return picked.sorted { $0.score != $1.score ? $0.score > $1.score : $0.id < $1.id }
    }

    private static func change(_ t: GameImpact.Transfer) -> Double {
        t.before > 0 ? (t.now - t.before) / t.before : (t.now > 0 ? 1 : 0)
    }

    private static func ordinal(_ n: Int) -> String {
        let suffix = (11...13).contains(n % 100) ? "th" : (["th", "st", "nd", "rd"] + Array(repeating: "th", count: 6))[n % 10]
        return "\(n)\(suffix)"
    }
}
