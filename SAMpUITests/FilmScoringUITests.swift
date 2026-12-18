import XCTest

/// Scoring a game from film (18 Dec 2026): the film over the live board; a
/// hold on a card is a basket at the moment on screen; the game clock is a
/// button of its own. iPad (the court board); the demo store needs its demo
/// game film (HOOPWISE_SHOT=gameFilm HOOPWISE_GAMEFILM_DEMO=1) — skipped
/// without it. The game is a scratch copy, never saved.
final class FilmScoringUITests: XCTestCase {
    func testAHoldScoresAtTheMomentOnScreen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "filmScore"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        let clock = app.buttons["filmScore.clock"]
        if !clock.waitForExistence(timeout: 20) {
            throw XCTSkip("no demo game film in this simulator's demo store")
        }
        XCTAssertTrue(clock.label.contains("STOPPED"), "the clock starts stopped: \(clock.label)")
        clock.tap()
        XCTAssertTrue(app.buttons["filmScore.clock"].label.contains("RUNNING"))

        let card = app.descendants(matching: .any).matching(identifier: "live.card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the board's cards")
        card.press(forDuration: 0.8)
        let last = app.staticTexts["filmScore.last"]
        XCTAssertTrue(last.waitForExistence(timeout: 5), "what was logged, with its moment")
        XCTAssertTrue(last.label.contains("2 pts"), last.label)
        let score = app.descendants(matching: .any).matching(identifier: "filmScore.score").firstMatch
        XCTAssertTrue(score.label.contains("2"), score.label)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "basket logged"; shot.lifetime = .keepAlways; add(shot)

        app.buttons["filmScore.undo"].tap()
        XCTAssertFalse(app.staticTexts["filmScore.last"].waitForExistence(timeout: 2) && app.staticTexts["filmScore.last"].label.contains("2 pts"),
                       "Undo takes the basket back")
    }
}
