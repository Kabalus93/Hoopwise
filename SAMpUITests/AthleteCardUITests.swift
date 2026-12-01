import XCTest

/// The player card (16 Nov 2026): the athlete profile and the quick peep both
/// open the same share sheet — the card as it will be sent, a coach's line,
/// Share image and A4 print sheet. Demo store.
final class AthleteCardUITests: XCTestCase {

    private func launch(_ shot: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SHOT"] = shot
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        return app
    }

    private func checkTheShareSheet(_ app: XCUIApplication) {
        XCTAssertTrue(app.descendants(matching: .any)["athleteCard.preview"].waitForExistence(timeout: 10),
                      "the sheet shows the card as it will be sent")
        let line = app.textFields["athleteCard.coachLine"].firstMatch
        XCTAssertTrue(line.exists)
        line.tap()
        line.typeText("Great month")
        XCTAssertTrue(app.buttons["athleteCard.shareImage"].exists)
        XCTAssertTrue(app.buttons["athleteCard.print"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The progress report (25 Nov 2026): the profile opens it — a period, a
    /// preview of the page, the next focus, the coach's words, PDF / image / print.
    func testTheProfileOpensTheProgressReport() {
        continueAfterFailure = false
        let app = launch("studentProfile")
        let report = app.buttons["athlete.report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30), "the profile has a progress report button")
        report.tap()
        XCTAssertTrue(app.descendants(matching: .any)["report.preview"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["report.pdf"].exists)
        XCTAssertTrue(app.buttons["report.image"].exists)
        app.buttons["All time"].firstMatch.tap()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "progress report"; shot.lifetime = .keepAlways
        add(shot)
        let focus = app.buttons["report.focus.defense"].firstMatch
        for _ in 0..<3 where !focus.exists || !focus.isHittable { app.swipeUp() }
        focus.tap()
        XCTAssertTrue(focus.isSelected, "a focus can be picked for the report")
    }

    func testTheProfileSharesThePlayerCard() {
        continueAfterFailure = false
        let app = launch("studentProfile")
        let share = app.buttons["athlete.shareCard"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30), "the profile has a player card button")
        share.tap()
        checkTheShareSheet(app)
    }

    func testTheQuickPeepSharesTheSameCard() {
        continueAfterFailure = false
        let app = launch("quickPeep")
        let share = app.buttons["peep.shareCard"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30), "the quick peep has a player card button")
        // The peep's own card IS the exported card, and flips.
        let card = app.descendants(matching: .any)["athleteCard.flip"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the quick peep shows the player card")
        card.tap()
        share.tap()
        checkTheShareSheet(app)
    }

    /// A cut-out photo: before sharing, keep the level colour (chosen at first)
    /// or pick one of the Photos colours (20 Nov 2026). Needs a demo athlete
    /// with a cut-out — run once with HOOPWISE_DEMO_CUTOUTS (see
    /// ProfileBackgroundDebug.swift); skips when the photo is not cut out.
    func testTheShareSheetAsksForThePhotoBackground() throws {
        continueAfterFailure = false
        let app = launch("athleteCard")
        XCTAssertTrue(app.descendants(matching: .any)["athleteCard.preview"].waitForExistence(timeout: 15))
        let level = app.buttons["cardBackdrop.level"].firstMatch
        guard level.waitForExistence(timeout: 3) else {
            throw XCTSkip("this demo athlete's photo is not a cut-out")
        }
        XCTAssertTrue(level.isSelected, "the level colour is kept unless the coach picks another")
        let blue = app.buttons["cardBackdrop.#00ACF9"].firstMatch
        XCTAssertTrue(blue.exists, "the Photos petals are offered")
        blue.tap()
        XCTAssertTrue(blue.isSelected)
        XCTAssertFalse(level.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "blue background"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The class print setup (1 Dec 2026): the session's ⋯ → Print Player
    /// Cards opens it with who gets a card — conditions, names, copies — and
    /// says how many cards and sheets that is.
    func testThePrintSetupChoosesWhoGetsACard() throws {
        continueAfterFailure = false
        let app = launch("sessionPage")
        let more = app.buttons["session.more"].firstMatch
        try XCTSkipUnless(more.waitForExistence(timeout: 30), "this simulator's demo store has no class to open")
        more.tap()
        let print = app.buttons["Print Player Cards (A4)"].firstMatch
        XCTAssertTrue(print.waitForExistence(timeout: 5), "the menu offers the print sheet")
        print.tap()
        let summary = app.staticTexts["cardPrint.summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "the setup says how many cards and sheets")
        let before = summary.label
        try XCTSkipIf(before.hasPrefix("No one"), "the demo class has no athletes on this simulator")

        // Two copies each doubles the cards.
        app.buttons["cardPrint.copies.more"].firstMatch.tap()
        XCTAssertEqual(app.staticTexts["cardPrint.copies"].firstMatch.label, "2")
        XCTAssertNotEqual(summary.label, before)
        app.buttons["cardPrint.copies.less"].firstMatch.tap()
        XCTAssertEqual(summary.label, before)

        // A condition and the names.
        let photo = app.buttons["cardPrint.only.hasPhoto"].firstMatch
        XCTAssertTrue(photo.exists)
        photo.tap()
        XCTAssertTrue(photo.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        photo.tap()   // back off: the condition is remembered on the device
        XCTAssertEqual(summary.label, before)
        app.buttons["cardPrint.names"].firstMatch.tap()
        let first = app.buttons["cardPrint.athlete"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertNotEqual(summary.label, before, "unticking a name takes a card off")
        app.buttons["cardPrint.names.all"].firstMatch.tap()
        XCTAssertEqual(summary.label, before)
        XCTAssertTrue(app.buttons["cardBackdrop.print"].firstMatch.isEnabled)
        app.buttons["Cancel"].firstMatch.tap()
    }
}
