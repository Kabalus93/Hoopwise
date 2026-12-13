import XCTest
import SwiftUI
@testable import Hoopwise

/// The court board (Views/Coaching/LiveCourt.swift, 6 Dec 2026) and fouls:
/// what a tap, a hold and a drag mean; fouls stored, counted and shown.
final class CourtBoardTests: XCTestCase {

    private let blue = UUID(), white = UUID()
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    private func game() -> SessionGame {
        var x = GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [a, b])
        x.starters = 2
        var y = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [c, d])
        y.starters = 2
        var g = SessionGame(sessionId: UUID(), gameType: .twoTeam, teams: [x, y], status: .inProgress)
        g.activeTeamIds = [blue, white]
        return g
    }

    // MARK: Gestures

    func testATapIsAMissAndTheNextTapInTheWindowIsTheRebound() {
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: false, held: false, team: blue, target: nil, reboundOpen: false), .miss)
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: false, held: false, team: white, target: nil, reboundOpen: true), .rebound,
                       "either team gets the rebound")
    }

    func testAHoldIsABasketEvenInTheReboundWindow() {
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: false, held: true, team: blue, target: nil, reboundOpen: false), .bucket(assist: nil))
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: false, held: true, team: blue, target: nil, reboundOpen: true), .bucket(assist: nil),
                       "a put-back")
    }

    func testADragOntoATeammateIsAnAssistAndOntoAnOpponentASteal() {
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: blue, target: (b, blue), reboundOpen: false),
                       .bucket(assist: b))
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: blue, target: (c, white), reboundOpen: true),
                       .steal(by: c, team: white))
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: blue, target: nil, reboundOpen: false), .nothing,
                       "let go away from every card: nothing")
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: true, team: blue, target: nil, reboundOpen: false), .bucket(assist: nil),
                       "a completed hold stays a basket")
    }

    func testADragOntoTheOpponentsScorePadIsALostBall() {
        // 13 Dec 2026 (Luther): a Game Day opponent has no players, only its
        // score pad — dragging onto it is our player's turnover.
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: blue, target: nil,
                                            reboundOpen: true, pad: white), .lost(to: white))
        XCTAssertEqual(CourtGesture.outcome(scheme: .classic, moved: true, held: true, team: blue, target: nil,
                                            reboundOpen: false, pad: white), .lost(to: white), "Classic too, held or not")
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: blue, target: (b, blue),
                                            reboundOpen: false, pad: white), .bucket(assist: b), "a card wins over the pad")
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: false, held: false, team: blue, target: nil,
                                            reboundOpen: false, pad: white), .miss, "a tap is never a drop")

        let board = CourtBoard()
        board.pads = [white: CGRect(x: 400, y: 0, width: 300, height: 400)]
        XCTAssertEqual(board.pad(at: CGPoint(x: 500, y: 200)), white)
        XCTAssertNil(board.pad(at: CGPoint(x: 500, y: 200), excluding: white), "never a team's own pad")
        XCTAssertNil(board.pad(at: CGPoint(x: 100, y: 200)))

        var g = game()
        let action = GameStatAction(playerId: a, teamId: blue, kind: .turnover, counterpartTeamId: white)
        action.apply(to: &g)
        XCTAssertEqual(g.stats(for: a)?.turnovers, 1)
        XCTAssertTrue(g.stealLog?.isEmpty ?? true, "no player took it, so no steal is logged")
        action.undo(on: &g)
        XCTAssertEqual(g.stats(for: a)?.turnovers ?? 0, 0)
    }

    func testAMissIsTheValueSelectedAndShotsAreSplitByKind() throws {
        // 13 Dec 2026 (Luther): +1 selected = a missed free throw, +2 a missed
        // two, +3 a missed three; the breakdown is made of taken by kind.
        var g = game()
        g.tracksShots = true
        g.basketValue = 2
        let actions = [
            GameStatAction(playerId: a, teamId: blue, kind: .points(2)),
            GameStatAction(playerId: a, teamId: blue, kind: .points(3)),
            GameStatAction(playerId: a, teamId: blue, kind: .points(1)),
            GameStatAction(playerId: a, teamId: blue, kind: .miss, shotValue: 1),
            GameStatAction(playerId: a, teamId: blue, kind: .miss, shotValue: 3),
            GameStatAction(playerId: a, teamId: blue, kind: .miss, shotValue: 3),
            GameStatAction(playerId: a, teamId: blue, kind: .miss, shotValue: 2),
        ]
        for action in actions { action.apply(to: &g) }
        XCTAssertEqual(g.stats(for: a)?.misses, 4)
        XCTAssertEqual(g.threes(for: a), ShotTally(made: 1, attempts: 3))
        XCTAssertEqual(g.freeThrows(for: a), ShotTally(made: 1, attempts: 2))
        let fg = try XCTUnwrap(g.shooting(for: a))
        XCTAssertEqual(fg.made, 2, "field goals leave free throws out")
        XCTAssertEqual(fg.attempts, 5)
        XCTAssertTrue(g.anyoneShot(3))

        // Stored and read back; Undo takes the miss from its own kind.
        let back = try JSONDecoder().decode(SessionGame.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back.threes(for: a), ShotTally(made: 1, attempts: 3))
        actions[4].undo(on: &g)
        XCTAssertEqual(g.threes(for: a), ShotTally(made: 1, attempts: 2))

        // A miss logged before this (no value) counts at the standard value.
        var old = game()
        old.tracksShots = true
        old.basketValue = 2
        GameStatAction(playerId: b, teamId: blue, kind: .miss).apply(to: &old)
        XCTAssertEqual(old.shooting(for: b)?.attempts, 1)
        XCTAssertEqual(old.freeThrows(for: b), ShotTally(), "no free throws")

        // In a game played for ones, +1 is an ordinary shot.
        var ones = game()
        ones.tracksShots = true
        ones.basketValue = 1
        GameStatAction(playerId: c, teamId: white, kind: .miss, shotValue: 1).apply(to: &ones)
        XCTAssertNil(ones.freeThrows(for: c))
        XCTAssertEqual(ones.shooting(for: c)?.attempts, 1)
    }

    func testQuartersByTimeAndByPoints() throws {
        // 13 Dec 2026 (Luther): 30 a quarter — 30, 60, 90, 120, first to 120.
        let points = GamePeriods(mode: .points, points: 30)
        XCTAssertEqual(points.target, 120)
        XCTAssertEqual(points.quarter(clock: 999, topScore: 0), 1)
        XCTAssertEqual(points.quarter(clock: 0, topScore: 29), 1)
        XCTAssertEqual(points.quarter(clock: 0, topScore: 30), 2, "reaching 30 ends the first quarter")
        XCTAssertEqual(points.milestone(topScore: 45), 60)
        XCTAssertEqual(points.quarter(clock: 0, topScore: 119), 4)
        XCTAssertEqual(points.quarter(clock: 0, topScore: 130), 4, "never past the last quarter")
        XCTAssertFalse(points.finished(topScore: 119))
        XCTAssertTrue(points.finished(topScore: 120))
        XCTAssertEqual(points.milestone(topScore: 125), 120)

        let time = GamePeriods(mode: .time, minutes: 10)
        XCTAssertEqual(time.quarter(clock: 0, topScore: 50), 1)
        XCTAssertEqual(time.quarter(clock: 599, topScore: 0), 1)
        XCTAssertEqual(time.quarter(clock: 600, topScore: 0), 2, "the second quarter is ready at the buzzer")
        XCTAssertEqual(time.quarter(clock: 2400, topScore: 0), 4)
        XCTAssertFalse(time.finished(topScore: 500), "a timed game is never won by points")

        // Stored in the game and read back; a game without it is one game.
        var g = game()
        XCTAssertNil(g.periods)
        g.periods = points
        let back = try JSONDecoder().decode(SessionGame.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back.periods, points)
        let plain = try JSONEncoder().encode(game())
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("periods"), "written only when set")
        // A value this build does not know reads as unset, never a lost game.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(g)) as? [String: Any])
        json["periods"] = "nonsense"
        let odd = try JSONDecoder().decode(SessionGame.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(odd.periods)
    }

    func testClassicKeepsTapForABasket() {
        XCTAssertEqual(CourtGesture.outcome(scheme: .classic, moved: false, held: false, team: blue, target: nil, reboundOpen: false), .bucket(assist: nil))
        XCTAssertEqual(CourtGesture.outcome(scheme: .classic, moved: false, held: false, team: blue, target: nil, reboundOpen: true), .rebound)
        XCTAssertEqual(CourtGesture.outcome(scheme: .classic, moved: true, held: false, team: blue, target: nil, reboundOpen: false), .bucket(assist: nil),
                       "Classic's drag let go anywhere stays the basket it always was")
        XCTAssertEqual(CourtChip.island(for: .classic).first, .miss)
        XCTAssertFalse(CourtChip.island(for: .tapMiss).contains(.miss))
        XCTAssertEqual(CourtChip.island(for: .tapMiss), [.rebound, .block, .steal, .turnover, .foul])
    }

    func testTheStealOfADragIsTheStealersAndTheDraggedPlayersTurnover() {
        var g = game()
        // `a` was dragged onto `c`: a lost the ball to c.
        let action = GameStatAction(playerId: c, teamId: white, kind: .steal, counterpartId: a, counterpartTeamId: blue)
        action.apply(to: &g)
        XCTAssertEqual(g.stats(for: c)?.steals, 1)
        XCTAssertEqual(g.stats(for: a)?.turnovers, 1)
        action.undo(on: &g)
        XCTAssertEqual(g.stats(for: c)?.steals, 0)
        XCTAssertEqual(g.stats(for: a)?.turnovers, 0)
    }

    func testTheBoardFindsTheCardUnderTheFinger() {
        let board = CourtBoard()
        board.rows = [blue: [a: CGRect(x: 0, y: 0, width: 300, height: 100)],
                      white: [c: CGRect(x: 400, y: 0, width: 300, height: 100)]]
        XCTAssertEqual(board.card(at: CGPoint(x: 450, y: 50))?.player, c)
        XCTAssertEqual(board.card(at: CGPoint(x: 450, y: 50))?.team, white)
        XCTAssertNil(board.card(at: CGPoint(x: 350, y: 50)))
        XCTAssertNil(board.card(at: CGPoint(x: 100, y: 50), excluding: a), "never the card the drag started on")
        board.openRebound()
        let first = board.rebound
        board.openRebound()
        XCTAssertNotEqual(board.rebound, first, "each miss opens its own window")
        board.closeRebound()
        XCTAssertNil(board.rebound)
    }

    func testTheHintShowsForTheFirstThreeGamesOnly() {
        let defaults = UserDefaults(suiteName: "CourtBoardTests.\(UUID())")!
        let games = (0..<4).map { _ in UUID() }
        XCTAssertTrue(GameScoringSettings.showsHint(gameId: games[0], defaults: defaults))
        XCTAssertTrue(GameScoringSettings.showsHint(gameId: games[1], defaults: defaults))
        XCTAssertTrue(GameScoringSettings.showsHint(gameId: games[2], defaults: defaults))
        XCTAssertFalse(GameScoringSettings.showsHint(gameId: games[3], defaults: defaults))
        XCTAssertTrue(GameScoringSettings.showsHint(gameId: games[1], defaults: defaults), "a game seen before keeps its hint")
    }

    func testTheHoldIsHeldBetweenItsBounds() {
        XCTAssertEqual(GameScoringSettings.clampHold(0.05), 0.2)
        XCTAssertEqual(GameScoringSettings.clampHold(0.9), 0.6)
        XCTAssertEqual(GameScoringSettings.clampHold(0.35), 0.35)
    }

    // MARK: Fouls

    func testAFoulIsStoredInTheKeyEveryBuildReads() throws {
        var g = game()
        let foul = GameStatAction(playerId: a, teamId: blue, kind: .foul)
        foul.apply(to: &g)
        foul.apply(to: &g)
        XCTAssertEqual(g.stats(for: a)?.fouls, 2)
        XCTAssertTrue(g.countsFouls)
        XCTAssertEqual(g.teamFouls(blue), 2)
        XCTAssertEqual(g.teamFouls(white), 0)
        XCTAssertEqual(g.stats(for: a)?.hasStats, true, "a foul is a stat line: they played")
        XCTAssertEqual(g.score(for: blue), 0)

        let data = try JSONEncoder().encode(g)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let line = try XCTUnwrap((json["playerStats"] as? [[String: Any]])?.first)
        XCTAssertEqual(line["fouls"] as? Int, 2, "the same key older builds require")
        let back = try JSONDecoder().decode(SessionGame.self, from: data)
        XCTAssertEqual(back.stats(for: a)?.fouls, 2)

        foul.undo(on: &g)
        XCTAssertEqual(g.stats(for: a)?.fouls, 1)
    }

    func testAGameWithoutFoulsNeverCountsThem() throws {
        var g = game()
        GameStatAction(playerId: a, teamId: blue, kind: .rebound).apply(to: &g)
        XCTAssertFalse(g.countsFouls)
        // A line written by a build from 26 Nov – 5 Dec 2026 (fouls: 0).
        let old = #"{"id":"\#(UUID())","playerId":"\#(a)","gameId":"\#(g.id)","teamId":"\#(blue)","points":2,"rebounds":0,"assists":0,"steals":0,"blocks":0,"fouls":0}"#
        let decoded = try JSONDecoder().decode(SessionPlayerStats.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.fouls, 0)
    }

    func testTheCardMarksFoulTroubleAndFoulingOut() {
        var line = SessionPlayerStats(playerId: a, gameId: UUID(), teamId: blue)
        line.fouls = 3
        XCTAssertNil(CourtFigures.items(stats: line, shooting: nil, chinese: false).first { $0.label == "PF" }?.warn)
        line.fouls = 4
        XCTAssertEqual(CourtFigures.items(stats: line, shooting: nil, chinese: false).first { $0.label == "PF" }?.warn, .trouble)
        line.fouls = 5
        XCTAssertEqual(CourtFigures.items(stats: line, shooting: nil, chinese: false).first { $0.label == "PF" }?.warn, .out)
        line.fouls = 0
        line.rebounds = 2
        let items = CourtFigures.items(stats: line, shooting: (made: 3, attempts: 7), chinese: false)
        XCTAssertEqual(items.map(\.label), ["FG", "REB"], "only what is above zero, FG first")
        XCTAssertEqual(items.first?.value, "3/7")
    }

    func testTheLeaderboardCountsFoulsOnlyWhereTheyWereRecorded() {
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        func session(_ g: SessionGame) -> SessionEvent {
            var s = SessionEvent(programId: UUID(), title: "U10", date: start, startTime: start,
                                 endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
            var game = g
            game.status = .completed
            s.games = [game]
            return s
        }
        var counted = game()
        GameStatAction(playerId: a, teamId: blue, kind: .foul).apply(to: &counted)
        GameStatAction(playerId: a, teamId: blue, kind: .foul).apply(to: &counted)
        var older = game()
        GameStatAction(playerId: a, teamId: blue, kind: .rebound).apply(to: &older)
        let rows = GameLeaderboard.rows(sessions: [session(counted), session(older)])
        let row = rows.first { $0.playerId == a }
        XCTAssertEqual(row?.games, 2)
        XCTAssertEqual(row?.value(.fouls, perGame: true) ?? 0, 2, accuracy: 0.001, "per game over the games that counted fouls")
        XCTAssertNil(GameLeaderboard.best(rows, .fouls, perGame: false), "the most fouls is no lead")
        XCTAssertNil(GameLeaderboard.rows(sessions: [session(older)]).first { $0.playerId == a }?.value(.fouls, perGame: true))
    }

    /// The live game's writes are batched: the screen's copy changes at once,
    /// the store gets the latest copy once, and flush writes at once.
    @MainActor
    func testLiveGameWritesKeepTheLatestCopyAndFlushAtOnce() async throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let session = dm.createSession(.init(group: .unassigned, start: Date(), durationMinutes: 60)).session
        var g = game()
        g = SessionGame(id: g.id, sessionId: session.id, teams: g.teams)
        dm.appendSessionGame(toSessionId: session.id, game: g)
        let writes = LiveGameWrites()
        var first = g; first.teamScores[blue] = 2
        var latest = g; latest.teamScores[blue] = 4
        writes.schedule(first, sessionId: session.id, dataManager: dm)
        writes.schedule(latest, sessionId: session.id, dataManager: dm)
        func stored() -> Int? { dm.sessionEvents.first { $0.id == session.id }?.games.first { $0.id == g.id }?.teamScores[blue] }
        XCTAssertNotEqual(stored(), 4, "not written on the tap itself")
        writes.flush()
        XCTAssertEqual(stored(), 4, "flush writes the latest copy")
        // Left alone, it writes by itself shortly after the last change.
        var later = latest; later.teamScores[blue] = 6
        writes.schedule(later, sessionId: session.id, dataManager: dm)
        try await Task.sleep(nanoseconds: 900_000_000)
        XCTAssertEqual(stored(), 6)
    }

    /// Four teams: a team that went to wait left its cards' frames where a
    /// teammate's card now stands. A drop there is the teammate — never the
    /// waiting player (Luther's recording: "Steal <a waiting player>").
    @MainActor
    func testOnlyTeamsOnTheCourtCanBeDroppedOn() {
        let board = CourtBoard()
        let waiting = UUID(), waitingPlayer = UUID()
        let spot = CGRect(x: 0, y: 200, width: 300, height: 120)
        board.rows[waiting] = [waitingPlayer: spot]      // left behind
        board.rows[white] = [a: CGRect(x: 0, y: 0, width: 300, height: 120), b: spot]
        board.rows[blue] = [c: CGRect(x: 400, y: 0, width: 300, height: 120)]
        board.onCourt = [white, blue]
        for _ in 0..<20 {   // dictionary order must not matter
            let hit = board.card(at: CGPoint(x: 150, y: 260), excluding: a)
            XCTAssertEqual(hit?.player, b)
            XCTAssertEqual(hit?.team, white)
        }
        XCTAssertNil(board.rows[waiting], "a team off the court is forgotten")
        XCTAssertEqual(CourtGesture.outcome(scheme: .tapMiss, moved: true, held: false, team: white,
                                            target: board.card(at: CGPoint(x: 150, y: 260), excluding: a),
                                            reboundOpen: false), .bucket(assist: b), "a teammate = an assist")
    }
}
