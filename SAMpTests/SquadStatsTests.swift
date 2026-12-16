import XCTest
@testable import Hoopwise

/// Stat cards for every player, coaches included, and a team's numbers
/// (16 Dec 2026): formats never mix, leads and records only where they mean
/// something, the badge read from games, a team's results and record.
@MainActor
final class SquadStatsTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    private var red: UUID { id(1000) }
    private var green: UUID { id(1001) }
    private var teamId: UUID { id(5000) }

    private func session(day: Int, type: SessionType = .teamPractice) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        var s = SessionEvent(programId: nil, title: "Practice", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.sessionType = type
        var c = s.curriculum
        c.teamId = teamId
        s.curriculum = c
        return s
    }

    /// Red (ids 1…side) v Green (ids 11…), built by logging events.
    private func game(in s: SessionEvent, number: Int = 1, side: Int, _ events: [GameStatAction]) -> SessionGame {
        var one = GameTeam(id: red, name: "Red", colorHex: "#E74C3C", playerIds: (1...side).map { id($0) })
        one.starters = side
        var two = GameTeam(id: green, name: "Green", colorHex: "#22C55E", playerIds: (1...side).map { id(10 + $0) })
        two.starters = side
        var g = SessionGame(sessionId: s.id, gameNumber: number, gameType: .twoTeam, teams: [one, two],
                            durationMinutes: 10, status: .completed)
        g.activeTeamIds = [red, green]
        for event in events {
            if event.kind == .miss { g.tracksShots = true }
            event.apply(to: &g)
            g.events = (g.events ?? []) + [event]
        }
        g.teamScores = [red: g.playerStats.filter { $0.teamId == red }.reduce(0) { $0 + $1.points },
                        green: g.playerStats.filter { $0.teamId == green }.reduce(0) { $0 + $1.points }]
        g.startedAt = s.startTime
        g.endedAt = s.startTime.addingTimeInterval(20 * 60)
        return g
    }

    private func basket(_ p: Int, assist: Int? = nil) -> GameStatAction {
        GameStatAction(playerId: id(p), teamId: p < 10 ? red : green, kind: .points(2), assistId: assist.map { id($0) })
    }
    private func act(_ p: Int, _ kind: GameStatAction.Kind) -> GameStatAction {
        GameStatAction(playerId: id(p), teamId: p < 10 ? red : green, kind: kind)
    }
    private func times(_ n: Int, _ make: () -> GameStatAction) -> [GameStatAction] { (0..<n).map { _ in make() } }

    /// Three 3v3 practices where player 1 scores a lot, and one 5v5 where
    /// they barely score.
    private var season: [SessionEvent] {
        var out: [SessionEvent] = []
        for day in 0..<3 {
            var s = session(day: day)
            s.games = [game(in: s, side: 3, times(6) { basket(1, assist: 2) } + [basket(2), basket(3), basket(11), basket(12)]
                           + times(2) { act(3, .rebound) } + [act(12, .steal)])]
            out.append(s)
        }
        var big = session(day: 4)
        big.games = [game(in: big, side: 5, [basket(1), basket(2), basket(3), basket(4), basket(5), basket(11)]
                         + times(4) { act(4, .rebound) })]
        out.append(big)
        return out
    }

    private var members: Set<UUID> { Set((1...5).map { id($0) } + (11...15).map { id($0) }) }

    // MARK: Formats

    func testFormatsNeverMix() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        XCTAssertEqual(group.formats, [3, 5])
        XCTAssertEqual(group.mainFormat, 3, "three 3v3 games, one 5v5")
        XCTAssertEqual(group.gamesByFormat[3], 3)
        let threes = group.line(id(1), format: 3)
        let fives = group.line(id(1), format: 5)
        XCTAssertEqual(threes?.games, 3)
        XCTAssertEqual(threes?.perGame(threes?.points ?? 0) ?? 0, 12, accuracy: 0.001, "six baskets a game in 3v3")
        XCTAssertEqual(fives?.perGame(fives?.points ?? 0) ?? 0, 2, accuracy: 0.001, "one basket in the 5v5")
        XCTAssertEqual(group.formats(of: id(1)).map(\.format), [3, 5], "most games first")
        XCTAssertEqual(group.format(5), 5)
        XCTAssertEqual(group.format(4), 3, "a format nobody played opens on the main one")
    }

    func testTheCardSaysWhenTheShareOfTheScoringMoves() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        // Player 1 does not reach two 5v5 games: no line yet.
        XCTAssertNil(group.tell(id(1), chinese: false))
        var more = season
        var again = session(day: 5)
        again.games = [game(in: again, side: 5, [basket(1), basket(2), basket(3), basket(4), basket(5)])]
        more.append(again)
        let wider = SquadStats.group(teamId: teamId, members: members, sessions: more, now: .distantFuture)
        let tell = wider.tell(id(1), chinese: false)
        XCTAssertNotNil(tell)
        XCTAssertTrue(tell?.contains("3v3") == true && tell?.contains("5v5") == true, tell ?? "")
        XCTAssertNil(wider.tell(id(4), chinese: false), "player 4 played no 3v3")
    }

    // MARK: Leads, ranks, records

    func testLeadsAreMarkedOnlyWhenSomeoneIsBehind() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        let leads = group.leaders(format: 3)
        XCTAssertTrue(leads[id(1)]?.contains(.points) == true)
        XCTAssertTrue(leads[id(2)]?.contains(.assists) == true)
        XCTAssertTrue(leads[id(3)]?.contains(.rebounds) == true)
        // Nobody blocked a shot: no leader for blocks.
        XCTAssertFalse(leads.values.contains { $0.contains(.blocks) })
        let ranked = group.ranked([id(3), id(2), id(1), id(13)], format: 3, by: .points)
        XCTAssertEqual(ranked.first, id(1))
        XCTAssertEqual(ranked.last, id(13), "a player with no games in the format goes last")
    }

    func testRecordsNeedThreeGamesAndARealGame() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        let records = group.records(format: 3)
        let points = records.first { $0.stat == .points }
        XCTAssertEqual(points?.value, 12)
        XCTAssertEqual(points?.holders, [id(1)])
        XCTAssertEqual(points?.date, day0, "first reached on the first day")
        XCTAssertTrue(group.records(format: 5).isEmpty, "one 5v5 game keeps no records")
    }

    // MARK: The badge from games

    func testTheBadgeIsReadFromGames() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        XCTAssertEqual(group.badge(id(1), format: 3, chinese: false)?.archetype, .finisher, "scoring stands out")
        XCTAssertEqual(group.badge(id(2), format: 3, chinese: false)?.archetype, .playmaker, "six assists a game")
        XCTAssertEqual(group.badge(id(3), format: 3, chinese: false)?.archetype, .rebounder)
        XCTAssertTrue(group.badge(id(2), format: 3, chinese: false)?.reason.contains("6.0") == true)
        XCTAssertNil(group.badge(id(1), format: 5, chinese: false), "one game is too few")
    }

    func testTheCardFactsStayInsideTheFormat() {
        let group = SquadStats.group(teamId: teamId, members: members, sessions: season, now: .distantFuture)
        let person = Student(id: id(1), name: "Wang Ming")
        let facts = MemberCardFacts.make(person, isCoach: true, group: group, format: 3, rank: 1,
                                         leads: group.leaders(format: 3)[id(1)] ?? [], records: group.records(format: 3), chinese: false)
        XCTAssertEqual(facts.format, 3)
        XCTAssertEqual(facts.line?.games, 3)
        XCTAssertEqual(facts.others.map(\.format), [5], "the 5v5 sits under it as a row")
        XCTAssertEqual(facts.records.first?.stat, .points)
        XCTAssertEqual(facts.badge, .finisher)
        let none = MemberCardFacts.make(Student(id: id(4), name: "Li Hua"), isCoach: false, group: group, format: 3,
                                        rank: 4, chinese: false)
        XCTAssertNil(none.line, "no 3v3 games")
        XCTAssertNil(none.rank, "no rank without games in the format")
        XCTAssertEqual(none.others.map(\.format), [5])
    }

    // MARK: The team

    func testResultsAndTheRecordAgainstOpponents() {
        var all = season
        var day = session(day: 6, type: .game)
        var plan = GamePlan()
        plan.opponent = "Tigers"
        var c = day.curriculum
        c.gamePlan = plan
        day.curriculum = c
        var ours = GameTeam(id: teamId, name: "Kuxun", colorHex: "#0A84FF", playerIds: [id(1), id(2), id(3)])
        ours.starters = 3
        var g = SessionGame(sessionId: day.id, gameNumber: 1, gameType: .twoTeam,
                            teams: [ours, GameTeam(id: GamePlan.opponentTeamId, name: "Tigers", colorHex: "#888888")],
                            durationMinutes: 10, status: .completed)
        g.activeTeamIds = [teamId, GamePlan.opponentTeamId]
        g.teamScores = [teamId: 21, GamePlan.opponentTeamId: 15]
        day.games = [g]
        all.append(day)

        let results = SquadStats.results(teamId: teamId, sessions: all, chinese: false, now: .distantFuture)
        XCTAssertEqual(results.count, 5, "four games among ourselves and one Game Day")
        XCTAssertEqual(results.first?.isGameDay, true, "newest first")
        if case .gameDay(let score, let opponent, _) = results.first?.kind {
            XCTAssertEqual(score.ours, 21)
            XCTAssertEqual(opponent, "Tigers")
        } else { XCTFail("a Game Day") }
        let record = SquadStats.record(results)
        XCTAssertEqual(record.all.text, "1–0")
        XCTAssertEqual(record.byFormat[3]?.wins, 1)
        XCTAssertEqual(record.all.forPerGame, 21)

        // Somebody else's session never counts.
        var other = session(day: 7)
        var oc = other.curriculum
        oc.teamId = id(9999)
        other.curriculum = oc
        other.games = [game(in: other, side: 3, [basket(1)])]
        XCTAssertEqual(SquadStats.results(teamId: teamId, sessions: all + [other], chinese: false, now: .distantFuture).count, 5)
    }

    func testWhoWasThereCountsCoachesAndPlayers() {
        var s = season[0]
        s.actualAttendeeIds = [id(1)]
        var c = s.curriculum
        c.coachIds = [id(2), id(77)]
        s.curriculum = c
        // 1 present, 2 a coach on it, 3 / 11 / 12 played; 77 is not on the team.
        XCTAssertEqual(SquadStats.there(s, roster: [id(1), id(2), id(3), id(11), id(12), id(40)]), 5)
    }

    func testWhoPlaysWellTogether() {
        let together = SquadStats.together(teamId: teamId, members: members, sessions: season)
        XCTAssertEqual(together.duos.first?.passer, id(2))
        XCTAssertEqual(together.duos.first?.scorer, id(1))
        XCTAssertEqual(together.duos.first?.count, 18)
        XCTAssertEqual(together.sideGames, 4)
        XCTAssertTrue(together.winners.isEmpty, "four games is too few to say whose side wins")
    }
}
