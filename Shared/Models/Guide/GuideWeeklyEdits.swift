import Foundation
import Observation

// THE COACH'S CHANGES TO THE WEEKLY SHEET (16 Dec 2026, Luther: "allow me to
// change things in it like if I don't like the drill change it with something
// else even if that's more appropriate in my opinion").
//
// Each item on the sheet that comes from the Guide has a PLACE: the age, the
// level, the phase and session (or the phase's routine / game) and which item
// it is — never the week, so a change stays put whatever the pace. A place can
// be SWAPPED for a drill (library or the coach's own: its name and key points
// are copied in, so the sheet reads it without the store), REWRITTEN in the
// coach's own words, or REMOVED. The Guide itself is never changed.
//
// WHERE IT IS KEPT, with no schema change: ONE SDDrillMedia row with no drill,
// kind "guideWeekly", the changes as JSON in `caption` ("hoopwise-weekly:" +
// base64). Media rows are only read through their drill, so no screen lists
// it; it syncs like every row. Two devices that change things before syncing
// make two rows: every row is read, the newest change of a place wins, and a
// write folds them into one. "Back to the Guide's" is kept as a change of its
// own (`.guide`), so an older copy of the place on another row cannot come back.

nonisolated struct GuideWeeklyReplacement: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// Swapped for a drill (library or the coach's own).
        case drill
        /// The coach's own words.
        case text
        /// Taken off the sheet.
        case removed
        /// Back to what the Guide says.
        case guide
    }

    var kind: Kind
    var name: String = ""
    var nameZh: String? = nil
    /// Key points, shown in the Details column.
    var points: [String] = []
    var pointsZh: [String]? = nil
    /// The drill it was swapped for (library drills: also `libraryKey`).
    var drillId: UUID? = nil
    var libraryKey: String? = nil
    var editedAt: Date = Date()

    init(kind: Kind, name: String = "", nameZh: String? = nil, points: [String] = [], pointsZh: [String]? = nil,
         drillId: UUID? = nil, libraryKey: String? = nil, editedAt: Date = Date()) {
        self.kind = kind
        self.name = name
        self.nameZh = nameZh
        self.points = points
        self.pointsZh = pointsZh
        self.drillId = drillId
        self.libraryKey = libraryKey
        self.editedAt = editedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .guide
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        nameZh = try? c.decodeIfPresent(String.self, forKey: .nameZh)
        points = (try? c.decode([String].self, forKey: .points)) ?? []
        pointsZh = try? c.decodeIfPresent([String].self, forKey: .pointsZh)
        drillId = try? c.decodeIfPresent(UUID.self, forKey: .drillId)
        libraryKey = try? c.decodeIfPresent(String.self, forKey: .libraryKey)
        editedAt = (try? c.decode(Date.self, forKey: .editedAt)) ?? .distantPast
    }

    /// Whether this replaces what the Guide says (`.guide` does not).
    var changes: Bool { kind != .guide }
}

nonisolated struct GuideWeeklyEditsRecord: Codable, Equatable, Sendable {
    var edits: [String: GuideWeeklyReplacement] = [:]
}

nonisolated enum GuideWeeklyEdits {
    /// `SDDrillMedia.kindRaw` of the row.
    static let kind = "guideWeekly"
    static let prefix = "hoopwise-weekly:"

    static func caption(_ record: GuideWeeklyEditsRecord) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(record) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> GuideWeeklyEditsRecord? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(GuideWeeklyEditsRecord.self, from: data)
    }

    /// Every row's changes as one: the newest change of a place wins.
    static func merged(_ records: [GuideWeeklyEditsRecord]) -> [String: GuideWeeklyReplacement] {
        var out: [String: GuideWeeklyReplacement] = [:]
        for record in records {
            for (place, r) in record.edits where (out[place]?.editedAt ?? .distantPast) <= r.editedAt {
                out[place] = r
            }
        }
        return out
    }

    // MARK: Places

    static func routine(age: String, track: String, phase: Int, rungs: [String]) -> String {
        "\(age)|\(track)|p\(phase)|routine|\(rungs.joined(separator: "+"))"
    }
    static func smallGame(age: String, track: String, phase: Int) -> String {
        "\(age)|\(track)|p\(phase)|smallgame"
    }
    static func session(age: String, track: String, phase: Int, session: Int, item: Int) -> String {
        "\(age)|\(track)|p\(phase)|s\(session)|a\(item)"
    }
    static func game(age: String, track: String, phase: Int, rung: String) -> String {
        "\(age)|\(track)|p\(phase)|game|\(rung)"
    }
    static func coachRule(age: String, track: String, phase: Int) -> String {
        "\(age)|\(track)|p\(phase)|rule"
    }
}

/// The coach's changes as last read from the store.
@MainActor
@Observable
final class GuideWeeklyEditStore {
    static let shared = GuideWeeklyEditStore()
    private(set) var edits: [String: GuideWeeklyReplacement] = [:]

    func set(_ new: [String: GuideWeeklyReplacement]) { edits = new }

    /// The places changed for one age (`.guide` left out).
    func changes(age: String) -> [String: GuideWeeklyReplacement] {
        edits.filter { $0.key.hasPrefix(age + "|") && $0.value.changes }
    }
}
