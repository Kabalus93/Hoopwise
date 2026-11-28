import XCTest
@testable import Hoopwise

/// The first-launch tour shows itself ONCE, to a new coach only, and its
/// words exist in both languages (WelcomeTourGate, WelcomeTourStep).
@MainActor
final class WelcomeTourGateTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "WelcomeTourGateTests"

    override func setUp() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = nil
    }

    func testANewInstallSeesTheTour() {
        XCTAssertTrue(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
    }

    func testItIsShownOnce() {
        XCTAssertTrue(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
        WelcomeTourGate.markSeen(defaults: defaults)
        XCTAssertFalse(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
        // …and stays that way at every later launch.
        XCTAssertFalse(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
    }

    func testAskingDoesNotMarkItSeen() {
        // A launch that is killed before the tour is finished or skipped
        // shows it again: only markSeen ends it.
        _ = WelcomeTourGate.shouldShowAtLaunch(defaults: defaults)
        _ = WelcomeTourGate.shouldShowAtLaunch(defaults: defaults)
        XCTAssertTrue(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
        XCTAssertFalse(defaults.bool(forKey: WelcomeTourGate.seenKey))
    }

    func testACoachAlreadyUsingTheAppIsNotInterrupted() {
        // The name step was done before the tour existed.
        defaults.set(true, forKey: WelcomeTourGate.onboardedKey)
        XCTAssertFalse(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
    }

    func testSkippedThenNameStepStillPending() {
        // Tour skipped, app closed during the name step: the next launch goes
        // to the name step, not back to the tour.
        WelcomeTourGate.markSeen(defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: WelcomeTourGate.onboardedKey))
        XCTAssertFalse(WelcomeTourGate.shouldShowAtLaunch(defaults: defaults))
    }

    func testTheKeysAreTheOnesTheAppReads() {
        // SAMApp and OnboardingView read "hasOnboarded" by that literal.
        XCTAssertEqual(WelcomeTourGate.onboardedKey, "hasOnboarded")
        XCTAssertEqual(WelcomeTourGate.seenKey, "welcomeTour.seen")
    }

    func testAtMostSixSteps() {
        XCTAssertLessThanOrEqual(WelcomeTourStep.allCases.count, 6)
        XCTAssertFalse(WelcomeTourStep.allCases.isEmpty)
    }

    func testEveryStepIsWrittenInBothLanguages() {
        for step in WelcomeTourStep.allCases {
            for words in [step.place, step.title, step.body] {
                let en = words(false), zh = words(true)
                XCTAssertFalse(en.isEmpty, "\(step) has no English")
                XCTAssertFalse(zh.isEmpty, "\(step) has no Chinese")
                XCTAssertNotEqual(en, zh, "\(step) is not translated")
                XCTAssertTrue(zh.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) },
                              "\(step): the Chinese has no Chinese in it")
                XCTAssertFalse(en.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) },
                               "\(step): the English has Chinese in it")
            }
        }
    }
}
