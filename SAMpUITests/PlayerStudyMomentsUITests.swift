import XCTest

/// Player Study step 2 (9 Dec 2026, Luther): moments and trim in the clip
/// viewer. The demo player's first clip opens with two moments (a single frame
/// and a stretch); a new moment is marked on the frame on screen, a stretch
/// repeats, the clip is trimmed from a frame on (a moment before it is kept and
/// reads as outside), the whole clip comes back, the new moment is deleted.
///
/// Run it on the iPad mini simulator, whose Photos holds a four-second test
/// video. The first launch of a UI test run sometimes comes up WITHOUT its
/// environment there (no gallery, so no clear): the demo player is cleared in
/// a loop until the page says so, and the test checks it starts on an
/// untrimmed clip — its first run passed on a player left trimmed by hand.
final class PlayerStudyMomentsUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch(_ env: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchEnvironment["HOOPWISE_SHOT"] = "playerStudy"
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchEnvironment["HOOPWISE_STUDY_OPEN"] = "1"
        for (k, v) in env { app.launchEnvironment[k] = v }
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func moments(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "study.clips.moment")
    }

    private func moment(_ app: XCUIApplication, named name: String) -> XCUIElement {
        moments(app).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Removes the demo player; true once the page says there is none.
    @discardableResult
    private func clearDemoPlayer() -> Bool {
        for _ in 0..<3 {
            let app = launch(["HOOPWISE_STUDY_DEMO": "clear"])
            let cleared = app.staticTexts["No demo player"].waitForExistence(timeout: 12)
            app.terminate()
            if cleared { return true }
        }
        return false
    }

    func testMomentsAreMarkedOpenedAndTheClipIsTrimmed() throws {
        // A fresh demo player, its first clip open in the viewer.
        XCTAssertTrue(clearDemoPlayer(), "the demo player could not be cleared")
        let app = launch(["HOOPWISE_STUDY_DEMO": "1", "HOOPWISE_CLIPS_OPEN": "1"])
        defer {
            app.terminate()
            clearDemoPlayer()
        }
        XCTAssertTrue(element(app, "study.header").waitForExistence(timeout: 25), "the demo player's page did not open")
        let play = element(app, "study.clips.player.play")
        guard play.waitForExistence(timeout: 15) else {
            throw XCTSkip("no video in this simulator's Photos library (the iPad mini has a test clip)")
        }
        if play.label == "Pause" { play.tap() }

        // A fresh clip: not trimmed yet.
        let trim = element(app, "study.clips.player.trim")
        XCTAssertEqual(trim.label, "Trim", "the demo clip is not a fresh one")

        // The clip's two demo moments are listed under the player.
        XCTAssertTrue(moment(app, named: "Feet set").waitForExistence(timeout: 5), "the moments are not listed")
        XCTAssertTrue(moment(app, named: "Release").exists)
        XCTAssertEqual(moments(app).count, 2)

        // A stretch repeats: the player's own loop is on.
        moment(app, named: "Release").tap()
        let clearLoop = element(app, "study.clips.player.loop.clear")
        XCTAssertTrue(clearLoop.waitForExistence(timeout: 3), "a stretch did not start the loop")
        XCTAssertTrue(moment(app, named: "Release").isSelected)
        XCTAssertTrue(element(app, "study.clips.moment.note").exists, "the moment's note is not shown")
        clearLoop.tap()
        if play.label == "Pause" { play.tap() }

        // A single frame: the picture goes there and stops.
        moment(app, named: "Feet set").tap()
        XCTAssertEqual(play.label, "Play", "a single frame stops the clip")
        XCTAssertTrue(element(app, "study.clips.player.time").label.hasPrefix("0:01.0"), "not on the marked frame")

        // Mark the frame on screen, a few frames on.
        let forward = element(app, "study.clips.player.forward")
        for _ in 0..<12 { forward.tap() }
        element(app, "study.clips.moment.add").tap()
        let name = element(app, "study.clips.momentForm.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5), "the moment form did not open")
        name.tap()
        name.typeText("Plant")
        element(app, "study.clips.momentForm.save").tap()
        XCTAssertTrue(moment(app, named: "Plant").waitForExistence(timeout: 5), "the new moment is not listed")
        XCTAssertEqual(moments(app).count, 3)
        keep(app, "moments")

        // Trim: the clip starts at the stretch. The moment before it is kept.
        // (Paused while the loop still holds the picture inside 2.0–3.0 s —
        // cleared first, the clip would run on to wherever the taps find it.)
        moment(app, named: "Release").tap()
        XCTAssertTrue(clearLoop.waitForExistence(timeout: 3))
        if play.label == "Pause" { play.tap() }
        clearLoop.tap()
        trim.tap()
        let start = element(app, "study.clips.player.trim.start")
        XCTAssertTrue(start.waitForExistence(timeout: 3), "no trim menu")
        start.tap()
        XCTAssertEqual(trim.label, "Trim (trimmed)")
        // The part runs from the frame on screen to the clip's own end, and
        // the label under the picture reads whole-clip time.
        XCTAssertTrue(element(app, "study.clips.player.time").label.hasSuffix("/ 0:04.0"), "the out point is not the clip's end")
        XCTAssertEqual(moments(app).count, 3, "a moment outside the trim is never deleted")
        XCTAssertEqual(moment(app, named: "Feet set").value as? String, "Outside the trimmed part")
        keep(app, "trimmed")

        // Opening the moment outside shows the whole clip for now; then back.
        moment(app, named: "Feet set").tap()
        let back = element(app, "study.clips.player.trim.back")
        XCTAssertTrue(back.waitForExistence(timeout: 3), "the whole clip did not come back for a moment outside the trim")
        back.tap()
        XCTAssertFalse(back.exists)

        // The trim comes off: the whole clip again.
        trim.tap()
        let clear = element(app, "study.clips.player.trim.clear")
        XCTAssertTrue(clear.waitForExistence(timeout: 3))
        clear.tap()
        XCTAssertEqual(trim.label, "Trim")
        XCTAssertEqual(moment(app, named: "Feet set").value as? String ?? "", "")

        // The new moment is deleted from its form.
        moment(app, named: "Plant").tap()
        element(app, "study.clips.moment.edit").tap()
        let delete = element(app, "study.clips.momentForm.delete")
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "the delete was not asked about")
        confirm.tap()
        XCTAssertFalse(moment(app, named: "Plant").waitForExistence(timeout: 2))
        XCTAssertEqual(moments(app).count, 2)
    }
}
