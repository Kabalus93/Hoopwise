import Foundation

// Lifted from Hoopwise/Views/Guide/GuideViews.swift (14 Dec 2026) so the
// native Mac app reads a Guide session the same way. Unchanged.

/// What a Guide session's plan is made of (2 Dec 2026): its place in the
/// pathway, the plan GuideFill makes for it, and which plan drill is which
/// ladder step — so the plan rows below can say so, instead of a second list.
struct GuideSessionContext {
    let ref: GuideSessionRef
    let pathway: Guide.Pathway
    let plan: GuideFill.Plan
    let programId: UUID?
    /// Plan drill id → the Guide place it fills.
    let byDrill: [UUID: GuideFill.Activity]

    @MainActor
    static func make(_ session: SessionEvent, programs: [Program]) -> GuideSessionContext? {
        guard let ref = session.curriculum.guide,
              let pathway = Guide.shared.pathway(age: ref.age, track: ref.track) else { return nil }
        let program = session.programId.flatMap { id in programs.first { $0.id == id } }
        // Only while the class still follows the Guide: after "Stop following"
        // a filled session kept its bar, had no Generate Plan and offered a
        // "next step" button that did nothing. Its plan stays as it is.
        guard program?.skillTargets?.guide != nil else { return nil }
        let state = program?.skillTargets?.guide?.state ?? GuideFill.ClassState()
        guard let plan = GuideFill.plan(pathway: pathway, phase: ref.phase, session: ref.session, state: state,
                                        library: ActivityLibrary.shared.items) else { return nil }
        var byDrill: [UUID: GuideFill.Activity] = [:]
        for a in plan.blocks.flatMap(\.activities) {
            if let key = a.key { byDrill[ActivityLibrary.drillId(forKey: key)] = a }
        }
        return GuideSessionContext(ref: ref, pathway: pathway, plan: plan, programId: session.programId, byDrill: byDrill)
    }

    var age: String { pathway.age }

    /// The ladder a technical activity climbs (every step the slot names).
    func ladder(_ a: GuideFill.Activity) -> [LibraryActivity] {
        guard let rung = a.rung, let slot = Guide.shared.slot(for: rung, age: age) else { return [] }
        let byKey = Dictionary(ActivityLibrary.shared.items.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        return GuideFill.ladder(slot, byKey: byKey)
    }

    /// Places with nothing in the library yet (shown on the bar; the plan
    /// below cannot show what does not exist).
    var empties: [GuideFill.Activity] { plan.blocks.flatMap(\.activities).filter(\.isEmpty) }

    /// Block 1's small game of the coach's choice, Block 3's teaching points.
    var lookFor: [GuideRung] { plan.blocks.first { $0.id == "game" }?.teachingPoints ?? [] }
}


extension GuideSessionContext {
    /// "U10 C · Phase 1 · Session 3 of 20" — the Guide bar's title.
    func headline(chinese zh: Bool) -> String {
        zh ? "按训练指南 · \(pathway.age) \(pathway.track)级 · 第 \(ref.phase) 阶段 · 第 \(ref.session)/\(plan.sessions) 节"
           : "Following the Guide · \(pathway.age) \(pathway.track) · Phase \(ref.phase) · Session \(ref.session) of \(plan.sessions)"
    }

    /// A plan drill's ladder step, "Ball handling and dribbling 3 · step 1 of
    /// 12" — technical activities only.
    @MainActor
    func stepLabel(for drillId: UUID, chinese zh: Bool) -> String? {
        guard let a = byDrill[drillId], a.role == "technical", let rung = a.rung else { return nil }
        let label = Guide.shared.rungLabel(rung, age: age, chinese: zh)
        let levels = a.seriesLevels ?? 1
        guard levels > 1 else { return label }
        return zh ? "\(label) · 第 \(a.seriesLevel ?? 1)/\(levels) 步" : "\(label) · step \(a.seriesLevel ?? 1) of \(levels)"
    }
}
