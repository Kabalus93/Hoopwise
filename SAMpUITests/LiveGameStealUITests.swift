import XCTest

/// Steals with the player who lost the ball, and the TO button (5 Dec 2026,
/// Luther: "when recording a steal, drag a line to the player who lost the
/// ball, the same way assists work … make it skippable … add a separate TO
/// button"). On an iPad (both teams on screen) the steal is DRAGGED onto the
/// opponent; on a phone it is tapped and "Taken from?" asks.
final class LiveGameStealUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "liveGame"
        app.launchEnvironment["HOOPWISE_LIVE_SCRATCH"] = "1"       // works on an empty demo store
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en"]
        app.launch()
    }

    private var rows: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "live.row") }
    private var last: XCUIElement { app.descendants(matching: .any).matching(identifier: "live.last").firstMatch }
    private func buttons(_ label: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
    }

    func testAStealNamesWhoLostTheBallAndTOStandsAlone() throws {
        if app.descendants(matching: .any).matching(identifier: "live.card").firstMatch.waitForExistence(timeout: 8) {
            throw XCTSkip("the iPad uses the court board: a steal is a player dragged onto an opponent — CourtBoardUITests")
        }
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20), "no player row")
        let steal = buttons("STL").firstMatch
        XCTAssertTrue(steal.waitForExistence(timeout: 5))
        let wide = rows.count >= 10       // both teams on screen

        if wide {
            // Drag the first player's STL onto the other team's first player.
            let loser = rows.element(boundBy: 5)
            steal.press(forDuration: 0.1, thenDragTo: loser, withVelocity: .slow, thenHoldForDuration: 0.2)
            XCTAssertTrue(last.label.hasPrefix("Steal ") && last.label.contains(" · from "), last.label)
            XCTAssertTrue(rows.firstMatch.label.contains("1 STL"), rows.firstMatch.label)
            XCTAssertTrue(loser.label.contains("1 TO"), loser.label)
            // Undo takes both back.
            app.buttons["live.undo"].tap()
            XCTAssertTrue(rows.firstMatch.label.contains("0 STL"), rows.firstMatch.label)
            XCTAssertFalse(loser.label.contains("TO"), loser.label)
            // A tap is the steal alone: nobody is named.
            steal.tap()
            XCTAssertTrue(last.label.hasPrefix("Steal ") && !last.label.contains("from"), last.label)
        } else {
            // One team on screen: the steal, then "Taken from?".
            steal.tap()
            XCTAssertTrue(rows.firstMatch.label.contains("1 STL"), rows.firstMatch.label)
            let from = app.descendants(matching: .any).matching(identifier: "live.steal.from").firstMatch
            XCTAssertTrue(from.waitForExistence(timeout: 3), "no question after the steal")
            from.tap()
            XCTAssertTrue(last.label.hasPrefix("Turnover ") && last.label.contains("taken by"), last.label)
            XCTAssertTrue(rows.firstMatch.label.contains("1 STL"), "still one steal: \(rows.firstMatch.label)")
            // A steal left unanswered stays a steal alone.
            steal.tap()
            let skip = app.descendants(matching: .any).matching(identifier: "live.steal.skip").firstMatch
            XCTAssertTrue(skip.waitForExistence(timeout: 3))
            skip.tap()
            XCTAssertTrue(rows.firstMatch.label.contains("2 STL"), rows.firstMatch.label)
        }

        // TO: a turnover on their own; a hold takes it back.
        let to = buttons("TO").firstMatch
        XCTAssertTrue(to.exists)
        to.tap()
        XCTAssertTrue(last.label.hasPrefix("Turnover "), last.label)
        XCTAssertTrue(rows.firstMatch.label.contains("1 TO"), rows.firstMatch.label)
        to.press(forDuration: 1.0)
        sleep(1)
        XCTAssertFalse(rows.firstMatch.label.contains("TO"), "one hold removes it: \(rows.firstMatch.label)")
    }
}
