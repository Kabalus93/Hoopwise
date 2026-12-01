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
// Where a line comes from:
// · GAMES, against program-mates (three games or more each, four such
//   players or more): top of the group in baskets, rebounds, assists, steals
//   or blocks a game. Top = 1st with four or five players, top two with six
//   to eight, top three from nine — and never on a tie that would put more
//   players "in the top" than that.
// · GAMES, on their own: scored in three games out of four (five games or
//   more); half their shots made (twelve shots or more, in games that count
//   misses); more assists than baskets (four assists or more).
// · THE COACH'S RATINGS: a skill a point or more above the group's average
//   (the bulge on the card's octagon); else their own highest-rated skill
//   (one or two skills clear of the rest, never a six-way tie);
//   and the skill that rose most since the first evaluation (two points or
//   more).
// · Player of the session twice or more; nine classes in ten attended
//   (eight marked classes or more).
// One line a FAMILY (scoring, rebounding, passing, defense, skill, growth,
// award, attendance), strongest first.

enum AthleteStrengths {
    static let minimumGames = 3
    static let minimumPeers = 4
    static let steadyGames = 5
    static let steadyShare = 0.75
    static let efficientShots = 12
    static let efficientShare = 0.5
    static let passFirstAssists = 4
    static let standoutMargin = 1.0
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
        /// "2.2 rebounds a game · 2nd in the group"
        let detail: String
        /// Which line leads (higher first).
        let weight: Double
    }

    /// How many of a group count as its top.
    static func topSlots(of count: Int) -> Int {
        guard count >= minimumPeers else { return 0 }
        return count >= 9 ? 3 : count >= 6 ? 2 : 1
    }

    private struct Tally {
        var games = 0, points = 0, rebounds = 0, assists = 0, steals = 0, blocks = 0, scoredIn = 0
        var baskets = 0.0
    }

    /// - Parameters:
    ///   - mates: the athlete's program-mates (a group program's enrolment);
    ///     empty for a private client — then nothing is ranked.
    ///   - groupAverage: the group's average RATING (1…10) per skill.
    ///   - attended / marked: classes present at, of classes where their
    ///     attendance was taken.
    static func make(studentId: UUID, mates: [UUID], skills: SkillsEvaluation?,
                     groupAverage: [DrillAttribute: Double], sessions: [SessionEvent],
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
        let peers = tallies.filter { $0.value.games >= minimumGames }
        let slots = mates.isEmpty ? 0 : topSlots(of: peers.count)

        /// The athlete's place on a per-game number, when it is in the top.
        func place(_ value: (Tally) -> Double) -> Int? {
            guard slots > 0, mine.games >= minimumGames else { return nil }
            let own = value(mine) / Double(mine.games)
            guard own > 0 else { return nil }
            let others = peers.values.map { value($0) / Double($0.games) }
            // A tie counts everyone level with them: six players level at
            // the top are not six "firsts".
            guard others.filter({ $0 >= own - 0.0001 }).count <= slots else { return nil }
            return others.filter { $0 > own + 0.0001 }.count + 1
        }
        func perGame(_ total: Int) -> String { String(format: "%.1f", Double(total) / Double(max(1, mine.games))) }
        func ranked(_ rank: Int) -> String {
            if zh { return rank == 1 ? "全组第一" : "全组第 \(rank)" }
            return rank == 1 ? "top of the group" : "\(rank == 2 ? "2nd" : "3rd") in the group"
        }
        func rankWeight(_ rank: Int) -> Double { 100 - 10 * Double(rank - 1) }

        // SCORING: top of the group, else efficient, else steady.
        if let rank = place({ $0.baskets }) {
            found.append(Strength(family: .scoring, axis: .shooting, title: zh ? "得分手" : "Scorer",
                                  detail: zh ? "场均 \(perGame(mine.points)) 分 · \(ranked(rank))"
                                             : "\(perGame(mine.points)) points a game · \(ranked(rank))",
                                  weight: rankWeight(rank)))
        } else if let line = GameStatsReport.shooting(sessions: sessions).first(where: { $0.playerId == studentId }),
                  line.attempts >= efficientShots, line.share >= efficientShare {
            let percent = Int((line.share * 100).rounded())
            found.append(Strength(family: .scoring, axis: .shooting, title: zh ? "高效得分" : "Efficient scorer",
                                  detail: zh ? "命中率 \(percent)%（\(line.attempts) 投 \(line.made) 中）"
                                             : "Makes \(percent)% of shots (\(line.made) of \(line.attempts))",
                                  weight: 78))
        } else if mine.games >= steadyGames, Double(mine.scoredIn) / Double(mine.games) >= steadyShare {
            found.append(Strength(family: .scoring, axis: .shooting, title: zh ? "得分稳定" : "Consistent scorer",
                                  detail: zh ? "\(mine.games) 场比赛 \(mine.scoredIn) 场得分"
                                             : "Scored in \(mine.scoredIn) of \(mine.games) games",
                                  weight: 70))
        }

        // REBOUNDING.
        if let rank = place({ Double($0.rebounds) }) {
            found.append(Strength(family: .rebounding, axis: nil, title: zh ? "篮板好手" : "Strong rebounder",
                                  detail: zh ? "场均 \(perGame(mine.rebounds)) 篮板 · \(ranked(rank))"
                                             : "\(perGame(mine.rebounds)) rebounds a game · \(ranked(rank))",
                                  weight: rankWeight(rank)))
        }

        // PASSING: top of the group in assists, else more assists than baskets.
        if let rank = place({ Double($0.assists) }) {
            found.append(Strength(family: .passing, axis: .passing, title: zh ? "传球视野好" : "Court vision",
                                  detail: zh ? "场均 \(perGame(mine.assists)) 助攻 · \(ranked(rank))"
                                             : "\(perGame(mine.assists)) assists a game · \(ranked(rank))",
                                  weight: rankWeight(rank)))
        } else if mine.games >= minimumGames, mine.assists >= passFirstAssists, Double(mine.assists) > mine.baskets {
            let baskets = Int(mine.baskets.rounded())
            found.append(Strength(family: .passing, axis: .passing, title: zh ? "乐于传球" : "Looks for the pass",
                                  detail: zh ? "\(mine.assists) 次助攻，\(baskets) 个进球"
                                             : "\(mine.assists) assists to \(baskets) \(baskets == 1 ? "basket" : "baskets")",
                                  weight: 72))
        }

        // DEFENSE: steals, blocks, or both.
        let stealRank = place { Double($0.steals) }, blockRank = place { Double($0.blocks) }
        if let s = stealRank, let b = blockRank {
            let rank = min(s, b)
            found.append(Strength(family: .defense, axis: .defense, title: zh ? "防守悍将" : "Defensive presence",
                                  detail: zh ? "场均 \(perGame(mine.steals)) 抢断、\(perGame(mine.blocks)) 盖帽 · \(ranked(rank))"
                                             : "\(perGame(mine.steals)) steals, \(perGame(mine.blocks)) blocks a game · \(ranked(rank))",
                                  weight: rankWeight(rank) + 2))
        } else if let rank = blockRank {
            found.append(Strength(family: .defense, axis: .defense, title: zh ? "护框能手" : "Rim protector",
                                  detail: zh ? "场均 \(perGame(mine.blocks)) 盖帽 · \(ranked(rank))"
                                             : "\(perGame(mine.blocks)) blocks a game · \(ranked(rank))",
                                  weight: rankWeight(rank)))
        } else if let rank = stealRank {
            found.append(Strength(family: .defense, axis: .defense, title: zh ? "抢断好手" : "Quick hands",
                                  detail: zh ? "场均 \(perGame(mine.steals)) 抢断 · \(ranked(rank))"
                                             : "\(perGame(mine.steals)) steals a game · \(ranked(rank))",
                                  weight: rankWeight(rank)))
        }

        // THE COACH'S RATINGS: what stands out against the group — the bulge
        // on the octagon — else their own best skill.
        if let skills {
            let rated = DrillAttribute.allCases.compactMap { axis in skills.rating(axis).map { (axis, $0) } }
            let margins = rated.compactMap { axis, rating -> (DrillAttribute, Double)? in
                guard let average = groupAverage[axis] else { return nil }
                return (axis, Double(rating) - average)
            }
            if let best = margins.max(by: { $0.1 < $1.1 }), best.1 >= standoutMargin {
                let far = best.1 >= 2 * standoutMargin
                let name = best.0.title(chinese: zh)
                found.append(Strength(family: .skill, axis: best.0, title: zh ? "\(name)突出" : "\(name) stands out",
                                      detail: zh ? (far ? "明显高于本组平均" : "高于本组平均")
                                                 : (far ? "Well above the group's average" : "Above the group's average"),
                                      weight: far ? 85 : 75))
            } else if rated.count >= SkillsEvaluation.minimumRated, let average = skills.ratedAverage,
                      let top = rated.map(\.1).max(), Double(top) > average + 0.0001,
                      // One skill or two at the top: six level skills are
                      // not a "best skill".
                      rated.filter({ $0.1 == top }).count <= 2 {
                let names = rated.filter { $0.1 == top }.map { $0.0.title(chinese: zh) }
                found.append(Strength(family: .skill, axis: rated.first { $0.1 == top }?.0,
                                      title: zh ? "最强项：\(names.joined(separator: "、"))"
                                                : "Best \(names.count == 1 ? "skill" : "skills"): \(names.joined(separator: ", "))",
                                      detail: zh ? "教练评分最高的技能" : "Highest in the coach's evaluation",
                                      weight: 55))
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
                                          detail: zh ? "自 \(month)以来提高 \(most.1) 分" : "Up \(most.1) points since \(month)",
                                          weight: 68))
                }
            }
        }

        if awardCount >= awards {
            found.append(Strength(family: .award, axis: nil, title: zh ? "本节最佳球员 ×\(awardCount)" : "Player of the session ×\(awardCount)",
                                  detail: zh ? "被教练评选 \(awardCount) 次" : "Picked by the coach \(awardCount) times",
                                  weight: 60))
        }

        if marked >= attendanceClasses, Double(attended) / Double(marked) >= attendanceShare {
            found.append(Strength(family: .attendance, axis: nil,
                                  title: zh ? (attended == marked ? "全勤" : "出勤稳定") : (attended == marked ? "Never misses" : "Always there"),
                                  detail: zh ? "到课 \(attended)/\(marked)" : "At \(attended) of \(marked) classes",
                                  weight: 40))
        }

        // Strongest first; the order of `found` breaks a tie the same way
        // every time.
        return found.enumerated().sorted { a, b in
            a.element.weight != b.element.weight ? a.element.weight > b.element.weight : a.offset < b.offset
        }.map(\.element)
    }
}
