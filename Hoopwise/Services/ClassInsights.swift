import Foundation

// INSIGHTS (5 Dec 2026, Luther, phase 3 of the evidence model). What the
// blended skill (Services/SkillBlend.swift) says, laid out for three pages:
//
//   · the CLASS page — group focus for the next sessions, private-session
//     candidates, where the coach's rating and the data disagree;
//   · the ATHLETE page and Quick Peep — "Why this graph": one row a skill;
//   · the GAME page — this session only (Services/SessionGameSummary.swift).
//
// His rules: numbers before sentences, one accent colour, no verdict from tiny
// samples, tap a line to see the evidence behind it. Everything here is
// numbers; the pages add no adjectives. Pure.
//
// FLOORS (under them a row does not exist — it is not shown "weak"):
//   · a DISAGREEMENT needs 8 games or 30 shots behind the data, and the data
//     1.5 rating points from the rating;
//   · a PRIVATE-SESSION CANDIDATE is 1.5 points behind the class on a skill,
//     WITH the data agreeing (counted evidence that stands below the class),
//     and attends at least 75 % — a child who is behind because they miss
//     class needs attendance, not a private session (listed apart);
//   · the GROUP FOCUS is at most two skills, and only skills that stand out:
//     how far the class sits below its own average on the skill, plus half of
//     how far the data sits below the ratings.
//   · a TREND is the blended value now against 28 days ago (the ratings and
//     the evidence as they stood then), a step of 0.3 or more.

enum ClassInsights {
    static let focusCount = 2
    static let focusNeed = 0.4
    static let privateGap = 1.5
    static let privateAttendance = 0.75
    static let attendanceSessions = 4
    static let disagreementGap = 1.5
    static let disagreementGames = 8.0
    static let disagreementShots = 30.0
    static let trendDays = 28
    static let trendStep = 0.3
    /// "Work on" and "strongest" on the athlete's card: this far from the class.
    static let standsApart = 0.5

    enum Trend: String, Equatable { case up, flat, down }

    /// How much data stands behind a number.
    struct Sample: Equatable {
        var games = 0.0, shots = 0.0, results = 0.0

        var isEmpty: Bool { games == 0 && shots == 0 && results == 0 }

        /// "412 sh · 23 g" — shots first, then games, then other results.
        func text(chinese zh: Bool) -> String {
            var parts: [String] = []
            if shots > 0 { parts.append(zh ? "\(Int(shots)) 投" : "\(Int(shots)) sh") }
            if games > 0 { parts.append(zh ? "\(Int(games)) 场" : "\(Int(games)) g") }
            if results > 0 { parts.append(zh ? "\(Int(results)) 次" : "\(Int(results)) res") }
            return parts.isEmpty ? "—" : parts.prefix(2).joined(separator: " · ")
        }
    }

    struct FocusRow: Identifiable, Equatable {
        var id: String { axis.rawValue }
        let axis: DrillAttribute
        /// The class's average rating, the average the data points at (the
        /// athletes with counted evidence), and the average blended value.
        let rated: Double?
        let data: Double?
        let value: Double?
        /// The share of the class's recent plan time spent on the skill (0…1).
        let trained: Double?
        let sample: Sample
        let need: Double
        let isFocus: Bool
    }

    struct Candidate: Identifiable, Equatable {
        var id: UUID { studentId }
        let studentId: UUID
        /// One or two skills, furthest behind first, with the gap to the class.
        let focus: [DrillAttribute]
        let gap: Double
        /// The strongest counted evidence on the first skill.
        let evidence: SkillBlend.Signal?
        let trend: Trend?
        let attendance: Double?
    }

    /// Behind the class on a skill, and missing class.
    struct Absentee: Identifiable, Equatable {
        var id: UUID { studentId }
        let studentId: UUID
        let axis: DrillAttribute
        let gap: Double
        let attendance: Double
    }

    struct Disagreement: Identifiable, Equatable {
        var id: String { "\(studentId)|\(axis.rawValue)" }
        let studentId: UUID
        let axis: DrillAttribute
        let rating: Int
        let data: Double
        let sample: Sample
        /// When the coach last evaluated them (a rating grows stale).
        let ratedOn: Date?
    }

    struct Report: Equatable {
        var blend = SkillBlend.ClassBlend()
        var earlier = SkillBlend.ClassBlend()
        var focus: [FocusRow] = []
        var candidates: [Candidate] = []
        var absentees: [Absentee] = []
        var disagreements: [Disagreement] = []
        var members = 0
        var rated = 0
        /// The class's sessions the plan time was read from.
        var plannedSessions = 0
    }

    // MARK: Pieces

    /// What stands behind a skill's data: the games of its game numbers (the
    /// most any one stands on), its shots, its other results.
    static func sample(_ skill: SkillBlend.Skill?) -> Sample {
        var out = Sample()
        for s in skill?.signals ?? [] where s.counted {
            switch s.unit {
            case .games: out.games = max(out.games, s.count)
            case .shots: out.shots += s.count
            case .results, .ratings: out.results += s.count
            }
        }
        return out
    }

    static func trend(now: Double?, then: Double?) -> Trend? {
        guard let now, let then else { return nil }
        if now - then >= trendStep { return .up }
        if then - now >= trendStep { return .down }
        return .flat
    }

    /// The strongest counted evidence on a skill.
    static func lead(_ skill: SkillBlend.Skill?) -> SkillBlend.Signal? {
        (skill?.signals ?? []).filter(\.counted).max { $0.sample < $1.sample }
    }

    /// The share of this class's recent sessions the athlete was present at —
    /// of the sessions where their attendance was taken. Nil under four.
    static func attendance(_ id: UUID, programId: UUID, sessions: [SessionEvent], now: Date,
                           calendar: Calendar = .current) -> Double? {
        let start = calendar.date(byAdding: .day, value: -SkillBlend.windowDays, to: now) ?? now
        var present = 0, marked = 0
        for s in sessions where s.programId == programId && s.startTime <= now && s.startTime >= start
            && !SessionLifecycle.didNotHappen(s) {
            if s.actualAttendeeIds.contains(id) { present += 1; marked += 1 }
            else if s.excusedAbsences.contains(id) || s.unexcusedAbsences.contains(id) { marked += 1 }
        }
        guard marked >= attendanceSessions else { return nil }
        return Double(present) / Double(marked)
    }

    /// The evaluations as they stood on a day (no rating where there was
    /// none). An evaluation from before the history was kept has no entries:
    /// it stood as it is, unless it was made after that day.
    static func evaluations(_ now: [UUID: SkillsEvaluation], asOf date: Date) -> [UUID: SkillsEvaluation] {
        now.mapValues { current in
            var then = SkillsEvaluation()
            if current.history.isEmpty {
                if (current.lastEvaluatedDate ?? .distantPast) <= date { then.axes = current.axes }
                return then
            }
            for axis in DrillAttribute.allCases {
                if let r = current.rating(axis, asOf: date) { then.setRating(r, for: axis) }
            }
            return then
        }
    }

    /// A class's blended skills now, and as they stood `trendDays` ago (the
    /// ratings and the evidence of that day) — what a trend is read from.
    static func blends(members: [UUID], evaluations: [UUID: SkillsEvaluation], sessions: [SessionEvent],
                       now: Date = Date(), calendar: Calendar = .current)
        -> (now: SkillBlend.ClassBlend, earlier: SkillBlend.ClassBlend) {
        let then = calendar.date(byAdding: .day, value: -trendDays, to: now) ?? now
        return (SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions, now: now, calendar: calendar),
                SkillBlend.make(members: members, evaluations: Self.evaluations(evaluations, asOf: then),
                                sessions: sessions, now: then, calendar: calendar))
    }

    // MARK: The class

    static func make(program: Program, evaluations: [UUID: SkillsEvaluation], sessions: [SessionEvent],
                     drills: [DrillItem], now: Date = Date(), calendar: Calendar = .current) -> Report {
        let members = program.enrolledStudentIds
        var report = Report()
        report.members = members.count
        guard !members.isEmpty else { return report }
        let (blend, earlier) = blends(members: members, evaluations: evaluations, sessions: sessions, now: now, calendar: calendar)
        report.blend = blend
        report.earlier = earlier
        report.rated = members.filter { id in (blend.athletes[id] ?? [:]).values.contains { $0.rating != nil } }.count

        // Plan time: what this class's recent sessions trained.
        let start = calendar.date(byAdding: .day, value: -SkillBlend.windowDays, to: now) ?? now
        var minutes: [DrillAttribute: Double] = [:]
        for s in sessions where s.programId == program.id && s.startTime <= now && s.startTime >= start
            && !SessionLifecycle.didNotHappen(s) {
            let m = PlanCoverage.minutes(of: s.curriculum, drills: drills)
            guard m.values.contains(where: { $0 > 0 }) else { continue }
            report.plannedSessions += 1
            for (axis, v) in m { minutes[axis, default: 0] += v }
        }
        let allMinutes = minutes.values.reduce(0, +)

        // GROUP FOCUS.
        let overall: Double? = {
            let all = DrillAttribute.allCases.compactMap { blend.average[$0] }
            return all.isEmpty ? nil : all.reduce(0, +) / Double(all.count)
        }()
        var rows: [FocusRow] = []
        for axis in DrillAttribute.allCases {
            let skills = members.compactMap { blend.athletes[$0]?[axis] }
            let ratings = skills.compactMap { $0.rating }.map(Double.init)
            let rated = ratings.count >= 2 ? ratings.reduce(0, +) / Double(ratings.count) : nil
            let pointed = skills.compactMap { $0.rating != nil ? $0.evidence : nil }
            let data = pointed.count >= 2 ? pointed.reduce(0, +) / Double(pointed.count) : nil
            var sample = Sample()
            for skill in skills {
                let one = Self.sample(skill)
                sample.games = max(sample.games, one.games)
                sample.shots += one.shots
                sample.results += one.results
            }
            var need = 0.0
            if let value = blend.average[axis], let overall { need += overall - value }
            if let rated, let data { need += max(0, rated - data) * 0.5 }
            rows.append(FocusRow(axis: axis, rated: rated, data: data, value: blend.average[axis],
                                 trained: allMinutes > 0 ? (minutes[axis] ?? 0) / allMinutes : nil,
                                 sample: sample, need: need, isFocus: false))
        }
        // The two that stand out most; a tie goes to the one trained least.
        let ordered = rows.sorted { a, b in
            if abs(a.need - b.need) > 0.0001 { return a.need > b.need }
            if (a.trained ?? 1) != (b.trained ?? 1) { return (a.trained ?? 1) < (b.trained ?? 1) }
            return DrillAttribute.allCases.firstIndex(of: a.axis)! < DrillAttribute.allCases.firstIndex(of: b.axis)!
        }
        let focus = Set(ordered.prefix(focusCount).filter { $0.need >= focusNeed && $0.value != nil }.map(\.axis))
        report.focus = ordered.map {
            FocusRow(axis: $0.axis, rated: $0.rated, data: $0.data, value: $0.value, trained: $0.trained,
                     sample: $0.sample, need: $0.need, isFocus: focus.contains($0.axis))
        }

        // PRIVATE-SESSION CANDIDATES and those who need attendance first.
        for id in members {
            var behind: [(axis: DrillAttribute, gap: Double)] = []
            for axis in DrillAttribute.allCases {
                guard let skill = blend.athletes[id]?[axis], let value = skill.value, let mean = blend.average[axis],
                      value - mean <= -privateGap else { continue }
                // The data agrees: counted evidence that stands below the class.
                let counted = skill.signals.filter(\.counted)
                let total = counted.reduce(0) { $0 + $1.sample }
                guard total > 0, counted.reduce(0, { $0 + $1.distance * $1.sample }) / total < 0 else { continue }
                behind.append((axis, value - mean))
            }
            guard let worst = behind.min(by: { $0.gap < $1.gap }) else { continue }
            let attended = attendance(id, programId: program.id, sessions: sessions, now: now, calendar: calendar)
            if let attended, attended < privateAttendance {
                report.absentees.append(Absentee(studentId: id, axis: worst.axis, gap: worst.gap, attendance: attended))
                continue
            }
            let focus = behind.sorted { $0.gap < $1.gap }.prefix(2).map(\.axis)
            report.candidates.append(Candidate(
                studentId: id, focus: Array(focus), gap: worst.gap,
                evidence: lead(blend.athletes[id]?[worst.axis]),
                trend: trend(now: blend.value(id, worst.axis), then: earlier.value(id, worst.axis)),
                attendance: attended))
        }
        report.candidates.sort { $0.gap != $1.gap ? $0.gap < $1.gap : $0.studentId.uuidString < $1.studentId.uuidString }
        report.absentees.sort { $0.attendance != $1.attendance ? $0.attendance < $1.attendance : $0.studentId.uuidString < $1.studentId.uuidString }

        // YOUR RATING AGAINST THE DATA.
        for id in members {
            for axis in DrillAttribute.allCases {
                guard let skill = blend.athletes[id]?[axis], let rating = skill.rating, let data = skill.evidence,
                      abs(data - Double(rating)) >= disagreementGap else { continue }
                let sample = Self.sample(skill)
                guard sample.games >= disagreementGames || sample.shots >= disagreementShots else { continue }
                report.disagreements.append(Disagreement(studentId: id, axis: axis, rating: rating, data: data, sample: sample,
                                                         ratedOn: evaluations[id]?.lastEvaluatedDate))
            }
        }
        report.disagreements.sort { a, b in
            let x = abs(a.data - Double(a.rating)), y = abs(b.data - Double(b.rating))
            return abs(x - y) > 0.0001 ? x > y : a.id < b.id
        }
        return report
    }

    // MARK: One athlete — "Why this graph"

    struct WhyRow: Identifiable, Equatable {
        var id: String { axis.rawValue }
        let axis: DrillAttribute
        let skill: SkillBlend.Skill?
        var rating: Int? { skill?.rating }
        /// The value the graph draws.
        var value: Double? { skill?.value }
        /// Its distance from the class's average.
        let versusClass: Double?
        let trend: Trend?
        /// The strongest counted evidence (nil = the rating alone).
        let lead: SkillBlend.Signal?
        /// The data moved the rating by a tenth or more.
        var moved: Bool {
            guard let value, let rating else { return false }
            return abs(value - Double(rating)) >= 0.05
        }
    }

    struct Why: Equatable {
        var rows: [WhyRow] = []
        /// One or two skills to work on, and whether the coach picked them.
        var workOn: [DrillAttribute] = []
        var workOnIsPick = false
        var strongest: DrillAttribute?
        var isRated: Bool { rows.contains { $0.rating != nil } }
        /// The rows in the order they are read: furthest from the class first.
        var ordered: [WhyRow] {
            rows.enumerated().sorted { a, b in
                let x = abs(a.element.versusClass ?? -1), y = abs(b.element.versusClass ?? -1)
                if (a.element.value == nil) != (b.element.value == nil) { return a.element.value != nil }
                return abs(x - y) > 0.0001 ? x > y : a.offset < b.offset
            }.map(\.element)
        }
    }

    /// `pick` = the focus the coach chose for the athlete (SkillsEvaluation.focus).
    static func why(_ id: UUID, pick: [DrillAttribute] = [], blend: SkillBlend.ClassBlend,
                    earlier: SkillBlend.ClassBlend = SkillBlend.ClassBlend()) -> Why {
        var out = Why()
        out.rows = DrillAttribute.allCases.map { axis in
            let skill = blend.athletes[id]?[axis]
            let versus: Double? = {
                guard let v = skill?.value, let mean = blend.average[axis] else { return nil }
                return v - mean
            }()
            return WhyRow(axis: axis, skill: skill, versusClass: versus,
                          trend: trend(now: skill?.value, then: earlier.value(id, axis)), lead: lead(skill))
        }
        let placed = out.rows.compactMap { row in row.versusClass.map { (row.axis, $0) } }
        if !pick.isEmpty {
            out.workOn = Array(pick.prefix(2))
            out.workOnIsPick = true
        } else {
            let behind = placed.filter { $0.1 <= -standsApart }.sorted { $0.1 < $1.1 }
            if !behind.isEmpty {
                out.workOn = behind.prefix(2).map(\.0)
            } else {
                // Level with the class everywhere: their own two lowest (four
                // skills or more, never one at 8 or above).
                let values = out.rows.compactMap { row in row.value.map { (row.axis, $0) } }
                if values.count >= SkillsEvaluation.minimumRated {
                    out.workOn = values.enumerated().sorted { a, b in
                        abs(a.element.1 - b.element.1) > 0.0001 ? a.element.1 < b.element.1 : a.offset < b.offset
                    }.prefix(2).filter { $0.element.1 < 8 }.map { $0.element.0 }
                }
            }
        }
        out.strongest = placed.filter { $0.1 >= standsApart && !out.workOn.contains($0.0) }.max { $0.1 < $1.1 }?.0
        return out
    }
}
