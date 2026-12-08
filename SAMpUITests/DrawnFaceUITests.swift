import XCTest

/// Drawn faces (8 Dec 2026): Edit Athlete's Drawn face row opens the builder,
/// and its small menu picks the places the face replaces the photo. Runs on
/// the Add Athlete page (HOOPWISE_SHOT=addStudent) in the isolated demo store;
/// nothing is saved.
final class DrawnFaceUITests: XCTestCase {

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_SCREENSHOT_STORE"] = "1"
        app.launchEnvironment["HOOPWISE_SHOT"] = "addStudent"
        app.launchArguments += ["-app_language", "en", "-hasOnboarded", "YES"]
        app.launch()
        return app
    }

    func testThePlacesMenuSwitchesPlacesOnOneByOne() {
        continueAfterFailure = false
        let app = launch()

        let row = app.buttons["editStudent.facePlaces"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(row.label.contains("Nowhere"), "the photo everywhere by default: \(row.label)")
        row.tap()

        let report = app.switches["facePlaces.report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertEqual(report.value as? String, "0")
        report.switches.firstMatch.exists ? report.switches.firstMatch.tap() : report.tap()
        XCTAssertEqual(report.value as? String, "1", "the switch turns on")

        let cards = app.switches["facePlaces.cardShared"].firstMatch
        cards.switches.firstMatch.exists ? cards.switches.firstMatch.tap() : cards.tap()
        XCTAssertEqual(cards.value as? String, "1")

        // Close the menu: the row says what was chosen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        let summary = app.buttons["editStudent.facePlaces"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("2 places"), "row summary: \(summary.label)")
    }

    func testTheBuilderChangesTheFace() {
        continueAfterFailure = false
        let app = launch()

        let face = app.buttons["editStudent.drawnFace"].firstMatch
        XCTAssertTrue(face.waitForExistence(timeout: 30))
        XCTAssertTrue(face.label.contains("Automatic"), face.label)
        face.tap()

        let mouth = app.descendants(matching: .any)["faceBuilder.part.mouth"].firstMatch
        XCTAssertTrue(mouth.waitForExistence(timeout: 10), "the builder opens")
        mouth.tap()
        let choice = app.descendants(matching: .any)["faceBuilder.choice.variant03"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        if choice.isSelected == false {
            // Already this mouth: take another so the face differs.
            app.descendants(matching: .any)["faceBuilder.choice.variant04"].firstMatch.tap()
        }
        app.descendants(matching: .any)["faceBuilder.done"].firstMatch.tap()

        XCTAssertTrue(app.buttons["editStudent.drawnFace"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["editStudent.drawnFace"].firstMatch.label.contains("Chosen by you"))
    }
}
