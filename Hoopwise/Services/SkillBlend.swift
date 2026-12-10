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
// · w = sample ÷ (sample + 100), never above the PRESET's cap (a half under
//   Balanced: the coach's rating always holds at least half; a quarter under
//   Coach's eye; three quarters under Evidence-led — `Preset`, below). The
//   sample, in shot-equivalents (Balanced's):
//     a drill shot 1 · a game shot 2 ("games are what we train for") ·
//     a game 6 · a timed or counted drill result 10 ·
//     a Guide check counts half a counted drill's · a Guide rating 5.
//   Every game number carries the games' own sample — steals, blocks and
//   rebounds each their own (5 Dec 2026, Luther: "so a strong rebounder moves
//   Defense fully"): on Defense each of the three is a FACET that pulls the
//   rating by its own weight, the pulls ADD, and together they still never
//   take more than half. Everywhere else the signals of a skill are averaged
//   by sample, as before.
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
//   Shooting      drill shots and game shots per test; baskets
//   Finishing     drills · Guide · baskets, a third each (a source under its
//                 floor gives its share to the others)
//   Passing       assists; turnovers (half weight); passing drills; the
//                 Guide's passing check
//   Playmaking    the share of their scoring plays that are assists
//   Defense       steals, blocks and rebounds, each its own facet; fouls
//                 (half weight, fewer is better) a facet of their own; the
//                 Guide's team-defence and rebounding ratings
//   Ball handling turnovers (half weight); its drills and Guide check
//   Footwork      rebounds, offensive and defensive (a quarter); its drills
//                 and Guide check
//   Game IQ       assists against turnovers and stocks against fouls (half
//                 weight each); the Guide's team-offence rating; its drills
//
// GAME NUMBERS are read A MINUTE on court in a game the clock timed, and A
// GAME in a game it did not (5 Dec 2026, Luther: "use per-game numbers for
// those players instead of crediting the full game length to everyone") —
// two measures, each compared with the class on its own, then joined by how
// many games each stands on.
// TURNOVERS count only in games where one was recorded (older games never
// counted them — they are not "no turnovers"), fewer is better, and they
// speak for Ball handling and Passing at half weight each: "ball security".
// Where the game also counts its shots they are read PER PLAY (8 Dec 2026):
// turnovers ÷ (shots + assists + turnovers), so the player who has the ball
// most is not marked down for having it; a minute or a game where shots are
// not counted. Every game reading comes from Services/GameLedger.swift.
// FOULS (6 Dec 2026, Luther: "consider what fouls means to our trove of data
// and how it could be interpreted in our engine") are read the same way:
// only games where one was recorded, fewer is better, and they speak for
// DEFENSE — discipline — as a facet of their own at half weight. A facet
// pulls on its own, so a defender who steals a lot and fouls a lot is moved
// by both: the activity up, the reaching down. Half weight because fouls in
// youth games are few and noisy, and a hard-working defender fouls more.
// They are never read as effort, and nothing else reads them as skill.

enum SkillBlend {

    // MARK: Rating presets (5 Dec 2026, Luther, phase 4)
    //
    // "Three named profiles built from the same evidence model … no free
    // sliders": how far the data may move a rating, ONE choice for the whole
    // organization (it rides in the organization record and syncs). Nothing
    // blended is ever stored — every value is worked out from the ratings and
    // the evidence each time — so switching re-reads all history under the
    // new preset: trends stay comparable by construction.
    enum Preset: String, CaseIterable, Identifiable, Codable, Sendable {
        /// The data may hold a quarter of a skill at most.
        case coachsEye
        /// The model as it was built: the rating always holds at least half.
        case balanced
        /// The data may hold three quarters, and games weigh highest (a game
        /// and a game shot count double; games are half of Finishing).
        case evidenceLed

        var id: String { rawValue }

        var rules: Rules {
            switch self {
            case .coachsEye: Rules(ceiling: 0.25)
            case .balanced: Rules()
            case .evidenceLed: Rules(ceiling: 0.75, gameSample: 12, gameShotSample: 4,
                                     finishingShares: [.drills: 0.25, .guide: 0.25, .games: 0.5])
            }
        }

        func title(chinese zh: Bool) -> String {
            switch self {
            case .coachsEye: zh ? "教练视角" : "Coach's eye"
            case .balanced: zh ? "均衡" : "Balanced"
            case .evidenceLed: zh ? "数据优先" : "Evidence-led"
            }
        }

        /// One line: what the preset does, in numbers.
        func summary(chinese zh: Bool) -> String {
            switch self {
            case .coachsEye: zh ? "数据最多占一项技能的 25%。你的评分为主。" : "Data holds 25% of a skill at most. Your rating leads."
            case .balanced: zh ? "数据最多占 50%。你的评分至少占一半。" : "Data holds 50% at most. Your rating always holds at least half."
            case .evidenceLed: zh ? "数据最多占 75%，比赛的权重最高（一场比赛、一次比赛投篮都按两倍计）。"
                                  : "Data holds 75% at most, and games weigh highest (a game and a game shot count double)."
            }
        }

        /// The organization's choice (Balanced until one is made).
        static var current: Preset { Preset(rawValue: OrganizationStore.homeIdentity.ratingPreset) ?? .balanced }  // one for both organizations (11 Dec 2026)
    }

    // MARK: What the data IS, in words (5 Dec 2026, Luther, on the Rating
    // Preset page: "say explicitly what are the data that the app actually
    // uses"). The one place these are written — kept beside the rules they
    // describe, so a change to the model changes the words.

    /// A kind of data the model reads, and what it weighs under a preset.
    struct SourceNote: Identifiable, Equatable {
        let id: String
        let title: String
        let detail: String
    }

    /// Everything the model reads, source by source.
    static func sources(_ preset: Preset, chinese zh: Bool) -> [SourceNote] {
        let rules = preset.rules
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
        return [
            SourceNote(id: "games", title: zh ? "比赛数据" : "Game stats",
                       detail: zh
                        ? "现场记录的进球、助攻、抢断、盖帽、篮板、失误和犯规。计时的比赛按上场每分钟算，未计时的按每场算。失误和犯规只算记录过的比赛；记录了出手的比赛里，失误按回合算（失误 ÷ 出手 + 助攻 + 失误）。助攻对失误、抢断盖帽对犯规这两个比例算球商（各半额）。每场比赛按 \(n(rules.gameSample)) 次训练投篮计。"
                        : "Baskets, assists, steals, blocks, rebounds, turnovers and fouls scored on the live game screen. A minute on court in a game the clock timed, a game where it did not. Turnovers and fouls only from games where one was recorded; where the game also counts its shots, turnovers are read per play (turnovers ÷ shots + assists + turnovers). Assists against turnovers, and steals + blocks against fouls, are read as two ratios for Game IQ (half weight each). A game weighs \(n(rules.gameSample)) drill shots."),
            SourceNote(id: "gameShots", title: zh ? "比赛投篮" : "Game shots",
                       detail: zh
                        ? "命中数 ÷ 出手数，只来自设置为「命中 + 不中」的比赛。每次出手按 \(n(rules.gameShotSample)) 次训练投篮计。"
                        : "Made of attempted, only from games set to Makes + misses. A game shot weighs \(n(rules.gameShotSample)) drill shots."),
            SourceNote(id: "shooting", title: zh ? "投篮记录训练" : "Tracked shooting drills",
                       detail: zh
                        ? "罚球、五点投篮、投篮图、急停跳投等：命中数 ÷ 出手数，每种测试分开比较。上篮和 Mikan 算终结。每次出手计 1。"
                        : "Free throws, 5-spot, the shot chart, pull-ups and the rest: made of attempted, each test compared on its own. Lay-ups and Mikan count for Finishing. A shot weighs 1."),
            SourceNote(id: "tracked", title: zh ? "你自己的记录训练" : "Your own tracked drills",
                       detail: zh
                        ? "你建的可记录训练的成绩，计入训练上关联的技能（主要技能全额，次要技能一半）。命中类按出手数计，计时或计数的每次成绩计 \(n(resultSample))。"
                        : "Results of the tracked drills you created, for the skills linked on the drill (a main skill in full, a \"some\" skill at half). Made-of drills by their shots; a timed or counted result weighs \(n(resultSample))."),
            SourceNote(id: "guide", title: zh ? "训练指南" : "The Guide",
                       detail: zh
                        ? "阶段测试（运球、脚步、传球、投篮）按记录训练的一半计。你在比赛环节给的三档评定（还没有 / 有时 / 多数时候）：团队防守和篮板算防守，团队进攻算球商，每次评定计 \(n(guideRatingSample))。"
                        : "Phase checks (ball handling, footwork, passing, shooting) at half a tracked drill's weight. Your three-word ratings in the game block (not yet / sometimes / most of the time): team defence and rebounding count for Defense, team offence for Game IQ; a rating weighs \(n(guideRatingSample))."),
        ]
    }

    /// What speaks for one skill.
    static func feeds(_ axis: DrillAttribute, chinese zh: Bool) -> String {
        switch axis {
        case .ballHandling: zh ? "失误（半额，按回合算）· 运球类记录训练 · 指南的运球测试" : "Turnovers (half weight, per play) · its tracked drills · the Guide's ball-handling check"
        case .passing: zh ? "助攻 · 失误（半额，按回合算）· 传球类记录训练 · 指南的传球测试" : "Assists · turnovers (half weight, per play) · its tracked drills · the Guide's passing check"
        case .shooting: zh ? "训练投篮 · 比赛投篮 · 进球数" : "Drill shots · game shots · baskets"
        case .finishing: zh ? "上篮和 Mikan 训练 · 指南 · 进球数" : "Lay-up and Mikan drills · the Guide · baskets"
        case .playmaking: zh ? "参与得分中助攻所占的比例（助攻 ÷ 助攻加自己进球）" : "The share of their scoring plays that are assists (assists ÷ assists + own baskets)"
        case .gameIQ: zh ? "助攻 ÷（助攻 + 失误）· 抢断盖帽 ÷（抢断盖帽 + 犯规），各半额 · 指南的团队进攻评定 · 关联的记录训练" : "Assists ÷ (assists + turnovers) and stocks ÷ (stocks + fouls), half weight each · the Guide's team-offence ratings · its tracked drills"
        case .defense: zh ? "抢断、盖帽、篮板（各自计算）· 犯规（半额，越少越好）· 指南的团队防守和篮板评定" : "Steals, blocks and rebounds, each on its own · fouls (half weight, fewer is better) · the Guide's team-defence and rebounding ratings"
        case .footwork: zh ? "篮板，进攻和防守都算（四分之一）· 脚步和体能类记录训练 · 指南的脚步测试" : "Rebounds, offensive and defensive (a quarter) · its tracked drills · the Guide's footwork check"
        }
    }

    /// When data counts at all — the same under every preset.
    static func floors(chinese zh: Bool) -> [String] {
        zh ? ["只算最近 \(windowDays / 7) 周的数据；比赛若不足，取最近 \(recentGames) 场；训练成绩取最近 \(recentResults) 次。",
              "比赛数据需要至少 \(minimumGames) 场；同一种测试至少 \(Int(minimumTestShots)) 次出手，训练合计至少 \(Int(minimumDrillSample))。",
              "每个数字都和同一训练班的学员比较，至少要有 \(minimumPeers) 人有同一项数据。",
              "数据只会移动你给的评分：没有评分的技能不会有数值。"]
           : ["Only the last \(windowDays / 7) weeks count; with few games there, the latest \(recentGames) games; for drills, the latest \(recentResults) results.",
              "Game numbers need \(minimumGames) games; a test needs \(Int(minimumTestShots)) shots, and drills \(Int(minimumDrillSample)) in all.",
              "Every number is compared with the athletes of the same class, and needs \(minimumPeers) of them to have it.",
              "Data only moves a rating you gave: a skill you have not rated has no value."]
    }

    /// What the model does NOT read.
    static func notUsed(chinese zh: Bool) -> String {
        zh ? "不使用：出勤、胜负和比分、正负值、上场时间本身、本节最佳球员、训练计划的时间、身高体重。"
           : "Not used: attendance, wins and scores, plus-minus, court time itself, Player of the session, plan time, measurements."
    }

    /// What a preset sets. Everything else in the model is the same for all.
    struct Rules: Equatable, Sendable {
        /// The most of a skill the data may hold.
        var ceiling = 0.5
        /// What a game and a game shot weigh, in drill shots.
        var gameSample = 6.0
        var gameShotSample = 2.0
        var finishingShares: [Source: Double] = [.drills: 0.33, .guide: 0.33, .games: 0.34]
    }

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
    static let pointsPerSpread: ClosedRange<Double> = 1...2
    static let resultSample = 10.0
    static let guideCheckScale = 0.5
    static let guideRatingSample = 5.0

    enum Source: String, CaseIterable, Hashable, Sendable { case drills, guide, games }

    enum Unit: String, Hashable { case shots, games, results, ratings }

    enum Measure: Hashable {
        /// A built-in tracked shooting test (drill + setup).
        case shootingTest(key: String)
        /// A tracked drill under one definition (the coach's own, or a Guide check).
        case trackedTest(drill: UUID, key: String)
        case gameShots
        /// A game number: a minute on court (timed games) or a game (untimed).
        case game(GameStat, Basis)
        case assistShare
        /// DECISIONS: of their assists and turnovers, the share that are
        /// assists (games that counted turnovers).
        case decisionShare
        /// DEFENSIVE JUDGEMENT: of their steals, blocks and fouls, the share
        /// that are steals or blocks (games that counted fouls).
        case gambleShare
        /// The Guide's three words on the rungs that speak for a skill.
        case guideRating(DrillAttribute)

        /// The game number this is, whatever it is counted over.
        var gameStat: GameStat? {
            if case .game(let stat, _) = self { return stat }
            return nil
        }
    }

    /// Baskets are counted, not points (a three is one basket).
    enum GameStat: String, CaseIterable, Hashable { case scoring, assists, steals, blocks, rebounds, turnovers, fouls }
    /// `perPlay` is turnovers only: of the plays they ended or made (shots,
    /// assists, turnovers), the share that were turnovers.
    enum Basis: String, Hashable { case perMinute, perGame, perPlay }

    /// The game numbers that pull a skill each by their own weight.
    static let facets: [DrillAttribute: Set<GameStat>] = [.defense: [.steals, .blocks, .rebounds, .fouls]]
    /// How much of a turnover's sample each of its two skills gets.
    static let turnoverShare = 0.5
    /// How much of a foul count's sample Defense gets.
    static let foulShare = 0.5
    /// How much of a rebound count's sample Footwork & athleticism gets
    /// (9 Dec 2026, Luther: "mainly derived from the coach's eval and added to
    /// that in smaller quantity, def and off rebounds"): a nudge — timing,
    /// jumping and effort at both ends — beside Defense's full reading.
    static let reboundFootworkShare = 0.25
    /// How much of the games' sample each of Game IQ's two ratios gets.
    static let judgementShare = 0.5
    /// Assists + turnovers (or stocks + fouls) before their ratio says anything.
    static let minimumJudgements = 10.0
    /// Shots + assists + turnovers before a turnover rate says anything.
    static let minimumPlays = 10.0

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
        /// The first and last day of what it stands on.
        var first: Date? = nil
        var last: Date? = nil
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
    fileprivate struct Reading {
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
        var first: Date? = nil
        var last: Date? = nil

        /// The same reading, with the first and last day it stands on.
        func dated(_ dates: [Date]) -> Reading {
            var r = self
            r.first = dates.min(); r.last = dates.max()
            return r
        }
    }

    fileprivate struct TestResult {
        let date: Date
        /// Made-of tests.
        var made = 0.0, attempts = 0.0
        /// Every other measure.
        var value = 0.0
    }

    fileprivate struct Test {
        let source: Source
        let measure: Measure
        let madeOf: Bool
        let lowerIsBetter: Bool
        let axes: [DrillAttribute: Double]
        var setup: ShootingSetup? = nil
        var definition: TrackDefinition? = nil
        var results: [UUID: [TestResult]] = [:]
    }

    fileprivate struct GuideWord {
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

    /// EVERYTHING THE SESSIONS HOLD, for every athlete, read once: each
    /// one's games, their results under each test, the Guide's words. A class
    /// is then a selection of it — the levels of every class are worked out
    /// from one pass over the sessions.
    struct Evidence {
        fileprivate var games: [UUID: [GameLedger.Line]] = [:]
        fileprivate var tests: [String: Test] = [:]
        fileprivate var words: [UUID: [DrillAttribute: [GuideWord]]] = [:]
    }

    static func gather(sessions: [SessionEvent], now: Date = Date()) -> Evidence {
        let guideChecks = Set(GuideCheck.allCases.map(\.drillId))
        var out = Evidence()

        for session in sessions where session.startTime <= now && !SessionLifecycle.didNotHappen(session) {
            // Games: the ledger's lines — one reading of a game for every reader.
            for game in session.games where GameStatsReport.played(game) {
                for line in GameLedger.lines(of: game, in: session) {
                    out.games[line.playerId, default: []].append(line)
                }
            }

            for run in session.curriculum.shooting {
                let key = "shoot|" + run.setup.key
                let finishing = run.setup.drill == .layups || run.setup.drill == .mikan
                var test = out.tests[key] ?? Test(source: .drills, measure: .shootingTest(key: run.setup.key),
                                                  madeOf: run.setup.mode.isShare, lowerIsBetter: false,
                                                  axes: [finishing ? .finishing : .shooting: 1], setup: run.setup)
                for id in run.reporters {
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
                out.tests[key] = test
            }

            for run in session.curriculum.tracked {
                let definition = run.definition
                var axes: [DrillAttribute: Double] = [:]
                for axis in definition.attributes { axes[axis] = definition.weight(for: axis) }
                guard !axes.isEmpty else { continue }
                let key = "track|\(run.drillId)|\(definition.key)"
                var test = out.tests[key] ?? Test(source: guideChecks.contains(run.drillId) ? .guide : .drills,
                                                  measure: .trackedTest(drill: run.drillId, key: definition.key),
                                                  madeOf: definition.measure == .madeOf,
                                                  lowerIsBetter: definition.lowerIsBetter, axes: axes,
                                                  definition: definition)
                var reporters = Set(run.entries.keys)
                for round in run.more ?? [] { reporters.formUnion(round.keys) }
                for id in reporters.compactMap({ UUID(uuidString: $0) }) {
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
                out.tests[key] = test
            }

            for rating in session.curriculum.guideRatings {
                guard let rung = GuideRung(rating.rung), let axis = axis(forGuideArea: rung.area) else { continue }
                out.words[rating.athleteId, default: [:]][axis, default: []].append(
                    GuideWord(date: session.startTime, stage: Double(rung.stage), value: Double(rating.value.rawValue) / 2))
            }
        }
        return out
    }

    static func make(members: [UUID], evaluations: [UUID: SkillsEvaluation], sessions: [SessionEvent],
                     now: Date = Date(), calendar: Calendar = .current, preset: Preset = .current) -> ClassBlend {
        make(members: members, evaluations: evaluations, evidence: gather(sessions: sessions, now: now),
             now: now, calendar: calendar, preset: preset)
    }

    /// One class's blended skills, from evidence already gathered, under a
    /// preset (the organization's unless another is asked for — the preview
    /// of a switch).
    static func make(members: [UUID], evaluations: [UUID: SkillsEvaluation], evidence: Evidence,
                     now: Date = Date(), calendar: Calendar = .current, preset: Preset = .current) -> ClassBlend {
        let rules = preset.rules
        let ceiling = rules.ceiling
        let gameSample = rules.gameSample, gameShotSample = rules.gameShotSample
        let finishingShares = rules.finishingShares
        let ids = Set(members)
        guard !ids.isEmpty else { return ClassBlend() }
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? now
        let games = evidence.games.filter { ids.contains($0.key) }
        let words = evidence.words.filter { ids.contains($0.key) }

        // MARK: Each athlete's numbers

        var readings: [UUID: [Reading]] = [:]
        var gamesFound: [UUID: Int] = [:]

        for (id, all) in games {
            let ordered = all.sorted { $0.date > $1.date }
            let inWindow = ordered.filter { $0.date >= start }
            let used = inWindow.count >= recentGames ? inWindow : Array(ordered.prefix(recentGames))
            gamesFound[id] = used.count
            let baskets = used.reduce(0) { $0 + $1.baskets }
            let assists = Double(used.reduce(0) { $0 + $1.assists })
            if used.count >= minimumGames {
                // A minute on court where the clock ran, a game where it did
                // not: two numbers, each standing on its own games.
                let timed = used.filter { $0.timed && $0.minutes > 0 }
                let untimed = used.filter { !$0.timed }
                func rate(_ stat: GameStat, _ axes: [DrillAttribute: Double], lowerIsBetter: Bool = false,
                          _ total: (GameLedger.Line) -> Double?) {
                    let minuteLines = timed.filter { total($0) != nil }
                    let minutes = minuteLines.reduce(0) { $0 + $1.minutes }
                    if minutes >= 1 {
                        let n = Double(minuteLines.count)
                        readings[id, default: []].append(Reading(
                            source: .games, measure: .game(stat, .perMinute),
                            value: minuteLines.reduce(0) { $0 + (total($1) ?? 0) } / minutes,
                            count: n, unit: .games, sample: n * gameSample, lowerIsBetter: lowerIsBetter, axes: axes).dated(minuteLines.map(\.date)))
                    }
                    let gameLines = untimed.filter { total($0) != nil }
                    if !gameLines.isEmpty {
                        let n = Double(gameLines.count)
                        readings[id, default: []].append(Reading(
                            source: .games, measure: .game(stat, .perGame),
                            value: gameLines.reduce(0) { $0 + (total($1) ?? 0) } / n,
                            count: n, unit: .games, sample: n * gameSample, lowerIsBetter: lowerIsBetter, axes: axes).dated(gameLines.map(\.date)))
                    }
                }
                rate(.scoring, [.shooting: 1, .finishing: 1]) { $0.baskets }
                rate(.assists, [.passing: 1]) { Double($0.assists) }
                rate(.steals, [.defense: 1]) { Double($0.steals) }
                rate(.blocks, [.defense: 1]) { Double($0.blocks) }
                // Every rebound speaks for Defense in full (its own facet)
                // and, at a quarter, for Footwork & athleticism. The kind of
                // a rebound (offensive / defensive) is a number to read, not
                // a different skill.
                rate(.rebounds, [.defense: 1, .footwork: reboundFootworkShare]) { Double($0.rebounds) }
                // BALL SECURITY: only the games where turnovers were counted.
                // Where the game also counts its shots it is read PER PLAY —
                // of the plays they ended or made (shots, assists, turnovers),
                // the share lost — so the player who handles the ball most is
                // not marked down for handling it. Where shots are not
                // counted there are no plays to count: a minute, or a game.
                let ballSecurity: [DrillAttribute: Double] = [.ballHandling: turnoverShare, .passing: turnoverShare]
                let playLines = used.filter { $0.turnovers != nil && $0.attempts != nil }
                let plays = playLines.reduce(0.0) { $0 + Double(($1.attempts ?? 0) + $1.assists + ($1.turnovers ?? 0)) }
                if plays >= minimumPlays {
                    let n = Double(playLines.count)
                    readings[id, default: []].append(Reading(
                        source: .games, measure: .game(.turnovers, .perPlay),
                        value: Double(playLines.reduce(0) { $0 + ($1.turnovers ?? 0) }) / plays,
                        count: n, unit: .games, sample: n * gameSample, lowerIsBetter: true, axes: ballSecurity).dated(playLines.map(\.date)))
                }
                rate(.turnovers, ballSecurity, lowerIsBetter: true) {
                    $0.attempts == nil ? $0.turnovers.map(Double.init) : nil
                }
                // Discipline: only the games where fouls were counted.
                rate(.fouls, [.defense: foulShare], lowerIsBetter: true) { $0.fouls.map(Double.init) }
                // GAME IQ FROM GAMES (9 Dec 2026, Luther: "shouldn't Game IQ be
                // linked to AST / TO, stocks / fouls"): the same events asked
                // a different question — not how much, but how well judged.
                // Both as a share (no dividing by zero), half weight each.
                let decisionLines = used.filter { $0.turnovers != nil }
                let passes = Double(decisionLines.reduce(0) { $0 + $1.assists })
                let lost = Double(decisionLines.reduce(0) { $0 + ($1.turnovers ?? 0) })
                if passes + lost >= minimumJudgements {
                    let n = Double(decisionLines.count)
                    readings[id, default: []].append(Reading(source: .games, measure: .decisionShare,
                                                             value: passes / (passes + lost), count: n, unit: .games,
                                                             sample: n * gameSample, axes: [.gameIQ: judgementShare]).dated(decisionLines.map(\.date)))
                }
                let gambleLines = used.filter { $0.fouls != nil }
                let stocks = Double(gambleLines.reduce(0) { $0 + $1.steals + $1.blocks })
                let fouled = Double(gambleLines.reduce(0) { $0 + ($1.fouls ?? 0) })
                if stocks + fouled >= minimumJudgements {
                    let n = Double(gambleLines.count)
                    readings[id, default: []].append(Reading(source: .games, measure: .gambleShare,
                                                             value: stocks / (stocks + fouled), count: n, unit: .games,
                                                             sample: n * gameSample, axes: [.gameIQ: judgementShare]).dated(gambleLines.map(\.date)))
                }
                if assists + baskets >= minimumInvolvements {
                    let count = Double(used.count)
                    readings[id, default: []].append(Reading(source: .games, measure: .assistShare,
                                                             value: assists / (assists + baskets), count: count, unit: .games,
                                                             sample: count * gameSample, axes: [.playmaking: 1]).dated(used.map(\.date)))
                }
            }
            let attempts = Double(used.reduce(0) { $0 + ($1.attempts ?? 0) })
            if attempts >= minimumTestShots {
                let made = Double(used.reduce(0) { $0 + ($1.made ?? 0) })
                readings[id, default: []].append(Reading(source: .games, measure: .gameShots, value: made / attempts,
                                                         count: attempts, unit: .shots, sample: attempts * gameShotSample,
                                                         axes: [.shooting: 1]).dated(used.map(\.date)))
            }
        }

        for test in evidence.tests.values {
            let scale = test.source == .guide ? guideCheckScale : 1
            for (id, all) in test.results where ids.contains(id) {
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
                                                             axes: test.axes, setup: test.setup, definition: test.definition).dated(used.map(\.date)))
                } else {
                    let latest = Array(used.prefix(recentResults))
                    readings[id, default: []].append(Reading(source: test.source, measure: test.measure,
                                                             value: latest.reduce(0) { $0 + $1.value } / Double(latest.count),
                                                             count: Double(used.count), unit: .results,
                                                             sample: Double(used.count) * resultSample * scale,
                                                             lowerIsBetter: test.lowerIsBetter, axes: test.axes,
                                                             setup: test.setup, definition: test.definition).dated(used.map(\.date)))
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
                                                         sample: Double(used.count) * guideRatingSample, axes: [axis: 1]).dated(used.map(\.date)))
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
                                          sample: r.sample * share, setup: r.setup, definition: r.definition,
                                          first: r.first, last: r.last))
                }
                // The floors, source by source. Games carry their own.
                var counted: [Signal] = []
                for source in Source.allCases {
                    let mine = signals.filter { $0.source == source }
                    let total = mine.reduce(0) { $0 + $1.sample }
                    let floor: Double
                    switch source {
                    case .drills: floor = minimumDrillSample
                    case .guide: floor = minimumGuideSample
                    case .games: floor = 0
                    }
                    if total > 0, total >= floor {
                        counted += mine
                    } else {
                        signals = signals.map { s in
                            guard s.source == source else { return s }
                            var quiet = s; quiet.counted = false; return quiet
                        }
                    }
                }
                signals.sort { $0.sample != $1.sample ? $0.sample > $1.sample : "\($0.measure)" < "\($1.measure)" }

                // STREAMS: what pulls the rating, each by its own weight. A
                // skill's signals are one stream (averaged by sample — the
                // finishing sources by their shares); on Defense each facet
                // (steals, blocks, rebounds) is a stream of its own.
                var streams: [(distance: Double, sample: Double)] = []
                let own = facets[axis] ?? []
                var rest: [Signal] = []
                var byFacet: [GameStat: [Signal]] = [:]
                for s in counted {
                    if let stat = s.measure.gameStat, own.contains(stat) { byFacet[stat, default: []].append(s) } else { rest.append(s) }
                }
                func joined(_ list: [Signal]) -> (distance: Double, sample: Double)? {
                    let total = list.reduce(0) { $0 + $1.sample }
                    guard total > 0 else { return nil }
                    return (list.reduce(0) { $0 + $1.distance * $1.sample } / total, total)
                }
                if axis == .finishing {
                    var bySource: [Source: (distance: Double, sample: Double)] = [:]
                    for source in Source.allCases {
                        if let j = joined(rest.filter { $0.source == source }) { bySource[source] = j }
                    }
                    let shares = bySource.reduce(0) { $0 + (finishingShares[$1.key] ?? 0) }
                    if shares > 0 {
                        streams.append((bySource.reduce(0) { $0 + (finishingShares[$1.key] ?? 0) * $1.value.distance } / shares,
                                        bySource.values.reduce(0) { $0 + $1.sample }))
                    }
                } else if let j = joined(rest) {
                    streams.append(j)
                }
                for stat in GameStat.allCases {
                    if let j = joined(byFacet[stat] ?? []) { streams.append(j) }
                }

                // Each stream pulls by its own weight (its own sample, never
                // more than a half) and the pulls add — a facet where the
                // athlete stands with the class pulls nothing and takes
                // nothing from the others. Together the data still never
                // holds more than half: the pull stops two spreads out.
                let weights = streams.map { min(ceiling, $0.sample / ($0.sample + prior)) }
                let weight = min(ceiling, weights.reduce(0, +))
                let sample = streams.reduce(0) { $0 + $1.sample }
                var evidence: Double?
                if weight > 0 {
                    let distance = min(2, max(-2, zip(streams, weights).reduce(0) { $0 + $1.0.distance * $1.1 } / weight))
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
        func game(_ stat: GameStat, _ basis: Basis) -> String {
            let (en, cn): (String, String) = switch stat {
            case .scoring: ("baskets", "球")
            case .assists: ("assists", "助攻")
            case .steals: ("steals", "抢断")
            case .blocks: ("blocks", "盖帽")
            case .rebounds: ("rebounds", "篮板")
            case .turnovers: ("turnovers", "失误")
            case .fouls: ("fouls", "犯规")
            }
            let lead = stat == .turnovers ? (zh ? "护球：" : "Ball security: ")
                : stat == .fouls ? (zh ? "防守纪律：" : "Discipline: ") : ""
            switch basis {
            case .perPlay:
                return lead + (zh ? "\(pct(signal.value)) 的回合以失误结束（出手 + 助攻 + 失误）· \(games) · 全班 \(pct(signal.classAverage))"
                                  : "\(pct(signal.value)) of their plays end in a turnover (shots + assists + turnovers) · \(games) · class \(pct(signal.classAverage))")
            case .perMinute:
                return lead + (zh ? "每分钟 \(rate(signal.value)) \(cn) · \(games) · 全班 \(rate(signal.classAverage))"
                                  : "\(rate(signal.value)) \(en) a minute · \(games) · class \(rate(signal.classAverage))")
            case .perGame:
                let one = { (v: Double) in String(format: "%.1f", v) }
                return lead + (zh ? "每场 \(one(signal.value)) \(cn) · \(games)（未计时）· 全班 \(one(signal.classAverage))"
                                  : "\(one(signal.value)) \(en) a game · \(games) not timed · class \(one(signal.classAverage))")
            }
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
        case .game(let stat, let basis): return game(stat, basis)
        case .assistShare:
            return zh ? "参与得分中 \(pct(signal.value)) 是助攻 · \(games) · 全班 \(pct(signal.classAverage))"
                      : "\(pct(signal.value)) of their scoring plays are assists · \(games) · class \(pct(signal.classAverage))"
        case .decisionShare:
            return zh ? "决策：助攻加失误中 \(pct(signal.value)) 是助攻 · \(games) · 全班 \(pct(signal.classAverage))"
                      : "Decisions: \(pct(signal.value)) of their assists + turnovers are assists · \(games) · class \(pct(signal.classAverage))"
        case .gambleShare:
            return zh ? "防守判断：抢断、盖帽加犯规中 \(pct(signal.value)) 是抢断或盖帽 · \(games) · 全班 \(pct(signal.classAverage))"
                      : "Defensive judgement: \(pct(signal.value)) of their steals, blocks and fouls are steals or blocks · \(games) · class \(pct(signal.classAverage))"
        case .guideRating:
            return zh ? "训练指南评价：\(pct(signal.value)) · \(n) 次 · 全班 \(pct(signal.classAverage))"
                      : "Guide rating: \(pct(signal.value)) · \(n) rating\(n == 1 ? "" : "s") · class \(pct(signal.classAverage))"
        }
    }
}
