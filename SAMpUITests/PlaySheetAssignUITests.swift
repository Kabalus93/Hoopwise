import XCTest

/// The export page (8 Dec 2026, Luther): any athlete or coach can be put on a
/// number — picked from a list arranged by name, class or coach, with a search
/// that finds a pinyin name typed without tones or spaces.
final class PlaySheetAssignUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testAnAthleteIsFoundWithoutTonesAndStandsAtANumber() throws {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchEnvironment["HOOPWISE_SHOT"] = "playSheet"
        app.launchEnvironment["HOOPWISE_PLAYSHEET_HUB"] = "1"
        // (No launch argument for the arrangement: an argument pins the
        // setting and the switch would then change nothing.)
        app.launchArguments += ["-app_language", "en"]
        app.launch()

        let one = element(app, "playSheet.assign.1")
        XCTAssertTrue(one.waitForExistence(timeout: 25), "no row for number 1 on the export page")
        // Left by an earlier run.
        let clear = element(app, "playSheet.assign.clear.1")
        if clear.exists { clear.tap() }
        XCTAssertFalse(element(app, "playSheet.kind").exists, "nobody on a number: no sheet for a player yet")

        one.tap()
        let arrangement = element(app, "playPerson.arrangement")
        XCTAssertTrue(arrangement.waitForExistence(timeout: 5), "no picker")
        let rows = app.descendants(matching: .any).matching(identifier: "playPerson.row")
        guard rows.firstMatch.waitForExistence(timeout: 5) else {
            throw XCTSkip("the demo store has no athlete or coach")
        }
        arrangement.buttons["By class"].tap()
        XCTAssertTrue(arrangement.buttons["By class"].isSelected)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3), "By class lists people")
        attach(app, "by-class")
        arrangement.buttons["By coach"].tap()
        XCTAssertTrue(arrangement.buttons["By coach"].isSelected)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3), "By coach lists people")
        attach(app, "by-coach")
        arrangement.buttons["By name"].tap()
        XCTAssertTrue(arrangement.buttons["By name"].isSelected)

        // The sample season's "Chén Yǔ Tóng", typed plain and in one piece.
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3), "no search bar")
        field.tap()
        field.typeText("chenyutong")
        guard rows.firstMatch.waitForExistence(timeout: 3) else {
            throw XCTSkip("no Chén Yǔ Tóng in this demo store (the sample season is on the iPad mini)")
        }
        XCTAssertEqual(rows.count, 1, "one athlete answers to chenyutong")
        XCTAssertTrue(rows.firstMatch.label.contains("Chén"), "found without tones or spaces: \(rows.firstMatch.label)")
        attach(app, "search")
        rows.firstMatch.tap()

        XCTAssertTrue(clear.waitForExistence(timeout: 5), "number 1 has someone on it")
        XCTAssertTrue(one.label.contains("Chén"), "the row names who stands at 1: \(one.label)")
        XCTAssertTrue(element(app, "playSheet.kind").waitForExistence(timeout: 3), "a sheet can now be made for that player")
        sleep(1)
        attach(app, "assigned")

        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 2), "back to the plain number")
    }
}
