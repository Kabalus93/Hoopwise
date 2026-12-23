import Foundation

// THE FILM DESK'S CUTTING RULES (step 2; mockup sheets B2 and L1), pure so the
// window and the tests read the same thing.
//
// The range is an in and an out point, either missing. The ONE ACTION's label
// is worked out from the range, the film and whether a reel is attached —
// nothing else (sheet L1, Film view, its first six rows). Marking follows the
// old cutting window exactly: In drops an Out that would leave under two
// frames; Out with no In (or an In too close) puts In five seconds earlier.
// A new clip is the same FilmCut the old window writes.

nonisolated struct FilmDeskRange: Equatable, Sendable {
    var inPoint: Double?
    var outPoint: Double?

    var isEmpty: Bool { inPoint == nil && outPoint == nil }
    /// Both ends set: the card is open.
    var isClosed: Bool { inPoint != nil && outPoint != nil }

    /// I: the range starts at the playhead.
    mutating func markIn(at t: Double) {
        inPoint = t
        if let out = outPoint, out - t < FilmStudy.shortest { outPoint = nil }
    }

    /// O: the range closes at the playhead (In 5 s earlier when it has none).
    mutating func markOut(at t: Double) {
        if inPoint == nil || (inPoint ?? 0) > t - FilmStudy.shortest { inPoint = max(0, t - 5) }
        outPoint = t
    }

    /// A sweep across the strip, either way.
    mutating func sweep(from a: Double, to b: Double) {
        inPoint = min(a, b)
        outPoint = max(a, b)
    }

    mutating func clear() { inPoint = nil; outPoint = nil }

    /// The range in order and inside the film; nil when under two frames.
    func valid(duration: Double) -> (start: Double, end: Double)? {
        guard let a = inPoint, let b = outPoint else { return nil }
        return FilmStudy.cut(start: a, end: b, duration: duration)
    }
}

/// What the one action button says (and does) in Film view.
nonisolated enum FilmDeskAction: Equatable, Sendable {
    case markIn, markOut, addClip, addToReel, tooShort
    /// A saved clip is open: changed → Save, unchanged → Done (sheet L1).
    case save, done
    /// A highlight is open (game film): the next one (sheet L1).
    case next

    static func make(range: FilmDeskRange, duration: Double, reelAttached: Bool,
                     editing: Bool = false, changed: Bool = false, highlight: Bool = false) -> FilmDeskAction {
        if editing && highlight && !changed { return .next }
        if editing {
            guard range.valid(duration: duration) != nil else { return .tooShort }
            return changed ? .save : .done
        }
        if range.inPoint == nil && range.outPoint == nil { return .markIn }
        if range.outPoint == nil { return .markOut }
        guard range.valid(duration: duration) != nil else { return .tooShort }
        return reelAttached ? .addToReel : .addClip
    }

    /// It commits something (drawn in the "do" blue).
    var commits: Bool { self == .addClip || self == .addToReel || self == .save }

    func title(chinese: Bool) -> String {
        switch self {
        case .markIn: chinese ? "入点" : "Mark In"
        case .markOut: chinese ? "出点" : "Mark Out"
        case .addClip: chinese ? "添加片段" : "Add Clip"
        case .addToReel: chinese ? "加入剪辑" : "Add to the Reel"
        case .tooShort: chinese ? "太短" : "Too short"
        case .save: chinese ? "保存" : "Save"
        case .done: chinese ? "完成" : "Done"
        case .next: chinese ? "下一个" : "Next"
        }
    }

    /// The key shown beside the label.
    var key: String {
        switch self {
        case .markIn: "I"
        case .markOut: "O"
        case .addClip, .addToReel, .save: "⌘↩"
        case .done: "esc"
        case .next: "↓"
        case .tooShort: ""
        }
    }
}

enum FilmDeskCutting {
    /// While a range is open the strip shows about this many seconds around it,
    /// so one frame is draggable (sheet B2 ⑥; a starting value).
    static let zoomSpan: Double = 30

    /// The part of the film the strip shows: the whole film, or — with a closed
    /// range — about `zoomSpan` seconds around it (wider for a long range),
    /// kept inside the film.
    static func window(range: FilmDeskRange, duration: Double) -> ClosedRange<Double> {
        guard duration > 0 else { return 0...1 }
        guard let a = range.inPoint, let b = range.outPoint else { return 0...duration }
        let lo = min(a, b), hi = max(a, b)
        let span = min(duration, max(zoomSpan, (hi - lo) * 1.4))
        guard span < duration else { return 0...duration }
        var start = (lo + hi) / 2 - span / 2
        start = min(max(0, start), duration - span)
        return start...(start + span)
    }

    /// A saved clip as the card now has it: the stored record with only what
    /// the card edits changed, so a highlight keeps its stat, players and
    /// camera (the old window rebuilt the record and dropped them).
    static func edited(_ cut: FilmCut, name: String, range: (start: Double, end: Double), tags: [FilmTag], result: FilmResult?) -> FilmCut {
        var out = cut
        out.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        out.start = range.start
        out.end = range.end
        out.tags = tags
        out.result = result
        return out
    }

    /// Whether the card differs from the stored clip (an athlete's copy is
    /// not a change: places compare by where they point).
    static func isChanged(_ cut: FilmCut, name: String, range: (start: Double, end: Double)?, tags: [FilmTag], result: FilmResult?) -> Bool {
        guard let range else { return true }
        return name.trimmingCharacters(in: .whitespacesAndNewlines) != cut.name
            || abs(range.start - cut.start) > 0.0005 || abs(range.end - cut.end) > 0.0005
            || tags.map(\.id) != cut.tags.map(\.id)
            || result != cut.result
    }

    /// The clip before or after the one open (else the playhead), in order.
    static func neighbour(of open: UUID?, at time: Double, in cuts: [FilmCut], forward: Bool) -> FilmCut? {
        let ordered = cuts.sorted { $0.start == $1.start ? $0.createdAt < $1.createdAt : $0.start < $1.start }
        if let open, let i = ordered.firstIndex(where: { $0.id == open }) {
            let j = forward ? i + 1 : i - 1
            return ordered.indices.contains(j) ? ordered[j] : nil
        }
        return forward ? ordered.first { $0.start > time + 0.001 } : ordered.last { $0.start < time - 0.001 }
    }

    /// The stat tick a click lands near (within `within` seconds), if any.
    static func nearestTick(to time: Double, in ticks: [Double], within: Double) -> Double? {
        ticks.min { abs($0 - time) < abs($1 - time) }.flatMap { abs($0 - time) <= within ? $0 : nil }
    }

    /// The clip a click on the strip lands on (the shorter one when two overlap).
    static func cut(at time: Double, in cuts: [FilmCut]) -> FilmCut? {
        cuts.filter { $0.start <= time && time <= $0.end }.min { ($0.end - $0.start) < ($1.end - $1.start) }
    }

    /// The clip the old cutting window writes for a new range: a fresh id, the
    /// name trimmed, the range in order, the places and the result.
    static func newCut(name: String, range: (start: Double, end: Double), tags: [FilmTag], result: FilmResult?,
                       id: UUID = UUID(), now: Date = Date()) -> FilmCut {
        FilmCut(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                start: range.start, end: range.end, tags: tags, result: result, createdAt: now)
    }
}

/// FIND (sheet B5): the clip list, one key away. Search matches the clip's
/// name and the places it is filed under; the filters are the old window's
/// Show picker (All · Plays · Athletes · Drills · Players) and the results.
nonisolated struct FilmDeskFind: Equatable, Sendable {
    var query = ""
    var kind: FilmTag.Kind?
    var results: Set<FilmResult> = []
    /// A game film: highlights and coaching reviews for this athlete.
    var player: UUID?

    func matches(_ cut: FilmCut, name: String) -> Bool {
        if let player, cut.review?.player != player, !(cut.players ?? []).contains(player) { return false }
        if let kind, !cut.tags.contains(where: { $0.kind == kind }) { return false }
        if !results.isEmpty, !(cut.result.map(results.contains) ?? false) { return false }
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = ([name, cut.name, cut.review?.note ?? ""] + cut.tags.map(\.label)).joined(separator: " ").lowercased()
        return words.allSatisfy { text.contains($0) }
    }

    var isFiltering: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty || kind != nil || !results.isEmpty || player != nil }
}
