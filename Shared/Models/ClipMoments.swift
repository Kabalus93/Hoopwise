import Foundation

// MOMENTS AND TRIM (Player Study step 2, 9 Dec 2026, Luther: "go ahead with
// step 2"). A studied clip is often a long screen recording of a game, and the
// thing worth studying is a few seconds inside it.
//
// · A MOMENT is a named time mark inside a clip, with its own note: "0:07 —
//   plants the outside foot". One with an END is a stretch: opening it repeats
//   just that (the coaching player's own A/B loop).
// · A TRIM is an in and an out point: the clip opens and plays only that part,
//   and the scrub bar covers it. The footage in Photos is never edited or
//   copied — two times are stored, and removing them shows the whole clip.
//
// Both ride on the shared `SessionClip` (optional keys, written only when
// set — no schema change), so a private session's clips, a media drill's, a
// play's footage and a studied player's all get them from the one viewer.
// EVERY TIME IS IN SECONDS FROM THE START OF THE WHOLE CLIP, never of its
// trimmed part: a moment keeps its place whatever the trim does, and a moment
// outside a new trim is kept (shown as outside), never deleted.
//
// Everything here is pure (ClipMomentsTests).

/// A named time mark inside a clip.
nonisolated struct ClipMoment: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String = ""
    /// Seconds from the start of the whole clip.
    var time: Double = 0
    /// When set, the moment is a stretch from `time` to here, and opening it
    /// repeats just that.
    var end: Double?
    /// What to see there — the coach's words, optional.
    var note: String?

    init(id: UUID = UUID(), name: String, time: Double, end: Double? = nil, note: String? = nil) {
        self.id = id
        self.name = name
        self.time = time
        self.end = end
        self.note = note
    }

    /// Tolerant: a moment written by a build that knows fewer (or more) keys
    /// still reads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        time = (try? c.decodeIfPresent(Double.self, forKey: .time)) ?? 0
        end = try? c.decodeIfPresent(Double.self, forKey: .end)
        note = try? c.decodeIfPresent(String.self, forKey: .note)
    }

    /// The note, trimmed; nil when there is none.
    var trimmedNote: String? {
        let t = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

/// The part of a clip that plays: its in and out points, in seconds from the
/// start of the whole clip.
nonisolated struct ClipTrim: Codable, Hashable, Sendable {
    var start: Double
    var end: Double
}

/// A clip's clock: the arithmetic the coaching player, the scrub bar and the
/// moments share.
nonisolated enum ClipTime {
    static func clamped(_ seconds: Double, to duration: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        return min(max(0, seconds), max(0, duration))
    }

    /// "0:03.4" — tenths matter when a moment is being shown.
    static func label(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds.isFinite ? seconds : 0) * 10).rounded())
        let secs = (tenths / 10) % 60
        return "\(tenths / 600):" + (secs < 10 ? "0" : "") + "\(secs).\(tenths % 10)"
    }

    /// A stretch to repeat: both ends given, in order, at least two frames
    /// apart, inside the clip — else nil.
    static func loopRange(start: Double?, end: Double?, frame: Double, duration: Double) -> ClosedRange<Double>? {
        guard let start, let end else { return nil }
        let a = clamped(start, to: duration), b = clamped(end, to: duration)
        guard b - a >= max(frame, 0) * 2, b > a else { return nil }
        return a...b
    }
}

nonisolated enum ClipMoments {
    /// The shortest part worth playing or repeating: two frames.
    static func shortest(frame: Double) -> Double { max(frame.isFinite ? frame : 0, 0) * 2 }

    // MARK: Trim

    /// The trim as it is stored: in order, inside the clip, at least two
    /// frames long. Nil when it is not usable — and when it is the whole clip
    /// (within half a frame of both ends), which needs no trim.
    static func trim(start: Double, end: Double, duration: Double, frame: Double) -> ClipTrim? {
        guard start.isFinite, end.isFinite, duration.isFinite, duration > 0 else { return nil }
        let a = ClipTime.clamped(min(start, end), to: duration)
        let b = ClipTime.clamped(max(start, end), to: duration)
        guard b - a >= shortest(frame: frame), b > a else { return nil }
        let half = max(frame.isFinite ? frame : 0, 0) / 2
        if a <= half, b >= duration - half { return nil }
        return ClipTrim(start: a, end: b)
    }

    /// The part that plays: a usable trim, else the whole clip.
    static func window(_ trim: ClipTrim?, duration: Double, frame: Double) -> ClosedRange<Double> {
        let whole = 0...max(0, duration.isFinite ? duration : 0)
        guard let trim, let kept = self.trim(start: trim.start, end: trim.end, duration: duration, frame: frame) else {
            return whole
        }
        return kept.start...kept.end
    }

    /// Whether the clip plays less than all of itself.
    static func isTrimmed(_ trim: ClipTrim?, duration: Double, frame: Double) -> Bool {
        guard let trim else { return false }
        return self.trim(start: trim.start, end: trim.end, duration: duration, frame: frame) != nil
    }

    /// The clip now starts at `time`. An in point at or past the out point
    /// puts the out point back at the clip's end; one that would leave less
    /// than two frames changes nothing.
    static func settingStart(_ time: Double, of trim: ClipTrim?, duration: Double, frame: Double) -> ClipTrim? {
        guard time.isFinite, duration.isFinite, duration > 0 else { return trim }
        let a = ClipTime.clamped(time, to: duration)
        var b = ClipTime.clamped(trim?.end ?? duration, to: duration)
        if b - a < shortest(frame: frame) { b = duration }
        guard b - a >= shortest(frame: frame), b > a else { return trim }
        return self.trim(start: a, end: b, duration: duration, frame: frame)
    }

    /// The clip now ends at `time`. An out point at or before the in point
    /// puts the in point back at the clip's start; one that would leave less
    /// than two frames changes nothing.
    static func settingEnd(_ time: Double, of trim: ClipTrim?, duration: Double, frame: Double) -> ClipTrim? {
        guard time.isFinite, duration.isFinite, duration > 0 else { return trim }
        let b = ClipTime.clamped(time, to: duration)
        var a = ClipTime.clamped(trim?.start ?? 0, to: duration)
        if b - a < shortest(frame: frame) { a = 0 }
        guard b - a >= shortest(frame: frame), b > a else { return trim }
        return self.trim(start: a, end: b, duration: duration, frame: frame)
    }

    // MARK: A place in the part that plays

    static func clamped(_ time: Double, to window: ClosedRange<Double>) -> Double {
        guard time.isFinite else { return window.lowerBound }
        return min(max(window.lowerBound, time), window.upperBound)
    }

    /// Where `time` stands in the part that plays, 0…1 — what the scrub bar draws.
    static func share(of time: Double, in window: ClosedRange<Double>) -> Double {
        let length = window.upperBound - window.lowerBound
        guard length > 0, time.isFinite else { return 0 }
        return min(max(0, (time - window.lowerBound) / length), 1)
    }

    /// The time at `share` (0…1) of the part that plays — where a touch on
    /// the scrub bar lands.
    static func time(atShare share: Double, in window: ClosedRange<Double>) -> Double {
        let s = share.isFinite ? min(max(0, share), 1) : 0
        return window.lowerBound + s * (window.upperBound - window.lowerBound)
    }

    // MARK: Moments

    /// A moment as it is stored: the name and note trimmed, the time inside
    /// the clip, an end kept only when it is at least two frames later. Nil
    /// without a name. (A clip whose length is not known yet — `duration` 0 —
    /// keeps the times as given.)
    static func moment(id: UUID = UUID(), name: String, note: String?, time: Double, end: Double?,
                       duration: Double, frame: Double) -> ClipMoment? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, time.isFinite else { return nil }
        let known = duration.isFinite && duration > 0
        let at = known ? ClipTime.clamped(time, to: duration) : max(0, time)
        var stretch: Double?
        if let end, end.isFinite {
            let to = known ? ClipTime.clamped(end, to: duration) : max(0, end)
            if to - at >= shortest(frame: frame), to > at { stretch = to }
        }
        let words = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ClipMoment(id: id, name: clean, time: at, end: stretch, note: words.isEmpty ? nil : words)
    }

    /// In the clip's order: by time, a single frame before a stretch that
    /// starts with it, then by name.
    static func sorted(_ moments: [ClipMoment]) -> [ClipMoment] {
        moments.sorted { a, b in
            if a.time != b.time { return a.time < b.time }
            let ae = a.end ?? a.time, be = b.end ?? b.time
            if ae != be { return ae < be }
            let order = a.name.localizedStandardCompare(b.name)
            if order != .orderedSame { return order == .orderedAscending }
            return a.id.uuidString < b.id.uuidString
        }
    }

    /// `moment` in the list (replacing the one with its id), in the clip's order.
    static func setting(_ moment: ClipMoment, in moments: [ClipMoment]) -> [ClipMoment] {
        sorted(moments.filter { $0.id != moment.id } + [moment])
    }

    static func removing(_ id: UUID, from moments: [ClipMoment]) -> [ClipMoment] {
        moments.filter { $0.id != id }
    }

    /// Whether the moment lies in the part that plays (a stretch: all of it),
    /// within half a frame.
    static func isInside(_ moment: ClipMoment, window: ClosedRange<Double>, frame: Double) -> Bool {
        let slack = max(frame.isFinite ? frame : 0, 0) / 2
        return moment.time >= window.lowerBound - slack && (moment.end ?? moment.time) <= window.upperBound + slack
    }

    /// The stretch a moment repeats; nil for a single frame (or an end the
    /// clip is too short for).
    static func loop(of moment: ClipMoment, frame: Double, duration: Double) -> ClosedRange<Double>? {
        guard let end = moment.end else { return nil }
        return ClipTime.loopRange(start: moment.time, end: end, frame: frame, duration: duration)
    }

    /// "0:07.2", or "0:07.2–0:09.0" for a stretch.
    static func label(_ moment: ClipMoment) -> String {
        guard let end = moment.end, end > moment.time else { return ClipTime.label(moment.time) }
        return ClipTime.label(moment.time) + "–" + ClipTime.label(end)
    }

    /// The moment the picture is on: a stretch the time lies in (the one that
    /// started last), else a single frame within a frame and a half of it.
    static func current(at time: Double, in moments: [ClipMoment], frame: Double) -> ClipMoment? {
        guard time.isFinite else { return nil }
        let near = max(frame.isFinite ? frame : 0, 0) * 1.5
        let ordered = sorted(moments)
        if let point = ordered.last(where: { $0.end == nil && abs($0.time - time) <= near }) { return point }
        return ordered.last { moment in
            guard let end = moment.end else { return false }
            return time >= moment.time - near && time <= end + near
        }
    }

    /// The moments' names in a line for a card: "0:07.2 plants the outside
    /// foot · 0:12.0 release point", the first `limit` and "+N".
    static func summary(_ moments: [ClipMoment], limit: Int = 3) -> String? {
        let ordered = sorted(moments)
        guard !ordered.isEmpty else { return nil }
        var parts = ordered.prefix(max(1, limit)).map { ClipTime.label($0.time) + " " + $0.name }
        if ordered.count > parts.count { parts.append("+\(ordered.count - parts.count)") }
        return parts.joined(separator: " · ")
    }
}
