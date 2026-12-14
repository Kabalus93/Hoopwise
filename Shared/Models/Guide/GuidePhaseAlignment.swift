import Foundation

// MARK: - A class's phases follow the Guide (2 Dec 2026)
//
// Luther: "I toggle on follow the guide and the phases did not change … shouldn't
// the phases be reorganized, renamed? adding or removing while keeping
// pre-existing data of sessions within them intact (this is important that
// previous data is not lost)."
//
// The app's phases (MicroCycle) are dated windows; a session belongs to the
// phase whose window holds its date (PhaseAssignment). The Guide's phases are
// 20 HELD sessions each. Aligning them, per class:
//   · a phase holding any session that was held stays EXACTLY as it is, except
//     that the one in progress ends on its last held session's day;
//   · upcoming phases with nothing held are removed (only the phase record —
//     sessions are never deleted; they move into the new windows);
//   · the Guide's phases, from the class's phase to 4, are laid over the
//     upcoming scheduled sessions, 20 a phase (fewer for the current phase,
//     less what it already held), named after the Guide's purposes; a Guide
//     phase with no session on the calendar yet has no dates;
//   · the class remembers which phases are the Guide's (GuideClass.phaseIds),
//     so aligning again re-uses them instead of piling up new ones.
// Pure: the writer is SwiftDataManager.alignGuidePhases.

enum GuidePhaseAlignment {

    struct Plan {
        /// Kept phases whose window changes (the one in progress, shortened).
        var update: [MicroCycle] = []
        /// Phases to remove (no held session in them).
        var remove: [MicroCycle] = []
        /// Guide phases to add (new records).
        var create: [MicroCycle] = []
        /// Guide phases re-used (records that already were the class's Guide phases).
        var reuse: [MicroCycle] = []
        /// Guide phase number → its MicroCycle id.
        var guidePhaseIds: [Int: UUID] = [:]
        /// Upcoming session → its Guide phase, session number and phase record.
        var sessions: [UUID: (phase: Int, number: Int, microId: UUID)] = [:]
        /// Phases kept as they were (for the report).
        var kept: [MicroCycle] = []

        var changesAnything: Bool { !update.isEmpty || !remove.isEmpty || !create.isEmpty || !reuse.isEmpty }
    }

    /// Held = happened and is over (or running). Upcoming = can still be planned.
    static func isHeld(_ s: SessionEvent, now: Date) -> Bool {
        !SessionLifecycle.didNotHappen(s) && (s.status == .completed || s.status == .inProgress || s.endTime <= now)
    }

    static func isUpcoming(_ s: SessionEvent, now: Date) -> Bool {
        s.status == .scheduled && !SessionLifecycle.didNotHappen(s) && s.endTime > now
    }

    /// Upcoming sessions shared out over the Guide's phases from `startPhase`:
    /// the first takes `20 − heldInStartPhase`, each later one 20.
    static func schedule(upcoming: [SessionEvent], startPhase: Int, heldInStartPhase: Int,
                         phases: Int = 4, perPhase: Int = Guide.shared.ages.sessionsPerPhase)
        -> [(session: SessionEvent, phase: Int, number: Int)] {
        var out: [(SessionEvent, Int, Int)] = []
        var queue = upcoming.sorted { $0.startTime < $1.startTime }[...]
        var phase = startPhase
        var number = heldInStartPhase + 1
        while phase <= phases, let s = queue.first {
            if number > perPhase { phase += 1; number = 1; continue }
            out.append((s, phase, number))
            queue = queue.dropFirst()
            number += 1
        }
        return out
    }

    static func plan(programId: UUID, phases allPhases: [MicroCycle], sessions allSessions: [SessionEvent],
                     pathway: Guide.Pathway, startPhase: Int, heldInStartPhase: Int,
                     existingGuideIds: [Int: UUID], chinese: Bool = false,
                     now: Date = Date(), calendar: Calendar = .current) -> Plan {
        var plan = Plan()
        let phases = allPhases.filter { $0.programId == programId }.sorted { $0.phaseNumber < $1.phaseNumber }
        let sessions = allSessions.filter { $0.programId == programId }
        let held = sessions.filter { isHeld($0, now: now) }
        let upcoming = sessions.filter { isUpcoming($0, now: now) }.sorted { $0.startTime < $1.startTime }
        let guideIds = Set(existingGuideIds.values)

        func inWindow(_ s: SessionEvent, _ p: MicroCycle) -> Bool {
            guard let a = p.startDate, let b = p.endDate else { return false }
            return SessionIntegrity.phaseWindow(start: a, end: b, contains: s.startTime, calendar: calendar)
        }
        func heldIn(_ p: MicroCycle) -> [SessionEvent] {
            held.filter { $0.microCycleId == p.id || ($0.microCycleId == nil && inWindow($0, p)) }
        }

        // 1. Keep what was held; shorten the phase in progress; free the rest.
        var reusable: [Int: MicroCycle] = [:]
        var kept: [MicroCycle] = []
        for p in phases {
            let h = heldIn(p)
            // The class's own Guide phases from its current one on are
            // re-used (the current one keeps its held sessions and start).
            if guideIds.contains(p.id), let n = existingGuideIds.first(where: { $0.value == p.id })?.key, n >= startPhase {
                reusable[n] = p
                continue
            }
            if h.isEmpty {
                plan.remove.append(p)
                continue
            }
            kept.append(p)
            // The phase in progress ends on its last held session's day when
            // upcoming sessions still fall in its window.
            if let last = h.map(\.startTime).max(), upcoming.contains(where: { inWindow($0, p) }) {
                var q = p
                q.endDate = calendar.startOfDay(for: last)
                if let start = q.startDate {
                    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                                       to: calendar.startOfDay(for: last)).day ?? 0
                    q.durationWeeks = max(1, Int((Double(days + 1) / 7).rounded(.up)))
                }
                q.updatedAt = now
                plan.update.append(q)
            } else {
                plan.kept.append(p)
            }
        }

        // 2. The Guide's phases over the upcoming sessions.
        let assigned = schedule(upcoming: upcoming, startPhase: startPhase, heldInStartPhase: heldInStartPhase)
        let byPhase = Dictionary(grouping: assigned, by: \.phase)
        var number = kept.count
        for gp in pathway.phases where gp.phase >= startPhase {
            number += 1
            let slice = (byPhase[gp.phase] ?? []).sorted { $0.session.startTime < $1.session.startTime }
            var start = slice.first.map { calendar.startOfDay(for: $0.session.startTime) }
            var end = slice.last.map { calendar.startOfDay(for: $0.session.startTime) }
            // A re-used Guide phase already under way keeps its start and its
            // held sessions inside its window.
            if let r = reusable[gp.phase], let lastHeld = heldIn(r).map(\.startTime).max() {
                if let rs = r.startDate { start = min(calendar.startOfDay(for: rs), start ?? rs) }
                end = max(end ?? calendar.startOfDay(for: lastHeld), calendar.startOfDay(for: lastHeld))
            }
            let weeks: Int = {
                guard let start, let end else { return 2 }
                let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
                return max(1, Int((Double(days + 1) / 7).rounded(.up)))
            }()
            var record = reusable[gp.phase] ?? MicroCycle(programId: programId, phaseNumber: number, title: "")
            record.phaseNumber = number
            record.title = gp.purpose(chinese: chinese)
            record.description = (chinese ? "训练指南 \(pathway.age) \(pathway.track)级 · 第 \(gp.phase)/\(pathway.phases.count) 阶段"
                                          : "Guide \(pathway.age) \(pathway.track) · phase \(gp.phase) of \(pathway.phases.count)")
                + (slice.isEmpty ? (chinese ? "（日历上还没有课）" : " (no sessions on the calendar yet)") : "")
            record.focus = focus(for: gp)
            record.objectives = gp.checks(chinese: chinese)
            record.startDate = start
            record.endDate = end
            record.durationWeeks = weeks
            record.updatedAt = now
            if reusable[gp.phase] != nil { plan.reuse.append(record) } else { plan.create.append(record) }
            plan.guidePhaseIds[gp.phase] = record.id
            for a in slice { plan.sessions[a.session.id] = (a.phase, a.number, record.id) }
        }
        // Guide phases re-used from an earlier alignment that this one no
        // longer needs (a later start) are removed.
        for (n, p) in reusable where plan.guidePhaseIds[n] != p.id { plan.remove.append(p) }
        return plan
    }

    /// The app's focus areas a Guide phase works on (from its rungs' areas).
    static func focus(for phase: Guide.Phase) -> [TrainingFocus] {
        let areas = Set(Guide.shared.rungs(in: phase).map(\.area))
        var out: [TrainingFocus] = []
        if areas.contains("ballHandling") { out.append(.ballHandling) }
        if areas.contains("passing") { out.append(.passing) }
        if areas.contains("shooting") { out.append(.shooting) }
        if areas.contains("teamDefence") || areas.contains("rebounding") { out.append(.defense) }
        if areas.contains("teamOffence") || areas.contains("screening") { out.append(.teamPlay) }
        if areas.contains("footwork") { out.append(.conditioning) }
        return out
    }
}
