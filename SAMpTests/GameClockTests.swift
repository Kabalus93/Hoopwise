import XCTest
@testable import Hoopwise

/// Audit #5: the live game's clock counted timer ticks, which stop while the
/// app is in the background or the screen is locked — 67 s of wall time moved
/// it 35 s. It now counts the seconds that actually passed between ticks.
@MainActor
final class GameClockTests: XCTestCase {
    func testTheClockCountsWallTimeAcrossAGap() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var mark: Date? = start
        var counted = 0
        // Ticks every second for 10 s…
        for i in 1...10 {
            let step = GameClock.advance(mark: mark, now: start.addingTimeInterval(Double(i) + 0.02))
            counted += step.seconds; mark = step.mark
        }
        XCTAssertEqual(counted, 10)
        // …then the app is put away for 32.6 s and the next tick comes late.
        let back = GameClock.advance(mark: mark, now: start.addingTimeInterval(42.6))
        counted += back.seconds; mark = back.mark
        XCTAssertEqual(counted, 42, "the 32 s away are counted")
        // The fraction carries: the next whole second lands on time.
        let next = GameClock.advance(mark: mark, now: start.addingTimeInterval(43.05))
        XCTAssertEqual(counted + next.seconds, 43)
    }

    func testAFirstTickOnlySetsTheMark() {
        let now = Date()
        let step = GameClock.advance(mark: nil, now: now)
        XCTAssertEqual(step.seconds, 0)
        XCTAssertEqual(step.mark, now)
    }
}
