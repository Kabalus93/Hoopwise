import XCTest

/// Every main screen of the app, captured on the FICTIONAL demo academy
/// (HOOPWISE_DEMO_ACADEMY — Hoopwise/DemoAcademy.swift: seeded from nothing,
/// CloudKit off, invented names, faces drawn in code). Used for two things:
/// the proof that the app runs in Chinese (docs/release/evidence/zh) and the
/// App Store screenshot sets (docs/release/screenshots).
///
/// Skipped unless the runner is given HOOPWISE_RELEASE_SCREENS=1, so ⌘U never
/// runs it:
///
///   TEST_RUNNER_HOOPWISE_RELEASE_SCREENS=1 TEST_RUNNER_HOOPWISE_LANG=zh \
///   xcodebuild test-without-building … -only-testing:HoopwiseUITests/ReleaseScreens \
///     -resultBundlePath out.xcresult
///
/// Each screen is a kept attachment named <lang>-NN-name; export them with
/// `xcrun xcresulttool export attachments`. One fresh launch per section, so
/// navigation never has to find its way back.
final class ReleaseScreens: XCTestCase {

    private var app: XCUIApplication!
    private var language = "en"
    private var zh: Bool { language == "zh" }

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["HOOPWISE_RELEASE_SCREENS"] == "1", "release screenshot run only")
        language = env["HOOPWISE_LANG"] ?? "en"
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchEnvironment["HOOPWISE_DEMO_ACADEMY"] = language
        app.launchArguments += ["-app_language", language, "-hasOnboarded", "YES",
                                "-app_theme_mode", "light"]
        // Dates and times are formatted by the system in the PHONE's region
        // (the app has no zh-Hans bundle): a Chinese run is a phone set to China.
        if language == "zh" { app.launchArguments += ["-AppleLocale", "zh_CN", "-AppleLanguages", "(zh-Hans)"] }
        app.launch()
        // The first launch of a run sometimes comes up without its arguments
        // (the name step in English instead of the tabs): launch again.
        let nameStep = app.staticTexts["Welcome to Hoopwise"]
        if nameStep.waitForExistence(timeout: 12) || app.buttons["tour.next"].exists {
            app.terminate()
            app.launch()
        }
        // The first launch seeds the academy (a minute); later ones restage.
        _ = app.tabBars.buttons.firstMatch.waitForExistence(timeout: 180)
        sleep(4)
        // Never capture anything but the fictional academy: its coach greets
        // from Home. Any other store (a launch that lost its environment on a
        // simulator that has real data) ends the test here.
        let coach = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", zh ? "林浩" : "Jordan")).firstMatch
        if !coach.waitForExistence(timeout: 20) {
            app.terminate()
            throw XCTSkip("not the demo academy — nothing captured")
        }
    }

    private func shot(_ name: String) {
        sleep(2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(language)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func t(_ en: String, _ chinese: String) -> String { zh ? chinese : en }

    private func tab(_ en: String, _ chinese: String) {
        // One tap. (`isSelected` never turns true on this tab bar, and tapping
        // a tab that is already showing again and again is not harmless.)
        let button = app.tabBars.buttons[t(en, chinese)]
        guard button.waitForExistence(timeout: 8) else { return }
        button.tap()
        sleep(2)
    }

    /// Taps the first hittable element whose label contains `text`.
    @discardableResult
    private func tap(_ text: String, timeout: TimeInterval = 6) -> Bool {
        let matches = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text))
        guard matches.firstMatch.waitForExistence(timeout: timeout) else { return false }
        for i in 0..<min(matches.count, 6) {
            let element = matches.element(boundBy: i)
            if element.isHittable { element.tap(); sleep(1); return true }
        }
        return false
    }

    @discardableResult
    private func tapId(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        guard element.waitForExistence(timeout: timeout) else { return false }
        for _ in 0..<6 where !element.isHittable { app.swipeUp(); sleep(1) }
        guard element.isHittable else { return false }
        element.tap()
        sleep(1)
        return true
    }

    private var u10: String { t("U10 Development", "U10 提高班") }
    private var u12: String { t("U12 Competitive", "U12 竞赛班") }

    func test01Home() {
        shot("01-home")
        app.swipeUp()
        shot("02-home-lower")
    }

    func test02Sessions() {
        tab("Sessions", "课程")
        shot("03-calendar")
        if tap(t("Programs", "项目")) { shot("04-programs") }
        if tap(u10) {
            shot("05-program")
            app.swipeUp()
            shot("06-program-phases")
            app.swipeUp()
            shot("07-program-athletes")
        }
    }

    func test03Session() {
        // Through the calendar, so the session is a full page on an iPad too
        // (from Home it opens as a sheet).
        tab("Sessions", "课程")
        _ = tap(t("Calendar", "日历"))
        guard tap(u10) else { shot("08-session-missing"); return }
        sleep(2)
        if tap(t("Plan", "计划")) { shot("08-session-plan") }
        app.swipeUp()
        shot("09-session-plan-drills")
        app.swipeDown(); app.swipeDown()
        if tap(t("Attend", "出勤")) { shot("10-session-attendance") }
        if tap(t("Games", "比赛")) {
            shot("11-session-games")
            app.swipeUp()
            shot("12-session-games-dashboard")
            app.swipeDown(); app.swipeDown()
        }
        if tap(t("Notes", "笔记")) { shot("13-session-notes") }
    }

    func test04Athletes() {
        tab("Athletes", "学员")
        shot("14-athletes")
        if !tap(t("Maya Chen", "陈悦")) {
            let row = app.descendants(matching: .any).matching(identifier: "athletes.row").firstMatch
            if row.waitForExistence(timeout: 5), row.isHittable { row.tap() }
        }
        sleep(2)
        shot("15-athlete")
        app.swipeUp()
        shot("16-athlete-skills")
        app.swipeUp()
        shot("17-athlete-more")
    }

    func test05Hub() {
        tab("Hub", "中心")
        shot("18-hub")
        if tapId("hub.revenue") { shot("19-revenue"); app.swipeUp(); shot("20-revenue-clients") }
    }

    func test06Plays() {
        tab("Hub", "中心")
        guard tapId("hub.plays") else { return }
        sleep(2)
        shot("21-plays")
        // The first play in the library.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.42)).tap()
        sleep(2)
        shot("22-play")
    }

    func test07Drills() {
        tab("Hub", "中心")
        guard tapId("hub.drills") else { return }
        sleep(2)
        shot("23-drills")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.62)).tap()
        sleep(2)
        shot("24-drill")
    }

    func test08Teams() {
        tab("Hub", "中心")
        guard tapId("hub.teams") else { return }
        shot("25-teams")
        if tap(t("Riverside Hawks", "滨江雄鹰")) { shot("26-team"); app.swipeUp(); shot("27-team-roster") }
    }

    func test09Organization() {
        tab("Hub", "中心")
        guard tapId("hub.organization") else { return }
        shot("28-organization")
    }

    func test10Lexicon() {
        tab("Hub", "中心")
        guard tapId("hub.lexicon") else { return }
        shot("29-lexicon")
    }

    func test12Board() {
        tab("Hub", "中心")
        guard tapId("hub.board") else { return }
        sleep(2)
        shot("33-coach-board")
    }

    func test11Settings() {
        let profile = app.buttons[t("Coach Profile", "教练资料")].firstMatch
        guard profile.waitForExistence(timeout: 10) else { return }
        profile.tap()
        sleep(2)
        shot("30-settings")
        app.swipeUp()
        shot("31-settings-more")
        app.swipeUp()
        shot("32-settings-about")
    }
}
