import XCTest
import SwiftUI
@testable import Hoopwise

/// Audit (index-bound fields): a row's binding read after the row was deleted.
@MainActor
final class SafeIndexBindingTests: XCTestCase {
    func testARowsBindingReadAfterTheRowIsGoneDoesNotCrash() {
        var list = ["a", "b", "c"]
        let all = Binding(get: { list }, set: { list = $0 })
        let last = all.safe(2)
        XCTAssertEqual(last.wrappedValue, "c")
        list.removeLast()                      // the row is deleted…
        XCTAssertEqual(last.wrappedValue, "")  // …and its binding read once more
        last.wrappedValue = "late write"
        XCTAssertEqual(list, ["a", "b"], "a write to a gone row is ignored")
        all.safe(0).wrappedValue = "A"
        XCTAssertEqual(list, ["A", "b"])
    }
}
