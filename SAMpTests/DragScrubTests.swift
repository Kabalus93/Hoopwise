import XCTest
import CoreGraphics
@testable import Hoopwise

/// A finger dragged across any player's picture scrubs the film (19 Dec 2026,
/// Shared/Film/DragScrub.swift). Pinned here: which drags scrub, and the
/// measure — a full width is four seconds either way, never past either end.
@MainActor
final class DragScrubTests: XCTestCase {
    func testSidewaysDragsScrubAndUpOrDownDragsScroll() {
        XCTAssertTrue(DragScrub.isSideways(CGSize(width: 12, height: 3)))
        XCTAssertTrue(DragScrub.isSideways(CGSize(width: -12, height: 5)))
        XCTAssertTrue(DragScrub.isSideways(CGSize(width: 9, height: -9)), "a diagonal scrubs")
        XCTAssertFalse(DragScrub.isSideways(CGSize(width: 2, height: 14)), "the page under it scrolls")
        XCTAssertFalse(DragScrub.isSideways(CGSize(width: -3, height: -10)))
    }

    func testAFullWidthIsFourSecondsEitherWay() {
        XCTAssertEqual(ClipPlayback.dragged(from: 30, translation: 400, width: 400, duration: 120), 34, accuracy: 0.0001)
        XCTAssertEqual(ClipPlayback.dragged(from: 30, translation: -200, width: 400, duration: 120), 28, accuracy: 0.0001)
        // The paused reel reports its drag as a share of the width.
        XCTAssertEqual(ClipPlayback.dragged(from: 10, translation: 0.25, width: 1, duration: 60), 11, accuracy: 0.0001)
    }

    func testAScrubStopsAtEitherEnd() {
        XCTAssertEqual(ClipPlayback.dragged(from: 1, translation: -400, width: 400, duration: 120), 0, accuracy: 0.0001)
        XCTAssertEqual(ClipPlayback.dragged(from: 119, translation: 400, width: 400, duration: 120), 120, accuracy: 0.0001)
    }

    func testAPlainPlayerWithNoLengthYetReadsZero() {
        XCTAssertEqual(DragScrub.finite(.nan), 0)
        XCTAssertEqual(DragScrub.finite(.infinity), 0)
        XCTAssertEqual(DragScrub.finite(-2), 0)
        XCTAssertEqual(DragScrub.finite(3.5), 3.5)
    }
}
