import XCTest

/// The game setup page as slots (20 Nov 2026, Luther): a format 2v2–5v5,
/// each team's starters then bench as photo slots, the roster as a grid —
/// drag and drop everywhere, a tap on a player for options.
final class CreateGameSlotsUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "createGame"
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func attach(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testFormatSlotsDragAndTap() {
        let format = app.buttons["setup.format"]
        XCTAssertTrue(format.waitForExistence(timeout: 20), "no format chip")
        format.tap()
        app.buttons["3v3"].tap()
        app.buttons["setup.pool"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All'")).firstMatch.tap()

        // The page scrolls (18 Dec 2026: on the iPhone it would not — the
        // hold-then-drag gesture sat over the whole page).
        let formatTop = format.frame.minY
        app.swipeUp()
        XCTAssertLessThan(format.frame.minY, formatTop - 40, "the page scrolled")

        // White's first player and an empty place on the same team, both on
        // screen (whatever the store holds).
        let first = app.buttons["setup.slot.1.0"]
        for _ in 0..<3 where !first.isHittable { app.swipeUp() }
        XCTAssertTrue(first.waitForExistence(timeout: 5) && first.isHittable, "White has a player on screen")
        let name = first.label
        let empty = (1..<12).lazy.map { self.app.staticTexts["setup.slot.1.\($0)"] }.first { $0.exists && $0.isHittable }
        XCTAssertNotNil(empty, "White has an empty place")
        attach("before")

        // Drag straight away, no hold first (18 Dec 2026, Luther: "drag to
        // move"): the player leaves the first place for the empty one.
        first.press(forDuration: 0.05, thenDragTo: empty!, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        XCTAssertNotEqual(app.buttons["setup.slot.1.0"].label, name, "the player moved out of the first place")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'setup.slot.1.' AND label == %@", name)).firstMatch.exists,
                      "still on White, in another place")
        attach("dragged")

        // A tap still opens the player's options.
        app.buttons["setup.slot.1.0"].tap()
        let options = app.buttons.matching(NSPredicate(format: "label IN {'Move to the bench', 'Make a starter', 'Back to the roster'}")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 3), "tap shows options")
        attach("menu")
    }
}
