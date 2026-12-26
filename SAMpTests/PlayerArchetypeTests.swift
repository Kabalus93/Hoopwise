import XCTest
@testable import Hoopwise

/// Player badges (Models/PlayerArchetype.swift, 8 Dec 2026): which badge the
/// blended skills give, the coach's pick, and how a team split spreads them.
final class PlayerArchetypeTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

    private func skills(_ values: [DrillAttribute: Double], reboundDistance: Double? = nil) -> [DrillAttribute: SkillBlend.Skill] {
        var out: [DrillAttribute: SkillBlend.Skill] = [:]
        for (axis, value) in values {
            var signals: [SkillBlend.Signal] = []
            if axis == .defense, let reboundDistance {
                signals.append(SkillBlend.Signal(source: .games, measure: .game(.rebounds, .perGame), value: 4, classAverage: 2,
                                                 distance: reboundDistance, count: 5, unit: .games, sample: 30))
            }
            out[axis] = SkillBlend.Skill(rating: Int(value.rounded()), signals: signals, evidence: nil, weight: 0, sample: 0, value: value)
        }
        return out
    }

    private func flat(_ value: Double, _ changes: [DrillAttribute: Double] = [:]) -> [DrillAttribute: Double] {
        var out = Dictionary(uniqueKeysWithValues: DrillAttribute.allCases.map { ($0, value) })
        for (axis, v) in changes { out[axis] = v }
        return out
    }

    func testTheBadgeIsTheTraitFurthestAboveTheirOwnAverage() {
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.ballHandling: 8]))), .pointGuard)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.shooting: 7]))), .shooter)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.finishing: 7]))), .finisher)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.defense: 7]))), .defender)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.passing: 7, .playmaking: 8, .gameIQ: 7]))), .playmaker)
        // A weaker player has an identity too: it is their own best trait.
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(3, [.shooting: 5]))), .shooter)
    }

    func testAnEvenPlayerIsTheAllRounder() {
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(6))), .allRounder)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(6, [.shooting: 6.3]))), .allRounder, "under half a point is not standing out")
    }

    func testReboundsWellAboveTheClassMakeARebounder() {
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5), reboundDistance: 1.5)), .rebounder)
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5), reboundDistance: 0.5)), .allRounder, "a little above the class is not enough")
        // A skill further above their own average than the rebounds are above the class wins.
        XCTAssertEqual(PlayerBadges.automatic(skills: skills(flat(5, [.shooting: 8]), reboundDistance: 1.0)), .shooter)
    }

    func testFewerThanFourRatedSkillsGiveNoBadge() {
        XCTAssertNil(PlayerBadges.automatic(skills: skills([.shooting: 8, .passing: 5, .defense: 5])))
        XCTAssertNil(PlayerBadges.automatic(skills: [:]))
    }

    func testTheCoachsPickWinsAndIsKept() throws {
        var evaluation = SkillsEvaluation()
        for axis in DrillAttribute.allCases { evaluation.setRating(5, for: axis) }
        XCTAssertFalse(String(data: try JSONEncoder().encode(evaluation), encoding: .utf8)!.contains("badge"),
                       "nothing is written until the coach picks")
        evaluation.badge = PlayerArchetype.defender.rawValue
        let back = try JSONDecoder().decode(SkillsEvaluation.self, from: JSONEncoder().encode(evaluation))
        XCTAssertEqual(back.badge, "defender")

        var program = Program(id: id(900), name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = [id(1), id(2)]
        var one = Student(id: id(1), name: "A"), two = Student(id: id(2), name: "B")
        one.programId = program.id; two.programId = program.id
        var blend = SkillBlend.ClassBlend()
        blend.athletes[id(1)] = skills(flat(5, [.shooting: 8]))
        blend.athletes[id(2)] = skills(flat(5, [.shooting: 8]))
        let badges = PlayerBadges.build(students: [one, two], programs: [program],
                                        evaluations: [id(1): evaluation], blends: [program.id: blend])
        XCTAssertEqual(badges[id(1)], .defender, "picked")
        XCTAssertEqual(badges[id(2)], .shooter, "from the data")
    }

    // MARK: Splitting teams

    func testASplitSpreadsThePointGuards() {
        // Four players of the same strength; 1 and 2 are the point guards.
        // The plain snake draft puts 1 with 4 and 2 with 3 or 1 with 2 —
        // with badges the two never share a team.
        let players = (1...4).map(id)
        var profiles: [UUID: TeamBalance.Profile] = [:]
        for p in players {
            var profile = TeamBalance.Profile(id: p)
            profile.strength = 0.5; profile.known = true
            for axis in DrillAttribute.allCases { profile.axes[axis] = 0.5 }
            profiles[p] = profile
        }
        let badges: [UUID: PlayerArchetype] = [id(1): .pointGuard, id(2): .pointGuard, id(3): .shooter, id(4): .shooter]
        // Start from the worst case by hand: both guards together costs.
        XCTAssertEqual(TeamBalance.badgeCost([[id(1), id(2)], [id(3), id(4)]], badges: badges), 2 * 1.0 + 2 * 0.6, accuracy: 0.0001)
        XCTAssertEqual(TeamBalance.badgeCost([[id(1), id(3)], [id(2), id(4)]], badges: badges), 0, accuracy: 0.0001)
        let split = TeamBalance.balanced(players: players, teamCount: 2, profiles: profiles, badges: badges)
        for team in split {
            XCTAssertEqual(team.filter { badges[$0] == .pointGuard }.count, 1)
            XCTAssertEqual(team.filter { badges[$0] == .shooter }.count, 1)
        }
        // Three guards over two teams: two and one cannot be helped, and costs nothing.
        let three: [UUID: PlayerArchetype] = [id(1): .pointGuard, id(2): .pointGuard, id(3): .pointGuard]
        XCTAssertEqual(TeamBalance.badgeCost([[id(1), id(2)], [id(3), id(4)]], badges: three), 0, accuracy: 0.0001)
        // No badges, no cost: a split without them is as before.
        XCTAssertEqual(TeamBalance.badgeCost([[id(1), id(2)], [id(3), id(4)]], badges: [:]), 0)
    }

    func testTheVerdictNamesATeamWithoutAKeyBadge() {
        let gaps = PlayerBadges.gaps([[.pointGuard, .pointGuard, .shooter], [.shooter, .defender]])
        XCTAssertEqual(gaps.count, 1)
        XCTAssertEqual(gaps.first?.archetype, .pointGuard)
        XCTAssertEqual(gaps.first?.without, 1); XCTAssertEqual(gaps.first?.holder, 0); XCTAssertEqual(gaps.first?.count, 2)
        XCTAssertTrue(PlayerBadges.gaps([[.pointGuard, .shooter], [.pointGuard, .shooter]]).isEmpty)
        XCTAssertTrue(PlayerBadges.gaps([[.pointGuard], [.defender]]).isEmpty, "one guard in the whole game cannot be shared")
    }

    func testEveryBadgeHasItsArtAndWords() {
        for badge in PlayerArchetype.allCases {
            XCTAssertNotNil(UIImage(named: badge.artName), badge.artName)
            for zh in [false, true] {
                XCTAssertFalse(badge.title(chinese: zh).isEmpty); XCTAssertFalse(badge.animal(chinese: zh).isEmpty)
                XCTAssertFalse(badge.why(chinese: zh).isEmpty); XCTAssertFalse(badge.basis(chinese: zh).isEmpty)
            }
        }
    }
}

extension PlayerArchetypeTests {
    func testAchievementThresholdsLeadersAndPrestige() throws {
        let peers: [[PlayerArchetype: Double]] = [[.shooter: 0.6], [.shooter: 0.5]]
        XCTAssertTrue(BadgeShelf.award(scores: [.shooter: 0.74], peers: peers, previous: []).earned.isEmpty)
        XCTAssertTrue(BadgeShelf.award(scores: [.shooter: 0.8], peers: peers + [[.shooter: 0.8]], previous: []).earned.isEmpty)
        let pair = BadgeShelf.award(scores: [.finisher: 1, .defender: 1.1], peers: [], previous: [])
        XCTAssertEqual(pair.earned, [.finisher, .defender])
        let trio = BadgeShelf.award(scores: [.shooter: 0.8], peers: peers, previous: pair.earned)
        XCTAssertEqual(trio.ordered.first, .allRounder)
        var record = SkillsEvaluation()
        record.earnedBadges = trio.earned
        let saved = try JSONDecoder().decode(SkillsEvaluation.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(saved.earnedBadges, [.finisher, .defender, .shooter, .allRounder])
    }
}
