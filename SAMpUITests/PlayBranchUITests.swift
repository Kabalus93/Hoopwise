import XCTest

/// "Wrinkle / Variation from here" in the step editor's steps panel (11 Dec
/// 2026): the drafts are saved, a new part starts where the step on screen
/// leaves everyone, and the editor opens on it. iPad (board layout).
final class PlayBranchUITests: XCTestCase {

    func testAWrinkleStartsFromTheStepOnScreen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_SHOT"] = "plays"
        app.launchEnvironment["HOOPWISE_PLAYS_OPEN"] = "editor"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()

        let steps = app.buttons["plays.editor.steps"].firstMatch
        guard app.buttons["plays.editor.tool.move"].firstMatch.waitForExistence(timeout: 30), steps.exists else {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
            throw XCTSkip("No board layout: this destination is compact width")
        }
        steps.tap()
        let branch = app.buttons["plays.editor.branch"].firstMatch
        XCTAssertTrue(branch.waitForExistence(timeout: 3), "no branch menu in the steps panel")
        branch.tap()
        let wrinkle = app.buttons["plays.editor.branch.wrinkle"].firstMatch
        XCTAssertTrue(wrinkle.waitForExistence(timeout: 3))
        wrinkle.tap()

        let name = app.alerts.textFields.firstMatch
        if !name.waitForExistence(timeout: 4) {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
            print("TREE", app.debugDescription)
            XCTFail("no name field"); return
        }
        let letters = Array("abcdefghij")
        let title = "Wrinkle" + String((Int(Date().timeIntervalSince1970) % 100_000).description.map { letters[Int(String($0))!] })
        name.tap()
        sleep(1)
        name.typeText(title)
        XCTAssertEqual(name.value as? String, title, "the name was not typed whole")
        app.alerts.buttons["Create"].firstMatch.tap()

        // The editor is now the new part's: one step.
        let newSteps = app.buttons["plays.editor.steps"].firstMatch
        XCTAssertTrue(newSteps.waitForExistence(timeout: 6))
        let label = NSPredicate(format: "label == %@", "Step 1 of 1")
        expectation(for: label, evaluatedWith: newSteps)
        waitForExpectations(timeout: 6)
        XCTAssertTrue(app.otherElements["Drawing of step 1"].firstMatch.exists)
        app.buttons["Done"].firstMatch.tap()
        // The gallery opens the editor from the concept's step screen; the
        // play page, one Back away, lists the parts.
        sleep(1)
        let back = app.buttons["BackButton"].firstMatch
        if back.exists { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }

        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        var tries = 0
        while !row.waitForExistence(timeout: 2) && tries < 6 {
            app.swipeUp(); tries += 1
        }
        if !row.exists {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        }
        XCTAssertTrue(row.exists, "the wrinkle is not on the play page")
    }
}
