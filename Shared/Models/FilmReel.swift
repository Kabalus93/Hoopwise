import Foundation
import CoreGraphics
import Observation

// A REEL (Film Study step 2 — 10 Dec 2026, the agreed board "3 · Editing the
// reel"). Clips laid end to end on a magnetic timeline — from one film or
// several ("yes, make mixing possible") — each with its own speed and sound,
// named MOMENTS on the reel, DRAWINGS (step 3: freeze stops that hold the
// picture while their drawings appear in order, and drawings timed over the
// moving film), a VOICE-over (step 3) and where it was SENT (step 4).
//
// Times: a clip's `start` / `end` are seconds of ITS FILM (what the coach saw
// while cutting — "12:39"); everything else on the reel — moments, timed
// drawings, the voice — is REEL time, worked out by `ReelTimeline`.
//
// WHERE IT IS KEPT, with no schema change: one SDDrillMedia row a reel, no
// drill, `kindRaw` "studyReel", the reel as JSON in `caption`
// ("hoopwise-reel:" + base64). Its voice-over (a small AAC file) rides in a
// second row, kind "studyReelVoice", base64 in `remoteURL` — so it reaches the
// coach's other devices like the reel.

/// What an arrow on the film means — the play editor's line kinds.
nonisolated enum ReelArrowKind: String, Codable, CaseIterable, Sendable {
    case cut, pass, dribble, screen

    func title(chinese: Bool) -> String {
        switch self {
        case .cut: return chinese ? "空切" : "Cut"
        case .pass: return chinese ? "传球" : "Pass"
        case .dribble: return chinese ? "运球" : "Dribble"
        case .screen: return chinese ? "掩护" : "Screen"
        }
    }
}

/// A point on the picture, 0…1 across and down.
nonisolated struct ReelPoint: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    init(_ p: CGPoint, in size: CGSize) {
        x = size.width > 0 ? Double(p.x / size.width) : 0
        y = size.height > 0 ? Double(p.y / size.height) : 0
    }
    func point(in size: CGSize) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
}

/// Where a FOLLOWED athlete was at a reel second (19 Dec 2026, Luther: "a
/// spotlight that I can shine on an athlete and track him to show his
/// motion"): the box round them, 0…1 of the picture, top-left origin.
nonisolated struct ReelTrackPoint: Codable, Hashable, Sendable {
    var t: Double
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}

/// One mark on the film.
nonisolated struct ReelDrawing: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case pen, arrow, line, circle, spotlight, text, zoom
    }

    var id = UUID()
    var kind: Kind
    /// Pen: the stroke. Arrow / line: from first to last (an arrow curves
    /// through the middle points). Circle / spotlight / zoom: two corners.
    /// Text: where it stands.
    var points: [ReelPoint]
    /// Hex, one of `ReelColors.all`.
    var color: String = ReelColors.yellow
    var text: String?
    var arrow: ReelArrowKind?
    /// A drawing over the MOVING film: from and to, reel seconds. A freeze
    /// stop's drawings have none (the stop times them).
    var start: Double?
    var end: Double?
    /// A spotlight that FOLLOWS an athlete over the moving film: where they
    /// were, by reel second (Vision's tracker). Optional key — an older build
    /// shows a still spotlight where the athlete first stood.
    var track: [ReelTrackPoint]?

    init(id: UUID = UUID(), kind: Kind, points: [ReelPoint], color: String = ReelColors.yellow, text: String? = nil,
         arrow: ReelArrowKind? = nil, start: Double? = nil, end: Double? = nil) {
        self.id = id; self.kind = kind; self.points = points; self.color = color
        self.text = text; self.arrow = arrow; self.start = start; self.end = end
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        kind = try c.decode(Kind.self, forKey: .kind)
        points = (try? c.decodeIfPresent([ReelPoint].self, forKey: .points)) ?? []
        color = (try? c.decodeIfPresent(String.self, forKey: .color)) ?? ReelColors.yellow
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        arrow = try? c.decodeIfPresent(ReelArrowKind.self, forKey: .arrow)
        start = try? c.decodeIfPresent(Double.self, forKey: .start)
        end = try? c.decodeIfPresent(Double.self, forKey: .end)
        track = (try? c.decodeIfPresent([ReelTrackPoint].self, forKey: .track)) ?? nil
    }

    /// A followed spotlight where the athlete is at a reel second (between
    /// two samples, the box slides); any other mark as it is.
    func following(at time: Double) -> ReelDrawing {
        guard let track, let first = track.first, let last = track.last else { return self }
        let box: CGRect
        if time <= first.t { box = first.rect }
        else if time >= last.t { box = last.rect }
        else {
            let i = track.firstIndex { $0.t >= time } ?? track.count - 1
            let a = track[max(0, i - 1)], b = track[i]
            let f = b.t > a.t ? (time - a.t) / (b.t - a.t) : 0
            box = CGRect(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f,
                         width: a.w + (b.w - a.w) * f, height: a.h + (b.h - a.h) * f)
        }
        var out = self
        out.points = [ReelPoint(box.minX, box.minY), ReelPoint(box.maxX, box.maxY)]
        return out
    }

    /// The box two corners make (circle, spotlight, zoom), 0…1.
    var box: CGRect {
        guard let a = points.first, let b = points.last else { return .zero }
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    func title(chinese: Bool) -> String {
        switch kind {
        case .pen: return chinese ? "画笔" : "Pen"
        case .arrow: return (arrow ?? .cut).title(chinese: chinese) + (chinese ? "箭头" : " arrow")
        case .line: return chinese ? "直线" : "Line"
        case .circle: return chinese ? "圆圈" : "Circle"
        case .spotlight: return chinese ? "聚光" : "Spotlight"
        case .text:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return (chinese ? "文字" : "Text") + (t.isEmpty ? "" : " · " + t)
        case .zoom: return chinese ? "放大" : "Zoom"
        }
    }
}

nonisolated enum ReelColors {
    static let yellow = "FFD60A"
    static let red = "FF453A"
    static let white = "FFFFFF"
    static let blue = "0A84FF"
    static let green = "30D158"
    static let all = [yellow, red, white, blue, green]
}

/// A freeze stop: at one frame of a clip the picture holds for `hold`
/// seconds while its drawings appear, in order.
nonisolated struct ReelFreeze: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// Seconds of the clip's film.
    var at: Double
    var hold: Double = 2
    var drawings: [ReelDrawing] = []
    /// Arrows and lines grow along their path as they appear.
    var drawsOn: Bool = true

    init(id: UUID = UUID(), at: Double, hold: Double = 2, drawings: [ReelDrawing] = [], drawsOn: Bool = true) {
        self.id = id; self.at = at; self.hold = hold; self.drawings = drawings; self.drawsOn = drawsOn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        at = (try? c.decodeIfPresent(Double.self, forKey: .at)) ?? 0
        hold = (try? c.decodeIfPresent(Double.self, forKey: .hold)) ?? 2
        drawings = (try? c.decodeIfPresent([ReelDrawing].self, forKey: .drawings)) ?? []
        drawsOn = (try? c.decodeIfPresent(Bool.self, forKey: .drawsOn)) ?? true
    }
}

/// One clip on the reel.
nonisolated struct ReelClip: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// The film and the cut it came from, when it did.
    var filmId: UUID?
    var cutId: UUID?
    var highlightKinds: [HighlightKind]?
    var media: VaultPhoto
    var name: String = ""
    var start: Double
    var end: Double
    var speed: Double = 1
    var sound: Bool = false
    var freezes: [ReelFreeze] = []

    init(id: UUID = UUID(), filmId: UUID? = nil, cutId: UUID? = nil, media: VaultPhoto, name: String = "",
         start: Double, end: Double, speed: Double = 1, sound: Bool = false, freezes: [ReelFreeze] = []) {
        self.id = id; self.filmId = filmId; self.cutId = cutId; self.media = media; self.name = name
        self.start = start; self.end = end; self.speed = speed; self.sound = sound; self.freezes = freezes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        filmId = try? c.decodeIfPresent(UUID.self, forKey: .filmId)
        cutId = try? c.decodeIfPresent(UUID.self, forKey: .cutId)
        highlightKinds = try? c.decodeIfPresent([HighlightKind].self, forKey: .highlightKinds)
        media = try c.decode(VaultPhoto.self, forKey: .media)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        start = (try? c.decodeIfPresent(Double.self, forKey: .start)) ?? 0
        end = (try? c.decodeIfPresent(Double.self, forKey: .end)) ?? 0
        speed = (try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? 1
        sound = (try? c.decodeIfPresent(Bool.self, forKey: .sound)) ?? false
        freezes = (try? c.decodeIfPresent([ReelFreeze].self, forKey: .freezes)) ?? []
    }

    static let speeds: [Double] = [0.125, 0.25, 0.5, 1, 2]

    /// A clip made from a cut of a film.
    init(cut: FilmCut, of film: StudyFilm) {
        self.init(filmId: film.id, cutId: cut.id, media: film.media, name: cut.trimmedName ?? film.title,
                  start: cut.start, end: cut.end)
    }

    var safeSpeed: Double { speed > 0 ? speed : 1 }

    /// How long it lasts on the reel: its film time at its speed, plus every
    /// freeze's hold.
    var reelLength: Double { max(0, end - start) / safeSpeed + freezes.reduce(0) { $0 + max(0, $1.hold) } }

    var freezesInOrder: [ReelFreeze] {
        freezes.filter { $0.at >= start && $0.at <= end }.sorted { $0.at < $1.at }
    }
}

/// A named mark on the reel.
nonisolated struct ReelMoment: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    /// Reel seconds.
    var time: Double
    var note: String?
}

/// The voice-over: where it starts on the reel and how long it runs. The
/// audio itself is its own row (`ReelVoiceStore`).
nonisolated struct ReelVoice: Codable, Hashable, Sendable {
    var id = UUID()
    var start: Double
    var length: Double
}

nonisolated struct StudyReel: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String = ""
    var clips: [ReelClip] = []
    var moments: [ReelMoment] = []
    /// Drawings over the moving film (a freeze's live on the freeze).
    var drawings: [ReelDrawing] = []
    var voice: ReelVoice?
    /// Where it was sent LINKED: a studied player's aspect, a play, a drill.
    var sourceRevision: String?
    var sentTo: [FilmTag] = []
    var createdAt = Date()

    init(id: UUID = UUID(), title: String, clips: [ReelClip] = [], moments: [ReelMoment] = [],
         drawings: [ReelDrawing] = [], voice: ReelVoice? = nil, sentTo: [FilmTag] = [], createdAt: Date = Date()) {
        self.id = id; self.title = title; self.clips = clips; self.moments = moments
        self.drawings = drawings; self.voice = voice; self.sentTo = sentTo; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        clips = (try? c.decodeIfPresent([ReelClip].self, forKey: .clips)) ?? []
        moments = (try? c.decodeIfPresent([ReelMoment].self, forKey: .moments)) ?? []
        drawings = (try? c.decodeIfPresent([ReelDrawing].self, forKey: .drawings)) ?? []
        voice = try? c.decodeIfPresent(ReelVoice.self, forKey: .voice)
        sourceRevision = try? c.decodeIfPresent(String.self, forKey: .sourceRevision)
        sentTo = (try? c.decodeIfPresent([FilmTag].self, forKey: .sentTo)) ?? []
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date(timeIntervalSince1970: 0)
    }

    var duration: Double { ReelTimeline(self).duration }

    var drawingCount: Int { drawings.count + clips.reduce(0) { $0 + $1.freezes.reduce(0) { $0 + $1.drawings.count } } }

    func clip(_ id: UUID) -> ReelClip? { clips.first { $0.id == id } }
}

// MARK: - The timeline

/// The reel laid out in reel time: each clip's moving parts and freeze holds.
nonisolated struct ReelTimeline: Sendable {
    enum Kind: Hashable, Sendable {
        /// Film playing: film seconds `from`…`to` at the clip's speed.
        case film(from: Double, to: Double)
        /// The picture held on film second `at`.
        case freeze(UUID, at: Double)
    }

    struct Segment: Hashable, Sendable {
        let clip: Int
        let kind: Kind
        let start: Double
        let end: Double
        var length: Double { end - start }
    }

    let segments: [Segment]
    let duration: Double
    /// Where each clip starts and ends on the reel.
    let clipRanges: [ClosedRange<Double>]

    init(_ reel: StudyReel) {
        var out: [Segment] = []
        var ranges: [ClosedRange<Double>] = []
        var t = 0.0
        for (i, clip) in reel.clips.enumerated() {
            let begin = t
            var cursor = clip.start
            for freeze in clip.freezesInOrder {
                if freeze.at > cursor {
                    let length = (freeze.at - cursor) / clip.safeSpeed
                    out.append(Segment(clip: i, kind: .film(from: cursor, to: freeze.at), start: t, end: t + length))
                    t += length
                }
                cursor = max(cursor, freeze.at)
                let hold = max(0, freeze.hold)
                if hold > 0 {
                    out.append(Segment(clip: i, kind: .freeze(freeze.id, at: freeze.at), start: t, end: t + hold))
                    t += hold
                }
            }
            if clip.end > cursor {
                let length = (clip.end - cursor) / clip.safeSpeed
                out.append(Segment(clip: i, kind: .film(from: cursor, to: clip.end), start: t, end: t + length))
                t += length
            }
            ranges.append(begin...t)
        }
        segments = out
        duration = t
        clipRanges = ranges
    }

    /// The segment at a reel second (the last one at the very end).
    func segment(at time: Double) -> Segment? {
        guard !segments.isEmpty else { return nil }
        if time >= duration { return segments.last }
        return segments.first { time >= $0.start && time < $0.end } ?? segments.first
    }

    /// The clip at a reel second.
    func clipIndex(at time: Double) -> Int? { segment(at: time)?.clip }

    /// The film second shown at a reel second (a freeze shows its frame).
    func filmTime(at time: Double, in reel: StudyReel) -> Double? {
        guard let s = segment(at: time) else { return nil }
        switch s.kind {
        case .freeze(_, let at): return at
        case .film(let from, let to):
            let speed = reel.clips[s.clip].safeSpeed
            return min(to, from + (min(time, s.end) - s.start) * speed)
        }
    }

    /// The reel second a clip's film second plays at (before any freeze there).
    func reelTime(clip index: Int, filmTime: Double) -> Double? {
        for s in segments where s.clip == index {
            if case .film(let from, let to) = s.kind, filmTime >= from - 0.0001, filmTime <= to + 0.0001 {
                return s.start + (filmTime - from) / max(0.0001, (to - from)) * s.length
            }
        }
        return clipRanges.indices.contains(index) ? clipRanges[index].lowerBound : nil
    }

    /// The freeze being held at a reel second, with how far into it.
    func freeze(at time: Double) -> (clip: Int, id: UUID, start: Double, end: Double)? {
        guard let s = segment(at: time), case .freeze(let id, _) = s.kind, time >= s.start, time <= s.end else { return nil }
        return (s.clip, id, s.start, s.end)
    }

    /// Where a freeze sits on the reel.
    func range(ofFreeze id: UUID) -> ClosedRange<Double>? {
        for s in segments { if case .freeze(let f, _) = s.kind, f == id { return s.start...s.end } }
        return nil
    }
}

// MARK: - Editing

nonisolated enum Reels {
    static let kind = "studyReel"
    static let prefix = "hoopwise-reel:"
    static let voiceKind = "studyReelVoice"
    static let voicePrefix = "hoopwise-reelvoice:"
    static let audioPrefix = "hoopwise-reelaudio:"
    /// The longest voice-over kept (its row syncs through CloudKit).
    static let longestVoice = 180.0

    static func caption(_ reel: StudyReel) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(reel) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> StudyReel? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(StudyReel.self, from: data)
    }

    static func listed(_ records: [StudyReel]) -> [StudyReel] {
        var seen = Set<UUID>()
        return records.filter { seen.insert($0.id).inserted }.sorted { $0.createdAt > $1.createdAt }
    }

    static func defaultTitle(chinese: Bool, count: Int) -> String {
        chinese ? "剪辑 \(count + 1)" : "Reel \(count + 1)"
    }

    /// The clip split in two at a film second; its freezes go with the half
    /// they sit in. Unchanged when the split leaves a half shorter than two
    /// frames.
    static func splitting(_ clipId: UUID, at filmTime: Double, in reel: StudyReel) -> StudyReel {
        guard let i = reel.clips.firstIndex(where: { $0.id == clipId }) else { return reel }
        let clip = reel.clips[i]
        guard filmTime - clip.start >= FilmStudy.shortest, clip.end - filmTime >= FilmStudy.shortest else { return reel }
        var first = clip
        var second = clip
        second.id = UUID()
        first.end = filmTime
        second.start = filmTime
        first.freezes = clip.freezes.filter { $0.at < filmTime }
        second.freezes = clip.freezes.filter { $0.at >= filmTime }
        var out = reel
        out.clips[i] = first
        out.clips.insert(second, at: i + 1)
        return out
    }

    /// The clip moved one place (−1 earlier, +1 later); unchanged at an end.
    static func moving(_ clipId: UUID, by step: Int, in reel: StudyReel) -> StudyReel {
        guard let i = reel.clips.firstIndex(where: { $0.id == clipId }) else { return reel }
        let j = i + step
        guard reel.clips.indices.contains(j) else { return reel }
        var out = reel
        out.clips.swapAt(i, j)
        return out
    }

    /// The clip moved to a new place (drag on the timeline).
    static func moving(_ clipId: UUID, to index: Int, in reel: StudyReel) -> StudyReel {
        guard let i = reel.clips.firstIndex(where: { $0.id == clipId }) else { return reel }
        var out = reel
        let clip = out.clips.remove(at: i)
        out.clips.insert(clip, at: min(max(0, index), out.clips.count))
        return out
    }

    /// A freeze added at a film second of a clip (one already within a frame
    /// of it is returned instead).
    static func addingFreeze(at filmTime: Double, toClip clipId: UUID, in reel: StudyReel) -> (StudyReel, UUID?) {
        guard let i = reel.clips.firstIndex(where: { $0.id == clipId }) else { return (reel, nil) }
        let clip = reel.clips[i]
        let at = min(max(clip.start, filmTime), clip.end)
        if let near = clip.freezes.first(where: { abs($0.at - at) < 1.0 / 30 }) { return (reel, near.id) }
        var out = reel
        let freeze = ReelFreeze(at: at)
        out.clips[i].freezes.append(freeze)
        return (out, freeze.id)
    }

    /// Edits a freeze wherever it is.
    static func changingFreeze(_ id: UUID, in reel: StudyReel, _ change: (inout ReelFreeze) -> Void) -> StudyReel {
        var out = reel
        for c in out.clips.indices {
            if let f = out.clips[c].freezes.firstIndex(where: { $0.id == id }) {
                change(&out.clips[c].freezes[f])
            }
        }
        return out
    }

    static func removingFreeze(_ id: UUID, from reel: StudyReel) -> StudyReel {
        var out = reel
        for c in out.clips.indices { out.clips[c].freezes.removeAll { $0.id == id } }
        return out
    }

    static func freeze(_ id: UUID, in reel: StudyReel) -> ReelFreeze? {
        for clip in reel.clips { if let f = clip.freezes.first(where: { $0.id == id }) { return f } }
        return nil
    }

    /// Moments and timed drawings past the reel's end come back inside it.
    static func clamped(_ reel: StudyReel) -> StudyReel {
        var out = reel
        let end = ReelTimeline(reel).duration
        for i in out.moments.indices { out.moments[i].time = min(max(0, out.moments[i].time), end) }
        for i in out.drawings.indices {
            let s = min(max(0, out.drawings[i].start ?? 0), end)
            let e = min(max(s, out.drawings[i].end ?? s + 2), end)
            out.drawings[i].start = s
            out.drawings[i].end = e
        }
        return out
    }

    /// When each of a freeze's drawings appears, as a share of the hold
    /// (0 = at once): one after another, the last with time to be seen.
    static func appearances(count: Int) -> [Double] {
        guard count > 1 else { return Array(repeating: 0, count: count) }
        let spread = 0.6
        return (0..<count).map { Double($0) / Double(count - 1) * spread }
    }

    /// The drawings to show at a reel second: a held freeze's (each once its
    /// turn came, with how far it has drawn on, 0…1) or the timed ones.
    /// `editing` (paused in the editor): a held freeze shows all its marks and
    /// every mark is drawn whole.
    static func visible(at time: Double, in reel: StudyReel, timeline: ReelTimeline,
                        editing: Bool = false) -> [(drawing: ReelDrawing, progress: Double)] {
        var out: [(ReelDrawing, Double)] = []
        if editing {
            if let held = timeline.freeze(at: time), let freeze = freeze(held.id, in: reel) {
                out += freeze.drawings.map { ($0, 1.0) }
            }
            for d in reel.drawings {
                guard let s = d.start, let e = d.end, time >= s - 0.0001, time <= e else { continue }
                out.append((d.following(at: time), 1))
            }
            return out
        }
        if let held = timeline.freeze(at: time), let freeze = freeze(held.id, in: reel) {
            let hold = max(0.001, held.end - held.start)
            let into = (time - held.start) / hold
            let marks = appearances(count: freeze.drawings.count)
            for (d, at) in zip(freeze.drawings, marks) where into >= at - 0.0001 {
                let drawSpan = 0.6 / hold
                let progress = freeze.drawsOn ? min(1, (into - at) / max(0.0001, drawSpan)) : 1
                out.append((d, progress))
            }
        }
        for d in reel.drawings {
            guard let s = d.start, let e = d.end, time >= s, time <= e else { continue }
            out.append((d.following(at: time), d.track != nil ? min(1, (time - s) / 0.3) : min(1, (time - s) / 0.6)))
        }
        return out
    }

    /// A zoom showing at a reel second (the first one).
    static func zoom(at time: Double, in reel: StudyReel, timeline: ReelTimeline) -> CGRect? {
        visible(at: time, in: reel, timeline: timeline).first { $0.drawing.kind == .zoom }?.drawing.box
    }

    static func voiceCaption(reel: UUID) -> String { voicePrefix + reel.uuidString }

    static func reelId(fromVoice caption: String?) -> UUID? {
        guard let caption, caption.hasPrefix(voicePrefix) else { return nil }
        return UUID(uuidString: String(caption.dropFirst(voicePrefix.count)))
    }
}

/// Every reel as last read from the store.
@MainActor
@Observable
final class ReelStore {
    static let shared = ReelStore()
    private(set) var reels: [StudyReel] = []
    /// Reels sent somewhere, by place id ("<kind>|<ref>|<aspect>").
    func set(_ new: [StudyReel]) { reels = new }

    func reel(_ id: UUID) -> StudyReel? { reels.first { $0.id == id } }

    /// The reels sent (linked) to a place.
    func reels(sentTo kind: FilmTag.Kind, ref: String, aspect: UUID? = nil) -> [StudyReel] {
        let probe = FilmTag(kind: kind, ref: ref, aspect: aspect, label: "")
        return reels.filter { $0.sentTo.contains { $0.sameTarget(as: probe) } }
    }
}

/// Export only. Keep the saved edit intact and retain the original time ranges
/// so the audio mixer can cut the narration at exactly the same boundaries.
nonisolated struct HighlightExport {
    let reel: StudyReel
    let ranges: [ClosedRange<Double>]?

    init(_ source: StudyReel, kinds: Set<HighlightKind>) {
        let keep = source.clips.indices.filter {
            kinds.isEmpty || !kinds.isDisjoint(with: source.clips[$0].highlightKinds ?? [.moves])
        }
        guard keep.count != source.clips.count else {
            reel = source
            ranges = nil
            return
        }
        let timeline = ReelTimeline(source)
        let spans = keep.map { timeline.clipRanges[$0] }
        var copy = source
        copy.clips = keep.map { source.clips[$0] }
        copy.drawings = []
        copy.moments = []
        var cursor = 0.0
        for span in spans {
            let shift = cursor - span.lowerBound
            for var mark in source.drawings {
                guard let originalStart = mark.start, let originalEnd = mark.end else { continue }
                let start = max(span.lowerBound, originalStart)
                let end = min(span.upperBound, originalEnd)
                guard end > start else { continue }
                mark.id = UUID()
                mark.start = start + shift
                mark.end = end + shift
                mark.track = mark.track?.map { sample in
                    var adjusted = sample
                    adjusted.t += shift
                    return adjusted
                }
                copy.drawings.append(mark)
            }
            for var moment in source.moments where moment.time >= span.lowerBound && moment.time < span.upperBound {
                moment.time += shift
                copy.moments.append(moment)
            }
            cursor += span.upperBound - span.lowerBound
        }
        reel = copy
        ranges = spans
    }
}
