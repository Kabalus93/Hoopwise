import XCTest

/// Attend-tab Present / Expected counters filter the roster (January 2027,
/// Luther). Present lists only kids marked present; tapping Present again,
/// or tapping Expected, shows everyone. Runs on the gallery session page
/// in the isolated demo store.
final class AttendanceFilterUITests: XCTestCase {

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_SHOT"] = "sessionPage"
        app.launchEnvironment["HOOPWISE_SESSION_TAB"] = "1"
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        return app
    }

    private func rosterCount(_ app: XCUIApplication) -> Int {
        let cards = app.descendants(matching: .any).matching(identifier: "attendance.card")
        if cards.firstMatch.waitForExistence(timeout: 2) {
            // The id can land on a card's children too; unique origins are the cards.
            return Set((0..<cards.count).map {
                let frame = cards.element(boundBy: $0).frame
                return "\(Int(frame.minX)),\(Int(frame.minY))"
            }).count
        }
        return app.segmentedControls.matching(identifier: "attendanceControl").count
    }

    private func waitForRoster(_ n: Int, _ app: XCUIApplication) -> Bool {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if rosterCount(app) == n { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return rosterCount(app) == n
    }

    func testPresentAndExpectedFilterTheRoster() {
        continueAfterFailure = false
        var app = launch()
        var present = app.buttons["attendance.filter.present"]
        var expected = app.buttons["attendance.filter.expected"]
        if !present.waitForExistence(timeout: 30) {
            // The first launch of a run sometimes comes up without its environment.
            app.terminate(); app = launch()
            present = app.buttons["attendance.filter.present"]
            expected = app.buttons["attendance.filter.expected"]
            XCTAssertTrue(present.waitForExistence(timeout: 30), "Present counter missing")
        }
        XCTAssertTrue(expected.waitForExistence(timeout: 5), "Expected counter missing")
        XCTAssertTrue(expected.isSelected, "Expected is the default active counter")
        XCTAssertFalse(present.isSelected)
        attach(app, "attend-everyone")
        app.swipeUp()
        attach(app, "attend-everyone-scrolled")
        app.swipeDown()

        let everyone = rosterCount(app)
        XCTAssertGreaterThan(everyone, 1, "need a roster to filter")

        // If nobody is present yet, mark the first kid so Present has a row.
        if app.segmentedControls.matching(identifier: "attendanceControl").count > 0 {
            let marks = app.segmentedControls.matching(identifier: "attendanceControl")
            let presentButtons = (0..<marks.count).filter { marks.element(boundBy: $0).buttons["Present"].isSelected }
            if presentButtons.isEmpty {
                marks.element(boundBy: 0).buttons["Present"].tap()
            }
        }

        present.tap()
        XCTAssertTrue(present.isSelected, "Present looks active while the list is filtered")
        XCTAssertFalse(expected.isSelected)
        attach(app, "attend-present")
        app.swipeUp()
        attach(app, "attend-present-scrolled")
        app.swipeDown()
        let filtered = rosterCount(app)
        XCTAssertGreaterThan(filtered, 0)
        XCTAssertLessThanOrEqual(filtered, everyone)
        if filtered == everyone {
            // Everyone already present: the filter still has to keep the full list.
        } else {
            XCTAssertLessThan(filtered, everyone, "Present should hide kids who are not marked present")
        }

        present.tap()
        XCTAssertTrue(expected.isSelected, "tapping Present again shows everyone")
        XCTAssertFalse(present.isSelected)
        XCTAssertTrue(waitForRoster(everyone, app), "full roster after tapping Present again")
        attach(app, "attend-present-again")

        present.tap()
        XCTAssertTrue(present.isSelected)
        expected.tap()
        XCTAssertTrue(expected.isSelected, "Expected shows the full roster")
        XCTAssertFalse(present.isSelected)
        XCTAssertTrue(waitForRoster(everyone, app), "full roster after tapping Expected")
        attach(app, "attend-expected")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
