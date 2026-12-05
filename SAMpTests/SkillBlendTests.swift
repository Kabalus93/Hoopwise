import XCTest
import SwiftUI
@testable import Hoopwise

/// The blended skill (Services/SkillBlend.swift, 5 Dec 2026): the coach's
/// rating moved by what drills, games and the Guide show, by sample size.
final class SkillBlendTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    /// Thirty days after the first session: everything below is recent.
    private var now: Date { day0.addingTimeInterval(30 * 86_400) }
    private var five: [UUID] { (1...5).map(id) }

    private func rated(_ ids: [UUID], _ rating: Int = 5, on axes: [DrillAttribute] = DrillAttribute.allCases) -> [UUID: SkillsEvaluation] {
        var out: [UUID: SkillsEvaluation] = [:]
        for id in ids {
            var e = SkillsEvaluation()
            for axis in axes { e.setRating(rating, for: axis) }
            out[id] = e
        }
        return out
    }

    private func session(day: Int) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        return SessionEvent(programId: id(900), title: "U10", date: start, startTime: start,
                            endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
    }

    private func shooting(day: Int, _ setup: ShootingSetup, _ makes: [UUID: [Int?]]) -> SessionEvent {
        var s = session(day: day)
        var run = ShootingRun(setup: setup)
        for (id, m) in makes { run.entries.append(ShootingEntry(studentId: id, makes: m)) }
        s.curriculum.shooting = [run]
        return s
    }

    private var ft20: ShootingSetup { ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 20) }
    private var layups10: ShootingSetup { ShootingSetup(drill: .layups, mode: .attempts, shots: 10) }

    private struct Line { var points = 0, rebounds = 0, assists = 0, steals = 0, blocks = 0, misses = 0, turnovers = 0 }

    /// One four-minute game with everyone in `lines` on the floor. `seconds`
    /// = the clock ran: each one's time on court.
    private func game(day: Int, _ lines: [UUID: Line], tracksShots: Bool = false, seconds: [UUID: Int]? = nil) -> SessionEvent {
        var s = session(day: day)
        let ids = lines.keys.sorted { $0.uuidString < $1.uuidString }
        let half = (ids.count + 1) / 2
        var a = GameTeam(id: id(1000), name: "Black", colorHex: "#000000", playerIds: Array(ids.prefix(half)))
        a.starters = a.playerIds.count
        var b = GameTeam(id: id(1001), name: "White", colorHex: "#FFFFFF", playerIds: Array(ids.dropFirst(half)))
        b.starters = b.playerIds.count
        var g = SessionGame(sessionId: s.id, gameType: .twoTeam, teams: [a, b], durationMinutes: 4, status: .completed)
        g.activeTeamIds = [a.id, b.id]
        if tracksShots { g.tracksShots = true }
        for (player, line) in lines {
            var stats = SessionPlayerStats(playerId: player, gameId: g.id, teamId: a.playerIds.contains(player) ? a.id : b.id,
                                           points: line.points, rebounds: line.rebounds, assists: line.assists,
                                           steals: line.steals, blocks: line.blocks)
            stats.misses = line.misses
            stats.turnovers = line.turnovers
            g.playerStats.append(stats)
        }
        g.secondsOnCourt = seconds
        s.games = [g]
        return s
    }

    private func blend(_ members: [UUID], _ evaluations: [UUID: SkillsEvaluation], _ sessions: [SessionEvent]) -> SkillBlend.ClassBlend {
        SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions, now: now)
    }

    // MARK: -

    func testWithoutEvidenceTheValueIsTheRating() {
        let b = blend(five, rated(five, 6), [])
        XCTAssertEqual(b.value(five[0], .shooting), 6)
        XCTAssertEqual(b.skill(five[0], .shooting)?.weight, 0)
        XCTAssertEqual(b.average[.shooting] ?? 0, 6, accuracy: 0.0001)
        XCTAssertEqual(b.widest, 0, accuracy: 0.0001)
    }

    func testDrillShootingMovesShootingByItsShots() {
        // Three sessions of 20 free throws: one makes 18, the others 8.
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: five.map { ($0, [$0 == five[0] ? 18 : 8] as [Int?]) }))
        }
        let b = blend(five, rated(five), sessions)
        // 60 shots: 60 ÷ 160 of the way; two spreads above the class, a
        // spread worth one rating point in a class rated alike.
        let top = b.skill(five[0], .shooting)
        XCTAssertEqual(top?.weight ?? 0, 0.375, accuracy: 0.0001)
        XCTAssertEqual(top?.evidence ?? 0, 7, accuracy: 0.0001)
        XCTAssertEqual(top?.value ?? 0, 5.75, accuracy: 0.0001)
        XCTAssertEqual(b.value(five[1], .shooting) ?? 0, 4.8125, accuracy: 0.0001)
        // The rating is not rewritten, and no other skill moved.
        XCTAssertEqual(top?.rating, 5)
        XCTAssertEqual(b.value(five[0], .passing), 5)
        // The class's shape is the average of the blended values.
        XCTAssertEqual(b.average[.shooting] ?? 0, 5, accuracy: 0.0001)
        XCTAssertEqual(b.widest, 0.75, accuracy: 0.0001)
    }

    func testTheRatingAlwaysHoldsAtLeastHalf() {
        let sessions = (1...25).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: five.map { ($0, [$0 == five[0] ? 18 : 8] as [Int?]) }))
        }
        XCTAssertEqual(blend(five, rated(five), sessions).skill(five[0], .shooting)?.weight ?? 0, 0.5, accuracy: 0.0001)
    }

    func testFewerThanFourClassMatesWithATestMoveNobody() {
        let three = Array(five.prefix(3))
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: three.map { ($0, [$0 == three[0] ? 18 : 8] as [Int?]) }))
        }
        let b = blend(five, rated(five), sessions)
        XCTAssertEqual(b.value(five[0], .shooting), 5)
        XCTAssertTrue(b.skill(five[0], .shooting)?.signals.isEmpty ?? false)
    }

    func testAnUnratedSkillHasNoValueButKeepsItsEvidence() {
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: five.map { ($0, [$0 == five[0] ? 18 : 8] as [Int?]) }))
        }
        var evaluations = rated(five)
        evaluations[five[0]] = SkillsEvaluation()
        let b = blend(five, evaluations, sessions)
        XCTAssertNil(b.value(five[0], .shooting))
        XCTAssertEqual(b.skill(five[0], .shooting)?.signals.count, 1)
        XCTAssertTrue(b.values(five[0]).isEmpty)
    }

    func testATimedDrillNeedsTwoResultsAndFasterIsBetter() {
        var definition = TrackDefinition(measure: .timeToFinish, skills: ["ballHandling"])
        definition.kind = .ballHandling
        let drill = id(77)
        func run(day: Int) -> SessionEvent {
            var s = session(day: day)
            var r = TrackedRun(drillId: drill, definition: definition)
            for (i, member) in five.enumerated() { r.set(i == 0 ? 10 : 14, for: member, spot: 0) }
            s.curriculum.tracked = [r]
            return s
        }
        let once = blend(five, rated(five), [run(day: 1)])
        XCTAssertEqual(once.value(five[0], .ballHandling), 5, "one stopwatch time says nothing yet")
        XCTAssertEqual(once.skill(five[0], .ballHandling)?.signals.first?.counted, false)
        let twice = blend(five, rated(five), [run(day: 1), run(day: 2)])
        XCTAssertGreaterThan(twice.value(five[0], .ballHandling) ?? 0, 5, "the fastest stands above the class")
        XCTAssertLessThan(twice.value(five[1], .ballHandling) ?? 9, 5)
        XCTAssertEqual(twice.skill(five[0], .ballHandling)?.sample ?? 0, 20, accuracy: 0.0001)
    }

    func testAGuideCheckWeighsHalfACountedDrill() {
        var s = session(day: 1)
        var r = TrackedRun(drillId: GuideCheck.shooting.drillId, definition: GuideCheck.shooting.tracking)
        let shots = GuideCheck.shooting.tracking.amount
        for (i, member) in five.enumerated() {
            for spot in 0..<max(1, GuideCheck.shooting.tracking.spotCount) { r.set(Double(i == 0 ? shots : shots / 2), for: member, spot: spot) }
        }
        s.curriculum.tracked = [r]
        let signal = blend(five, rated(five), [s]).skill(five[0], .shooting)?.signals.first
        XCTAssertEqual(signal?.source, .guide)
        XCTAssertEqual(signal?.sample ?? 0, (signal?.count ?? 0) * 0.5, accuracy: 0.0001)
    }

    func testReboundsStealsAndBlocksEachPullDefenseByTheirOwnWeight() {
        // Five games each; one rebounds four a game, the others one. Nobody
        // steals or blocks.
        let sessions = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: $0 == five[0] ? 4 : 1)) }))
        }
        let b = blend(five, rated(five), sessions)
        let defense = b.skill(five[0], .defense)
        XCTAssertEqual(Set(defense?.signals.map(\.measure) ?? []),
                       [.game(.steals, .perGame), .game(.blocks, .perGame), .game(.rebounds, .perGame)])
        // Each of the three carries the five games' own sample.
        XCTAssertEqual(defense?.sample ?? 0, 90, accuracy: 0.0001)
        XCTAssertEqual(defense?.signals.first { $0.measure == .game(.rebounds, .perGame) }?.value ?? 0, 4, accuracy: 0.0001, "a game")
        // A strong rebounder moves Defense as rebounds alone would: two
        // spreads at the weight of five games — steals and blocks, level with
        // the class, take nothing from it.
        XCTAssertEqual(defense?.value ?? 0, 5 + (30.0 / 130) * 2, accuracy: 0.0001)
        XCTAssertLessThan(b.value(five[1], .defense) ?? 9, 5)
        // Strong on all three: the pulls add, and stop at half-way to two spreads.
        let all = (1...10).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map {
                ($0, $0 == five[0] ? Line(rebounds: 4, steals: 3, blocks: 2) : Line(rebounds: 1))
            }))
        }
        XCTAssertEqual(blend(five, rated(five), all).value(five[0], .defense) ?? 0, 6, accuracy: 0.0001)
    }

    func testATimedGameIsReadAMinuteAndAnUntimedOneAGame() {
        // The clock ran: the first athlete had two minutes, the others four,
        // and everyone took two rebounds — the first rebounds twice as fast.
        let seconds = Dictionary(uniqueKeysWithValues: five.map { ($0, $0 == five[0] ? 120 : 240) })
        let timed = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: 2)) }), seconds: seconds)
        }
        let a = blend(five, rated(five), timed)
        let perMinute = a.skill(five[0], .defense)?.signals.first { $0.measure == .game(.rebounds, .perMinute) }
        XCTAssertEqual(perMinute?.value ?? 0, 1, accuracy: 0.0001)
        XCTAssertEqual(perMinute?.classAverage ?? 0, 0.6, accuracy: 0.0001)
        XCTAssertGreaterThan(a.value(five[0], .defense) ?? 0, 5)
        // No clock: the same lines say nothing apart — a game is a game, and
        // nobody is credited the game's length.
        let untimed = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: 2)) }))
        }
        let u = blend(five, rated(five), untimed)
        XCTAssertNil(u.skill(five[0], .defense)?.signals.first { $0.measure == .game(.rebounds, .perMinute) })
        XCTAssertEqual(u.skill(five[0], .defense)?.signals.first { $0.measure == .game(.rebounds, .perGame) }?.value ?? 0, 2, accuracy: 0.0001)
        XCTAssertEqual(u.value(five[0], .defense), 5)
        // Both kinds: two numbers, each on its own games.
        let both = blend(five, rated(five), timed + untimed.map { var s = $0; s.startTime = s.startTime.addingTimeInterval(6 * 86_400); return s })
        let measures = Set(both.skill(five[0], .defense)?.signals.map(\.measure) ?? [])
        XCTAssertTrue(measures.contains(.game(.rebounds, .perMinute)) && measures.contains(.game(.rebounds, .perGame)))
        XCTAssertEqual(both.skill(five[0], .defense)?.signals.first { $0.measure == .game(.rebounds, .perGame) }?.count, 5)
    }

    func testTurnoversAreBallSecurityForBallHandlingAndPassingAtHalfWeight() {
        // Five games where turnovers were counted: one loses the ball three
        // times a game, the others once.
        let counted = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(turnovers: $0 == five[0] ? 3 : 1)) }))
        }
        let b = blend(five, rated(five), counted)
        for axis in [DrillAttribute.ballHandling, .passing] {
            let signal = b.skill(five[0], axis)?.signals.first { $0.measure == .game(.turnovers, .perGame) }
            XCTAssertEqual(signal?.value ?? 0, 3, accuracy: 0.0001)
            XCTAssertEqual(signal?.sample ?? 0, 15, accuracy: 0.0001, "half of five games' sample")
            XCTAssertLessThan(signal?.distance ?? 0, 0, "more turnovers is worse")
        }
        XCTAssertLessThan(b.value(five[0], .ballHandling) ?? 9, 5)
        XCTAssertGreaterThan(b.value(five[1], .ballHandling) ?? 0, 5)
        let line = b.skill(five[0], .ballHandling)?.signals.first.map { SkillBlend.text($0, chinese: false) } ?? ""
        XCTAssertTrue(line.hasPrefix("Ball security: 3.0 turnovers a game"), line)
        // Games from before turnovers were counted are not "no turnovers":
        // five older games with none recorded say nothing about anybody.
        let older = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: 1)) }))
        }
        XCTAssertNil(blend(five, rated(five), older).skill(five[0], .ballHandling)?.signals.first)
        XCTAssertEqual(blend(five, rated(five), older).value(five[0], .ballHandling), 5)
    }

    func testFourGamesAreTooFew() {
        let sessions = (1...4).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: $0 == five[0] ? 4 : 1)) }))
        }
        XCTAssertEqual(blend(five, rated(five), sessions).value(five[0], .defense), 5)
    }

    func testAGameShotCountsDouble() {
        let sessions = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map {
                ($0, $0 == five[0] ? Line(points: 8) : Line(points: 2, misses: 3))
            }), tracksShots: true)
        }
        let b = blend(five, rated(five), sessions)
        let shots = b.skill(five[0], .shooting)?.signals.first { $0.measure == .gameShots }
        XCTAssertEqual(shots?.count ?? 0, 20, accuracy: 0.0001)
        XCTAssertEqual(shots?.sample ?? 0, 40, accuracy: 0.0001)
        XCTAssertEqual(shots?.value ?? 0, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(b.value(five[0], .shooting) ?? 0, 5)
        // Points feed Shooting and Finishing alike.
        XCTAssertNotNil(b.skill(five[0], .finishing)?.signals.first { $0.measure == .game(.scoring, .perGame) })
    }

    func testAssistsFeedPassingAndPlaymaking() {
        let sessions = (1...5).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(points: 2, assists: $0 == five[0] ? 3 : 0)) }))
        }
        let b = blend(five, rated(five), sessions)
        XCTAssertGreaterThan(b.value(five[0], .passing) ?? 0, 5)
        XCTAssertGreaterThan(b.value(five[0], .playmaking) ?? 0, 5)
        XCTAssertEqual(b.skill(five[0], .playmaking)?.signals.first?.value ?? 0, 15.0 / 20, accuracy: 0.0001)
    }

    func testFinishingSplitsDrillsAndGamesAThirdEach() {
        var sessions = (1...3).map { day in
            shooting(day: day, layups10, Dictionary(uniqueKeysWithValues: five.map { ($0, ($0 == five[0] ? [9, 9] : [4, 4]) as [Int?]) }))
        }
        // Games in which nobody stands out: their share pulls toward the class.
        sessions += (4...8).map { day in game(day: day, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(points: 2)) })) }
        let finishing = blend(five, rated(five), sessions).skill(five[0], .finishing)
        // Drills two spreads up (share 0.33), games level (0.34), no Guide.
        let distance = 0.33 * 2 / 0.67
        let weight = 90.0 / 190
        XCTAssertEqual(finishing?.sample ?? 0, 90, accuracy: 0.0001)
        XCTAssertEqual(finishing?.value ?? 0, 5 + weight * distance, accuracy: 0.0001)
        // Lay-ups are finishing, not shooting.
        XCTAssertNil(blend(five, rated(five), Array(sessions.prefix(3))).skill(five[0], .shooting)?.signals.first)
    }

    func testTheGuidesWordsOnTeamDefenceFeedDefense() {
        let sessions = (1...2).map { day -> SessionEvent in
            var s = session(day: day)
            s.curriculum.guideRatings = five.map {
                GuideRating(athleteId: $0, rung: "teamDefence.2", value: $0 == five[0] ? .mostOfTheTime : .notYet)
            }
            return s
        }
        let b = blend(five, rated(five), sessions)
        let signal = b.skill(five[0], .defense)?.signals.first
        XCTAssertEqual(signal?.measure, .guideRating(.defense))
        XCTAssertEqual(signal?.counted, true)
        XCTAssertEqual(b.skill(five[0], .defense)?.weight ?? 0, 10.0 / 110, accuracy: 0.0001)
        XCTAssertGreaterThan(b.value(five[0], .defense) ?? 0, 5)
        XCTAssertNil(SkillBlend.axis(forGuideArea: "passing"), "measured areas come in through their check drills")
    }

    func testTheLatestTenGamesStandInAfterABreak() {
        // Twelve games a hundred days ago, none since.
        let sessions = (1...12).map { day in
            game(day: day - 130, Dictionary(uniqueKeysWithValues: five.map { ($0, Line(rebounds: 1)) }))
        }
        let signal = blend(five, rated(five), sessions).skill(five[0], .defense)?.signals.first
        XCTAssertEqual(signal?.count, 10)
    }

    func testASpreadOfEvidenceIsASpreadOfTheCoachsRatings() {
        // Ratings from 3 to 7: a spread of 1.41 points, so two spreads of
        // evidence point 2.83 above the class's average rating.
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for (i, member) in five.enumerated() {
            var e = SkillsEvaluation(); e.setRating(3 + i, for: .shooting); evaluations[member] = e
        }
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: five.map { ($0, [$0 == five[0] ? 18 : 8] as [Int?]) }))
        }
        let top = blend(five, evaluations, sessions).skill(five[0], .shooting)
        XCTAssertEqual(top?.evidence ?? 0, 5 + 2 * 2.0.squareRoot(), accuracy: 0.0001)
        XCTAssertEqual(top?.value ?? 0, 0.625 * 3 + 0.375 * (5 + 2 * 2.0.squareRoot()), accuracy: 0.0001)
    }

    // MARK: Where it is read

    func testTheCardDrawsTheBlendedValuesAndTheClasssAverageOfThem() {
        let students = (0..<5).map { Student(name: "Athlete \($0)") }
        let ids = students.map(\.id)
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = ids
        let players = ids.map { id -> Player in
            var p = Player(studentId: id)
            for axis in DrillAttribute.allCases { p.skills.setRating(5, for: axis) }
            return p
        }
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: ids.map { ($0, [$0 == ids[0] ? 18 : 8] as [Int?]) }))
        }
        let card = AthleteCardFacts.make(student: students[0], players: players, programs: [program], sessions: sessions,
                                         drills: [], categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now)
        XCTAssertEqual(card.evaluation[.shooting] ?? 0, 0.575, accuracy: 0.0001)
        XCTAssertEqual(card.evaluation[.passing] ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(card.groupEvaluation[.shooting] ?? 0, 0.5, accuracy: 0.0001)
        // Two shapes: the athlete outside the ring on shooting, on it elsewhere.
        XCTAssertGreaterThan(card.comparison?.athlete[.shooting] ?? 0, 0.5)
        XCTAssertEqual(card.comparison?.athlete[.passing] ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(card.comparison?.group[.shooting] ?? 0, 0.5, accuracy: 0.0001)
        // A private client has no class: the ratings as they are.
        var alone = program
        alone.programType = .privateSessions
        let privateCard = AthleteCardFacts.make(student: students[0], players: players, programs: [alone], sessions: sessions,
                                                drills: [], categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now)
        XCTAssertEqual(privateCard.evaluation[.shooting] ?? 0, 0.5, accuracy: 0.0001)
    }

    func testTeamBalanceReadsTheBlendedSkillOnce() {
        let sessions = (1...3).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: five.map { ($0, [$0 == five[0] ? 18 : 8] as [Int?]) }))
        }
        let evaluations = rated(five)
        let profiles = TeamBalance.profiles(players: five, evaluations: evaluations, tiers: [:],
                                            blend: blend(five, evaluations, sessions))
        XCTAssertEqual(profiles[five[0]]?.axes[.shooting] ?? 0, 0.575, accuracy: 0.0001)
        XCTAssertEqual(profiles[five[1]]?.axes[.shooting] ?? 0, 0.48125, accuracy: 0.0001)
        XCTAssertEqual(profiles[five[0]]?.axes[.passing] ?? 0, 0.5, accuracy: 0.0001)
    }

    // MARK: Before / after

    /// The review screen's two graphs for a made-up class: ratings in the
    /// narrow band a real class sits in, free throws, and games in which one
    /// athlete shoots and rebounds well above the rest.
    /// HOOPWISE_RENDER_BLEND=1 (TEST_RUNNER_HOOPWISE_RENDER_BLEND=1) writes
    /// the pictures and prints the folder.
    @MainActor
    func testBeforeAndAfterDrawTwoShapesEach() throws {
        let students = (0..<8).map { Student(name: "Athlete \(["A", "B", "C", "D", "E", "F", "G", "H"][$0])") }
        let ids = students.map(\.id)
        var program = Program(name: "U10 Saturday", ageGroup: .u10)
        program.enrolledStudentIds = ids
        let ratings: [[Int]] = [
            [5, 6, 5, 5, 6, 6, 5, 6], [7, 5, 7, 6, 5, 5, 5, 6], [5, 5, 5, 6, 5, 5, 5, 5], [6, 6, 5, 5, 6, 6, 5, 5],
            [5, 5, 6, 6, 5, 5, 6, 6], [4, 5, 5, 5, 5, 4, 5, 5], [6, 7, 5, 5, 7, 7, 5, 5], [5, 5, 4, 5, 5, 5, 6, 6],
        ]
        let players = ids.enumerated().map { index, id -> Player in
            var p = Player(studentId: id)
            for (axis, r) in zip(DrillAttribute.allCases, ratings[index]) { p.skills.setRating(r, for: axis) }
            return p
        }
        let freeThrows = [15, 7, 9, 8, 10, 6, 9, 12]
        var sessions = (1...4).map { day in
            shooting(day: day, ft20, Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, [freeThrows[$0]] as [Int?]) }))
        }
        sessions += (5...12).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (id, index == 0 ? Line(points: 6, rebounds: 5, assists: 0, steals: 1, misses: 2)
                               : Line(points: index % 3 == 0 ? 2 : 0, rebounds: 1, assists: index == 6 ? 2 : 0, misses: 3))
            }), tracksShots: true)
        }
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_BLEND"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("blend-samples", isDirectory: true)
        if write {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for index in [0, 5, 6] {
            let review = SkillBlendReview.make(student: students[index], program: program, players: players,
                                               sessions: sessions, now: now)
            XCTAssertTrue(review.beforeHasClass && review.afterHasClass, "the athlete and the class, before and after")
            XCTAssertEqual(review.before.count, 8)
            XCTAssertEqual(review.after.count, 8)
            let content = SkillBlendReviewBody(review: review, isChinese: false)
                .padding(24).frame(width: 720).background(Color.white).environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertGreaterThan(image.size.height, 400)
            if write { try image.pngData()?.write(to: folder.appendingPathComponent("before-after-\(index).png")) }
        }
        // The athlete who shoots and rebounds above the class is drawn
        // further out on those skills than their ratings alone put them.
        let top = SkillBlendReview.make(student: students[0], program: program, players: players, sessions: sessions, now: now)
        XCTAssertGreaterThan(top.skills[.shooting]?.value ?? 0, 5)
        XCTAssertGreaterThan(top.skills[.defense]?.value ?? 0, 5)
        // The row under the card says it in one line, and names the biggest move.
        XCTAssertFalse(top.moves.isEmpty)
        XCTAssertTrue(top.summary(chinese: false).contains("skills moved by data"), top.summary(chinese: false))
        XCTAssertEqual(top.classSkills.count, 8, "the class menu counts every class-mate's moves")
        if write { print("BLEND SAMPLES: \(folder.path)") }
    }

    /// Nothing moved must say why: no data, data too thin, or not rated.
    func testTheRowSaysWhyNothingMoved() {
        let students = (0..<5).map { Student(name: "Athlete \($0)") }
        let ids = students.map(\.id)
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = ids
        let players = ids.dropLast().map { id -> Player in
            var p = Player(studentId: id)
            for axis in DrillAttribute.allCases { p.skills.setRating(5, for: axis) }
            return p
        } + [Player(studentId: ids[4])]
        let none = SkillBlendReview.make(student: students[0], program: program, players: players, sessions: [], now: now)
        XCTAssertTrue(none.moves.isEmpty)
        XCTAssertEqual(none.summary(chinese: false), "No data yet: the graph is your ratings")
        // One game each: found, under the five-game floor — said, not hidden.
        let thin = SkillBlendReview.make(student: students[0], program: program, players: players,
                                         sessions: [game(day: 1, Dictionary(uniqueKeysWithValues: ids.map { ($0, Line(points: 2, rebounds: 1)) }))],
                                         now: now)
        XCTAssertTrue(thin.moves.isEmpty)
        XCTAssertEqual(thin.summary(chinese: false), "1 of the 5 games needed: the graph is your ratings")
        let unrated = SkillBlendReview.make(student: students[4], program: program, players: players, sessions: [], now: now)
        XCTAssertEqual(unrated.summary(chinese: false), "Not rated yet: data only moves a rating")
    }

    /// A private client who also trains in a group is compared with the group.
    func testAPrivateClientInAGroupIsComparedWithTheGroup() {
        var student = Student(name: "Athlete")
        var lessons = Program(name: "Private · Athlete", ageGroup: .u10)
        lessons.programType = .privateSessions
        lessons.enrolledStudentIds = [student.id]
        var group = Program(name: "U10", ageGroup: .u10)
        group.enrolledStudentIds = [student.id]
        student.programId = lessons.id
        XCTAssertEqual(AthleteCardFacts.comparisonClass(of: student, in: [lessons, group])?.id, group.id)
        XCTAssertNil(AthleteCardFacts.comparisonClass(of: student, in: [lessons]), "private only: no class")
        student.programId = group.id
        XCTAssertEqual(AthleteCardFacts.comparisonClass(of: student, in: [lessons, group])?.id, group.id)
    }
}
