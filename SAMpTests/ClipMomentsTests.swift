import XCTest
@testable import Hoopwise

/// Moments and trim (Player Study step 2, 9 Dec 2026): named time marks inside
/// a clip and the part of it that plays — on the shared SessionClip, written
/// only when set, every time in seconds from the start of the WHOLE clip.
/// Pure: no store, no player.
@MainActor
final class ClipMomentsTests: XCTestCase {
    private let frame = 1.0 / 30

    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    // MARK: The clock

    func testTheClockLabelsAndLoops() {
        XCTAssertEqual(ClipTime.label(0), "0:00.0")
        XCTAssertEqual(ClipTime.label(3.44), "0:03.4")
        XCTAssertEqual(ClipTime.label(7.2), "0:07.2")
        XCTAssertEqual(ClipTime.label(75.96), "1:16.0")
        XCTAssertEqual(ClipTime.label(600), "10:00.0")
        XCTAssertEqual(ClipTime.label(.nan), "0:00.0")
        XCTAssertEqual(ClipTime.label(-4), "0:00.0")

        XCTAssertEqual(ClipTime.clamped(-2, to: 10), 0)
        XCTAssertEqual(ClipTime.clamped(12, to: 10), 10)
        XCTAssertEqual(ClipTime.clamped(.nan, to: 10), 0)

        XCTAssertNil(ClipTime.loopRange(start: 2, end: nil, frame: frame, duration: 10))
        XCTAssertEqual(ClipTime.loopRange(start: 2, end: 4.5, frame: frame, duration: 10), 2...4.5)
        XCTAssertNil(ClipTime.loopRange(start: 4, end: 2, frame: frame, duration: 10))
        XCTAssertNil(ClipTime.loopRange(start: 2, end: 2.03, frame: frame, duration: 10), "one frame is not a stretch")
        XCTAssertEqual(ClipTime.loopRange(start: 8, end: 14, frame: frame, duration: 10), 8...10)
    }

    // MARK: Trim

    func testATrimIsInOrderInsideTheClipAndAtLeastTwoFrames() {
        XCTAssertEqual(ClipMoments.trim(start: 2, end: 6, duration: 10, frame: frame), ClipTrim(start: 2, end: 6))
        XCTAssertEqual(ClipMoments.trim(start: 6, end: 2, duration: 10, frame: frame), ClipTrim(start: 2, end: 6), "in order")
        XCTAssertEqual(ClipMoments.trim(start: -3, end: 4, duration: 10, frame: frame), ClipTrim(start: 0, end: 4))
        XCTAssertEqual(ClipMoments.trim(start: 8, end: 40, duration: 10, frame: frame), ClipTrim(start: 8, end: 10), "held inside the clip")
        XCTAssertNil(ClipMoments.trim(start: 2, end: 2.03, duration: 10, frame: frame), "narrower than two frames")
        XCTAssertNotNil(ClipMoments.trim(start: 2, end: 2.07, duration: 10, frame: frame), "two frames is enough")
        XCTAssertNil(ClipMoments.trim(start: 0, end: 10, duration: 10, frame: frame), "the whole clip needs no trim")
        XCTAssertNil(ClipMoments.trim(start: 0.01, end: 9.99, duration: 10, frame: frame), "within half a frame of both ends")
        XCTAssertNotNil(ClipMoments.trim(start: 0, end: 9.9, duration: 10, frame: frame))
        XCTAssertNil(ClipMoments.trim(start: .nan, end: 4, duration: 10, frame: frame))
        XCTAssertNil(ClipMoments.trim(start: 1, end: 4, duration: 0, frame: frame), "a clip whose length is not known")
    }

    func testThePartThatPlaysIsTheTrimOrTheWholeClip() {
        XCTAssertEqual(ClipMoments.window(nil, duration: 10, frame: frame), 0...10)
        XCTAssertFalse(ClipMoments.isTrimmed(nil, duration: 10, frame: frame))
        let trim = ClipTrim(start: 2, end: 6)
        XCTAssertEqual(ClipMoments.window(trim, duration: 10, frame: frame), 2...6)
        XCTAssertTrue(ClipMoments.isTrimmed(trim, duration: 10, frame: frame))
        // A trim the clip cannot honour (shorter footage, a bad record) shows the whole clip.
        XCTAssertEqual(ClipMoments.window(ClipTrim(start: 20, end: 30), duration: 10, frame: frame), 0...10)
        XCTAssertFalse(ClipMoments.isTrimmed(ClipTrim(start: 20, end: 30), duration: 10, frame: frame))
        XCTAssertEqual(ClipMoments.window(ClipTrim(start: 5, end: 5.01), duration: 10, frame: frame), 0...10)
        XCTAssertEqual(ClipMoments.window(ClipTrim(start: 6, end: 30), duration: 10, frame: frame), 6...10)
        // Before the clip has loaded there is nothing to play.
        XCTAssertEqual(ClipMoments.window(trim, duration: 0, frame: frame), 0...0)
        XCTAssertFalse(ClipMoments.isTrimmed(trim, duration: 0, frame: frame))
    }

    func testInAndOutPointsMoveOneAtATime() {
        let trim = ClipTrim(start: 2, end: 6)
        // The in point.
        XCTAssertEqual(ClipMoments.settingStart(3, of: nil, duration: 10, frame: frame), ClipTrim(start: 3, end: 10))
        XCTAssertEqual(ClipMoments.settingStart(4, of: trim, duration: 10, frame: frame), ClipTrim(start: 4, end: 6))
        XCTAssertEqual(ClipMoments.settingStart(7, of: trim, duration: 10, frame: frame), ClipTrim(start: 7, end: 10),
                       "past the out point: the out point goes back to the clip's end")
        XCTAssertEqual(ClipMoments.settingStart(5.99, of: trim, duration: 10, frame: frame), ClipTrim(start: 5.99, end: 10),
                       "less than two frames before the out point counts as past it")
        XCTAssertEqual(ClipMoments.settingStart(0, of: trim, duration: 10, frame: frame), ClipTrim(start: 0, end: 6))
        XCTAssertNil(ClipMoments.settingStart(0, of: ClipTrim(start: 2, end: 10), duration: 10, frame: frame), "back to the whole clip")
        XCTAssertNil(ClipMoments.settingStart(9.99, of: nil, duration: 10, frame: frame), "nothing left to play: unchanged")
        XCTAssertEqual(ClipMoments.settingStart(9.99, of: trim, duration: 10, frame: frame), trim, "nothing left to play: unchanged")
        XCTAssertEqual(ClipMoments.settingStart(.nan, of: trim, duration: 10, frame: frame), trim)
        // The out point.
        XCTAssertEqual(ClipMoments.settingEnd(4, of: nil, duration: 10, frame: frame), ClipTrim(start: 0, end: 4))
        XCTAssertEqual(ClipMoments.settingEnd(5, of: trim, duration: 10, frame: frame), ClipTrim(start: 2, end: 5))
        XCTAssertEqual(ClipMoments.settingEnd(1, of: trim, duration: 10, frame: frame), ClipTrim(start: 0, end: 1),
                       "before the in point: the in point goes back to the clip's start")
        XCTAssertEqual(ClipMoments.settingEnd(10, of: trim, duration: 10, frame: frame), ClipTrim(start: 2, end: 10))
        XCTAssertNil(ClipMoments.settingEnd(10, of: ClipTrim(start: 0, end: 6), duration: 10, frame: frame), "back to the whole clip")
        XCTAssertNil(ClipMoments.settingEnd(0.01, of: nil, duration: 10, frame: frame), "nothing left to play: unchanged")
        XCTAssertEqual(ClipMoments.settingEnd(0.01, of: trim, duration: 10, frame: frame), trim, "nothing left to play: unchanged")
        XCTAssertEqual(ClipMoments.settingEnd(3, of: trim, duration: 0, frame: frame), trim, "a clip whose length is not known")
    }

    func testTheScrubBarCoversThePartThatPlays() {
        XCTAssertEqual(ClipMoments.share(of: 4, in: 2...6), 0.5, accuracy: 1e-9)
        XCTAssertEqual(ClipMoments.share(of: 0, in: 2...6), 0)
        XCTAssertEqual(ClipMoments.share(of: 9, in: 2...6), 1)
        XCTAssertEqual(ClipMoments.share(of: 3, in: 3...3), 0, "nothing to cover")
        XCTAssertEqual(ClipMoments.share(of: .nan, in: 2...6), 0)
        XCTAssertEqual(ClipMoments.time(atShare: 0.25, in: 2...6), 3, accuracy: 1e-9)
        XCTAssertEqual(ClipMoments.time(atShare: 2, in: 2...6), 6)
        XCTAssertEqual(ClipMoments.time(atShare: -1, in: 2...6), 2)
        XCTAssertEqual(ClipMoments.time(atShare: 0.5, in: 0...10), 5, accuracy: 1e-9, "untrimmed: the whole clip, as before")
        XCTAssertEqual(ClipMoments.clamped(1, to: 2...6), 2)
        XCTAssertEqual(ClipMoments.clamped(7, to: 2...6), 6)
        XCTAssertEqual(ClipMoments.clamped(4, to: 2...6), 4)
        XCTAssertEqual(ClipMoments.clamped(.nan, to: 2...6), 2)
    }

    // MARK: Moments

    func testAMomentIsStoredCleanAndInsideTheClip() throws {
        let plant = try XCTUnwrap(ClipMoments.moment(name: "  Plants the outside foot ", note: "   ", time: 7, end: nil,
                                                     duration: 10, frame: frame))
        XCTAssertEqual(plant.name, "Plants the outside foot")
        XCTAssertNil(plant.note)
        XCTAssertEqual(plant.time, 7)
        XCTAssertNil(plant.end)
        XCTAssertNil(ClipMoments.moment(name: "   ", note: "x", time: 7, end: nil, duration: 10, frame: frame), "a moment has a name")
        XCTAssertNil(ClipMoments.moment(name: "x", note: nil, time: .nan, end: nil, duration: 10, frame: frame))

        XCTAssertEqual(ClipMoments.moment(name: "a", note: nil, time: 14, end: nil, duration: 10, frame: frame)?.time, 10)
        XCTAssertEqual(ClipMoments.moment(name: "a", note: nil, time: -1, end: nil, duration: 10, frame: frame)?.time, 0)

        let release = try XCTUnwrap(ClipMoments.moment(name: "Release", note: " Elbow under the ball ", time: 7, end: 9,
                                                       duration: 10, frame: frame))
        XCTAssertEqual(release.end, 9)
        XCTAssertEqual(release.note, "Elbow under the ball")
        XCTAssertEqual(release.trimmedNote, "Elbow under the ball")
        XCTAssertNil(ClipMoments.moment(name: "a", note: nil, time: 7, end: 7.03, duration: 10, frame: frame)?.end, "one frame is a single frame")
        XCTAssertNil(ClipMoments.moment(name: "a", note: nil, time: 7, end: 5, duration: 10, frame: frame)?.end, "an end before its start")
        XCTAssertEqual(ClipMoments.moment(name: "a", note: nil, time: 7, end: 40, duration: 10, frame: frame)?.end, 10)

        // The clip's length not known yet: the times are kept as given.
        let early = try XCTUnwrap(ClipMoments.moment(name: "a", note: nil, time: 7, end: 9, duration: 0, frame: frame))
        XCTAssertEqual(early.time, 7)
        XCTAssertEqual(early.end, 9)

        // The same id is kept, so an edit replaces the moment.
        let id = UUID()
        XCTAssertEqual(ClipMoments.moment(id: id, name: "a", note: nil, time: 1, end: nil, duration: 10, frame: frame)?.id, id)
    }

    func testMomentsStayInTheClipsOrder() {
        let late = ClipMoment(name: "Release", time: 12)
        let early = ClipMoment(name: "Plants the outside foot", time: 7)
        let stretch = ClipMoment(name: "Gather", time: 7, end: 9)
        let twin = ClipMoment(name: "Eyes up", time: 7)
        let sorted = ClipMoments.sorted([late, stretch, early, twin])
        XCTAssertEqual(sorted.map(\.name), ["Eyes up", "Plants the outside foot", "Gather", "Release"],
                       "by time; a single frame before a stretch starting with it; then by name")

        var list = ClipMoments.setting(late, in: [])
        list = ClipMoments.setting(early, in: list)
        XCTAssertEqual(list.map(\.name), ["Plants the outside foot", "Release"])
        // Renamed, re-noted and moved: the same id replaces, and the order follows.
        var moved = early
        moved.name = "Plant"
        moved.note = "Outside foot, toes in"
        moved.time = 13
        list = ClipMoments.setting(moved, in: list)
        XCTAssertEqual(list.map(\.name), ["Release", "Plant"])
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.last?.note, "Outside foot, toes in")
        XCTAssertEqual(ClipMoments.removing(late.id, from: list).map(\.name), ["Plant"])
        XCTAssertEqual(ClipMoments.removing(UUID(), from: list), list)
    }

    func testWhereAMomentStandsAndWhatItRepeats() {
        let point = ClipMoment(name: "Plant", time: 3)
        let stretch = ClipMoment(name: "Release", time: 5, end: 7)
        let window = 2.0...6.0
        XCTAssertTrue(ClipMoments.isInside(point, window: window, frame: frame))
        XCTAssertFalse(ClipMoments.isInside(ClipMoment(name: "a", time: 1), window: window, frame: frame))
        XCTAssertFalse(ClipMoments.isInside(stretch, window: window, frame: frame), "a stretch that runs past the out point")
        XCTAssertTrue(ClipMoments.isInside(ClipMoment(name: "a", time: 2, end: 6), window: window, frame: frame))
        XCTAssertTrue(ClipMoments.isInside(ClipMoment(name: "a", time: 6.01), window: window, frame: frame), "within half a frame")
        XCTAssertTrue(ClipMoments.isInside(stretch, window: 0...10, frame: frame))

        XCTAssertNil(ClipMoments.loop(of: point, frame: frame, duration: 10), "a single frame repeats nothing")
        XCTAssertEqual(ClipMoments.loop(of: stretch, frame: frame, duration: 10), 5...7)
        XCTAssertEqual(ClipMoments.loop(of: stretch, frame: frame, duration: 6), 5...6, "held inside the clip")
        XCTAssertNil(ClipMoments.loop(of: stretch, frame: frame, duration: 5), "the clip is too short for it")

        XCTAssertEqual(ClipMoments.label(point), "0:03.0")
        XCTAssertEqual(ClipMoments.label(stretch), "0:05.0–0:07.0")

        let inner = ClipMoment(name: "Wrist", time: 6, end: 6.5)
        let all = [stretch, point, inner]
        XCTAssertEqual(ClipMoments.current(at: 3.02, in: all, frame: frame)?.name, "Plant", "on the marked frame")
        XCTAssertNil(ClipMoments.current(at: 3.2, in: all, frame: frame), "past a single frame")
        XCTAssertEqual(ClipMoments.current(at: 5.5, in: all, frame: frame)?.name, "Release")
        XCTAssertEqual(ClipMoments.current(at: 6.2, in: all, frame: frame)?.name, "Wrist", "the stretch that started last")
        XCTAssertNil(ClipMoments.current(at: 7.5, in: all, frame: frame))
        XCTAssertNil(ClipMoments.current(at: .nan, in: all, frame: frame))

        XCTAssertNil(ClipMoments.summary([]))
        XCTAssertEqual(ClipMoments.summary([stretch, point]), "0:03.0 Plant · 0:05.0 Release")
        XCTAssertEqual(ClipMoments.summary(all, limit: 1), "0:03.0 Plant · +2")
    }

    // MARK: On the clip

    func testAClipWithoutMomentsOrTrimIsWrittenAsBeforeAndOldClipsDecode() throws {
        let plain = SessionClip(media: photo("a", cloud: "A"), note: "Watch the hips")
        let json = try XCTUnwrap(String(data: JSONEncoder().encode([plain]), encoding: .utf8))
        XCTAssertFalse(json.contains("\"moments\""), "no moments: no key")
        XCTAssertFalse(json.contains("\"trim\""), "no trim: no key")
        // What a build from before step 2 wrote reads as it always did.
        let back = try JSONDecoder().decode([SessionClip].self, from: Data(json.utf8))
        XCTAssertEqual(back, [plain])
        XCTAssertTrue(back[0].allMoments.isEmpty)
        XCTAssertNil(back[0].trim)
    }

    func testMomentsAndTrimRoundTripOnTheClip() throws {
        var clip = SessionClip(media: photo("a"))
        clip.moments = [ClipMoment(name: "Release", time: 12, end: 14, note: "Elbow under the ball"),
                        ClipMoment(name: "Plants the outside foot", time: 7)]
        clip.trim = ClipTrim(start: 5, end: 15)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode([clip])
        let back = try JSONDecoder().decode([SessionClip].self, from: data)
        XCTAssertEqual(back, [clip])
        XCTAssertEqual(back[0].allMoments.map(\.name), ["Plants the outside foot", "Release"], "read in the clip's order")
        XCTAssertEqual(try encoder.encode(back), data, "the same clip gives the same bytes")
    }

    func testAMomentsListOrATrimThisBuildCannotReadNeverLosesTheClip() throws {
        let clip = SessionClip(media: photo("a"), note: "Watch the hips")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(clip)) as? [String: Any])
        object["moments"] = "not a list"
        object["trim"] = ["start": "soon"]
        object["future"] = 1
        var back = try JSONDecoder().decode(SessionClip.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(back, clip, "the clip, its footage and its note are read; what cannot be read is left out")

        // Moments with fewer keys, or more, still read; an empty list is none.
        object["moments"] = [["name": "Release", "time": 12, "later": true], ["time": 3]] as [[String: Any]]
        object["trim"] = ["start": 5, "end": 15, "later": true] as [String: Any]
        back = try JSONDecoder().decode(SessionClip.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(back.allMoments.map(\.name), ["", "Release"])
        XCTAssertEqual(back.allMoments.map(\.time), [3, 12])
        XCTAssertEqual(back.trim, ClipTrim(start: 5, end: 15))
        object["moments"] = [[String: Any]]()
        back = try JSONDecoder().decode(SessionClip.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(back.moments, "an empty list is no moments")

        // A clip without its footage is still not a clip.
        object["media"] = nil
        XCTAssertThrowsError(try JSONDecoder().decode(SessionClip.self, from: JSONSerialization.data(withJSONObject: object)))
    }

    func testMomentsAndTrimAreSetOnOneClipOfAList() {
        var clips = SessionClips.adding([photo("a"), photo("b")], to: [])
        let first = clips[0].id, second = clips[1].id
        let release = ClipMoment(name: "Release", time: 12)
        let plant = ClipMoment(name: "Plants the outside foot", time: 7)
        clips = SessionClips.setting(release, onClip: first, in: clips)
        clips = SessionClips.setting(plant, onClip: first, in: clips)
        XCTAssertEqual(clips[0].allMoments.map(\.name), ["Plants the outside foot", "Release"])
        XCTAssertNil(clips[1].moments, "the other clip is untouched")
        XCTAssertEqual(SessionClips.momentCount(clips), 2)
        XCTAssertEqual(SessionClips.setting(release, onClip: UUID(), in: clips), clips, "a clip that is not there")

        // A trim narrower than a moment's place keeps the moment.
        clips = SessionClips.setting(trim: ClipTrim(start: 10, end: 14), onClip: first, in: clips)
        XCTAssertEqual(clips[0].trim, ClipTrim(start: 10, end: 14))
        XCTAssertEqual(clips[0].allMoments.count, 2, "a moment outside the new part is kept, never deleted")
        XCTAssertFalse(ClipMoments.isInside(plant, window: 10...14, frame: frame))
        XCTAssertNil(clips[1].trim)

        // Moving a clip takes its moments and its trim with it.
        let moved = SessionClips.moving(first, by: 1, in: clips)
        XCTAssertEqual(moved.map(\.id), [second, first])
        XCTAssertEqual(moved[1].allMoments.count, 2)
        XCTAssertEqual(moved[1].trim, ClipTrim(start: 10, end: 14))

        // Removing the trim shows the whole clip again; removing the last moment stores none.
        clips = SessionClips.setting(trim: nil, onClip: first, in: clips)
        XCTAssertNil(clips[0].trim)
        clips = SessionClips.removing(moment: release.id, fromClip: first, in: clips)
        XCTAssertEqual(clips[0].allMoments.map(\.name), ["Plants the outside foot"])
        clips = SessionClips.removing(moment: plant.id, fromClip: first, in: clips)
        XCTAssertNil(clips[0].moments)
        XCTAssertEqual(SessionClips.momentCount(clips), 0)
    }
}
