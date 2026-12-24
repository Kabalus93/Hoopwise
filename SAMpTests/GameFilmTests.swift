import XCTest
@testable import Hoopwise

/// The game camera's film and highlights (17 Dec 2026): stats logged on the
/// scorer's clock placed in a film whose first frame is known on that clock,
/// cut into highlights. Pure: no store, no video.
@MainActor
final class GameFilmTests: XCTestCase {
    private let blue = UUID(), white = UUID()
    private let a = UUID(), b = UUID(), c = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let filmId = UUID()

    private func game(_ actions: [(GameStatAction.Kind, UUID, UUID, Double, UUID?)]) -> SessionGame {
        let x = GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [a, b])
        let y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c])
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, y], status: .inProgress)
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

    private func film(duration: Double = 600, lead: Double = 12, tail: Double = 3, cuts: [FilmCut] = []) -> StudyFilm {
        let info = GameFilmInfo(sessionId: UUID(), start: start, settings: GameFilmSettings(lead: lead, tail: tail))
        return StudyFilm(id: filmId, media: VaultPhoto(localId: "x", cloudId: nil, addedAt: start), title: "Game film",
                         kind: .game, duration: duration, cuts: cuts, game: info)
    }

    func testTracksKeepExactRolesAndUseOneReplayRangeForAnAssistedBasket() throws {
        var g = game([(.steal, a, blue, 10, nil), (.points(2), b, blue, 14, a)])
        g.events?[0].counterpartId = c
        var f = film()
        f.cuts = try XCTUnwrap(GameHighlights.reconcile(f, games: [g]))
        f.cuts[0].start = 8
        let marks = FilmActionMark.build(film: f, games: [g], duration: f.duration, scoring: false)
        XCTAssertEqual(marks.count, 4)
        XCTAssertEqual(marks.first { $0.lane == .turnovers }?.players, [c])
        XCTAssertEqual(marks.first { $0.lane == .steals }?.time, 10)
        XCTAssertEqual(marks.first { $0.lane == .assists }?.players, [a])
        XCTAssertEqual(marks.first { $0.lane == .scoring }?.players, [b])
        XCTAssertEqual(marks.first { $0.lane == .scoring }?.time, 14)
        XCTAssertEqual(Set(marks.map(\.group)).count, 1)
        XCTAssertTrue(marks.allSatisfy { $0.span == 8...17 && $0.cutID == f.cuts[0].id })
    }

    func testTracksOmitRecordingGapsAndClampToJoins() {
        let g = game([(.rebound, a, blue, 29, nil), (.miss, b, blue, 50, nil), (.foul, c, white, 91, nil)])
        var f = film(duration: 60)
        f.game?.sequence = FilmSequence(id: f.id, parts: [
            .init(source: UUID(), date: start, duration: 30),
            .init(source: UUID(), date: start.addingTimeInterval(90), duration: 30)
        ], liveGame: g.id)
        let marks = FilmActionMark.build(film: f, games: [g], duration: 60, scoring: false)
        XCTAssertEqual(marks.map(\.time), [29, 31])
        XCTAssertEqual(marks.map(\.span), [17...30, 30...34])
        XCTAssertTrue(marks.allSatisfy { $0.cutID == nil })
    }

    func testTrackClustersPreserveSimultaneousStatsAndSeparateOnZoom() {
        let g = game([(.rebound, a, blue, 10, nil), (.rebound, b, blue, 10, nil), (.rebound, c, white, 11, nil)])
        let marks = FilmActionMark.build(film: film(), games: [g], duration: 600, scoring: false)
        let overview = FilmActionMark.clusters(marks, window: 0...600, width: 900, spacing: 28)
        XCTAssertEqual(overview.map(\.count), [3])
        let detail = FilmActionMark.clusters(marks, window: 8...16, width: 900, spacing: 28)
        XCTAssertEqual(detail.map(\.count), [2, 1])
        XCTAssertEqual(detail.flatMap { $0 }.map(\.id), marks.map(\.id))
    }

    func testStatAvatarsAtBothEdgesStayInsideTheTrackWithoutOverlapping() {
        let g = game([(.rebound, a, blue, 0, nil), (.rebound, b, blue, 3, nil),
                      (.rebound, b, blue, 27, nil), (.rebound, c, white, 30, nil)])
        let marks = FilmActionMark.build(film: film(duration: 30), games: [g], duration: 30, scoring: false)
        let groups = FilmActionMark.clusters(marks, window: 0...30, width: 300, spacing: 28)
        XCTAssertEqual(groups.map(\.count), [2, 2])
        XCTAssertEqual(marks.first?.center(in: 0...30, width: 300, spacing: 28), 14)
        XCTAssertEqual(marks.last?.center(in: 0...30, width: 300, spacing: 28), 286)
    }

    // MARK: Storage

    func testAnOldFilmReadsUnchangedAndANewOneRoundTrips() throws {
        let old = StudyFilm(media: VaultPhoto(localId: "x", cloudId: nil, addedAt: start), title: "Old",
                            cuts: [FilmCut(name: "Cut", start: 1, end: 4)])
        let caption = try XCTUnwrap(FilmStudy.caption(old))
        let json = String(data: Data(base64Encoded: String(caption.dropFirst(FilmStudy.prefix.count)))!, encoding: .utf8)!
        XCTAssertFalse(json.contains("\"game\":"), "a film with no game section writes none")
        XCTAssertFalse(json.contains("\"auto\":"))
        XCTAssertEqual(FilmStudy.decode(caption: caption), old)

        var new = film()
        new.cuts = [FilmCut(start: 2, end: 9, event: "k", players: [a], auto: true)]
        new.game?.hidden = ["gone"]
        XCTAssertEqual(FilmStudy.decode(caption: FilmStudy.caption(new)), new)
    }

    func testAutoCutIdsAreTheSameEverywhere() {
        XCTAssertEqual(GameFilmKeys.cutId(film: filmId, event: "e1"), GameFilmKeys.cutId(film: filmId, event: "e1"))
        XCTAssertNotEqual(GameFilmKeys.cutId(film: filmId, event: "e1"), GameFilmKeys.cutId(film: filmId, event: "e2"))
        XCTAssertNotEqual(GameFilmKeys.cutId(film: filmId, event: "e1"), GameFilmKeys.cutId(film: UUID(), event: "e1"))
    }

    // MARK: Highlights

    func testABasketIsCutFromBeforeTheTapAndCreditsScorerAndPasser() throws {
        let g = game([(.points(2), a, blue, 100, b), (.rebound, c, white, 130, nil)])
        let cuts = try XCTUnwrap(GameHighlights.reconcile(film(), games: [g]))
        XCTAssertEqual(cuts.count, 1, "a rebound is a marker, not a highlight")
        XCTAssertEqual(cuts[0].start, 88, accuracy: 0.001)
        XCTAssertEqual(cuts[0].end, 103, accuracy: 0.001)
        XCTAssertEqual(Set(cuts[0].players ?? []), [a, b])
        XCTAssertTrue(cuts[0].isAuto)
    }

    func testAStealThenABasketIsOneClipButOtherTeamsAreNot() throws {
        let g = game([(.steal, a, blue, 200, nil), (.points(2), b, blue, 207, nil), (.points(2), c, white, 212, nil)])
        let cuts = try XCTUnwrap(GameHighlights.reconcile(film(), games: [g]))
        XCTAssertEqual(cuts.count, 2)
        XCTAssertEqual(cuts[0].start, 188, accuracy: 0.001)
        XCTAssertEqual(cuts[0].end, 210, accuracy: 0.001)
        XCTAssertEqual(Set(cuts[0].players ?? []), [a, b])
        XCTAssertEqual(cuts[1].players, [c])
    }

    func testClipsStayInsideTheFilmAndALongRunIsCapped() throws {
        let early = game([(.points(2), a, blue, 3, nil)])
        let cut = try XCTUnwrap(GameHighlights.reconcile(film(), games: [early])?.first)
        XCTAssertEqual(cut.start, 0, accuracy: 0.001)

        let run = game([(.steal, a, blue, 100, nil), (.block, a, blue, 110, nil), (.points(2), b, blue, 120, nil)])
        let long = try XCTUnwrap(GameHighlights.reconcile(film(), games: [run])?.first)
        XCTAssertEqual(long.end - long.start, GameFilmKeys.longest, accuracy: 0.001)

        let outside = game([(.points(2), a, blue, 900, nil), (.points(2), a, blue, -40, nil)])
        XCTAssertNil(GameHighlights.reconcile(film(), games: [outside]), "nothing on the film, nothing changes")
    }

    func testWorkingItOutAgainChangesNothingAndFollowsAnEdit() throws {
        var g = game([(.points(2), a, blue, 100, nil)])
        var f = film()
        f.cuts = try XCTUnwrap(GameHighlights.reconcile(f, games: [g]))
        XCTAssertNil(GameHighlights.reconcile(f, games: [g]), "deterministic: a second pass writes nothing")

        // The coach moves the stat 10 s earlier: the untouched clip follows.
        let key = try XCTUnwrap(g.events?.first?.basketId.uuidString)
        g.moveEarlier(event: key, seconds: 10)
        XCTAssertEqual(g.events?.first?.movedEarlier, 10)
        let moved = try XCTUnwrap(GameHighlights.reconcile(f, games: [g]))
        XCTAssertEqual(moved[0].start, 78, accuracy: 0.001)
        XCTAssertEqual(moved[0].id, f.cuts[0].id)

        // A clip the coach moved by hand stays as he left it.
        f.cuts[0].start = 50
        f.cuts[0].end = 65
        f.cuts[0].edited = true
        XCTAssertNil(GameHighlights.reconcile(f, games: [g]))

        // The stat taken back takes an untouched clip out; the coach's own cut stays.
        var untouched = film()
        untouched.cuts = try XCTUnwrap(GameHighlights.reconcile(untouched, games: [g])) + [FilmCut(name: "Mine", start: 5, end: 9)]
        let gone = try XCTUnwrap(GameHighlights.reconcile(untouched, games: [game([])]))
        XCTAssertEqual(gone.map(\.name), ["Mine"])
    }

    func testAHiddenHighlightIsNeverCutAgain() throws {
        let g = game([(.points(2), a, blue, 100, nil)])
        var f = film()
        f.game?.hidden = [try XCTUnwrap(g.events?.first?.basketId.uuidString)]
        XCTAssertNil(GameHighlights.reconcile(f, games: [g]))
    }

    func testTheReelTakesTheBestPlaysInTheirOrder() throws {
        let g = game([(.points(2), a, blue, 60, nil), (.points(3), b, blue, 120, a), (.block, c, white, 200, nil),
                      (.points(2), a, blue, 300, nil)])
        var f = film()
        f.cuts = try XCTUnwrap(GameHighlights.reconcile(f, games: [g]))
        let reel = GameHighlights.reelCuts(f, games: [g], limit: 2)
        XCTAssertEqual(reel.count, 2)
        XCTAssertEqual(reel.map(\.start), reel.map(\.start).sorted(), "in the order they happened")
        XCTAssertTrue(reel.contains { ($0.players ?? []).contains(b) }, "the assisted three is the best play")
        XCTAssertEqual(GameHighlights.cuts(of: a, in: f).count, 3, "scorer twice and passer once")
    }

    func testCheckTheseFindsLateTapsAndStatsOffTheFilm() throws {
        var g = game([(.points(2), a, blue, 100, nil), (.rebound, b, blue, 102, nil), (.steal, c, white, 104, nil),
                      (.points(2), a, blue, 300, nil), (.points(2), a, blue, 700, nil)])
        let moved = try XCTUnwrap(g.events?[3].basketId.uuidString)
        g.moveEarlier(event: moved, seconds: 20)
        let info = try XCTUnwrap(film().game)
        let checks = GameHighlights.checks(GameHighlights.events(info, games: [g]), duration: 600)
        XCTAssertEqual(checks[moved], .movedEarlier(20))
        XCTAssertEqual(checks.values.filter { $0 == .outsideFilm }.count, 1)
        XCTAssertNil(checks[try XCTUnwrap(g.events?[0].basketId.uuidString)], "the first of a burst is on time")
        XCTAssertNil(checks[try XCTUnwrap(g.events?[1].basketId.uuidString)])
        XCTAssertEqual(checks[try XCTUnwrap(g.events?[2].basketId.uuidString)], .catchingUp,
                       "the third stat inside 6 s was caught up on")
    }

    func testWordsForAHighlight() {
        let names: (UUID) -> String = { [self] id in id == a ? "Chén" : id == b ? "Wú" : "Lǐ" }
        var basket = GameStatAction(playerId: a, teamId: blue, kind: .points(2))
        basket.assistId = b
        XCTAssertEqual(GameHighlights.describe(basket, chinese: false, name: names), "Chén 2 pts · ast Wú")
        XCTAssertEqual(GameHighlights.describe(basket, chinese: true, name: names), "Chén 得2分（Wú助攻）")
        XCTAssertEqual(GameHighlights.describe(GameStatAction(playerId: c, teamId: white, kind: .steal), chinese: false, name: names),
                       "Steal Lǐ")
    }

    // MARK: The camera's conversation

    func testTheClockOffsetComesFromTheFastestPing() throws {
        let t0 = Date(timeIntervalSince1970: 1000)
        // Camera 2 s ahead; a slow ping (0.5 s) and a fast one (0.02 s, symmetric).
        let slow = ClockSync.Sample(sent: t0, received: t0.addingTimeInterval(2.4), back: t0.addingTimeInterval(0.5))
        let fast = ClockSync.Sample(sent: t0, received: t0.addingTimeInterval(2.01), back: t0.addingTimeInterval(0.02))
        let best = try XCTUnwrap(ClockSync.offset([slow, fast]))
        XCTAssertEqual(best.offset, 2.0, accuracy: 0.0001)
        XCTAssertEqual(best.roundTrip, 0.02, accuracy: 0.0001)
        XCTAssertEqual(ClockSync.scorerTime(t0.addingTimeInterval(2), offset: 2), t0)
        XCTAssertNil(ClockSync.offset([]))
    }

    func testMessagesRoundTripAndANewerVersionIsDropped() throws {
        var settings = GameCameraSettings()
        settings.scope = .session
        settings.highlights = .copies
        let messages: [GameCameraMessage] = [
            .ping(id: UUID(), sent: Date(timeIntervalSince1970: 5)),
            .start(settings: settings, offset: 1.25),
            .stop(games: Data("[]".utf8), offset: -0.5),
            .aim("left"), .aim(nil), .tracking(true),
            .status(GameCameraStatus(sessionId: UUID(), deviceName: "iPhone", recording: true, elapsed: 61))
        ]
        for message in messages {
            XCTAssertEqual(GameCameraMessage.decode(try XCTUnwrap(message.encoded())), message)
        }
        let future = Data(#"{"v":99,"message":{"tracking":{"_0":true}}}"#.utf8)
        XCTAssertNil(GameCameraMessage.decode(future))
    }

    func testSettingsDefaultToGamesOnlyAndLinkedClips() {
        let defaults = UserDefaults(suiteName: "gameCamera.test.\(UUID().uuidString)")!
        let fresh = GameCameraSettings.load(defaults)
        XCTAssertEqual(fresh.scope, .games)
        XCTAssertEqual(fresh.highlights, .linked)
        XCTAssertEqual(fresh.lead, 12)
        var changed = fresh
        changed.highlights = .copies
        changed.save(defaults)
        XCTAssertEqual(GameCameraSettings.load(defaults).highlights, .copies)
    }
}
