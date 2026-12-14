import Foundation

// Generate Plan for one session (lifted from the iPhone session page, 14 Dec
// 2026, so both apps build and keep a plan the same way).
extension SwiftDataManager {
    /// What the plan engine reads for `session`: the class, its phase, who is
    /// expected and every earlier session of the class.
    func planContext(for session: SessionEvent) -> DrillPlanGenerator.Context {
        let ids = SessionRoster.ids(of: session, programs: cachedPrograms)
        let enrolled = cachedStudents.filter { ids.contains($0.id) }
        let history = session.programId.map { pid in sessionEvents.filter { $0.programId == pid && $0.id != session.id } } ?? []
        return DrillPlanGenerator.Context(
            session: session,
            program: session.programId.flatMap { id in cachedPrograms.first { $0.id == id } },
            phase: session.microCycleId.flatMap { id in cachedMicroCycles.first { $0.id == id } },
            enrolledStudents: enrolled,
            players: enrolled.compactMap { player(for: $0.id) },
            allDrills: drills,
            programHistory: history)
    }

    /// The generated plan with everything that is not part of a generated
    /// plan kept: the coach's notes, plays, rules, coaches, team, game plan,
    /// prep, bonus, tracked drills and their results, Guide ratings, clips.
    func mergingGenerated(_ generated: SessionCurriculum, into current: SessionCurriculum) -> SessionCurriculum {
        var merged = generated
        if let notes = current.notes, !notes.isEmpty { merged.notes = notes }
        merged.plays = current.plays
        merged.rules = current.rules
        merged.coachIds = current.coachIds
        merged.teamId = current.teamId
        merged.gamePlan = current.gamePlan
        merged.prep = current.prep
        merged.bonus = current.bonus
        let tracked = Set(ShootingDrill.allCases.map(\.drillId)).union(drills.filter { $0.tracking != nil }.map(\.id))
        for id in current.warmupDrillIds where tracked.contains(id) && !merged.warmupDrillIds.contains(id) {
            merged.warmupDrillIds.append(id)
        }
        for id in current.skillDrillIds where tracked.contains(id) && !merged.skillDrillIds.contains(id) {
            merged.skillDrillIds.append(id)
        }
        merged.shooting = current.shooting
        merged.tracked = current.tracked
        merged.guideRatings = current.guideRatings
        merged.clips = current.clips
        return merged
    }

    /// Generates and saves the plan of the STORED session; returns why it
    /// looks as it does (nil when the session is gone).
    @discardableResult
    func generatePlan(sessionId: UUID, options: DrillPlanGenerator.Options = .init()) -> DrillPlanGenerator.PlanRationale? {
        guard var session = sessionEvents.first(where: { $0.id == sessionId }) else { return nil }
        let result = DrillPlanGenerator.generatePlan(in: planContext(for: session), options: options)
        session.curriculum = mergingGenerated(result.curriculum, into: session.curriculum)
        updateSessionEvent(session, keepLiveFields: true)
        return result.rationale
    }
}

/// What a session's plan works on against what its class needs — the inputs
/// the iPhone's plan dashboard reads (phase focus unless the Guide plans it,
/// the class's skill targets, a team practice's focus-play skills, the
/// expected group's weak ratings).
struct PlanBalance {
    let minutes: [DrillAttribute: Double]
    let target: [DrillAttribute: Double]?
    /// The group's weakest rated skill (average ≤ 5), if any.
    let weakest: (axis: DrillAttribute, average: Double)?
}

extension SwiftDataManager {
    func planBalance(for session: SessionEvent) -> PlanBalance {
        let program = session.programId.flatMap { id in cachedPrograms.first { $0.id == id } }
        let phase = session.microCycleId.flatMap { id in cachedMicroCycles.first { $0.id == id } }
        let followsGuide = session.curriculum.guide != nil && program?.skillTargets?.guide != nil
        let teamSkills: [String] = {
            guard let teamId = session.curriculum.teamId, let team = teams.first(where: { $0.id == teamId }) else { return [] }
            return team.playbook.skills(in: team.playbook.focusPlays)
        }()
        let expected = AttendanceMath.expectedIds(of: session, programs: cachedPrograms)
            .compactMap { id in cachedStudents.first { $0.id == id } }
        let ratings = DrillPlanGenerator.groupRatings(students: expected, players: players)
        let minutes = PlanCoverage.minutes(of: session.curriculum, drills: drills,
                                           playProfile: { PlanCoverage.playProfile($0, teams: self.teams) })
        let target = PlanCoverage.target(phaseFocus: followsGuide ? [] : (phase?.focus ?? []),
                                         skillTargets: program?.skillTargets, teamSkills: teamSkills,
                                         groupRatings: ratings)
        let weak = PlanCoverage.groupWeakness(ratings).keys.min { (ratings[$0] ?? 0) < (ratings[$1] ?? 0) }
        return PlanBalance(minutes: minutes, target: target, weakest: weak.map { ($0, ratings[$0] ?? 0) })
    }
}
