import XCTest

/// Quarters (14 Dec 2026, Luther: "the way quarter function is unclear …
/// the stats per players can be split per quarter"): the setup row says how
/// the game will run, a quarter can be ended by hand, and the stats split by
/// quarter. iPad (the court board).
final class QuarterStatsUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch(_ env: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        for (k, v) in env { app.launchEnvironment[k] = v }
        app.launchArguments += ["-app_language", "en", "-game.scoring.scheme", "tapMiss", "-game.scoring.hold", "0.3"]
        app.launch()
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testTheSetupSaysHowQuartersRun() {
        let app = launch(["HOOPWISE_SHOT": "createGame", "HOOPWISE_GALLERY_FULL": "1"])
        let points = app.buttons["setup.quarters.points"]
        XCTAssertTrue(points.waitForExistence(timeout: 20))
        points.tap()
        let explain = app.staticTexts["setup.quarters.explain"]
        XCTAssertTrue(explain.waitForExistence(timeout: 3))
        XCTAssertTrue(explain.label.contains("first to"), explain.label)
        XCTAssertTrue(app.buttons["setup.quarters.pointsMenu"].exists)
        attach(app, "quarters by points")
        app.buttons["setup.quarters.time"].tap()
        XCTAssertTrue(app.staticTexts["setup.quarters.explain"].label.contains("clock stops"))
        XCTAssertFalse(app.buttons["setup.duration"].exists, "the game's length is the quarters'")
        attach(app, "quarters by time")
        app.buttons["setup.quarters.one"].tap()
        XCTAssertTrue(app.buttons["setup.duration"].waitForExistence(timeout: 2), "one game: its own length again")
    }

    func testStatsSplitByQuarter() throws {
        let app = launch(["HOOPWISE_SHOT": "liveGame", "HOOPWISE_LIVE_SCRATCH": "1", "HOOPWISE_LIVE_QUARTERS": "time"])
        let cards = app.descendants(matching: .any).matching(identifier: "live.card")
        guard cards.firstMatch.waitForExistence(timeout: 20) else { throw XCTSkip("no court board here") }
        let clock = app.descendants(matching: .any).matching(identifier: "live.clock").firstMatch
        clock.tap()

        // Q1: a basket.
        cards.element(boundBy: 0).press(forDuration: 0.8)
        let last = app.descendants(matching: .any).matching(identifier: "live.last").firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 3))

        // End Q1 by hand, then Q2: another basket by someone else.
        app.buttons["live.more"].tap()
        app.buttons["live.endQuarter"].tap()
        let badge = app.descendants(matching: .any).matching(identifier: "live.period").firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 3) && badge.label.contains("Q2"), "the badge says Q2")
        XCTAssertTrue(app.staticTexts["TAP TO START Q2"].exists, "the clock says what a tap starts")
        clock.tap()
        cards.element(boundBy: 1).press(forDuration: 0.8)
        cards.element(boundBy: 1).press(forDuration: 0.8)

        app.buttons["live.more"].tap()
        app.buttons["live.quarters"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "quarters.scoreLine").firstMatch.waitForExistence(timeout: 5))
        let players = app.staticTexts.matching(identifier: "quarters.player")
        XCTAssertEqual(players.count, 1, "Q2 (picked first, the latest): one player scored")
        XCTAssertTrue(app.staticTexts["Nothing recorded this quarter"].exists, "the other team did nothing in Q2")
        attach(app, "by quarter: Q2")
        let q2Scorer = players.firstMatch.label
        app.buttons["quarters.pick.1"].tap()
        XCTAssertEqual(players.count, 1)
        XCTAssertNotEqual(players.firstMatch.label, q2Scorer, "Q1's scorer was someone else")
        attach(app, "by quarter: Q1")
    }
}
