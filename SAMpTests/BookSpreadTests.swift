import XCTest
@testable import Hoopwise

/// An open iPhone Duo's two-page spread (BookSpread, 12 Dec 2026).
final class BookSpreadTests: XCTestCase {

    func testOnlyAnOpenDuoIsASpread() throws {
        if ProcessInfo.processInfo.environment["HOOPWISE_BOOK_SPREAD"] != nil {
            throw XCTSkip("HOOPWISE_BOOK_SPREAD forces the answer")
        }
        // iPhone Duo open (inner screen) — a spread.
        XCTAssertTrue(BookSpread.isSpread(CGSize(width: 951, height: 669)))
        // iPhone Duo folded (outer screen) — a phone.
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 466, height: 678)))
        // iPad mini on its side and upright — unchanged iPad pages.
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 1133, height: 744)))
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 744, height: 1133)))
        // A 13" iPad on its side.
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 1376, height: 1032)))
        // A Pro Max phone on its side — still the phone.
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 956, height: 440)))
        XCTAssertFalse(BookSpread.isSpread(CGSize(width: 440, height: 956)))
    }

    func testTheFoldIsTheScreensMiddleNotTheContents() {
        // The Duo open: content 867 pt wide, the system column on the right.
        let window = BookSpread.Window(size: CGSize(width: 951, height: 669), leadingInset: 0)
        XCTAssertEqual(window.fold, 476)
        // The right page runs from the fold to the content's edge.
        XCTAssertEqual(BookSpread.rightPage(pageWidth: 867, fold: window.fold), 391)
        // A leading inset moves the fold in the page's own coordinates.
        XCTAssertEqual(BookSpread.Window(size: CGSize(width: 951, height: 669), leadingInset: 20).fold, 456)
        // The page fills the window (less the system column): a spread; its
        // right page starts at the fold.
        let page = BookSpread.Window(size: CGSize(width: 951, height: 669), leadingInset: 0, contentWidth: 867)
        XCTAssertEqual(page.rightPage, 391)
        // A popup on the open Duo is not a spread.
        let popup = BookSpread.Window(size: CGSize(width: 951, height: 669), leadingInset: 160, contentWidth: 620)
        if ProcessInfo.processInfo.environment["HOOPWISE_BOOK_SPREAD"] == nil {
            XCTAssertTrue(page.isSpread)
            XCTAssertFalse(popup.isSpread)
        }
        // Never a column too narrow to use, on either side.
        XCTAssertEqual(BookSpread.rightPage(pageWidth: 600, fold: 500), 300)
        XCTAssertEqual(BookSpread.rightPage(pageWidth: 700, fold: 100), 400)
    }
}
