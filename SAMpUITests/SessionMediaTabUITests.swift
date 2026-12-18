import XCTest

/// The session's Media tab (18 Dec 2026, Luther: the Notes tab became Media —
/// record a game, the game film, each athlete's media, the session's photos
/// and clips; the notes and reminders are a card on the Plan).
final class SessionMediaTabUITests: XCTestCase {
    func testTheMediaTabRecordsAndFiles() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "sessionPage"
        app.launchEnvironment["HOOPWISE_SESSION_TAB"] = "3"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        let card = app.descendants(matching: .any).matching(identifier: "media.recordCard").firstMatch
        if !card.waitForExistence(timeout: 20) { app.terminate(); app.launch() }
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the record card leads the tab")
        XCTAssertTrue(app.buttons["media.record"].exists, "this device can record")
        XCTAssertTrue(app.buttons["media.linked"].exists, "the linked devices")
        XCTAssertTrue(app.buttons["media.file"].exists || app.descendants(matching: .any).matching(identifier: "media.file").firstMatch.exists,
                      "file the session's photos to athletes")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "media tab"; shot.lifetime = .keepAlways; add(shot)

        // The Plan ends with the notes card.
        app.buttons["Plan"].firstMatch.tap()
        SessionNotesCard.open(in: app)
        XCTAssertTrue(app.textFields["reminders.quickAdd"].waitForExistence(timeout: 10), "the notes and reminders open from the card")
    }
}
