import Foundation

// WHAT THE ATHLETE IS GOOD AT, IN WORDS (1 Dec 2026, Luther, on the printed
// card's empty lower half: "can it automatically say something about the
// student's actual strength? like if they are a good rebounder or have great
// court vision and look to assist, or is a consistent scorer, or a high
// efficiency scorer … backed by the data we have … that can be seen from
// numbers and on the oct").
//
// Pure. Every line is a fact that crossed a threshold — nothing is said about
// an athlete the numbers do not show, and nothing negative is ever said (the
// card goes to the child and the parents). An athlete with no line gets none.
//
// AGAINST THE GROUP IT IS A PERCENTILE (same day, Luther: "when comparing to
// the group, use stuff like in the top whatever percentile of x category").
// "Top 15%" = the share of the group level with or ahead of the athlete,
// rounded UP to the next 5 (never flattering: 1st of 9 is 11 % → "top 15%").
// A line needs the TOP QUARTER, so a tie that fills more than a quarter of
// the group is nobody's strength.
//
// Where a line comes from:
// · GAMES, against program-mates (three games or more each, four such
//   players or more): top quarter in baskets, rebounds, assists, steals or
//   blocks a game.
// · GAMES, on their own: scored in three games out of four (five games or
//   more); half their shots made (twelve shots or more, in games that count
//   misses); more assists than baskets (four assists or more).
// · THE COACH'S RATINGS: a skill where they are in the group's top quarter
//   (four rated athletes or more; the bulge on the card's octagon); else
//   their own highest-rated skill (one or two skills clear of the rest,
//   never a six-way tie); and the skill that rose most since the first
//   evaluation (two points or more).
// · Player of the session twice or more; nine classes in ten attended
//   (eight marked classes or more).
// One line a FAMILY (scoring, rebounding, passing, defense, skill, growth,
// award, attendance), strongest first.

enum AthleteStrengths {
    static let minimumGames = 3
    static let minimumPeers = 4
    /// The share of the group a strength must be inside.
    static let topShare = 0.25
    static let steadyGames = 5
    static let steadyShare = 0.75
    static let efficientShots = 12
    static let efficientShare = 0.5
    static let passFirstAssists = 4
    static let improvedPoints = 2
    static let awards = 2
    static let attendanceClasses = 8
    static let attendanceShare = 0.9

    enum Family: String {
        case scoring, rebounding, passing, defense, skill, growth, award, attendance

        /// Where the line comes from: the games' numbers (the card's front),
        /// the coach's ratings (the octagon), or neither.
        var source: Source {
            switch self {
            case .scoring, .rebounding, .passing, .defense: .games
            case .skill, .growth: .ratings
            case .award, .attendance: .other
            }
        }
    }
    enum Source { case games, ratings, other }

    /// The lines a card shows: the strongest, then — when the athlete has
    /// one — the strongest from the OTHER side of the card, so a line from
    /// the games sits with a line from the octagon ("seen from numbers and on
    /// the oct"); otherwise simply the next strongest.
    static func lead(_ all: [Strength], count: Int = 2) -> [Strength] {
        guard count >= 2, all.count > count, let first = all.first, first.family.source != .other else {
            return Array(all.prefix(count))
        }
        let rest = Array(all.dropFirst())
        guard let partner = rest.first(where: { $0.family.source != .other && $0.family.source != first.family.source }) else {
            return Array(all.prefix(count))
        }
        return [first, partner] + rest.filter { $0 != partner }.prefix(count - 2)
    }

    struct Strength: Equatable, Identifiable {
        var id: String { family.rawValue }
        let family: Family
        /// The octagon skill the line is about, when it is about one.
        let axis: DrillAttribute?
        /// "Strong rebounder"
        let title: String
        /// "2.2 rebounds a game"
        let detail: String
        /// The number set large beside the line — "TOP 15%", "58%", "+3" —
        /// and what it counts ("GROUP · REBOUNDS"). Nil when the line has none.
        let figure: String?
        let figureLabel: String?
        /// The whole line in a few words, for the card that also carries the
        /// coach's own line: "Top 15% of the group in rebounds".
        let short: String
        /// Which line leads (higher first).
        let weight: Double
        /// Stands on the athlete's place in the group ("top 15%"): the
        /// Progress back never shows it (15 Dec 2026).
        var ranked = false
    }

    /// "Top N%": `level` athletes of `count` are level with or ahead of them
    /// (themselves included), rounded up to the next 5. Nil outside the top
    /// quarter or in a group too small to speak of one.
    static func topPercent(level: Int, of count: Int) -> Int? {
        guard count >= minimumPeers, level >= 1, Double(level) / Double(count) <= topShare + 0.0001 else { return nil }
        let exact = Double(level) / Double(count) * 100
        return max(5, Int((exact / 5).rounded(.up)) * 5)
    }

    /// A skill in running words ("top 10% of the group in ball handling").
    static func skillWord(_ axis: DrillAttribute) -> (en: String, zh: String) {
        let en: String
        switch axis {
        case .ballHandling: en = "ball handling"
        case .passing: en = "passing"
        case .shooting: en = "shooting"
        case .finishing: en = "finishing"
        case .playmaking: en = "playmaking"
        case .gameIQ: en = "game IQ"
        case .defense: en = "defense"
        case .footwork: en = "footwork"
        }
        return (en, axis.short(chinese: true))
    }

    private struct Tally {
        var games = 0, points = 0, rebounds = 0, assists = 0, steals = 0, blocks = 0, scoredIn = 0
        var baskets = 0.0
    }

    /// - Parameters:
    ///   - mates: the athlete's program-mates (a group program's enrolment);
    ///     empty for a private client — then nothing is compared.
    ///   - groupRatings: every rated program-mate's rating (1…10) per skill,
    ///     the athlete's own included.
    ///   - blended / groupBlended: the athlete's BLENDED skills and every
    ///     class-mate's per skill (Services/SkillBlend.swift), the athlete's
    ///     own included. When given, "stands out" and "best skill" read them
    ///     instead of the ratings alone — the label and the graph agree
    ///     (5 Dec 2026, Luther).
    ///   - attended / marked: classes present at, of classes where their
    ///     attendance was taken.
    static func make(studentId: UUID, mates: [UUID], skills: SkillsEvaluation?,
                     groupRatings: [DrillAttribute: [Int]],
                     blended: [DrillAttribute: Double] = [:], groupBlended: [DrillAttribute: [Double]] = [:],
                     sessions: [SessionEvent],
                     attended: Int, marked: Int, chinese zh: Bool,
                     calendar: Calendar = .current) -> [Strength] {
        var group = Set(mates)
        group.insert(studentId)
        var tallies: [UUID: Tally] = [:]
        var awardCount = 0
        for session in sessions where !SessionLifecycle.didNotHappen(session) {
            if session.manOfTheMatchId == studentId { awardCount += 1 }
            for game in session.games where GameStatsReport.played(game) {
                for (player, _) in game.participants where group.contains(player) {
                    var t = tallies[player] ?? Tally()
                    t.games += 1
                    if let line = game.stats(for: player) {
                        t.points += line.points
                        t.baskets += Double(line.points) / Double(max(1, game.basketValue))
                        t.rebounds += line.rebounds
                        t.assists += line.assists
                        t.steals += line.steals
                        t.blocks += line.blocks
                        if line.points > 0 { t.scoredIn += 1 }
                    }
                    tallies[player] = t
                }
            }
        }

        var found: [Strength] = []
        let mine = tallies[studentId] ?? Tally()
        let peers = mates.isEmpty ? [:] : tallies.filter { $0.value.games >= minimumGames }

        /// Their top-percent on a per-game number, when inside the top quarter.
        func top(_ value: (Tally) -> Double) -> Int? {
            guard mine.games >= minimumGames else { return nil }
            let own = value(mine) / Double(mine.games)
            guard own > 0 else { return nil }
            let level = peers.values.filter { value($0) / Double($0.games) >= own - 0.0001 }.count
            return topPercent(level: level, of: peers.count)
        }
        func perGame(_ total: Int) -> String { String(format: "%.1f", Double(total) / Double(max(1, mine.games))) }
        func figure(_ percent: Int) -> String { zh ? "前\(percent)%" : "TOP \(percent)%" }
        func label(_ category: String) -> String { zh ? "本组 · \(category)" : "GROUP · \(category.uppercased())" }
        func short(_ percent: Int, _ category: String) -> String {
            zh ? "本组\(category)前 \(percent)%" : "Top \(percent)% of the group in \(category)"
        }
        /// A line that stands on the athlete's place in the group.
        func ranked(_ family: Family, axis: DrillAttribute?, title: String, detail: String, percent: Int,
                    category: (en: String, zh: String), bonus: Double = 0) -> Strength {
            Strength(family: family, axis: axis, title: title, detail: detail, figure: figure(percent),
                     figureLabel: label(zh ? category.zh : category.en),
                     short: short(percent, zh ? category.zh : category.en), weight: 100 - Double(percent) + bonus,
                     ranked: true)
        }

        // SCORING: top of the group, else efficient, else steady.
        if let percent = top({ $0.baskets }) {
            found.append(ranked(.scoring, axis: .shooting, title: zh ? "得分手" : "Scorer",
                                detail: zh ? "场均 \(perGame(mine.points)) 分" : "\(perGame(mine.points)) points a game",
                                percent: percent, category: ("scoring", "得分")))
        } else if let line = GameStatsReport.shooting(sessions: sessions).first(where: { $0.playerId == studentId }),
                  line.attempts >= efficientShots, line.share >= efficientShare {
            let percent = Int((line.share * 100).rounded())
            found.append(Strength(family: .scoring, axis: .shooting, title: zh ? "高效得分" : "Efficient scorer",
                                  detail: zh ? "\(line.attempts) 投 \(line.made) 中" : "\(line.made) of \(line.attempts) shots made",
                                  figure: "\(percent)%", figureLabel: zh ? "命中率" : "OF SHOTS MADE",
                                  short: zh ? "命中率 \(percent)%" : "Makes \(percent)% of shots", weight: 78))
        } else if mine.games >= steadyGames, Double(mine.scoredIn) / Double(mine.games) >= steadyShare {
            found.append(Strength(family: .scoring, axis: .shooting, title: zh ? "得分稳定" : "Consistent scorer",
                                  detail: zh ? "几乎每场比赛都有得分" : "Scores in nearly every game",
                                  figure: "\(mine.scoredIn)/\(mine.games)", figureLabel: zh ? "得分场次" : "GAMES WITH POINTS",
                                  short: zh ? "\(mine.games) 场比赛 \(mine.scoredIn) 场得分" : "Scored in \(mine.scoredIn) of \(mine.games) games",
                                  weight: 70))
        }

        // REBOUNDING.
        if let percent = top({ Double($0.rebounds) }) {
            found.append(ranked(.rebounding, axis: nil, title: zh ? "篮板好手" : "Strong rebounder",
                                detail: zh ? "场均 \(perGame(mine.rebounds)) 篮板" : "\(perGame(mine.rebounds)) rebounds a game",
                                percent: percent, category: ("rebounds", "篮板")))
        }

        // PASSING: top of the group in assists, else more assists than baskets.
        if let percent = top({ Double($0.assists) }) {
            found.append(ranked(.passing, axis: .passing, title: zh ? "传球视野好" : "Court vision",
                                detail: zh ? "场均 \(perGame(mine.assists)) 助攻" : "\(perGame(mine.assists)) assists a game",
                                percent: percent, category: ("assists", "助攻")))
        } else if mine.games >= minimumGames, mine.assists >= passFirstAssists, Double(mine.assists) > mine.baskets {
            let baskets = Int(mine.baskets.rounded())
            found.append(Strength(family: .passing, axis: .passing, title: zh ? "乐于传球" : "Looks for the pass",
                                  detail: zh ? "助攻比自己的进球还多（\(baskets) 个进球）"
                                             : "More assists than baskets (\(baskets) \(baskets == 1 ? "basket" : "baskets"))",
                                  figure: "\(mine.assists)", figureLabel: zh ? "助攻" : "ASSISTS",
                                  short: zh ? "\(mine.assists) 次助攻，\(baskets) 个进球"
                                            : "\(mine.assists) assists to \(baskets) \(baskets == 1 ? "basket" : "baskets")",
                                  weight: 72))
        }

        // DEFENSE: steals, blocks, or both.
        let steals = top { Double($0.steals) }, blocks = top { Double($0.blocks) }
        if let s = steals, let b = blocks {
            found.append(ranked(.defense, axis: .defense, title: zh ? "防守悍将" : "Defensive presence",
                                detail: zh ? "场均 \(perGame(mine.steals)) 抢断、\(perGame(mine.blocks)) 盖帽"
                                           : "\(perGame(mine.steals)) steals, \(perGame(mine.blocks)) blocks a game",
                                percent: max(s, b), category: ("steals and blocks", "抢断和盖帽"), bonus: 2))
        } else if let percent = blocks {
            found.append(ranked(.defense, axis: .defense, title: zh ? "护框能手" : "Rim protector",
                                detail: zh ? "场均 \(perGame(mine.blocks)) 盖帽" : "\(perGame(mine.blocks)) blocks a game",
                                percent: percent, category: ("blocks", "盖帽")))
        } else if let percent = steals {
            found.append(ranked(.defense, axis: .defense, title: zh ? "抢断好手" : "Quick hands",
                                detail: zh ? "场均 \(perGame(mine.steals)) 抢断" : "\(perGame(mine.steals)) steals a game",
                                percent: percent, category: ("steals", "抢断")))
        }

        // THE COACH'S RATINGS: the skill where they stand highest in the
        // group — the bulge on the octagon — else their own best skill.
        if let skills {
            // The blended skills where there are some (what the graph draws),
            // else the ratings as they are.
            let usesBlend = !blended.isEmpty
            let rated: [(DrillAttribute, Double)] = DrillAttribute.allCases.compactMap { axis in
                usesBlend ? blended[axis].map { (axis, $0) } : skills.rating(axis).map { (axis, Double($0)) }
            }
            // Said as "evaluation and results" only where results moved a skill.
            let dataMoved = usesBlend && DrillAttribute.allCases.contains { axis in
                guard let value = blended[axis], let rating = skills.rating(axis) else { return false }
                return abs(value - Double(rating)) >= 0.05
            }
            let source = (zh: dataMoved ? "评估与数据" : "教练评分", en: dataMoved ? "Evaluation and results" : "The coach's evaluation")
            // Their top-percent on each skill, and how far above the average.
            let places = rated.compactMap { axis, value -> (axis: DrillAttribute, percent: Int, margin: Double)? in
                let all = usesBlend ? (groupBlended[axis] ?? []) : (groupRatings[axis] ?? []).map(Double.init)
                guard !mates.isEmpty, !all.isEmpty,
                      let percent = topPercent(level: all.filter({ $0 >= value - 0.0001 }).count, of: all.count) else { return nil }
                return (axis, percent, value - all.reduce(0, +) / Double(all.count))
            }
            let best = places.min { a, b in
                if a.percent != b.percent { return a.percent < b.percent }
                return a.margin > b.margin
            }
            if let best {
                let word = skillWord(best.axis)
                found.append(ranked(.skill, axis: best.axis,
                                    title: zh ? "\(word.zh)突出" : "\(word.en.prefix(1).uppercased() + word.en.dropFirst()) stands out",
                                    detail: zh ? source.zh : source.en,
                                    percent: best.percent, category: word, bonus: -8))
            } else if rated.count >= SkillsEvaluation.minimumRated,
                      let top = rated.map(\.1).max(),
                      top > rated.reduce(0, { $0 + $1.1 }) / Double(rated.count) + (usesBlend ? 0.25 : 0.0001),
                      // One skill or two at the top: six level skills are
                      // not a "best skill".
                      rated.filter({ $0.1 >= top - (usesBlend ? 0.25 : 0) }).count <= 2 {
                let names = rated.filter { $0.1 >= top - (usesBlend ? 0.25 : 0) }.map { $0.0.title(chinese: zh) }
                let title = zh ? "最强项：\(names.joined(separator: "、"))"
                               : "Best \(names.count == 1 ? "skill" : "skills"): \(names.joined(separator: ", "))"
                found.append(Strength(family: .skill, axis: rated.first { $0.1 == top }?.0, title: title,
                                      detail: dataMoved ? (zh ? "评估与数据中最高的技能" : "Highest across evaluation and results")
                                                        : (zh ? "教练评分最高的技能" : "Highest in the coach's evaluation"),
                                      figure: nil, figureLabel: nil,
                                      short: dataMoved ? (zh ? "评估与数据中最高" : "highest across evaluation and results")
                                                       : (zh ? "教练评分最高" : "highest in the coach's evaluation"), weight: 55))
            }

            // GROWTH since the first evaluation.
            if let baseline = skills.baseline {
                let rises = DrillAttribute.allCases.compactMap { axis in skills.change(axis).map { (axis, $0) } }
                if let most = rises.max(by: { $0.1 < $1.1 }), most.1 >= improvedPoints {
                    let since = DateFormatter()
                    since.calendar = calendar
                    since.locale = Locale(identifier: zh ? "zh_CN" : "en_US")
                    since.dateFormat = zh ? "M月" : "MMMM"
                    let month = since.string(from: baseline.date)
                    let name = most.0.title(chinese: zh)
                    found.append(Strength(family: .growth, axis: most.0, title: zh ? "进步最大：\(name)" : "Most improved: \(name)",
                                          detail: zh ? "自 \(month)第一次评估以来" : "Since the first evaluation in \(month)",
                                          figure: "+\(most.1)", figureLabel: zh ? "评分" : "RATING POINTS",
                                          short: zh ? "自 \(month)以来提高 \(most.1) 分" : "Up \(most.1) points since \(month)",
                                          weight: 68))
                }
            }
        }

        if awardCount >= awards {
            found.append(Strength(family: .award, axis: nil, title: zh ? "本节最佳球员" : "Player of the session",
                                  detail: zh ? "由教练评选" : "Picked by the coach",
                                  figure: "×\(awardCount)", figureLabel: zh ? "次" : "TIMES",
                                  short: zh ? "被教练评选 \(awardCount) 次" : "Picked by the coach \(awardCount) times",
                                  weight: 60))
        }

        if marked >= attendanceClasses, Double(attended) / Double(marked) >= attendanceShare {
            let every = attended == marked
            found.append(Strength(family: .attendance, axis: nil,
                                  title: zh ? (every ? "全勤" : "出勤稳定") : (every ? "Never misses" : "Always there"),
                                  detail: zh ? (every ? "每节课都到" : "几乎每节课都到") : (every ? "At every session" : "At nearly every session"),
                                  figure: "\(attended)/\(marked)", figureLabel: zh ? "到课" : "SESSIONS",
                                  short: zh ? "到课 \(attended)/\(marked)" : "At \(attended) of \(marked) sessions",
                                  weight: 40))
        }

        // Strongest first; the order of `found` breaks a tie the same way
        // every time.
        return found.enumerated().sorted { a, b in
            a.element.weight != b.element.weight ? a.element.weight > b.element.weight : a.offset < b.offset
        }.map(\.element)
    }
}
