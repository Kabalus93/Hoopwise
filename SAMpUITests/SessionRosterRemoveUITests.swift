import XCTest

/// Taking an athlete off ONE session (4 Dec 2026, Luther: "unticking a student
/// within a session and it did not do a thing"). Everyone is marked present
/// first, so the athlete taken off has a mark — the case that used to stay on
/// the list. Runs in the isolated demo store (HOOPWISE_SHOT=sessionPage) and
/// puts the class roster back afterwards.
final class SessionRosterRemoveUITests: XCTestCase {

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_SHOT"] = "sessionPage"
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        return app
    }

    private func controls(_ app: XCUIApplication) -> XCUIElementQuery {
        app.segmentedControls.matching(identifier: "attendanceControl")
    }

    private func openManageStudents(_ app: XCUIApplication) {
        app.buttons["session.more"].tap()
        let item = app.buttons["session.manageStudents"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        XCTAssertTrue(app.buttons["sessionRoster.done"].waitForExistence(timeout: 5))
    }

    private func waitForCount(_ n: Int, _ app: XCUIApplication) -> Bool {
        let exp = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", n), object: controls(app))
        return XCTWaiter().wait(for: [exp], timeout: 8) == .completed
    }

    func testUntickingAMarkedAthleteTakesThemOffThisSession() {
        continueAfterFailure = false
        var app = launch()
        if !controls(app).firstMatch.waitForExistence(timeout: 30) {
            // The first launch of a run sometimes comes up without its environment.
            app.terminate(); app = launch()
            XCTAssertTrue(controls(app).firstMatch.waitForExistence(timeout: 30))
        }
        let start = controls(app).count

        // Make sure two are on the session (ticking adds — no question).
        openManageStudents(app)
        let unticked = app.buttons.matching(NSPredicate(format: "identifier == 'sessionRoster.row' AND isSelected == false"))
        if start < 2, unticked.firstMatch.waitForExistence(timeout: 3) {
            unticked.firstMatch.tap()
            app.buttons["sessionRoster.done"].tap()
            XCTAssertTrue(waitForCount(start + 1, app), "the ticked athlete joins this session")
        } else {
            app.buttons["Cancel"].firstMatch.tap()
        }
        let count = controls(app).count
        XCTAssertGreaterThan(count, 1)

        // Everyone present, so the athlete taken off has a mark.
        app.buttons["session.more"].tap()
        XCTAssertTrue(app.buttons["attendance.allPresent"].waitForExistence(timeout: 5))
        let allPresent = app.buttons["attendance.allPresent"]
        if allPresent.isEnabled {
            allPresent.tap()
            let confirmAll = app.buttons["Mark all present"].firstMatch
            if confirmAll.waitForExistence(timeout: 3) { confirmAll.tap() }
        } else {
            // Everyone is already present (an earlier run): close the menu.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap()
        }
        sleep(2)

        // Untick one who is on the session.
        openManageStudents(app)
        let selected = app.buttons.matching(NSPredicate(format: "identifier == 'sessionRoster.row' AND isSelected == true"))
        XCTAssertEqual(selected.count, count, "the sheet opens on who is expected")
        selected.firstMatch.tap()
        app.buttons["sessionRoster.done"].tap()
        let remove = app.buttons["sessionRoster.confirmRemove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "taking someone off asks first")
        remove.tap()
        XCTAssertTrue(waitForCount(count - 1, app), "the marked athlete leaves this session's list")

        // Put the class roster back.
        openManageStudents(app)
        let reset = app.buttons["sessionRoster.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        if reset.isEnabled {
            reset.tap()
            app.buttons["sessionRoster.done"].tap()
            let again = app.buttons["sessionRoster.confirmRemove"].firstMatch
            if again.waitForExistence(timeout: 3) { again.tap() }
        } else {
            app.buttons["Cancel"].firstMatch.tap()
        }
        app.terminate()
    }
}
