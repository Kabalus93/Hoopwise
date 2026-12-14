import Foundation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// Lifted from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

extension DrawnFace {
    private static let pngCache: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.countLimit = 400
        return cache
    }()

    /// `pngData` remembered per face and size — avatars ask on every draw.
    static func cachedPNG(_ face: DrawnFace, side: CGFloat) -> Data? {
        let parts = face.parts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
        let key = "\(face.style.rawValue)|\(Int(side))|\(parts)" as NSString
        if let hit = pngCache.object(forKey: key) { return hit as Data }
        guard let data = face.pngData(side: side) else { return nil }
        pngCache.setObject(data as NSData, forKey: key)
        return data
    }

    /// The face as a square PNG with a CLEAR background — what the player
    /// card takes as a cut-out photo (the level colour shows behind it).
    func pngData(side: CGFloat = 800, framing: Framing = .portrait) -> Data? {
        #if !canImport(UIKit)
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        return MacBitmap.image(size: rect.size) { draw(in: $0, rect: rect, framing: framing) }?.pngData()
        #else
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        return UIGraphicsImageRenderer(size: rect.size, format: format).pngData { context in
            draw(in: context.cgContext, rect: rect, framing: framing)
        }
        #endif
    }
}
