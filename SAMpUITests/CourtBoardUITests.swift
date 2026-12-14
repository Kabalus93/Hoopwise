import XCTest

/// The court board (6 Dec 2026, Luther): the iPad live game with two teams —
/// a tap is a miss and opens "Rebound?", a hold is a basket, a drag onto an
/// opponent a steal, a stat from the island dragged onto a player, the
/// clock tapped to start. iPad only (a phone keeps its own screen).
final class CourtBoardUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = "liveGame"
        app.launchEnvironment["HOOPWISE_LIVE_SCRATCH"] = "1"       // works on an empty demo store
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchArguments += ["-app_language", "en", "-game.scoring.scheme", "tapMiss", "-game.scoring.hold", "0.3"]
        app.launch()
    }

    private var cards: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "live.card") }
    private var last: XCUIElement { app.descendants(matching: .any).matching(identifier: "live.last").firstMatch }

    private func waitFor(_ text: String, timeout: TimeInterval = 4) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if last.label.contains(text) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }

    func testTapMissReboundHoldBasketStealAndAFoul() throws {
        guard cards.firstMatch.waitForExistence(timeout: 20) else {
            throw XCTSkip("no court board here (a phone, or one team on court)")
        }
        XCTAssertEqual(cards.count, 10, "five cards a team")

        // The clock is the play / pause button.
        let clock = app.descendants(matching: .any).matching(identifier: "live.clock").firstMatch
        XCTAssertTrue(clock.exists)
        clock.tap()
        XCTAssertTrue(clock.waitFor(\.label, toContain: "running"), clock.label)

        // A tap is a miss, and "Rebound?" opens; the next tap, other team, is the rebound.
        let shooter = cards.element(boundBy: 0)
        let rebounder = cards.allElementsBoundByIndex.first { $0.frame.minX > shooter.frame.maxX } ?? cards.element(boundBy: 5)
        shooter.tap()
        XCTAssertTrue(waitFor("Missed 2 "), last.label)   // the value selected (+2)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "live.rebound").firstMatch.waitForExistence(timeout: 2))
        rebounder.tap()
        XCTAssertTrue(waitFor("Rebound "), last.label)
        XCTAssertTrue(rebounder.label.contains("REB"), rebounder.label)

        // A 3 missed: the strip goes back to the standard value (14 Dec 2026).
        app.buttons["live.value.3"].tap()
        XCTAssertTrue(app.buttons["live.value.3"].isSelected)
        shooter.tap()
        XCTAssertTrue(waitFor("Missed 3 "), last.label)
        XCTAssertTrue(app.buttons["live.value.2"].isSelected, "back to the standard value after the miss")

        // A hold is a basket (here a put-back, in the rebound window).
        shooter.press(forDuration: 0.8)
        XCTAssertTrue(waitFor("+2 "), last.label)
        XCTAssertTrue(shooter.label.contains("2"), shooter.label)

        // A drag onto an opponent: the player lost the ball to them.
        // The opponent is picked by where it is on screen (the other column),
        // not by its place in the accessibility list.
        let opponent = cards.allElementsBoundByIndex.first { $0.frame.minX > shooter.frame.maxX } ?? cards.element(boundBy: 6)
        shooter.press(forDuration: 0.05, thenDragTo: opponent, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitFor("Steal "), last.label)
        XCTAssertTrue(last.label.contains(" from "), last.label)

        // FOUL from the island, dragged onto a player.
        let foul = app.descendants(matching: .any).matching(identifier: "live.chip.foul").firstMatch
        XCTAssertTrue(foul.exists)
        foul.press(forDuration: 0.05, thenDragTo: cards.element(boundBy: 1), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitFor("Foul "), last.label)
        XCTAssertTrue(cards.element(boundBy: 1).label.contains("PF"), cards.element(boundBy: 1).label)

        // Undo takes the foul back.
        app.buttons["live.undo"].tap()
        XCTAssertFalse(cards.element(boundBy: 1).label.contains("PF"), cards.element(boundBy: 1).label)
    }
}

private extension XCUIElement {
    func waitFor(_ key: KeyPath<XCUIElement, String>, toContain text: String, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if self[keyPath: key].contains(text) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }
}
