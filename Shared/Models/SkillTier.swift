import Foundation

// MARK: - Skill level colours (20 November 2026, Luther)
//
// "The background colour on students' profile pictures should represent their
// skill level compared to the group they train with." Five levels, coloured
// from the Photos app's petals. The words are for the COACH only — children
// and parents see a colour, never "bottom of the group". The colour is drawn
// LIVE behind a cut-out photo (transparent background), so it follows the
// child as evaluations and games come in, and follows whichever program is on
// screen. Shared cards and print sheets ask first (keep the level colour or
// pick one) — see AthleteCardShareSheet / CardBackdropChoice.
//
// THE SCORE, per program (the group the child trains with):
// · the coach's evaluation — the average of the rated octagon skills, at least
//   `minimumRatedSkills` of the eight — 65 %;
// · games — production per game (per full game on the floor where the game
//   was timed — `courtScale`) in that program's games of the last
//   `gameWindowDays`, at least `minimumGames` — 35 %. Production is points +
//   rebounds + 1.5 × assists + 2 × (steals + blocks).
// Both are read RELATIVE to the group: the evaluation as points above or below
// the group's average rating; games as a percentile among program-mates with
// enough games, mapped to −2…+2 points. One input alone decides alone; none
// leaves the child unranked (a neutral grey). A group needs at least
// `minimumGroup` ranked children, or nobody is ranked in it — a private client
// (a group of one) has no level.
//
// Bands are distances from the group's average, NOT quartiles, so a level
// group can be all green and nobody is forced to the bottom.

enum SkillTier: Int, CaseIterable, Codable, Sendable {
    /// Clearly above the group — could move up.
    case best
    /// Better than the rest at this level.
    case better
    /// At the group's level.
    case average
    /// A little behind.
    case belowAverage
    /// Well behind — a candidate to move down.
    case bottom

    /// The petal it is coloured with (Photos logo).
    var hex: String {
        switch self {
        // Luther's own five (26 Nov 2026), in place of the Photos petals.
        case .best: "#E5484D"          // red
        case .better: "#F0B429"        // amber
        case .average: "#2FA58C"       // teal
        case .belowAverage: "#3D9BE9"  // blue
        case .bottom: "#8E7CE0"        // purple
        }
    }

    /// Coach-facing name. Never printed on anything a child or parent sees.
    func title(chinese: Bool) -> String {
        switch self {
        // Words that say where they stand in the group (19 Dec 2026, Luther:
        // "Better" on its own was unclear — "clearly better").
        case .best: chinese ? "组内顶尖" : "Top of the group"
        case .better: chinese ? "高于平均" : "Above average"
        case .average: chinese ? "平均" : "Average"
        case .belowAverage: chinese ? "低于平均" : "Below average"
        case .bottom: chinese ? "组内末位" : "Bottom of the group"
        }
    }

    /// Coach-facing meaning.
    func meaning(chinese: Bool) -> String {
        switch self {
        case .best: chinese ? "可以升到更高的组" : "Could move up"
        case .better: chinese ? "在同级别中领先" : "Better than the rest at this level"
        case .average: chinese ? "与本组水平相当" : "At the group's level"
        case .belowAverage: chinese ? "稍落后于本组" : "A little behind the group"
        case .bottom: chinese ? "可考虑降到较低的组" : "Candidate to move down"
        }
    }
}

/// The Photos app's petals, sampled from its logo — the app's photo palette:
/// the level colours, and the swatches when a colour is picked by hand.
enum PhotoPalette {
    static let red = "#FF4D5F"
    static let orange = "#FF7F00"
    static let yellow = "#FFC700"
    static let green = "#77D700"
    static let teal = "#00D97A"
    static let blue = "#00ACF9"
    static let purple = "#A28AE7"
    static let pink = "#FF5CAF"
    /// Around the flower, in the logo's order.
    static let all = [red, orange, yellow, green, teal, blue, purple, pink]
    /// Behind a cut-out photo with no level (not enough to compare yet).
    static let unranked = "#5B6577"   // slate (Luther, 26 Nov 2026; was a light grey)
}

enum SkillLevel {
    // THE LEVEL READS THE BLENDED SKILL (5 Dec 2026, Luther: "the skill level
    // and the card's 'stands out' strength read the blended skill, so level,
    // label and graph always agree"). An athlete's score is the average of
    // their blended skills (Services/SkillBlend.swift — the coach's ratings
    // moved by games, drills and the Guide), four skills or more; the level is
    // how far that stands from the group's average. Until then it was the
    // ratings 65 % + game production 35 % — a second reading of the games,
    // beside the one the graph draws.
    static let minimumRatedSkills = 4
    static let minimumGroup = 3

    /// The band for a distance from the group's average (in rating points).
    static func tier(forDelta delta: Double) -> SkillTier {
        // Symmetric: 1.5 above is Best, 1.5 below is Bottom; Average is the
        // open band around the average.
        if delta >= 1.5 { return .best }
        if delta >= 0.5 { return .better }
        if delta > -0.5 { return .average }
        if delta > -1.5 { return .belowAverage }
        return .bottom
    }

    /// The evaluation's score: the average of the rated skills, when enough
    /// are rated (`SkillsEvaluation.ratedAverage` — the one rule).
    static func evaluationScore(_ evaluation: SkillsEvaluation?) -> Double? {
        evaluation?.ratedAverage
    }

    /// Percentile (0 lowest … 1 highest, ties shared) of each value.
    static func percentiles(_ values: [UUID: Double]) -> [UUID: Double] {
        guard values.count > 1 else { return values.mapValues { _ in 0.5 } }
        let n = Double(values.count - 1)
        var out: [UUID: Double] = [:]
        for (id, v) in values {
            let below = values.values.filter { $0 < v }.count
            let equal = values.values.filter { $0 == v }.count - 1
            out[id] = (Double(below) + Double(equal) / 2) / n
        }
        return out
    }

    /// WHERE AN ATHLETE STANDS, AND WHAT THE NEXT LEVEL TAKES (27 Nov 2026,
    /// Luther: a motivated kid asked how much he has to improve to go up, and
    /// the level sat "hidden perfectly behind the system"). Everything the
    /// level is made of, in numbers the coach can say out loud.
    struct Standing: Equatable, Sendable {
        let tier: SkillTier
        /// Distance from the group's average, in rating points (the bands:
        /// ≥ +1.5 Best, ≥ +0.5 Better, > −0.5 Average, > −1.5 Below).
        let delta: Double
        /// Athletes of the group who have a level.
        let ranked: Int

        /// Their skill average — the blended skills, as the graph draws
        /// them — and the group's.
        let value: Double
        let groupValue: Double
        /// The average of the coach's own ratings over the same skills: what
        /// the data moved the value from. Nil when not given.
        let rating: Double?

        /// The level above (nil at the top) and how far `delta` is from it.
        let next: SkillTier?
        let gap: Double
        /// To get there: this much more on the skill average (their own rise
        /// also lifts the group's average a little — counted). Nil at the
        /// top, or when it would pass 10.
        let needed: Double?
        /// How far above the line of the level below (nil at the bottom).
        let cushion: Double?
    }

    /// The delta a level starts at.
    static func floor(of tier: SkillTier) -> Double? {
        switch tier {
        case .best: 1.5
        case .better: 0.5
        case .average: -0.5
        case .belowAverage: -1.5
        case .bottom: nil
        }
    }

    static func tier(above tier: SkillTier) -> SkillTier? {
        SkillTier(rawValue: tier.rawValue - 1)
    }

    /// Every ranked member's standing, from each one's skill average. Pure —
    /// `tiers` reads it, so the level and its explanation cannot disagree.
    /// `ratings` = the coach's own averages, carried for the explanation.
    static func standings(values: [UUID: Double], ratings: [UUID: Double] = [:]) -> [UUID: Standing] {
        guard values.count >= minimumGroup else { return [:] }
        let mean = values.values.reduce(0, +) / Double(values.count)
        var out: [UUID: Standing] = [:]
        for (id, value) in values {
            let delta = value - mean
            let level = tier(forDelta: delta)
            let next = tier(above: level)
            // Average and Below open just ABOVE their line; Better and Best on it.
            let gap = next.flatMap(floor(of:)).map { line in
                max(0, line - delta + (next == .average || next == .belowAverage ? 0.01 : 0))
            } ?? 0
            var needed: Double?
            if next != nil {
                // Their own rise moves the group's average by 1/n of it.
                let need = gap / (1 - 1 / Double(values.count))
                if value + need <= 10 { needed = need }
            }
            out[id] = Standing(tier: level, delta: delta, ranked: values.count,
                               value: value, groupValue: mean, rating: ratings[id],
                               next: next, gap: gap, needed: needed,
                               cushion: floor(of: level).map { delta - $0 })
        }
        return out
    }

    static func tiers(values: [UUID: Double]) -> [UUID: SkillTier] {
        standings(values: values).mapValues(\.tier)
    }

    /// Each member's skill average — their blended skills, four or more —
    /// and the average of the coach's ratings over the same skills.
    static func scores(members: [UUID], evaluations: [UUID: SkillsEvaluation], evidence: SkillBlend.Evidence,
                       now: Date = Date(), preset: SkillBlend.Preset = .current) -> (values: [UUID: Double], ratings: [UUID: Double]) {
        scores(members: members, blend: SkillBlend.make(members: members, evaluations: evaluations, evidence: evidence,
                                                         now: now, preset: preset))
    }

    /// The same, from a class's blend already worked out.
    static func scores(members: [UUID], blend: SkillBlend.ClassBlend) -> (values: [UUID: Double], ratings: [UUID: Double]) {
        var values: [UUID: Double] = [:], ratings: [UUID: Double] = [:]
        for id in members {
            let skills = (blend.athletes[id] ?? [:]).values.filter { $0.value != nil }
            guard skills.count >= minimumRatedSkills else { continue }
            values[id] = skills.reduce(0) { $0 + ($1.value ?? 0) } / Double(skills.count)
            ratings[id] = skills.reduce(0) { $0 + Double($1.rating ?? 0) } / Double(skills.count)
        }
        return (values, ratings)
    }

    /// Every ranked athlete's standing in a program.
    static func standings(in program: Program, sessions: [SessionEvent],
                          evaluations: [UUID: SkillsEvaluation], now: Date = Date()) -> [UUID: Standing] {
        standings(in: program, evaluations: evaluations, evidence: SkillBlend.gather(sessions: sessions, now: now), now: now)
    }

    static func standings(in program: Program, evaluations: [UUID: SkillsEvaluation],
                          evidence: SkillBlend.Evidence, now: Date = Date(),
                          preset: SkillBlend.Preset = .current) -> [UUID: Standing] {
        let members = program.enrolledStudentIds
        guard members.count >= minimumGroup else { return [:] }
        let s = scores(members: members, evaluations: evaluations, evidence: evidence, now: now, preset: preset)
        return standings(values: s.values, ratings: s.ratings)
    }

    /// Every ranked athlete's standing in a class, from its blend.
    static func standings(in program: Program, blend: SkillBlend.ClassBlend) -> [UUID: Standing] {
        let members = program.enrolledStudentIds
        guard members.count >= minimumGroup else { return [:] }
        let s = scores(members: members, blend: blend)
        return standings(values: s.values, ratings: s.ratings)
    }

    // MARK: Switching the rating preset — who changes level (5 Dec 2026)

    /// An athlete whose level in a class is different under another preset.
    struct LevelChange: Identifiable, Equatable, Sendable {
        var id: String { "\(studentId)|\(programId)" }
        let studentId: UUID
        let programId: UUID
        /// Nil = no level.
        let from: SkillTier?
        let to: SkillTier?
        /// Their skill average under each.
        let valueFrom: Double?
        let valueTo: Double?
    }

    /// Every (athlete, group class) whose level changes when the organization
    /// goes from one preset to another — the biggest jumps first. The
    /// evidence is read once; only the preset differs.
    static func levelChanges(programs: [Program], evaluations: [UUID: SkillsEvaluation], sessions: [SessionEvent],
                             from: SkillBlend.Preset, to: SkillBlend.Preset, now: Date = Date()) -> [LevelChange] {
        guard from != to else { return [] }
        let evidence = SkillBlend.gather(sessions: sessions, now: now)
        var out: [LevelChange] = []
        for program in programs where program.programType != .privateSessions {
            let a = standings(in: program, evaluations: evaluations, evidence: evidence, now: now, preset: from)
            let b = standings(in: program, evaluations: evaluations, evidence: evidence, now: now, preset: to)
            for id in program.enrolledStudentIds where a[id]?.tier != b[id]?.tier {
                out.append(LevelChange(studentId: id, programId: program.id, from: a[id]?.tier, to: b[id]?.tier,
                                       valueFrom: a[id]?.value, valueTo: b[id]?.value))
            }
        }
        func jump(_ c: LevelChange) -> Int { abs((c.from?.rawValue ?? 2) - (c.to?.rawValue ?? 2)) }
        return out.sorted { x, y in
            if jump(x) != jump(y) { return jump(x) > jump(y) }
            let dx = abs((x.valueTo ?? 0) - (x.valueFrom ?? 0)), dy = abs((y.valueTo ?? 0) - (y.valueFrom ?? 0))
            return abs(dx - dy) > 0.0001 ? dx > dy : x.id < y.id
        }
    }

    /// The levels in a program: its enrolled athletes' blended skills.
    static func tiers(in program: Program, sessions: [SessionEvent],
                      evaluations: [UUID: SkillsEvaluation], now: Date = Date()) -> [UUID: SkillTier] {
        standings(in: program, sessions: sessions, evaluations: evaluations, now: now).mapValues(\.tier)
    }
}

/// Every athlete's level in every group program, plus the one shown where no
/// program is on screen (their primary program, else the first group program
/// that ranks them). Built off the main thread after data changes.
struct SkillTierMap: Equatable, Sendable {
    var byProgram: [UUID: [UUID: SkillTier]] = [:]
    var primary: [UUID: SkillTier] = [:]

    func tier(for studentId: UUID, program: UUID?) -> SkillTier? {
        if let program { return byProgram[program]?[studentId] }
        return primary[studentId]
    }

    static func build(students: [Student], programs: [Program], sessions: [SessionEvent],
                      evaluations: [UUID: SkillsEvaluation], now: Date = Date()) -> SkillTierMap {
        build(students: students, programs: programs,
              blends: classBlends(programs: programs, sessions: sessions, evaluations: evaluations, now: now))
    }

    /// Every group class's blended skills — the sessions are read ONCE for
    /// all of them. Private classes have none.
    static func classBlends(programs: [Program], sessions: [SessionEvent], evaluations: [UUID: SkillsEvaluation],
                            now: Date = Date()) -> [UUID: SkillBlend.ClassBlend] {
        let evidence = SkillBlend.gather(sessions: sessions, now: now)
        var out: [UUID: SkillBlend.ClassBlend] = [:]
        for program in programs where program.programType != .privateSessions && !program.enrolledStudentIds.isEmpty {
            out[program.id] = SkillBlend.make(members: program.enrolledStudentIds, evaluations: evaluations,
                                              evidence: evidence, now: now)
        }
        return out
    }

    /// The levels, from each class's blend.
    static func build(students: [Student], programs: [Program], blends: [UUID: SkillBlend.ClassBlend]) -> SkillTierMap {
        var map = SkillTierMap()
        for program in programs where program.programType != .privateSessions {
            guard let blend = blends[program.id] else { continue }
            let tiers = SkillLevel.standings(in: program, blend: blend).mapValues(\.tier)
            if !tiers.isEmpty { map.byProgram[program.id] = tiers }
        }
        for student in students {
            if let primary = student.programId, let tier = map.byProgram[primary]?[student.id] {
                map.primary[student.id] = tier
            } else if let tier = programs.lazy.compactMap({ map.byProgram[$0.id]?[student.id] }).first {
                map.primary[student.id] = tier
            }
        }
        return map
    }
}
