import XCTest
@testable import Hoopwise

/// Skill levels (Models/SkillTier.swift, 20 Nov 2026, Luther): the colour
/// behind a profile photo says where a child stands in the group they train
/// with. Since 5 Dec 2026 it reads the BLENDED skill (the ratings moved by
/// games, drills and the Guide) — the same numbers the skill graph draws —
/// measured from the group's average.
@MainActor
final class SkillLevelTests: XCTestCase {

    private func ids(_ n: Int) -> [UUID] { (0..<n).map { _ in UUID() } }

    func testBandsAreDistancesFromTheGroupsAverage() {
        XCTAssertEqual(SkillLevel.tier(forDelta: 2), .best)
        XCTAssertEqual(SkillLevel.tier(forDelta: 1.5), .best)
        XCTAssertEqual(SkillLevel.tier(forDelta: 0.7), .better)
        XCTAssertEqual(SkillLevel.tier(forDelta: 0), .average)
        XCTAssertEqual(SkillLevel.tier(forDelta: -0.6), .belowAverage)
        XCTAssertEqual(SkillLevel.tier(forDelta: -1.5), .bottom)
    }

    func testTheFiveLevelColours() {
        XCTAssertEqual(SkillTier.best.hex, "#E5484D")
        XCTAssertEqual(SkillTier.better.hex, "#F0B429")
        XCTAssertEqual(SkillTier.average.hex, "#2FA58C")
        XCTAssertEqual(SkillTier.belowAverage.hex, "#3D9BE9")
        XCTAssertEqual(SkillTier.bottom.hex, "#8E7CE0")
        XCTAssertEqual(PhotoPalette.unranked, "#5B6577")
        XCTAssertEqual(Set(SkillTier.allCases.map(\.hex)).count, 5)
    }

    func testSkillAveragesSpreadAcrossAllFive() {
        let k = ids(5)
        let tiers = SkillLevel.tiers(values: [k[0]: 9, k[1]: 7, k[2]: 6, k[3]: 5, k[4]: 3])
        XCTAssertEqual(tiers[k[0]], .best)          // +3 from the average of 6
        XCTAssertEqual(tiers[k[1]], .better)        // +1
        XCTAssertEqual(tiers[k[2]], .average)       // 0
        XCTAssertEqual(tiers[k[3]], .belowAverage)  // −1
        XCTAssertEqual(tiers[k[4]], .bottom)        // −3
    }

    func testALevelGroupIsAllAverageNobodyIsForcedToTheBottom() {
        let k = ids(6)
        let tiers = SkillLevel.tiers(values: Dictionary(uniqueKeysWithValues: k.map { ($0, 6.0) }))
        XCTAssertEqual(Set(tiers.values), [.average])
    }

    func testTooSmallAGroupRanksNobody() {
        let k = ids(2)
        XCTAssertTrue(SkillLevel.tiers(values: [k[0]: 9, k[1]: 3]).isEmpty)
    }

    func testAnEvaluationNeedsFourRatedSkills() {
        var e = SkillsEvaluation()
        e.setRating(9, for: .shooting); e.setRating(9, for: .passing); e.setRating(9, for: .defense)
        XCTAssertNil(SkillLevel.evaluationScore(e))
        e.setRating(5, for: .gameIQ)
        XCTAssertEqual(SkillLevel.evaluationScore(e) ?? 0, 8, accuracy: 0.001)
    }

    // MARK: - Per program, from real records

    private func evaluation(_ value: Int) -> SkillsEvaluation {
        var e = SkillsEvaluation()
        for axis in DrillAttribute.allCases.prefix(4) { e.setRating(value, for: axis) }
        return e
    }

    private func session(program: UUID, daysAgo: Int, points: [UUID: Int]) -> SessionEvent {
        let start = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
        var s = SessionEvent(programId: program, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        let team = UUID(), gameId = UUID()
        s.games = [SessionGame(sessionId: s.id, gameType: .twoTeam,
                               playerStats: points.map { SessionPlayerStats(playerId: $0.key, gameId: gameId, teamId: team,
                                                                            points: $0.value) },
                               status: .completed)]
        return s
    }

    private func reboundGame(program: UUID, daysAgo: Int, rebounds: [UUID: Int]) -> SessionEvent {
        var s = session(program: program, daysAgo: daysAgo, points: [:])
        let team = UUID()
        s.games[0].playerStats = rebounds.map {
            SessionPlayerStats(playerId: $0.key, gameId: s.games[0].id, teamId: team, rebounds: $0.value)
        }
        return s
    }

    /// THE LEVEL AND THE GRAPH AGREE: the level is the average of the
    /// blended skills. Six athletes rated alike; one out-rebounds the class
    /// over ten games — their Defense on the graph rises, and the level
    /// reads that same number. Games played in ANOTHER class count too.
    func testTheLevelReadsTheBlendedSkill() throws {
        let k = ids(6)
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = k
        var all = SkillsEvaluation()
        for axis in DrillAttribute.allCases { all.setRating(6, for: axis) }
        let evaluations = Dictionary(uniqueKeysWithValues: k.map { ($0, all) })
        // Rated alike and no data: everyone Average.
        XCTAssertEqual(Set(SkillLevel.tiers(in: program, sessions: [], evaluations: evaluations).values), [.average])
        // k0 takes six rebounds a game, the others one — in another class's sessions.
        let games = (1...10).map { day in
            reboundGame(program: UUID(), daysAgo: day,
                        rebounds: Dictionary(uniqueKeysWithValues: k.map { ($0, $0 == k[0] ? 6 : 1) }))
        }
        let standings = SkillLevel.standings(in: program, sessions: games, evaluations: evaluations)
        let top = try XCTUnwrap(standings[k[0]])
        // What the graph draws for k0, averaged over the rated skills.
        let blend = SkillBlend.make(members: k, evaluations: evaluations, sessions: games)
        let values = blend.values(k[0])
        XCTAssertEqual(values.count, 8)
        XCTAssertGreaterThan(values[.defense] ?? 0, 6)
        XCTAssertEqual(top.value, values.values.reduce(0, +) / 8, accuracy: 0.0001)
        XCTAssertEqual(top.rating ?? 0, 6, accuracy: 0.0001, "the coach's own average, for the explanation")
        XCTAssertGreaterThan(top.delta, 0)
        XCTAssertEqual(top.tier, SkillLevel.tier(forDelta: top.delta))
    }

    /// Data moves a rating; it does not stand in for one: an athlete who is
    /// not rated has no level, however they play.
    func testAnUnratedAthleteHasNoLevel() {
        let k = ids(5)
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = k
        var evaluations = Dictionary(uniqueKeysWithValues: k.map { ($0, evaluation(6)) })
        evaluations[k[0]] = nil
        let games = (1...10).map { day in
            reboundGame(program: program.id, daysAgo: day,
                        rebounds: Dictionary(uniqueKeysWithValues: k.map { ($0, $0 == k[0] ? 6 : 1) }))
        }
        let tiers = SkillLevel.tiers(in: program, sessions: games, evaluations: evaluations)
        XCTAssertNil(tiers[k[0]])
        XCTAssertEqual(tiers.count, 4)
    }

    func testTheMapUsesThePrimaryProgramAndSkipsPrivateClients() {
        let k = ids(3)
        var group = Program(name: "U10", ageGroup: .u10)
        group.enrolledStudentIds = k
        var other = Program(name: "U12", ageGroup: .u12)
        other.enrolledStudentIds = k
        var privately = Program(name: "Private", ageGroup: .u10)
        privately.programType = .privateSessions
        privately.enrolledStudentIds = k
        var students = k.map { Student(id: $0, name: "S") }
        students[0].programId = other.id
        // The evaluation belongs to the athlete, so k0 leads both groups.
        let evaluations = [k[0]: evaluation(9), k[1]: evaluation(6), k[2]: evaluation(3)]
        let map = SkillTierMap.build(students: students, programs: [group, other, privately],
                                     sessions: [], evaluations: evaluations)
        XCTAssertNil(map.byProgram[privately.id], "a private client has no group to stand in")
        XCTAssertEqual(map.tier(for: k[0], program: group.id), .best)
        XCTAssertEqual(map.tier(for: k[0], program: nil), map.tier(for: k[0], program: other.id),
                       "no program on screen: their primary program")
    }

    func testTransferredAthleteUsesCurrentRosterForCardAndBadge() {
        let k = ids(3)
        let old = Program(name: "U10", ageGroup: .u10)
        var current = Program(name: "U12", ageGroup: .u12)
        current.enrolledStudentIds = k
        var student = Student(id: k[0], name: "A")
        student.programId = old.id
        let programs = [old, current]
        let evaluations = [k[0]: evaluation(7), k[1]: evaluation(6), k[2]: evaluation(5)]
        let blends = SkillTierMap.classBlends(programs: programs, sessions: [], evaluations: evaluations)
        let map = SkillTierMap.build(students: [student], programs: programs, blends: blends)
        XCTAssertEqual(map.tier(for: student.id, program: nil), .better)
        XCTAssertNil(map.tier(for: student.id, program: old.id))
        XCTAssertEqual(AthleteCardFacts.comparisonClass(of: student, in: programs)?.id, current.id)
        let badges = PlayerBadges.build(students: [student], programs: programs, evaluations: evaluations, blends: blends)
        XCTAssertEqual(badges[student.id], .allRounder)
        let card = AthleteCardFacts.make(student: student, players: [], programs: programs, sessions: [],
                                         drills: [], categoryHex: "#000000", coach: "", academy: "")
        XCTAssertEqual(card.ageBadge, current.ageGroup.rawValue)
    }

    /// Bigger than the real store (20 Nov 2026: 17 programs, 171 athletes,
    /// 406 sessions): the rebuild runs on the main thread after data changes,
    /// so it must stay a few milliseconds.
    func testTheRebuildIsCheapAtFullSize() {
        var programs: [Program] = []
        var students: [Student] = []
        var sessions: [SessionEvent] = []
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for p in 0..<20 {
            var program = Program(name: "P\(p)", ageGroup: .u10)
            let members = (0..<10).map { _ in Student(name: "S") }
            program.enrolledStudentIds = members.map(\.id)
            for m in members { evaluations[m.id] = evaluation(Int.random(in: 3...9)) }
            for day in 0..<30 {
                sessions.append(session(program: program.id, daysAgo: day * 2,
                                        points: Dictionary(uniqueKeysWithValues: members.map { ($0.id, Int.random(in: 0...12)) })))
            }
            programs.append(program); students += members
        }
        let start = Date()
        let map = SkillTierMap.build(students: students, programs: programs, sessions: sessions, evaluations: evaluations)
        let ms = Date().timeIntervalSince(start) * 1000
        print("skill level rebuild: \(Int(ms)) ms for 200 athletes, 600 sessions")
        XCTAssertEqual(map.primary.count, 200)
        XCTAssertLessThan(ms, 250, "keep the rebuild off the critical path")
    }

    // MARK: - The path to the next level (27 Nov 2026)

    func testAStandingSaysWhatTheNextLevelTakes() throws {
        // Eight athletes: a at 5.6, the others 5.0 → group average 5.075,
        // a is +0.525 → Better.
        let k = ids(8)
        var values = Dictionary(uniqueKeysWithValues: k.map { ($0, 5.0) })
        values[k[0]] = 5.6
        let all = SkillLevel.standings(values: values, ratings: [k[0]: 5.4])
        let a = try XCTUnwrap(all[k[0]])
        XCTAssertEqual(a.tier, .better)
        XCTAssertEqual(a.ranked, 8)
        XCTAssertEqual(a.value, 5.6)
        XCTAssertEqual(a.groupValue, 5.075, accuracy: 0.0001)
        XCTAssertEqual(a.rating, 5.4)
        XCTAssertEqual(a.next, .best)
        XCTAssertEqual(a.gap, 1.5 - a.delta, accuracy: 0.0001)
        // Raising the skill average by what it says really gets there (their
        // own rise lifts the group's average too — it is counted).
        let need = try XCTUnwrap(a.needed)
        values[k[0]] = 5.6 + need
        XCTAssertEqual(SkillLevel.tiers(values: values)[k[0]], .best)
        values[k[0]] = 5.6 + need - 0.05
        XCTAssertEqual(SkillLevel.tiers(values: values)[k[0]], .better)
        XCTAssertEqual(a.cushion ?? 0, a.delta - 0.5, accuracy: 0.0001)
        // The level and its explanation are the same computation.
        values[k[0]] = 5.6
        XCTAssertEqual(all.mapValues(\.tier), SkillLevel.tiers(values: values))
    }

    func testTheTopHasNoLevelAboveAndTheBottomNoCushion() throws {
        let k = ids(4)
        let all = SkillLevel.standings(values: [k[0]: 9, k[1]: 5, k[2]: 5, k[3]: 1])
        let top = try XCTUnwrap(all[k[0]])
        XCTAssertEqual(top.tier, .best)
        XCTAssertNil(top.next)
        XCTAssertNil(top.needed)
        let last = try XCTUnwrap(all[k[3]])
        XCTAssertEqual(last.tier, .bottom)
        XCTAssertNil(last.cushion)
        XCTAssertEqual(last.next, .belowAverage)
        // A line past 10 cannot be reached.
        let high = SkillLevel.standings(values: [k[0]: 9.6, k[1]: 9.5, k[2]: 9.5, k[3]: 9.5])
        XCTAssertNil(high[k[0]]?.needed)
    }
}
