import Foundation

// MARK: - The phase grid (22 Dec 2026)
//
// A Guide phase as 20 sessions × Routine / Skills / Games. The Guide fill is
// the starting point; Guide-level and class-level edits sit on top. Pure
// except for reading the edit store and, on a class grid, the stored sessions.

enum GuidePhaseGrid {
    static let stages = ["routine", "target", "game"]
    static var sessionsPerPhase: Int { Guide.shared.ages.sessionsPerPhase }
    static let columnsPerPage = 5

    @MainActor
    static func sessionCount(age: String, track: String, shape: GuidePhaseGridShape? = nil) -> Int {
        (shape ?? GuidePhaseGridEditStore.shared.shape).sessions(age: age, track: track)
    }

    @MainActor
    static func phaseCount(age: String, track: String, shape: GuidePhaseGridShape? = nil) -> Int {
        let fallback = Guide.shared.pathway(age: age, track: track)?.phases.count ?? 4
        return (shape ?? GuidePhaseGridEditStore.shared.shape).phases(age: age, track: track, fallback: fallback)
    }

    /// A phase the pathway already has, or the last phase reused under a new number.
    static func phaseModel(pathway: Guide.Pathway, phase: Int) -> Guide.Phase? {
        if let found = pathway.phases.first(where: { $0.phase == phase }) { return found }
        guard var last = pathway.phases.last, phase > last.phase else { return nil }
        last = Guide.Phase(phase: phase, purpose: last.purpose, entryTest: last.entryTest, exitTest: last.exitTest,
                           targets: last.targets, targetsNote: last.targetsNote, game: last.game,
                           routine: last.routine, checks: last.checks, purposeZh: last.purposeZh, checksZh: last.checksZh)
        return last
    }

    struct Drill: Hashable, Identifiable {
        var name: String
        var nameZh: String?
        var drillId: UUID?
        var libraryKey: String?
        var spanStart: Int = 1
        var spanEnd: Int = 1
        var id: String { (libraryKey ?? drillId?.uuidString ?? name) + "|" + (nameZh ?? "") }
        func title(chinese: Bool) -> String {
            chinese ? ((nameZh?.isEmpty == false) ? nameZh! : name) : (name.isEmpty ? (nameZh ?? "") : name)
        }
        var stored: GuidePhaseGridDrill {
            GuidePhaseGridDrill(name: name, nameZh: nameZh, drillId: drillId, libraryKey: libraryKey, through: spanEnd)
        }
        var spans: Bool { spanEnd > spanStart }
    }

    struct Box: Hashable {
        var session: Int
        var stage: String
        var drills: [Drill]
        var empty: Bool
        var spanStart: Int
        var spanEnd: Int
        var edited: Bool
        var handChanged: Bool
        var rules: [SessionRule] = []
        var stillToFill: Bool { empty || drills.isEmpty }
        var isSpanStart: Bool { session == spanStart }
        var span: Int { max(1, spanEnd - spanStart + 1) }
    }

    struct SessionDrills {
        var warmup: [UUID]
        var skills: [UUID]
        var game: [UUID]
        var warmupKeys: [String]
        var skillKeys: [String]
        var gameKeys: [String]
        var ruleChanges: [PhaseRuleChange] = []
    }

    /// Guide grid: first ladder step, Guide-level edits on top.
    @MainActor
    static func guideBoxes(age: String, track: String, phase: Int,
                           edits: [String: GuidePhaseGridReplacement]? = nil,
                           library: [LibraryActivity]? = nil,
                           shape: GuidePhaseGridShape? = nil) -> [Box] {
        boxes(age: age, track: track, phase: phase, state: GuideFill.ClassState(),
              programId: nil, sessions: [], drills: [:],
              edits: edits ?? GuidePhaseGridEditStore.shared.edits,
              library: library ?? ActivityLibrary.shared.items,
              shape: shape ?? GuidePhaseGridEditStore.shared.shape)
    }

    /// Class grid: that class's ladder, Guide-level edits, class-level edits,
    /// and a session the coach already changed by hand.
    @MainActor
    static func classBoxes(program: Program, phase: Int,
                           sessions: [SessionEvent], drills: [UUID: DrillItem],
                           edits: [String: GuidePhaseGridReplacement]? = nil,
                           library: [LibraryActivity]? = nil,
                           now: Date = Date(),
                           shape: GuidePhaseGridShape? = nil) -> [Box] {
        guard let guide = program.skillTargets?.guide else { return [] }
        return boxes(age: guide.age, track: guide.track, phase: phase, state: guide.state,
                     programId: program.id, sessions: sessions, drills: drills,
                     edits: edits ?? GuidePhaseGridEditStore.shared.edits,
                     library: library ?? ActivityLibrary.shared.items, now: now, guide: guide,
                     shape: shape ?? GuidePhaseGridEditStore.shared.shape)
    }

    @MainActor
    static func boxes(age: String, track: String, phase: Int, state: GuideFill.ClassState,
                      programId: UUID?, sessions: [SessionEvent], drills: [UUID: DrillItem],
                      edits: [String: GuidePhaseGridReplacement], library: [LibraryActivity],
                      now: Date = Date(), guide: GuideClass? = nil,
                      shape: GuidePhaseGridShape? = nil) -> [Box] {
        guard let pathway = Guide.shared.pathway(age: age, track: track) else { return [] }
        let total = sessionCount(age: age, track: track, shape: shape ?? GuidePhaseGridEditStore.shared.shape)
        var assigned: [Int: SessionEvent] = [:]
        if let programId, let guide {
            let held = GuideCurriculum.heldCount(sessions: sessions, programId: programId,
                                                 pathway: guide.pathwayKey, phase: guide.phase, now: now)
            let upcoming = sessions.filter { $0.programId == programId && GuidePhaseAlignment.isUpcoming($0, now: now) }
            for row in GuidePhaseAlignment.schedule(upcoming: upcoming, startPhase: guide.phase, heldInStartPhase: held)
            where row.phase == phase {
                assigned[row.number] = row.session
            }
            for s in sessions where s.programId == programId {
                if let ref = s.curriculum.guide, ref.pathway == guide.pathwayKey, ref.phase == phase {
                    assigned[ref.session] = s
                }
            }
        }

        var plans: [Int: GuideFill.Plan] = [:]
        let fillPhase = pathway.phases.contains(where: { $0.phase == phase }) ? phase : (pathway.phases.last?.phase ?? phase)
        var out: [Box] = []
        for session in 1...total {
            let fillSession = min(session, Guide.shared.ages.sessionsPerPhase)
            let plan: GuideFill.Plan
            if let cached = plans[fillSession] {
                plan = cached
            } else if let made = GuideFill.plan(pathway: pathway, phase: fillPhase, session: fillSession,
                                                state: state, library: library) {
                plans[fillSession] = made
                plan = made
            } else {
                continue
            }
            let stored = assigned[session]
            let hand = stored.map { !GuideCurriculum.isUntouched($0.curriculum) && $0.curriculum.totalDrillCount > 0 } ?? false
            let held = stored.map { GuidePhaseAlignment.isHeld($0, now: now) } ?? false
            for stage in stages {
                var box: Box
                if hand, !held, let stored {
                    box = boxFromSession(stored, session: session, stage: stage, drills: drills, handChanged: true)
                } else {
                    box = resolvedBox(session: session, stage: stage, plan: plan, age: age, track: track,
                                      phase: phase, programId: programId, edits: edits, library: library, drills: drills)
                }
                if stage == "game" {
                    var rules = stored?.curriculum.rules ?? []
                    if stored?.curriculum.guide == nil {
                        for text in plan.rules where !rules.contains(where: { $0.text == text }) {
                            rules.append(SessionRule(text: text))
                        }
                    }
                    let changes = ruleChanges(age: age, track: track, phase: phase, session: session,
                                              programId: programId, edits: edits)
                    box.rules = applying(changes, to: rules)
                }
                out.append(box)
            }
        }
        return fuseConsecutive(out, total: total)
    }

    static func ruleChanges(age: String, track: String, phase: Int, session: Int, programId: UUID?,
                            edits: [String: GuidePhaseGridReplacement]) -> [PhaseRuleChange] {
        let guide = GuidePhaseGridEdits.guidePlace(age: age, track: track, phase: phase, session: session, stage: "rules")
        var changes = edits[guide]?.ruleChanges ?? []
        if let programId {
            let local = GuidePhaseGridEdits.classPlace(programId: programId, age: age, track: track,
                                                       phase: phase, session: session, stage: "rules")
            for change in edits[local]?.ruleChanges ?? [] {
                changes.removeAll { $0.key == change.key }
                changes.append(change)
            }
        }
        return changes
    }

    static func applying(_ changes: [PhaseRuleChange], to base: [SessionRule]) -> [SessionRule] {
        var rules = base
        for change in changes {
            let matches: (SessionRule) -> Bool = {
                PhaseRuleChange(text: $0.text, libraryKey: $0.libraryKey, removed: false).key == change.key
            }
            if change.removed {
                rules.removeAll(where: matches)
            } else if !rules.contains(where: matches) {
                rules.append(SessionRule(text: change.text, libraryKey: change.libraryKey))
            }
        }
        return rules
    }

    /// The same drill in consecutive sessions of one stage becomes one span.
    static func fuseConsecutive(_ boxes: [Box], total: Int) -> [Box] {
        var map: [String: Box] = [:]
        for box in boxes { map["\(box.session)|\(box.stage)"] = box }
        for stage in stages {
            for session in 1...total {
                guard var box = map["\(session)|\(stage)"] else { continue }
                for i in box.drills.indices {
                    let drill = box.drills[i]
                    var start = session
                    while start > 1, contains(map["\(start - 1)|\(stage)"], drill) { start -= 1 }
                    var end = session
                    while end < total, contains(map["\(end + 1)|\(stage)"], drill) { end += 1 }
                    box.drills[i].spanStart = min(start, drill.spanStart)
                    box.drills[i].spanEnd = max(end, drill.spanEnd)
                }
                map["\(session)|\(stage)"] = box
            }
        }
        return stages.flatMap { stage in (1...total).compactMap { map["\($0)|\(stage)"] } }
            .sorted { $0.session == $1.session ? (stages.firstIndex(of: $0.stage) ?? 0) < (stages.firstIndex(of: $1.stage) ?? 0) : $0.session < $1.session }
    }

    private static func contains(_ box: Box?, _ drill: Drill) -> Bool {
        box?.drills.contains { sameDrill($0, drill) } ?? false
    }

    static func box(_ boxes: [Box], session: Int, stage: String) -> Box? {
        boxes.first { $0.session == session && $0.stage == stage }
    }

    /// Drill ids a Guide fill plus grid edits writes into one session.
    @MainActor
    static func sessionDrills(pathway: Guide.Pathway, phase: Int, session: Int, state: GuideFill.ClassState,
                              programId: UUID?, library: [LibraryActivity],
                              edits: [String: GuidePhaseGridReplacement]? = nil,
                              coachDrills: [DrillItem] = []) -> SessionDrills? {
        let edits = edits ?? GuidePhaseGridEditStore.shared.edits
        let fillPhase = pathway.phases.contains(where: { $0.phase == phase }) ? phase : (pathway.phases.last?.phase ?? phase)
        guard let plan = GuideFill.plan(pathway: pathway, phase: fillPhase,
                                        session: min(session, Guide.shared.ages.sessionsPerPhase),
                                        state: state, library: library) else { return nil }
        let byId = Dictionary(coachDrills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func ids(_ stage: String) -> (ids: [UUID], keys: [String]) {
            let box = resolvedBox(session: session, stage: stage, plan: plan, age: pathway.age, track: pathway.track,
                                  phase: phase, programId: programId, edits: edits, library: library, drills: byId)
            return resolveIds(box.drills, coachDrills: coachDrills)
        }
        let warm = ids("routine"), skill = ids("target"), game = ids("game")
        return SessionDrills(warmup: warm.ids, skills: skill.ids, game: game.ids,
                             warmupKeys: warm.keys, skillKeys: skill.keys, gameKeys: game.keys,
                             ruleChanges: ruleChanges(age: pathway.age, track: pathway.track, phase: phase,
                                                      session: session, programId: programId, edits: edits))
    }

    /// Parent-facing lines for a Guide phase: purpose, 2–3 skills, the checks.
    static func parentPhase(pathway: Guide.Pathway, phase: Guide.Phase, chinese: Bool)
        -> (learning: String, skills: [String], goal: [String]) {
        let skills = phase.targets.filter { $0.again != true }.compactMap { $0.guideRungs.first }
            .prefix(3)
            .map { Guide.shared.rungLabel($0, age: pathway.age, chinese: chinese) }
        return (phase.purpose(chinese: chinese), Array(skills), phase.checks(chinese: chinese))
    }

    static func isInternalGuideSummary(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("Guide "), t.contains("phase "), t.contains(" of ") { return true }
        if t.hasPrefix("训练指南 "), t.contains("阶段") { return true }
        return false
    }

    static func stageTitle(_ stage: String, chinese: Bool) -> String {
        switch stage {
        case "routine": return chinese ? "常规" : "Routine"
        case "target": return chinese ? "技能" : "Skills"
        default: return chinese ? "比赛" : "Games"
        }
    }

    static func stageMinutes(_ stage: String) -> Int {
        Guide.shared.ages.session.blocks.first { $0.id == stage }?.minutes ?? 30
    }

    // MARK: Resolve one box

    private static func resolvedBox(session: Int, stage: String, plan: GuideFill.Plan,
                                    age: String, track: String, phase: Int, programId: UUID?,
                                    edits: [String: GuidePhaseGridReplacement],
                                    library: [LibraryActivity], drills: [UUID: DrillItem]) -> Box {
        func place(classLevel: Bool) -> (Int) -> String {
            { n in
                if classLevel, let programId {
                    return GuidePhaseGridEdits.classPlace(programId: programId, age: age, track: track, phase: phase, session: n, stage: stage)
                }
                return GuidePhaseGridEdits.guidePlace(age: age, track: track, phase: phase, session: n, stage: stage)
            }
        }
        let classHit = programId.flatMap { _ in
            GuidePhaseGridEdits.covering(edits, placeFor: place(classLevel: true), session: session)
        }
        let guideHit = GuidePhaseGridEdits.covering(edits, placeFor: place(classLevel: false), session: session)
        let hit = classHit ?? guideHit

        var box: Box
        if let hit, hit.start == session || GuidePhaseGridEdits.isWholeBoxStretch(hit.edit, start: hit.start) {
            box = boxFromEdit(hit.edit, session: session, stage: stage, start: hit.start)
        } else if let local = localEdit(edits, session: session, stage: stage, age: age, track: track, phase: phase, programId: programId) {
            box = boxFromEdit(local, session: session, stage: stage, start: session)
        } else {
            box = boxFromFill(plan, session: session, stage: stage, library: library)
        }
        let incoming = spanningDrills(edits, session: session, stage: stage, age: age, track: track, phase: phase, programId: programId)
        if !incoming.isEmpty {
            var drills = incoming
            for d in box.drills where !drills.contains(where: { sameDrill($0, d) }) {
                drills.append(d)
            }
            box.drills = drills
            box.empty = drills.isEmpty
            box.spanStart = incoming.map(\.spanStart).min() ?? box.spanStart
            box.spanEnd = max(box.spanEnd, incoming.map(\.spanEnd).max() ?? box.spanEnd)
            box.edited = true
        }
        return box
    }

    private static func localEdit(_ edits: [String: GuidePhaseGridReplacement], session: Int, stage: String,
                                  age: String, track: String, phase: Int, programId: UUID?) -> GuidePhaseGridReplacement? {
        if let programId {
            let key = GuidePhaseGridEdits.classPlace(programId: programId, age: age, track: track, phase: phase, session: session, stage: stage)
            if let edit = edits[key], edit.changes { return edit }
        }
        let key = GuidePhaseGridEdits.guidePlace(age: age, track: track, phase: phase, session: session, stage: stage)
        if let edit = edits[key], edit.changes { return edit }
        return nil
    }

    /// Drills that started on an earlier session and still cover this one.
    private static func spanningDrills(_ edits: [String: GuidePhaseGridReplacement], session: Int, stage: String,
                                       age: String, track: String, phase: Int, programId: UUID?) -> [Drill] {
        var found: [Drill] = []
        for start in 1..<session {
            let keys: [String] = {
                var out = [GuidePhaseGridEdits.guidePlace(age: age, track: track, phase: phase, session: start, stage: stage)]
                if let programId {
                    out.insert(GuidePhaseGridEdits.classPlace(programId: programId, age: age, track: track, phase: phase, session: start, stage: stage), at: 0)
                }
                return out
            }()
            for key in keys {
                guard let edit = edits[key], edit.changes, edit.kind == .drills else { continue }
                if GuidePhaseGridEdits.isWholeBoxStretch(edit, start: start) { continue }
                for stored in edit.drills {
                    let end = GuidePhaseGridEdits.drillEnd(stored, edit: edit, start: start)
                    guard end >= session else { continue }
                    let drill = Drill(name: stored.name, nameZh: stored.nameZh, drillId: stored.drillId, libraryKey: stored.libraryKey,
                                      spanStart: start, spanEnd: end)
                    if !found.contains(where: { sameDrill($0, drill) }) { found.append(drill) }
                }
                break
            }
        }
        return found
    }

    static func sameDrill(_ a: Drill, _ b: Drill) -> Bool {
        if let ka = a.libraryKey, let kb = b.libraryKey { return ka == kb }
        if let ia = a.drillId, let ib = b.drillId { return ia == ib }
        return a.name.caseInsensitiveCompare(b.name) == .orderedSame
    }

    private static func boxFromEdit(_ edit: GuidePhaseGridReplacement, session: Int, stage: String, start: Int) -> Box {
        let end = max(edit.through, start)
        if edit.kind == .empty {
            return Box(session: session, stage: stage, drills: [], empty: true,
                       spanStart: start, spanEnd: end, edited: true, handChanged: false)
        }
        let drills = edit.drills.compactMap { stored -> Drill? in
            let drillEnd = GuidePhaseGridEdits.drillEnd(stored, edit: edit, start: start)
            guard session <= drillEnd else { return nil }
            return Drill(name: stored.name, nameZh: stored.nameZh, drillId: stored.drillId, libraryKey: stored.libraryKey,
                         spanStart: start, spanEnd: drillEnd)
        }
        let spanEnd = drills.map(\.spanEnd).max() ?? end
        return Box(session: session, stage: stage, drills: drills, empty: drills.isEmpty && edit.drills.isEmpty,
                   spanStart: start, spanEnd: spanEnd, edited: true, handChanged: false)
    }

    private static func boxFromFill(_ plan: GuideFill.Plan, session: Int, stage: String,
                                    library: [LibraryActivity]) -> Box {
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let activities = plan.blocks.first { $0.id == stage }?.activities ?? []
        var drills: [Drill] = []
        var empty = false
        for a in activities {
            switch a.content {
            case .item(let key):
                let item = byKey[key]
                drills.append(Drill(name: item?.name ?? key, nameZh: item?.nameZh,
                                    drillId: ActivityLibrary.drillId(forKey: key), libraryKey: key,
                                    spanStart: session, spanEnd: session))
            case .empty:
                empty = true
            case .coachChoice:
                empty = true
            }
        }
        return Box(session: session, stage: stage, drills: drills, empty: drills.isEmpty && empty,
                   spanStart: session, spanEnd: session, edited: false, handChanged: false)
    }

    private static func boxFromSession(_ session: SessionEvent, session number: Int, stage: String,
                                       drills: [UUID: DrillItem], handChanged: Bool) -> Box {
        let ids: [UUID]
        switch stage {
        case "routine": ids = session.curriculum.warmupDrillIds
        case "target":
            let checks = Set(GuideCurriculum.checkIds(session.curriculum.guide?.checkAreas ?? []))
            ids = session.curriculum.skillDrillIds.filter { !checks.contains($0) }
        default: ids = session.curriculum.gameDrillIds
        }
        let list = ids.map { id -> Drill in
            if let d = drills[id] {
                return Drill(name: d.name, nameZh: d.chineseDrillName, drillId: id, libraryKey: nil, spanStart: number, spanEnd: number)
            }
            if let item = ActivityLibrary.shared.items.first(where: { ActivityLibrary.drillId(forKey: $0.key) == id }) {
                return Drill(name: item.name, nameZh: item.nameZh, drillId: id, libraryKey: item.key, spanStart: number, spanEnd: number)
            }
            return Drill(name: "—", nameZh: nil, drillId: id, libraryKey: nil, spanStart: number, spanEnd: number)
        }
        return Box(session: number, stage: stage, drills: list, empty: list.isEmpty,
                   spanStart: number, spanEnd: number, edited: false, handChanged: handChanged)
    }

    /// Writes that set one drill to cover `start...end`, and take it off sessions it leaves.
    /// Other drills in those sessions stay. Each session is written on its own so a later
    /// fuse cannot stretch the drill past the edge the coach just moved.
    static func spanReplacements(boxes: [Box], drill: Drill, stage: String,
                                 start: Int, end: Int) -> [(session: Int, replacement: GuidePhaseGridReplacement)] {
        let lo = min(drill.spanStart, start)
        let hi = max(drill.spanEnd, end)
        guard lo <= hi else { return [] }
        var out: [(Int, GuidePhaseGridReplacement)] = []
        for session in lo...hi {
            guard let box = box(boxes, session: session, stage: stage) else { continue }
            var drills: [GuidePhaseGridDrill] = []
            for d in box.drills where !sameDrill(d, drill) {
                var stored = d.stored
                stored.through = d.spanEnd
                drills.append(stored)
            }
            if session >= start && session <= end {
                var stored = drill.stored
                stored.through = end
                let index = box.drills.firstIndex { sameDrill($0, drill) } ?? drills.count
                drills.insert(stored, at: min(index, drills.count))
                out.append((session, GuidePhaseGridReplacement(kind: .drills, drills: drills, through: session)))
            } else if drills.isEmpty {
                out.append((session, GuidePhaseGridReplacement(kind: .empty, through: session)))
            } else {
                out.append((session, GuidePhaseGridReplacement(kind: .drills, drills: drills, through: session)))
            }
        }
        return out
    }

    /// One chip's place in a stage. A chip keeps one lane for its whole span,
    /// and no two chips share a lane on a session they both cover.
    struct LanePlace: Equatable {
        var key: String
        var drillId: String
        var lane: Int
        var spanStart: Int
        var spanEnd: Int
    }

    static func laneKey(_ drill: Drill) -> String {
        drill.id + "|" + String(drill.spanStart)
    }

    /// Lane rules, for the sessions of the phase:
    /// 1. Walk sessions left to right, and each session's drills in order.
    /// 2. A chip is placed once, when its span first reaches these sessions.
    /// 3. It takes the lowest lane that is free in every session it covers.
    /// 4. A chip already placed keeps that lane for its whole span.
    /// 5. The same drill in a later, separate span is a new chip and is placed again.
    /// The page draws a chip from its first visible session through its last, in that lane.
    /// A lane's height is the tallest chip in it, and every column reserves that height,
    /// so a span and the chips beside it share a top and a bottom.
    /// A stretch may enter a session only while that lane is free there; a taken lane stops the edge.
    /// A drop adds a one-session chip, which takes a free lane on that session.
    /// "Still to fill" is not a chip and has no lane.
    static func lanePlaces(boxes: [Box], stage: String, sessions: [Int]) -> [LanePlace] {
        let visible = sessions.sorted()
        guard let first = visible.first, let last = visible.last else { return [] }
        var laneOf: [String: Int] = [:]
        var spanOf: [String: (Int, Int)] = [:]
        var drillOf: [String: String] = [:]
        var occupied: [Int: Set<Int>] = [:]
        for session in visible {
            let drills = box(boxes, session: session, stage: stage)?.drills ?? []
            for drill in drills {
                let key = laneKey(drill)
                if laneOf[key] != nil { continue }
                let start = max(drill.spanStart, first)
                let end = min(drill.spanEnd, last)
                guard start <= end else { continue }
                let covered = visible.filter { $0 >= start && $0 <= end }
                var lane = 0
                while covered.contains(where: { occupied[$0, default: []].contains(lane) }) {
                    lane += 1
                }
                laneOf[key] = lane
                spanOf[key] = (drill.spanStart, drill.spanEnd)
                drillOf[key] = drill.id
                for coveredSession in covered {
                    occupied[coveredSession, default: []].insert(lane)
                }
            }
        }
        return laneOf.keys.sorted().compactMap { key in
            guard let lane = laneOf[key], let span = spanOf[key], let drillId = drillOf[key] else { return nil }
            return LanePlace(key: key, drillId: drillId, lane: lane, spanStart: span.0, spanEnd: span.1)
        }
    }

    /// The farthest span this chip may take without entering a session whose lane is already taken.
    /// The chip keeps its current lane. A blocked session stops the edge; the stretch does not jump it.
    static func allowedStretch(boxes: [Box], stage: String, drill: Drill, start: Int, end: Int,
                               sessions: [Int]) -> (start: Int, end: Int) {
        let places = lanePlaces(boxes: boxes, stage: stage, sessions: sessions)
        let key = laneKey(drill)
        guard let lane = places.first(where: { $0.key == key })?.lane else {
            return (min(start, end), max(start, end))
        }
        func laneFree(_ session: Int) -> Bool {
            !places.contains { place in
                place.key != key && place.lane == lane && place.spanStart <= session && session <= place.spanEnd
            }
        }
        var lo = drill.spanStart
        var hi = drill.spanEnd
        let wantStart = min(start, end)
        let wantEnd = max(start, end)
        if wantStart < drill.spanStart {
            var session = drill.spanStart - 1
            while session >= wantStart, laneFree(session) {
                lo = session
                session -= 1
            }
        } else {
            lo = max(wantStart, 1)
        }
        if wantEnd > drill.spanEnd {
            var session = drill.spanEnd + 1
            while session <= wantEnd, laneFree(session) {
                hi = session
                session += 1
            }
        } else {
            hi = wantEnd
        }
        if lo > hi { return (drill.spanStart, drill.spanEnd) }
        return (lo, hi)
    }

    static func resolveIds(_ drills: [Drill], coachDrills: [DrillItem]) -> (ids: [UUID], keys: [String]) {
        var ids: [UUID] = []
        var keys: [String] = []
        for d in drills {
            if let key = d.libraryKey {
                ids.append(ActivityLibrary.drillId(forKey: key))
                keys.append(key)
            } else if let id = d.drillId {
                ids.append(id)
                keys.append(id.uuidString)
            } else if let found = coachDrills.first(where: { $0.name.caseInsensitiveCompare(d.name) == .orderedSame }) {
                ids.append(found.id)
                keys.append(found.id.uuidString)
            }
        }
        return (ids, keys)
    }
}
