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

    /// A drawn face's hair runs wider than the card's photo area; the frame
    /// keeps the whole figure (8 Dec 2026, Luther: Chén's hair was cut).
    func testACutOutKeepsItsWholeWidth() throws {
        var widest = 0.0
        for _ in 0..<12 {
            let face = DrawnFace.automatic(seed: UUID())
            let data = try XCTUnwrap(face.pngData(side: 800))
            let image = try XCTUnwrap(UIImage(data: data))
            let framed = try XCTUnwrap(CourtPortrait.framed(image, aspect: 1.2))
            let w = Double(framed.cgImage!.width), h = Double(framed.cgImage!.height)
            widest = max(widest, w / h)
            // Ink must not touch the frame's left or right edge (nothing cut).
            let y = Int(h * 0.5)
            XCTAssertEqual(alpha(framed, x: 0, y: y), 0, "left edge cuts the figure")
            XCTAssertEqual(alpha(framed, x: Int(w) - 1, y: y), 0, "right edge cuts the figure")
            if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PORTRAIT"] == "1" {
                let dir = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory; let url = dir.appendingPathComponent("drawn-\(UUID().uuidString.prefix(4)).png")
                try framed.pngData()?.write(to: url)
                print("drawn portrait:", url.path)
            }
        }
        XCTAssertGreaterThanOrEqual(widest, 1.19)
    }

    /// On a device Vision finds the face. A head-and-shoulders cut-out must
    /// still fill the card's height (8 Dec 2026: framing by the face alone
    /// left the lower half empty and the child small on his iPad).
    func testWithAFaceFoundTheCutOutStillFillsTheHeight() throws {
        let side = 800.0
        // A drawn head-and-shoulders: head 30 % of the photo, shoulders to its foot.
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; return f
        }()).image { _ in
            UIColor.black.setFill()
            UIBezierPath(ovalIn: CGRect(x: 280, y: 120, width: 240, height: 290)).fill()
            UIBezierPath(roundedRect: CGRect(x: 60, y: 440, width: 680, height: 360), cornerRadius: 160).fill()
        }
        let data = try XCTUnwrap(image.pngData())
        let decoded = try XCTUnwrap(UIImage(data: data))
        // Vision's face box: eyebrows to chin.
        let face = CGRect(x: 310 / side, y: 210 / side, width: 180 / side, height: 180 / side)
        let framed = try XCTUnwrap(CourtPortrait.framed(decoded, aspect: 1.2, face: face))
        let w = Int(framed.cgImage!.width), h = Int(framed.cgImage!.height)
        // The shoulders reach the bottom of the frame: no empty lower half.
        XCTAssertGreaterThan(alpha(framed, x: w / 2, y: h - 3), 0, "the figure stops before the card's foot")
        // The head sits near the top, not lost in air above it.
        XCTAssertGreaterThan(alpha(framed, x: w / 2, y: h / 5), 0, "too much air above the head")
        XCTAssertEqual(alpha(framed, x: w / 2, y: 2), 0, "the hair is cut at the top")
    }
    /// A tight headshot (a big face, short shoulders) — the face cap made the
    /// frame taller than the figure and left empty space under the shoulders.
    /// 13 Dec 2026 (Luther, a broadcast card as the model): the figure starts
    /// at the foot and the head ends a few pixels under the top.
    func testATightHeadshotStartsAtTheFootAndEndsJustUnderTheTop() throws {
        let side = 800.0
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; return f
        }()).image { _ in
            UIColor.black.setFill()
            UIBezierPath(ovalIn: CGRect(x: 230, y: 60, width: 340, height: 400)).fill()
            UIBezierPath(roundedRect: CGRect(x: 120, y: 430, width: 560, height: 130), cornerRadius: 50).fill()
        }
        let decoded = try XCTUnwrap(UIImage(data: try XCTUnwrap(image.pngData())))
        let face = CGRect(x: 270 / side, y: 200 / side, width: 260 / side, height: 240 / side)
        let framed = try XCTUnwrap(CourtPortrait.framed(decoded, aspect: 1.2, face: face))
        let w = Int(framed.cgImage!.width), h = Int(framed.cgImage!.height)
        XCTAssertGreaterThan(alpha(framed, x: w / 2, y: h - 2), 0, "empty space under the shoulders")
        let firstInk = try XCTUnwrap((0..<h).first { alpha(framed, x: w / 2, y: $0) > 0 })
        XCTAssertGreaterThan(firstInk, 0, "the hair is cut at the top")
        XCTAssertLessThan(Double(firstInk) / Double(h), 0.06, "too much air above the head")
    }
}
