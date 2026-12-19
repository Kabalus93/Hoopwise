import Foundation

// PUTTING FILM AND REELS BACK (19 Dec 2026, Luther: "ability to delete clips
// and video and undo stuff should be built in at every step and it should be
// foolproof"). Every Undo in the film desk, the reel views and the Media tab
// lands here. Nothing here touches Photos or Files: removing a film or reel
// never deleted the footage, so putting it back only rewrites the records.
extension SwiftDataManager {

    /// A film exactly as it was. A removed film comes back whole; otherwise
    /// each cut is brought back through saveCut / deleteCut (so a play, a
    /// drill or a studied player gets its linked clip back or loses it again),
    /// then the rest of the record (title, kind, hidden highlights, order).
    func restoreFilm(_ snapshot: StudyFilm) {
        guard let current = studyFilm(snapshot.id) else {
            addFilm(snapshot)
            if snapshot.game != nil { scheduleHighlightFrames() }
            return
        }
        for cut in current.cuts where snapshot.cut(cut.id) == nil { deleteCut(cut.id, in: snapshot.id) }
        for cut in snapshot.cuts where current.cut(cut.id) != cut { saveCut(cut, in: snapshot.id) }
        setFilm(snapshot.id) { $0 = snapshot }
    }

    /// Removes a film from Hoopwise and hands back what Undo needs. The video
    /// stays in Photos (or iCloud Drive › Hoopwise › Game Film).
    @discardableResult
    func removeFilm(_ id: UUID) -> StudyFilm? {
        guard let film = studyFilm(id) else { return nil }
        deleteFilm(id)
        return film
    }

    /// A reel removed, with its voice-over, so Undo puts back both.
    struct RemovedReel {
        let reel: StudyReel
        let voice: Data?
    }

    @discardableResult
    func removeReel(_ id: UUID) -> RemovedReel? {
        guard let reel = studyReel(id) else { return nil }
        let removed = RemovedReel(reel: reel, voice: reel.voice == nil ? nil : reelVoiceData(id))
        deleteReel(id)
        return removed
    }

    func restoreReel(_ removed: RemovedReel) {
        if studyReel(removed.reel.id) == nil { addReel(removed.reel) } else { setReel(removed.reel.id) { $0 = removed.reel } }
        if let audio = removed.voice, let voice = removed.reel.voice {
            setReelVoice(removed.reel.id, audio: audio, start: voice.start, length: voice.length)
            setReel(removed.reel.id) { $0 = removed.reel }   // the voice as it was, its id too
        }
    }
}
