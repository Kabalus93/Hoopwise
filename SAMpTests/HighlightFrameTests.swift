import XCTest
import CoreGraphics
@testable import Hoopwise

/// Highlight pictures (19 Dec 2026): where in a clip the picture is taken,
/// when a stored one is taken again, how a film's pictures are kept and
/// synced in one row, and the writer.
@MainActor
final class HighlightFrameTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func film(id: UUID = UUID(), tail: Double = 3, cuts: [FilmCut]) -> StudyFilm {
        let info = GameFilmInfo(sessionId: UUID(), start: start, settings: GameFilmSettings(lead: 12, tail: tail))
        return StudyFilm(id: id, media: VaultPhoto(localId: "x", cloudId: nil, addedAt: start), title: "Game film",
                         kind: .game, duration: 600, cuts: cuts, game: info)
    }

    private func picture(_ width: Int = 1280, _ height: Int = 720) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 0.7, green: 0.5, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    func testThePictureIsThePlayBeforeTheTap() {
        // A highlight runs 12 s before its (last) stat to 3 s after: the
        // picture is a second and a half before the stat.
        let auto = FilmCut(start: 10, end: 25, event: "k", auto: true)
        XCTAssertEqual(HighlightFrames.time(of: auto, tail: 3), 20.5, accuracy: 0.001)
        // A clip cut by hand: its middle.
        XCTAssertEqual(HighlightFrames.time(of: FilmCut(start: 4, end: 10), tail: 3), 7, accuracy: 0.001)
        // A clip too short for that: its middle, never before it starts.
        XCTAssertEqual(HighlightFrames.time(of: FilmCut(start: 10, end: 12, event: "k", auto: true), tail: 3), 11, accuracy: 0.001)
    }

    func testAMovedHighlightWantsANewPicture() {
        let cut = FilmCut(start: 10, end: 25, event: "k", auto: true)
        let f = film(cuts: [cut])
        let frame = HighlightFrame(at: 20.5, jpeg: Data([1]))
        XCTAssertTrue(HighlightFrames.needed(f, have: [cut.id: frame]).isEmpty)
        XCTAssertEqual(HighlightFrames.needed(f, have: [:]).map(\.id), [cut.id])
        var moved = cut
        moved.start += 2; moved.end += 2
        XCTAssertEqual(HighlightFrames.needed(film(cuts: [moved]), have: [cut.id: frame]).map(\.id), [cut.id])
    }

    func testTheRowRoundTripsAndTwoRowsFold() throws {
        let filmId = UUID(), one = UUID(), two = UUID()
        let newer = HighlightFrameSet(film: filmId, frames: [one: HighlightFrame(at: 5, jpeg: Data([1, 2]))])
        let older = HighlightFrameSet(film: filmId, frames: [one: HighlightFrame(at: 9, jpeg: Data([3])),
                                                             two: HighlightFrame(at: 7, jpeg: Data([4]))])
        let caption = try XCTUnwrap(HighlightFrames.caption(newer))
        XCTAssertTrue(caption.hasPrefix(HighlightFrames.prefix))
        XCTAssertEqual(HighlightFrames.decode(caption: caption), newer)
        XCTAssertNil(HighlightFrames.decode(caption: FilmStudy.caption(film(cuts: []))), "a film row is not a frames row")
        let merged = HighlightFrames.merged([newer, older])[filmId]
        XCTAssertEqual(merged?[one]?.at, 5, "the newest row wins a cut")
        XCTAssertEqual(merged?[two]?.at, 7, "the older row still gives the cuts only it has")
    }

    func testOnlyTheFilmsCutsAreKeptWithinTheBudget() {
        let a = FilmCut(start: 1, end: 9), b = FilmCut(start: 20, end: 30)
        let f = film(cuts: [a, b])
        let gone = UUID()
        let small = Data(repeating: 1, count: 1000)
        var kept = HighlightFrames.kept([a.id: HighlightFrame(at: 5, jpeg: small),
                                         gone: HighlightFrame(at: 5, jpeg: small)], film: f)
        XCTAssertEqual(Set(kept.keys), [a.id])
        let big = Data(repeating: 1, count: HighlightFrames.budget * 3 / 4 - 1000)
        kept = HighlightFrames.kept([a.id: HighlightFrame(at: 5, jpeg: big), b.id: HighlightFrame(at: 25, jpeg: big)], film: f)
        XCTAssertEqual(Set(kept.keys), [a.id], "past the budget, the later clips keep the orange card")
    }

    func testAPictureIsASmallJPEGThatReadsBack() throws {
        let jpeg = try XCTUnwrap(HighlightFrames.jpeg(picture()))
        let back = try XCTUnwrap(HighlightFrames.image(jpeg))
        XCTAssertEqual(max(back.width, back.height), Int(HighlightFrames.side))
        XCTAssertEqual(back.height, 225)
        XCTAssertLessThan(jpeg.count, 30_000)
    }

    func testTheWriterKeepsOneRowAFilmAndFollowsItsCuts() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let a = FilmCut(start: 1, end: 9, event: "a", auto: true), b = FilmCut(start: 20, end: 30, event: "b", auto: true)
        let f = film(cuts: [a, b])
        dm.addFilm(f)
        let jpeg = try XCTUnwrap(HighlightFrames.jpeg(picture(320, 180)))
        dm.addHighlightFrames([a.id: HighlightFrame(at: 4.5, jpeg: jpeg)], film: f.id)
        dm.addHighlightFrames([b.id: HighlightFrame(at: 25.5, jpeg: jpeg)], film: f.id)
        let store = HighlightFrameStore.shared
        XCTAssertEqual(Set(store.frames(of: f.id).keys), [a.id, b.id])
        XCTAssertNotNil(store.image(film: f.id, cut: a.id))

        // A cut taken out of the film loses its picture at the next write.
        dm.setFilm(f.id) { $0.cuts.removeAll { $0.id == b.id } }
        dm.addHighlightFrames([:], film: f.id)
        XCTAssertEqual(Set(store.frames(of: f.id).keys), [a.id])

        // The film leaves Film Study: its pictures go with it.
        dm.deleteFilm(f.id)
        XCTAssertTrue(store.frames(of: f.id).isEmpty)
    }
}
