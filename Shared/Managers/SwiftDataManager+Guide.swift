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
                     replacePlanned: Bool, alignPhases: Bool = true, now: Date = Date()) -> GuideFillResult {
        guard var program = programs.first(where: { $0.id == programId }),
              Guide.shared.pathway(age: age, track: track) != nil else { return GuideFillResult() }
        var targets = program.skillTargets ?? ProgramSkillTargets()
        var guide = targets.guide ?? GuideClass(age: age, track: track)
        if guide.age != age || guide.track != track { guide = GuideClass(age: age, track: track) }
        if guide.phase != phase { guide.phase = phase }
        targets.guide = guide
        program.skillTargets = targets
        updateProgram(program)
        // A class on the Guide has no cycle to plan.
        CyclePlanner.cancelReminder(programId: programId)
        if alignPhases { alignGuidePhases(programId: programId, now: now) }
        return fillGuideSessions(programId: programId, replacePlanned: replacePlanned, now: now)
    }

    /// Fills the class's upcoming sessions: the rest of its current phase,
    /// then the next phases, 20 sessions each (2 Dec 2026 — it filled the
    /// current phase only). A session already filled by the Guide and
    /// untouched is refilled (a raised step reaches it); a session the coach
    /// planned or changed is kept unless `replacePlanned`. The class moves to
    /// its next phase by itself once 20 sessions of the current one were held.
    @discardableResult
    func fillGuideSessions(programId: UUID, replacePlanned: Bool = false, now: Date = Date()) -> GuideFillResult {
        guard var program = programs.first(where: { $0.id == programId }),
              var guide = program.skillTargets?.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) else { return GuideFillResult() }
        let library = ActivityLibrary.shared.items
        let total = Guide.shared.ages.sessionsPerPhase
        var held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: programId,
                                             pathway: guide.pathwayKey, phase: guide.phase, now: now)
        // A finished phase hands over to the next.
        if held >= total, guide.phase < pathway.phases.count {
            guide.phase += 1
            var targets = program.skillTargets ?? ProgramSkillTargets()
            targets.guide = guide
            program.skillTargets = targets
            updateProgram(program)
            held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: programId,
                                             pathway: guide.pathwayKey, phase: guide.phase, now: now)
        }
        let upcoming = sessionEvents.filter { $0.programId == programId && GuidePhaseAlignment.isUpcoming($0, now: now) }
        let assigned = GuidePhaseAlignment.schedule(upcoming: upcoming, startPhase: guide.phase, heldInStartPhase: held)
        var result = GuideFillResult()
        result.missingSessions = max(0, total - held - assigned.filter { $0.phase == guide.phase }.count)
        // Tests follow the calendar: every 10 weeks, wherever the class is in
        // its phase. A pathway's own test day, or checks the coach put in,
        // restart the clock.
        let place = Dictionary(assigned.map { ($0.session.id, ($0.phase, $0.number)) }, uniquingKeysWith: { a, _ in a })
        let calendar = GuideCurriculum.calendarTests(
            upcoming: assigned.map(\.session),
            lastTest: GuideCurriculum.lastTest(sessions: sessionEvents, programId: programId,
                                               startedAt: guide.startedAt, now: now),
            weeks: Guide.shared.checks.testEveryWeeks,
            testsAnyway: { s in
                if let (p, n) = place[s.id], let ph = pathway.phases.first(where: { $0.phase == p }),
                   (n == 1 && ph.entryTest == true) || (n == total && ph.exitTest == true) { return true }
                guard let ref = s.curriculum.guide, ref.calendarTest == nil else { return false }
                return !(ref.checkAreas ?? []).isEmpty
            },
            declined: { $0.curriculum.guide?.calendarTest == false })
        for (session, phase, number) in assigned {
            guard var stored = sessionEvents.first(where: { $0.id == session.id }) else { continue }
            let c = stored.curriculum
            let mayWrite = replacePlanned || c.totalDrillCount == 0 || GuideCurriculum.isUntouched(c)
            guard mayWrite else { result.keptPlanned += 1; continue }
            guard let plan = GuideFill.plan(pathway: pathway, phase: phase, session: number,
                                            state: guide.state, library: library) else { continue }
            let resolved = GuidePhaseGrid.sessionDrills(pathway: pathway, phase: phase, session: number,
                                                        state: guide.state, programId: programId,
                                                        library: library, coachDrills: drills)
            let next = GuideCurriculum.applying(plan, pathway: pathway, to: c,
                                                calendarTest: calendar.contains(session.id),
                                                drills: resolved)
            result.emptyPlaces += plan.emptyCount
            guard next != c else { result.filled += 1; continue }
            stored.curriculum = next
            updateSessionEvent(stored)
            result.filled += 1
        }
        return result
    }

    /// The class's phases follow the Guide (2 Dec 2026): what was held stays,
    /// the phase in progress ends on its last held session, upcoming phases
    /// are replaced by the Guide's over the upcoming sessions. Sessions are
    /// never deleted — they move into the new phases' windows.
    @discardableResult
    func alignGuidePhases(programId: UUID, now: Date = Date()) -> GuidePhaseAlignment.Plan {
        guard var program = programs.first(where: { $0.id == programId }),
              var targets = program.skillTargets, var guide = targets.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) else { return .init() }
        let held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: programId,
                                             pathway: guide.pathwayKey, phase: guide.phase, now: now)
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let plan = GuidePhaseAlignment.plan(programId: programId, phases: microCycles, sessions: sessionEvents,
                                            pathway: pathway, startPhase: guide.phase, heldInStartPhase: held,
                                            existingGuideIds: guide.guidePhaseIds, chinese: zh, now: now)
        for p in plan.remove { deleteMicroCycle(p) }
        for p in plan.update + plan.reuse { updateMicroCycle(p) }
        for p in plan.create { addMicroCycle(p) }
        for (id, place) in plan.sessions {
            guard var s = sessionEvents.first(where: { $0.id == id }), s.microCycleId != place.microId else { continue }
            s.microCycleId = place.microId
            updateSessionEvent(s)
        }
        guide.phaseIds = Dictionary(uniqueKeysWithValues: plan.guidePhaseIds.map { (String($0.key), $0.value) })
        targets.guide = guide
        program.skillTargets = targets
        updateProgram(program)
        // Old phases kept their numbers and the Guide's were numbered after
        // their count (1, 3, 5, 6, 6, 7, 7): number them all oldest first.
        normalizePhaseNumbers(programId: programId)
        return plan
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
