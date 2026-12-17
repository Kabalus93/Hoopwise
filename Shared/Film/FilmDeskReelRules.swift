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
