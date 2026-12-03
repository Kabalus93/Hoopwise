import XCTest
import SwiftUI
@testable import Hoopwise

/// Each age has its own colour, and a colour the coach picked is never replaced.
@MainActor
final class AgePaletteTests: XCTestCase {

    func testNoTwoAgesShareAColour() {
        let colours = CustomAgeCategory.defaults.map { $0.colorHex.uppercased() }
        XCTAssertEqual(Set(colours).count, colours.count)
        XCTAssertEqual(colours.count, 8)
    }

    func testAnOldDefaultMovesToItsAgesColourAndACoachsPickStays() {
        var stored = CustomAgeCategory(name: "Under 12", shortName: "u12", minAge: 10, maxAge: 11, colorHex: "#ffe066")
        XCTAssertEqual(AgePalette.refreshed(stored)?.colorHex, AgePalette.hex("U12"))

        stored.colorHex = "#E94560"                       // the coach's own choice
        XCTAssertNil(AgePalette.refreshed(stored))

        stored.colorHex = AgePalette.hex("U12")           // already moved
        XCTAssertNil(AgePalette.refreshed(stored))

        let custom = CustomAgeCategory(name: "Girls", shortName: "G", minAge: 8, maxAge: 12, colorHex: "#FFE066")
        XCTAssertNil(AgePalette.refreshed(custom))       // not one of the app's ages
    }

    func testAColourSaysWhoWearsIt() {
        let all = CustomAgeCategory.defaults
        let u10 = all.first { $0.shortName == "U10" }!
        XCTAssertEqual(AgePalette.owner(of: AgePalette.hex("U8"), in: all, except: u10.id)?.shortName, "U8")
        XCTAssertNil(AgePalette.owner(of: u10.colorHex, in: all, except: u10.id))
    }

    func testTheBadgeIsReadableOnAPaleColour() {
        XCTAssertNotEqual(AgeBadge.ink(on: Color(hex: AgePalette.hex("U6"))), .white)
        XCTAssertEqual(AgeBadge.ink(on: Color(hex: AgePalette.hex("U16"))), .white)
    }
}
