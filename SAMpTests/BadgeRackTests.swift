import XCTest
@testable import Hoopwise

@MainActor
final class BadgeRackTests: XCTestCase {
    private let student = Student(name: "A")
    private let program = UUID()
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private var id: UUID { student.id }

    private func session(_ n: Int = 0) -> SessionEvent {
        let date = day.addingTimeInterval(Double(n * 86400))
        return SessionEvent(programId: program, title: "Practice", date: date, startTime: date,
                            endTime: date.addingTimeInterval(3600), status: .completed, actualAttendeeIds: [id])
    }

    private func shelf(_ sessions: [SessionEvent], _ record: SkillsEvaluation? = nil) throws -> BadgeShelf {
        try XCTUnwrap(BadgeShelf.build(students: [student], programs: [], evaluations: [id: record ?? SkillsEvaluation()],
                                       blends: [:], sessions: sessions, now: day.addingTimeInterval(900000))[id])
    }

    func testSpecialtiesStayOutOfSplitsAndLegacyDatesStayUnknown() throws {
        var skills = SkillsEvaluation()
        skills.earnedBadges = [.pointGuard, .defender]
        skills.setRating(9, for: .footwork)
        skills.setRating(8, for: .gameIQ)
        let rack = try shelf([], skills)
        XCTAssertEqual(rack.earned, [.pointGuard, .defender])
        XCTAssertEqual(Set(rack.collection), [.pointGuard, .defender, .vision, .footwork])
        XCTAssertNil(rack.stamps["pointGuard"])
        XCTAssertFalse(rack.has(.allRounder))
        skills.badgeStamps = rack.stamps
        skills.setRating(2, for: .footwork)
        let saved = try JSONDecoder().decode(SkillsEvaluation.self, from: JSONEncoder().encode(skills))
        XCTAssertEqual(try shelf([], saved).stamps, rack.stamps)
        skills.setRating(9, for: .passing)
        skills.setRating(7, for: .playmaking)
        let complete = try shelf([], skills)
        XCTAssertTrue(complete.has(.playmaker))
        XCTAssertTrue(complete.has(.allRounder))
        XCTAssertEqual(RackBadge.allCases.count, 23)
        XCTAssertEqual(RackBadge.allCases.compactMap(\.role), PlayerArchetype.allCases)
        for badge in RackBadge.allCases {
            for chinese in [false,true] {
                XCTAssertFalse(badge.title(chinese).isEmpty)
                XCTAssertFalse(badge.target(chinese).isEmpty)
            }
        }
    }

    private func drill(_ type: ShootingDrill, _ made: [Int?], shots: Int = 10) -> ShootingRun {
        ShootingRun(setup: .init(drill: type, mode: .attempts, shots: shots),
                    entries: [.init(studentId: id, makes: made)])
    }

    func testFirstDatePoolingAndShootingMilestones() throws {
        var workouts = (0..<7).map { n in
            var s = session(n)
            s.curriculum.shooting = [drill(.freeThrows, [n < 3 ? 4 : 5])]
            return s
        }
        var layups = drill(.layups, [8,9])
        layups.more = [layups.entries]
        workouts[0].curriculum.shooting += [layups, drill(.twos,[2,2,2,2,2], shots: 5),
                                            drill(.shotChart, Array(repeating: 2, count: 10))]
        let first = try shelf([workouts[0], workouts[0]])
        XCTAssertTrue(first.has(.bothHands))
        XCTAssertFalse(first.has(.noWeakSide))
        XCTAssertTrue(first.has(.everyAngle))
        XCTAssertTrue(first.has(.zoneSweep))
        workouts[3].curriculum.shooting.append(drill(.layups, [8,8]))
        let full = try shelf(Array(workouts.reversed()))
        XCTAssertEqual(full.stamps["noWeakSide"]?.sessionID, workouts[3].id)
        XCTAssertEqual(full.stamps["turningTheCorner"]?.date, workouts[5].startTime)
        XCTAssertEqual(full.stamps["showingUp"]?.date, workouts[4].startTime)
        workouts[1].programId = UUID()
        workouts[2].actualAttendeeIds = []
        workouts[3].curriculum.shooting = [drill(.layups, [8,nil])]
        let incomplete = try shelf(Array(workouts.prefix(6)))
        XCTAssertFalse(incomplete.has(.turningTheCorner))
        XCTAssertFalse(incomplete.has(.showingUp))
        XCTAssertFalse(incomplete.has(.noWeakSide))
    }

    func testChemistryIsReciprocalAndRequiresTwoCompletedGames() throws {
        let mate = UUID(), team = UUID()
        var s = session()
        let strokes = (0..<3).flatMap { _ in
            [GameBasket(scorerId: mate, assisterId: id, points: 2, teamId: team),
             GameBasket(scorerId: id, assisterId: mate, points: 2, teamId: team)]
        }
        var a = SessionGame(sessionId: s.id, status: .completed)
        a.baskets = strokes
        var b = SessionGame(sessionId: s.id, status: .inProgress)
        b.baskets = [strokes[0]]
        s.games = [a,b]
        let one = try shelf([s])
        XCTAssertTrue(one.has(.firstConnection))
        XCTAssertFalse(one.has(.chemistry))
        b.status = .completed
        s.games = [a,b]
        let both = BadgeHistory(sessions: [s], now: day).awards
        XCTAssertEqual(both[id]?["chemistry"]?.partnerID, mate)
        XCTAssertEqual(both[mate]?["chemistry"]?.partnerID, id)
        XCTAssertEqual(both[id]?["chemistry"]?.given, 4)
        XCTAssertEqual(both[mate]?["chemistry"]?.received, 4)
        XCTAssertEqual(both[mate]?["chemistry"]?.gameID, b.id)
    }

    func testGameEvidenceAndMissingData() throws {
        let mates = [UUID(),UUID(),UUID()]
        var team = GameTeam(name: "Black", colorHex: "#000000", playerIds: [id] + mates + [UUID()])
        team.starters = 4
        var s = session()
        var g = SessionGame(sessionId: s.id, teams: [team], status: .completed)
        g.playerStats = [.init(playerId: id, gameId: g.id, teamId: team.id, points: 8, rebounds: 3,
                               assists: 5, steals: 3, blocks: 1)]
        g.baskets = mates.map { GameBasket(scorerId: $0, assisterId: id, points: 2, teamId: team.id) }
        g.baskets.append(.init(scorerId: id, points: 2, teamId: team.id))
        s.games = [g]
        let bare = try shelf([s])
        XCTAssertFalse(bare.has(.cleanSheet))
        XCTAssertFalse(bare.has(.secondChances))
        XCTAssertFalse(bare.has(.fourForFour))
        XCTAssertTrue(bare.has(.everyoneEats))
        XCTAssertTrue(bare.has(.acrossTheBoard))
        XCTAssertTrue(bare.has(.pickpocket))
        var other = SessionPlayerStats(playerId: mates[0], gameId: g.id, teamId: team.id)
        other.turnovers = 1
        g.playerStats.append(other)
        g.periods = GamePeriods(mode: .time)
        var events: [GameStatAction] = []
        for q in 1...4 {
            var shot = GameStatAction(playerId: id, teamId: team.id, kind: .points(2))
            var pass = GameStatAction(playerId: mates[0], teamId: team.id, kind: .points(2), assistId: id)
            shot.period = q
            pass.period = q
            events += [shot, pass, .init(playerId: id, teamId: team.id, kind: .miss),
                       .init(playerId: id, teamId: team.id, kind: .rebound)]
        }
        g.events = events
        g.teams[0].starters = 5
        s.games = [g]
        let complete = try shelf([s])
        XCTAssertTrue(complete.has(.cleanSheet))
        XCTAssertTrue(complete.has(.secondChances))
        XCTAssertTrue(complete.has(.fourForFour))
        XCTAssertFalse(complete.has(.everyoneEats))
        s.games[0].status = .inProgress
        XCTAssertTrue(try shelf([s]).collection.isEmpty)
    }

    func testStaleEvaluationCannotEraseAwardAndCardsIncludeExtras() throws {
        let data = SwiftDataManager.inMemoryForTesting()
        var player = Player(studentId: id)
        player.skills.setRating(9, for: .footwork)
        data.addStudent(student, player: player)
        data.rebuildSkillTiers(now: day)
        let first = try XCTUnwrap(data.badgeShelves[id]?.stamps["footwork"])
        player.skills.setRating(3, for: .footwork)
        data.updatePlayer(player)
        data.rebuildSkillTiers(now: day.addingTimeInterval(1000))
        XCTAssertEqual(data.badgeShelves[id]?.stamps["footwork"], first)
        XCTAssertTrue(data.athleteCard(for: student, shared: true).rackEmblems.contains(.footwork))
        XCTAssertNil(data.badges[id])
    }
}
