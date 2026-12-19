import XCTest
@testable import Hoopwise

/// Delete and undo at every step (19 Dec 2026, Luther: "ability to delete
/// clips and video and undo stuff should be built in at every step and it
/// should be foolproof"): the desk's undo history, and films and reels put
/// back exactly — clips refiled where they were.
@MainActor
final class UndoEverywhereTests: XCTestCase {
    private let made = Date(timeIntervalSince1970: 1_765_000_000)

    private func manager() -> SwiftDataManager {
        let dm = SwiftDataManager.inMemoryForTesting()
        dm.loadFilms()
        for film in dm.studyFilms { dm.deleteFilm(film.id) }
        for reel in dm.studyReels { dm.deleteReel(reel.id) }
        return dm
    }

    private func film() -> StudyFilm {
        StudyFilm(media: VaultPhoto(localId: UUID().uuidString, cloudId: nil, addedAt: made), title: "Game", duration: 600, createdAt: made)
    }

    func testTheHistoryStepsBackAndForwardAndFoldsTyping() {
        var h = UndoHistory<Int>()
        XCTAssertFalse(h.canUndo)
        h.record(1); h.record(2)
        XCTAssertEqual(h.undo(from: 3), 2)
        XCTAssertEqual(h.undo(from: 2), 1)
        XCTAssertNil(h.undo(from: 1))
        XCTAssertEqual(h.redo(from: 1), 2)
        XCTAssertEqual(h.redo(from: 2), 3)
        h.record(3)
        XCTAssertFalse(h.canRedo, "a new change clears redo")

        var typing = UndoHistory<String>()
        typing.record("", key: "title"); typing.record("H", key: "title"); typing.record("Ho", key: "title")
        XCTAssertEqual(typing.undo(from: "Hoo"), "", "typing a title is one step")
        XCTAssertFalse(typing.canUndo)

        var long = UndoHistory<Int>()
        for i in 0..<80 { long.record(i) }
        var steps = 0
        var now = 80
        while let back = long.undo(from: now) { now = back; steps += 1 }
        XCTAssertEqual(steps, UndoHistory<Int>.limit)
    }

    func testADeletedClipComesBackFiledWhereItWas() throws {
        let dm = manager()
        let f = film()
        dm.addFilm(f)
        let play = FilmTag(kind: .play, ref: "starter:undo-horns", label: "Horns")
        let cut = FilmCut(name: "Horns", start: 10, end: 16, tags: [play])
        dm.saveCut(cut, in: f.id)
        XCTAssertEqual(dm.playClips(play.ref).map(\.id), [cut.id])
        let before = try XCTUnwrap(dm.studyFilm(f.id))

        dm.deleteCut(cut.id, in: f.id)
        XCTAssertTrue(dm.playClips(play.ref).isEmpty)
        dm.restoreFilm(before)
        XCTAssertEqual(dm.studyFilm(f.id)?.cuts.map(\.id), [cut.id])
        XCTAssertEqual(dm.playClips(play.ref).map(\.id), [cut.id], "the play has its clip again")

        // And a clip added since goes away again with Undo.
        let later = FilmCut(name: "Later", start: 30, end: 35, tags: [play])
        dm.saveCut(later, in: f.id)
        dm.restoreFilm(before)
        XCTAssertEqual(dm.studyFilm(f.id)?.cuts.map(\.id), [cut.id])
        XCTAssertEqual(dm.playClips(play.ref).map(\.id), [cut.id])
        dm.deleteFilm(f.id)
        dm.setPlayClips(play.ref) { $0 = [] }
    }

    func testARemovedFilmComesBackWithEveryClipAndCredit() throws {
        let dm = manager()
        var f = film()
        f.cuts = [FilmCredits.applied([FilmCredit(player: UUID(), act: .two)], to: FilmCut(name: "Two", start: 4, end: 9))]
        dm.addFilm(f)
        let removed = try XCTUnwrap(dm.removeFilm(f.id))
        XCTAssertNil(dm.studyFilm(f.id))
        dm.restoreFilm(removed)
        XCTAssertEqual(dm.studyFilm(f.id), removed, "back exactly as it was")
        dm.deleteFilm(f.id)
    }

    func testADeletedReelComesBack() throws {
        let dm = manager()
        let f = film()
        dm.addFilm(f)
        var reel = StudyReel(title: "Undo reel")
        reel.clips = [ReelClip(cut: FilmCut(start: 1, end: 4), of: f)]
        dm.addReel(reel)
        let removed = try XCTUnwrap(dm.removeReel(reel.id))
        XCTAssertNil(dm.studyReel(reel.id))
        dm.restoreReel(removed)
        XCTAssertEqual(dm.studyReel(reel.id)?.clips.count, 1)
        XCTAssertEqual(dm.studyReel(reel.id)?.title, "Undo reel")
        dm.deleteReel(reel.id)
        dm.deleteFilm(f.id)
    }
}
