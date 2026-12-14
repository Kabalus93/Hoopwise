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
    /// Named time marks inside it, each with its own note (Models/ClipMoments.
    /// swift — 9 Dec 2026). Nil when there are none: the key is written only
    /// when set. Read `allMoments`.
    var moments: [ClipMoment]?
    /// The part that plays: in and out points, the footage itself untouched.
    /// Nil = the whole clip.
    var trim: ClipTrim?

    /// The note, trimmed; nil when there is none.
    var trimmedNote: String? {
        let t = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// The clip's moments in its own order (none = empty).
    var allMoments: [ClipMoment] { ClipMoments.sorted(moments ?? []) }
}

nonisolated extension SessionClip {
    /// `id` and `media` as always; the keys step 2 added are read tolerantly —
    /// a moments list or a trim this build cannot read is no moments and no
    /// trim, never a clip list that fails to load. (In an extension, so the
    /// memberwise initializer stays.)
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        media = try c.decode(VaultPhoto.self, forKey: .media)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        let marks = try? c.decodeIfPresent([ClipMoment].self, forKey: .moments)
        moments = (marks?.isEmpty ?? true) ? nil : marks
        trim = try? c.decodeIfPresent(ClipTrim.self, forKey: .trim)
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

    // MARK: Moments and trim (Models/ClipMoments.swift)

    /// The moment set on that clip (added, or replacing the one with its id).
    static func setting(_ moment: ClipMoment, onClip id: UUID, in clips: [SessionClip]) -> [SessionClip] {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return clips }
        var out = clips
        out[i].moments = ClipMoments.setting(moment, in: out[i].moments ?? [])
        return out
    }

    /// The moment taken off that clip; a clip left without any stores none.
    static func removing(moment: UUID, fromClip id: UUID, in clips: [SessionClip]) -> [SessionClip] {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return clips }
        var out = clips
        let left = ClipMoments.removing(moment, from: out[i].moments ?? [])
        out[i].moments = left.isEmpty ? nil : left
        return out
    }

    /// That clip's in and out points (nil = the whole clip). Its moments are
    /// never touched: one outside the new part is kept.
    static func setting(trim: ClipTrim?, onClip id: UUID, in clips: [SessionClip]) -> [SessionClip] {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return clips }
        var out = clips
        out[i].trim = trim
        return out
    }

    /// Every moment marked in these clips.
    static func momentCount(_ clips: [SessionClip]) -> Int {
        clips.reduce(0) { $0 + ($1.moments?.count ?? 0) }
    }
}
