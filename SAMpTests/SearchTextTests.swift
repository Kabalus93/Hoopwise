import XCTest
@testable import Hoopwise

/// A name is found however it is typed (Luther, 8 Dec 2026: "search bars
/// should ignore the tones and spaces when searching for Pinyin names —
/// writing qidong should still show Qí Dōng Dōng").
@MainActor
final class SearchTextTests: XCTestCase {

    func testAPinyinNameIsFoundWithoutTonesOrSpaces() {
        let index = NameIndex(name: "Qí Dōng Dōng", secondary: "齐东东")
        for typed in ["qidong", "QiDong", "qi dong", "qídōng", "Qí Dōng", "qidongdong", "dongdong", "齐东", "qdd", "  qidong "] {
            XCTAssertTrue(index.matches(typed), "\(typed) should find Qí Dōng Dōng")
        }
        XCTAssertFalse(index.matches("qidang"))
        XCTAssertFalse(index.matches("liu"))
    }

    func testAHanziOnlyNameIsFoundByItsPinyinInOnePiece() {
        let index = NameIndex(name: "蔡一铭", secondary: nil)
        XCTAssertTrue(index.matches("caiyiming"))
        XCTAssertTrue(index.matches("cai yi"))
        XCTAssertTrue(index.matches("cym"))
    }

    func testALatinNameIsUnchanged() {
        let index = NameIndex(name: "Noah O'Neil-Davis", secondary: nil)
        XCTAssertTrue(index.matches("noah"))
        XCTAssertTrue(index.matches("oneil"))
        XCTAssertTrue(index.matches("neil davis"))
        XCTAssertFalse(index.matches("nora"))
    }

    func testAthletesAndCoachesAnswerTheSameWay() {
        let athlete = Student(name: "Liú Chén Lín", chineseName: "刘晨林")
        XCTAssertTrue(athlete.matchesSearch("liuchen"))
        XCTAssertTrue(athlete.matchesSearch("chenlin"))
        let coach = StaffCoach(name: "Zhōu Ān Nà", chineseName: "周安娜")
        XCTAssertTrue(coach.matchesSearch("zhouanna"))
        XCTAssertTrue(coach.matchesSearch(""), "nothing typed hides nobody")
    }

    func testTextThatHoldsANameFollowsTheSameRule() {
        XCTAssertTrue(SearchText.matches("Private · Qí Dōng Dōng", "qidong"))
        XCTAssertTrue(SearchText.matches("Private · Qí Dōng Dōng", "private qi"))
        XCTAssertTrue(SearchText.matches("U10 Development", "u10dev"))
        XCTAssertFalse(SearchText.matches("U10 Development", "u12"))
        XCTAssertEqual(SearchText.compact("Qí Dōng-Dōng 3"), "qidongdong3")
    }

    /// The export page: one person stands at one number.
    func testAPersonStandsAtOneNumberOnASheet() {
        let a = UUID(), b = UUID()
        var assigned = PlaySheetAssignments.assigning(a, to: 1, in: [:])
        assigned = PlaySheetAssignments.assigning(b, to: 2, in: assigned)
        XCTAssertEqual(assigned, [1: a, 2: b])
        assigned = PlaySheetAssignments.assigning(a, to: 2, in: assigned)
        XCTAssertEqual(assigned, [2: a], "moved to 2: they leave 1, and 2's player gives way")
        assigned = PlaySheetAssignments.assigning(nil, to: 2, in: assigned)
        XCTAssertTrue(assigned.isEmpty)

        let key = "test-\(UUID().uuidString)"
        PlaySheetAssignments.store([3: a], play: key, team: nil)
        XCTAssertEqual(PlaySheetAssignments.stored(play: key, team: nil), [3: a])
        XCTAssertTrue(PlaySheetAssignments.stored(play: key, team: UUID()).isEmpty, "a team keeps its own")
        PlaySheetAssignments.store([:], play: key, team: nil)
        XCTAssertTrue(PlaySheetAssignments.stored(play: key, team: nil).isEmpty)
    }
}
