import XCTest
@testable import Hoopwise

/// A session's clips (3 Dec 2026): videos and photos named in the coach's
/// Photos library, kept on the session, written by their own writer.
@MainActor
final class SessionClipsTests: XCTestCase {
    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testAClipIsNeverAddedTwiceAndKeepsTheCoachsOrder() {
        var clips = SessionClips.adding([photo("a"), photo("b", cloud: "B")], to: [])
        XCTAssertEqual(clips.map(\.media.localId), ["a", "b"])
        // The same video filed again — here by this device's id, there by iCloud's.
        clips = SessionClips.adding([photo("a"), photo("other-device", cloud: "B"), photo("c")], to: clips)
        XCTAssertEqual(clips.map(\.media.localId), ["a", "b", "c"])

        let moved = SessionClips.moving(clips[2].id, by: -1, in: clips)
        XCTAssertEqual(moved.map(\.media.localId), ["a", "c", "b"])
        XCTAssertEqual(SessionClips.moving(clips[0].id, by: -1, in: clips), clips, "already first")
        XCTAssertEqual(SessionClips.moving(clips[2].id, by: 1, in: clips), clips, "already last")
    }

    func testThePlanJSONHasNoClipsKeyUntilThereAreSomeAndOldPlansDecode() throws {
        var plan = SessionCurriculum(warmupDrillIds: [UUID()])
        var json = try XCTUnwrap(String(data: JSONEncoder().encode(plan), encoding: .utf8))
        XCTAssertFalse(json.contains("\"clips\""), "a plan without clips is written as before")
        XCTAssertTrue(try JSONDecoder().decode(SessionCurriculum.self, from: Data(json.utf8)).clips.isEmpty)

        var clip = SessionClip(media: photo("a", cloud: "A"))
        clip.note = "  Watch the hips on the hesitation  "
        plan.clips = [clip]
        json = try XCTUnwrap(String(data: JSONEncoder().encode(plan), encoding: .utf8))
        let back = try JSONDecoder().decode(SessionCurriculum.self, from: Data(json.utf8))
        XCTAssertEqual(back.clips, [clip])
        XCTAssertEqual(back.clips.first?.trimmedNote, "Watch the hips on the hesitation")
        XCTAssertNil(SessionClip(media: photo("b"), note: "  ").trimmedNote)
    }

    func testClipsAreWrittenAloneAndAnOlderCopyOfTheSessionNeverDropsThem() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Clip Kid")
        dm.addStudent(kid)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        dm.createSession(SessionCreation.Intent(group: .unassigned, start: start, durationMinutes: 60,
                                                title: "Clips lesson", roster: [kid.id]))
        let opened = try XCTUnwrap(dm.sessionEvents.first { $0.title == "Clips lesson" })
        let revisions = dm.sessionRevisions(for: opened.id).count

        dm.setSessionClips(sessionId: opened.id) { $0 = SessionClips.adding([self.photo("a"), self.photo("b")], to: $0) }
        var stored = try XCTUnwrap(dm.sessionEvents.first { $0.id == opened.id })
        XCTAssertEqual(stored.curriculum.clips.map(\.media.localId), ["a", "b"])
        XCTAssertGreaterThan(stored.updatedAt, opened.updatedAt, "stamped, so it syncs and open pages refresh")
        XCTAssertEqual(dm.sessionRevisions(for: opened.id).count, revisions, "adding a clip uses no restore point")

        // A page opened BEFORE the clips were added saves its plan: the clips stay.
        var stale = opened
        stale.curriculum.warmupDrillIds = [UUID()]
        dm.updateSessionEvent(stale)
        stored = try XCTUnwrap(dm.sessionEvents.first { $0.id == opened.id })
        XCTAssertEqual(stored.curriculum.warmupDrillIds, stale.curriculum.warmupDrillIds)
        XCTAssertEqual(stored.curriculum.clips.map(\.media.localId), ["a", "b"])

        // The note and removal go through the same writer; an unchanged list is not a write.
        let first = stored.curriculum.clips[0].id
        dm.setSessionClips(sessionId: opened.id) { $0[0].note = "Footwork" }
        dm.setSessionClips(sessionId: opened.id) { $0.removeAll { $0.id != first } }
        stored = try XCTUnwrap(dm.sessionEvents.first { $0.id == opened.id })
        XCTAssertEqual(stored.curriculum.clips.map(\.note), ["Footwork"])
        let stamp = stored.updatedAt
        dm.setSessionClips(sessionId: opened.id) { _ in }
        XCTAssertEqual(dm.sessionEvents.first { $0.id == opened.id }?.updatedAt, stamp)
        dm.deleteSessionEvent(stored)
        dm.deleteStudent(kid)
    }

    /// A skipped session hands its plan to the next one: the clips go with it.
    func testClipsMoveOnWithThePlan() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        var p = Program(name: "Clips private", ageGroup: .u12)
        p.recurringDays = []
        dm.addProgram(p)
        var made: [UUID] = []
        for day in [8, 15] {
            let start = Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: day, hour: 9))!
            var intent = SessionCreation.Intent(group: .program(p.id), start: start, durationMinutes: 60)
            intent.curriculum = SessionCurriculum(skillDrillIds: [UUID()])
            made.append(dm.createSession(intent).session.id)
        }
        func s(_ id: UUID) -> SessionEvent { dm.sessionEvents.first { $0.id == id }! }
        dm.setSessionClips(sessionId: made[0]) { $0 = SessionClips.adding([self.photo("hesi")], to: $0) }
        dm.setSessionClips(sessionId: made[1]) { $0 = SessionClips.adding([self.photo("later")], to: $0) }
        let plan = s(made[0]).curriculum.skillDrillIds

        var first = s(made[0])
        XCTAssertTrue(SessionLifecycle.apply(.cancel, to: &first))
        dm.updateSessionEvent(first)
        XCTAssertEqual(s(made[1]).curriculum.skillDrillIds, plan, "the plan moved on")
        XCTAssertEqual(s(made[1]).curriculum.clips.map(\.media.localId), ["hesi"], "and its clips with it")
        XCTAssertEqual(s(made[0]).curriculum.clips.map(\.media.localId), ["hesi"], "the skipped session keeps its plan as the record")
        dm.makeUpOffer = nil
        dm.deleteProgram(p)
    }
}
