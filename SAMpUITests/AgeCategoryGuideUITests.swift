import XCTest

/// Hub → Age categories (2 Dec 2026): the Hub tile opens the list; an age
/// category opens with its Guide — a track's pathway, a phase's blocks and a
/// rung's slot. Read-only, no cleanup needed. iPad mini (demo store).
final class AgeCategoryGuideUITests: XCTestCase {

    private func launch(_ shot: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_SHOT"] = shot
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        return app
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    func testTheHubTileOpensTheAgeCategories() {
        continueAfterFailure = false
        let app = launch("hub")
        let tile = app.buttons["hub.ages"]
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "the Hub has an Age categories tile")
        if !tile.isHittable { app.swipeUp() }
        keep(app, "hub")
        tile.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "ages.row").firstMatch.waitForExistence(timeout: 5))
        keep(app, "ages")
    }

    func testAnAgeCategoryOpensItsGuide() {
        continueAfterFailure = false
        let app = launch("ageCategories")
        let u10 = app.buttons.matching(identifier: "ages.row")
            .matching(NSPredicate(format: "label CONTAINS 'Under 10'")).firstMatch
        XCTAssertTrue(u10.waitForExistence(timeout: 20), "the demo store has an Under 10 category")
        u10.tap()
        let track = app.buttons["ageCategory.track.C"]
        XCTAssertTrue(track.waitForExistence(timeout: 5), "U10 shows its C pathway")
        keep(app, "category")
        track.tap()
        let phase = app.buttons["guidePathway.phase.1"]
        XCTAssertTrue(phase.waitForExistence(timeout: 5))
        keep(app, "pathway")
        phase.tap()
        XCTAssertTrue(app.buttons["guidePhase.sheet"].waitForExistence(timeout: 5))
        keep(app, "phase")
        let rung = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Passing and receiving 1'")).firstMatch
        XCTAssertTrue(rung.waitForExistence(timeout: 5))
        rung.tap()
        XCTAssertTrue(app.otherElements["guideRung.screen"].waitForExistence(timeout: 5)
                      || app.collectionViews["guideRung.screen"].waitForExistence(timeout: 2))
        keep(app, "rung")
    }
}
