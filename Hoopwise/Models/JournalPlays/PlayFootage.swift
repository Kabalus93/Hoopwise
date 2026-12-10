import Foundation
import Observation

// A PLAY'S GAME FOOTAGE (8 Dec 2026, Luther: "give me the ability to add short
// game footage to a play in plays — an actual visual representation of the
// play beyond the schema. Being able to scrub through, slow down and other
// tools to study footage is very important").
//
// The footage is a list of clips — the SAME `SessionClip` a private session and
// a media drill keep: each NAMES a video or photo in the coach's Photos library
// (the device's identifier and iCloud Photos' one), never a copy, with an
// optional line of what to look for.
//
// WHERE IT IS KEPT, with no schema change: JournalPlay has no spare field and a
// new one is a schema change (rule 5), so each play's list rides in ONE
// SDDrillMedia row with no drill — `kindRaw` "playFootage", the play's key and
// its clips as JSON in `caption` ("hoopwise-playclips:" + base64). Media rows
// are only ever read through their drill, so no screen (this build or an older
// one) lists it; it syncs like every row. A play is named by its plan key
// (`JournalPlay.planRef.key`: "starter:<key>" or "created:<ms>"), matched
// within a millisecond like a session plan's reference. Two devices that both
// add footage before syncing make two rows for one play: every row is read
// (the clips together, a clip never twice) and a write folds them into one.

nonisolated struct PlayFootageRecord: Codable, Equatable, Sendable {
    /// The play's plan key.
    var key: String
    var clips: [SessionClip]
}

nonisolated enum PlayFootage {
    /// `SDDrillMedia.kindRaw` of a footage row.
    static let kind = "playFootage"
    static let prefix = "hoopwise-playclips:"

    static func caption(_ record: PlayFootageRecord) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(record) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> PlayFootageRecord? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(PlayFootageRecord.self, from: data)
    }

    /// Whether two plan keys name the same play: equal, or two creation keys
    /// a millisecond apart (one device rounds its own date, another reads
    /// CloudKit's).
    static func sameKey(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let p = "created:"
        guard a.hasPrefix(p), b.hasPrefix(p),
              let x = Int64(a.dropFirst(p.count)), let y = Int64(b.dropFirst(p.count)) else { return false }
        return abs(x - y) <= 1
    }

    /// Every record of one play as one list: in the records' order, a clip
    /// (by id, or the same footage) never twice.
    static func merged(_ records: [PlayFootageRecord]) -> [SessionClip] {
        var out: [SessionClip] = []
        for clip in records.flatMap(\.clips)
        // Same footage = the same asset AND the same part of it: two cuts of
        // one film (Film Study, 10 Dec 2026) are two clips.
        where !out.contains(where: { $0.id == clip.id || ($0.media.sameAsset(as: clip.media) && $0.trim == clip.trim) }) {
            out.append(clip)
        }
        return out
    }

    /// The clips of the play named `key` among every stored record.
    static func clips(for key: String, in records: [PlayFootageRecord]) -> [SessionClip] {
        merged(records.filter { sameKey($0.key, key) })
    }
}

/// Every play's footage as last read from the store — what the play page, the
/// library's film mark and the clip viewer read.
@MainActor
@Observable
final class PlayFootageStore {
    static let shared = PlayFootageStore()
    private(set) var records: [PlayFootageRecord] = []

    func set(_ new: [PlayFootageRecord]) { records = new }

    func clips(for key: String) -> [SessionClip] { PlayFootage.clips(for: key, in: records) }
}
