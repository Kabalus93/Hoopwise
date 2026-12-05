import XCTest

/// The three insight pages (5 Dec 2026, phase 3) on the demo class the app
/// writes into the DEMO store (InsightsDemoDebug.swift): the class page's
/// Insights card, the athlete's "Why this graph", and a session's Games tab —
/// this session only. Every row opens the evidence behind it.
final class InsightsUITests: XCTestCase {

    private func launch(_ shot: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = shot
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scroll(_ app: XCUIApplication, to element: XCUIElement, times: Int = 8) {
        for _ in 0..<times where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testTheClassPageHasThreeTablesAndEveryRowOpensItsEvidence() {
        let app = launch("insightsClass")
        XCTAssertTrue(element(app, "program.insights").waitForExistence(timeout: 30), "no Insights card")
        XCTAssertTrue(element(app, "insights.focus").waitForExistence(timeout: 15))
        XCTAssertTrue(element(app, "insights.candidates").exists)
        XCTAssertTrue(element(app, "insights.disagreements").exists)
        attach(app, "class")

        // A focus row → the skill across the class.
        let focus = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'insights.focus.' AND identifier != 'insights.focus.more'")).firstMatch
        scroll(app, to: focus)
        focus.tap()
        XCTAssertTrue(element(app, "insights.skill.athlete").waitForExistence(timeout: 10), "the class's athletes on that skill")
        attach(app, "class-skill")
        app.buttons["Done"].firstMatch.tap()

        // A candidate → the evidence behind the gap.
        let candidate = element(app, "insights.candidate")
        scroll(app, to: candidate)
        candidate.tap()
        XCTAssertTrue(element(app, "evidence.strip").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "evidence.data").exists)
        attach(app, "evidence")
        app.buttons["Done"].firstMatch.tap()

        // Re-rate opens the sliders.
        let rerate = element(app, "insights.rerate")
        scroll(app, to: rerate)
        rerate.tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 10), "the sliders are out")
        attach(app, "rerate")
    }

    func testTheAthletePageSaysWhyTheGraphLooksAsItDoes() {
        let app = launch("insightsAthlete")
        let card = element(app, "athlete.why")
        XCTAssertTrue(card.waitForExistence(timeout: 30), "no Why this graph card")
        XCTAssertTrue(element(app, "why.workOn").waitForExistence(timeout: 15))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'why.row.'")).firstMatch
        scroll(app, to: row)
        attach(app, "why")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'why.row.'")).count, 4,
                       "four rows, the rest a tap away")
        row.tap()
        XCTAssertTrue(element(app, "evidence.strip").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "evidence.ratings").exists)
        attach(app, "why-evidence")
        app.buttons["Done"].firstMatch.tap()
        let more = element(app, "why.more")
        scroll(app, to: more)
        more.tap()
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'why.row.'")).count, 8)
        // The old evidence block and the phase-1 tool are gone.
        XCTAssertFalse(element(app, "athlete.blendReview").exists)
        XCTAssertFalse(element(app, "peep.evidence").exists)
    }

    func testTheGamesTabIsThisSessionOnly() {
        let app = launch("insightsGame")
        let window = element(app, "games.thisSession")
        XCTAssertTrue(element(app, "games.leaderboard").waitForExistence(timeout: 30))
        scroll(app, to: element(app, "games.thisSession.insights"))
        XCTAssertTrue(window.exists)
        XCTAssertFalse(app.staticTexts["ANALYTICS"].exists, "no class-wide findings on a session's page")
        XCTAssertGreaterThan(app.descendants(matching: .any).matching(identifier: "games.thisSession.row").count, 0)
        // Present and never played.
        let waiting = element(app, "games.thisSession.notPlayed")
        XCTAssertTrue(waiting.exists, "two of the class were present and never got on")
        waiting.tap()
        XCTAssertTrue(element(app, "games.thisSession.notPlayed.names").waitForExistence(timeout: 5))
        attach(app, "this-session")
        // The class's insights are a link away.
        element(app, "games.thisSession.insights").tap()
        XCTAssertTrue(element(app, "program.insights").waitForExistence(timeout: 15))
        attach(app, "class-insights-sheet")
    }
}
