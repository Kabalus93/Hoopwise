import Foundation

#if targetEnvironment(macCatalyst) || os(macOS)
// MARK: - Claude Desktop connector: THE HOOPWISE GUIDE (1 Dec 2026, phase 5)
//
// The handoff's step 8: "Expose all of it through the MCP tools, so Claude in
// chat can review the content independently." The Guide is BUNDLED content
// (tools/guide/ → GuideData.swift), so the review tools only READ it and say
// where each piece comes from; corrections go back into tools/guide/ by hand.
// What a class does with it is written through the same writers the screens
// use (followGuide, fillGuideSessions, moveGuideSeries, setGuideChecks,
// stopGuide) — group programs only, as on screen.
//
// Reading: get_guide (ladder, ages, checks, sources, pathways), get_guide_pathway
// (a pathway's phases with every rung resolved through its age's slot),
// get_guide_slots (an age's rung map: what each slot names in the library, and
// what is still to write), get_guide_session_plan (what GuideFill puts in one
// session of a phase), get_guide_class (a class following the Guide).

extension ConnectorToolRegistry {

    // MARK: Lookups

    private var guide: Guide { .shared }

    private func guideLibrary() -> [LibraryActivity] { ActivityLibrary.shared.items }

    private func guidePathway(_ args: [String: Any]) throws -> Guide.Pathway {
        if let key = (args["pathway"] as? String)?.trimmingCharacters(in: .whitespaces), !key.isEmpty {
            let parts = key.uppercased().replacingOccurrences(of: " ", with: "-").split(separator: "-").map(String.init)
            if parts.count == 2, let p = guide.pathway(age: parts[0], track: parts[1]) { return p }
            throw ConnectorToolError.notFound("No pathway \"\(key)\". Pathways: \(pathwayKeys).")
        }
        let age = (args["age"] as? String ?? "").uppercased()
        let track = (args["track"] as? String ?? "").uppercased()
        guard let p = guide.pathway(age: age, track: track) else {
            throw ConnectorToolError.notFound("No pathway for age \"\(age)\" track \"\(track)\". Pathways: \(pathwayKeys).")
        }
        return p
    }

    private var pathwayKeys: String { guide.pathways.map(\.key).joined(separator: ", ") }

    private func guidePhase(_ pathway: Guide.Pathway, _ any: Any?) throws -> Guide.Phase {
        let n = (any as? Int) ?? (any as? NSNumber)?.intValue ?? 1
        guard let phase = pathway.phases.first(where: { $0.phase == n }) else {
            throw ConnectorToolError.badArguments("phase: 1–\(pathway.phases.count) for \(pathway.key)")
        }
        return phase
    }

    private func guideProgram(_ raw: Any?) throws -> Program {
        let program = try findProgram(raw as? String ?? "")
        guard !SessionPrivacy.isPrivate(program) else {
            throw ConnectorToolError.ruleViolation("\(program.name) is a private program — the Guide is for group classes only.")
        }
        return program
    }

    private func citation(_ c: Guide.Citation) -> [String: Any] {
        ["source": c.source, "title": guide.source(c.source)?.title ?? NSNull(),
         "ref": c.ref ?? NSNull(), "page": c.page ?? NSNull()]
    }

    /// A library item named by the Guide, or why it cannot be found.
    private func guideItem(_ key: String, _ byKey: [String: LibraryActivity]) -> [String: Any] {
        guard let a = byKey[key] else { return ["key": key, "missing": "not in the library"] }
        var out: [String: Any] = ["key": key, "drill_id": Self.ref(ActivityLibrary.drillId(forKey: key)), "name": a.name, "name_zh": a.nameZh ?? NSNull(),
                                  "status": a.status ?? "draft", "verification": a.verification ?? "unchecked",
                                  "source": a.sourceLine, "rungs": a.rungs ?? [], "role": a.role ?? NSNull(),
                                  "suits": a.suits ?? [], "dose": a.dose.map { $0.line(chinese: false) } ?? NSNull()]
        if let s = a.series { out["series"] = "\(s.name) · level \(s.level)" }
        if a.isRemoved { out["removed"] = true }
        return out
    }

    private func rungInfo(_ id: String, age: String) -> [String: Any] {
        guard let rung = GuideRung(id) else { return ["rung": id, "error": "not a rung (area.stage)"] }
        var out: [String: Any] = ["rung": id, "label": guide.rungLabel(rung, age: age, chinese: false),
                                  "label_zh": guide.rungLabel(rung, age: age, chinese: true)]
        if let e = guide.entry(for: rung) {
            out["learns"] = e.learns
            out["learns_zh"] = e.learnsZh ?? NSNull()
            if let p = e.detailPending { out["detail_pending"] = p }
        } else {
            out["learns"] = NSNull()
        }
        if let closed = guide.closedTactic(for: rung, age: age) { out["closed_at_this_age"] = closed }
        out["slot"] = guide.slot(for: rung, age: age) == nil ? "none at \(age)" : "see get_guide_slots"
        return out
    }

    private func slotDetail(_ slot: Guide.Slot, age: String, byKey: [String: LibraryActivity]) -> [String: Any] {
        var out: [String: Any] = [
            "rungs": slot.rungs,
            "label": slot.guideRungs.first.map { guide.rungLabel($0, age: age, chinese: false) } ?? NSNull(),
            "technical": [
                "text": slot.technical.text,
                "sources": slot.technical.sources.map(citation),
                "library": slot.technical.libraryKeys.map { guideItem($0, byKey) },
                "gap": slot.technical.gap ?? NSNull(),
            ] as [String: Any],
            "filled": !slot.technical.libraryKeys.isEmpty,
        ]
        if let g = slot.game {
            out["game"] = ["name": g.name, "name_in_source": g.nameSource, "source": g.source,
                           "title": guide.source(g.source)?.title ?? NSNull(), "page": g.page ?? NSNull(),
                           "library": g.libraryKey.map { guideItem($0, byKey) } ?? NSNull(),
                           "note": g.note ?? NSNull()] as [String: Any]
        } else {
            out["game"] = NSNull()
        }
        if let gap = slot.gap { out["gap"] = gap }
        // Items tagged for these rungs at this age that the slot does not name.
        let named = Set(slot.technical.libraryKeys + [slot.game?.libraryKey].compactMap { $0 })
        let tagged = slot.guideRungs.flatMap { guide.libraryItems(for: $0, age: age, in: Array(byKey.values)) }
        let unnamed = Set(tagged.map(\.key)).subtracting(named).sorted()
        if !unnamed.isEmpty { out["tagged_not_named"] = unnamed }
        return out
    }

    private func planDetail(_ plan: GuideFill.Plan, age: String, byKey: [String: LibraryActivity]) -> [String: Any] {
        [
            "pathway": plan.pathway, "phase": plan.phase, "session": plan.session, "of": plan.sessions,
            "entry_test": plan.entryTest, "exit_test": plan.exitTest,
            "phase_checks": plan.checks.map { r -> [String: Any] in
                ["rung": r.id, "label": guide.rungLabel(r, age: age, chinese: false),
                 "drill": GuideCheck.forArea(r.area)?.englishName ?? NSNull(),
                 "measure": GuideCheck.forArea(r.area)?.tracking.summary(chinese: false) ?? NSNull()]
            },
            "empty_places": plan.emptyCount,
            "blocks": plan.blocks.map { b -> [String: Any] in
                var block: [String: Any] = ["id": b.id, "title": b.title, "minutes": b.minutes,
                                            "activities": b.activities.map { activityDetail($0, age: age, byKey: byKey) }]
                if !b.teachingPoints.isEmpty {
                    block["look_for"] = b.teachingPoints.map { r -> [String: Any] in
                        ["rung": r.id, "label": guide.rungLabel(r, age: age, chinese: false),
                         "learns": guide.entry(for: r)?.learns ?? NSNull()]
                    }
                }
                return block
            },
        ]
    }

    private func activityDetail(_ a: GuideFill.Activity, age: String, byKey: [String: LibraryActivity]) -> [String: Any] {
        var out: [String: Any] = ["role": a.role]
        if let r = a.rung {
            out["rung"] = r.id
            out["label"] = guide.rungLabel(r, age: age, chinese: false)
        }
        switch a.content {
        case .item(let key): out["item"] = guideItem(key, byKey)
        case .empty(let why): out["empty"] = why
        case .coachChoice: out["coach_choice"] = "the coach picks a small game"
        }
        if let s = a.seriesName {
            out["series"] = ["name": s, "level": a.seriesLevel ?? NSNull(), "of": a.seriesLevels ?? NSNull()] as [String: Any]
        }
        if let c = a.covers { out["covers"] = c }
        if let r = a.rule { out["rule"] = r }
        return out
    }

    private func phaseDetail(_ p: Guide.Phase, age: String) -> [String: Any] {
        [
            "phase": p.phase, "purpose": p.purpose, "purpose_zh": p.purposeZh ?? NSNull(),
            "entry_test": p.entryTest ?? false, "exit_test": p.exitTest ?? false,
            "targets": p.targets.map { t -> [String: Any] in
                var out: [String: Any] = ["rungs": t.rungs.map { rungInfo($0, age: age) }, "text": t.text]
                if let v = t.part { out["part"] = v }
                if let v = t.covers { out["covers"] = v }
                if t.again == true { out["again"] = true }
                if t.gamesOnly == true { out["games_only"] = true }
                if let v = t.reading { out["reading"] = v }
                return out
            },
            "targets_note": p.targetsNote ?? NSNull(),
            "routine": p.routine.map { r -> [String: Any] in
                var out: [String: Any] = ["rungs": r.rungs.map { rungInfo($0, age: age) }, "text": r.text,
                                          "from": r.from ?? "first"]
                if let v = r.note { out["note"] = v }
                if let v = r.part { out["part"] = v }
                if let v = r.reading { out["reading"] = v }
                return out
            },
            "game": [
                "text": p.game.text,
                "team_rungs": p.game.teamRungs.map { rungInfo($0, age: age) },
                "teaching_points": (p.game.teachingPoints ?? []).map { rungInfo($0, age: age) },
                "forms": p.game.forms.map { f -> [String: Any] in
                    ["rung": f.rung, "rule": f.rule ?? NSNull(), "game_only": f.gameOnly ?? false]
                },
            ] as [String: Any],
            "checks": p.checks, "checks_zh": p.checksZh ?? NSNull(),
            "measured_checks": GuideCheck.rungs(for: p).map { r -> [String: Any] in
                ["rung": r.id, "drill": GuideCheck.forArea(r.area)?.englishName ?? NSNull()]
            },
        ]
    }

    /// How much of an age's rung map names library items.
    private func slotReport(_ map: Guide.SlotMap) -> [String: Any] {
        let filled = map.slots.filter { !$0.technical.libraryKeys.isEmpty }.count
        let games = map.slots.filter { $0.game?.libraryKey != nil }.count
        return ["age": map.age, "slots": map.slots.count, "technical_filled": filled,
                "games_in_library": games, "to_write": map.slots.count - filled]
    }

    private func fillResult(_ r: SwiftDataManager.GuideFillResult) -> [String: Any] {
        ["filled": r.filled, "kept_planned": r.keptPlanned, "empty_places": r.emptyPlaces,
         "missing_sessions": r.missingSessions]
    }

    private func classDetail(_ program: Program) -> [String: Any] {
        guard let g = program.skillTargets?.guide,
              let pathway = guide.pathway(age: g.age, track: g.track) else {
            return ["program": program.name, "program_id": Self.ref(program.id), "follows_guide": false]
        }
        let library = guideLibrary()
        let held = GuideCurriculum.heldCount(sessions: dataManager.sessionEvents, programId: program.id,
                                             pathway: g.pathwayKey, phase: g.phase)
        let series = GuideFill.seriesRows(pathway: pathway, phase: g.phase, state: g.state, library: library)
        let now = Date()
        let upcoming = dataManager.sessionEvents
            .filter { $0.programId == program.id && $0.startTime > now && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }
            .prefix(24)
            .map { s -> [String: Any] in
                var row: [String: Any] = ["session_id": Self.ref(s.id), "date": Self.isoFormatter.string(from: s.startTime)]
                let c = s.curriculum
                if let ref = c.guide {
                    row["guide_session"] = "\(ref.pathway) phase \(ref.phase) · \(ref.session)/\(guide.ages.sessionsPerPhase)"
                    row["changed_by_coach"] = !GuideCurriculum.isUntouched(c)
                    if let areas = ref.checkAreas, !areas.isEmpty { row["phase_checks"] = areas }
                    if ref.calendarTest == true { row["test_week"] = "every \(guide.checks.testEveryWeeks) weeks" }
                    if ref.calendarTest == false { row["test_declined_by_coach"] = true }
                    if let p = pathway.phases.first(where: { $0.phase == ref.phase }),
                       let plan = GuideFill.plan(pathway: pathway, phase: p.phase, session: ref.session,
                                                 state: g.state, library: library) {
                        row["empty_places"] = plan.emptyCount
                    }
                } else {
                    row["guide_session"] = NSNull()
                    row["planned"] = c.totalDrillCount > 0
                }
                return row
            }
        return [
            "program": program.name, "program_id": Self.ref(program.id), "follows_guide": true,
            "pathway": pathway.key, "track_title": guide.trackTitle(g.track, chinese: false),
            "phase": g.phase, "phase_purpose": pathway.phases.first { $0.phase == g.phase }?.purpose ?? NSNull(),
            "held": held, "of": guide.ages.sessionsPerPhase,
            "started": Self.isoFormatter.string(from: g.startedAt),
            "series": series.map { r -> [String: Any] in
                ["rung": r.rung.id, "name": r.name, "name_zh": r.nameZh ?? NSNull(), "level": r.level, "of": r.levels]
            },
            "upcoming": Array(upcoming),
        ]
    }

    // MARK: Tools

    func guideTools() -> [ConnectorTool] {
        let pathwaySchema: [String: Any] = ["type": "string", "description": "a pathway key such as \"U10-C\" (or give age + track)"]
        let program: [String: Any] = ["type": "string", "description": "a group program's ref or name"]
        return [
            ConnectorTool(
                name: "get_guide",
                description: """
                The HoopWise Guide, a curriculum bundled with the app (read-only here; its source is tools/guide/ \
                in the repository). part: overview (default — sources, ages, tracks, the session's three blocks, \
                every pathway with its phases' purposes, and how much of each age's rung map names library items), \
                ladder (8 skill areas × 8 stages: what a player learns at each stage, English + unreviewed Chinese), \
                ages (each age's game format, closed tactics, which ladder stages each track covers, the phase \
                template), checks (the measured phase checks, the team rating, the benchmark). A RUNG is \
                "area.stage" (e.g. "passing.3"); a phase names rungs, never drills; an age's SLOTS say which \
                technical work and game teach a rung. Then read get_guide_pathway, get_guide_slots, \
                get_guide_session_plan. Review for accuracy against the cited sources; report problems — do not \
                invent content.
                """,
                schema: ["type": "object", "properties": [
                    "part": ["type": "string", "enum": ["overview", "ladder", "ages", "checks"]],
                ] as [String: Any]],
                category: .read,
                run: { [self] args in
                    let part = args["part"] as? String ?? "overview"
                    var out: [String: Any] = ["part": part]
                    switch part {
                    case "ladder":
                        out["source"] = guide.ladder.source
                        out["note"] = guide.ladder.note
                        out["levels"] = guide.ladder.levels
                        out["areas"] = guide.ladder.areas.map { a -> [String: Any] in
                            ["id": a.id, "title": a.title, "title_zh": a.titleZh ?? NSNull(), "individual": a.individual,
                             "closed_until": a.closedUntil ?? NSNull(),
                             "entries": a.entries.map { e -> [String: Any] in
                                 var row: [String: Any] = ["stages": e.stages, "learns": e.learns, "learns_zh": e.learnsZh ?? NSNull()]
                                 if let p = e.detailPending { row["detail_pending"] = p }
                                 if e.empty == true { row["empty"] = true }
                                 return row
                             }]
                        }
                    case "ages":
                        out["note"] = guide.ages.note
                        out["tracks_note"] = guide.ages.tracksNote
                        out["sessions_per_phase"] = guide.ages.sessionsPerPhase
                        out["phase_template"] = guide.ages.phaseTemplate.map { ["phase": $0.phase, "sessions": $0.sessions, "purpose": $0.purpose] as [String: Any] }
                        out["closed_tactics"] = guide.ages.closedTactics.mapValues { t -> [String: Any] in
                            ["title": t.title, "area": t.area ?? NSNull(), "from_stage": t.fromStage ?? NSNull()]
                        }
                        out["groups"] = guide.ages.groups.map { g -> [String: Any] in
                            ["id": g.id, "ages": g.ages, "equipment": g.hoopwiseEquipment, "federation": g.federation,
                             "game_format": g.gameFormat, "game_format_zh": g.gameFormatZh ?? NSNull(),
                             "closed": g.closed, "benchmark": g.benchmark ?? NSNull(),
                             "tracks": g.tracks, "notes": g.notes ?? []]
                        }
                    case "checks":
                        out["note"] = guide.checks.note
                        out["test_every_weeks"] = guide.checks.testEveryWeeks
                        out["phase_checks"] = guide.checks.phaseChecks.map { c -> [String: Any] in
                            var row: [String: Any] = ["area": c.area, "measure": c.measure, "amount": c.amount ?? NSNull(),
                                                      "unit": c.unit ?? NSNull(), "what": c.what, "what_zh": c.whatZh ?? NSNull(),
                                                      "source": c.source, "pass_mark": "none yet"]
                            if let b = c.borrowed { row["borrowed"] = ["source": b.source, "page": b.page ?? NSNull(), "what": b.what] as [String: Any] }
                            if let check = GuideCheck.forArea(c.area) {
                                row["drill"] = check.englishName
                                row["logged_as"] = check.tracking.summary(chinese: false)
                            }
                            return row
                        }
                        out["team_rating"] = ["scale": guide.checks.teamRating.scale, "titles": guide.checks.teamRating.titles,
                                              "what": guide.checks.teamRating.what, "source": guide.checks.teamRating.source,
                                              "built": true, "rated_in_phase": "GuideRatings: the phase's team rungs (one per slot) and rebounding at its highest stage; stored per session"] as [String: Any]
                        out["benchmark"] = ["what": guide.checks.benchmark.what, "levels": guide.checks.benchmark.levels,
                                            "source": guide.checks.benchmark.source] as [String: Any]
                    default:
                        out["sources"] = guide.sources.map { s -> [String: Any] in
                            ["id": s.id, "title": s.title, "url": s.url ?? NSNull(), "use": s.use, "note": s.note ?? NSNull()]
                        }
                        out["tracks"] = guide.ages.trackTitles.map { ["id": $0.id, "meaning": $0.meaning, "meaning_zh": $0.meaningZh ?? NSNull()] as [String: Any] }
                        out["session"] = ["minutes": guide.ages.session.minutes, "note": guide.ages.session.note,
                                          "blocks": guide.ages.session.blocks.map { ["id": $0.id, "title": $0.title, "minutes": $0.minutes] as [String: Any] }] as [String: Any]
                        out["ages"] = guide.ages.groups.map(\.id)
                        out["pathways"] = guide.pathways.map { p -> [String: Any] in
                            ["key": p.key, "summary": p.summary, "entry_stage": p.entry, "target_stage": p.target,
                             "note": p.note ?? NSNull(),
                             "phases": p.phases.map { "\($0.phase): \($0.purpose)" }]
                        }
                        out["rung_maps"] = guide.slots.map(slotReport)
                        out["chinese"] = "Chinese of the Guide's own words was added unreviewed."
                    }
                    return ConnectorToolResult(payload: Self.encode(out), summary: "read the Guide · \(part)")
                }),

            ConnectorTool(
                name: "get_guide_pathway",
                description: """
                One Guide pathway (an age at a track, e.g. U10-C): its four phases, each with Block 2's new \
                targets (one a session, rotating), Block 1's routine, Block 3's game form with its team rung, the \
                phase's checks and which measured checks it takes. Every rung comes with what the player learns at \
                it and its label; `reading` says where turning the source program's words into rungs took \
                interpretation — check those first. Give pathway, or age + track; phase limits it to one phase.
                """,
                schema: ["type": "object", "properties": [
                    "pathway": pathwaySchema, "age": ["type": "string"], "track": ["type": "string", "enum": ["C", "B", "A"]],
                    "phase": ["type": "integer"],
                ] as [String: Any]],
                category: .read,
                run: { [self] args in
                    let p = try guidePathway(args)
                    let phases = args["phase"] != nil ? [try guidePhase(p, args["phase"])] : p.phases
                    let out: [String: Any] = [
                        "key": p.key, "summary": p.summary, "summary_zh": p.summaryZh ?? NSNull(),
                        "entry_stage": p.entry, "target_stage": p.target, "note": p.note ?? NSNull(),
                        "track_title": guide.trackTitle(p.track, chinese: false),
                        "phases": phases.map { phaseDetail($0, age: p.age) },
                    ]
                    return ConnectorToolResult(payload: Self.encode(out), summary: "read pathway \(p.key)")
                }),

            ConnectorTool(
                name: "get_guide_slots",
                description: """
                An age's rung map: for every slot, the rungs it teaches, the technical work (text + cited sources \
                with pages) and the library items it names (each with name, source, status draft|piloted|confirmed \
                and verification), the game (its name in the source, page, library item), gaps, and \
                `tagged_not_named` — library items tagged for those rungs that the slot does not name. A slot \
                naming nothing shows empty in a session; nothing is guessed. Read an item in full with get_drill \
                (its drill_id or key). Filter: rung ("passing.3"), only_empty.
                """,
                schema: ["type": "object", "properties": [
                    "age": ["type": "string"], "rung": ["type": "string"], "only_empty": ["type": "boolean"],
                ] as [String: Any], "required": ["age"]],
                category: .read,
                run: { [self] args in
                    let age = (args["age"] as? String ?? "").uppercased()
                    guard let map = guide.slots.first(where: { $0.age == age }) else {
                        throw ConnectorToolError.notFound("No rung map for \(age). Ages with one: \(guide.slots.map(\.age).joined(separator: ", ")).")
                    }
                    let byKey = Dictionary(guideLibrary().map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
                    var slots = map.slots
                    if let rung = args["rung"] as? String, !rung.isEmpty { slots = slots.filter { $0.rungs.contains(rung) } }
                    if args["only_empty"] as? Bool == true { slots = slots.filter { $0.technical.libraryKeys.isEmpty } }
                    let out: [String: Any] = ["age": age, "note": map.note, "report": slotReport(map),
                                              "slots": slots.map { slotDetail($0, age: age, byKey: byKey) }]
                    return ConnectorToolResult(payload: Self.encode(out), summary: "read \(age) slots · \(slots.count)")
                }),

            ConnectorTool(
                name: "get_guide_session_plan",
                description: """
                What the Guide puts in ONE session of a phase (1–20), worked out exactly as the app fills a class: \
                Block 1 the routine series at a level, Block 2 the session's target (technical then game), Block 3 \
                the game form with what to look for; empty places say why; a test day lists its phase checks. \
                series_levels sets where a class stands on a series ({"ballHandling.1": 3}); without it each series \
                starts where the phase says. Use it to see a phase as the coach will — e.g. sessions 1, 2, 5 and 20.
                """,
                schema: ["type": "object", "properties": [
                    "pathway": pathwaySchema, "age": ["type": "string"], "track": ["type": "string"],
                    "phase": ["type": "integer"], "session": ["type": "integer"],
                    "series_levels": ["type": "object"],
                ] as [String: Any], "required": ["phase", "session"]],
                category: .read,
                run: { [self] args in
                    let p = try guidePathway(args)
                    let phase = try guidePhase(p, args["phase"])
                    let session = (args["session"] as? Int) ?? (args["session"] as? NSNumber)?.intValue ?? 1
                    guard (1...guide.ages.sessionsPerPhase).contains(session) else {
                        throw ConnectorToolError.badArguments("session: 1–\(guide.ages.sessionsPerPhase)")
                    }
                    var state = GuideFill.ClassState()
                    if let levels = args["series_levels"] as? [String: Any] {
                        for (rung, v) in levels {
                            guard GuideRung(rung) != nil, let n = (v as? Int) ?? (v as? NSNumber)?.intValue, n >= 1 else {
                                throw ConnectorToolError.badArguments("series_levels.\(rung): a rung id → a level ≥ 1")
                            }
                            state.seriesLevel[rung] = n
                        }
                    }
                    let library = guideLibrary()
                    let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
                    guard let plan = GuideFill.plan(pathway: p, phase: phase.phase, session: session, state: state, library: library) else {
                        throw ConnectorToolError.notFound("No plan for \(p.key) phase \(phase.phase).")
                    }
                    return ConnectorToolResult(payload: Self.encode(planDetail(plan, age: p.age, byKey: byKey)),
                                               summary: "planned \(p.key) \(phase.phase).\(session)")
                }),

            ConnectorTool(
                name: "get_guide_class",
                description: """
                A group program (class) and the Guide: whether it follows one, its pathway and phase, how many of \
                the phase's 20 sessions were held, where it stands on each series, and its upcoming sessions with \
                their Guide session number, whether the coach changed the plan, empty places and phase checks.
                """,
                schema: ["type": "object", "properties": ["program": program] as [String: Any], "required": ["program"]],
                category: .read,
                run: { [self] args in
                    let p = try guideProgram(args["program"])
                    return ConnectorToolResult(payload: Self.encode(classDetail(p)), summary: "read Guide class \(p.name)")
                }),

            ConnectorTool(
                name: "follow_guide",
                description: """
                Make a GROUP program follow a Guide pathway from a phase (default 1), then fill its upcoming \
                scheduled sessions from the Guide, one Guide session number each in date order (counting from the \
                sessions of that phase already held). A session the coach planned or changed is kept unless \
                replace_planned. Returns how many were filled, kept, empty places and sessions still missing.
                """,
                schema: ["type": "object", "properties": [
                    "program": program, "pathway": pathwaySchema, "age": ["type": "string"], "track": ["type": "string"],
                    "phase": ["type": "integer"], "replace_planned": ["type": "boolean"],
                ] as [String: Any], "required": ["program"]],
                category: .sessionWrite,
                run: { [self] args in
                    let program = try guideProgram(args["program"])
                    let p = try guidePathway(args)
                    let phase = try guidePhase(p, args["phase"] ?? 1)
                    let r = dataManager.followGuide(programId: program.id, age: p.age, track: p.track, phase: phase.phase,
                                                    replacePlanned: args["replace_planned"] as? Bool ?? false)
                    var out = fillResult(r)
                    out["class"] = classDetail(dataManager.programs.first { $0.id == program.id } ?? program)
                    return ConnectorToolResult(payload: Self.encode(out),
                                               summary: "\(program.name) follows \(p.key) phase \(phase.phase)")
                }),

            ConnectorTool(
                name: "fill_guide_sessions",
                description: "Fill a Guide class's upcoming sessions again (after the library or a series level changed). Plans the coach changed are kept unless replace_planned.",
                schema: ["type": "object", "properties": [
                    "program": program, "replace_planned": ["type": "boolean"],
                ] as [String: Any], "required": ["program"]],
                category: .sessionWrite,
                run: { [self] args in
                    let program = try guideProgram(args["program"])
                    guard program.skillTargets?.guide != nil else {
                        throw ConnectorToolError.ruleViolation("\(program.name) does not follow the Guide — use follow_guide.")
                    }
                    let r = dataManager.fillGuideSessions(programId: program.id, replacePlanned: args["replace_planned"] as? Bool ?? false)
                    return ConnectorToolResult(payload: Self.encode(fillResult(r)), summary: "filled \(program.name)")
                }),

            ConnectorTool(
                name: "move_guide_series",
                description: """
                The group is ready (or not): move a Guide class's series for a rung up or down one level (step 1 or \
                -1). Untouched upcoming Guide sessions follow. A series climbs only when the coach says so — do this \
                only when the coach asked.
                """,
                schema: ["type": "object", "properties": [
                    "program": program, "rung": ["type": "string", "description": "a rung of the series, e.g. ballHandling.1"],
                    "step": ["type": "integer", "enum": [1, -1]],
                ] as [String: Any], "required": ["program", "rung", "step"]],
                category: .sessionWrite,
                run: { [self] args in
                    let program = try guideProgram(args["program"])
                    guard let g = program.skillTargets?.guide, let pathway = guide.pathway(age: g.age, track: g.track) else {
                        throw ConnectorToolError.ruleViolation("\(program.name) does not follow the Guide.")
                    }
                    guard let rung = GuideRung(args["rung"] as? String ?? "") else {
                        throw ConnectorToolError.badArguments("rung: area.stage, e.g. ballHandling.1")
                    }
                    let step = (args["step"] as? Int) ?? (args["step"] as? NSNumber)?.intValue ?? 0
                    guard step == 1 || step == -1 else { throw ConnectorToolError.badArguments("step: 1 or -1") }
                    let rows = GuideFill.seriesRows(pathway: pathway, phase: g.phase, state: g.state, library: guideLibrary())
                    let slotRungs = guide.slot(for: rung, age: g.age)?.rungs ?? [rung.id]
                    guard let row = rows.first(where: { slotRungs.contains($0.rung.id) }) else {
                        throw ConnectorToolError.notFound("Phase \(g.phase) of \(pathway.key) has no series for \(rung.id). Series: "
                            + rows.map { "\($0.rung.id) (\($0.name))" }.joined(separator: ", "))
                    }
                    let next = row.level + step
                    guard (1...row.levels).contains(next) else {
                        throw ConnectorToolError.ruleViolation("\(row.name) is at level \(row.level) of \(row.levels) — it cannot move \(step > 0 ? "up" : "down").")
                    }
                    dataManager.moveGuideSeries(programId: program.id, rung: row.rung, by: step, levels: row.levels)
                    return ConnectorToolResult(payload: Self.encode(["series": row.name, "level": next, "of": row.levels]),
                                               summary: "\(row.name) → level \(next)")
                }),

            ConnectorTool(
                name: "set_guide_checks",
                description: "Put the phase checks into a Guide session (first in Skills; results are logged per athlete on its plan) or take them out (on: false). No pass mark exists yet.",
                schema: ["type": "object", "properties": [
                    "session_id": ["type": "string"], "when": ["type": "string"], "program": ["type": "string"],
                    "on": ["type": "boolean"],
                ] as [String: Any], "required": ["on"]],
                category: .sessionWrite,
                run: { [self] args in
                    let session = try findSession(args)
                    guard session.curriculum.guide != nil else {
                        throw ConnectorToolError.ruleViolation("\(session.title) was not filled by the Guide.")
                    }
                    let on = args["on"] as? Bool ?? true
                    dataManager.setGuideChecks(sessionId: session.id, on: on)
                    let areas = dataManager.sessionEvents.first { $0.id == session.id }?.curriculum.guide?.checkAreas ?? []
                    return ConnectorToolResult(payload: Self.encode(["session_id": Self.ref(session.id), "phase_checks": areas]),
                                               summary: on ? "checks into \(session.title)" : "checks out of \(session.title)")
                }),

            ConnectorTool(
                name: "stop_guide",
                description: "A program stops following the Guide. Plans already filled stay in its sessions; nothing is deleted.",
                schema: ["type": "object", "properties": ["program": program] as [String: Any], "required": ["program"]],
                category: .sessionWrite,
                run: { [self] args in
                    let program = try guideProgram(args["program"])
                    guard program.skillTargets?.guide != nil else {
                        throw ConnectorToolError.ruleViolation("\(program.name) does not follow the Guide.")
                    }
                    dataManager.stopGuide(programId: program.id)
                    return ConnectorToolResult(payload: Self.encode(["stopped": program.name]), summary: "\(program.name) stops the Guide")
                }),
        ]
    }
}
#endif
