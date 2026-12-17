import Foundation

// THE FILM DESK'S REEL RULES (step 5; mockup sheets B6, L1, L3), pure so the
// Reel view and the tests read the same thing. Times on the reel are REEL
// seconds; a clip's start and end are FILM seconds (ReelTimeline converts).

enum FilmDeskReelRules {
    /// Where a dragged clip lands: before the first other clip whose middle is
    /// after the drop point.
    static func dropIndex(clipRanges: [ClosedRange<Double>], dragged: Int, dropTime: Double) -> Int {
        var index = 0
        for (i, r) in clipRanges.enumerated() where i != dragged {
            if (r.lowerBound + r.upperBound) / 2 < dropTime { index += 1 }
        }
        return index
    }

    /// [ and ]: the selected clip's start (or end) moved to the film second
    /// under the playhead — only when the playhead is inside that clip and at
    /// least two frames stay. Nil = nothing to do.
    static func trimmed(_ clip: ReelClip, toFilm t: Double, start: Bool) -> (start: Double, end: Double)? {
        if start {
            guard t < clip.end - FilmStudy.shortest, abs(t - clip.start) > 0.0005 else { return nil }
            return (max(0, t), clip.end)
        } else {
            guard t > clip.start + FilmStudy.shortest, abs(t - clip.end) > 0.0005 else { return nil }
            return (clip.start, t)
        }
    }

    /// A trim handle dragged by `reelSeconds` on the strip: the film moves by
    /// that times the clip's speed; two frames always stay; the end stops at
    /// the film's length when it is known.
    static func dragged(_ clip: ReelClip, start: Bool, reelSeconds: Double, filmLength: Double?) -> (start: Double, end: Double) {
        let shift = reelSeconds * clip.safeSpeed
        if start {
            return (min(max(0, clip.start + shift), clip.end - FilmStudy.shortest), clip.end)
        }
        let top = (filmLength ?? 0) > 0 ? filmLength! : .greatestFiniteMagnitude
        return (clip.start, max(min(top, clip.end + shift), clip.start + FilmStudy.shortest))
    }

    /// The film under the reel's playhead and the frame there (Reel → Film).
    static func filmUnder(_ time: Double, in reel: StudyReel, timeline: ReelTimeline) -> (film: UUID, at: Double)? {
        guard let i = timeline.clipIndex(at: time), reel.clips.indices.contains(i),
              let film = reel.clips[i].filmId, let at = timeline.filmTime(at: time, in: reel) else { return nil }
        return (film, at)
    }

    /// "Reel · 3 clips · 0:18".
    static func detail(_ reel: StudyReel, duration: Double, chinese: Bool) -> String {
        let n = reel.clips.count
        let clips = chinese ? "\(n) 个片段" : (n == 1 ? "1 clip" : "\(n) clips")
        return [chinese ? "剪辑" : "Reel", clips, FilmStudy.label(duration)].joined(separator: " · ")
    }
}

// MARK: Marking up (step 6; sheets B7, B8, L2)

extension FilmDeskReelRules {
    /// A new mark (decided with Luther, 17 Dec 2026: pause and draw makes the
    /// stop). A stop already holding the picture takes it; on a moving frame a
    /// 2 s stop is made there first and the mark goes on it. A zoom always plays
    /// over the moving film (2.5 s), as before. Returns the reel, the stop the
    /// mark went on (nil = over the play) and whether that stop is new.
    static func placing(_ drawing: ReelDrawing, at time: Double, in reel: StudyReel,
                        timeline: ReelTimeline) -> (reel: StudyReel, freeze: UUID?, made: Bool) {
        if drawing.kind == .zoom {
            var timed = drawing
            timed.start = time
            timed.end = min(timeline.duration, time + 2.5)
            var out = reel
            out.drawings.append(timed)
            return (out, nil, false)
        }
        if let held = timeline.freeze(at: time) {
            return (Reels.changingFreeze(held.id, in: reel) { $0.drawings.append(drawing) }, held.id, false)
        }
        guard let i = timeline.clipIndex(at: time), reel.clips.indices.contains(i),
              let at = timeline.filmTime(at: time, in: reel) else { return (reel, nil, false) }
        let (made, id) = Reels.addingFreeze(at: at, toClip: reel.clips[i].id, in: reel)
        guard let id else { return (reel, nil, false) }
        return (Reels.changingFreeze(id, in: made) { $0.drawings.append(drawing) }, id, true)
    }

    /// The card's Shows switch. OVER THE PLAY: the mark leaves its stop and
    /// plays over the moving film from the playhead — through what is left of
    /// the hold and two seconds more. ON THE FREEZE: a timed mark goes onto the
    /// stop holding at its start, else a stop made there. Nil = nothing moved.
    static func showing(_ id: UUID, overThePlay: Bool, at time: Double, in reel: StudyReel) -> StudyReel? {
        let timeline = ReelTimeline(reel)
        guard let mark = Reels.drawing(id, in: reel), let place = Reels.place(ofDrawing: id, in: reel) else { return nil }
        switch (place, overThePlay) {
        case (.freeze(let fid), true):
            let range = timeline.range(ofFreeze: fid)
            let start = range.map { min(max(time, $0.lowerBound), $0.upperBound) } ?? time
            let left = range.map { max(0, $0.upperBound - start) } ?? 0
            var timed = mark
            timed.start = start
            timed.end = min(timeline.duration, start + left + 2)
            var out = Reels.removingDrawing(id, from: reel)
            out.drawings.append(timed)
            return out
        case (.timed, false):
            var plain = mark
            let start = mark.start ?? time
            plain.start = nil
            plain.end = nil
            let without = Reels.removingDrawing(id, from: reel)
            let placed = placing(plain, at: start, in: without, timeline: ReelTimeline(without))
            return placed.freeze == nil ? nil : placed.reel
        default:
            return nil
        }
    }

    /// A stop's hold: 0.5 s to 10 s in half-second steps.
    static func hold(_ value: Double) -> Double { min(10, max(0.5, (value * 2).rounded() / 2)) }

    /// "Pass arrow", "Circle", "Text".
    static func title(of d: ReelDrawing, chinese: Bool) -> String {
        if d.kind == .arrow, let a = d.arrow { return chinese ? "\(a.title(chinese: true))箭头" : "\(a.title(chinese: false)) arrow" }
        switch d.kind {
        case .pen: return chinese ? "笔画" : "Pen"
        case .arrow: return chinese ? "箭头" : "Arrow"
        case .line: return chinese ? "直线" : "Line"
        case .circle: return chinese ? "圆圈" : "Circle"
        case .spotlight: return chinese ? "聚光" : "Spotlight"
        case .text: return chinese ? "文字" : "Text"
        case .zoom: return chinese ? "放大" : "Zoom"
        }
    }
}
