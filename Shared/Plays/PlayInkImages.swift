import Foundation
import PencilKit

// KEPT ANNOTATIONS (19 Nov 2026, Luther: "annotations can stay saved if I so
// choose"). A step stores its ink at `JournalPlayDiagram.inkScale` points a
// metre of the court drawing; these move it to and from a court drawn at `s`
// points a metre, and keep the rendered image so playback does not decode
// the drawing every frame.
enum PlayInkImages {
    /// The stored ink as it sits on a court drawn at `s` points a metre.
    static func drawing(_ data: Data?, scale s: CGFloat) -> PKDrawing {
        guard let data, let stored = try? PKDrawing(data: data) else { return PKDrawing() }
        let k = s / JournalPlayDiagram.inkScale
        return stored.transformed(using: CGAffineTransform(scaleX: k, y: k))
    }

    /// Ink drawn on a court at `s` points a metre, as the step stores it
    /// (nil when there is none).
    static func data(_ drawing: PKDrawing, scale s: CGFloat) -> Data? {
        guard !drawing.strokes.isEmpty, s > 0 else { return nil }
        let k = JournalPlayDiagram.inkScale / s
        return drawing.transformed(using: CGAffineTransform(scaleX: k, y: k)).dataRepresentation()
    }

    private static let cache = NSCache<NSString, PlatformImage>()

    /// The ink rendered over a court drawn at `s` points a metre in `size`.
    static func image(_ data: Data, scale s: CGFloat, size: CGSize) -> PlatformImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let key = "\(data.hashValue)-\(Int(size.width))x\(Int(size.height))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let drawn = drawing(data, scale: s)
        guard !drawn.strokes.isEmpty else { return nil }
        let image = drawn.image(from: CGRect(origin: .zero, size: size), scale: 2)
        cache.setObject(image, forKey: key)
        return image
    }
}


