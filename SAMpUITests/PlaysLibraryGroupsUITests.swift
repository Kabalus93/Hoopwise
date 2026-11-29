import XCTest

/// Hub → Plays is arranged by what a play does (29 Nov 2026, Luther: "make
/// play in the hub easier to navigate. arrange plays by what they do").
/// Two halves, Offense and Defense, chosen from ONE dropdown (30 Nov 2026).
/// A demo library of well-known plays filed the OLD way (HOOPWISE_DEMO_PLAYS)
/// must land on the right shelves; the dropdown shows one group; a play moves
/// with Move to; a search covers every group. Isolated demo store.
final class PlaysLibraryGroupsUITests: XCTestCase {

    private func launch(_ demo: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_DEMO_PLAYS"] = demo
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        let hub = app.buttons["Hub"].firstMatch
        XCTAssertTrue(hub.waitForExistence(timeout: 30))
        hub.tap()
        let plays = app.buttons["hub.plays"].firstMatch
        XCTAssertTrue(plays.waitForExistence(timeout: 10))
        plays.tap()
        return app
    }

    /// Opens the dropdown and picks a choice by its words.
    private func pick(_ title: String, in app: XCUIApplication) {
        let filter = app.buttons["plays.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 15), "the dropdown button is not there")
        filter.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(title) is not in the dropdown")
        item.tap()
    }

    override func tearDown() {
        // Take the demo library out again.
        let app = launch("clear")
        _ = app.buttons["plays.filter"].firstMatch.waitForExistence(timeout: 10)
        app.terminate()
    }

    func testGroupsShowOnePurposeAtATime() {
        continueAfterFailure = false
        let app = launch("1")

        // All shows both halves under their names.
        XCTAssertTrue(app.buttons["plays.side.header.offense"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["plays.side.header.defense"].exists, "an empty defense half is shown")

        pick("Actions", in: app)
        // Filed under "Half court" before; their names say what they do.
        for name in ["Spain pick-and-roll", "Hammer", "Chicago", "Ram"] {
            XCTAssertTrue(app.buttons["plays.row.\(name)"].firstMatch.waitForExistence(timeout: 5), "\(name) is not an action")
        }
        XCTAssertFalse(app.buttons["plays.row.Flex"].exists, "a continuity offense is among the actions")
        XCTAssertFalse(app.buttons["plays.row.Zipper"].exists, "a trigger is among the actions")

        pick("Triggers", in: app)
        XCTAssertTrue(app.buttons["plays.row.Zipper"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["plays.row.Iverson"].firstMatch.exists)
        XCTAssertFalse(app.buttons["plays.row.Hammer"].exists)

        // A group with nothing in it says so and offers a new play there.
        pick("All defense", in: app)
        XCTAssertTrue(app.staticTexts["No plays here yet"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["plays.group.empty.new"].firstMatch.tap()
        let picker = app.buttons["plays.kindPicker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "New play did not open")
        XCTAssertTrue(picker.label.contains("Man-to-man defense"), "a new play does not start in the group on screen: \(picker.label)")
        app.buttons["Cancel"].firstMatch.tap()
    }

    func testAPlayMovesAndASearchCoversEveryGroup() {
        continueAfterFailure = false
        let app = launch("1")

        pick("Triggers", in: app)
        let zipper = app.buttons["plays.row.Zipper"].firstMatch
        XCTAssertTrue(zipper.waitForExistence(timeout: 5))
        zipper.press(forDuration: 1.0)
        let moveTo = app.buttons["Move to"].firstMatch
        XCTAssertTrue(moveTo.waitForExistence(timeout: 5), "holding a play does not offer Move to")
        moveTo.tap()
        let action = app.buttons["Action"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
        XCTAssertTrue(app.staticTexts["Moved to Action"].firstMatch.waitForExistence(timeout: 5), "no word that it moved")
        XCTAssertFalse(app.buttons["plays.row.Zipper"].waitForExistence(timeout: 1), "the play is still among the triggers")
        // It is among the actions now; Move to brings it back (the toast's
        // Undo lasts 8 s — too short for a slow simulator's taps).
        pick("Actions", in: app)
        let moved = app.buttons["plays.row.Zipper"].firstMatch
        XCTAssertTrue(moved.waitForExistence(timeout: 5), "the play is not among the actions")
        moved.press(forDuration: 1.0)
        app.buttons["Move to"].firstMatch.tap()
        let trigger = app.buttons["Trigger"].firstMatch
        XCTAssertTrue(trigger.waitForExistence(timeout: 5))
        trigger.tap()
        pick("Triggers", in: app)
        XCTAssertTrue(app.buttons["plays.row.Zipper"].firstMatch.waitForExistence(timeout: 5), "it did not move back")

        // A search looks in every group, whatever group is on screen.
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("flex")
        XCTAssertTrue(app.buttons["plays.row.Flex"].firstMatch.waitForExistence(timeout: 5), "the search stayed inside the group")
        XCTAssertFalse(app.buttons["plays.row.Zipper"].exists)
    }
}
