import Foundation
import Photos

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

/// THE MAC VAULT TAKES FILES (3 Dec 2026, Luther: "do the same for the media
/// vault on the Mac" — after roll-call photos moved into Photos). On a Mac the
/// coach's pictures are often files in Finder, not in Photos. A file added to
/// a vault (Add from Files…, or dropped on the card) is IMPORTED INTO PHOTOS
/// first — the vault only ever names Photos assets, by their iCloud id — so
/// it reaches the iPhone and iPad like any other vault photo. The file in
/// Finder is left where it is.
@MainActor
enum VaultFileImport {
    static let types: [UTType] = [.image, .movie]

    /// Imports the files into Photos; the new photos' local identifiers.
    static func importIntoPhotos(_ urls: [URL]) async -> [String] {
        guard !urls.isEmpty, await PhotoVault.requestAccess() else { return [] }
        var ids: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let type = UTType(filenameExtension: url.pathExtension)
            let isVideo = type?.conforms(to: .movie) == true
            guard isVideo || type?.conforms(to: .image) == true else { continue }
            var placeholder: String?
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    let options = PHAssetResourceCreationOptions()
                    options.shouldMoveFile = false
                    options.originalFilename = url.lastPathComponent
                    request.addResource(with: isVideo ? .video : .photo, fileURL: url, options: options)
                    placeholder = request.placeholderForCreatedAsset?.localIdentifier
                }
            } catch {
                debugLog("📷 vault import \(url.lastPathComponent): \(error)")
            }
            if let placeholder { ids.append(placeholder) }
        }
        return ids
    }
}
