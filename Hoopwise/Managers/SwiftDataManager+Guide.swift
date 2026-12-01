import Foundation

// MARK: - The Guide's writers (1 Dec 2026)
//
// A class follows a pathway (ProgramSkillTargets.guide) and its upcoming
// sessions are filled from GuideFill, one Guide session number each, in date
// order. Every session write goes through updateSessionEvent on the STORED
// session (live fields kept); the program through updateProgram. A plan the
// coach changed is never overwritten by a refill.
extension SwiftDataManager {

    struct GuideFillResult: Equatable {
        var filled = 0
        /// Sessions that already had a plan and were left as they were.
        var keptPlanned = 0
        /// Places in the filled plans with nothing in the library yet.
        var emptyPlaces = 0
        /// Upcoming classes the phase still needs (20 minus held minus filled).
        var missingSessions = 0
    }

    /// The class starts (or moves to) `phase` of the pathway and its upcoming
    /// sessions are filled. `replacePlanned` replaces plans already there.
    @discardableResult
    func followGuide(programId: UUID, age: String, track: String, phase: Int,
                     replacePlanned: Bool, now: Date = Date()) -> GuideFillResult {
        guard var program = programs.first(where: { $0.id == programId }),
              Guide.shared.pathway(age: age, track: track) != nil else { return GuideFillResult() }
        var targets = program.skillTargets ?? ProgramSkillTargets()
        var guide = targets.guide ?? GuideClass(age: age, track: track)
        if guide.age != age || guide.track != track { guide = GuideClass(age: age, track: track) }
        if guide.phase != phase { guide.phase = phase }
        targets.guide = guide
        program.skillTargets = targets
        updateProgram(program)
        return fillGuideSessions(programId: programId, replacePlanned: replacePlanned, now: now)
    }

    /// Fills the class's upcoming sessions of its current phase. A session
    /// already filled by the Guide and untouched is refilled (a raised series
    /// level reaches it); a session the coach planned or changed is kept
    /// unless `replacePlanned`.
    @discardableResult
    func fillGuideSessions(programId: UUID, replacePlanned: Bool = false, now: Date = Date()) -> GuideFillResult {
        guard let program = programs.first(where: { $0.id == programId }),
              let guide = program.skillTargets?.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) else { return GuideFillResult() }
        let library = ActivityLibrary.shared.items
        let held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: programId,
                                             pathway: guide.pathwayKey, phase: guide.phase, now: now)
        let assigned = GuideCurriculum.assign(sessions: sessionEvents, programId: programId,
                                              firstNumber: held + 1, now: now)
        var result = GuideFillResult()
        result.missingSessions = max(0, Guide.shared.ages.sessionsPerPhase - held - assigned.count)
        // Tests follow the calendar: every 10 weeks, wherever the class is in
        // its phase. A pathway's own test day, or checks the coach put in,
        // restart the clock.
        let numbers = Dictionary(assigned.map { ($0.0.id, $0.1) }, uniquingKeysWith: { a, _ in a })
        let phase = pathway.phases.first { $0.phase == guide.phase }
        let calendar = GuideCurriculum.calendarTests(
            upcoming: assigned.map(\.0),
            lastTest: GuideCurriculum.lastTest(sessions: sessionEvents, programId: programId,
                                               startedAt: guide.startedAt, now: now),
            weeks: Guide.shared.checks.testEveryWeeks,
            testsAnyway: { s in
                let n = numbers[s.id] ?? 0
                if (n == 1 && phase?.entryTest == true) || (n == Guide.shared.ages.sessionsPerPhase && phase?.exitTest == true) { return true }
                guard let ref = s.curriculum.guide, ref.calendarTest == nil else { return false }
                return !(ref.checkAreas ?? []).isEmpty
            },
            declined: { $0.curriculum.guide?.calendarTest == false })
        for (session, number) in assigned {
            guard var stored = sessionEvents.first(where: { $0.id == session.id }) else { continue }
            let c = stored.curriculum
            let mayWrite = replacePlanned || c.totalDrillCount == 0 || GuideCurriculum.isUntouched(c)
            guard mayWrite else { result.keptPlanned += 1; continue }
            guard let plan = GuideFill.plan(pathway: pathway, phase: guide.phase, session: number,
                                            state: guide.state, library: library) else { continue }
            let next = GuideCurriculum.applying(plan, pathway: pathway, to: c,
                                                calendarTest: calendar.contains(session.id))
            result.emptyPlaces += plan.emptyCount
            guard next != c else { result.filled += 1; continue }
            stored.curriculum = next
            updateSessionEvent(stored)
            result.filled += 1
        }
        return result
    }

    /// The group is ready: the rung's series moves up (or back) one level, and
    /// the class's untouched upcoming Guide sessions follow.
    func moveGuideSeries(programId: UUID, rung: GuideRung, by step: Int, levels: Int) {
        guard var program = programs.first(where: { $0.id == programId }),
              var targets = program.skillTargets, var guide = targets.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track),
              let phase = pathway.phases.first(where: { $0.phase == guide.phase }) else { return }
        // The level is kept for every rung its slot teaches together.
        let slotRungs = Guide.shared.slot(for: rung, age: guide.age)?.rungs ?? [rung.id]
        let start = phase.routine.first { $0.rungs.contains(rung.id) }?.from == "top" ? levels : 1
        let current = slotRungs.compactMap { guide.seriesLevel[$0] }.first ?? start
        let next = min(max(current + step, 1), max(levels, 1))
        guard next != current else { return }
        for r in slotRungs { guide.seriesLevel[r] = next }
        targets.guide = guide
        program.skillTargets = targets
        updateProgram(program)
        fillGuideSessions(programId: programId)
    }

    /// The phase checks into this Guide session (first in Skills) or out.
    /// They are tracked drills, so each athlete's results are logged on the
    /// session's plan and kept on the athlete.
    func setGuideChecks(sessionId: UUID, on: Bool) {
        guard var stored = sessionEvents.first(where: { $0.id == sessionId }),
              let next = GuideCurriculum.settingChecks(on, in: stored.curriculum),
              next != stored.curriculum else { return }
        stored.curriculum = next
        updateSessionEvent(stored)
    }

    /// THE writer of a session's Guide ratings (live data: whole-session saves
    /// keep the stored ones). No revision — a rating is one tap.
    func setGuideRatings(sessionId: UUID, ratings: [GuideRating]) {
        guard let stored = sessionEvents.first(where: { $0.id == sessionId }),
              stored.curriculum.guideRatings != ratings else { return }
        setGuideRatingsField(sessionId: sessionId, ratings: ratings)
    }

    /// The class stops following the Guide. Plans already filled stay.
    func stopGuide(programId: UUID) {
        guard var program = programs.first(where: { $0.id == programId }),
              var targets = program.skillTargets, targets.guide != nil else { return }
        targets.guide = nil
        program.skillTargets = targets
        updateProgram(program)
    }
}
