import XCTest

/// Game footage on a play (8 Dec 2026, Luther): clips from Photos on the play
/// page, opened in the coaching player — slow motion down to ⅛×, a frame at a
/// time, a marked moment that repeats, and no sound until it is asked for.
final class PlayFootageUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch(_ env: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"   // never the synced store
        app.launchEnvironment["HOOPWISE_SHOT"] = "plays"
        app.launchEnvironment["HOOPWISE_GALLERY_FULL"] = "1"
        app.launchEnvironment["HOOPWISE_PLAYS_OPEN"] = "play"
        for (k, v) in env { app.launchEnvironment[k] = v }
        app.launchArguments += ["-app_language", "en"]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testFootageOpensInTheCoachingPlayerAndAMomentLoops() throws {
        // The newest library video becomes the play's footage and opens.
        let app = launch(["HOOPWISE_DEMO_CLIPS": "1", "HOOPWISE_CLIPS_OPEN": "1"])
        defer {
            // Take the demo footage off again.
            app.terminate()
            let clean = launch(["HOOPWISE_DEMO_CLIPS": "clear"])
            _ = element(clean, "play.clips").waitForExistence(timeout: 20)
            clean.terminate()
        }
        XCTAssertTrue(element(app, "play.clips").waitForExistence(timeout: 25), "no game footage card on the play page")
        let start = element(app, "play.clips.player.loop.start")
        guard start.waitForExistence(timeout: 15) else {
            throw XCTSkip("no video in this simulator's Photos library (the iPad mini has a test clip)")
        }
        let play = element(app, "play.clips.player.play")
        if play.label == "Pause" { play.tap() }

        // Silent until asked: the speaker button turns the sound on and off.
        let sound = element(app, "play.clips.player.mute")
        XCTAssertTrue(sound.exists, "no sound button")
        XCTAssertEqual(sound.label, "Unmute", "footage opens muted")
        sound.tap()
        XCTAssertEqual(sound.label, "Mute", "the sound is on")
        sound.tap()
        XCTAssertEqual(sound.label, "Unmute")

        // Slow motion, down to an eighth.
        let eighth = element(app, "play.clips.player.speed.12")
        XCTAssertTrue(eighth.exists, "no ⅛× speed")
        eighth.tap()
        XCTAssertTrue(eighth.isSelected)

        // A moment: from here (A) to a few frames on (B).
        let clear = element(app, "play.clips.player.loop.clear")
        XCTAssertFalse(clear.exists, "nothing marked yet")
        start.tap()
        XCTAssertTrue(start.isSelected, "A is marked")
        let forward = element(app, "play.clips.player.forward")
        for _ in 0..<12 { forward.tap() }
        let end = element(app, "play.clips.player.loop.end")
        end.tap()
        XCTAssertTrue(end.isSelected && start.isSelected, "both ends marked: the moment repeats")
        XCTAssertTrue(clear.exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "loop"
        shot.lifetime = .keepAlways
        add(shot)

        clear.tap()
        XCTAssertFalse(start.isSelected || end.isSelected, "cleared")
    }
}
