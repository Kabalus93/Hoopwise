import XCTest

/// Who is up (19 Nov 2026, Luther): with a third team waiting, tapping a
/// team on the scoreboard before the round starts swaps a waiting team in;
/// once the clock has run, the scoreboard no longer offers it.
final class LiveGameLineupUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "liveGame"
        app.launchEnvironment["HOOPWISE_LIVE_SCRATCH"] = "1"       // a demo store with fewer than five athletes
        app.launchEnvironment["HOOPWISE_LIVE_TEAMS"] = "3"
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en"]
        app.launch()
    }

    private func team(_ index: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "live.team.\(index)").firstMatch
    }

    func testAWaitingTeamCanBePutOnBeforeTheRoundStarts() {
        XCTAssertTrue(team(1).waitForExistence(timeout: 20), "no scoreboard")
        XCTAssertTrue(team(1).label.contains("White"), team(1).label)
        team(1).tap()
        // Team names read as their animals since 8 Dec 2026 (Yellow = Golden Lions).
        let yellow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Golden Lions' OR label == 'Yellow'")).firstMatch
        XCTAssertTrue(yellow.waitForExistence(timeout: 5), "the menu offers the waiting team")
        let menu = XCUIScreen.main.screenshot()
        let shot = XCTAttachment(screenshot: menu); shot.lifetime = .keepAlways; add(shot)
        yellow.tap()
        XCTAssertTrue(team(1).label.contains("Golden Lions"), "Yellow is on court: \(team(1).label)")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'White'")).firstMatch.waitForExistence(timeout: 3), "White now waits")

        // The court board (iPad): a drag onto a TEAMMATE of the team that just
        // came on is an assist — White's old cards stood in the same places
        // and a drop used to be matched to a White (waiting) player: "Steal
        // <White player>" (6 Dec 2026, Luther's recording).
        let cards = app.descendants(matching: .any).matching(identifier: "live.card")
        if cards.firstMatch.waitForExistence(timeout: 3) {
            let all = cards.allElementsBoundByIndex
            let xs = all.map(\.frame.minX)
            let mid = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
            let yellows = all.filter { $0.frame.minX > mid }.sorted { $0.frame.minY < $1.frame.minY }
            XCTAssertGreaterThanOrEqual(yellows.count, 2, "cards \(all.count) at x \(xs)")
            yellows[0].press(forDuration: 0.05, thenDragTo: yellows[1], withVelocity: .slow, thenHoldForDuration: 0.2)
            let last = app.descendants(matching: .any).matching(identifier: "live.last").firstMatch
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline, !last.label.contains("assist") { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            XCTAssertTrue(last.label.contains("assist"), last.label)
            XCTAssertFalse(last.label.contains("Steal"), last.label)
        }

        // Start the clock: the round is under way, no more swapping.
        let clock = app.descendants(matching: .any).matching(identifier: "live.clock").firstMatch
        if clock.exists {
            clock.tap(); sleep(2); clock.tap()
        } else {
            app.buttons["Start timer"].tap()
            sleep(2)
            app.buttons["Pause timer"].tap()
        }
        team(0).tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'White Tigers' OR label == 'White'")).firstMatch.waitForExistence(timeout: 2), "no swap once the clock has run")
    }
}
