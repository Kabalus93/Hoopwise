import XCTest
@testable import Hoopwise

/// Scoring a game from film (18 Dec 2026): stats, substitutions and the game
/// clock on video time; the game rebuilt in video order whatever order they
/// were logged in.
@MainActor
final class FilmScoringTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let blue = UUID(), white = UUID()
    private let a = UUID(), b = UUID(), bench = UUID(), c = UUID()

    /// Blue: A on the floor, B on the floor, the bench player waiting; White: C.
    private func game(periods: GamePeriods? = nil) -> SessionGame {
        var x = GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [a, b, bench])
        x.starters = 2
        var y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c])
        y.starters = 1
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, y], status: .ready)
        g.activeTeamIds = [blue, white]
        g.periods = periods
        return FilmScoring.begin(g, filmId: UUID(), start: start)
    }

    private func basket(_ player: UUID, _ team: UUID, _ n: Int = 2) -> GameStatAction {
        GameStatAction(playerId: player, teamId: team, kind: .points(n))
    }

    func testStatsLoggedOutOfOrderAreReplayedInVideoOrder() throws {
        var g = game()
        g = FilmScoring.logging(basket(a, blue), at: 40, basketValue: 2, to: g)
        g = FilmScoring.logging(basket(c, white, 3), at: 10, basketValue: 2, to: g)   // scrubbed back
        XCTAssertEqual(g.score(for: blue), 2)
        XCTAssertEqual(g.score(for: white), 3)
        let record = try XCTUnwrap(g.film)
        XCTAssertEqual(g.events?.map { FilmScoring.time(of: $0, in: record) }, [10, 40], "stored in video order")
        let at20 = FilmScoring.state(g, at: 20)
        XCTAssertEqual(at20.score(for: white), 3)
        XCTAssertEqual(at20.score(for: blue), 0, "the board shows the game at that moment")
        XCTAssertEqual(g.stats(for: a)?.points, 2)
    }

    func testTheClockRunsOnVideoTimeAndMinutesFollowTheSubs() throws {
        var g = game()
        g.film = FilmScoring.togglingClock(g.film!, at: 0)       // start at 0:00
        g.film = FilmScoring.togglingClock(g.film!, at: 60)      // stop at 1:00 (a timeout)
        g.film = FilmScoring.togglingClock(g.film!, at: 100)     // start again
        g.film = FilmScoring.togglingClock(g.film!, at: 130)     // stop
        g = FilmScoring.rebuilt(g)
        XCTAssertEqual(FilmScoring.gameClock(at: 80, in: g.film!), 60, "stopped through the timeout")
        XCTAssertTrue(FilmScoring.isRunning(at: 110, in: g.film!))
        XCTAssertFalse(FilmScoring.isRunning(at: 70, in: g.film!))

        // The bench player comes on for A at 0:30.
        let shown = FilmScoring.state(g, at: 30)
        var board = shown
        board.substitute(in: bench, out: a, team: blue, onCourt: 2)
        g = FilmScoring.applying(board: board, shown: shown, to: g, at: 30)
        XCTAssertEqual(g.film?.subs.count, 1)
        XCTAssertEqual(g.secondsOnCourt?[a], 30, "on until the sub")
        XCTAssertEqual(g.secondsOnCourt?[bench], 30 + 30, "the rest of the first run and the whole second")
        XCTAssertEqual(g.secondsOnCourt?[b], 90)
        XCTAssertEqual(g.clockSeconds, 90)
        XCTAssertTrue(g.subbedIds.contains(bench))
        XCTAssertEqual(FilmScoring.state(g, at: 10).floorPlayers[a], blue, "before the sub, A is on")
        XCTAssertNil(FilmScoring.state(g, at: 45).floorPlayers[a])
    }

    func testPlusMinusGoesToTheFloorOfThatMoment() {
        var g = game()
        let shown = FilmScoring.state(g, at: 30)
        var board = shown
        board.substitute(in: bench, out: a, team: blue, onCourt: 2)
        g = FilmScoring.applying(board: board, shown: shown, to: g, at: 30)
        g = FilmScoring.logging(basket(b, blue), at: 20, basketValue: 2, to: g)     // A still on
        g = FilmScoring.logging(basket(c, white), at: 40, basketValue: 2, to: g)    // the bench player on
        XCTAssertEqual(g.plusMinus?[a], 2)
        XCTAssertEqual(g.plusMinus?[bench], -2)
        XCTAssertEqual(g.plusMinus?[b], 0)
        XCTAssertEqual(g.plusMinus?[c], 0)
    }

    func testCorrectEarlierBasketKeepsLaterEventsAndUndoRestoresAssist() throws {
        var shot = basket(a, blue)
        shot.assistId = b
        var g = FilmScoring.logging(shot, at: 7.25, basketValue: 2, to: game())
        g = FilmScoring.logging(basket(c, white, 3), at: 12, basketValue: 3, to: g)
        let old = try XCTUnwrap(g.events?.first)
        let corrected = try XCTUnwrap(FilmScoring.correcting(old, player: b, team: blue, kind: .points(3),
                                                             partner: a, partnerTeam: blue, shotValue: nil, in: g))
        XCTAssertEqual(corrected.events?.first?.basketId, old.basketId)
        XCTAssertEqual(corrected.events?.first?.at, old.at)
        XCTAssertEqual(corrected.events?.last, g.events?.last)
        XCTAssertEqual(corrected.score(for: blue), 3)
        XCTAssertEqual(corrected.stats(for: a)?.assists, 1)
        XCTAssertEqual(corrected.stats(for: b)?.points, 3)
        XCTAssertEqual(FilmScoring.state(corrected, at: 8).score(for: white), 0)
        XCTAssertEqual(corrected.score(for: white), 3)
        let restored = FilmScoring.undoing(.correction(old), in: corrected)
        XCTAssertEqual(restored.events, g.events)
        XCTAssertEqual(restored.score(for: blue), 2)
        XCTAssertEqual(restored.stats(for: b)?.assists, 1)
    }

    func testCorrectingAStealClearsLinkedTurnover() throws {
        var steal = GameStatAction(playerId: c, teamId: white, kind: .steal)
        steal.counterpartId = a
        steal.counterpartTeamId = blue
        let g = FilmScoring.logging(steal, at: 12, basketValue: 2, to: game())
        let old = try XCTUnwrap(g.events?.first)
        let corrected = try XCTUnwrap(FilmScoring.correcting(old, player: c, team: white, kind: .block,
                                                             partner: nil, partnerTeam: nil, shotValue: nil, in: g))
        XCTAssertEqual(corrected.stats(for: a)?.turnovers ?? 0, 0)
        XCTAssertEqual(corrected.stats(for: c)?.steals, 0)
        XCTAssertEqual(corrected.stats(for: c)?.blocks, 1)
        XCTAssertEqual(FilmScoring.undoing(.correction(old), in: corrected).stats(for: a)?.turnovers, 1)
    }

    func testAStealDraggedToTheOpponentAndUndo() {
        var g = game()
        var steal = GameStatAction(playerId: c, teamId: white, kind: .steal)
        steal.counterpartId = a; steal.counterpartTeamId = blue
        g = FilmScoring.logging(steal, at: 15, basketValue: 2, to: g)
        XCTAssertEqual(g.stats(for: c)?.steals, 1)
        XCTAssertEqual(g.stats(for: a)?.turnovers, 1)
        g = FilmScoring.undoing(.stat(steal.basketId), in: g)
        XCTAssertNil(g.events)
        XCTAssertEqual(g.stats(for: a)?.turnovers ?? 0, 0)
    }

    func testAnOpponentPadsPointsAreKeptOnVideoTime() {
        var x = GameTeam(id: blue, name: "Us", colorHex: "#2F6FED", playerIds: [a, b])
        x.starters = 2
        let pad = GameTeam(id: white, name: "Them", colorHex: "#FFFFFF", playerIds: [])
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, pad], status: .ready)
        g.activeTeamIds = [blue, white]
        g = FilmScoring.begin(g, filmId: UUID(), start: start)
        let shown = FilmScoring.state(g, at: 50)
        var board = shown
        board.teamScores[white] = 3
        g = FilmScoring.applying(board: board, shown: shown, to: g, at: 50)
        XCTAssertEqual(g.score(for: white), 3)
        XCTAssertEqual(g.plusMinus?[a], -3)
        XCTAssertEqual(FilmScoring.state(g, at: 40).score(for: white), 0)
    }

    func testQuartersByTimeEndWhereTheClockReachesThem() throws {
        var g = game(periods: GamePeriods(mode: .time, count: 4, minutes: 1))
        g.film = FilmScoring.togglingClock(g.film!, at: 0)
        g.film = FilmScoring.togglingClock(g.film!, at: 100)
        g = FilmScoring.logging(basket(a, blue), at: 30, basketValue: 2, to: g)
        g = FilmScoring.logging(basket(c, white), at: 80, basketValue: 2, to: g)
        XCTAssertEqual(g.events?.map(\.period), [1, 2])
        XCTAssertEqual(g.quarterEnds?.first?.quarter, 1)
        XCTAssertEqual(g.quarterEnds?.first?.scores[blue], 2)
        XCTAssertEqual(FilmScoring.moment(whenClockReaches: 60, in: g.film!, openEnd: 100), 60)
        XCTAssertEqual(FilmScoring.clockLabel(g, at: 80, chinese: false), "Q2 · 0:40")
    }

    func testTheRecordRoundTripsInTheGamesJSONAndOldGamesDecode() throws {
        var g = game()
        g.film = FilmScoring.togglingClock(g.film!, at: 5)
        let data = try JSONEncoder().encode(g)
        let back = try JSONDecoder().decode(SessionGame.self, from: data)
        XCTAssertEqual(back.film, g.film)
        let plain = SessionGame(sessionId: UUID())
        let json = String(data: try JSONEncoder().encode(plain), encoding: .utf8)!
        XCTAssertFalse(json.contains("\"film\""), "written only on a game scored from film")
    }
}

extension FilmScoringTests {
    func testInterruptedRecordingAndLiveSync() throws {
        var g = game()
        let id = try XCTUnwrap(g.film?.filmId)
        var sequence = FilmSequence(id: id, parts: [
            .init(source: UUID(), date: start, duration: 30),
            .init(source: UUID(), date: start.addingTimeInterval(80), duration: 30)
        ])
        XCTAssertEqual(sequence.joins, [30])
        XCTAssertNil(sequence.position(of: start.addingTimeInterval(45)))
        XCTAssertEqual(sequence.position(of: start.addingTimeInterval(82)), 32)
        sequence.correction = try XCTUnwrap(sequence.correction(for: start.addingTimeInterval(88), at: 32))
        XCTAssertEqual(sequence.position(of: start.addingTimeInterval(88)), 32)
        g.film?.continuousTimeline = true
        g = FilmScoring.logging(basket(a, blue), at: 28, basketValue: 2, to: g)
        g = FilmScoring.logging(basket(a, blue), at: 32, basketValue: 2, to: g)
        var info = GameFilmInfo(sessionId: UUID(), start: start)
        XCTAssertTrue(GameHighlights.events(info, games: [g]).isEmpty)
        info.sequence = sequence
        let cuts = GameHighlights.plan(filmId: id, info: info, duration: 60, games: [g])
        XCTAssertEqual(cuts.count, 2)
        XCTAssertEqual(cuts.first?.end, 30)
        XCTAssertEqual(cuts.last?.start, 30)
        let film = StudyFilm(id: id, media: VaultPhoto(localId: "joined", cloudId: nil, addedAt: start),
                             title: "Game", kind: .game, duration: 60, game: info)
        for scoring in [false, true] {
            let marks = FilmActionMark.build(film: film, games: [g], duration: 60, scoring: scoring)
            XCTAssertEqual(marks.map(\.time), [28, 32])
            XCTAssertEqual(marks.first?.span.upperBound, 30)
            XCTAssertEqual(marks.last?.span.lowerBound, 30)
            XCTAssertEqual(Set(marks.map(\.group)).count, 2)
        }
        XCTAssertEqual(try JSONDecoder().decode(GameFilmInfo.self, from: JSONEncoder().encode(info)).sequence, sequence)
    }
}

extension FilmScoringTests {
    func testExtendAnExistingScoreToFourRecordings() throws {
        var g = FilmScoring.logging(basket(c, white), at: 12, basketValue: 2, to: game())
        var old = try XCTUnwrap(g.film)
        old.clock = [.init(from: 4, to: 24)]
        old.subs = [.init(time: 18, team: blue, playerIn: bench, playerOut: b)]
        let parts: [FilmSequence.Part] = [
            .init(source: UUID(), date: start.addingTimeInterval(-99), duration: 95),
            .init(source: old.filmId, date: start, duration: 608),
            .init(source: UUID(), date: start.addingTimeInterval(612), duration: 276),
            .init(source: UUID(), date: start.addingTimeInterval(1033), duration: 345)
        ]
        let all = FilmSequence(id: UUID(), parts: parts)
        let updated = try XCTUnwrap(old.extended(from: nil, to: all))
        XCTAssertEqual(all.duration, 1324)
        XCTAssertEqual(all.joins, [95, 703, 979])
        XCTAssertEqual(updated.clock, [.init(from: 99, to: 119)])
        XCTAssertEqual(updated.subs.first?.time, 113)
        g.film = updated
        XCTAssertEqual(FilmScoring.state(g, at: 106).score(for: white), 0)
        XCTAssertEqual(FilmScoring.state(g, at: 108).score(for: white), 2)
        XCTAssertEqual(FilmScoring.rebuilt(g).score(for: white), 2)
        XCTAssertEqual(FilmScoring.rebuilt(g).events?.count, 1)
        let middle = FilmSequence(id: UUID(), parts: Array(parts[1...2]))
        let partial = try XCTUnwrap(old.extended(from: nil, to: middle))
        XCTAssertEqual(partial.extended(from: middle, to: all), updated)
        XCTAssertNil(updated.extended(from: all, to: middle))
        XCTAssertNil(old.extended(from: nil, to: .init(id: UUID(), parts: parts + parts)))
    }
}

extension FilmScoringTests {
    func testPausedFractionalFrameIncludesTheActionAndUndoImmediately() {
        let t = 40.1
        let stored = FilmScoring.logging(basket(a, blue), at: t, basketValue: 2, to: game())
        let paused = FilmScoring.state(stored, at: t)
        XCTAssertEqual(paused.score(for: blue), 2)
        XCTAssertEqual(paused.stats(for: a)?.points, 2)
        XCTAssertEqual(FilmScoring.state(stored, at: t - 1.0 / 600).score(for: blue), 0)
        guard let action = paused.events?.first else { return XCTFail("Missing paused event") }
        let undone = FilmScoring.undoing(.stat(action.basketId), in: stored)
        XCTAssertEqual(FilmScoring.state(undone, at: t).score(for: blue), 0)
    }
}
