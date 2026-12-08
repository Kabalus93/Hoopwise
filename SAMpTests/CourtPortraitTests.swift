import XCTest
import UIKit
@testable import Hoopwise

/// A cut-out whose shoulders ran off the photo it came from ends in a
/// straight line; on the court card that line is softened away.
final class CourtPortraitTests: XCTestCase {
    /// A drawn cut-out: a head, and shoulders touching both sides and the foot.
    private func cutOut() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400), format: format).image { _ in
            UIColor.systemRed.setFill()
            UIBezierPath(ovalIn: CGRect(x: 140, y: 40, width: 120, height: 150)).fill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 220, width: 400, height: 180), cornerRadius: 0).fill()
        }
    }

    private func alpha(_ image: UIImage, x: Int, y: Int) -> UInt8 {
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: -x, y: y - cg.height + 1, width: cg.width, height: cg.height))
        return px[3]
    }

    func testThePhotosOwnEdgeIsSoftenedAndTheMiddleIsKept() throws {
        let framed = try XCTUnwrap(CourtPortrait.framed(cutOut(), aspect: 1.2))
        let w = framed.cgImage!.width, h = framed.cgImage!.height
        // The figure is framed with a little air, so the photo's own left
        // edge sits just inside the frame: find the first column with ink.
        let y = Int(Double(h) * 0.85)
        let first = try XCTUnwrap((0..<w).first { alpha(framed, x: $0, y: y) > 0 })
        XCTAssertGreaterThan(first, 0, "the source edge falls inside the frame")
        XCTAssertLessThan(alpha(framed, x: first + 1, y: y), 60, "the edge melts away")
        XCTAssertGreaterThan(alpha(framed, x: w / 2, y: y), 240, "the middle of the shoulders is untouched")
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PORTRAIT"] == "1" {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("court-portrait.png")
            try framed.pngData()?.write(to: url)
            print("court portrait:", url.path)
        }
    }
}
