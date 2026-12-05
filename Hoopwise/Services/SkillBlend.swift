import Foundation

// THE BLENDED SKILL (5 Dec 2026, Luther, after the audit found that the card's
// skill graph was drawn from his ratings alone: "Drill shooting counts as
// shooting evidence … weighted by number of attempts against game shots and my
// rating. It's tangible proof, so it should count").
//
// One model for all eight skills. Pure: it reads the class, the evaluations
// and the sessions, and returns each athlete's value per skill.
//
//   blended = (1 − w) × the coach's rating + w × what the data points at
//
// · WHAT THE DATA POINTS AT: every signal is read as a DISTANCE from the
//   class's average in class spreads (−2…+2, positive = better), within ONE
//   test at a time — free throws are never averaged with threes. A spread of
//   evidence is worth a spread of the coach's own ratings in that class (held
//   to 1…2 rating points), counted from the class's average rating.
// · w = sample ÷ (sample + 100), never above a half: the coach's rating
//   always holds at least half. The sample, in shot-equivalents:
//     a drill shot 1 · a game shot 2 ("games are what we train for") ·
//     a game 6 · a timed or counted drill result 10 ·
//     a Guide check counts half a counted drill's · a Guide rating 5.
// · FLOORS — under them a source says nothing: 5 games; 20 of sample from
//   drills (20 shots, or two timed results); 10 from the Guide; and a signal
//   is compared only when four class-mates have it.
// · RECENT: the games of the last eight weeks, or the latest ten when that
//   is more; drill and Guide results of the last eight weeks, else the latest
//   three.
// · PEERS are the CLASS, for every source.
// · An unrated skill has no value: the data moves a rating, it does not
//   stand in for one.
//
// Which evidence speaks for which skill:
//   Shooting      drill shots and game shots per test; baskets a minute
//   Finishing     drills · Guide · baskets a minute, a third each (a source
//                 under its floor gives its share to the others)
//   Passing       assists a minute; passing drills; the Guide's passing check
//   Playmaking    the share of their scoring plays that are assists
//   Defense       steals, blocks and rebounds a minute, each its own signal;
//                 the Guide's team-defence and rebounding ratings
//   Ball handling, Footwork   their drills and Guide checks
//   Game IQ       the Guide's team-offence rating; its drills
// (Turnovers join Ball handling and Passing with the steal attribution.)

enum SkillBlend {

    // MARK: Rules

    static let windowDays = 56
    static let recentGames = 10
    static let recentResults = 3
    static let minimumGames = 5
    static let minimumDrillSample = 20.0
    static let minimumGuideSample = 10.0
    /// Assists + own baskets before the share of them says anything.
    static let minimumInvolvements = 5.0
    /// Shots in ONE test before that test is compared.
    static let minimumTestShots = 10.0
    static let minimumPeers = 4
    static let prior = 100.0
    static let ceiling = 0.5
    static let pointsPerSpread: ClosedRange<Double> = 1...2
    static let gameSample = 6.0
    static let gameShotSample = 2.0
    static let resultSample = 10.0
    static let guideCheckScale = 0.5
    static let guideRatingSample = 5.0
    static let finishingShares: [Source: Double] = [.drills: 0.33, .guide: 0.33, .games: 0.34]

    enum Source: String, CaseIterable, Hashable { case drills, guide, games }

    enum Unit: String, Hashable { case shots, games, results, ratings }

    enum Measure: Hashable {
        /// A built-in tracked shooting test (drill + setup).
        case shootingTest(key: String)
        /// A tracked drill under one definition (the coach's own, or a Guide check).
        case trackedTest(drill: UUID, key: String)
        case gameShots
        /// Baskets a minute.
        case scoring
        case assists, assistShare, steals, blocks, rebounds
        /// The Guide's three words on the rungs that speak for a skill.
        case guideRating(DrillAttribute)
    }

    struct Signal: Equatable {
        let source: Source
        let measure: Measure
        /// The number itself: a share, a rate a minute, a time.
        let value: Double
        let classAverage: Double
        /// Class spreads from the class's average; positive is better.
        let distance: Double
        /// How much there is of it, in its own unit.
        let count: Double
        let unit: Unit
        /// What it weighs for this skill, in shot-equivalents.
        let sample: Double
        /// False when its source is under the floor for this skill: shown as
        /// "too few", not counted.
        var counted = true
        /// What it was measured with, for the words: a tracked shooting
        /// test's setup, a tracked drill's definition.
        var setup: ShootingSetup? = nil
        var definition: TrackDefinition? = nil
    }

    struct Skill: Equatable {
        let rating: Int?
        let signals: [Signal]
        /// The rating the data points at (1…10); nil without counted evidence.
        let evidence: Double?
        /// How much of the value the data is (0…0.5).
        let weight: Double
        let sample: Double
        /// The blended value (1…10); nil when the skill is not rated.
        let value: Double?
    }

    struct ClassBlend: Equatable {
        var athletes: [UUID: [DrillAttribute: Skill]] = [:]
        /// The class's average of the blended values (two athletes or more).
        var average: [DrillAttribute: Double] = [:]
        /// What was found for each athlete before any floor: the recent games
        /// read, and the numbers worked out from games, drills and the Guide.
        /// For saying why nothing moved — never part of a value.
        var gamesFound: [UUID: Int] = [:]
        var readingsFound: [UUID: Int] = [:]

        func skill(_ id: UUID, _ axis: DrillAttribute) -> Skill? { athletes[id]?[axis] }
        func value(_ id: UUID, _ axis: DrillAttribute) -> Double? { athletes[id]?[axis]?.value }
        /// An athlete's blended values, the skills that have one.
        func values(_ id: UUID) -> [DrillAttribute: Double] {
            (athletes[id] ?? [:]).compactMapValues(\.value)
        }
        /// The widest any athlete stands from the class's average.
        var widest: Double {
            var out = 0.0
            for (_, skills) in athletes {
                for (axis, skill) in skills {
                    if let v = skill.value, let mean = average[axis] { out = max(out, abs(v - mean)) }
                }
            }
            return out
        }
    }

    // MARK: Gathering

    /// One athlete's number before it is compared with the class.
    private struct Reading {
        let source: Source
        let measure: Measure
        let value: Double
        let count: Double
        let unit: Unit
        let sample: Double
        var lowerIsBetter = false
        /// The skills it speaks for, and how much of its sample each gets.
        let axes: [DrillAttribute: Double]
        var setup: ShootingSetup? = nil
        var definition: TrackDefinition? = nil
    }

    private struct GameLine {
        let date: Date
        var minutes = 0.0, baskets = 0.0
        var assists = 0, steals = 0, blocks = 0, rebounds = 0
        var made = 0, attempts = 0
    }

    private struct TestResult {
        let date: Date
        /// Made-of tests.
        var made = 0.0, attempts = 0.0
        /// Every other measure.
        var value = 0.0
    }

    private struct Test {
        let source: Source
        let measure: Measure
        let madeOf: Bool
        let lowerIsBetter: Bool
        let axes: [DrillAttribute: Double]
        var setup: ShootingSetup? = nil
        var definition: TrackDefinition? = nil
        var results: [UUID: [TestResult]] = [:]
    }

    private struct GuideWord {
        let date: Date
        let stage: Double
        let value: Double
    }

    /// The skill a Guide rung's three words speak for.
    static func axis(forGuideArea area: String) -> DrillAttribute? {
        switch area {
        case "teamDefence", "rebounding": .defense
        case "teamOffence": .gameIQ
        default: nil
        }
    }

    static func make(members: [UUID], evaluations: [UUID: SkillsEvaluation], sessions: [SessionEvent],
                     now: Date = Date(), calendar: Calendar = .current) -> ClassBlend {
        let ids = Set(members)
        guard !ids.isEmpty else { return ClassBlend() }
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? now
        let guideChecks = Set(GuideCheck.allCases.map(\.drillId))

        var games: [UUID: [GameLine]] = [:]
        var tests: [String: Test] = [:]
        var words: [UUID: [DrillAttribute: [GuideWord]]] = [:]

        for session in sessions where session.startTime <= now && !SessionLifecycle.didNotHappen(session) {
            for game in session.games where GameStatsReport.played(game) {
                let timed = game.timedSeconds > 0
                for (player, _) in game.participants where ids.contains(player) {
                    var line = GameLine(date: session.startTime)
                    line.minutes = timed ? Double(game.secondsOnCourt?[player] ?? 0) / 60
                                         : Double(max(1, game.durationMinutes))
                    if let stats = game.stats(for: player) {
                        line.baskets = Double(stats.points) / Double(max(1, game.basketValue))
                        line.assists = stats.assists
                        line.steals = stats.steals
                        line.blocks = stats.blocks
                        line.rebounds = stats.rebounds
                    }
                    if let shots = game.shooting(for: player) { line.made = shots.made; line.attempts = shots.attempts }
                    games[player, default: []].append(line)
                }
            }

            for run in session.curriculum.shooting {
                let key = "shoot|" + run.setup.key
                let finishing = run.setup.drill == .layups || run.setup.drill == .mikan
                var test = tests[key] ?? Test(source: .drills, measure: .shootingTest(key: run.setup.key),
                                              madeOf: run.setup.mode.isShare, lowerIsBetter: false,
                                              axes: [finishing ? .finishing : .shooting: 1], setup: run.setup)
                for id in ids {
                    guard let result = run.result(for: id) else { continue }
                    var r = TestResult(date: session.startTime)
                    if test.madeOf {
                        guard result.attempted > 0 else { continue }
                        r.made = Double(result.made); r.attempts = Double(result.attempted)
                    } else {
                        r.value = result.value
                    }
                    test.results[id, default: []].append(r)
                }
                tests[key] = test
            }

            for run in session.curriculum.tracked {
                let definition = run.definition
                var axes: [DrillAttribute: Double] = [:]
                for axis in definition.attributes { axes[axis] = definition.weight(for: axis) }
                guard !axes.isEmpty else { continue }
                let key = "track|\(run.drillId)|\(definition.key)"
                var test = tests[key] ?? Test(source: guideChecks.contains(run.drillId) ? .guide : .drills,
                                              measure: .trackedTest(drill: run.drillId, key: definition.key),
                                              madeOf: definition.measure == .madeOf,
                                              lowerIsBetter: definition.lowerIsBetter, axes: axes,
                                              definition: definition)
                for id in ids {
                    var r = TestResult(date: session.startTime)
                    if test.madeOf {
                        let got = run.rounds.flatMap { $0.values(for: id) }.compactMap { $0 }
                        guard !got.isEmpty else { continue }
                        r.made = got.reduce(0, +)
                        r.attempts = Double(got.count * max(1, definition.amount))
                    } else {
                        guard let value = run.result(for: id) else { continue }
                        r.value = value
                    }
                    test.results[id, default: []].append(r)
                }
                tests[key] = test
            }

            for rating in session.curriculum.guideRatings where ids.contains(rating.athleteId) {
                guard let rung = GuideRung(rating.rung), let axis = axis(forGuideArea: rung.area) else { continue }
                words[rating.athleteId, default: [:]][axis, default: []].append(
                    GuideWord(date: session.startTime, stage: Double(rung.stage), value: Double(rating.value.rawValue) / 2))
            }
        }

        // MARK: Each athlete's numbers

        var readings: [UUID: [Reading]] = [:]
        var gamesFound: [UUID: Int] = [:]

        for (id, all) in games {
            let ordered = all.sorted { $0.date > $1.date }
            let inWindow = ordered.filter { $0.date >= start }
            let used = inWindow.count >= recentGames ? inWindow : Array(ordered.prefix(recentGames))
            let count = Double(used.count)
            gamesFound[id] = used.count
            let minutes = used.reduce(0) { $0 + $1.minutes }
            let baskets = used.reduce(0) { $0 + $1.baskets }
            let assists = Double(used.reduce(0) { $0 + $1.assists })
            if used.count >= minimumGames, minutes >= 1 {
                func rate(_ measure: Measure, _ total: Double, _ axes: [DrillAttribute: Double]) {
                    readings[id, default: []].append(Reading(source: .games, measure: measure, value: total / minutes,
                                                             count: count, unit: .games, sample: count * gameSample, axes: axes))
                }
                rate(.scoring, baskets, [.shooting: 1, .finishing: 1])
                rate(.assists, assists, [.passing: 1])
                rate(.steals, Double(used.reduce(0) { $0 + $1.steals }), [.defense: 1])
                rate(.blocks, Double(used.reduce(0) { $0 + $1.blocks }), [.defense: 1])
                rate(.rebounds, Double(used.reduce(0) { $0 + $1.rebounds }), [.defense: 1])
                if assists + baskets >= minimumInvolvements {
                    readings[id, default: []].append(Reading(source: .games, measure: .assistShare,
                                                             value: assists / (assists + baskets), count: count, unit: .games,
                                                             sample: count * gameSample, axes: [.playmaking: 1]))
                }
            }
            let attempts = Double(used.reduce(0) { $0 + $1.attempts })
            if attempts >= minimumTestShots {
                let made = Double(used.reduce(0) { $0 + $1.made })
                readings[id, default: []].append(Reading(source: .games, measure: .gameShots, value: made / attempts,
                                                         count: attempts, unit: .shots, sample: attempts * gameShotSample,
                                                         axes: [.shooting: 1]))
            }
        }

        for test in tests.values {
            let scale = test.source == .guide ? guideCheckScale : 1
            for (id, all) in test.results {
                let ordered = all.sorted { $0.date > $1.date }
                let inWindow = ordered.filter { $0.date >= start }
                let used = inWindow.isEmpty ? Array(ordered.prefix(recentResults)) : inWindow
                guard !used.isEmpty else { continue }
                if test.madeOf {
                    let attempts = used.reduce(0) { $0 + $1.attempts }
                    guard attempts >= minimumTestShots else { continue }
                    readings[id, default: []].append(Reading(source: test.source, measure: test.measure,
                                                             value: used.reduce(0) { $0 + $1.made } / attempts,
                                                             count: attempts, unit: .shots, sample: attempts * scale,
                                                             axes: test.axes, setup: test.setup, definition: test.definition))
                } else {
                    let latest = Array(used.prefix(recentResults))
                    readings[id, default: []].append(Reading(source: test.source, measure: test.measure,
                                                             value: latest.reduce(0) { $0 + $1.value } / Double(latest.count),
                                                             count: Double(used.count), unit: .results,
                                                             sample: Double(used.count) * resultSample * scale,
                                                             lowerIsBetter: test.lowerIsBetter, axes: test.axes,
                                                             setup: test.setup, definition: test.definition))
                }
            }
        }

        for (id, byAxis) in words {
            for (axis, all) in byAxis {
                let ordered = all.sorted { $0.date > $1.date }
                let inWindow = ordered.filter { $0.date >= start }
                let used = inWindow.isEmpty ? Array(ordered.prefix(recentResults)) : inWindow
                let stages = used.reduce(0) { $0 + $1.stage }
                guard stages > 0 else { continue }
                // Scaled by the rung's stage: "most of the time" on a higher
                // rung counts for more than on a lower one.
                readings[id, default: []].append(Reading(source: .guide, measure: .guideRating(axis),
                                                         value: used.reduce(0) { $0 + $1.stage * $1.value } / stages,
                                                         count: Double(used.count), unit: .ratings,
                                                         sample: Double(used.count) * guideRatingSample, axes: [axis: 1]))
            }
        }

        // MARK: Against the class

        var byMeasure: [Measure: [Double]] = [:]
        for list in readings.values { for r in list { byMeasure[r.measure, default: []].append(r.value) } }
        var scale: [Measure: (mean: Double, spread: Double)] = [:]
        for (measure, values) in byMeasure where values.count >= minimumPeers {
            let mean = values.reduce(0, +) / Double(values.count)
            let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
            scale[measure] = (mean, max(variance.squareRoot(), 0.15 * abs(mean), 1e-9))
        }

        // The class's ratings per skill: where the evidence is counted from,
        // and what one spread of it is worth.
        var ratingScale: [DrillAttribute: (mean: Double, spread: Double)] = [:]
        for axis in DrillAttribute.allCases {
            let ratings = members.compactMap { evaluations[$0]?.rating(axis) }.map(Double.init)
            guard ratings.count >= 2 else { continue }
            let mean = ratings.reduce(0, +) / Double(ratings.count)
            let variance = ratings.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(ratings.count)
            ratingScale[axis] = (mean, min(pointsPerSpread.upperBound, max(pointsPerSpread.lowerBound, variance.squareRoot())))
        }

        var out = ClassBlend()
        out.gamesFound = gamesFound
        out.readingsFound = readings.mapValues(\.count)
        for id in members {
            var skills: [DrillAttribute: Skill] = [:]
            for axis in DrillAttribute.allCases {
                let rating = evaluations[id]?.rating(axis)
                var signals: [Signal] = []
                for r in readings[id] ?? [] {
                    guard let share = r.axes[axis], share > 0, let s = scale[r.measure] else { continue }
                    let apart = min(2, max(-2, (r.value - s.mean) / s.spread))
                    signals.append(Signal(source: r.source, measure: r.measure, value: r.value, classAverage: s.mean,
                                          distance: r.lowerIsBetter ? -apart : apart, count: r.count, unit: r.unit,
                                          sample: r.sample * share, setup: r.setup, definition: r.definition))
                }
                // The same games counted once: the signals read from them
                // share the games' sample.
                let fromGames = signals.filter { $0.unit == .games }.count
                if fromGames > 1 {
                    signals = signals.map { s in
                        guard s.unit == .games else { return s }
                        return Signal(source: s.source, measure: s.measure, value: s.value, classAverage: s.classAverage,
                                      distance: s.distance, count: s.count, unit: s.unit, sample: s.sample / Double(fromGames),
                                      setup: s.setup, definition: s.definition)
                    }
                }
                var sources: [Source: (distance: Double, sample: Double)] = [:]
                for source in Source.allCases {
                    let mine = signals.filter { $0.source == source }
                    let total = mine.reduce(0) { $0 + $1.sample }
                    let floor: Double
                    switch source {
                    case .drills: floor = minimumDrillSample
                    case .guide: floor = minimumGuideSample
                    case .games: floor = 0          // games carry their own floors
                    }
                    guard total > 0, total >= floor else {
                        signals = signals.map { s in
                            guard s.source == source else { return s }
                            var quiet = s; quiet.counted = false; return quiet
                        }
                        continue
                    }
                    sources[source] = (mine.reduce(0) { $0 + $1.distance * $1.sample } / total, total)
                }
                signals.sort { $0.sample != $1.sample ? $0.sample > $1.sample : "\($0.measure)" < "\($1.measure)" }

                var distance: Double?
                let sample = sources.values.reduce(0) { $0 + $1.sample }
                if !sources.isEmpty {
                    if axis == .finishing {
                        let shares = sources.reduce(0) { $0 + (finishingShares[$1.key] ?? 0) }
                        distance = sources.reduce(0) { $0 + (finishingShares[$1.key] ?? 0) * $1.value.distance } / shares
                    } else {
                        distance = sources.values.reduce(0) { $0 + $1.distance * $1.sample } / sample
                    }
                }
                let weight = distance == nil ? 0 : min(ceiling, sample / (sample + prior))
                var evidence: Double?
                if let distance {
                    let anchor = ratingScale[axis] ?? (mean: Double(rating ?? 5), spread: 1.5)
                    evidence = min(10, max(1, anchor.mean + distance * anchor.spread))
                }
                var value: Double?
                if let rating {
                    value = evidence.map { (1 - weight) * Double(rating) + weight * $0 } ?? Double(rating)
                }
                if rating != nil || !signals.isEmpty {
                    skills[axis] = Skill(rating: rating, signals: signals, evidence: evidence, weight: weight,
                                         sample: sample, value: value)
                }
            }
            if !skills.isEmpty { out.athletes[id] = skills }
        }

        for axis in DrillAttribute.allCases {
            let values = members.compactMap { out.athletes[$0]?[axis]?.value }
            if values.count >= 2 { out.average[axis] = values.reduce(0, +) / Double(values.count) }
        }
        return out
    }

    // MARK: In words

    /// "FT · 20 shots: 43% of 60 · class 38%" — the number, how much of it
    /// there is, and the class's. `drillName` names a tracked drill.
    static func text(_ signal: Signal, chinese zh: Bool, drillName: (UUID) -> String? = { _ in nil }) -> String {
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        func rate(_ v: Double) -> String { String(format: "%.2f", v) }
        let n = Int(signal.count.rounded())
        let games = zh ? "\(n) 场" : "\(n) game\(n == 1 ? "" : "s")"
        func perMinute(_ en: String, _ cn: String) -> String {
            zh ? "每分钟 \(rate(signal.value)) \(cn) · \(games) · 全班 \(rate(signal.classAverage))"
               : "\(rate(signal.value)) \(en) a minute · \(games) · class \(rate(signal.classAverage))"
        }
        func share(_ name: String) -> String {
            zh ? "\(name)：\(pct(signal.value))（共 \(n) 次）· 全班 \(pct(signal.classAverage))"
               : "\(name): \(pct(signal.value)) of \(n) · class \(pct(signal.classAverage))"
        }
        switch signal.measure {
        case .shootingTest:
            let name = signal.setup.map { "\($0.drill.short(chinese: zh)) · \($0.summary(chinese: zh))" } ?? (zh ? "投篮测试" : "Shooting test")
            if signal.unit == .shots { return share(name) }
            let value = signal.setup.map { ShootingResult.text(signal.value, mode: $0.mode, chinese: zh) } ?? rate(signal.value)
            let average = signal.setup.map { ShootingResult.text(signal.classAverage, mode: $0.mode, chinese: zh) } ?? rate(signal.classAverage)
            return zh ? "\(name)：\(value) · \(n) 次 · 全班 \(average)" : "\(name): \(value) · \(n) result\(n == 1 ? "" : "s") · class \(average)"
        case .trackedTest(let drill, _):
            let name = drillName(drill) ?? (zh ? "记录训练" : "Tracked drill")
            if signal.unit == .shots { return share(name) }
            let value = signal.definition?.text(signal.value, chinese: zh) ?? rate(signal.value)
            let average = signal.definition?.text(signal.classAverage, chinese: zh) ?? rate(signal.classAverage)
            return zh ? "\(name)：\(value) · \(n) 次 · 全班 \(average)" : "\(name): \(value) · \(n) result\(n == 1 ? "" : "s") · class \(average)"
        case .gameShots: return share(zh ? "比赛投篮" : "Game shots")
        case .scoring: return perMinute("baskets", "球")
        case .assists: return perMinute("assists", "助攻")
        case .steals: return perMinute("steals", "抢断")
        case .blocks: return perMinute("blocks", "盖帽")
        case .rebounds: return perMinute("rebounds", "篮板")
        case .assistShare:
            return zh ? "参与得分中 \(pct(signal.value)) 是助攻 · \(games) · 全班 \(pct(signal.classAverage))"
                      : "\(pct(signal.value)) of their scoring plays are assists · \(games) · class \(pct(signal.classAverage))"
        case .guideRating:
            return zh ? "训练指南评价：\(pct(signal.value)) · \(n) 次 · 全班 \(pct(signal.classAverage))"
                      : "Guide rating: \(pct(signal.value)) · \(n) rating\(n == 1 ? "" : "s") · class \(pct(signal.classAverage))"
        }
    }
}
