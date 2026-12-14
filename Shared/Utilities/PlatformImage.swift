import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

#if canImport(UIKit)
typealias PlatformColor = UIColor
typealias PlatformFont = UIFont
#else
typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
#endif

extension Image {
    /// A SwiftUI image from the platform's image type.
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}

// The few UIImage conveniences the shared code relies on, given to NSImage on
// the native Mac. iOS keeps UIKit's own (PlatformImage is UIImage there), so
// nothing the iPhone or iPad draws changes.

#if os(macOS) && !targetEnvironment(macCatalyst)
extension NSImage {
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    /// The bitmap at the image's own pixel size.
    var bitmap: CGImage? {
        var rect = CGRect(origin: .zero, size: size)
        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    func jpegData(compressionQuality: CGFloat) -> Data? {
        guard let cg = bitmap else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        return rep.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
    }

    func pngData() -> Data? {
        guard let cg = bitmap else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
}

/// Draws a picture the way UIGraphicsImageRenderer does on iOS: points at
/// `scale` pixels each, origin at the TOP left, AppKit drawing (NSImage.draw,
/// NSAttributedString.draw, NSColor.setFill) aimed at the context.
enum MacBitmap {
    static func image(size: CGSize, scale: CGFloat = 1, opaque: Bool = false,
                      _ draw: (CGContext) -> Void) -> NSImage? {
        let width = max(1, Int((size.width * scale).rounded()))
        let height = max(1, Int((size.height * scale).rounded()))
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: alpha.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(context)
        NSGraphicsContext.current = previous
        guard let cg = context.makeImage() else { return nil }
        return NSImage(cgImage: cg, size: size)
    }
}
#endif
