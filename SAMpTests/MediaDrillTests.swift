import XCTest
@testable import Hoopwise

/// Media drills and the coaching player's arithmetic (3 Dec 2026).
@MainActor
final class MediaDrillTests: XCTestCase {
    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testAMediaDrillCarriesItsClipsInOneTag() {
        let clips = SessionClips.adding([photo("a", cloud: "A"), photo("b")], to: [])
        let drill = DrillItem.mediaDrill(name: "  Hesitation footage ", description: " Watch the hips ", clips: clips)
        XCTAssertTrue(drill.isMediaDrill)
        XCTAssertEqual(drill.name, "Hesitation footage")
        XCTAssertEqual(drill.description, "Watch the hips")
        XCTAssertEqual(drill.clips, clips)
        XCTAssertEqual(drill.tags.filter { $0.hasPrefix(DrillItem.clipsPrefix) }.count, 1)
        // The same clips give the same tag, and none removes it.
        XCTAssertEqual(DrillItem.tags(drill.tags, clips: clips), drill.tags)
        let emptied = DrillItem.tags(drill.tags, clips: [])
        XCTAssertFalse(emptied.contains { $0.hasPrefix(DrillItem.clipsPrefix) })
        XCTAssertTrue(emptied.contains(DrillItem.mediaKindTag), "still a media drill, waiting for footage")
        XCTAssertFalse(DrillItem(name: "Plain", category: .skills).isMediaDrill)
    }

    func testClipsAreWrittenAloneAndSurviveAnEditOfTheDrill() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let made = DrillItem.mediaDrill(name: "Media drill test", description: "", clips: SessionClips.adding([photo("a")], to: []))
        dm.addDrill(made)
        var stored = try XCTUnwrap(dm.drills.first { $0.id == made.id })
        XCTAssertEqual(dm.clips(of: .drill(made.id)).map(\.media.localId), ["a"])

        dm.setClips(of: .drill(made.id)) { $0 = SessionClips.adding([self.photo("b")], to: $0) }
        dm.setClips(of: .drill(made.id)) { $0[0].note = "First step" }
        XCTAssertEqual(dm.clips(of: .drill(made.id)).map(\.media.localId), ["a", "b"])
        XCTAssertEqual(dm.clips(of: .drill(made.id)).first?.note, "First step")

        // Edit Drill saves a copy of the stored drill with its words changed: the clips stay.
        stored = try XCTUnwrap(dm.drills.first { $0.id == made.id })
        var edited = stored
        edited.description = "Now with words"
        dm.updateDrill(edited)
        let after = try XCTUnwrap(dm.drills.first { $0.id == made.id })
        XCTAssertEqual(after.description, "Now with words")
        XCTAssertEqual(after.clips.map(\.media.localId), ["a", "b"])
        XCTAssertTrue(after.isMediaDrill)
        dm.deleteDrill(after)
    }

    func testTheSameWritersServeASessionAndADrill() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        dm.createSession(SessionCreation.Intent(group: .unassigned, start: Date(timeIntervalSince1970: 1_700_000_000),
                                                durationMinutes: 60, title: "Owner lesson"))
        let session = try XCTUnwrap(dm.sessionEvents.first { $0.title == "Owner lesson" })
        dm.setClips(of: .session(session.id)) { $0 = SessionClips.adding([self.photo("s")], to: $0) }
        XCTAssertEqual(dm.clips(of: .session(session.id)).map(\.media.localId), ["s"])
        XCTAssertEqual(dm.sessionEvents.first { $0.id == session.id }?.curriculum.clips.count, 1)
        XCTAssertTrue(dm.clips(of: .drill(UUID())).isEmpty)
        XCTAssertEqual(ClipOwner.session(session.id).idPrefix, "session.clips")
        XCTAssertEqual(ClipOwner.drill(UUID()).idPrefix, "drill.clips")
        dm.deleteSessionEvent(session)
    }

    // MARK: The coaching player

    func testScrubbingLandsInsideTheClipBothWays() {
        XCTAssertEqual(ClipPlayback.clamped(-2, to: 10), 0)
        XCTAssertEqual(ClipPlayback.clamped(12, to: 10), 10)
        XCTAssertEqual(ClipPlayback.clamped(.nan, to: 10), 0)
        // A drag across the whole picture is four seconds, either way.
        XCTAssertEqual(ClipPlayback.dragged(from: 5, translation: 200, width: 400, duration: 20), 7, accuracy: 0.0001)
        XCTAssertEqual(ClipPlayback.dragged(from: 5, translation: -400, width: 400, duration: 20), 1, accuracy: 0.0001)
        XCTAssertEqual(ClipPlayback.dragged(from: 1, translation: -400, width: 400, duration: 20), 0, "never before the start")
        // A clip shorter than that: the whole width is the whole clip.
        XCTAssertEqual(ClipPlayback.dragged(from: 0, translation: 200, width: 400, duration: 2), 1, accuracy: 0.0001)
        XCTAssertEqual(ClipPlayback.dragged(from: 3, translation: 50, width: 0, duration: 10), 3)
    }

    func testAFrameStepStaysOnTheFrameGrid() {
        let frame = ClipPlayback.frameLength(rate: 30)
        XCTAssertEqual(frame, 1.0 / 30, accuracy: 1e-9)
        XCTAssertEqual(ClipPlayback.frameLength(rate: 0), 1.0 / 30, "an unknown rate reads as 30")
        XCTAssertEqual(ClipPlayback.frameLength(rate: 60), 1.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(ClipPlayback.stepped(from: 1.0, frames: 1, frame: frame, duration: 4), 31.0 / 30, accuracy: 1e-9)
        XCTAssertEqual(ClipPlayback.stepped(from: 1.0, frames: -1, frame: frame, duration: 4), 29.0 / 30, accuracy: 1e-9)
        // Between two frames: back goes to the frame before the nearest one.
        XCTAssertEqual(ClipPlayback.stepped(from: 1.01, frames: -1, frame: frame, duration: 4), 29.0 / 30, accuracy: 1e-9)
        XCTAssertEqual(ClipPlayback.stepped(from: 0, frames: -1, frame: frame, duration: 4), 0)
        XCTAssertEqual(ClipPlayback.stepped(from: 4, frames: 1, frame: frame, duration: 4), 4)
    }

    func testTimeAndSpeedRead() {
        XCTAssertEqual(ClipPlayback.label(0), "0:00.0")
        XCTAssertEqual(ClipPlayback.label(3.44), "0:03.4")
        XCTAssertEqual(ClipPlayback.label(75.96), "1:16.0")
        XCTAssertEqual(ClipPlayback.speedLabel(0.25), "¼×")
        XCTAssertEqual(ClipPlayback.speedLabel(0.5), "½×")
        XCTAssertEqual(ClipPlayback.speedLabel(1), "1×")
        XCTAssertEqual(ClipPlayback.speedLabel(0.125), "⅛×")
        XCTAssertEqual(ClipPlayback.speeds, [0.125, 0.25, 0.5, 1])
    }

    /// A moment marked to repeat: both ends, in order, far enough apart.
    func testALoopNeedsBothEndsInOrder() {
        let frame = 1.0 / 30
        XCTAssertNil(ClipPlayback.loopRange(start: 2, end: nil, frame: frame, duration: 10))
        XCTAssertNil(ClipPlayback.loopRange(start: nil, end: 4, frame: frame, duration: 10))
        XCTAssertEqual(ClipPlayback.loopRange(start: 2, end: 4.5, frame: frame, duration: 10), 2...4.5)
        XCTAssertNil(ClipPlayback.loopRange(start: 4, end: 2, frame: frame, duration: 10), "an end before its start is no loop")
        XCTAssertNil(ClipPlayback.loopRange(start: 2, end: 2.03, frame: frame, duration: 10), "one frame is not a moment")
        XCTAssertEqual(ClipPlayback.loopRange(start: 8, end: 14, frame: frame, duration: 10), 8...10, "held inside the clip")
    }

    /// Zooming into the picture: 1× to 5×, and the picture always covers its frame.
    func testZoomAndPanStayOnThePicture() {
        XCTAssertEqual(ClipPlayback.zoomed(1, by: 2), 2)
        XCTAssertEqual(ClipPlayback.zoomed(2, by: 4), 5, "never past 5×")
        XCTAssertEqual(ClipPlayback.zoomed(2, by: 0.2), 1, "never smaller than the frame")
        let size = CGSize(width: 400, height: 200)
        XCTAssertEqual(ClipPlayback.panned(CGSize(width: 90, height: -40), zoom: 1, in: size), .zero, "nothing to move at 1×")
        XCTAssertEqual(ClipPlayback.panned(CGSize(width: 900, height: -900), zoom: 2, in: size), CGSize(width: 200, height: -100))
        XCTAssertEqual(ClipPlayback.panned(CGSize(width: 50, height: 20), zoom: 2, in: size), CGSize(width: 50, height: 20))
    }
}
