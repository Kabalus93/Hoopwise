import XCTest

/// The Games tab's analytics (HOOPWISE_SHOT=gameStats, rewritten 29 Nov 2026):
/// one window, a few findings, each with something to do — never a wall of numbers.
final class GameStatsUITests: XCTestCase {

    func testAnalyticsAreFewAndActionable() {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "gameStats"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["ANALYTICS"].waitForExistence(timeout: 30))
        let findings = app.descendants(matching: .any).matching(identifier: "games.analytics.finding")
        let waiting = app.descendants(matching: .any)["games.analytics.waiting"].firstMatch
        XCTAssertTrue(findings.count > 0 || waiting.exists)
        XCTAssertLessThanOrEqual(findings.count, 4)
        XCTAssertFalse(app.staticTexts["THE NUMBERS"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "analytics"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
