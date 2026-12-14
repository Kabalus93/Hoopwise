import Foundation

// MARK: - Reviewed edits to library drills (30 Nov 2026, Luther)
//
// "Expose source, Chinese text, diagrams and editing of library drills through
// the MCP tools, so Claude in chat can review your work independently."
//
// A library drill is re-seeded from the bundled library every launch, so an
// edit written into its name or description would be overwritten. An edit is
// therefore kept BESIDE the library text, as one synced tag on the drill
// (`libedit:<base64 JSON>`, the same idiom as `track:` — no schema change),
// and every reader of a library drill's words goes through
// `DrillItem.libraryEntry`, which is the library row with the edit laid over
// it. The re-seed keeps the tag. An edit is reverted by removing the tag, and
// it is folded back into tools/library/ (and then removed) once Luther has
// accepted it.

nonisolated struct LibraryEdit: Codable, Equatable, Sendable {
    var name: String? = nil
    var nameZh: String? = nil
    var howItRuns: String? = nil
    var howItRunsZh: String? = nil
    var steps: [String]? = nil
    var stepsZh: [String]? = nil
    var points: [String]? = nil
    var pointsZh: [String]? = nil
    var variations: [String]? = nil
    var variationsZh: [String]? = nil
    var diagram: DrillDrawing? = nil
    /// Why the edit was made ("the source says ten passes, not twenty").
    var note: String? = nil
    /// Who made it: "claude", "coach".
    var by: String? = nil
    var at: Date? = nil

    var isEmpty: Bool {
        name == nil && nameZh == nil && howItRuns == nil && howItRunsZh == nil && steps == nil
            && stepsZh == nil && points == nil && pointsZh == nil && variations == nil && variationsZh == nil
            && diagram == nil
    }

    /// The fields this edit changes, for listing ("name, steps, diagram").
    var changedFields: [String] {
        var out: [String] = []
        if name != nil { out.append("name") }
        if nameZh != nil { out.append("name_zh") }
        if howItRuns != nil { out.append("description") }
        if howItRunsZh != nil { out.append("description_zh") }
        if steps != nil { out.append("steps") }
        if stepsZh != nil { out.append("steps_zh") }
        if points != nil { out.append("points") }
        if pointsZh != nil { out.append("points_zh") }
        if variations != nil { out.append("variations") }
        if variationsZh != nil { out.append("variations_zh") }
        if diagram != nil { out.append("diagram") }
        return out
    }

    /// Lays `other` over this edit: a field `other` sets wins.
    func merged(with other: LibraryEdit) -> LibraryEdit {
        var out = self
        if let v = other.name { out.name = v }
        if let v = other.nameZh { out.nameZh = v }
        if let v = other.howItRuns { out.howItRuns = v }
        if let v = other.howItRunsZh { out.howItRunsZh = v }
        if let v = other.steps { out.steps = v }
        if let v = other.stepsZh { out.stepsZh = v }
        if let v = other.points { out.points = v }
        if let v = other.pointsZh { out.pointsZh = v }
        if let v = other.variations { out.variations = v }
        if let v = other.variationsZh { out.variationsZh = v }
        if let v = other.diagram { out.diagram = v }
        if let v = other.note { out.note = v }
        if let v = other.by { out.by = v }
        if let v = other.at { out.at = v }
        return out
    }
}

extension LibraryActivity {
    /// This row with `edit` laid over it. An edit to the English steps or
    /// points that leaves their Chinese behind drops the Chinese (it no
    /// longer says the same thing) unless the edit gives new Chinese too.
    func applying(_ edit: LibraryEdit?) -> LibraryActivity {
        guard let edit, !edit.isEmpty else { return self }
        var a = self
        if let v = edit.name { a.name = v }
        if let v = edit.nameZh { a.nameZh = v }
        if let v = edit.howItRuns { a.howItRuns = v; if edit.howItRunsZh == nil { a.howItRunsZh = "" } }
        if let v = edit.howItRunsZh { a.howItRunsZh = v }
        if let v = edit.steps { a.steps = v; a.stepsZh = edit.stepsZh }
        else if let v = edit.stepsZh { a.stepsZh = v }
        if let v = edit.points { a.points = v; a.pointsZh = edit.pointsZh }
        else if let v = edit.pointsZh { a.pointsZh = v }
        if let v = edit.variations { a.variations = v; a.variationsZh = edit.variationsZh }
        else if let v = edit.variationsZh { a.variationsZh = v }
        if let v = edit.diagram { a.diagram = v; a.notDrawn = nil }
        a.edit = edit
        // Chinese written in an edit is unreviewed by definition.
        if edit.nameZh != nil || edit.howItRunsZh != nil || edit.stepsZh != nil || edit.pointsZh != nil
            || edit.variationsZh != nil {
            a.zhReviewed = false
        }
        return a
    }
}

extension DrillItem {
    static let libraryEditPrefix = "libedit:"

    /// The reviewed edit kept on this library drill, if any.
    var libraryEdit: LibraryEdit? { Self.libraryEdit(in: tags) }

    static func libraryEdit(in tags: [String]) -> LibraryEdit? {
        guard let tag = tags.first(where: { $0.hasPrefix(libraryEditPrefix) }),
              let data = Data(base64Encoded: String(tag.dropFirst(libraryEditPrefix.count))) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LibraryEdit.self, from: data)
    }

    /// `tags` with the edit replaced (nil or empty removes it).
    static func tags(_ tags: [String], libraryEdit edit: LibraryEdit?) -> [String] {
        var out = tags.filter { !$0.hasPrefix(libraryEditPrefix) }
        if let edit, !edit.isEmpty {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(edit) {
                out.append(libraryEditPrefix + data.base64EncodedString())
            }
        }
        return out
    }

    /// The library row this drill reads its words from: the bundled row with
    /// any reviewed edit laid over it. nil for a drill not from the library.
    var libraryEntry: LibraryActivity? { libraryActivity?.applying(libraryEdit) }
}
