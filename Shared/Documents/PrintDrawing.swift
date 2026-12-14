import CoreGraphics
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// What a page drawn with the platform's drawing (fonts, colours, attributed
// text, paths) needs on both apps (14 Dec 2026, the play sheet moved to
// Shared). On iOS every call is the UIKit call the page always made; on the
// Mac the AppKit one, into a PDF context turned y-down like UIKit's.

#if canImport(UIKit)
typealias PrintBezier = UIBezierPath
#else
typealias PrintBezier = NSBezierPath

extension NSBezierPath {
    convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    }
}

extension NSColor {
    /// UIKit's names.
    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var tertiaryLabel: NSColor { .tertiaryLabelColor }
}

typealias NSStringDrawingOptions = NSString.DrawingOptions

extension NSFont {
    /// UIKit's line height.
    var lineHeight: CGFloat { ceil(ascender - descender + leading) }
}
#endif

enum PrintDrawing {
    /// A colour as it prints: the light appearance's.
    static func light(_ color: PlatformColor) -> PlatformColor {
        #if canImport(UIKit)
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        #else
        var out = color
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            out = color.usingColorSpace(.sRGB) ?? color
        }
        return out
        #endif
    }

    /// An image drawn upright in a y-down page.
    static func image(_ image: PlatformImage, in rect: CGRect) {
        #if canImport(UIKit)
        image.draw(in: rect)
        #else
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        #endif
    }

    static func fillOval(_ rect: CGRect, color: PlatformColor) {
        color.setFill()
        PrintBezier(ovalIn: rect).fill()
    }
}

#if os(macOS) && !targetEnvironment(macCatalyst)
/// A multi-page PDF drawn like UIGraphicsPDFRenderer: each page y-down, with
/// AppKit's drawing aimed at it (NSString / NSColor / NSBezierPath).
enum MacPDFPages {
    static func data(size: CGSize, count: Int, draw: (Int, CGContext) -> Void) -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let cg = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let previous = NSGraphicsContext.current
        for n in 0..<count {
            cg.beginPDFPage(nil)
            cg.saveGState()
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
            draw(n, cg)
            cg.restoreGState()
            cg.endPDFPage()
        }
        NSGraphicsContext.current = previous
        cg.closePDF()
        return data as Data
    }
}
#endif
