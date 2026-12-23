import XCTest
@testable import Hoopwise

/// The film desk's cutting rules (step 2 of Direction B, 17 Dec 2026): the one
/// action's label, marking, the strip's self-zoom, and that a new clip is the
/// same FilmCut the old cutting window writes.
@MainActor
final class FilmDeskTests: XCTestCase {
    private let frame = FilmStudy.shortest

    func testTheActionNamesTheNextStep() {
        var range = FilmDeskRange()
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false), .markIn)
        range.markIn(at: 10)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false), .markOut)
        range.markOut(at: 16.5)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false), .addClip)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: true), .addToReel)
        XCTAssertTrue(FilmDeskAction.addClip.commits)
        XCTAssertFalse(FilmDeskAction.markIn.commits)
    }

    func testOutWithNoInPutsInFiveSecondsEarlier() {
        var range = FilmDeskRange()
        range.markOut(at: 12)
        XCTAssertEqual(range.inPoint, 7)
        XCTAssertEqual(range.outPoint, 12)
        var early = FilmDeskRange()
        early.markOut(at: 3)
        XCTAssertEqual(early.inPoint, 0)
        // An In after the Out is moved too.
        var late = FilmDeskRange(inPoint: 20, outPoint: nil)
        late.markOut(at: 15)
        XCTAssertEqual(late.inPoint, 10)
    }

    func testInDropsAnOutThatWouldBeTooClose() {
        var range = FilmDeskRange(inPoint: 2, outPoint: 4)
        range.markIn(at: 4 - frame / 2)
        XCTAssertNil(range.outPoint)
        var kept = FilmDeskRange(inPoint: 2, outPoint: 4)
        kept.markIn(at: 3)
        XCTAssertEqual(kept.outPoint, 4)
    }

    func testUnderTwoFramesIsTooShort() {
        let range = FilmDeskRange(inPoint: 5, outPoint: 5 + frame / 2)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false), .tooShort)
        XCTAssertNil(range.valid(duration: 60))
    }

    func testASweepEitherWayIsInOrder() {
        var range = FilmDeskRange()
        range.sweep(from: 9, to: 4)
        XCTAssertEqual(range.inPoint, 4)
        XCTAssertEqual(range.outPoint, 9)
    }

    func testTheStripZoomsAroundAClosedRange() {
        let open = FilmDeskRange(inPoint: 100, outPoint: nil)
        XCTAssertEqual(FilmDeskCutting.window(range: open, duration: 600), 0...600)
        let closed = FilmDeskRange(inPoint: 100, outPoint: 106)
        let w = FilmDeskCutting.window(range: closed, duration: 600)
        XCTAssertEqual(w.upperBound - w.lowerBound, 30, accuracy: 0.001)
        XCTAssertTrue(w.contains(100) && w.contains(106))
        // At the film's start it stays inside the film.
        let start = FilmDeskCutting.window(range: FilmDeskRange(inPoint: 1, outPoint: 3), duration: 600)
        XCTAssertEqual(start.lowerBound, 0)
        // A long range gets a wider window; a short film is shown whole.
        let long = FilmDeskCutting.window(range: FilmDeskRange(inPoint: 100, outPoint: 150), duration: 600)
        XCTAssertEqual(long.upperBound - long.lowerBound, 70, accuracy: 0.001)
        XCTAssertEqual(FilmDeskCutting.window(range: closed, duration: 12), 0...12)
    }

    /// The same record the old window's save builds for a new clip.
    func testANewClipIsTheSameCutTheOldWindowWrites() throws {
        let tags = [FilmTag(kind: .play, ref: "starter:horns", label: "Horns")]
        let id = UUID(), now = Date(timeIntervalSince1970: 1_765_000_000)
        var range = FilmDeskRange()
        range.markIn(at: 12.4)
        range.markOut(at: 18.9)
        let valid = try XCTUnwrap(range.valid(duration: 60))
        let desk = FilmDeskCutting.newCut(name: "  Horns, read the drop ", range: valid, tags: tags, result: .make, id: id, now: now)
        // FilmCutWindow.save, for a new clip:
        let old = FilmCut(id: id, name: "  Horns, read the drop ".trimmingCharacters(in: .whitespacesAndNewlines),
                          start: valid.start, end: valid.end, tags: tags, result: .make, createdAt: now)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(try encoder.encode(desk), try encoder.encode(old))
        XCTAssertEqual(desk.name, "Horns, read the drop")
    }
}

extension FilmDeskTests {
    func testOverlappingClipsTakeTheSecondLane() {
        let a = FilmCut(name: "a", start: 1, end: 5), b = FilmCut(name: "b", start: 3, end: 7), c = FilmCut(name: "c", start: 6, end: 8)
        let lanes = FilmDeskStrip.lanes([a, b, c])
        XCTAssertEqual(lanes[a.id], 0)
        XCTAssertEqual(lanes[b.id], 1)
        XCTAssertEqual(lanes[c.id], 0)
        XCTAssertFalse(FilmDeskStrip.lanes([a, c]).values.contains(1))
    }
}

extension FilmDeskTests {
    func testASavedClipReadsSaveWhenChangedAndDoneWhenNot() {
        let range = FilmDeskRange(inPoint: 2, outPoint: 6)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false, editing: true, changed: false), .done)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false, editing: true, changed: true), .save)
        XCTAssertTrue(FilmDeskAction.save.commits)
        XCTAssertFalse(FilmDeskAction.done.commits)
    }

    func testWhatCountsAsAChange() {
        var tag = FilmTag(kind: .athlete, ref: UUID().uuidString, label: "Chen")
        let cut = FilmCut(name: "Horns", start: 2, end: 6, tags: [tag], result: .make)
        XCTAssertFalse(FilmDeskCutting.isChanged(cut, name: " Horns ", range: (2, 6), tags: cut.tags, result: .make))
        // The copy an athlete got is not a change.
        tag.copy = VaultPhoto(localId: "x", cloudId: nil, addedAt: Date())
        XCTAssertFalse(FilmDeskCutting.isChanged(cut, name: "Horns", range: (2, 6), tags: [tag], result: .make))
        XCTAssertTrue(FilmDeskCutting.isChanged(cut, name: "Horns 2", range: (2, 6), tags: cut.tags, result: .make))
        XCTAssertTrue(FilmDeskCutting.isChanged(cut, name: "Horns", range: (2.5, 6), tags: cut.tags, result: .make))
        XCTAssertTrue(FilmDeskCutting.isChanged(cut, name: "Horns", range: (2, 6), tags: [], result: .make))
        XCTAssertTrue(FilmDeskCutting.isChanged(cut, name: "Horns", range: (2, 6), tags: cut.tags, result: nil))
    }

    /// A highlight keeps its stat, players and camera when re-trimmed.
    func testSavingAnOpenClipKeepsWhatTheCardDoesNotShow() {
        var cut = FilmCut(name: "", start: 10, end: 17)
        cut.auto = true
        cut.event = "basket-1"
        cut.players = [UUID()]
        cut.angleChosen = true
        let saved = FilmDeskCutting.edited(cut, name: " Chen three ", range: (9.5, 17), tags: [], result: .make)
        XCTAssertEqual(saved.id, cut.id)
        XCTAssertEqual(saved.createdAt, cut.createdAt)
        XCTAssertEqual(saved.auto, true)
        XCTAssertEqual(saved.event, "basket-1")
        XCTAssertEqual(saved.players, cut.players)
        XCTAssertEqual(saved.angleChosen, true)
        XCTAssertEqual(saved.name, "Chen three")
        XCTAssertEqual(saved.start, 9.5)
        XCTAssertEqual(saved.result, .make)
    }

    func testUpAndDownStepThroughTheClips() {
        let a = FilmCut(name: "a", start: 1, end: 3), b = FilmCut(name: "b", start: 5, end: 7), c = FilmCut(name: "c", start: 9, end: 11)
        let cuts = [c, a, b]
        XCTAssertEqual(FilmDeskCutting.neighbour(of: a.id, at: 0, in: cuts, forward: true)?.id, b.id)
        XCTAssertEqual(FilmDeskCutting.neighbour(of: a.id, at: 0, in: cuts, forward: false)?.id, nil)
        // Nothing open: from the playhead.
        XCTAssertEqual(FilmDeskCutting.neighbour(of: nil, at: 6, in: cuts, forward: true)?.id, c.id)
        XCTAssertEqual(FilmDeskCutting.neighbour(of: nil, at: 6, in: cuts, forward: false)?.id, b.id)
    }

    func testAClickOnTheStripFindsTheShorterOfTwoOverlappingClips() {
        let long = FilmCut(name: "long", start: 1, end: 9), short = FilmCut(name: "short", start: 4, end: 6)
        XCTAssertEqual(FilmDeskCutting.cut(at: 5, in: [long, short])?.id, short.id)
        XCTAssertEqual(FilmDeskCutting.cut(at: 2, in: [long, short])?.id, long.id)
        XCTAssertNil(FilmDeskCutting.cut(at: 10, in: [long, short]))
    }

    func testFindMatchesNamesPlacesKindsAndResults() {
        let horns = FilmTag(kind: .play, ref: "starter:horns", label: "Horns")
        let chen = FilmTag(kind: .athlete, ref: UUID().uuidString, label: "Chen Zhichen")
        let a = FilmCut(name: "Read the drop", start: 1, end: 3, tags: [horns, chen], result: .make)
        let b = FilmCut(name: "Late closeout", start: 5, end: 7, tags: [], result: .miss)
        XCTAssertTrue(FilmDeskFind(query: "horns").matches(a, name: a.name))
        XCTAssertTrue(FilmDeskFind(query: "drop chen").matches(a, name: a.name))
        XCTAssertFalse(FilmDeskFind(query: "horns").matches(b, name: b.name))
        XCTAssertTrue(FilmDeskFind(kind: .athlete).matches(a, name: a.name))
        XCTAssertFalse(FilmDeskFind(kind: .athlete).matches(b, name: b.name))
        XCTAssertTrue(FilmDeskFind(results: [.miss]).matches(b, name: b.name))
        XCTAssertFalse(FilmDeskFind(results: [.miss]).matches(a, name: a.name))
        // A highlight is found by the name the stat sheet gives it.
        let auto = FilmCut(name: "", start: 9, end: 12)
        XCTAssertTrue(FilmDeskFind(query: "three").matches(auto, name: "Chen three"))
        XCTAssertFalse(FilmDeskFind().isFiltering)
    }
}

extension FilmDeskTests {
    func testAnOpenHighlightReadsNext() {
        let range = FilmDeskRange(inPoint: 2, outPoint: 6)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false, editing: true, changed: true, highlight: true), .save)
        XCTAssertEqual(FilmDeskAction.make(range: range, duration: 60, reelAttached: false, editing: true, changed: false, highlight: true), .next)
        XCTAssertFalse(FilmDeskAction.next.commits)
        XCTAssertEqual(FilmDeskAction.next.key, "↓")
    }

    func testFindCanShowOneAthletesHighlights() {
        let chen = UUID(), wang = UUID()
        var a = FilmCut(name: "", start: 1, end: 3); a.players = [chen, wang]
        var b = FilmCut(name: "", start: 5, end: 7); b.players = [wang]
        let own = FilmCut(name: "Hand cut", start: 9, end: 10)
        let find = FilmDeskFind(player: chen)
        XCTAssertTrue(find.matches(a, name: "x"))
        XCTAssertFalse(find.matches(b, name: "x"))
        XCTAssertFalse(find.matches(own, name: "Hand cut"))
        XCTAssertTrue(find.isFiltering)
    }

    func testAClickNearAStatTickJumpsToIt() {
        XCTAssertEqual(FilmDeskCutting.nearestTick(to: 10.2, in: [4, 10, 18], within: 0.5), 10)
        XCTAssertNil(FilmDeskCutting.nearestTick(to: 12, in: [4, 10, 18], within: 0.5))
        XCTAssertNil(FilmDeskCutting.nearestTick(to: 12, in: [], within: 5))
    }
}

// MARK: Step 5 — the reel
extension FilmDeskTests {
    private func clip(_ s: Double, _ e: Double, speed: Double = 1, film: UUID? = UUID()) -> ReelClip {
        ReelClip(filmId: film, media: VaultPhoto(localId: "x", cloudId: nil, addedAt: Date()), start: s, end: e, speed: speed)
    }

    func testADraggedClipLandsBeforeTheFirstMiddleAfterTheDrop() {
        let ranges: [ClosedRange<Double>] = [0...4, 4...10, 10...12]
        XCTAssertEqual(FilmDeskReelRules.dropIndex(clipRanges: ranges, dragged: 0, dropTime: 8), 1)   // past clip 2's middle (7)
        XCTAssertEqual(FilmDeskReelRules.dropIndex(clipRanges: ranges, dragged: 0, dropTime: 12), 2)
        XCTAssertEqual(FilmDeskReelRules.dropIndex(clipRanges: ranges, dragged: 2, dropTime: 1), 0)
        XCTAssertEqual(FilmDeskReelRules.dropIndex(clipRanges: ranges, dragged: 1, dropTime: 5), 1)  // back where it was
    }

    func testBracketsTrimToThePlayhead() {
        let c = clip(10, 16)
        XCTAssertEqual(FilmDeskReelRules.trimmed(c, toFilm: 12, start: true)?.start, 12)
        XCTAssertEqual(FilmDeskReelRules.trimmed(c, toFilm: 14, start: false)?.end, 14)
        XCTAssertNil(FilmDeskReelRules.trimmed(c, toFilm: 16, start: true))       // nothing would stay
        XCTAssertNil(FilmDeskReelRules.trimmed(c, toFilm: 10, start: true))       // no change
    }

    func testAHandleMovesTheFilmByTheClipsSpeed() {
        let slow = clip(10, 16, speed: 0.5)
        // One reel second at ½× is half a film second.
        XCTAssertEqual(FilmDeskReelRules.dragged(slow, start: true, reelSeconds: 1, filmLength: 60).start, 10.5, accuracy: 0.0001)
        XCTAssertEqual(FilmDeskReelRules.dragged(slow, start: false, reelSeconds: 100, filmLength: 20).end, 20)
        XCTAssertEqual(FilmDeskReelRules.dragged(slow, start: true, reelSeconds: 100, filmLength: 60).start,
                       16 - FilmStudy.shortest, accuracy: 0.0001)
    }

    func testReelToFilmFindsTheFilmUnderThePlayhead() {
        let a = UUID(), b = UUID()
        let reel = StudyReel(title: "R", clips: [clip(10, 14, film: a), clip(20, 22, speed: 0.5, film: b)])
        let timeline = ReelTimeline(reel)
        let first = FilmDeskReelRules.filmUnder(1, in: reel, timeline: timeline)
        XCTAssertEqual(first?.film, a)
        XCTAssertEqual(first?.at ?? 0, 11, accuracy: 0.001)
        let second = FilmDeskReelRules.filmUnder(5, in: reel, timeline: timeline)   // 1 s into the ½× clip
        XCTAssertEqual(second?.film, b)
        XCTAssertEqual(second?.at ?? 0, 20.5, accuracy: 0.001)
        XCTAssertEqual(FilmDeskReelRules.detail(reel, duration: timeline.duration, chinese: false), "Reel · 2 clips · 0:08.0")
    }
}

// MARK: Step 6 — marking up
extension FilmDeskTests {
    private func reel() -> StudyReel {
        StudyReel(title: "R", clips: [ReelClip(filmId: UUID(), media: VaultPhoto(localId: "x", cloudId: nil, addedAt: Date()),
                                               start: 10, end: 16)])
    }
    private func arrow() -> ReelDrawing {
        ReelDrawing(kind: .arrow, points: [ReelPoint(0.2, 0.8), ReelPoint(0.7, 0.3)], arrow: .pass)
    }

    func testDrawingOnAMovingFrameMakesATwoSecondStopFirst() {
        let r = reel()
        let placed = FilmDeskReelRules.placing(arrow(), at: 2, in: r, timeline: ReelTimeline(r))
        XCTAssertTrue(placed.made)
        let stop = try? XCTUnwrap(placed.reel.clips[0].freezes.first)
        XCTAssertEqual(stop?.at ?? 0, 12, accuracy: 0.001)       // the frame under the playhead
        XCTAssertEqual(stop?.hold, 2)
        XCTAssertEqual(stop?.drawings.count, 1)
        XCTAssertTrue(placed.reel.drawings.isEmpty)
        XCTAssertEqual(ReelTimeline(placed.reel).duration, 8, accuracy: 0.001)  // 6 s of film + 2 s held
        // Drawing again while that stop holds adds to it.
        let t = ReelTimeline(placed.reel)
        let again = FilmDeskReelRules.placing(arrow(), at: 2.5, in: placed.reel, timeline: t)
        XCTAssertFalse(again.made)
        XCTAssertEqual(again.reel.clips[0].freezes.count, 1)
        XCTAssertEqual(again.reel.clips[0].freezes.first?.drawings.count, 2)
    }

    func testAZoomStillPlaysOverTheMovingFilm() {
        let r = reel()
        let zoom = ReelDrawing(kind: .zoom, points: [ReelPoint(0.2, 0.2), ReelPoint(0.5, 0.5)])
        let placed = FilmDeskReelRules.placing(zoom, at: 1, in: r, timeline: ReelTimeline(r))
        XCTAssertNil(placed.freeze)
        XCTAssertEqual(placed.reel.drawings.first?.start, 1)
        XCTAssertEqual(placed.reel.drawings.first?.end ?? 0, 3.5, accuracy: 0.001)
    }

    func testShowsMovesAMarkBetweenTheStopAndThePlay() throws {
        let r = reel()
        let mark = arrow()
        let placed = FilmDeskReelRules.placing(mark, at: 2, in: r, timeline: ReelTimeline(r)).reel
        let over = try XCTUnwrap(FilmDeskReelRules.showing(mark.id, overThePlay: true, at: 2, in: placed))
        XCTAssertEqual(over.clips[0].freezes.first?.drawings.count, 0)
        XCTAssertEqual(over.drawings.first?.id, mark.id)
        XCTAssertEqual(over.drawings.first?.start, 2)
        XCTAssertEqual(over.drawings.first?.end ?? 0, 6, accuracy: 0.001)   // 2 s of hold left + 2 s
        let back = try XCTUnwrap(FilmDeskReelRules.showing(mark.id, overThePlay: false, at: 2, in: over))
        XCTAssertTrue(back.drawings.isEmpty)
        XCTAssertEqual(back.clips[0].freezes.first?.drawings.first?.id, mark.id)
        XCTAssertNil(back.clips[0].freezes.first?.drawings.first?.start)
        XCTAssertNil(FilmDeskReelRules.showing(mark.id, overThePlay: false, at: 2, in: back))   // already there
    }

    func testAHoldIsHalfSecondsFromHalfToTen() {
        XCTAssertEqual(FilmDeskReelRules.hold(0.2), 0.5)
        XCTAssertEqual(FilmDeskReelRules.hold(2.3), 2.5)
        XCTAssertEqual(FilmDeskReelRules.hold(12), 10)
        XCTAssertEqual(FilmDeskReelRules.title(of: arrow(), chinese: false), "Pass arrow")
    }
}
