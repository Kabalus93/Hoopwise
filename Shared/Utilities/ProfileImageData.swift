import Foundation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

// MARK: - Thumbnail Generation
/// Produce a small copy (~`maxDimension` pt at 3×) suitable for inline storage
/// on a record, so list rows render instantly without decoding the full photo.
/// A cut-out photo keeps its transparency (PNG) so its level colour can be
/// painted behind it (ProfilePhotoEncoding).
func makeProfileThumbnailData(from imageData: Data, maxDimension: CGFloat = 120) -> Data? {
    ProfilePhotoEncoding.thumbnail(from: imageData, maxDimension: Int(maxDimension * 3))
}

// MARK: - Decoding ahead of the screen

/// A photo decoded NOW (off the main thread when called from one), so the
/// first frame that draws it does not pay for it. A cut-out's HEIC takes
/// ~2 ms to decode against a JPEG's ~0.3 ms; this keeps that out of scrolling.
nonisolated func decodedProfileImage(_ data: Data) -> CacheImage? {
    #if canImport(UIKit)
    guard let image = UIImage(data: data) else { return nil }
    return image.preparingForDisplay() ?? image
    #else
    return CacheImage(data: data)
    #endif
}
