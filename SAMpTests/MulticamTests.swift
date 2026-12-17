import XCTest
import AVFoundation
@testable import Hoopwise

/// MULTICAM (17 Dec 2026): several phones film one game. Angles grouped into
/// plays, the angle a play plays from, the same moment across angles, the
/// session reel with replays, lining up by sound, the guest's messages and
/// stores. Pure: no store, no video.
@MainActor
final class MulticamTests: XCTestCase {
    private let blue = UUID(), white = UUID()
    private let a = UUID(), b = UUID(), c = UUID()
    private let session = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func game(_ actions: [(GameStatAction.Kind, UUID, UUID, Double, UUID?)]) -> SessionGame {
        let x = GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [a, b])
        let y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c])
        var g = SessionGame(sessionId: session, gameType: .twoTeam, teams: [x, y], status: .inProgress)
        g.activeTeamIds = [blue, white]
        for (kind, player, team, seconds, assist) in actions {
            var action = GameStatAction(playerId: player, teamId: team, kind: kind)
            action.assistId = assist
            action.at = start.addingTimeInterval(seconds)
            action.apply(to: &g)
            g.events = (g.events ?? []) + [action]
        }
        return g
    }

    /// A film of the session that started `late` seconds after the clock's
    /// zero, with its highlights cut from `games`.
    private func angle(_ mount: GameCameraAngle.Mount, place: GameCameraAngle.Place? = nil, late: Double = 0,
                       duration: Double = 600, games: [SessionGame]) -> StudyFilm {
        let info = GameFilmInfo(sessionId: session, start: start.addingTimeInterval(late),
                                settings: GameFilmSettings(lead: 12, tail: 3),
                                angle: GameCameraAngle(mount: mount, place: place, confirmed: true))
        var film = StudyFilm(media: VaultPhoto(localId: UUID().uuidString, cloudId: nil, addedAt: start),
                             title: "Game film", kind: .game, duration: duration, game: info)
        film.cuts = GameHighlights.reconcile(film, games: games) ?? []
        return film
    }

    // MARK: Angles

    func testAnAngleNamesTheCameraAndRanksGimbalFirst() {
        XCTAssertEqual(GameCameraAngle(mount: .gimbal).label(chinese: false), "Gimbal")
        XCTAssertEqual(GameCameraAngle(mount: .tripod, place: .corner).label(chinese: false), "Corner")
        XCTAssertEqual(GameCameraAngle(mount: .tripod, place: .other, note: "Stands").label(chinese: false), "Stands")
        XCTAssertEqual(GameCameraAngle(mount: .handheld, by: "Mike").label(chinese: false), "Handheld · Mike")
        XCTAssertEqual(GameCameraAngle(mount: .tripod).label(chinese: true), "三脚架")
        XCTAssertLessThan(GameCameraAngle(mount: .gimbal).rank, GameCameraAngle(mount: .tripod).rank)
        XCTAssertLessThan(GameCameraAngle(mount: .tripod).rank, GameCameraAngle(mount: .handheld).rank)
        XCTAssertFalse(GameCameraAngle.guess(gimbalConnected: true).isAnswered)
        XCTAssertEqual(GameCameraAngle.guess(gimbalConnected: true).mount, .gimbal)
    }

    func testAnOldFilmReadsAsTheGimbalAndANewOneRoundTrips() throws {
        let old = #"{"sessionId":"\#(session.uuidString)","start":0}"#
        let info = try JSONDecoder().decode(GameFilmInfo.self, from: Data(old.utf8))
        XCTAssertNil(info.angle)
        XCTAssertEqual(info.cameraAngle.mount, .gimbal)
        XCTAssertEqual(info.effectiveStart, info.start)
        XCTAssertFalse(info.needsLineUp)

        var new = GameFilmInfo(sessionId: session, start: start, angle: GameCameraAngle(mount: .handheld, by: "Mike"),
                               alignedBy: "date")
        new.alignment = 1.5
        let back = try JSONDecoder().decode(GameFilmInfo.self, from: JSONEncoder().encode(new))
        XCTAssertEqual(back, new)
        XCTAssertEqual(back.effectiveStart, start.addingTimeInterval(1.5))
        XCTAssertEqual(back.filmTime(of: start.addingTimeInterval(10)), 8.5, accuracy: 0.0001)
        XCTAssertTrue(back.needsLineUp)
        // An unknown mount reads as a tripod, never a failed film.
        let odd = try JSONDecoder().decode(GameCameraAngle.self, from: Data(#"{"mount":"drone"}"#.utf8))
        XCTAssertEqual(odd.mount, .tripod)
    }

    func testTheSameMomentInAnotherAngle() {
        let g = game([])
        let gimbal = angle(.gimbal, games: [g])
        let corner = angle(.tripod, place: .corner, late: 4, games: [g])
        // 30 s into the gimbal's film is 26 s into the corner's (it started 4 s later).
        XCTAssertEqual(GameAngles.time(30, from: gimbal, to: corner), 26, accuracy: 0.0001)
        XCTAssertEqual(GameAngles.time(26, from: corner, to: gimbal), 30, accuracy: 0.0001)
        XCTAssertFalse(GameAngles.covers(corner, at: GameAngles.time(2, from: gimbal, to: corner)),
                       "2 s into the gimbal's film the corner was not rolling yet")
    }

    func testEachPlayIsOnceWithEveryAngleThatFilmedIt() {
        let g = game([(.points(2), a, blue, 60, b), (.block, c, white, 200, nil), (.points(3), b, blue, 400, nil)])
        let gimbal = angle(.gimbal, games: [g])
        let corner = angle(.tripod, place: .corner, late: 2, games: [g])
        let plays = GameAngles.plays([corner, gimbal])
        XCTAssertEqual(plays.count, 3, "three plays, not six")
        XCTAssertTrue(plays.allSatisfy { $0.angles.count == 2 })
        XCTAssertEqual(plays[0].players.sorted { $0.uuidString < $1.uuidString }, [a, b].sorted { $0.uuidString < $1.uuidString })
        XCTAssertEqual(plays[0].chosen.filmId, gimbal.id, "the gimbal plays first")
        XCTAssertEqual(GameAngles.plays(of: c, in: plays).count, 1)
    }

    func testACameraThatStartedLateDoesNotWinWithAClippedClip() {
        // A basket at 20 s: the gimbal filmed from 0, a corner from 14 s — its
        // clip starts at its own first frame, 6 s short.
        let g = game([(.points(2), a, blue, 20, nil)])
        let gimbal = angle(.gimbal, late: 14, games: [g])
        let corner = angle(.tripod, place: .corner, games: [g])
        let play = GameAngles.plays([gimbal, corner])[0]
        XCTAssertEqual(play.angles.count, 2)
        XCTAssertEqual(play.chosen.filmId, corner.id, "the whole clip wins over the better-ranked clipped one")
    }

    func testTheCoachsPickWins() {
        let g = game([(.points(2), a, blue, 60, nil)])
        let gimbal = angle(.gimbal, games: [g])
        var corner = angle(.tripod, place: .corner, games: [g])
        corner.cuts[0].angleChosen = true
        let play = GameAngles.plays([gimbal, corner])[0]
        XCTAssertEqual(play.chosen.filmId, corner.id)
        XCTAssertTrue(play.picked)
        XCTAssertEqual(play.others.map(\.filmId), [gimbal.id])
    }

    func testClipsStartingWithDifferentStatsAreStillOnePlay() {
        // A steal at 50 s and the basket it led to at 56 s. The corner camera
        // started at 52 s: for it the clip starts with the basket.
        let g = game([(.steal, b, blue, 50, nil), (.points(2), b, blue, 56, nil)])
        let gimbal = angle(.gimbal, games: [g])
        let corner = angle(.tripod, place: .corner, late: 52, games: [g])
        XCTAssertNotEqual(gimbal.cuts.first?.event, corner.cuts.first?.event)
        let plays = GameAngles.plays([gimbal, corner])
        XCTAssertEqual(plays.count, 1, "matched by the time on the clock")
        XCTAssertEqual(plays[0].angles.count, 2)
    }

    func testTheSessionReelReplaysTheBiggestPlaysFromAnotherAngle() {
        // Blue wins easily, so no basket is a closing one.
        let g = game([(.points(3), a, blue, 60, b), (.rebound, c, white, 120, nil), (.points(3), b, blue, 200, nil),
                      (.points(1), c, white, 300, nil)])
        let gimbal = angle(.gimbal, games: [g])
        let corner = angle(.tripod, place: .corner, games: [g])
        let reel = GameAngles.reel([gimbal, corner], games: [g], replays: true)
        // The assisted three (worth 4) gets a replay; the others do not.
        XCTAssertEqual(reel.count, 4)
        XCTAssertEqual(reel[0].filmId, gimbal.id)
        XCTAssertFalse(reel[0].replay)
        XCTAssertTrue(reel[1].replay)
        XCTAssertEqual(reel[1].filmId, corner.id)
        XCTAssertEqual(reel[1].speed, GameAngles.replaySpeed)
        XCTAssertFalse(reel[2].replay)
        XCTAssertFalse(reel[3].replay)
        XCTAssertEqual(GameAngles.reel([gimbal, corner], games: [g], replays: false).count, 3)
    }

    func testLinedUpLaterTheHighlightsFollow() {
        let g = game([(.points(2), a, blue, 60, nil)])
        var film = angle(.tripod, games: [g])
        let before = film.cuts[0].start
        film.game?.alignment = 2
        film.cuts = GameHighlights.reconcile(film, games: [g]) ?? film.cuts
        XCTAssertEqual(film.cuts[0].start, before - 2, accuracy: 0.0001, "the film started 2 s later: the play is 2 s earlier in it")
    }

    // MARK: Lining up by sound

    /// Clicks at seconds `times` in a 8 kHz mono track `length` long.
    private func clicks(_ times: [Double], length: Double) -> [Float] {
        var out = [Float](repeating: 0, count: Int(length * AngleAlignment.sampleRate))
        var seed: UInt64 = 7
        for i in out.indices {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            out[i] = Float(Int64(bitPattern: seed >> 11) % 1000) / 100_000   // a little room noise
        }
        for t in times {
            let i = Int(t * AngleAlignment.sampleRate)
            for k in 0..<240 where i + k < out.count { out[i + k] += 0.8 * Float(1 - Double(k) / 240) * (k % 2 == 0 ? 1 : -1) }
        }
        return out
    }

    func testTheSoundFindsHowFarApartTwoFilmsAre() throws {
        // The same game heard by two phones; the other one is 1.234 s later.
        var events: [Double] = []
        for i in 0..<40 {
            let second = Double((i * 37) % 56)
            let fraction = Double(i % 7) * 0.13
            events.append(2 + second + fraction)
        }
        events.sort()
        let reference = clicks(events, length: 60)
        let other = clicks(events.map { $0 + 1.234 }, length: 64)
        let match = try XCTUnwrap(AngleAlignment.match(reference: AngleAlignment.onsets(reference),
                                                       in: AngleAlignment.onsets(other)))
        XCTAssertTrue(match.isClear)
        XCTAssertEqual(Double(match.index) * AngleAlignment.hop, 1.234, accuracy: 0.011)
    }

    func testNoiseIsRefused() {
        var seed: UInt64 = 42
        func noise(_ n: Int) -> [Float] {
            (0..<n).map { _ in
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Float(Int64(bitPattern: seed >> 11) % 1000) / 1000
            }
        }
        let a = noise(8000 * 20), b = noise(8000 * 24)
        let match = AngleAlignment.match(reference: AngleAlignment.onsets(a), in: AngleAlignment.onsets(b))
        XCTAssertFalse(match?.isClear ?? false)
    }

    func testACorrectionMovesTheOtherFilmsStartAndRespectsTheClock() {
        // The starts say the other is 5 s ahead (delta 5); the sound found the
        // reference's part (from 10 s) at 14.2 s in the other, searched from 9 s.
        let match = AngleAlignment.Match(index: Int((14.2 - 9) / AngleAlignment.hop), score: 0.8, runnerUp: 0.2)
        let fix = AngleAlignment.correction(match: match, referenceStart: 10, otherStart: 9, delta: 5)
        XCTAssertEqual(fix ?? 0, 0.8, accuracy: 0.011, "really 4.2 s ahead: its start moves 0.8 s later")
        XCTAssertFalse(AngleAlignment.applies(0.2, clockMeasured: true), "the clock is trusted within ¼ s")
        XCTAssertTrue(AngleAlignment.applies(0.4, clockMeasured: true))
        XCTAssertTrue(AngleAlignment.applies(0.1, clockMeasured: false))
        let vague = AngleAlignment.Match(index: 3, score: 0.3, runnerUp: 0.28)
        XCTAssertNil(AngleAlignment.correction(match: vague, referenceStart: 0, otherStart: 0, delta: 0))
    }

    func testTheComparedStretchLeavesRoomToSlide() {
        // A 58 s overlap searched ±60 s: compared whole it could not move.
        let short = AngleAlignment.window(overlap: 58, search: 60) ?? 0
        XCTAssertLessThan(short, 58)
        XCTAssertGreaterThanOrEqual(short, AngleAlignment.shortestWindow)
        // A real game: two minutes of it, searched ±60 s.
        XCTAssertEqual(AngleAlignment.window(overlap: 1800, search: 60), AngleAlignment.window)
        XCTAssertNil(AngleAlignment.window(overlap: 10, search: 60))
    }

    /// End to end: two films written with sound (AAC, as a phone would),
    /// read back, lined up. Bounce times are irregular, as in a game.
    func testTwoRecordedFilmsLineUpBySound() async throws {
        var seed: UInt64 = 99
        var bounces: [Double] = []
        var t = 1.0
        while t < 58 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            t += 0.35 + Double(seed >> 40) / Double(1 << 24) * 1.1
            bounces.append(t)
        }
        let late = 1.3
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let a = dir.appendingPathComponent("a.mov"), b = dir.appendingPathComponent("b.mov")
        await GameFilmDemo.makeFilm(seconds: 60, to: a, clicks: bounces)
        await GameFilmDemo.makeFilm(seconds: 58, to: b, clicks: bounces.map { $0 - late }.filter { $0 > 0 }, clockOffset: late)
        let fix = await AngleAlignment.correction(reference: AVURLAsset(url: a), referenceDuration: 60,
                                                  other: AVURLAsset(url: b), otherDuration: 58,
                                                  delta: 0, clockMeasured: false)
        XCTAssertEqual(try XCTUnwrap(fix), late, accuracy: 0.03)
    }

    // MARK: Side by side

    func testAFollowerWaitsWhereItWasNotRolling() {
        XCTAssertEqual(AngleSyncPlayback.target(masterTime: 30, delta: -4, duration: 100), 26)
        XCTAssertNil(AngleSyncPlayback.target(masterTime: 2, delta: -4, duration: 100))
        XCTAssertNil(AngleSyncPlayback.target(masterTime: 98, delta: 4, duration: 100))
        XCTAssertGreaterThan(AngleSyncPlayback.tolerance(playing: true, frame: 1.0 / 30),
                             AngleSyncPlayback.tolerance(playing: false, frame: 1.0 / 30))
    }

    // MARK: Someone else's phone

    func testTheJoinLinkCarriesOnlyTheSessionAndAKey() throws {
        let join = GuestJoin(sessionId: session, key: GuestJoin.newKey())
        XCTAssertEqual(join.url.scheme, "hoopwise")
        XCTAssertEqual(GuestJoin(url: join.url), join)
        XCTAssertNil(GuestJoin(url: URL(string: "hoopwise://camera/join?s=\(session.uuidString)")!))
        XCTAssertNil(GuestJoin(url: URL(string: "hoopwise://session/\(session.uuidString)")!))
        XCTAssertNil(GuestJoin(url: URL(string: "hoopwise://camera/join?s=nope&k=abcdefgh")!))
        XCTAssertEqual(join.key.count, 10)
        XCTAssertNotEqual(GuestJoin(sessionId: session, key: "abcdefgh").invitation,
                          GuestJoin(sessionId: session, key: "abcdefgz").invitation)
    }

    func testKeysAreGoodForSevenDaysAndOneSession() {
        let defaults = UserDefaults(suiteName: "multicam.keys.\(UUID().uuidString)")!
        let now = Date()
        let join = GuestKeys.issue(session: session, now: now, defaults)
        XCTAssertTrue(GuestKeys.valid(session: session, now: now, defaults).contains(join.key))
        XCTAssertFalse(GuestKeys.valid(session: UUID(), now: now, defaults).contains(join.key))
        XCTAssertFalse(GuestKeys.valid(session: session, now: now.addingTimeInterval(8 * 24 * 3600), defaults).contains(join.key))
    }

    func testTheNewMessagesRoundTripAndAnOldStatusStillReads() throws {
        let offer = GuestFilmOffer(id: UUID(), sessionId: session, start: start, duration: 1800, bytes: 2_500_000_000,
                                   angle: GameCameraAngle(mount: .handheld, by: "Mike", confirmed: true), offset: 0.4)
        XCTAssertEqual(offer.scorerStart, start.addingTimeInterval(-0.4))
        for message: GameCameraMessage in [.angle(offer.angle), .hello(coach: "Luther"), .filmOffer(offer), .received(offer.id)] {
            XCTAssertEqual(GameCameraMessage.decode(try XCTUnwrap(message.encoded())), message)
        }
        let old = #"{"v":1,"message":{"status":{"_0":{"sessionId":"\#(session.uuidString)","deviceName":"iPhone","recording":true,"elapsed":3,"saving":false,"gimbal":"off"}}}}"#
        guard case .status(let status)? = GameCameraMessage.decode(Data(old.utf8)) else { return XCTFail("an older status reads") }
        XCTAssertNil(status.angle)
        XCTAssertNil(status.guest)
    }
}
