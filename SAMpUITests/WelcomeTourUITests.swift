import XCTest

/// The first-launch tour (WelcomeTourView): it comes up on a new install,
/// walks six steps, switches language, can be skipped, hands over to the name
/// step, and opens again from Settings → Replay the Tour.
///
/// The launch arguments PIN the two flags for the run (the argument domain
/// wins over what the app writes), so every test starts from "new install"
/// whatever an earlier run left behind. Each step's screen is kept as an
/// attachment (tour-<language>-<n>).
final class WelcomeTourUITests: XCTestCase {

    private func launchNew(language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        // Never the synced store (the simulators may be on the coach's iCloud).
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchArguments += ["-app_language", language,
                                "-hasOnboarded", "NO", "-welcomeTour.seen", "NO"]
        app.launch()
        return app
    }

    private func keep(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testANewInstallWalksSixStepsThenTheNameStep() {
        continueAfterFailure = false
        let app = launchNew()
        let next = app.buttons["tour.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 30), "the tour did not come up after the splash")
        XCTAssertTrue(app.staticTexts["Start with a program"].exists)
        XCTAssertFalse(app.buttons["tour.back"].exists, "no Back on the first step")

        let titles = ["Start with a program", "Roll call is one switch", "Let the plan write itself",
                      "Score a game as it happens", "Know where each athlete stands", "Your library, your data"]
        for (index, title) in titles.enumerated() {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "step \(index + 1): \(title)")
            sleep(1)
            keep("tour-en-\(index + 1)")
            if index < titles.count - 1 { next.tap() }
        }
        XCTAssertEqual(next.label, "Get Started")
        XCTAssertFalse(app.buttons["tour.skip"].isEnabled, "nothing left to skip on the last step")

        // Back works, and Next returns.
        app.buttons["tour.back"].tap()
        XCTAssertTrue(app.staticTexts["Know where each athlete stands"].waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["Your library, your data"].waitForExistence(timeout: 5))

        next.tap()
        XCTAssertTrue(app.staticTexts["Welcome to Hoopwise"].waitForExistence(timeout: 5),
                      "the name step follows the tour")
        XCTAssertFalse(next.exists)
    }

    func testSkipGoesStraightToTheNameStep() {
        continueAfterFailure = false
        let app = launchNew()
        let skip = app.buttons["tour.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 30))
        skip.tap()
        XCTAssertTrue(app.staticTexts["Welcome to Hoopwise"].waitForExistence(timeout: 5))
    }

    func testTheLanguageSwitchTurnsTheTourChinese() {
        continueAfterFailure = false
        let app = launchNew()
        let next = app.buttons["tour.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        app.buttons["tour.language.zh"].tap()
        let titles = ["从项目开始", "点名只用一个开关", "让计划自动生成", "边打边记分", "了解每位学员的水平", "你的资料库，你的数据"]
        for (index, title) in titles.enumerated() {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "step \(index + 1): \(title)")
            sleep(1)
            keep("tour-zh-\(index + 1)")
            if index < titles.count - 1 { next.tap() }
        }
        XCTAssertEqual(next.label, "开始使用")
        // Put the language back: the switch writes the app's own setting.
        app.buttons["tour.language.en"].tap()
        XCTAssertTrue(app.staticTexts["Your library, your data"].waitForExistence(timeout: 5))
    }

    func testSettingsReplaysTheTour() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()

        XCTAssertFalse(app.buttons["tour.next"].waitForExistence(timeout: 8),
                       "a coach already using the app is not shown the tour")
        let profile = app.buttons["Coach Profile"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 30))
        profile.tap()

        let replay = app.buttons["profile.replayTour"].firstMatch
        for _ in 0..<12 where !(replay.exists && replay.isHittable) { app.swipeUp() }
        XCTAssertTrue(replay.exists && replay.isHittable, "Replay the Tour is in Settings")
        replay.tap()

        XCTAssertTrue(app.staticTexts["Start with a program"].waitForExistence(timeout: 5))
        keep("tour-replay")
        app.buttons["tour.skip"].tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 5), "closing the tour returns to Settings")
    }
}
