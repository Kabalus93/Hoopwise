import Foundation
import SwiftData
import Combine

// MARK: - Phase grid edits (22 Dec 2026 — Models/Guide/GuidePhaseGridEdits.swift)
//
// One SDDrillMedia row (kind "guidePhaseGrid", no drill). Read into
// GuidePhaseGridEditStore at launch and after every sync refresh.
// `setGuidePhaseGridEdit` is THE writer. The Mac window keeps a draft and
// calls `commitGuidePhaseGrid` on Save, which writes every Guide session of
// that phase, past and future. Skipped and cancelled stay. A hand-changed
// session is left alone unless this is a class-level edit of that session.
extension SwiftDataManager {

    private func guidePhaseGridRows() -> [SDDrillMedia] {
        let kind = GuidePhaseGridEdits.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    func loadGuidePhaseGridEdits() {
        let records = guidePhaseGridRows().compactMap { GuidePhaseGridEdits.decode(caption: $0.caption) }
        let edits = GuidePhaseGridEdits.merged(records)
        let shape = records.last?.shape ?? GuidePhaseGridShape()
        guard edits != GuidePhaseGridEditStore.shared.edits || shape != GuidePhaseGridEditStore.shared.shape else { return }
        GuidePhaseGridEditStore.shared.set(edits: edits, shape: shape)
        objectWillChange.send()
    }

    /// THE writer. `programId` nil = Guide-level (every class on that age and
    /// level); set = this class only. `through` is the box end. A drill with
    /// its own `through` covers only those sessions. `.guide` puts the place back.
    func setGuidePhaseGridEdit(age: String, track: String, phase: Int, session: Int, stage: String,
                               programId: UUID?, replacement: GuidePhaseGridReplacement,
                               through: Int? = nil, apply: Bool = true) {
        var r = replacement
        r.editedAt = Date()
        let limit = GuidePhaseGrid.sessionCount(age: age, track: track)
        let end = min(max(through ?? (r.through == 0 ? session : r.through), session), limit)
        r.through = end
        func place(_ n: Int) -> String {
            programId.map {
                GuidePhaseGridEdits.classPlace(programId: $0, age: age, track: track, phase: phase, session: n, stage: stage)
            } ?? GuidePhaseGridEdits.guidePlace(age: age, track: track, phase: phase, session: n, stage: stage)
        }
        let stored = GuidePhaseGridEditStore.shared.edits
        let previousEnd: Int = {
            if let hit = GuidePhaseGridEdits.covering(stored, placeFor: place, session: session), hit.start == session {
                return max(hit.edit.through, session)
            }
            if let own = stored[place(session)], own.changes { return max(own.through, session) }
            return session
        }()
        let previous = stored[place(session)]
        persistPhaseGrid { edits in
            edits[place(session)] = r
            // Older copies wrote the same stretch onto every later column.
            // A shortened stretch still clears those copies.
            if previousEnd > end, let previous {
                for n in (end + 1)...previousEnd {
                    let key = place(n)
                    guard let held = edits[key],
                          held.kind == previous.kind,
                          held.drills == previous.drills,
                          held.through == previous.through else { continue }
                    var back = GuidePhaseGridReplacement(kind: .guide, through: n)
                    back.editedAt = r.editedAt
                    edits[key] = back
                }
            }
        }
        if apply {
            applyPhaseGrid(age: age, track: track, phase: phase, sessions: Array(session...max(end, previousEnd)),
                           stage: stage, programId: programId, classOverride: programId != nil)
        }
    }

    /// Save the Mac window's draft. Nothing is written to sessions until this.
    func commitGuidePhaseGrid(edits: [String: GuidePhaseGridReplacement], shape: GuidePhaseGridShape,
                              age: String, track: String) {
        let store = GuidePhaseGridEditStore.shared
        let changed = edits.keys.filter { edits[$0] != store.edits[$0] }
        let rulesOnly = shape == store.shape && !changed.isEmpty && changed.allSatisfy { $0.hasSuffix("|rules") }
        persistPhaseGrid(edits: edits, shape: shape)
        // Apply just the affected rules, even for sessions with hand-edited drills.
        for key in changed where key.hasSuffix("|rules") {
            let parts = key.split(separator: "|")
            let place = Array(parts.suffix(5))
            guard place.count == 5, let phase = Int(place[2].dropFirst()),
                  let session = Int(place[3].dropFirst()) else { continue }
            let program = parts.count == 6 ? UUID(uuidString: String(parts[0])) : nil
            guard parts.count == 5 || program != nil else { continue }
            applyPhaseGrid(age: String(place[0]), track: String(place[1]), phase: phase, sessions: [session],
                           stage: "rules", programId: program, classOverride: program != nil)
        }
        if rulesOnly { return }
        let phases = GuidePhaseGrid.phaseCount(age: age, track: track, shape: shape)
        let sessions = Array(1...GuidePhaseGrid.sessionCount(age: age, track: track, shape: shape))
        for phase in 1...phases {
            for stage in GuidePhaseGrid.stages {
                applyPhaseGrid(age: age, track: track, phase: phase, sessions: sessions,
                               stage: stage, programId: nil, classOverride: false)
            }
        }
        let classIds = Set(edits.keys.compactMap { key -> UUID? in
            guard !key.hasSuffix("|rules") else { return nil }
            let head = key.split(separator: "|").first.map(String.init) ?? ""
            return UUID(uuidString: head)
        })
        for id in classIds {
            for phase in 1...phases {
                for stage in GuidePhaseGrid.stages {
                    applyPhaseGrid(age: age, track: track, phase: phase, sessions: sessions,
                                   stage: stage, programId: id, classOverride: true)
                }
            }
        }
    }

    /// Move a box's edges. Putting the old span back first keeps a left-edge
    /// drag from leaving the old start covering later sessions. The writes
    /// still go through `setGuidePhaseGridEdit`.
    func reshapeGuidePhaseGridBox(age: String, track: String, phase: Int, stage: String,
                                  programId: UUID?, box: GuidePhaseGrid.Box,
                                  from newStart: Int, through newEnd: Int) {
        let start = max(1, min(newStart, newEnd))
        let limit = GuidePhaseGrid.sessionCount(age: age, track: track)
        let end = min(limit, max(newStart, newEnd))
        guard start != box.spanStart || end != box.spanEnd else { return }
        let drills = box.drills.map(\.stored)
        let kind: GuidePhaseGridReplacement.Kind = drills.isEmpty ? .empty : .drills
        if box.edited {
            setGuidePhaseGridEdit(age: age, track: track, phase: phase, session: box.spanStart, stage: stage,
                                  programId: programId, replacement: .init(kind: .guide), through: box.spanEnd)
        }
        setGuidePhaseGridEdit(age: age, track: track, phase: phase, session: start, stage: stage,
                              programId: programId,
                              replacement: .init(kind: kind, drills: drills), through: end)
    }

    /// A written name becomes a personal drill so the session plan can hold it.
    func drillForPhaseGridName(_ name: String, nameZh: String?) -> GuidePhaseGridDrill {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let zh = nameZh?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = drills.first(where: {
            !$0.isLibraryDrill && ($0.name.caseInsensitiveCompare(trimmed) == .orderedSame
                                   || (!(zh ?? "").isEmpty && $0.name.caseInsensitiveCompare(zh!) == .orderedSame))
        }) {
            return GuidePhaseGridDrill(name: existing.name, nameZh: zh, drillId: existing.id)
        }
        let owner = coach.id
        let drill = DrillItem(name: trimmed.isEmpty ? (zh ?? "Drill") : trimmed, category: .skills,
                              tags: ["visibility:private", "owner:\(owner.uuidString)"])
        addDrill(drill)
        return GuidePhaseGridDrill(name: drill.name, nameZh: zh, drillId: drill.id)
    }

    private func persistPhaseGrid(_ mutate: (inout [String: GuidePhaseGridReplacement]) -> Void) {
        let rows = guidePhaseGridRows()
        let records = rows.compactMap { GuidePhaseGridEdits.decode(caption: $0.caption) }
        var edits = GuidePhaseGridEdits.merged(records)
        let shape = records.last?.shape ?? GuidePhaseGridEditStore.shared.shape
        mutate(&edits)
        persistPhaseGrid(edits: edits, shape: shape)
    }

    private func persistPhaseGrid(edits: [String: GuidePhaseGridReplacement], shape: GuidePhaseGridShape) {
        let rows = guidePhaseGridRows()
        let caption = GuidePhaseGridEdits.caption(GuidePhaseGridEditsRecord(edits: edits, shape: shape))
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        if let row = rows.first {
            row.caption = caption
            row.updatedAt = Date()
        } else {
            let row = SDDrillMedia(caption: caption)
            row.kindRaw = GuidePhaseGridEdits.kind
            modelContext.insert(row)
        }
        do { try modelContext.save() } catch { debugLog("❌ setGuidePhaseGridEdit: \(error)") }
        loadGuidePhaseGridEdits()
    }

    /// Rewrite Guide sessions this edit covers, past and future. Skipped and
    /// cancelled stay. A hand-changed session is left alone unless this is a
    /// class-level edit of that session.
    func applyPhaseGrid(age: String, track: String, phase: Int, sessions: [Int],
                        stage: String, programId: UUID?, classOverride: Bool, now: Date = Date()) {
        let library = ActivityLibrary.shared.items
        let targets = programs.filter { p in
            guard let g = p.skillTargets?.guide, g.age == age, g.track == track else { return false }
            if let programId { return p.id == programId }
            return true
        }
        for program in targets {
            guard let guide = program.skillTargets?.guide,
                  let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) else { continue }
            let held = GuideCurriculum.heldCount(sessions: sessionEvents, programId: program.id,
                                                 pathway: guide.pathwayKey, phase: guide.phase, now: now)
            let upcoming = sessionEvents.filter { $0.programId == program.id && GuidePhaseAlignment.isUpcoming($0, now: now) }
            let assigned = GuidePhaseAlignment.schedule(upcoming: upcoming, startPhase: guide.phase, heldInStartPhase: held)
            var rows: [(session: SessionEvent, number: Int)] = assigned
                .filter { $0.phase == phase && sessions.contains($0.number) }
                .map { ($0.session, $0.number) }
            for s in sessionEvents where s.programId == program.id && !SessionLifecycle.didNotHappen(s) {
                guard let ref = s.curriculum.guide, ref.pathway == guide.pathwayKey, ref.phase == phase,
                      sessions.contains(ref.session) else { continue }
                if !rows.contains(where: { $0.session.id == s.id }) {
                    rows.append((s, ref.session))
                }
            }
            let fillPhase = pathway.phases.contains(where: { $0.phase == phase }) ? phase : (pathway.phases.last?.phase ?? phase)
            for row in rows {
                guard var stored = sessionEvents.first(where: { $0.id == row.session.id }) else { continue }
                let c = stored.curriculum
                if stage == "rules" {
                    let changes = GuidePhaseGrid.ruleChanges(age: age, track: track, phase: phase,
                                                            session: row.number, programId: program.id,
                                                            edits: GuidePhaseGridEditStore.shared.edits)
                    stored.curriculum.rules = GuidePhaseGrid.applying(changes, to: c.rules)
                    if stored.curriculum != c { updateSessionEvent(stored) }
                    continue
                }
                let untouched = c.totalDrillCount == 0 || GuideCurriculum.isUntouched(c)
                if !untouched && !classOverride { continue }
                guard let plan = GuideFill.plan(pathway: pathway, phase: fillPhase,
                                                session: min(row.number, Guide.shared.ages.sessionsPerPhase),
                                                state: guide.state, library: library) else { continue }
                if !untouched && classOverride {
                    stored.curriculum = replacingStage(stage, on: c, pathway: pathway, phase: phase,
                                                       session: row.number, state: guide.state, programId: program.id)
                } else {
                    let resolved = GuidePhaseGrid.sessionDrills(pathway: pathway, phase: phase, session: row.number,
                                                                state: guide.state, programId: program.id,
                                                                library: library, coachDrills: drills)
                    stored.curriculum = GuideCurriculum.applying(plan, pathway: pathway, to: c,
                                                                 calendarTest: c.guide?.calendarTest == true,
                                                                 drills: resolved)
                }
                if stored.curriculum != c { updateSessionEvent(stored) }
            }
        }
    }

    /// Class-grid edit of a hand-changed session: only the edited stage is rewritten.
    private func replacingStage(_ stage: String, on base: SessionCurriculum, pathway: Guide.Pathway,
                                phase: Int, session: Int, state: GuideFill.ClassState, programId: UUID) -> SessionCurriculum {
        guard let resolved = GuidePhaseGrid.sessionDrills(pathway: pathway, phase: phase, session: session,
                                                          state: state, programId: programId,
                                                          library: ActivityLibrary.shared.items, coachDrills: drills)
        else { return base }
        var c = base
        var ref = c.guide ?? GuideSessionRef(pathway: pathway.age + "-" + pathway.track, phase: phase, session: session)
        switch stage {
        case "routine":
            c.warmupDrillIds = resolved.warmup
            ref.warmupKeys = resolved.warmupKeys
        case "target":
            let checks = GuideCurriculum.checkIds(ref.checkAreas ?? [])
            c.skillDrillIds = checks + resolved.skills
            ref.skillKeys = resolved.skillKeys
        default:
            c.gameDrillIds = resolved.game
            ref.gameKeys = resolved.gameKeys
        }
        c.guide = ref
        return c
    }
}
