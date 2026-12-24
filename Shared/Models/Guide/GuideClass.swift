import Foundation

// MARK: - A class following the Guide (1 Dec 2026)
//
// Two small records, both inside JSON the app already syncs — no schema
// change:
//   · GuideClass rides the program's skill-targets JSON
//     (ProgramSkillTargets.guide): which pathway it follows, which phase it is
//     on, and the series level it has reached per rung (the coach raises it —
//     "a series climbs only when the coach says so").
//   · GuideSessionRef rides a session's curriculum (SessionCurriculum.guide):
//     which pathway, phase and session number its plan was filled from, and
//     the library keys the Guide put in, so the app can tell a plan the coach
//     changed (that change stays in the session) from one it may refill.
// Plans move on when a class is skipped (SessionPlanShift moves the whole
// curriculum, this ref with it), so a phase counts held sessions only.

struct GuideClass: Codable, Hashable {
    /// "U10"
    var age: String
    /// "C" | "B" | "A"
    var track: String
    /// 1…4
    var phase: Int = 1
    var startedAt: Date = Date()
    /// rung id → the series level the class has reached (1-based).
    var seriesLevel: [String: Int] = [:]
    /// Guide phase number ("3") → the class's phase record that IS it
    /// (GuidePhaseAlignment, 2 Dec 2026), so aligning again re-uses them.
    var phaseIds: [String: UUID]? = nil

    var guidePhaseIds: [Int: UUID] {
        Dictionary(uniqueKeysWithValues: (phaseIds ?? [:]).compactMap { k, v in Int(k).map { ($0, v) } })
    }

    var pathwayKey: String { "\(age)-\(track)" }
    var state: GuideFill.ClassState { GuideFill.ClassState(seriesLevel: seriesLevel) }
}

struct GuideSessionRef: Codable, Hashable {
    /// "U10-C"
    var pathway: String
    var phase: Int
    /// 1…20
    var session: Int
    /// The library keys the Guide filled in, block by block, in order.
    var warmupKeys: [String] = []
    var skillKeys: [String] = []
    var gameKeys: [String] = []
    /// The phase checks this session takes (GuideCheck raw values), first in
    /// Skills: put in by the Guide on a test day, or by the coach. Nil = none.
    var checkAreas: [String]? = nil
    /// true: the checks are there because the class was due its test (every
    /// 10 weeks, wherever it is in its phase — handoff, "Tests follow the
    /// calendar"); a refill works this out again. false: the coach took the
    /// checks out of this session, so the calendar does not put them back
    /// (the test moves to the next class). nil: neither.
    var calendarTest: Bool? = nil

    var age: String { String(pathway.split(separator: "-").first ?? "") }
    var track: String { String(pathway.split(separator: "-").last ?? "") }
}

extension GuideFill.Plan {
    /// The keys of each block's library activities, in order.
    var keys: (warmup: [String], skills: [String], game: [String]) {
        func k(_ id: String) -> [String] { blocks.first { $0.id == id }?.activities.compactMap(\.key) ?? [] }
        return (k("routine"), k("target"), k("game"))
    }

    /// The rules the Block 3 forms are played with.
    var rules: [String] {
        blocks.first { $0.id == "game" }?.activities.compactMap(\.rule) ?? []
    }
}

/// Writing a Guide plan into a session's curriculum, and telling whether the
/// coach has changed it since.
enum GuideCurriculum {
    /// `base` with the plan's three blocks in place: the library drills by
    /// their deterministic ids, the blocks' minutes, the Block 3 rules (kept
    /// once), and the ref. Plays, notes, results, coaches and other rules stay.
    static func applying(_ plan: GuideFill.Plan, pathway: Guide.Pathway, to base: SessionCurriculum,
                         calendarTest: Bool = false,
                         drills: GuidePhaseGrid.SessionDrills? = nil) -> SessionCurriculum {
        var c = base
        let keys = plan.keys
        let warmupIds = drills?.warmup ?? keys.warmup.map(ActivityLibrary.drillId(forKey:))
        let skillIds = drills?.skills ?? keys.skills.map(ActivityLibrary.drillId(forKey:))
        let gameIds = drills?.game ?? keys.game.map(ActivityLibrary.drillId(forKey:))
        let warmupKeys = drills?.warmupKeys ?? keys.warmup
        let skillKeys = drills?.skillKeys ?? keys.skills
        let gameKeys = drills?.gameKeys ?? keys.game
        c.warmupDrillIds = warmupIds
        // Checks the coach put in on this same session stay through a refill.
        let kept: [String] = {
            guard let ref = base.guide, ref.phase == plan.phase, ref.session == plan.session,
                  ref.calendarTest != true else { return [] }
            return ref.checkAreas ?? []
        }()
        let declined = base.guide.map { $0.phase == plan.phase && $0.session == plan.session && $0.calendarTest == false } ?? false
        let due: [String] = calendarTest && !declined
            ? (pathway.phases.first { $0.phase == plan.phase }.map { GuideCheck.rungs(for: $0).map(\.area) } ?? [])
            : []
        let areas = orderedChecks(plan.checks.map(\.area) + kept + due)
        c.skillDrillIds = checkIds(areas) + skillIds
        c.gameDrillIds = gameIds
        for block in plan.blocks {
            switch block.id {
            case "routine": c.warmupMinutes = block.minutes
            case "target": c.skillsMinutes = block.minutes
            default: c.gameMinutes = block.minutes
            }
        }
        // Rules the Guide put in before go; this plan's go in once.
        let previous = Set(base.guide.map { _ in guideRuleTexts(base) } ?? [])
        c.rules.removeAll { previous.contains($0.text) && $0.libraryKey == nil }
        for text in plan.rules where !c.rules.contains(where: { $0.text == text }) {
            c.rules.append(SessionRule(text: text))
        }
        c.rules = GuidePhaseGrid.applying(drills?.ruleChanges ?? [], to: c.rules)
        c.guide = GuideSessionRef(pathway: pathway.age + "-" + pathway.track, phase: plan.phase, session: plan.session,
                                  warmupKeys: warmupKeys, skillKeys: skillKeys, gameKeys: gameKeys,
                                  checkAreas: areas.isEmpty ? nil : areas,
                                  calendarTest: declined ? false : (calendarTest && !due.isEmpty ? true : nil))
        return c
    }

    /// A stored key is a library key, or a drill id when the grid put a personal or written drill there.
    static func drillId(forStored key: String) -> UUID {
        UUID(uuidString: key) ?? ActivityLibrary.drillId(forKey: key)
    }

    /// Check areas once each, in the checks' order, measured areas only.
    static func orderedChecks(_ areas: [String]) -> [String] {
        let set = Set(areas)
        return GuideCheck.allCases.map(\.rawValue).filter(set.contains)
    }

    /// The check drills' ids for these areas.
    static func checkIds(_ areas: [String]) -> [UUID] {
        orderedChecks(areas).compactMap(GuideCheck.init(rawValue:)).map(\.drillId)
    }

    /// `c` with the phase checks in (first in Skills) or out — every check
    /// drill leaves both blocks first, so they are never doubled.
    static func settingChecks(_ on: Bool, in c: SessionCurriculum) -> SessionCurriculum? {
        guard var ref = c.guide,
              let pathway = Guide.shared.pathway(age: ref.age, track: ref.track),
              let phase = pathway.phases.first(where: { $0.phase == ref.phase }) else { return nil }
        var out = c
        let all = Set(GuideCheck.allCases.map(\.drillId))
        out.warmupDrillIds.removeAll(where: all.contains)
        out.skillDrillIds.removeAll(where: all.contains)
        let areas = on ? orderedChecks(GuideCheck.rungs(for: phase).map(\.area)) : []
        out.skillDrillIds = checkIds(areas) + out.skillDrillIds
        ref.checkAreas = areas.isEmpty ? nil : areas
        // The coach decided: put in = theirs (kept through refills); taken out
        // = the calendar does not put them back on this session.
        ref.calendarTest = on ? nil : false
        out.guide = ref
        return out
    }

    /// The rule texts a Guide fill writes (Block 3 forms' rules of its phase).
    private static func guideRuleTexts(_ c: SessionCurriculum) -> [String] {
        guard let ref = c.guide,
              let pathway = Guide.shared.pathway(age: ref.age, track: ref.track),
              let phase = pathway.phases.first(where: { $0.phase == ref.phase }) else { return [] }
        return phase.game.forms.compactMap(\.rule)
    }

    /// The plan is still what the Guide put there (no drill added, removed or
    /// moved by the coach), so a refill may replace it.
    static func isUntouched(_ c: SessionCurriculum) -> Bool {
        guard let ref = c.guide else { return false }
        return c.warmupDrillIds == ref.warmupKeys.map(drillId(forStored:))
            && c.skillDrillIds == checkIds(ref.checkAreas ?? []) + ref.skillKeys.map(drillId(forStored:))
            && c.gameDrillIds == ref.gameKeys.map(drillId(forStored:))
    }

    /// Which sessions a phase fills: the program's upcoming classes that can
    /// still be planned (scheduled, not skipped or cancelled, not over yet),
    /// in date order, numbered from `firstNumber`, at most up to the phase's
    /// last session.
    static func assign(sessions: [SessionEvent], programId: UUID, firstNumber: Int,
                       total: Int = Guide.shared.ages.sessionsPerPhase, now: Date = Date()) -> [(SessionEvent, Int)] {
        let upcoming = sessions
            .filter { $0.programId == programId && $0.status == .scheduled
                && !SessionLifecycle.didNotHappen($0) && $0.endTime > now }
            .sorted { $0.startTime < $1.startTime }
        let room = max(0, total - firstNumber + 1)
        return Array(upcoming.prefix(room)).enumerated().map { ($0.element, firstNumber + $0.offset) }
    }

    /// When the class was last tested: the latest held session of the program
    /// that took the phase checks, else when it started following the Guide.
    static func lastTest(sessions: [SessionEvent], programId: UUID, startedAt: Date, now: Date = Date()) -> Date {
        sessions
            .filter { $0.programId == programId && !SessionLifecycle.didNotHappen($0)
                && ($0.status == .completed || $0.status == .inProgress || $0.endTime <= now)
                && !($0.curriculum.guide?.checkAreas ?? []).isEmpty }
            .map(\.startTime)
            .max() ?? startedAt
    }

    /// Which of `upcoming` (date order) are due their test: the first session
    /// at least `weeks` after the last test, then every `weeks` after that one.
    /// A session that tests anyway (`testsAnyway`: a pathway's entry or exit
    /// test, or checks the coach put in) restarts the clock.
    /// A session where the coach took the checks out (`declined`) is passed
    /// over: the test falls to the next class.
    static func calendarTests(upcoming: [SessionEvent], lastTest: Date, weeks: Int,
                              testsAnyway: (SessionEvent) -> Bool,
                              declined: (SessionEvent) -> Bool = { _ in false }) -> Set<UUID> {
        var due = lastTest.addingTimeInterval(TimeInterval(weeks) * 7 * 86_400)
        var out = Set<UUID>()
        for s in upcoming.sorted(by: { $0.startTime < $1.startTime }) {
            if declined(s) { continue }
            if testsAnyway(s) {
                due = s.startTime.addingTimeInterval(TimeInterval(weeks) * 7 * 86_400)
            } else if s.startTime >= due {
                out.insert(s.id)
                due = s.startTime.addingTimeInterval(TimeInterval(weeks) * 7 * 86_400)
            }
        }
        return out
    }

    /// The highest session number of `phase` the class has already HELD
    /// (completed, or in the past and not skipped), 0 when none.
    static func heldCount(sessions: [SessionEvent], programId: UUID, pathway: String, phase: Int, now: Date = Date()) -> Int {
        sessions
            .filter { $0.programId == programId && !SessionLifecycle.didNotHappen($0)
                && ($0.status == .completed || $0.status == .inProgress || $0.endTime <= now) }
            .compactMap { s -> Int? in
                guard let ref = s.curriculum.guide, ref.pathway == pathway, ref.phase == phase else { return nil }
                return ref.session
            }
            .max() ?? 0
    }
}
