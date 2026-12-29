import XCTest
import CoreGraphics
@testable import Hoopwise

@MainActor
final class BadgeRackTests: XCTestCase {
    private let student = Student(name: "A")
    private let program = UUID()
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private var id: UUID { student.id }

    func testCoinPromotionPreservesReliefAndChangesAlloy() throws {
        let coin = BadgeCoin(badge: .pointGuard, size: 275, tier: .bronze,
                             date: "Dec 29, 2026", zh: false, angle: 180)
        let die = try XCTUnwrap(coin.mask(reverse: true))
        let bronze = try XCTUnwrap(CoinFinish.strike(die, badge: coin.badge, tier: .bronze, reverse: true))
        let gold = try XCTUnwrap(CoinFinish.strike(die, badge: coin.badge, tier: .gold, reverse: true))
        func bytes(_ image: CGImage) throws -> Data {
            try XCTUnwrap(image.dataProvider?.data) as Data
        }
        XCTAssertEqual(try bytes(bronze.normal), try bytes(gold.normal))
        XCTAssertEqual(try bytes(bronze.roughness), try bytes(gold.roughness))
        XCTAssertNotEqual(try bytes(bronze.color), try bytes(gold.color))
        // The polished, raised lettering must be smoother than the brushed field.
        let roughness = try bytes(bronze.roughness)
        XCTAssertTrue(roughness.contains { $0 > 0 && $0 < 55 })
        XCTAssertTrue(roughness.contains { $0 > 90 })
    }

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
        XCTAssertEqual(rack.tier(for: .pointGuard), .bronze)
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
        XCTAssertEqual(RackBadge.allCases.count, 11)
        XCTAssertEqual(BadgeGroup.allCases, [.core, .specialty])
        XCTAssertEqual(Set(RackBadge.allCases.map(\.artName)).count, 11)
        XCTAssertEqual(RackBadge.allCases.compactMap(\.role), PlayerArchetype.allCases)
        for badge in RackBadge.allCases {
            for chinese in [false,true] {
                XCTAssertFalse(badge.title(chinese).isEmpty)
                for level in BadgeTier.allCases {
                    XCTAssertFalse(badge.milestone(level, chinese).isEmpty)
                }
            }
        }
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
        XCTAssertTrue(one.collection.isEmpty)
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

    func testOnlyActiveBadgesAppearAndPickpocketNeedsACompletedGame() throws {
        var skills = SkillsEvaluation()
        skills.badgeStamps["retired"] = BadgeStamp(date: day)
        var s = session()
        var game = SessionGame(sessionId: s.id, status: .inProgress)
        game.playerStats = [.init(playerId: id, gameId: game.id, teamId: UUID(), steals: 3)]
        s.games = [game]
        XCTAssertTrue(try shelf([s], skills).collection.isEmpty)
        s.games[0].status = .completed
        let rack = try shelf([s], skills)
        XCTAssertEqual(rack.collection, [.pickpocket])
        XCTAssertEqual(rack.stamps["pickpocket"]?.gameID, game.id)
    }

    func testCardOrdersAcrossRolesAndSpecialtiesWithoutLosingEarlierAwards() {
        let data = SwiftDataManager.inMemoryForTesting()
        var card = data.athleteCard(for: student)
        card.emblems = PlayerArchetype.allCases
        card.achievements = [.footwork, .vision, .pickpocket, .chemistry]
        card.awardDates = ["vision": day, "shooter": day.addingTimeInterval(1),
                           "chemistry": day.addingTimeInterval(2), "defender": day.addingTimeInterval(3)]
        XCTAssertEqual(Array(card.rackEmblems.prefix(4)), [.defender, .chemistry, .shooter, .vision])
        XCTAssertEqual(Array(card.rackEmblems.dropFirst(4)), [.pointGuard, .playmaker, .finisher,
                                                               .rebounder, .allRounder, .footwork, .pickpocket])
        card.emblems = []
        card.achievements = []
        XCTAssertTrue(card.rackEmblems.isEmpty)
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

    func testRatingMilestonesRequireAttendanceAndPersistAfterRegression() throws {
        var skills = SkillsEvaluation()
        for axis in [DrillAttribute.footwork, .gameIQ, .ballHandling] { skills.setRating(10, for: axis) }
        let sessions = (0..<100).map { session(-$0) }
        for (count, expected) in [(0, BadgeTier.bronze), (9, .bronze), (10, .silver), (29, .silver),
                                  (30, .gold), (99, .gold), (100, .legendary)] {
            let rack = try shelf(Array(sessions.prefix(count)) + Array(sessions.prefix(count)), skills)
            for badge in [RackBadge.footwork, .vision, .pointGuard] {
                XCTAssertEqual(rack.tier(for: badge), expected)
            }
        }
        skills.setRating(9, for: .footwork)
        let gold = try shelf(sessions, skills)
        XCTAssertEqual(gold.tier(for: .footwork), .gold)
        skills.badgeStamps = gold.stamps
        skills.setRating(1, for: .footwork)
        let saved = try JSONDecoder().decode(SkillsEvaluation.self, from: JSONEncoder().encode(skills))
        XCTAssertEqual(try shelf([], saved).tier(for: .footwork), .gold)
    }

    func testGameMilestonesCountDistinctQualifyingGames() throws {
        var s = session()
        let mate = UUID(), team = UUID()
        for n in 1...50 {
            var game = SessionGame(sessionId: s.id, status: .completed)
            game.playerStats = [.init(playerId: id, gameId: game.id, teamId: team, steals: 3)]
            for _ in 0..<2 {
                game.baskets.append(GameBasket(scorerId: mate, assisterId: id, points: 2, teamId: team))
                game.baskets.append(GameBasket(scorerId: id, assisterId: mate, points: 2, teamId: team))
            }
            s.games.append(game)
            if [4, 5, 14, 15, 49, 50].contains(n) {
                let rack = try shelf([s, s])
                let expected: BadgeTier = n < 5 ? .bronze : n < 15 ? .silver : n < 50 ? .gold : .legendary
                for badge in [RackBadge.pickpocket, .defender, .chemistry] {
                    XCTAssertEqual(rack.tier(for: badge), expected)
                }
                XCTAssertEqual(rack.stamps["pickpocket"]?.gameID, s.games.first?.id)
            }
        }
    }

    func testAllRounderNeedsSixLegendaryRoles() throws {
        var skills = SkillsEvaluation()
        let roles = PlayerArchetype.allCases.filter { $0 != .allRounder }
        skills.earnedBadges = Set(roles)
        for (index, role) in roles.enumerated() {
            let badge = try XCTUnwrap(RackBadge(rawValue: role.rawValue))
            for level in BadgeTier.allCases { skills.badgeStamps[level.key(badge)] = BadgeStamp(date: day) }
            let expected: BadgeTier = index < 3 ? .bronze : index == 3 ? .silver : index == 4 ? .gold : .legendary
            XCTAssertEqual(try shelf([], skills).tier(for: .allRounder), expected)
        }
    }

    func testQualifyingGameBoundaries() {
        var line = GameLedger.Line(playerId: id, teamId: UUID(), gameId: UUID(), sessionId: UUID(),
                                   programId: program, date: day)
        line.attempts = 4
        line.made = 4
        XCTAssertFalse(RackBadge.shooter.qualifies(line))
        line.attempts = 20
        line.made = 10
        line.assists = 2
        line.baskets = 3.5
        line.rebounds = 3
        line.blocks = 1
        let badges: [RackBadge] = [.shooter, .playmaker, .finisher, .rebounder, .defender]
        for badge in badges { XCTAssertFalse(badge.qualifies(line)) }
        line.made = 11
        line.assists = 3
        line.baskets = 4
        line.rebounds = 4
        line.steals = 1
        for badge in badges { XCTAssertTrue(badge.qualifies(line)) }
    }
}
