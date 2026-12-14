import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
import ImageIO
import UniformTypeIdentifiers

// PLAYER STUDY (9 Dec 2026, Luther: "As I'm watching NBA games and really
// appreciate a player, I had an idea to break down favourite players and learn
// the way they move, shoot, attack the basket, and all these other little
// things that make their game special … a repository of a player's series of
// clips by aspects of the game: his jump shot, footwork etc. media centred but
// also with room to write down observations about the particular clip and the
// category").
//
// A STUDIED PLAYER is somebody the coach watches, not somebody the coach
// trains — never a Student, never a Player (those are the coach's own
// athletes). Each has ASPECTS of their game ("Jump shot", "Footwork"), and an
// aspect has CLIPS and CUES:
// · the clips are the SAME `SessionClip` a private session, a media drill and
//   a play keep — a video or photo NAMED in the coach's Photos library, never
//   a copy, each with its own "what to look for";
// · the cues are what the coach takes from those clips, one short line each —
//   the observation about the category, in the form a session can use.
// The player carries one more line: what makes their game theirs.
//
// WHERE IT IS KEPT, with no schema change (rule 5): ONE SDDrillMedia row a
// studied player, with no drill — `kindRaw` "playerStudy", the player as JSON
// in `caption` ("hoopwise-study:" + base64) and their portrait, a small JPEG,
// in `remoteURL` ("hoopwise-studyface:" + base64). Media rows are only ever
// read through their drill, so no screen (this build or an older one) lists
// it; it syncs like every row. The idiom of PlayFootage and
// OrganizationIdentity.

/// One part of a studied player's game.
nonisolated struct StudyAspect: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String = ""
    /// The one of the eight skills it belongs to (`DrillAttribute` raw value),
    /// when the coach says so.
    var skill: String?
    /// What the coach takes from the clips, one short line each.
    var cues: [String] = []
    /// The footage, in the coach's order.
    var clips: [SessionClip] = []

    init(id: UUID = UUID(), name: String, skill: String? = nil, cues: [String] = [], clips: [SessionClip] = []) {
        self.id = id
        self.name = name
        self.skill = skill
        self.cues = cues
        self.clips = clips
    }

    /// Tolerant: a record written by a build that knows fewer (or more) keys
    /// still reads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        skill = try? c.decodeIfPresent(String.self, forKey: .skill)
        cues = (try? c.decodeIfPresent([String].self, forKey: .cues)) ?? []
        clips = (try? c.decodeIfPresent([SessionClip].self, forKey: .clips)) ?? []
    }

    var attribute: DrillAttribute? { skill.flatMap(DrillAttribute.init(rawValue:)) }
}

/// A player the coach studies.
nonisolated struct StudyPlayer: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String = ""
    /// The line under the name — team, position — in the coach's words.
    var detail: String = ""
    /// What makes their game theirs.
    var signature: String = ""
    var aspects: [StudyAspect] = []
    var createdAt = Date()

    init(id: UUID = UUID(), name: String, detail: String = "", signature: String = "",
         aspects: [StudyAspect] = [], createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.detail = detail
        self.signature = signature
        self.aspects = aspects
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? ""
        signature = (try? c.decodeIfPresent(String.self, forKey: .signature)) ?? ""
        aspects = (try? c.decodeIfPresent([StudyAspect].self, forKey: .aspects)) ?? []
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date(timeIntervalSince1970: 0)
    }

    /// Every clip filed under this player.
    var clipCount: Int { aspects.reduce(0) { $0 + $1.clips.count } }

    /// Every moment marked in this player's clips (step 2 — ClipMoments.swift).
    var momentCount: Int { aspects.reduce(0) { $0 + SessionClips.momentCount($1.clips) } }

    func aspect(_ id: UUID) -> StudyAspect? { aspects.first { $0.id == id } }
}

nonisolated enum PlayerStudy {
    /// `SDDrillMedia.kindRaw` of a studied player's row.
    static let kind = "playerStudy"
    static let prefix = "hoopwise-study:"
    static let portraitPrefix = "hoopwise-studyface:"

    // MARK: Stored form

    static func caption(_ player: StudyPlayer) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(player) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> StudyPlayer? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(StudyPlayer.self, from: data)
    }

    static func storedPortrait(_ jpeg: Data?) -> String? {
        guard let jpeg, !jpeg.isEmpty else { return nil }
        return portraitPrefix + jpeg.base64EncodedString()
    }

    static func decodePortrait(_ stored: String?) -> Data? {
        guard let stored, stored.hasPrefix(portraitPrefix) else { return nil }
        return Data(base64Encoded: String(stored.dropFirst(portraitPrefix.count)))
    }

    /// The records as the list on screen: one entry a player (of two records
    /// with one id the FIRST given is kept — pass the newest first), by name.
    static func listed(_ records: [StudyPlayer]) -> [StudyPlayer] {
        var seen = Set<UUID>()
        return records
            .filter { seen.insert($0.id).inserted }
            .sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.createdAt < $1.createdAt : order == .orderedAscending
            }
    }

    // MARK: Portrait

    /// The largest stored portrait (the row syncs through CloudKit).
    static let maxPortraitBytes = 120_000

    /// Any picked image as the stored portrait: a JPEG, its long side at most
    /// 480 px, made smaller until it fits `maxPortraitBytes`.
    static func preparedPortrait(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        for side in [480, 360, 240] {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            let quality: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.8]
            CGImageDestinationAddImage(dest, image, quality as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return nil }
            if out.length <= maxPortraitBytes { return out as Data }
        }
        return nil
    }

    /// One or two letters for a player without a portrait.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first?.first else { return "" }
        if words.count > 1, let last = words.last?.first {
            return (String(first) + String(last)).uppercased()
        }
        return String(first).uppercased()
    }

    // MARK: Aspects

    /// The aspects offered first, with the skill each belongs to.
    struct Starter: Hashable, Sendable {
        let english: String
        let chinese: String
        /// `DrillAttribute` raw value, when the aspect is one skill's.
        let skill: String?

        func name(chinese zh: Bool) -> String { zh ? chinese : english }
    }

    static let starters: [Starter] = [
        Starter(english: "Jump shot", chinese: "跳投", skill: "shooting"),
        Starter(english: "Footwork", chinese: "脚步", skill: "footwork"),
        Starter(english: "Finishing", chinese: "终结", skill: "finishing"),
        Starter(english: "Handle", chinese: "控球", skill: "ballHandling"),
        Starter(english: "Passing", chinese: "传球", skill: "passing"),
        Starter(english: "Playmaking", chinese: "组织", skill: "playmaking"),
        Starter(english: "Off-ball movement", chinese: "无球跑动", skill: "gameIQ"),
        Starter(english: "Defense", chinese: "防守", skill: "defense"),
        Starter(english: "Pace & deception", chinese: "节奏与假动作", skill: nil),
    ]

    /// The aspects a new player starts with unless the coach chooses others:
    /// the three Luther named.
    static let defaultStarters: [Starter] = Array(starters.prefix(3))

    private static func folded(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Whether the player already has an aspect of this name (in either
    /// language for a starter).
    static func has(_ starter: Starter, in player: StudyPlayer) -> Bool {
        let names = Set(player.aspects.map { folded($0.name) })
        return names.contains(folded(starter.english)) || names.contains(folded(starter.chinese))
    }

    /// The starters this player does not have yet.
    static func suggestions(for player: StudyPlayer) -> [Starter] {
        starters.filter { !has($0, in: player) }
    }

    /// A new aspect at the end. A blank name adds nothing; a name the player
    /// already has is not added twice.
    static func adding(aspect name: String, skill: String?, to player: StudyPlayer) -> StudyPlayer {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !player.aspects.contains(where: { folded($0.name) == folded(clean) }) else { return player }
        var out = player
        out.aspects.append(StudyAspect(name: clean, skill: skill))
        return out
    }

    /// The aspect moved one place earlier (−1) or later (+1); unchanged at an end.
    static func moving(aspect id: UUID, by step: Int, in player: StudyPlayer) -> StudyPlayer {
        guard let i = player.aspects.firstIndex(where: { $0.id == id }) else { return player }
        let j = i + step
        guard player.aspects.indices.contains(j) else { return player }
        var out = player
        out.aspects.swapAt(i, j)
        return out
    }

    // MARK: Cues

    /// The cue at `index` now reads `text`; blank removes it. An index past
    /// the end with text adds a cue.
    static func setting(cue index: Int, to text: String, in cues: [String]) -> [String] {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = cues
        if out.indices.contains(index) {
            if clean.isEmpty { out.remove(at: index) } else { out[index] = clean }
        } else if !clean.isEmpty {
            out.append(clean)
        }
        return out
    }
}

/// Every studied player as last read from the store — what the Hub row, the
/// list, a player's page and the clip viewer read.
@MainActor
@Observable
final class PlayerStudyStore {
    static let shared = PlayerStudyStore()
    private(set) var players: [StudyPlayer] = []
    private(set) var portraits: [UUID: Data] = [:]
    /// The portraits decoded once, not on every draw.
    private var images: [UUID: PlatformImage] = [:]

    func set(_ new: [StudyPlayer], portraits newPortraits: [UUID: Data]) {
        players = new
        guard newPortraits != portraits else { return }
        var decoded: [UUID: PlatformImage] = [:]
        for (id, data) in newPortraits {
            if portraits[id] == data, let kept = images[id] {
                decoded[id] = kept
            } else if let image = PlatformImage(data: data) {
                decoded[id] = image
            }
        }
        portraits = newPortraits
        images = decoded
    }

    func player(_ id: UUID) -> StudyPlayer? { players.first { $0.id == id } }

    func image(for id: UUID) -> PlatformImage? { images[id] }

    func clips(player: UUID, aspect: UUID) -> [SessionClip] {
        self.player(player)?.aspect(aspect)?.clips ?? []
    }
}
