import XCTest
@testable import Hoopwise

/// The Games tab's leaderboard (29 Nov 2026): who counts, minutes, FG%, order.
@MainActor
final class GameLeaderboardTests: XCTestCase {
    private let a = UUID(), b = UUID(), c = UUID()

    private func game(_ session: UUID, tracks: Bool, lines: [SessionPlayerStats], teamA: [UUID], teamB: [UUID],
                      minutes: Int = 8, status: SessionGameStatus = .completed) -> SessionGame {
        let ta = GameTeam(id: UUID(), name: "White", colorHex: "#FFFFFF", playerIds: teamA)
        let tb = GameTeam(id: UUID(), name: "Black", colorHex: "#000000", playerIds: teamB)
        var g = SessionGame(sessionId: session, teams: [ta, tb], playerStats: lines.map { var l = $0; l.teamId = teamA.contains(l.playerId) ? ta.id : tb.id; return l },
                            durationMinutes: minutes)
        g.activeTeamIds = [ta.id, tb.id]
        g.status = status
        g.tracksShots = tracks
        return g
    }

    private func line(_ p: UUID, pts: Int = 0, reb: Int = 0, ast: Int = 0, misses: Int = 0) -> SessionPlayerStats {
        var l = SessionPlayerStats(playerId: p, gameId: UUID(), teamId: UUID())
        l.points = pts; l.rebounds = reb; l.assists = ast; l.misses = misses
        return l
    }

    private func session(_ games: (UUID) -> [SessionGame]) -> SessionEvent {
        var s = SessionEvent.samples.first!
        s.status = .completed
        s.games = games(s.id)
        return s
    }

    func testEveryoneWhoPlayedCountsWithTheGamesLengthAndFieldGoals() {
        let s = session { id in [
            game(id, tracks: true, lines: [line(a, pts: 6, misses: 3), line(b, reb: 2)], teamA: [a, c], teamB: [b]),
            game(id, tracks: false, lines: [line(a, pts: 4)], teamA: [a], teamB: [b], minutes: 5),
        ] }
        let rows = Dictionary(uniqueKeysWithValues: GameLeaderboard.rows(sessions: [s]).map { ($0.playerId, $0) })
        XCTAssertEqual(rows[a]?.games, 2)
        XCTAssertNil(rows[a]?.value(.minutes, perGame: true), "games without court time have no minutes")
        XCTAssertEqual(rows[a]?.points, 10)
        XCTAssertEqual(rows[a]?.made, 3, "6 points at 2 a basket in the game that counts misses")
        XCTAssertEqual(rows[a]?.attempts, 6)
        XCTAssertEqual(rows[a]?.fieldGoal ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(rows[c]?.games, 1, "on the floor without a stat still played")
        XCTAssertNil(rows[c]?.points == 0 ? nil : rows[c]?.points)
        XCTAssertNil(rows[b]?.fieldGoal == 0 ? nil : rows[b]?.fieldGoal)
        XCTAssertEqual(rows[a]?.value(.points, perGame: true) ?? 0, 5, accuracy: 0.001)
    }

    func testMinutesAreTimeOnTheCourtInTimedGamesOnly() {
        let s = session { id in
            var timed = game(id, tracks: false, lines: [line(a, pts: 2)], teamA: [a], teamB: [b])
            timed.secondsOnCourt = [a: 300, b: 420]
            let untimed = game(id, tracks: false, lines: [line(a, pts: 2)], teamA: [a], teamB: [b])
            return [timed, untimed]
        }
        let rows = Dictionary(uniqueKeysWithValues: GameLeaderboard.rows(sessions: [s]).map { ($0.playerId, $0) })
        XCTAssertEqual(rows[a]?.games, 2)
        XCTAssertEqual(rows[a]?.value(.minutes, perGame: true) ?? 0, 5, accuracy: 0.001, "per TIMED game")
        XCTAssertEqual(rows[b]?.value(.minutes, perGame: false) ?? 0, 7, accuracy: 0.001)
    }

    /// 3 Dec 2026: MIN is the average a timed game, in Totals too.
    func testMinutesAreAnAverageInTotalsToo() {
        let s = session { id in
            var one = game(id, tracks: false, lines: [line(a, pts: 2)], teamA: [a], teamB: [b])
            one.secondsOnCourt = [a: 300, b: 300]
            var two = game(id, tracks: false, lines: [line(a, pts: 2)], teamA: [a], teamB: [b])
            two.secondsOnCourt = [a: 180, b: 300]
            return [one, two]
        }
        let rows = Dictionary(uniqueKeysWithValues: GameLeaderboard.rows(sessions: [s]).map { ($0.playerId, $0) })
        XCTAssertEqual(rows[a]?.value(.minutes, perGame: false) ?? 0, 4, accuracy: 0.001, "8 minutes over 2 games")
        XCTAssertEqual(rows[a]?.value(.minutes, perGame: true) ?? 0, 4, accuracy: 0.001)
        XCTAssertEqual(rows[a]?.value(.points, perGame: false) ?? 0, 4, accuracy: 0.001, "points still total")
    }

    func testTheFloorEarnsCourtTimeAndPlusMinus() {
        var g = game(UUID(), tracks: false, lines: [], teamA: [a, c], teamB: [b])
        g.teams[0].starters = 1          // c is on the bench
        g.addCourtSeconds(Dictionary(uniqueKeysWithValues: g.floorPlayers.keys.map { ($0, 60) }))
        g.recordScoreChange(team: g.teams[0].id, by: 2)
        g.recordScoreChange(team: g.teams[1].id, by: 3)
        XCTAssertEqual(g.secondsOnCourt?[a], 60)
        XCTAssertNil(g.secondsOnCourt?[c], "the bench earns no court time")
        XCTAssertEqual(g.plusMinus?[a], -1)
        XCTAssertEqual(g.plusMinus?[b], 1)
        XCTAssertNil(g.plusMinus?[c])
        g.recordScoreChange(team: g.teams[1].id, by: -3)   // Undo
        XCTAssertEqual(g.plusMinus?[a], 2)
    }

    func testSetUpGamesAndSkippedClassesDoNotCountAndCoachesAreLeftOut() {
        var skipped = session { id in [game(id, tracks: false, lines: [line(a, pts: 8)], teamA: [a], teamB: [b])] }
        skipped.status = .cancelled
        let setup = session { id in [game(id, tracks: false, lines: [], teamA: [a], teamB: [b], status: .setup)] }
        XCTAssertTrue(GameLeaderboard.rows(sessions: [skipped, setup]).isEmpty)
        let real = session { id in [game(id, tracks: false, lines: [line(a, pts: 2), line(c, pts: 4)], teamA: [a], teamB: [c])] }
        XCTAssertEqual(GameLeaderboard.rows(sessions: [real], excluding: [c]).map(\.playerId), [a])
    }

    func testSortingPutsNoPercentageLastAndALeaderNeedsSomeoneBehind() {
        var x = GameLeaderboard.Row(playerId: a); x.games = 2; x.points = 4
        var y = GameLeaderboard.Row(playerId: b); y.games = 2; y.points = 10; y.made = 1; y.attempts = 4
        var z = GameLeaderboard.Row(playerId: c); z.games = 2; z.points = 6; z.made = 3; z.attempts = 4
        XCTAssertEqual(GameLeaderboard.sorted([x, y, z], by: .points, perGame: true).map(\.playerId), [b, c, a])
        XCTAssertEqual(GameLeaderboard.sorted([x, y, z], by: .fieldGoal, perGame: true).map(\.playerId), [c, b, a])
        XCTAssertEqual(GameLeaderboard.best([x, y, z], .points, perGame: false), 10)
        XCTAssertNil(GameLeaderboard.best([x, y, z], .games, perGame: false), "everyone has 2 games: nobody leads")
        XCTAssertNil(GameLeaderboard.best([x, y, z], .rebounds, perGame: false), "a column of zeros has no leader")
    }
}

/// Analytics (29 Nov 2026) and the level's court time.
@MainActor
final class GameAnalyticsTests: XCTestCase {
    private func team(_ ids: [UUID]) -> GameTeam { GameTeam(name: "T", colorHex: "#FFFFFF", playerIds: ids) }

    func testShortCourtTimeIsFoundAndAnUnplayedAthleteComesFirst() {
        let p = (0..<5).map { _ in UUID() }
        let benchKid = UUID()
        var sessions: [SessionEvent] = []
        for _ in 0..<3 {
            var s = SessionEvent.samples.first!
            s.status = .completed
            var g = SessionGame(sessionId: s.id, teams: [team([p[0], p[1], p[2]]), team([p[3], p[4]])], durationMinutes: 8)
            g.activeTeamIds = g.teams.map(\.id); g.status = .completed
            g.secondsOnCourt = [p[0]: 480, p[1]: 480, p[2]: 60, p[3]: 480, p[4]: 480]
            g.teamScores = [g.teams[0].id: 4, g.teams[1].id: 2]
            s.games = [g]
            sessions.append(s)
        }
        let report = GameAnalytics.make(.init(sessions: sessions, roster: p + [benchKid], name: { _ in "X" }))
        XCTAssertEqual(report.findings.first?.kind, .unplayed)
        XCTAssertEqual(report.findings.first?.players, [benchKid])
        let time = report.findings.first { $0.kind == .playingTime }
        XCTAssertEqual(time?.players.first, p[2])
        XCTAssertLessThanOrEqual(report.findings.count, GameAnalytics.maximum)
        XCTAssertTrue(report.findings.allSatisfy { !$0.action.isEmpty }, "every finding says what to do")
    }

    func testNothingToSayWaitsAndSaysWhatIsMissing() {
        var s = SessionEvent.samples.first!
        s.status = .completed
        var g = SessionGame(sessionId: s.id, teams: [team([UUID()]), team([UUID()])])
        g.activeTeamIds = g.teams.map(\.id); g.status = .completed
        s.games = [g]
        let report = GameAnalytics.make(.init(sessions: [s], roster: []))
        XCTAssertTrue(report.findings.isEmpty)
        XCTAssertFalse(report.waiting.isEmpty)
    }

    func testTheLevelReadsProductionPerFullGameOnCourt() {
        let a = UUID(), b = UUID()
        var g = SessionGame(sessionId: UUID(), teams: [team([a]), team([b])], durationMinutes: 8)
        g.secondsOnCourt = [a: 480, b: 240]
        XCTAssertEqual(SkillLevel.courtScale(g, a), 1, accuracy: 0.001)
        XCTAssertEqual(SkillLevel.courtScale(g, b), 2, accuracy: 0.001, "half the game: production doubled")
        g.secondsOnCourt = [a: 480, b: 10]
        XCTAssertEqual(SkillLevel.courtScale(g, b), 4, accuracy: 0.001, "floored at a quarter of the game")
        g.secondsOnCourt = nil
        XCTAssertEqual(SkillLevel.courtScale(g, b), 1, "an untimed game counts as it is")
    }
}
