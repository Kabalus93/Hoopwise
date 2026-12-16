import Foundation

// THE BACK OF THE CARD AS A FEEL-GOOD PLACE (15 Dec 2026, Luther: "I want the
// back of the card to be a feel good place. I realize that kids compare to
// each other and I am unsure of how that would impact long term … the option
// to have the current state at the back of the card or showing the kid's
// improvements and something particular about them that stood out").
//
// Two backs, one switch (`CardBackStyle`, one per organization, changed per
// print or share):
// · PROGRESS (the default) — the child against their OWN past only: this
//   month's highlight, the skills then and now, two lines of progress.
// · CLASS COMPARISON — the back as it was: the athlete against the class
//   average, strengths as "top N%".
//
// Pure. The rules of the Progress back:
// · NOTHING IS COMPARED WITH ANYONE ELSE: no percentile, no class average, no
//   level name. Ranked strengths ("top 15%") are left out.
// · NOTHING THAT WENT DOWN IS PRINTED. A skill rated lower than at the first
//   evaluation draws at today's value on both lines (the shape never
//   shrinks); a drill result or a game number that fell is simply not said.
// · Every line is a fact that crossed a floor; a child with nothing to say
//   yet gets the sessions they came to.

/// What the back of a player card shows.
enum CardBackStyle: String, CaseIterable, Identifiable, Equatable {
    case progress, comparison
    var id: String { rawValue }

    /// The organization's choice ("" = Progress).
    static var current: CardBackStyle {
        CardBackStyle(rawValue: OrganizationStore.homeIdentity.cardBack) ?? .progress
    }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .progress: zh ? "个人进步" : "Progress"
        case .comparison: zh ? "与本班比较" : "Class comparison"
        }
    }

    func summary(chinese zh: Bool) -> String {
        switch self {
        case .progress:
            zh ? "只和孩子自己的过去比：本月亮点、技能的过去与现在、两条进步。没有排名，没有班级平均，退步的不写。"
               : "Only against their own past: this month's highlight, skills then and now, two lines of progress. No ranking, no class average, nothing that went down."
        case .comparison:
            zh ? "孩子与本班平均的技能图，亮点以“本组前 N%”表示。"
               : "Their skills against the class average, strengths as \"top N% of the group\"."
        }
    }
}

struct AthleteProgress: Equatable {
    enum Kind: String {
        case careerHigh, first, guide, tracked, skill, gameTrend, award, attendance, strength, sessions
    }

    /// One thing worth saying.
    struct Item: Equatable, Identifiable {
        let id: String
        let kind: Kind
        /// "New best: 12 points"
        let title: String
        /// "In one game · best before was 8"
        let detail: String
        /// Set large beside the line ("12", "+2", "×2"), with what it counts.
        let figure: String?
        let figureLabel: String?
        /// The whole line in a few words (beside a coach's word).
        let short: String
        /// Higher leads.
        let weight: Double
        /// Happened in the card's month (a highlight must).
        let thisMonth: Bool
    }

    /// Strongest first.
    let items: [Item]
    /// The skills at the first evaluation and now, DRAWN (0…1, zoomed so a
    /// point can be seen). Empty until there are two evaluations with four
    /// skills rated in both.
    let start: [DrillAttribute: Double]
    let now: [DrillAttribute: Double]
    /// When the first evaluation was.
    let since: Date?

    var hasGrowthShape: Bool { !now.isEmpty }

    /// The month's highlight: the coach's pick when it is still there, else
    /// the strongest thing that happened this month.
    func highlight(picked: String? = nil) -> Item? {
        if let picked, let item = items.first(where: { $0.id == picked }) { return item }
        return items.first { $0.thisMonth } ?? items.first
    }

    /// The lines under the octagon: the strongest after the highlight, two
    /// kinds apart where there is a choice.
    func lines(after highlight: Item?, count: Int = 2) -> [Item] {
        let rest = items.filter { $0.id != highlight?.id && $0.kind != .sessions }
        var out: [Item] = []
        for item in rest where out.count < count && !out.contains(where: { $0.kind == item.kind }) && item.kind != highlight?.kind {
            out.append(item)
        }
        for item in rest where out.count < count && !out.contains(item) { out.append(item) }
        return out
    }

    // MARK: Floors

    static let earlierGames = 3
    static let monthGames = 2
    static let trendRise = 1.25
    static let trendStep = 0.5
    static let shareStep = 0.1
    static let relativeStep = 0.1
    static let everySession = 4
    static let minimumShared = SkillsEvaluation.minimumRated

    // MARK: Build

    static func make(studentId: UUID, skills: SkillsEvaluation?, sessions all: [SessionEvent],
                     month: ClosedRange<Date>, now: Date, drills: [DrillItem],
                     strengths: [AthleteStrengths.Strength], attendedThisMonth: Int, markedThisMonth: Int,
                     chinese zh: Bool, calendar: Calendar = .current) -> AthleteProgress {
        let sessions = all.filter { !SessionLifecycle.didNotHappen($0) && $0.startTime <= now }
        var items: [Item] = []
        let monthName = { (date: Date) -> String in
            let f = DateFormatter()
            f.calendar = calendar
            f.locale = Locale(identifier: zh ? "zh_CN" : "en_US")
            f.dateFormat = zh ? "M月" : "MMMM"
            return f.string(from: date)
        }
        func one(_ v: Double) -> String { String(format: "%.1f", v) }

        // GAMES: a personal best this month, a first, a number on the rise.
        let games = GameStatsReport.playerGames(studentId, in: sessions)
        let before = games.filter { $0.date < month.lowerBound }
        let during = games.filter { month.contains($0.date) }
        typealias Stat = (key: String, en: String, zh: String, floor: Int, value: (SessionPlayerStats) -> Int)
        let stats: [Stat] = [
            ("points", "points", "分", 4, { $0.points }),
            ("rebounds", "rebounds", "篮板", 3, { $0.rebounds }),
            ("assists", "assists", "助攻", 2, { $0.assists }),
            ("steals", "steals", "抢断", 2, { $0.steals }),
            ("blocks", "blocks", "盖帽", 2, { $0.blocks }),
        ]
        if before.count >= earlierGames, !during.isEmpty {
            let highs = stats.compactMap { stat -> (Stat, Int, Int, Double)? in
                let old = before.map { stat.value($0.line) }.max() ?? 0
                let new = during.map { stat.value($0.line) }.max() ?? 0
                guard new > old, new >= stat.floor else { return nil }
                return (stat, new, old, Double(new) / Double(max(1, old)))
            }
            if let (stat, new, old, _) = highs.max(by: { $0.3 < $1.3 }) {
                items.append(Item(
                    id: "high.\(stat.key)", kind: .careerHigh,
                    title: zh ? "个人新高：\(new) \(stat.zh)" : "New best: \(new) \(stat.en)",
                    detail: zh ? "单场 · 之前最好 \(old)" : "In one game · best before was \(old)",
                    figure: "\(new)", figureLabel: zh ? "单场\(stat.zh)" : "\(stat.en.uppercased()) IN A GAME",
                    short: zh ? "单场 \(new) \(stat.zh)，个人新高" : "New best: \(new) \(stat.en) in a game",
                    weight: 92, thisMonth: true))
            }
        }
        if !during.isEmpty {
            let scoredBefore = before.contains { $0.line.points > 0 }
            let scoredNow = during.contains { $0.line.points > 0 }
            let assistedBefore = before.contains { $0.line.assists > 0 }
            let assistedNow = during.contains { $0.line.assists > 0 }
            if !scoredBefore && scoredNow {
                let points = during.reduce(0) { $0 + $1.line.points }
                items.append(Item(id: "first.points", kind: .first,
                                  title: zh ? "第一次比赛得分" : "First points in a game",
                                  detail: zh ? "本月共得 \(points) 分" : "\(points) \(points == 1 ? "point" : "points") this month",
                                  figure: "\(points)", figureLabel: zh ? "分" : "POINTS",
                                  short: zh ? "第一次比赛得分" : "Scored their first points in a game",
                                  weight: 90, thisMonth: true))
            } else if !before.isEmpty && !assistedBefore && assistedNow {
                let assists = during.reduce(0) { $0 + $1.line.assists }
                items.append(Item(id: "first.assist", kind: .first,
                                  title: zh ? "第一次助攻" : "First assist",
                                  detail: zh ? "本月共 \(assists) 次助攻" : "\(assists) \(assists == 1 ? "assist" : "assists") this month",
                                  figure: "\(assists)", figureLabel: zh ? "助攻" : "ASSISTS",
                                  short: zh ? "第一次助攻" : "Made their first assist", weight: 80, thisMonth: true))
            } else if before.isEmpty {
                items.append(Item(id: "first.games", kind: .first,
                                  title: zh ? "第一次参加比赛" : "First games",
                                  detail: zh ? "本月打了 \(during.count) 场" : "Played \(during.count) \(during.count == 1 ? "game" : "games") this month",
                                  figure: "\(during.count)", figureLabel: zh ? "比赛" : "GAMES",
                                  short: zh ? "本月第一次参加比赛" : "Played their first games", weight: 64, thisMonth: true))
            }
        }
        if before.count >= earlierGames, during.count >= monthGames {
            let trends = stats.prefix(3).compactMap { stat -> (Stat, Double, Double)? in
                let old = Double(before.reduce(0) { $0 + stat.value($1.line) }) / Double(before.count)
                let new = Double(during.reduce(0) { $0 + stat.value($1.line) }) / Double(during.count)
                guard new - old >= trendStep, new >= old * trendRise else { return nil }
                return (stat, old, new)
            }
            if let (stat, old, new) = trends.max(by: { $0.2 / max(0.1, $0.1) < $1.2 / max(0.1, $1.1) }) {
                let name = zh ? stat.zh : stat.en.prefix(1).uppercased() + stat.en.dropFirst()
                items.append(Item(id: "trend.\(stat.key)", kind: .gameTrend,
                                  title: zh ? "\(name)增加" : "More \(stat.en)",
                                  detail: zh ? "场均 \(one(old)) → \(one(new))" : "\(one(old)) → \(one(new)) a game",
                                  figure: one(new), figureLabel: zh ? "场均 · 原 \(one(old))" : "A GAME · WAS \(one(old))",
                                  short: zh ? "场均\(name) \(one(old)) → \(one(new))" : "\(name) \(one(old)) → \(one(new)) a game",
                                  weight: 74, thisMonth: true))
            }
        }

        // THE GUIDE: a skill now done "most of the time", or starting to.
        let guide = GuideRatings.latest(of: studentId, sessions: sessions)
        var guideItems: [Item] = []
        for (rung, entries) in guide {
            // `entries` newest first.
            guard let latest = entries.first, month.contains(latest.date) else { continue }
            let earlier = entries.filter { $0.date < month.lowerBound }
            let bestBefore = earlier.map(\.value.rawValue).max()
            let title = (Guide.shared.area(rung.area)?.title(chinese: zh) ?? rung.area) + " \(rung.stage)"
            if latest.value == .mostOfTheTime, bestBefore != GuideRatingValue.mostOfTheTime.rawValue {
                guideItems.append(Item(id: "guide.\(rung.id)", kind: .guide, title: title,
                                       detail: zh ? "现在大多数时候都能做到" : "Does it most of the time now",
                                       figure: "✓", figureLabel: zh ? "大多数时候" : "MOST OF THE TIME",
                                       short: zh ? "\(title)：大多数时候做到" : "\(title): most of the time now",
                                       weight: 86 + Double(rung.stage) * 0.1, thisMonth: true))
            } else if latest.value == .sometimes, bestBefore == GuideRatingValue.notYet.rawValue {
                guideItems.append(Item(id: "guide.\(rung.id)", kind: .guide, title: title,
                                       detail: zh ? "开始做到了" : "Starting to do it",
                                       figure: nil, figureLabel: nil,
                                       short: zh ? "\(title)：开始做到" : "\(title): starting to do it",
                                       weight: 68 + Double(rung.stage) * 0.1, thisMonth: true))
            }
        }
        items += guideItems.sorted { $0.weight > $1.weight }.prefix(2)

        // TRACKED DRILLS: first result → latest, where it went up.
        var tracked: [(item: Item, rise: Double)] = []
        for series in ShootingHistory.series(for: studentId, sessions: sessions) {
            guard series.points.count >= 2, let first = series.points.first, let last = series.points.last else { continue }
            let share = series.setup.mode.isShare
            let rise = share ? last.value - first.value : (last.value - first.value) / max(0.0001, first.value)
            guard rise >= (share ? shareStep : relativeStep) else { continue }
            let text = { (v: Double) in ShootingResult.text(v, mode: series.setup.mode, chinese: zh) }
            let name = series.setup.drill.title(chinese: zh)
            let recent = month.contains(last.date)
            tracked.append((Item(id: "shoot.\(series.setup.key)", kind: .tracked, title: name,
                                 detail: zh ? "第一次 \(text(first.value)) → 最近 \(text(last.value))"
                                            : "First \(text(first.value)) → now \(text(last.value))",
                                 figure: text(last.value), figureLabel: zh ? "原 \(text(first.value))" : "WAS \(text(first.value))",
                                 short: zh ? "\(name) \(text(first.value)) → \(text(last.value))"
                                           : "\(name) \(text(first.value)) → \(text(last.value))",
                                 weight: recent ? 82 : 66, thisMonth: recent), rise))
        }
        var seen = Set<String>()
        for session in sessions {
            for run in session.curriculum.tracked where run.result(for: studentId) != nil {
                let key = run.drillId.uuidString + "|" + run.definition.key
                guard seen.insert(key).inserted else { continue }
                let points = CustomTrackHistory.series(studentId, drillId: run.drillId, key: run.definition.key, sessions: sessions)
                guard points.count >= 2, let first = points.first, let last = points.last else { continue }
                let def = run.definition
                let change = def.lowerIsBetter ? first.value - last.value : last.value - first.value
                let rise = change / max(0.0001, abs(first.value))
                guard change > 0, rise >= relativeStep else { continue }
                let name = drills.first { $0.id == run.drillId }?.localizedName ?? (zh ? "追踪训练" : "Tracked drill")
                let a = def.text(first.value, chinese: zh), b = def.text(last.value, chinese: zh)
                let recent = month.contains(last.date)
                tracked.append((Item(id: "track.\(key)", kind: .tracked, title: name,
                                     detail: zh ? "第一次 \(a) → 最近 \(b)" : "First \(a) → now \(b)",
                                     figure: b, figureLabel: zh ? "原 \(a)" : "WAS \(a)",
                                     short: "\(name) \(a) → \(b)", weight: recent ? 80 : 64, thisMonth: recent), rise))
            }
        }
        items += tracked.sorted { $0.rise > $1.rise }.prefix(2).map(\.item)

        // THE COACH'S RATINGS: what rose since the first evaluation, and the
        // shape then and now.
        var start: [DrillAttribute: Double] = [:]
        var current: [DrillAttribute: Double] = [:]
        var since: Date?
        if let skills, let baseline = skills.baseline {
            let rises = DrillAttribute.allCases.compactMap { axis -> (DrillAttribute, Int, Int, Int)? in
                guard let then = baseline.axes[axis.rawValue], let now = skills.rating(axis), now > then else { return nil }
                return (axis, now - then, then, now)
            }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : DrillAttribute.allCases.firstIndex(of: $0.0)! < DrillAttribute.allCases.firstIndex(of: $1.0)! }
            let from = monthName(baseline.date)
            let lastChange = skills.history.last?.date ?? baseline.date
            for (index, rise) in rises.prefix(2).enumerated() {
                let (axis, by, then, now) = rise
                let name = axis.title(chinese: zh)
                items.append(Item(id: "skill.\(axis.rawValue)", kind: .skill, title: name,
                                  detail: zh ? "自 \(from)起 \(then) → \(now)" : "\(then) → \(now) since \(from)",
                                  figure: "+\(by)", figureLabel: zh ? "自 \(from)" : "SINCE \(from.uppercased())",
                                  short: zh ? "\(name)自 \(from)提高 \(by) 分" : "\(name) up \(by) since \(from)",
                                  weight: (index == 0 ? 76 : 62) + Double(by) * 2,
                                  thisMonth: month.contains(lastChange)))
            }
            let shared = DrillAttribute.allCases.filter { baseline.axes[$0.rawValue] != nil && skills.rating($0) != nil }
            if shared.count >= minimumShared {
                // Never a shrinking shape: a skill rated lower now draws at
                // today's value on both lines.
                let pairs = shared.map { axis -> (DrillAttribute, Double, Double) in
                    let now = Double(skills.rating(axis)!)
                    return (axis, min(Double(baseline.axes[axis.rawValue]!), now), now)
                }
                let lo = max(0, (pairs.map(\.1).min() ?? 0) - 1.5)
                let hi = min(10, max(lo + 3, (pairs.map(\.2).max() ?? 10) + 0.5))
                func drawn(_ v: Double) -> Double { 0.12 + 0.88 * (v - lo) / (hi - lo) }
                for (axis, then, now) in pairs {
                    start[axis] = drawn(then)
                    current[axis] = drawn(now)
                }
                since = baseline.date
            }
        }

        // THIS MONTH, AWARDS AND COMING.
        let awards = sessions.filter { month.contains($0.startTime) && $0.manOfTheMatchId == studentId }.count
        if awards >= 1 {
            items.append(Item(id: "award", kind: .award, title: zh ? "本节最佳球员" : "Player of the session",
                              detail: zh ? "本月由教练评选" : "Picked by the coach this month",
                              figure: "×\(awards)", figureLabel: zh ? "次" : "TIMES",
                              short: zh ? "本月被评为最佳球员 \(awards) 次" : "Player of the session ×\(awards) this month",
                              weight: awards >= 2 ? 84 : 78, thisMonth: true))
        }
        if markedThisMonth >= everySession, attendedThisMonth == markedThisMonth {
            items.append(Item(id: "attendance", kind: .attendance, title: zh ? "本月全勤" : "Every session this month",
                              detail: zh ? "每节课都到" : "Never missed one",
                              figure: "\(attendedThisMonth)", figureLabel: zh ? "节课" : "SESSIONS",
                              short: zh ? "本月全勤（\(attendedThisMonth) 节）" : "At all \(attendedThisMonth) sessions this month",
                              weight: 60, thisMonth: true))
        }

        // What they are good at, said about THEM alone (no "top N%"; growth,
        // awards and attendance are said above).
        for strength in strengths where !strength.ranked && ![.growth, .award, .attendance].contains(strength.family) {
            items.append(Item(id: "strength.\(strength.family.rawValue)", kind: .strength, title: strength.title,
                              detail: strength.detail, figure: strength.figure, figureLabel: strength.figureLabel,
                              short: strength.short, weight: 50 + strength.weight / 100, thisMonth: false))
        }

        // Nothing yet: the sessions they came to.
        if attendedThisMonth > 0, !items.contains(where: { $0.thisMonth }) {
            items.append(Item(id: "sessions", kind: .sessions,
                              title: zh ? "本月来了 \(attendedThisMonth) 节课" : "\(attendedThisMonth) \(attendedThisMonth == 1 ? "session" : "sessions") this month",
                              detail: zh ? "每一节都在进步" : "Every session counts",
                              figure: "\(attendedThisMonth)", figureLabel: zh ? "节课" : "SESSIONS",
                              short: zh ? "本月来了 \(attendedThisMonth) 节课" : "Came to \(attendedThisMonth) sessions this month",
                              weight: 10, thisMonth: true))
        }

        let ordered = items.enumerated().sorted { a, b in
            a.element.weight != b.element.weight ? a.element.weight > b.element.weight : a.offset < b.offset
        }.map(\.element)
        return AthleteProgress(items: ordered, start: start, now: current, since: since)
    }
}
