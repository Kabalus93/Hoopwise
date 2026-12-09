import XCTest
import SwiftData
import UIKit
@testable import Hoopwise

/// Player Study (9 Dec 2026): the players the coach studies, each with aspects
/// of their game, an aspect with clips named in Photos and cues — kept in one
/// synced row a player, no schema change, and written by one writer.
@MainActor
final class PlayerStudyTests: XCTestCase {
    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private let made = Date(timeIntervalSince1970: 1_765_000_000)

    /// A clean manager: study rows are not among what the test reset empties.
    private func cleanManager() -> SwiftDataManager {
        let clean = SwiftDataManager.inMemoryForTesting()
        clean.loadPlayerStudy()
        for player in clean.studyPlayers { clean.deleteStudyPlayer(player.id) }
        return clean
    }

    private func rows(_ manager: SwiftDataManager) throws -> [SDDrillMedia] {
        let kind = PlayerStudy.kind
        return try manager.modelContext.fetch(FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind }))
    }

    // MARK: The record

    func testAPlayerRoundTripsThroughItsCaption() throws {
        let player = StudyPlayer(
            name: "Demo Guard", detail: "Point guard", signature: "Changes speed first",
            aspects: [StudyAspect(name: "Jump shot", skill: "shooting", cues: ["Feet set early"],
                                  clips: SessionClips.adding([photo("a", cloud: "A"), photo("b")], to: []))],
            createdAt: made)
        let caption = try XCTUnwrap(PlayerStudy.caption(player))
        XCTAssertTrue(caption.hasPrefix(PlayerStudy.prefix))
        XCTAssertEqual(PlayerStudy.decode(caption: caption), player)
        XCTAssertEqual(PlayerStudy.caption(player), caption, "the same player gives the same caption")
        XCTAssertNil(PlayerStudy.decode(caption: "Corner shot"), "a drawing's name is not a studied player")
        XCTAssertNil(PlayerStudy.decode(caption: nil))
        XCTAssertNil(PlayerStudy.decode(caption: PlayFootage.caption(PlayFootageRecord(key: "starter:horns", clips: []))),
                     "a play's footage is not a studied player")
    }

    func testARecordWithFewerKeysStillReads() throws {
        // What a later build might leave out, or an earlier one never wrote.
        let json = #"{"id":"0A6A11E5-0000-4000-8000-0000000000D1","name":"Demo Wing","aspects":[{"name":"Footwork"}],"future":1}"#
        let caption = PlayerStudy.prefix + Data(json.utf8).base64EncodedString()
        let player = try XCTUnwrap(PlayerStudy.decode(caption: caption))
        XCTAssertEqual(player.name, "Demo Wing")
        XCTAssertEqual(player.detail, "")
        XCTAssertEqual(player.aspects.map(\.name), ["Footwork"])
        XCTAssertTrue(player.aspects[0].cues.isEmpty)
        XCTAssertTrue(player.aspects[0].clips.isEmpty)
        XCTAssertNil(player.aspects[0].skill)
    }

    func testThePortraitRoundTrips() {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
        let stored = PlayerStudy.storedPortrait(jpeg)
        XCTAssertEqual(stored?.hasPrefix(PlayerStudy.portraitPrefix), true)
        XCTAssertEqual(PlayerStudy.decodePortrait(stored), jpeg)
        XCTAssertNil(PlayerStudy.storedPortrait(nil))
        XCTAssertNil(PlayerStudy.storedPortrait(Data()))
        XCTAssertNil(PlayerStudy.decodePortrait("https://example.com/a.jpg"))
    }

    func testAPickedPhotoBecomesASmallJPEG() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 1200), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1600, height: 1200))
        }
        let prepared = try XCTUnwrap(PlayerStudy.preparedPortrait(from: try XCTUnwrap(big.pngData())))
        XCTAssertLessThanOrEqual(prepared.count, PlayerStudy.maxPortraitBytes)
        let image = try XCTUnwrap(UIImage(data: prepared))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height) * image.scale, 480)
        XCTAssertNil(PlayerStudy.preparedPortrait(from: Data("not a picture".utf8)))
    }

    func testInitials() {
        XCTAssertEqual(PlayerStudy.initials("Demo Guard"), "DG")
        XCTAssertEqual(PlayerStudy.initials("  demo  point guard "), "DG")
        XCTAssertEqual(PlayerStudy.initials("Mononym"), "M")
        XCTAssertEqual(PlayerStudy.initials("演示球员"), "演")
        XCTAssertEqual(PlayerStudy.initials("   "), "")
    }

    // MARK: Aspects and cues

    func testEveryStarterSkillIsOneOfTheEight() {
        for starter in PlayerStudy.starters {
            if let skill = starter.skill {
                XCTAssertNotNil(DrillAttribute(rawValue: skill), "\(starter.english): \(skill)")
            }
            XCTAssertFalse(starter.english.isEmpty)
            XCTAssertFalse(starter.chinese.isEmpty)
        }
        XCTAssertEqual(Set(PlayerStudy.starters.map(\.english)).count, PlayerStudy.starters.count)
        XCTAssertEqual(PlayerStudy.defaultStarters.map(\.english), ["Jump shot", "Footwork", "Finishing"])
    }

    func testAnAspectIsNeverThereTwiceAndStartersStepAside() {
        var player = StudyPlayer(name: "Demo Guard", createdAt: made)
        player = PlayerStudy.adding(aspect: "  Jump shot ", skill: "shooting", to: player)
        player = PlayerStudy.adding(aspect: "jump SHOT", skill: nil, to: player)
        player = PlayerStudy.adding(aspect: "   ", skill: nil, to: player)
        player = PlayerStudy.adding(aspect: "脚步", skill: "footwork", to: player)
        XCTAssertEqual(player.aspects.map(\.name), ["Jump shot", "脚步"])
        XCTAssertEqual(player.aspects[0].attribute, .shooting)
        let offered = PlayerStudy.suggestions(for: player).map(\.english)
        XCTAssertFalse(offered.contains("Jump shot"))
        XCTAssertFalse(offered.contains("Footwork"), "a starter filed under its Chinese name is not offered again")
        XCTAssertTrue(offered.contains("Finishing"))
        XCTAssertEqual(offered.count, PlayerStudy.starters.count - 2)
    }

    func testAspectsMoveOnePlace() {
        var player = StudyPlayer(name: "Demo Guard", createdAt: made)
        for name in ["A", "B", "C"] { player = PlayerStudy.adding(aspect: name, skill: nil, to: player) }
        let b = player.aspects[1].id
        XCTAssertEqual(PlayerStudy.moving(aspect: b, by: -1, in: player).aspects.map(\.name), ["B", "A", "C"])
        XCTAssertEqual(PlayerStudy.moving(aspect: b, by: 1, in: player).aspects.map(\.name), ["A", "C", "B"])
        let a = player.aspects[0].id
        XCTAssertEqual(PlayerStudy.moving(aspect: a, by: -1, in: player), player, "already first")
        XCTAssertEqual(PlayerStudy.moving(aspect: UUID(), by: 1, in: player), player)
    }

    func testCuesAreSetAddedAndRemovedByEmptying() {
        var cues = PlayerStudy.setting(cue: 0, to: "  Feet set early ", in: [])
        XCTAssertEqual(cues, ["Feet set early"])
        cues = PlayerStudy.setting(cue: 1, to: "High release", in: cues)
        cues = PlayerStudy.setting(cue: 0, to: "Feet set before the catch", in: cues)
        XCTAssertEqual(cues, ["Feet set before the catch", "High release"])
        XCTAssertEqual(PlayerStudy.setting(cue: 0, to: "   ", in: cues), ["High release"])
        XCTAssertEqual(PlayerStudy.setting(cue: 9, to: "  ", in: cues), cues, "nothing to add")
    }

    func testTheListIsByNameWithOneEntryAPlayer() {
        let id = UUID()
        let newest = StudyPlayer(id: id, name: "Beta", signature: "newest", createdAt: made)
        let older = StudyPlayer(id: id, name: "Beta", signature: "older", createdAt: made)
        let alpha = StudyPlayer(name: "alpha", createdAt: made)
        let listed = PlayerStudy.listed([newest, alpha, older])
        XCTAssertEqual(listed.map(\.name), ["alpha", "Beta"])
        XCTAssertEqual(listed.last?.signature, "newest", "of two records of one player the first given leads")
    }

    func testAPlayerCountsItsClipsAndTheirMoments() {
        var clips = SessionClips.adding([photo("a"), photo("b")], to: [])
        clips = SessionClips.setting(ClipMoment(name: "Feet set", time: 1), onClip: clips[0].id, in: clips)
        clips = SessionClips.setting(ClipMoment(name: "Release", time: 2, end: 3), onClip: clips[0].id, in: clips)
        clips = SessionClips.setting(ClipMoment(name: "Plant", time: 4), onClip: clips[1].id, in: clips)
        let player = StudyPlayer(name: "Demo Guard", aspects: [
            StudyAspect(name: "Jump shot", clips: clips),
            StudyAspect(name: "Footwork", clips: SessionClips.adding([photo("c")], to: [])),
        ], createdAt: made)
        XCTAssertEqual(player.clipCount, 3)
        XCTAssertEqual(player.momentCount, 3)
        XCTAssertEqual(StudyPlayer(name: "Demo Wing", createdAt: made).momentCount, 0)
        // The moments and a trim ride in the player's own record.
        var trimmed = player
        trimmed.aspects[0].clips[0].trim = ClipTrim(start: 0.5, end: 3.5)
        XCTAssertEqual(PlayerStudy.decode(caption: PlayerStudy.caption(trimmed)), trimmed)
    }

    // MARK: The writers

    /// Step 2: a clip's moments and its trim go through the same writer as
    /// its note — the stored record is edited, nothing else on it is lost.
    func testMomentsAndTrimAreWrittenThroughTheClipWriter() throws {
        let manager = cleanManager()
        var player = StudyPlayer(name: "Demo Guard", createdAt: made)
        player = PlayerStudy.adding(aspect: "Jump shot", skill: "shooting", to: player)
        manager.addStudyPlayer(player)
        let owner = ClipOwner.study(player: player.id, aspect: player.aspects[0].id)
        manager.setClips(of: owner) { $0 = SessionClips.adding([self.photo("a"), self.photo("b")], to: $0) }
        let clip = try XCTUnwrap(manager.clips(of: owner).first).id

        let release = ClipMoment(name: "Release", time: 12, end: 14, note: "Elbow under the ball")
        let plant = ClipMoment(name: "Plants the outside foot", time: 7)
        manager.setClips(of: owner) { $0 = SessionClips.setting(release, onClip: clip, in: $0) }
        manager.setClips(of: owner) { $0 = SessionClips.setting(plant, onClip: clip, in: $0) }
        manager.setClips(of: owner) { $0 = SessionClips.setting(trim: ClipTrim(start: 10, end: 15), onClip: clip, in: $0) }

        // What the ROW holds, not what was handed in.
        var stored = try XCTUnwrap(PlayerStudy.decode(caption: try rows(manager).first?.caption))
        XCTAssertEqual(stored.aspects[0].clips[0].allMoments, [plant, release])
        XCTAssertEqual(stored.aspects[0].clips[0].trim, ClipTrim(start: 10, end: 15))
        XCTAssertNil(stored.aspects[0].clips[1].moments)
        XCTAssertEqual(manager.studyPlayer(player.id)?.momentCount, 2)

        // The viewer's note field and a reorder leave them alone.
        manager.setClips(of: owner) { $0[0].note = "Feet set before the catch" }
        manager.setClips(of: owner) { $0 = SessionClips.moving(clip, by: 1, in: $0) }
        let moved = manager.clips(of: owner)
        XCTAssertEqual(moved.map(\.media.localId), ["b", "a"])
        XCTAssertEqual(moved[1].allMoments, [plant, release], "a moment outside the trim is kept")
        XCTAssertEqual(moved[1].trim, ClipTrim(start: 10, end: 15))
        XCTAssertEqual(moved[1].note, "Feet set before the catch")

        // Renamed and re-noted in place; then the trim and the moments come off.
        var renamed = plant
        renamed.name = "Plant"
        renamed.note = "Toes in"
        manager.setClips(of: owner) { $0 = SessionClips.setting(renamed, onClip: clip, in: $0) }
        XCTAssertEqual(manager.clips(of: owner)[1].allMoments.map(\.name), ["Plant", "Release"])
        manager.setClips(of: owner) { $0 = SessionClips.setting(trim: nil, onClip: clip, in: $0) }
        manager.setClips(of: owner) { $0 = SessionClips.removing(moment: release.id, fromClip: clip, in: $0) }
        manager.setClips(of: owner) { $0 = SessionClips.removing(moment: plant.id, fromClip: clip, in: $0) }
        stored = try XCTUnwrap(PlayerStudy.decode(caption: try rows(manager).first?.caption))
        XCTAssertNil(stored.aspects[0].clips[1].trim)
        XCTAssertNil(stored.aspects[0].clips[1].moments, "no moments: nothing stored")
        XCTAssertEqual(stored.aspects[0].clips.count, 2, "the clips themselves are untouched")
        XCTAssertEqual(try rows(manager).count, 1)
    }

    func testAPlayerIsOneRowWithNoDrillAndClipsAreReadByOwner() throws {
        let manager = cleanManager()
        var player = StudyPlayer(name: "Demo Guard", detail: "Point guard", createdAt: made)
        player = PlayerStudy.adding(aspect: "Jump shot", skill: "shooting", to: player)
        player = PlayerStudy.adding(aspect: "Footwork", skill: "footwork", to: player)
        let portrait = Data([0xFF, 0xD8, 0xFF, 0xE0, 9, 9])
        manager.addStudyPlayer(player, portrait: portrait)
        manager.addStudyPlayer(player, portrait: nil)
        XCTAssertEqual(manager.studyPlayers, [player])
        XCTAssertEqual(try rows(manager).count, 1, "one row a player, however often it is added")
        XCTAssertNil(try rows(manager).first?.drill, "no drill owns it, so no drill page lists it")
        XCTAssertEqual(PlayerStudyStore.shared.portraits[player.id], portrait)

        let shot = ClipOwner.study(player: player.id, aspect: player.aspects[0].id)
        let feet = ClipOwner.study(player: player.id, aspect: player.aspects[1].id)
        XCTAssertEqual(shot.idPrefix, "study.clips")
        manager.setClips(of: shot) { $0 = SessionClips.adding([self.photo("a"), self.photo("b")], to: $0) }
        manager.setClips(of: feet) { $0 = SessionClips.adding([self.photo("c")], to: $0) }
        manager.setClips(of: shot) { $0[0].note = "Feet set before the catch" }
        XCTAssertEqual(manager.clips(of: shot).map(\.media.localId), ["a", "b"])
        XCTAssertEqual(manager.clips(of: shot).first?.note, "Feet set before the catch")
        XCTAssertEqual(manager.clips(of: feet).map(\.media.localId), ["c"], "each aspect keeps its own clips")
        XCTAssertEqual(manager.studyPlayer(player.id)?.clipCount, 3)
        XCTAssertTrue(manager.clips(of: .study(player: player.id, aspect: UUID())).isEmpty)
        XCTAssertTrue(manager.clips(of: .study(player: UUID(), aspect: player.aspects[0].id)).isEmpty)

        // The details change; the clips and the portrait stay.
        manager.setStudyPlayer(player.id) { $0.signature = "Changes speed before changing direction" }
        XCTAssertEqual(manager.studyPlayer(player.id)?.signature, "Changes speed before changing direction")
        XCTAssertEqual(manager.clips(of: shot).count, 2)
        XCTAssertEqual(PlayerStudyStore.shared.portraits[player.id], portrait)
        manager.setStudyPortrait(player.id, nil)
        XCTAssertNil(PlayerStudyStore.shared.portraits[player.id])
        XCTAssertEqual(try rows(manager).count, 1)
    }

    func testAChangeCannotGiveAPlayerAnotherIdentity() throws {
        let manager = cleanManager()
        let player = StudyPlayer(name: "Demo Guard", createdAt: made)
        manager.addStudyPlayer(player)
        manager.setStudyPlayer(player.id) { $0 = StudyPlayer(name: "Renamed", createdAt: self.made) }
        XCTAssertEqual(manager.studyPlayers.map(\.id), [player.id])
        XCTAssertEqual(manager.studyPlayer(player.id)?.name, "Renamed")
    }

    func testTwoRowsOfOnePlayerAreFoldedAndDeletingRemovesTheRow() throws {
        let manager = cleanManager()
        let player = StudyPlayer(name: "Demo Guard", signature: "current", createdAt: made)
        let other = StudyPlayer(name: "Demo Wing", createdAt: made)
        manager.addStudyPlayer(player)
        manager.addStudyPlayer(other)

        // The same player as an older row (written on a second device before syncing).
        var stale = player
        stale.signature = "stale"
        let stray = SDDrillMedia(caption: PlayerStudy.caption(stale), updatedAt: Date(timeIntervalSince1970: 1_000))
        stray.kindRaw = PlayerStudy.kind
        manager.modelContext.insert(stray)
        try manager.modelContext.save()
        manager.loadPlayerStudy()
        XCTAssertEqual(manager.studyPlayers.map(\.name), ["Demo Guard", "Demo Wing"], "one entry a player")
        XCTAssertEqual(manager.studyPlayer(player.id)?.signature, "current", "the newest row is read")
        XCTAssertEqual(try rows(manager).count, 3)

        manager.setStudyPlayer(player.id) { $0.detail = "Point guard" }
        XCTAssertEqual(try rows(manager).count, 2, "the next write folds a player's rows into one")
        XCTAssertEqual(manager.studyPlayer(player.id)?.signature, "current")

        manager.deleteStudyPlayer(player.id)
        XCTAssertEqual(manager.studyPlayers, [other])
        XCTAssertEqual(try rows(manager).count, 1)
        manager.deleteStudyPlayer(other.id)
        XCTAssertTrue(try rows(manager).isEmpty)
        XCTAssertTrue(manager.studyPlayers.isEmpty)
    }
}
