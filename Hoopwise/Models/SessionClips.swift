import Foundation

// A SESSION'S CLIPS (3 Dec 2026, Luther: "My private sessions should be a bit
// different in the planning. I want to be able to have a media vault for the
// session … add video clips that are stored in my photo (like student media
// vault). it syncs everywhere too since it's from photos … short videos and
// footage that I found, saved or screen recorded in there that I add while
// planning my private session and can check easily while coaching").
//
// A clip NAMES a video or photo in the coach's Photos library — never a copy
// (VaultPhoto: the device's identifier and iCloud Photos' one, which every
// device of the coach turns back into its own). The list rides in the
// session's curriculum JSON (`SessionCurriculum.clips`, its own key, written
// only when there are some — no schema change), in the coach's order.

nonisolated struct SessionClip: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var media: VaultPhoto
    /// What to look for in it — the coach's words, optional.
    var note: String?

    /// The note, trimmed; nil when there is none.
    var trimmedNote: String? {
        let t = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

nonisolated enum SessionClips {
    /// `new` added at the end, in the order given; one already in the list (by
    /// either identifier) is not added twice.
    static func adding(_ new: [VaultPhoto], to clips: [SessionClip]) -> [SessionClip] {
        var out = clips
        for photo in new where !out.contains(where: { $0.media.sameAsset(as: photo) }) {
            out.append(SessionClip(media: photo))
        }
        return out
    }

    /// The clip moved one place earlier (−1) or later (+1); unchanged at an end.
    static func moving(_ id: UUID, by step: Int, in clips: [SessionClip]) -> [SessionClip] {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return clips }
        let j = i + step
        guard clips.indices.contains(j) else { return clips }
        var out = clips
        out.swapAt(i, j)
        return out
    }
}
