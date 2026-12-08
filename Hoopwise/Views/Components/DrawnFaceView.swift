import SwiftUI
import UIKit

/// A drawn face (Models/Faces/DrawnFace.swift) on an optional background —
/// vector all the way, so it stays sharp at any size and on paper.
struct DrawnFaceView: View {
    let face: DrawnFace
    var framing: DrawnFace.Framing = .portrait
    var background: Color? = nil

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            if let background { context.fill(Path(rect), with: .color(background)) }
            context.withCGContext { ctx in face.draw(in: ctx, rect: rect, framing: framing) }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Drawn face")
    }
}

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
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        return UIGraphicsImageRenderer(size: rect.size, format: format).pngData { context in
            draw(in: context.cgContext, rect: rect, framing: framing)
        }
    }
}
