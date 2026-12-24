import Foundation
import Observation

// THE COACH'S CHANGES TO A PHASE GRID (22 Dec 2026).
//
// A place is age | level | phase | session | stage, or the same with a class
// id in front. A place can be filled with drills (library, personal, or a
// written name), stretched across later sessions, or cleared. "Back" is kept
// as `.guide` so an older copy cannot come back.
//
// WHERE IT IS KEPT, with no schema change: ONE SDDrillMedia row with no drill,
// kind "guidePhaseGrid", the changes as JSON in `caption` ("hoopwise-phasegrid:"
// + base64). Same pattern as the weekly sheet. Newest change of a place wins
// across rows; a write folds them into one.

nonisolated struct GuidePhaseGridDrill: Codable, Hashable, Sendable {
    var name: String = ""
    var nameZh: String? = nil
    var drillId: UUID? = nil
    var libraryKey: String? = nil
    /// Last session this drill covers. nil means the box's own `through`.
    var through: Int? = nil

    init(name: String = "", nameZh: String? = nil, drillId: UUID? = nil, libraryKey: String? = nil, through: Int? = nil) {
        self.name = name
        self.nameZh = nameZh
        self.drillId = drillId
        self.libraryKey = libraryKey
        self.through = through
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        nameZh = try? c.decodeIfPresent(String.self, forKey: .nameZh)
        drillId = try? c.decodeIfPresent(UUID.self, forKey: .drillId)
        libraryKey = try? c.decodeIfPresent(String.self, forKey: .libraryKey)
        through = try? c.decodeIfPresent(Int.self, forKey: .through)
    }

    func title(chinese: Bool) -> String {
        chinese ? (nameZh?.isEmpty == false ? nameZh! : name) : (name.isEmpty ? (nameZh ?? "") : name)
    }
}

// Stored at a separate "rules" place so moving or clearing game drills
// never changes the constraints. Class decisions follow Guide decisions.
nonisolated struct PhaseRuleChange: Codable, Hashable, Sendable {
    let text: String
    let libraryKey: String?
    let removed: Bool

    var key: String {
        libraryKey.map { "lib:" + $0 } ?? "text:" + text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

nonisolated struct GuidePhaseGridReplacement: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case drills
        case empty
        case guide
    }

    var kind: Kind
    var drills: [GuidePhaseGridDrill] = []
    var ruleChanges: [PhaseRuleChange]?
    /// Last session this box covers (same as `session` when it is one column).
    var through: Int = 0
    var editedAt: Date = Date()

    init(kind: Kind, drills: [GuidePhaseGridDrill] = [], through: Int = 0, editedAt: Date = Date()) {
        self.kind = kind
        self.drills = drills
        self.through = through
        self.editedAt = editedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .guide
        drills = (try? c.decode([GuidePhaseGridDrill].self, forKey: .drills)) ?? []
        ruleChanges = try? c.decodeIfPresent([PhaseRuleChange].self, forKey: .ruleChanges)
        through = (try? c.decode(Int.self, forKey: .through)) ?? 0
        editedAt = (try? c.decode(Date.self, forKey: .editedAt)) ?? .distantPast
    }

    var changes: Bool { kind != .guide }
}

nonisolated struct GuidePhaseGridShape: Codable, Equatable, Sendable {
    /// "U6|C" → sessions in one phase. Missing uses the Guide's 20.
    var sessionsPerPhase: [String: Int] = [:]
    /// "U6|C" → how many phases that level has. Missing uses the pathway.
    var phaseCount: [String: Int] = [:]

    static func key(age: String, track: String) -> String { "\(age)|\(track)" }

    func sessions(age: String, track: String) -> Int {
        let n = sessionsPerPhase[Self.key(age: age, track: track)] ?? Guide.shared.ages.sessionsPerPhase
        return min(40, max(1, n))
    }

    func phases(age: String, track: String, fallback: Int) -> Int {
        let n = phaseCount[Self.key(age: age, track: track)] ?? fallback
        return min(12, max(1, n))
    }
}

nonisolated struct GuidePhaseGridEditsRecord: Codable, Equatable, Sendable {
    var edits: [String: GuidePhaseGridReplacement] = [:]
    var shape: GuidePhaseGridShape = GuidePhaseGridShape()

    init(edits: [String: GuidePhaseGridReplacement] = [:], shape: GuidePhaseGridShape = GuidePhaseGridShape()) {
        self.edits = edits
        self.shape = shape
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        edits = (try? c.decode([String: GuidePhaseGridReplacement].self, forKey: .edits)) ?? [:]
        shape = (try? c.decode(GuidePhaseGridShape.self, forKey: .shape)) ?? GuidePhaseGridShape()
    }
}

nonisolated enum GuidePhaseGridEdits {
    static let kind = "guidePhaseGrid"
    static let prefix = "hoopwise-phasegrid:"

    static func caption(_ record: GuidePhaseGridEditsRecord) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(record) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> GuidePhaseGridEditsRecord? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(GuidePhaseGridEditsRecord.self, from: data)
    }

    static func merged(_ records: [GuidePhaseGridEditsRecord]) -> [String: GuidePhaseGridReplacement] {
        var out: [String: GuidePhaseGridReplacement] = [:]
        for record in records {
            for (place, r) in record.edits where (out[place]?.editedAt ?? .distantPast) <= r.editedAt {
                out[place] = r
            }
        }
        return out
    }

    static func guidePlace(age: String, track: String, phase: Int, session: Int, stage: String) -> String {
        "\(age)|\(track)|p\(phase)|s\(session)|\(stage)"
    }

    static func classPlace(programId: UUID, age: String, track: String, phase: Int, session: Int, stage: String) -> String {
        "\(programId.uuidString)|\(age)|\(track)|p\(phase)|s\(session)|\(stage)"
    }

    /// The edit that covers `session` for this stage, looking back through a stretch.
    static func covering(_ edits: [String: GuidePhaseGridReplacement],
                         placeFor: (Int) -> String, session: Int) -> (start: Int, edit: GuidePhaseGridReplacement)? {
        for start in stride(from: session, through: 1, by: -1) {
            guard let edit = edits[placeFor(start)], edit.changes else { continue }
            let end = max(edit.through, start)
            if session <= end { return (start, edit) }
        }
        return nil
    }

    /// A stretch written before each drill kept its own end: the whole box moved together.
    static func isWholeBoxStretch(_ edit: GuidePhaseGridReplacement, start: Int) -> Bool {
        edit.through > start && edit.drills.allSatisfy { $0.through == nil }
    }

    static func drillEnd(_ drill: GuidePhaseGridDrill, edit: GuidePhaseGridReplacement, start: Int) -> Int {
        max(drill.through ?? max(edit.through, start), start)
    }
}

@MainActor
@Observable
final class GuidePhaseGridEditStore {
    static let shared = GuidePhaseGridEditStore()
    private(set) var edits: [String: GuidePhaseGridReplacement] = [:]
    private(set) var shape = GuidePhaseGridShape()

    func set(_ new: [String: GuidePhaseGridReplacement]) { edits = new }

    func set(edits new: [String: GuidePhaseGridReplacement], shape newShape: GuidePhaseGridShape) {
        edits = new
        shape = newShape
    }
}
