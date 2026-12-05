import XCTest

/// Profile → Coaching → Rating preset (5 Dec 2026, phase 4), on the demo
/// class: picking another preset previews who changes level before anything
/// is switched; "Use …" switches the organization; the pages follow.
final class RatingPresetUITests: XCTestCase {

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testSwitchingShowsThePreviewFirstAndThenSwitches() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "ratingPreset"
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()

        let balanced = element(app, "ratingPreset.balanced")
        XCTAssertTrue(balanced.waitForExistence(timeout: 30))
        // Put the demo store on Balanced first (an earlier run may have left another).
        if !balanced.label.contains("IN USE") {
            balanced.tap()
            element(app, "ratingPreset.use").tap()
        }
        XCTAssertTrue(balanced.label.contains("IN USE"), balanced.label)
        XCTAssertFalse(element(app, "ratingPreset.use").exists, "nothing to switch while the one in use is chosen")
        attach(app, "presets")

        // Pick Evidence-led: the preview comes before the switch.
        let led = element(app, "ratingPreset.evidenceLed")
        led.tap()
        let use = element(app, "ratingPreset.use")
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "ratingPreset.change").waitForExistence(timeout: 10)
                      || element(app, "ratingPreset.noChange").exists, "who changes level, or that nobody does")
        XCTAssertTrue(balanced.label.contains("IN USE"), "not switched yet")
        attach(app, "preview")

        use.tap()
        XCTAssertTrue(led.label.contains("IN USE"), led.label)
        XCTAssertFalse(use.exists)
        attach(app, "switched")

        // The page says what the data is.
        let games = element(app, "ratingPreset.source.games")
        for _ in 0..<4 where !(games.exists && games.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(games.exists, "what the data is")
        attach(app, "data")
        for _ in 0..<6 where !(balanced.exists && balanced.isHittable) { app.swipeDown(velocity: .slow) }

        // Back to Balanced, so the demo store is left as it was.
        balanced.tap()
        element(app, "ratingPreset.use").tap()
        XCTAssertTrue(balanced.label.contains("IN USE"))
    }
}
