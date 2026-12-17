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
