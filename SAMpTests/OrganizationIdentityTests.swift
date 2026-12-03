import XCTest
import UIKit
@testable import Hoopwise

/// The organization's identity (4 Dec 2026): synced in one drill-media row,
/// read by every card, poster and report through OrganizationStore.
@MainActor
final class OrganizationIdentityTests: XCTestCase {
    override func tearDown() {
        OrganizationStore.set(OrganizationIdentity(), logo: nil)
        super.tearDown()
    }

    private func samplePNG(side: CGFloat = 200) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        return renderer.pngData { ctx in
            UIColor.orange.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }

    func testTheIdentityRoundTripsThroughItsStoredForm() {
        var identity = OrganizationIdentity()
        identity.name = "Kuxun Basketball"
        identity.chineseName = "酷迅篮球"
        identity.colorHex = "#F5821F"
        identity.wechat = "kuxun"
        let decoded = OrganizationIdentity.decode(caption: identity.storedCaption)
        XCTAssertEqual(decoded, identity)
        XCTAssertNil(OrganizationIdentity.decode(caption: "Corner shot"))
        XCTAssertEqual(identity.displayName(chinese: true), "酷迅篮球")
        XCTAssertEqual(identity.displayName(chinese: false), "Kuxun Basketball")
    }

    func testTheLogoIsKeptAsASmallPNG() throws {
        let big = samplePNG(side: 3000)
        let prepared = try XCTUnwrap(OrganizationIdentity.preparedLogo(from: big))
        XCTAssertLessThanOrEqual(prepared.count, OrganizationIdentity.maxLogoBytes)
        XCTAssertEqual(Array(prepared.prefix(4)), [0x89, 0x50, 0x4E, 0x47])   // PNG
        let image = try XCTUnwrap(UIImage(data: prepared))
        XCTAssertLessThanOrEqual(max(image.size.width * image.scale, image.size.height * image.scale), 1024)
        XCTAssertEqual(OrganizationIdentity.decodeLogo(OrganizationIdentity.storedLogo(prepared)), prepared)
    }

    func testSavingStoresItAndTheAcademyNameFollows() {
        let manager = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity()
        identity.name = "Kuxun Basketball"
        let logo = samplePNG()
        manager.saveOrganization(identity, logo: logo)
        XCTAssertEqual(ProgramGuideStore.academyName, "Kuxun Basketball")
        XCTAssertNotNil(OrganizationStore.logo)

        // A fresh read from the store gives the same identity and logo.
        OrganizationStore.set(OrganizationIdentity(), logo: nil)
        manager.loadOrganization()
        XCTAssertEqual(OrganizationStore.identity.name, "Kuxun Basketball")
        XCTAssertEqual(OrganizationStore.logoData, logo)

        // A second save updates the same record, never a second one.
        identity.tagline = "Play smart"
        manager.saveOrganization(identity, logo: nil)
        OrganizationStore.set(OrganizationIdentity(), logo: nil)
        manager.loadOrganization()
        XCTAssertEqual(OrganizationStore.identity.tagline, "Play smart")
        XCTAssertNil(OrganizationStore.logoData)
    }
}
