import Foundation

#if targetEnvironment(macCatalyst) || os(macOS)
// MARK: - Claude Desktop connector: THE ACTIVITY LIBRARY (30 Nov 2026)
//
// Luther: "Expose source, Chinese text, diagrams and editing of library drills
// through the MCP tools, so Claude in chat can review your work
// independently." Reading: list_library (with the audit's flags), get_drill
// (its `library` block). Writing: edit_library_drill keeps a REVIEWED EDIT
// beside the bundled text (`LibraryEdit`, one synced tag — the library is
// re-seeded every launch, so its own text is never written), revert_library_edit
// removes it, list_library_edits lists them so they can be folded back into
// tools/library/ once Luther accepts them.

extension ConnectorToolRegistry {
    func libraryDetail(_ a: LibraryActivity) -> [String: Any] {
        var out: [String: Any] = [
            "key": a.key, "age": a.age.rawValue, "block": a.block.rawValue, "type": a.type.rawValue, "kind": a.kind,
            "name": a.name, "how_it_runs": a.howItRuns,
            "source": ["cited": a.sourceText, "title": a.sourceTitle ?? NSNull(), "page": a.sourcePage ?? NSNull(),
                       "url": a.sourceUrl ?? NSNull()] as [String: Any],
            "verification": a.verification ?? "unchecked",
            "zh_reviewed": a.zhReviewed ?? false,
        ]
        out["name_zh"] = a.nameZh ?? NSNull()
        out["how_it_runs_zh"] = a.howItRunsZh ?? NSNull()
        if let v = a.fibaNameZh { out["fiba_name_zh"] = v }
        if let v = a.checkNote { out["check_note"] = v }
        out["steps"] = a.steps ?? []
        out["steps_zh"] = a.stepsZh ?? []
        out["points"] = a.points ?? []
        out["points_zh"] = a.pointsZh ?? []
        out["variations"] = a.variations ?? []
        out["variations_zh"] = a.variationsZh ?? []
        if let d = a.diagram {
            out["diagram"] = [
                "court": d.court.rawValue,
                "steps": d.steps.map { step -> [String: Any] in
                    var item = JournalPlayAuthoring.describe(step.diagram)
                    if !step.diagram.cones.isEmpty { item["cones"] = step.diagram.cones.map { [(($0.x * 100).rounded() / 100), (($0.y * 100).rounded() / 100)] } }
                    return ["caption": step.caption, "text": step.text, "diagram": item]
                },
            ] as [String: Any]
        } else {
            out["diagram"] = NSNull()
            if let why = a.notDrawn { out["not_drawn"] = why }
        }
        if let s = a.series {
            out["series"] = ["name": s.name, "name_zh": s.nameZh ?? NSNull(), "level": s.level] as [String: Any]
        }
        if a.isRemoved { out["removed"] = true }
        if let e = a.edit {
            out["edit"] = ["changes": e.changedFields, "note": e.note ?? NSNull(), "by": e.by ?? NSNull(),
                           "at": e.at.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull()] as [String: Any]
        }
        return out
    }

    private func libraryBrief(_ drill: DrillItem, _ a: LibraryActivity) -> [String: Any] {
        var out: [String: Any] = ["drill_id": Self.ref(drill.id), "key": a.key, "name": a.name,
                                  "name_zh": a.nameZh ?? NSNull(), "verification": a.verification ?? "unchecked",
                                  "source": a.sourceLine, "drawn": a.diagram != nil,
                                  "zh_reviewed": a.zhReviewed ?? false]
        if a.edit != nil { out["edited"] = true }
        if let s = a.series { out["series"] = "\(s.name) · level \(s.level)" }
        return out
    }

    private func libraryDrill(_ raw: String) throws -> DrillItem {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pool = dataManager.drills.filter { $0.isLibraryDrill && $0.libraryActivity != nil }
        // By key ("U8|compete|The Ball Thief (Der Balldieb)").
        if let byKey = pool.first(where: { $0.libraryActivity?.key == text }) { return byKey }
        let key = text.lowercased().replacingOccurrences(of: "-", with: "")
        if key.count >= 6 {
            let hits = pool.filter { $0.id.uuidString.lowercased().replacingOccurrences(of: "-", with: "").hasPrefix(key) }
            if hits.count == 1 { return hits[0] }
        }
        let named = pool.filter { d in
            [d.name, d.localizedName, d.libraryEntry?.name ?? "", d.libraryEntry?.nameZh ?? ""]
                .contains { $0.caseInsensitiveCompare(text) == .orderedSame }
        }
        if named.count == 1 { return named[0] }
        if named.isEmpty {
            if let any = dataManager.drills.first(where: { $0.name.caseInsensitiveCompare(text) == .orderedSame }), !any.isLibraryDrill {
                throw ConnectorToolError.ruleViolation("\(any.name) is a personal drill — use update_drill.")
            }
            throw ConnectorToolError.notFound("No library drill matches \"\(text)\". Use list_library.")
        }
        let candidates = named.prefix(8).map { "\($0.libraryActivity!.key) [\(Self.ref($0.id))]" }
        throw ConnectorToolError.badArguments("Several library drills match \"\(text)\" (the same name at several ages): \(candidates.joined(separator: ", ")). Pass the key or drill_id.")
    }

    private func lines(_ any: Any?, _ label: String) throws -> [String]? {
        guard let any else { return nil }
        guard let list = any as? [Any] else { throw ConnectorToolError.badArguments("\(label): a list of strings") }
        return list.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// A diagram in the play format (court + steps), plus `cones` per step.
    private func libraryDiagram(_ any: Any?) throws -> DrillDrawing? {
        guard let spec = any as? [String: Any] else {
            throw ConnectorToolError.badArguments("diagram: {\"court\": \"half\"|\"full\", \"steps\": [{\"caption\", \"text\", \"diagram\": {…}}]} — the get_play_drawing_guide format, plus \"cones\": [[x, y], …] per step.")
        }
        do {
            guard let court = try JournalPlayAuthoring.court(spec["court"] ?? "half") else {
                throw ConnectorToolError.badArguments("diagram.court: half or full")
            }
            let (plans, _) = try JournalPlayAuthoring.steps(spec["steps"], start: JournalPlayDiagram(), court: court,
                                                            label: "diagram.steps", required: true)
            let raw = spec["steps"] as? [Any] ?? []
            var steps: [DrillDrawing.Step] = []
            for (i, plan) in plans.enumerated() {
                var diagram = plan.diagram
                let stepSpec = (raw[i] as? [String: Any])?["diagram"] as? [String: Any]
                if let cones = stepSpec?["cones"] as? [Any] {
                    diagram.cones = try cones.enumerated().map { j, c in
                        guard let xy = c as? [Any], xy.count == 2,
                              let x = (xy[0] as? NSNumber)?.doubleValue, let y = (xy[1] as? NSNumber)?.doubleValue else {
                            throw ConnectorToolError.badArguments("diagram.steps[\(i)].cones[\(j)]: [x, y] in metres")
                        }
                        return JournalCourtPoint(x, y)
                    }
                }
                steps.append(DrillDrawing.Step(diagram: diagram, caption: plan.caption, text: plan.text))
            }
            return DrillDrawing(court: court, steps: steps)
        } catch let error as JournalPlayAuthoringError {
            throw ConnectorToolError.badArguments(error.localizedDescription)
        }
    }

    func libraryTools() -> [ConnectorTool] {
        let ref: [String: Any] = ["type": "string", "description": "the library key (\"U8|compete|The Ball Thief (Der Balldieb)\"), a drill_id, or an exact name"]
        let list: [String: Any] = ["type": "array", "items": ["type": "string"]]
        return [
            ConnectorTool(
                name: "list_library",
                description: """
                The bundled activity library (by age, block and type; rule options are not drills) with the \
                audit's flags: verification (verified | corrected | unverifiable | unchecked), drawn, zh_reviewed, \
                edited, series. Filter by age (U6 U7 U8 U10 U12 U14 U16), type (warmup ballMovement dribbling passing \
                footwork layups shooting rebounding oneOnOne defence teamPlay post guards games), verification, \
                drawn, edited, or a query over English and Chinese names. Read one in full with get_drill.
                """,
                schema: ["type": "object", "properties": [
                    "age": ["type": "string"], "type": ["type": "string"],
                    "verification": ["type": "string", "enum": ["verified", "corrected", "unverifiable", "unchecked"]],
                    "drawn": ["type": "boolean"], "edited": ["type": "boolean"], "query": ["type": "string"],
                    "offset": ["type": "integer"],
                ] as [String: Any]],
                category: .read,
                run: { [self] args in
                    let query = (args["query"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                    let rows: [(DrillItem, LibraryActivity)] = dataManager.drills.compactMap { d in
                        guard let a = d.libraryEntry else { return nil }
                        if let age = args["age"] as? String, a.age.rawValue.caseInsensitiveCompare(age) != .orderedSame { return nil }
                        if let type = args["type"] as? String, a.type.rawValue != type { return nil }
                        if let v = args["verification"] as? String, (a.verification ?? "unchecked") != v { return nil }
                        if let drawn = args["drawn"] as? Bool, (a.diagram != nil) != drawn { return nil }
                        if let edited = args["edited"] as? Bool, (a.edit != nil) != edited { return nil }
                        if !query.isEmpty, ![a.name, a.nameZh ?? "", a.key].contains(where: { $0.localizedCaseInsensitiveContains(query) }) { return nil }
                        return (d, a)
                    }.sorted { $0.1.key < $1.1.key }
                    let offset = max(0, args["offset"] as? Int ?? 0)
                    let page = rows.dropFirst(offset).prefix(80)
                    let counts = Dictionary(grouping: rows, by: { $0.1.verification ?? "unchecked" }).mapValues(\.count)
                    return ConnectorToolResult(
                        payload: Self.encode(["count": rows.count, "offset": offset, "by_verification": counts,
                                              "drills": page.map { libraryBrief($0.0, $0.1) },
                                              "more": rows.count > offset + page.count]),
                        summary: "listed library · \(rows.count)")
                }),

            ConnectorTool(
                name: "edit_library_drill",
                description: """
                Correct a LIBRARY drill. The library ships with the app and is re-seeded every launch, so this keeps a \
                REVIEWED EDIT beside it (synced; shown in the app at once; revert_library_edit removes it; Luther folds \
                accepted edits back into the library). Send only what changes: name, name_zh, description, \
                description_zh, steps / steps_zh, points / points_zh, variations / variations_zh (lists replace; a Chinese list must have as many \
                lines as its English), diagram (court + steps in the get_play_drawing_guide format, plus "cones": \
                [[x, y]] per step). ALWAYS give `note`: what the source says that the library got wrong. Accuracy \
                first: change only what the drill's source supports (get_drill shows the source). Edits to steps or \
                points without new Chinese drop the old Chinese for that list. Chinese you write is marked unreviewed.
                """,
                schema: ["type": "object", "properties": [
                    "drill": ref, "name": ["type": "string"], "name_zh": ["type": "string"],
                    "description": ["type": "string"], "description_zh": ["type": "string"],
                    "steps": list, "steps_zh": list, "points": list, "points_zh": list,
                    "variations": list, "variations_zh": list,
                    "diagram": ["type": "object"], "note": ["type": "string"],
                ] as [String: Any], "required": ["drill", "note"]],
                category: .sessionWrite,
                run: { [self] args in
                    let drill = try libraryDrill(args["drill"] as? String ?? "")
                    let note = (args["note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !note.isEmpty else { throw ConnectorToolError.badArguments("note: say what the source supports") }
                    var edit = LibraryEdit()
                    func text(_ k: String) -> String? {
                        (args[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                    }
                    edit.name = text("name"); edit.nameZh = text("name_zh")
                    edit.howItRuns = text("description"); edit.howItRunsZh = text("description_zh")
                    edit.steps = try lines(args["steps"], "steps"); edit.stepsZh = try lines(args["steps_zh"], "steps_zh")
                    edit.points = try lines(args["points"], "points"); edit.pointsZh = try lines(args["points_zh"], "points_zh")
                    edit.variations = try lines(args["variations"], "variations"); edit.variationsZh = try lines(args["variations_zh"], "variations_zh")
                    if args["diagram"] != nil { edit.diagram = try libraryDiagram(args["diagram"]) }
                    guard !edit.isEmpty else { throw ConnectorToolError.badArguments("nothing to change — send at least one field") }
                    let current = drill.libraryEntry!
                    let steps = edit.steps ?? current.steps ?? []
                    if let zh = edit.stepsZh, zh.count != steps.count {
                        throw ConnectorToolError.badArguments("steps_zh has \(zh.count) lines; the English steps have \(steps.count)")
                    }
                    let points = edit.points ?? current.points ?? []
                    if let zh = edit.pointsZh, zh.count != points.count {
                        throw ConnectorToolError.badArguments("points_zh has \(zh.count) lines; the English points have \(points.count)")
                    }
                    edit.note = note; edit.by = "claude"; edit.at = Date()
                    let merged = (drill.libraryEdit ?? LibraryEdit()).merged(with: edit)
                    dataManager.setLibraryEdit(drill.id, merged)
                    let after = drill.libraryActivity!.applying(merged)
                    return ConnectorToolResult(payload: Self.encode(["saved": libraryDetail(after)]),
                                               summary: "edited library drill \(after.name)")
                }),

            ConnectorTool(
                name: "revert_library_edit",
                description: "Remove the reviewed edit from a library drill: it reads the bundled library's text, Chinese and diagram again.",
                schema: ["type": "object", "properties": ["drill": ref] as [String: Any], "required": ["drill"]],
                category: .sessionWrite,
                run: { [self] args in
                    let drill = try libraryDrill(args["drill"] as? String ?? "")
                    guard drill.libraryEdit != nil else {
                        throw ConnectorToolError.ruleViolation("\(drill.localizedName) has no edit to revert.")
                    }
                    dataManager.setLibraryEdit(drill.id, nil)
                    return ConnectorToolResult(payload: Self.encode(["reverted": drill.libraryActivity!.key]),
                                               summary: "reverted library drill \(drill.name)")
                },
                destructive: true),

            ConnectorTool(
                name: "list_library_edits",
                description: "Every library drill with a reviewed edit, each with its fields as edited, its note, who and when — the list to fold back into the library.",
                schema: ["type": "object", "properties": [:] as [String: Any]],
                category: .read,
                run: { [self] _ in
                    let edited = dataManager.drills.compactMap { d -> [String: Any]? in
                        guard let a = d.libraryEntry, a.edit != nil else { return nil }
                        return libraryDetail(a)
                    }
                    return ConnectorToolResult(payload: Self.encode(["count": edited.count, "edits": edited]),
                                               summary: "listed library edits · \(edited.count)")
                }),
        ]
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
#endif
