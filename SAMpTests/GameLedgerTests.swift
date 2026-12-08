import XCTest
@testable import Hoopwise

/// The game ledger and the advanced stats worked out from it (8 Dec 2026):
/// one reading of a game for every reader, offensive / defensive rebounds
/// read from the missed shot before them, and the coach's table of numbers.
final class GameLedgerTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    private var black: UUID { id(1000) }
    private var white: UUID { id(1001) }
    private var a: UUID { id(1) }
    private var b: UUID { id(2) }
    private var x: UUID { id(11) }
    private var y: UUID { id(12) }

    /// A two-team game: a and b (Black) against x and y (White), built by
    /// logging events the way the live screen does.
    private func game(day: Int = 0, seconds: [UUID: Int]? = nil, _ events: [GameStatAction]) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        var s = SessionEvent(programId: id(900), title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        var one = GameTeam(id: black, name: "Black", colorHex: "#000000", playerIds: [a, b])
        one.starters = 2
        var two = GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [x, y])
        two.starters = 2
        var g = SessionGame(sessionId: s.id, gameType: .twoTeam, teams: [one, two], durationMinutes: 8, status: .completed)
        g.activeTeamIds = [black, white]
        for event in events {
            if event.kind == .miss { g.tracksShots = true }
            event.apply(to: &g)
            g.events = (g.events ?? []) + [event]
        }
        g.secondsOnCourt = seconds
        s.games = [g]
        return s
    }

    private func miss(_ p: UUID, _ t: UUID) -> GameStatAction { GameStatAction(playerId: p, teamId: t, kind: .miss) }
    private func rebound(_ p: UUID, _ t: UUID) -> GameStatAction { GameStatAction(playerId: p, teamId: t, kind: .rebound) }
    private func basket(_ p: UUID, _ t: UUID, assist: UUID? = nil) -> GameStatAction {
        GameStatAction(playerId: p, teamId: t, kind: .points(2), assistId: assist)
    }
    private func turnover(_ p: UUID, _ t: UUID) -> GameStatAction { GameStatAction(playerId: p, teamId: t, kind: .turnover) }
    private func foul(_ p: UUID, _ t: UUID) -> GameStatAction { GameStatAction(playerId: p, teamId: t, kind: .foul) }
    private func block(_ p: UUID, _ t: UUID) -> GameStatAction { GameStatAction(playerId: p, teamId: t, kind: .block) }

    private func line(_ player: UUID, _ session: SessionEvent) -> GameLedger.Line? {
        GameLedger.lines(sessions: [session])[player]?.first
    }

    // MARK: Rebounds

    func testAReboundIsOffensiveOrDefensiveByWhoMissed() {
        let s = game([
            miss(a, black), rebound(b, black),          // their own team missed: offensive
            miss(a, black), rebound(x, white),          // the other team missed: defensive
            miss(x, white), block(a, black), rebound(a, black),   // a block leaves the miss open: defensive
        ])
        XCTAssertEqual(line(b, s)?.offensiveRebounds, 1)
        XCTAssertEqual(line(b, s)?.defensiveRebounds, 0)
        XCTAssertEqual(line(x, s)?.defensiveRebounds, 1)
        XCTAssertEqual(line(a, s)?.defensiveRebounds, 1)
        XCTAssertEqual(line(a, s)?.offensiveRebounds, 0)
        XCTAssertEqual(line(y, s)?.offensiveRebounds, 0, "in a game that can tell, none is none")
    }

    func testAReboundWithNoOpenMissHasNoKind() {
        let s = game([
            miss(a, black), basket(b, black),           // the miss was settled by a basket
            rebound(x, white),                          // nothing open: no kind
            miss(a, black), rebound(y, white), rebound(x, white),   // one miss, one rebound: the second has none
        ])
        let lineX = line(x, s)
        XCTAssertEqual(lineX?.rebounds, 2)
        XCTAssertEqual(lineX?.offensiveRebounds, 0)
        XCTAssertEqual(lineX?.defensiveRebounds, 0)
        XCTAssertEqual(line(y, s)?.defensiveRebounds, 1)
    }

    func testAGameWithoutAMissCannotTell() {
        let s = game([rebound(a, black), basket(b, black)])
        XCTAssertNil(line(a, s)?.offensiveRebounds)
        XCTAssertNil(line(a, s)?.defensiveRebounds)
        XCTAssertEqual(line(a, s)?.rebounds, 1)
        XCTAssertNil(line(a, s)?.attempts, "a makes-only game has no attempts")
        XCTAssertNil(line(a, s)?.turnovers, "a game that never counted turnovers has none — not zero")
    }

    func testChangingTheHistoryChangesTheKind() {
        var s = game([miss(a, black), rebound(b, black)])
        XCTAssertEqual(line(b, s)?.offensiveRebounds, 1)
        // The miss was the other team's after all.
        s.games[0].replaceEvent(at: 0, with: miss(x, white))
        XCTAssertEqual(line(b, s)?.offensiveRebounds, 0)
        XCTAssertEqual(line(b, s)?.defensiveRebounds, 1)
    }

    // MARK: A line

    func testALineHoldsTheGameAndItsTeam() {
        let s = game(seconds: [a: 240, b: 120, x: 240, y: 240], [
            basket(a, black, assist: b), basket(a, black), miss(a, black), miss(b, black),
            turnover(a, black), foul(b, black), basket(x, white),
        ])
        let mine = line(a, s)
        XCTAssertEqual(mine?.points, 4)
        XCTAssertEqual(mine?.baskets, 2)
        XCTAssertEqual(mine?.made, 2); XCTAssertEqual(mine?.attempts, 3)
        XCTAssertEqual(mine?.turnovers, 1)
        XCTAssertEqual(mine?.fouls, 0, "fouls were counted in this game: none is none")
        XCTAssertEqual(mine?.loggedBaskets, 2); XCTAssertEqual(mine?.assistedBaskets, 1)
        XCTAssertEqual(mine?.minutes ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(mine?.gameMinutes ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(mine?.teamAttempts, 4); XCTAssertEqual(mine?.teamTurnovers, 1)
        XCTAssertEqual(mine?.evenShare ?? 0, 240.0 / 360, accuracy: 0.0001, "their minutes over the team's player-minutes")
        XCTAssertEqual(mine?.won, true)
        XCTAssertEqual(line(x, s)?.won, false)
        XCTAssertEqual(line(b, s)?.assists, 1)
    }

    func testASkippedSessionHasNoLines() {
        var s = game([basket(a, black)])
        s.status = .skipped
        XCTAssertTrue(GameLedger.lines(sessions: [s]).isEmpty)
    }

    func testTheLeaderboardReadsTheLedger() {
        let s = game(seconds: [a: 240, b: 240, x: 240, y: 240], [basket(a, black), miss(a, black), turnover(a, black), rebound(b, black)])
        let row = GameLeaderboard.rows(sessions: [s]).first { $0.playerId == a }
        XCTAssertEqual(row?.points, 2); XCTAssertEqual(row?.attempts, 2); XCTAssertEqual(row?.made, 1)
        XCTAssertEqual(row?.turnovers, 1); XCTAssertEqual(row?.seconds, 240); XCTAssertEqual(row?.timedGames, 1)
    }

    // MARK: Advanced stats

    /// Five timed games in which a takes 4 shots (2 made), 1 assist and 1
    /// turnover, and b takes 1 shot (made).
    private var season: [SessionEvent] {
        (0..<5).map { day in
            game(day: day, seconds: [a: 240, b: 240, x: 240, y: 240], [
                basket(a, black), basket(a, black), miss(a, black), miss(a, black),
                basket(b, black, assist: a), turnover(a, black),
                miss(x, white), rebound(a, black), miss(a, black), rebound(b, black),
                foul(a, black), GameStatAction(playerId: a, teamId: black, kind: .steal),
            ])
        }
    }

    func testTheTableOfNumbers() {
        let lines = GameLedger.lines(sessions: season)
        let n = AdvancedStats.numbers(lines[a] ?? [])
        XCTAssertEqual(n.games, 5)
        XCTAssertEqual(n.attempts, 25); XCTAssertEqual(n.made, 10)
        // Two points a basket: 20 points over 25 shots.
        XCTAssertEqual(n.pointsPerShot ?? 0, 0.8, accuracy: 0.0001)
        // 25 shots + 5 turnovers of the team's 30 shots + 5 turnovers.
        XCTAssertEqual(n.usage ?? 0, 30.0 / 35, accuracy: 0.0001)
        XCTAssertEqual(n.usageEven ?? 0, 0.5, accuracy: 0.0001)
        // 25 of 30 shots, 10 of 15 baskets.
        XCTAssertEqual(n.shotVsPoint ?? 0, 25.0 / 30 - 10.0 / 15, accuracy: 0.0001)
        XCTAssertEqual(n.assistTurnover ?? 0, 1, accuracy: 0.0001)
        // 5 turnovers of 25 shots + 5 assists + 5 turnovers.
        XCTAssertEqual(n.turnoverRate ?? 0, 5.0 / 35, accuracy: 0.0001)
        XCTAssertEqual(n.passFirst ?? 0, 0.2, accuracy: 0.0001)
        XCTAssertEqual(n.stocksPerMinute ?? 0, 0.25, accuracy: 0.0001)
        XCTAssertEqual(n.stocksPerFoul ?? 0, 1, accuracy: 0.0001)
        // A foul every four minutes, over a four-minute game.
        XCTAssertEqual(n.foulProjection ?? 0, 1, accuracy: 0.0001)
        XCTAssertEqual(n.offensive, 0); XCTAssertEqual(n.defensive, 5)
        XCTAssertEqual(n.defensivePerGame ?? 0, 1, accuracy: 0.0001)
        // 4 points + 1 rebound + 1 assist + 1 steal − 3 misses − 1 turnover.
        XCTAssertEqual(n.efficiencyPerGame ?? 0, 3, accuracy: 0.0001)
        XCTAssertEqual(n.efficiencyPerMinute ?? 0, 0.75, accuracy: 0.0001)
        XCTAssertNil(n.consistency, "five games are too few to speak of consistency")
        XCTAssertNil(n.fatigue, "every game was as long as the others")
        let mate = AdvancedStats.numbers(lines[b] ?? [])
        XCTAssertEqual(mate.offensive, 5)
        XCTAssertNil(mate.pointsPerShot, "five shots are too few")
        XCTAssertEqual(mate.assistedShare ?? 0, 1, accuracy: 0.0001)
    }

    func testUnderAFloorARowSaysWhatIsMissing() {
        let one = game([basket(a, black), miss(a, black)])
        let n = AdvancedStats.numbers(GameLedger.lines(sessions: [one])[a] ?? [])
        let rows = AdvancedStats.rows(n, chinese: false)
        XCTAssertEqual(rows.count, AdvancedStats.Metric.allCases.count)
        let shot = rows.first { $0.metric == .pointsPerShot }
        XCTAssertEqual(shot?.value, "—")
        XCTAssertEqual(shot?.basis, "Needs 10 shots, has 2")
        XCTAssertEqual(rows.first { $0.metric == .assistTurnover }?.basis, "No game has recorded a turnover yet")
        XCTAssertFalse(rows.contains { $0.flagged })
    }

    func testARowPastALineSaysWhatToDo() {
        let n = AdvancedStats.numbers(GameLedger.lines(sessions: season)[a] ?? [])
        let rows = AdvancedStats.rows(n, chinese: false)
        let shot = rows.first { $0.metric == .pointsPerShot }
        XCTAssertEqual(shot?.value, "0.80")
        XCTAssertTrue(shot?.flagged ?? false)
        XCTAssertTrue(shot?.read?.hasPrefix("Below 0.9") ?? false)
        let usage = rows.first { $0.metric == .usage }
        XCTAssertEqual(usage?.value, "86%")
        XCTAssertTrue(usage?.flagged ?? false, "well above an even share of 50%")
        for row in rows { XCTAssertFalse(row.basis.isEmpty, "\(row.metric)") }
        // Chinese rows read too.
        XCTAssertEqual(AdvancedStats.rows(n, chinese: true).first { $0.metric == .pointsPerShot }?.value, "0.80")
    }

    func testConsistencyAndFatigueNeedTheirGames() {
        // Eight games: baskets 0, 6, 0, 6 … swing far more than chance.
        let swing = (0..<8).map { day in
            game(day: day, (0..<(day % 2 == 0 ? 0 : 6)).map { _ in basket(a, black) } + [basket(b, black)])
        }
        let n = AdvancedStats.numbers(GameLedger.lines(sessions: swing)[a] ?? [])
        XCTAssertEqual(n.consistency?.mean ?? 0, 3, accuracy: 0.0001)
        XCTAssertEqual(n.consistency?.index ?? 0, 3, accuracy: 0.0001)
        // Short games (2 min) they shoot 4 of 5; long games (6 min) 1 of 5.
        let tired = (0..<6).map { day -> SessionEvent in
            let long = day % 2 == 1
            let makes = long ? 1 : 4
            return game(day: day, seconds: [a: long ? 360 : 120, b: 360, x: 360, y: 360],
                        (0..<makes).map { _ in basket(a, black) } + (0..<(5 - makes)).map { _ in miss(a, black) })
        }
        let f = AdvancedStats.numbers(GameLedger.lines(sessions: tired)[a] ?? []).fatigue
        XCTAssertEqual(f?.shortPointsPerShot ?? 0, 1.6, accuracy: 0.0001)
        XCTAssertEqual(f?.longPointsPerShot ?? 0, 0.4, accuracy: 0.0001)
        XCTAssertEqual(f?.drop ?? 0, 1.2, accuracy: 0.0001)
    }

    func testWhoTookTheBallFromWhom() {
        var steal = GameStatAction(playerId: a, teamId: black, kind: .steal)
        steal.counterpartId = x; steal.counterpartTeamId = white
        var second = steal; second.stealId = UUID()
        let s = game([steal, second, turnover(x, white)])
        let pairs = AdvancedStats.stealPairs(for: a, sessions: [s])
        XCTAssertEqual(pairs.tookFrom.first?.player, x)
        XCTAssertEqual(pairs.tookFrom.first?.count, 2)
        let lost = AdvancedStats.numbers(GameLedger.lines(sessions: [s])[x] ?? [])
        XCTAssertEqual(lost.turnovers, 3); XCTAssertEqual(lost.turnoversStolen, 2)
        XCTAssertEqual(lost.stolenShare ?? 0, 2.0 / 3, accuracy: 0.0001)
    }

    // MARK: The skill graph

    private func rated(_ ids: [UUID]) -> [UUID: SkillsEvaluation] {
        var out: [UUID: SkillsEvaluation] = [:]
        for id in ids {
            var e = SkillsEvaluation()
            for axis in DrillAttribute.allCases { e.setRating(5, for: axis) }
            out[id] = e
        }
        return out
    }

    /// 9 Dec 2026: every rebound, offensive or defensive, speaks for Defense
    /// in full and for Footwork & athleticism at a quarter.
    func testEveryReboundSpeaksForDefenseAndAQuarterForFootwork() {
        // Five games: a takes three offensive rebounds a game, x one
        // defensive; b and y none.
        let sessions = (0..<5).map { day in
            game(day: day, [
                miss(b, black), rebound(a, black), miss(b, black), rebound(a, black), miss(b, black), rebound(a, black),
                miss(b, black), rebound(x, white),
            ])
        }
        let four = [a, b, x, y]
        let blend = SkillBlend.make(members: four, evaluations: rated(four), sessions: sessions,
                                    now: day0.addingTimeInterval(30 * 86_400))
        let footwork = blend.skill(a, .footwork)?.signals.first { $0.measure == .game(.rebounds, .perGame) }
        XCTAssertEqual(footwork?.value ?? 0, 3, accuracy: 0.0001)
        XCTAssertEqual(footwork?.sample ?? 0, 7.5, accuracy: 0.0001, "a quarter of five games' sample")
        let defense = blend.skill(a, .defense)?.signals.first { $0.measure == .game(.rebounds, .perGame) }
        XCTAssertEqual(defense?.value ?? 0, 3, accuracy: 0.0001, "offensive rebounds count for Defense too")
        XCTAssertEqual(defense?.sample ?? 0, 30, accuracy: 0.0001)
        // The same rebounds move Defense more than Footwork.
        let moved = (blend.value(a, .footwork) ?? 0) - 5
        XCTAssertGreaterThan(moved, 0)
        XCTAssertGreaterThan((blend.value(a, .defense) ?? 0) - 5, moved)
    }

    /// 9 Dec 2026: Game IQ reads assists against turnovers and stocks
    /// against fouls, each as a share, at half weight.
    func testGameIQReadsDecisionsAndDefensiveJudgement() {
        // Five games. a: 3 assists, 1 turnover, 2 steals, no foul a game.
        // b: 1 assist, 3 turnovers, 1 steal, 2 fouls. x and y in between.
        let steal = { (p: UUID, t: UUID) in GameStatAction(playerId: p, teamId: t, kind: .steal) }
        let sessions = (0..<5).map { day -> SessionEvent in
            var events: [GameStatAction] = []
            for _ in 0..<3 { events.append(basket(b, black, assist: a)) }
            events += [turnover(a, black), steal(a, black), steal(a, black)]
            events += [basket(a, black, assist: b), turnover(b, black), turnover(b, black), turnover(b, black)]
            events += [steal(b, black), foul(b, black), foul(b, black)]
            for p in [x, y] {
                let mate = p == x ? y : x
                events += [basket(mate, white, assist: p), basket(mate, white, assist: p), turnover(p, white), turnover(p, white)]
                events += [steal(p, white), foul(p, white)]
            }
            return game(day: day, events)
        }
        let four = [a, b, x, y]
        let blend = SkillBlend.make(members: four, evaluations: rated(four), sessions: sessions,
                                    now: day0.addingTimeInterval(30 * 86_400))
        let decisions = blend.skill(a, .gameIQ)?.signals.first { $0.measure == .decisionShare }
        XCTAssertEqual(decisions?.value ?? 0, 0.75, accuracy: 0.0001, "15 assists of 15 + 5 turnovers")
        XCTAssertEqual(decisions?.sample ?? 0, 15, accuracy: 0.0001, "half of five games' sample")
        let gambles = blend.skill(a, .gameIQ)?.signals.first { $0.measure == .gambleShare }
        XCTAssertEqual(gambles?.value ?? 0, 1, accuracy: 0.0001, "ten steals, no foul")
        XCTAssertEqual(blend.skill(b, .gameIQ)?.signals.first { $0.measure == .gambleShare }?.value ?? 0, 1.0 / 3, accuracy: 0.0001)
        XCTAssertGreaterThan(blend.value(a, .gameIQ) ?? 0, 5)
        XCTAssertLessThan(blend.value(b, .gameIQ) ?? 9, 5)
        XCTAssertNil(blend.skill(a, .passing)?.signals.first { $0.measure == .decisionShare }, "the ratios speak for Game IQ only")
        XCTAssertTrue(SkillBlend.text(decisions!, chinese: false).hasPrefix("Decisions: 75% of their assists + turnovers are assists"))
        // Under ten assists + turnovers the ratio says nothing.
        let few = Array(sessions.prefix(1))
        let thin = SkillBlend.make(members: four, evaluations: rated(four), sessions: few, now: day0.addingTimeInterval(30 * 86_400))
        XCTAssertNil(thin.skill(a, .gameIQ)?.signals.first { $0.measure == .decisionShare })
    }

    func testTurnoversAreReadPerPlayWhereShotsAreCounted() {
        // a has the ball a lot: 8 shots, 2 assists, 2 turnovers a game (2 of
        // 12 plays). b: 1 shot and 1 turnover (1 of 2). Per game a loses it
        // more often; per play b does.
        let sessions = (0..<5).map { day -> SessionEvent in
            var events: [GameStatAction] = []
            for _ in 0..<6 { events.append(miss(a, black)) }
            events += [basket(a, black), basket(a, black), basket(x, white, assist: y), basket(y, white, assist: x)]
            events += [basket(b, black, assist: a), turnover(a, black), turnover(a, black), turnover(b, black)]
            events += [miss(x, white), turnover(x, white), miss(y, white), turnover(y, white)]
            return game(day: day, events)
        }
        let four = [a, b, x, y]
        let blend = SkillBlend.make(members: four, evaluations: rated(four), sessions: sessions,
                                    now: day0.addingTimeInterval(30 * 86_400))
        let mine = blend.skill(a, .ballHandling)?.signals.first { $0.measure == .game(.turnovers, .perPlay) }
        // 10 turnovers of 40 shots + 5 assists + 10 turnovers.
        XCTAssertEqual(mine?.value ?? 0, 10.0 / 55, accuracy: 0.0001)
        XCTAssertNil(blend.skill(a, .ballHandling)?.signals.first { $0.measure == .game(.turnovers, .perGame) },
                     "one reading of a game's turnovers, not two")
        XCTAssertGreaterThan(blend.value(a, .ballHandling) ?? 0, blend.value(b, .ballHandling) ?? 9,
                             "the one who handles it most is not marked down for handling it")
        XCTAssertTrue(SkillBlend.text(mine!, chinese: false).hasPrefix("Ball security: 18% of their plays end in a turnover"))
    }
}
