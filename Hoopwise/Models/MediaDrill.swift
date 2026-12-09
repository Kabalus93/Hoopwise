import Foundation

// MEDIA DRILLS (3 Dec 2026, Luther: "In the drills library add a new section
// for media. where those drills can be stored. a media drill should have a
// description, a name, the option to have a diagram too."). A media drill is a
// PERSONAL DRILL whose teaching is footage: clips from the coach's Photos
// library (named, never copied — the same SessionClip a private session
// keeps), a name, a description and, when wanted, a court drawing like any
// drill's. No schema change: the drill is tagged `kind:media` and its clips
// ride in ONE synced tag `clips:<base64 JSON>` (the idiom of `track:`), so
// they reach every device and the footage itself comes through iCloud Photos.
// Being a drill, it goes into a session's plan like any other.

nonisolated extension DrillItem {
    static let mediaKindTag = "kind:media"
    static let clipsPrefix = "clips:"

    /// Filed in the library's Media drills section.
    var isMediaDrill: Bool { tags.contains(Self.mediaKindTag) }

    /// The drill's clips, in the coach's order.
    var clips: [SessionClip] { Self.from(tags: tags) }

    /// The clips a list of tags carries.
    static func from(tags: [String]) -> [SessionClip] {
        guard let tag = tags.first(where: { $0.hasPrefix(clipsPrefix) }),
              let data = Data(base64Encoded: String(tag.dropFirst(clipsPrefix.count))) else { return [] }
        return (try? JSONDecoder().decode([SessionClip].self, from: data)) ?? []
    }

    /// `tags` with these clips (none removes the tag). Sorted keys: the same
    /// clips give the same tag every time.
    static func tags(_ tags: [String], clips: [SessionClip]) -> [String] {
        var out = tags.filter { !$0.hasPrefix(clipsPrefix) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if !clips.isEmpty, let data = try? encoder.encode(clips) {
            out.append(clipsPrefix + data.base64EncodedString())
        }
        return out
    }

    /// A new media drill, ready for `addDrill`.
    static func mediaDrill(id: UUID = UUID(), name: String, description: String, clips: [SessionClip],
                           media: [DrillMedia] = []) -> DrillItem {
        var drill = DrillItem(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), category: .skills,
                              durationMinutes: 5,
                              description: description.trimmingCharacters(in: .whitespacesAndNewlines), media: media)
        drill.tags = DrillItem.tags(drill.tags + [mediaKindTag], clips: clips)
        return drill
    }
}

/// Whose clips: a session's (its curriculum), a media drill's (its tag), a
/// play's footage or one aspect of a studied player.
nonisolated enum ClipOwner: Hashable, Sendable {
    case session(UUID)
    case drill(UUID)
    /// A play's game footage, by its plan key (PlayFootage.swift).
    case play(String)
    /// One aspect of a studied player's game (PlayerStudy.swift).
    case study(player: UUID, aspect: UUID)

    /// The prefix of the accessibility identifiers on its screens.
    var idPrefix: String {
        switch self {
        case .session: return "session.clips"
        case .drill: return "drill.clips"
        case .play: return "play.clips"
        case .study: return "study.clips"
        }
    }
}
