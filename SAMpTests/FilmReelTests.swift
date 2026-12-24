import XCTest
import SwiftData
@testable import Hoopwise

/// Film Study steps 2–4 (10 Dec 2026): a reel's timeline (clips, speeds,
/// freeze holds), its editing, when marks show, and its storage.
@MainActor
final class FilmReelTests: XCTestCase {
    private let media = VaultPhoto(localId: "film", cloudId: "FILM", addedAt: Date(timeIntervalSince1970: 1_700_000_000))

    private func reel() -> StudyReel {
        var first = ReelClip(media: media, name: "A", start: 10, end: 14)          // 4 s
        first.freezes = [ReelFreeze(at: 12, hold: 2, drawings: [
            ReelDrawing(kind: .arrow, points: [ReelPoint(0.1, 0.1), ReelPoint(0.5, 0.5)]),
            ReelDrawing(kind: .text, points: [ReelPoint(0.5, 0.2)], text: "Reads X5"),
        ])]
        let second = ReelClip(media: media, name: "B", start: 30, end: 33, speed: 0.5)  // 6 s at ½×
        return StudyReel(title: "Reel", clips: [first, second],
                         drawings: [ReelDrawing(kind: .spotlight, points: [ReelPoint(0.2, 0.2), ReelPoint(0.3, 0.3)], start: 7, end: 9)],
                         createdAt: Date(timeIntervalSince1970: 1_765_000_000))
    }

    func testHighlightRolesBelongToEachParticipant() {
        let scorer = UUID(), passer = UUID(), defender = UUID(), team = UUID()
        let roles = HighlightIndex.credits([
            GameStatAction(playerId: passer, teamId: team, kind: .steal),
            GameStatAction(playerId: scorer, teamId: team, kind: .points(2), assistId: passer),
            GameStatAction(playerId: defender, teamId: team, kind: .block)
        ], manual: [FilmCredit(player: scorer, act: .two), FilmCredit(player: passer, act: .assist)])
        XCTAssertEqual(roles[scorer], [.scoring])
        XCTAssertEqual(roles[passer], [.steals, .assists])
        XCTAssertEqual(roles[defender], [.blocks])
    }

    func testHighlightExportCombinesTypesOnceAndRetimesMarks() throws {
        var source = reel()
        source.clips[0].highlightKinds = [.scoring]
        source.clips[1].highlightKinds = [.steals, .assists]
        source.moments = [ReelMoment(name: "Pass", time: 6)]
        let result = HighlightExport(source, kinds: [.assists, .steals])
        XCTAssertEqual(result.reel.clips, [source.clips[1]])
        XCTAssertEqual(result.ranges, [6...12])
        XCTAssertEqual(result.reel.moments.first?.time, 0)
        XCTAssertEqual(result.reel.drawings.first?.start, 1)
        XCTAssertEqual(result.reel.drawings.first?.end, 3)
        XCTAssertEqual(source.duration, 12)
        XCTAssertEqual(HighlightExport(source, kinds: []).reel, source)
        XCTAssertEqual(try JSONDecoder().decode(StudyReel.self, from: JSONEncoder().encode(source)), source)
    }

    // MARK: The timeline

    func testTheTimelineLaysOutFilmFreezesAndSpeeds() throws {
        let r = reel()
        let t = ReelTimeline(r)
        XCTAssertEqual(t.duration, 4 + 2 + 6, accuracy: 0.0001)
        XCTAssertEqual(t.clipRanges.map(\.lowerBound), [0, 6])
        XCTAssertEqual(t.segments.count, 4, "film, freeze, film, then the second clip")
        // Film second 12 is held from reel 2 to 4.
        let freeze = try XCTUnwrap(t.freeze(at: 3))
        XCTAssertEqual(freeze.start, 2, accuracy: 0.0001)
        XCTAssertEqual(freeze.end, 4, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(t.filmTime(at: 3, in: r)), 12, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(t.filmTime(at: 5, in: r)), 13, accuracy: 0.0001, "after the hold the film goes on")
        // The second clip at ½×: reel 8 → film 31.
        XCTAssertEqual(try XCTUnwrap(t.filmTime(at: 8, in: r)), 31, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(t.reelTime(clip: 1, filmTime: 31)), 8, accuracy: 0.0001)
        XCTAssertEqual(t.clipIndex(at: 100), 1, "past the end is the last clip")
    }

    func testAReelWithoutClipsIsEmpty() {
        let t = ReelTimeline(StudyReel(title: "Empty"))
        XCTAssertEqual(t.duration, 0)
        XCTAssertNil(t.segment(at: 0))
    }

    // MARK: Editing

    func testSplittingKeepsFreezesWithTheirHalf() throws {
        let r = reel()
        let split = Reels.splitting(r.clips[0].id, at: 11, in: r)
        XCTAssertEqual(split.clips.count, 3)
        XCTAssertEqual(split.clips[0].end, 11)
        XCTAssertEqual(split.clips[1].start, 11)
        XCTAssertTrue(split.clips[0].freezes.isEmpty)
        XCTAssertEqual(split.clips[1].freezes.count, 1, "the freeze at 12 goes with the second half")
        XCTAssertEqual(ReelTimeline(split).duration, ReelTimeline(r).duration, accuracy: 0.0001, "splitting changes no length")
        XCTAssertEqual(Reels.splitting(r.clips[0].id, at: 10.01, in: r), r, "a sliver is not split off")
    }

    func testMovingAndFreezing() throws {
        let r = reel()
        let moved = Reels.moving(r.clips[0].id, by: 1, in: r)
        XCTAssertEqual(moved.clips.map(\.name), ["B", "A"])
        XCTAssertEqual(Reels.moving(r.clips[0].id, by: -1, in: r), r, "unchanged at an end")
        let (frozen, id) = Reels.addingFreeze(at: 31.5, toClip: r.clips[1].id, in: r)
        let freezeId = try XCTUnwrap(id)
        XCTAssertEqual(Reels.freeze(freezeId, in: frozen)?.at, 31.5)
        XCTAssertEqual(ReelTimeline(frozen).duration, ReelTimeline(r).duration + 2, accuracy: 0.0001)
        let (again, sameId) = Reels.addingFreeze(at: 31.51, toClip: r.clips[1].id, in: frozen)
        XCTAssertEqual(sameId, freezeId, "a freeze within a frame is the same one")
        XCTAssertEqual(again, frozen)
        let longer = Reels.changingFreeze(freezeId, in: frozen) { $0.hold = 3 }
        XCTAssertEqual(ReelTimeline(longer).duration, ReelTimeline(frozen).duration + 1, accuracy: 0.0001)
        XCTAssertEqual(Reels.removingFreeze(freezeId, from: longer).clips[1].freezes.count, 0)
    }

    func testMarksAreFoundChangedAndRemovedWhereverTheyAre() throws {
        let r = reel()
        let arrow = r.clips[0].freezes[0].drawings[0]
        XCTAssertEqual(Reels.place(ofDrawing: arrow.id, in: r), .freeze(r.clips[0].freezes[0].id))
        XCTAssertEqual(Reels.place(ofDrawing: r.drawings[0].id, in: r), .timed)
        let red = Reels.changingDrawing(arrow.id, in: r) { $0.color = ReelColors.red }
        XCTAssertEqual(Reels.drawing(arrow.id, in: red)?.color, ReelColors.red)
        let reordered = Reels.movingDrawing(arrow.id, by: 1, in: r)
        XCTAssertEqual(reordered.clips[0].freezes[0].drawings.map(\.kind), [.text, .arrow])
        XCTAssertNil(Reels.drawing(arrow.id, in: Reels.removingDrawing(arrow.id, from: r)))
        XCTAssertEqual(r.drawingCount, 3)
    }

    func testMarksAndMomentsStayInsideTheReel() {
        var r = reel()
        r.moments = [ReelMoment(name: "Late", time: 50)]
        r.drawings[0].start = 11
        r.drawings[0].end = 40
        let kept = Reels.clamped(r)
        XCTAssertEqual(kept.moments[0].time, 12, accuracy: 0.0001)
        XCTAssertEqual(kept.drawings[0].end ?? 0, 12, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(kept.drawings[0].start ?? 0, kept.drawings[0].end ?? 0)
    }

    // MARK: When marks show

    func testAFreezesMarksAppearInOrderAndTimedOnesInTheirWindow() {
        let r = reel()
        let t = ReelTimeline(r)
        XCTAssertEqual(Reels.appearances(count: 3), [0, 0.3, 0.6])
        // Just into the hold: the first mark only.
        XCTAssertEqual(Reels.visible(at: 2.05, in: r, timeline: t).map(\.drawing.kind), [.arrow])
        // Late in the hold: both, the first drawn on whole.
        let late = Reels.visible(at: 3.9, in: r, timeline: t)
        XCTAssertEqual(late.map(\.drawing.kind), [.arrow, .text])
        XCTAssertEqual(late[0].progress, 1, accuracy: 0.0001)
        // The timed spotlight from 7 to 9.
        XCTAssertEqual(Reels.visible(at: 8, in: r, timeline: t).map(\.drawing.kind), [.spotlight])
        XCTAssertTrue(Reels.visible(at: 10, in: r, timeline: t).isEmpty)
        // Paused in the editor, a held freeze shows every mark, whole.
        let editing = Reels.visible(at: 2.05, in: r, timeline: t, editing: true)
        XCTAssertEqual(editing.count, 2)
        XCTAssertTrue(editing.allSatisfy { $0.progress == 1 })
    }

    func testTheExportScheduleMatchesTheEditor() {
        let r = reel()
        let schedule = ReelExport.schedule(r)
        XCTAssertEqual(schedule.count, 3)
        let text = schedule.first { $0.drawing.kind == .text }
        XCTAssertEqual(text?.start ?? 0, 2 + 0.6 * 2, accuracy: 0.0001, "the second of two marks comes in at 60 % of the hold")
        XCTAssertEqual(text?.end ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(ReelExport.pictureRect(in: CGSize(width: 1920, height: 1080), fill: false), CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let tall = ReelExport.pictureRect(in: CGSize(width: 1080, height: 1920), fill: true)
        XCTAssertEqual(tall.height, 1920, accuracy: 0.5, "9:16 fills the height")
        XCTAssertEqual(tall.midX, 540, accuracy: 0.5, "centred")
    }

    // MARK: Storage

    func testAReelRoundTripsAndOlderKeysStillRead() throws {
        let r = reel()
        let caption = try XCTUnwrap(Reels.caption(r))
        XCTAssertEqual(Reels.decode(caption: caption), r)
        let json = #"{"id":"0A6A11E5-0000-4000-8000-0000000000A1","title":"Old","clips":[{"media":{"id":"0A6A11E5-0000-4000-8000-0000000000A2","localId":"x","addedAt":0},"start":1,"end":2,"freezes":[{"at":1.5}]}],"later":1}"#
        let old = try XCTUnwrap(Reels.decode(caption: Reels.prefix + Data(json.utf8).base64EncodedString()))
        XCTAssertEqual(old.clips.first?.speed, 1)
        XCTAssertEqual(old.clips.first?.freezes.first?.hold, 2)
        XCTAssertNil(old.voice)
    }

    func testAReelIsOneRowAndItsVoiceAnother() throws {
        let manager = SwiftDataManager.inMemoryForTesting()
        manager.loadReels()
        for existing in manager.studyReels { manager.deleteReel(existing.id) }
        let r = reel()
        manager.addReel(r)
        XCTAssertEqual(manager.studyReel(r.id)?.title, "Reel")
        manager.setReel(r.id) { $0.title = "Renamed"; $0.id = UUID() }
        XCTAssertEqual(manager.studyReel(r.id)?.title, "Renamed", "a change keeps the reel's identity")
        manager.setReelVoice(r.id, audio: Data([1, 2, 3]), start: 1, length: 4)
        XCTAssertEqual(manager.studyReel(r.id)?.voice?.length, 4)
        ReelVoiceFiles.remove(reel: r.id)
        XCTAssertEqual(manager.reelVoiceData(r.id), Data([1, 2, 3]), "read back from its row when this device has no file")
        let linked = FilmTag(kind: .play, ref: "starter:horns", label: "Horns")
        manager.setReel(r.id) { $0.sentTo = [linked] }
        XCTAssertEqual(ReelStore.shared.reels(sentTo: .play, ref: "starter:horns").map(\.id), [r.id])
        manager.deleteReel(r.id)
        XCTAssertNil(manager.studyReel(r.id))
        XCTAssertNil(manager.reelVoiceData(r.id), "the voice goes with the reel")
    }
}
