import XCTest
import SwiftData
@testable import Hoopwise

/// A play's game footage (8 Dec 2026): clips named in Photos, kept in one
/// synced row a play — no schema change — and written by one writer.
@MainActor
final class PlayFootageTests: XCTestCase {
    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testTheRecordRoundTripsThroughItsCaption() throws {
        let record = PlayFootageRecord(key: "starter:zone-23", clips: SessionClips.adding([photo("a"), photo("b")], to: []))
        let caption = try XCTUnwrap(PlayFootage.caption(record))
        XCTAssertTrue(caption.hasPrefix(PlayFootage.prefix))
        XCTAssertEqual(PlayFootage.decode(caption: caption), record)
        XCTAssertNil(PlayFootage.decode(caption: "Corner shot"), "a drawing's name is not footage")
        XCTAssertNil(PlayFootage.decode(caption: nil))
    }

    func testAPlayIsFoundByItsKeyWithinAMillisecond() {
        XCTAssertTrue(PlayFootage.sameKey("starter:horns", "starter:horns"))
        XCTAssertFalse(PlayFootage.sameKey("starter:horns", "starter:zone-23"))
        XCTAssertTrue(PlayFootage.sameKey("created:1765000000123", "created:1765000000124"), "CloudKit rounds the date")
        XCTAssertFalse(PlayFootage.sameKey("created:1765000000123", "created:1765000000126"))
        XCTAssertFalse(PlayFootage.sameKey("created:1765000000123", "starter:1765000000123"))
    }

    func testTwoDevicesRowsReadAsOneList() {
        let shared = SessionClips.adding([photo("a", cloud: "A")], to: [])
        let here = PlayFootageRecord(key: "created:100", clips: shared + SessionClips.adding([photo("b")], to: []))
        let there = PlayFootageRecord(key: "created:101", clips: SessionClips.adding([photo("elsewhere", cloud: "A"), photo("c")], to: []))
        let other = PlayFootageRecord(key: "created:900", clips: SessionClips.adding([photo("z")], to: []))
        let clips = PlayFootage.clips(for: "created:100", in: [here, there, other])
        XCTAssertEqual(clips.map(\.media.localId), ["a", "b", "c"], "the same footage is never there twice")
        XCTAssertTrue(PlayFootage.clips(for: "created:500", in: [here, there, other]).isEmpty)
    }

    func testTheWriterKeepsOneRowAPlayAndRemovesItWhenEmpty() throws {
        let manager = try SwiftDataManager.inMemoryForTesting()
        let key = "created:1765000000123"
        manager.setPlayClips(key) { $0 = SessionClips.adding([self.photo("a"), self.photo("b")], to: $0) }
        XCTAssertEqual(manager.playClips(key).map(\.media.localId), ["a", "b"])
        XCTAssertEqual(manager.clips(of: .play(key)).count, 2, "the clips card and the viewer read it by owner")
        XCTAssertTrue(manager.playClips("starter:horns").isEmpty, "another play has none")

        // The same play as another device names it (a millisecond off).
        manager.setClips(of: .play("created:1765000000124")) { list in
            list[0].note = "Watch the weak-side cut"
            list = SessionClips.adding([self.photo("c")], to: list)
        }
        XCTAssertEqual(manager.playClips(key).map(\.media.localId), ["a", "b", "c"])
        XCTAssertEqual(manager.playClips(key).first?.note, "Watch the weak-side cut")

        let kind = PlayFootage.kind
        func rows() throws -> [SDDrillMedia] {
            try manager.modelContext.fetch(FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind }))
        }
        XCTAssertEqual(try rows().count, 1, "one row a play")
        XCTAssertNil(try rows().first?.drill, "no drill owns it, so no drill page lists it")

        // A second device's row for the same play is folded in on the next write.
        let stray = SDDrillMedia(caption: PlayFootage.caption(PlayFootageRecord(
            key: key, clips: SessionClips.adding([photo("d")], to: []))))
        stray.kindRaw = PlayFootage.kind
        manager.modelContext.insert(stray)
        try manager.modelContext.save()
        manager.loadPlayFootage()
        XCTAssertEqual(manager.playClips(key).map(\.media.localId), ["a", "b", "c", "d"])
        manager.setPlayClips(key) { $0.removeAll { $0.media.localId == "b" } }
        XCTAssertEqual(try rows().count, 1)
        XCTAssertEqual(manager.playClips(key).map(\.media.localId), ["a", "c", "d"])

        manager.setPlayClips(key) { $0 = [] }
        XCTAssertTrue(try rows().isEmpty, "no footage, no row")
        XCTAssertTrue(manager.playClips(key).isEmpty)
    }
}
