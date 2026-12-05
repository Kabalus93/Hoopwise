import XCTest

/// The Games tab's window (HOOPWISE_SHOT=gameStats): THIS SESSION only since
/// 5 Dec 2026 — each player's numbers against their usual, never a class-wide
/// finding.
final class GameStatsUITests: XCTestCase {

    func testTheWindowIsThisSessionOnly() throws {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "gameStats"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        let window = app.descendants(matching: .any)["games.thisSession"].firstMatch
        guard window.waitForExistence(timeout: 30) else { throw XCTSkip("the demo store has no class") }
        XCTAssertTrue(app.staticTexts["THIS SESSION AGAINST THEIR USUAL"].exists)
        XCTAssertFalse(app.staticTexts["ANALYTICS"].exists, "no class-wide findings on a session's page")
        XCTAssertTrue(app.descendants(matching: .any)["games.thisSession.insights"].firstMatch.exists,
                      "the class's insights are a link away")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "this-session"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
