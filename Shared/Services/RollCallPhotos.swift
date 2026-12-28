import CryptoKit
import Foundation
import Photos
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// ROLL-CALL PHOTOS LIVE IN PHOTOS (3 Dec 2026, Luther: "the roll call on
/// device should store photos on the photos app and work like the media
/// library does. this way this syncs and is visible across devices").
///
/// Until now the photo was a compressed file in the app's Documents folder
/// and the session's synced `attendancePhotoPath` named that file — so the
/// iPad and the Mac saw a path to a file only the phone had. Now the photo
/// goes into the coach's Photos library (album Photos › Hoopsidian › Roll
/// calls, like the media vault's athlete albums) and `attendancePhotoPath`
/// holds a REFERENCE: the photo's iCloud Photos identifier (which every
/// device turns back into its own photo, as the vault does), the identifier
/// on the device that took it, when it was taken and the session. No schema
/// change — it is the same String column, `photos:` + base64 JSON.
///
/// A local copy is kept as a CACHE beside the old files, named by the photo
/// (so a retake on another device is not shadowed by a stale copy). Without
/// Photos permission the old behaviour stands: a file on this device only.
nonisolated struct RollCallPhotoRef: Codable, Equatable, Sendable {
    var localId: String
    var cloudId: String?
    var takenAt: Date
    var sessionId: UUID

    static let prefix = "photos:"

    var stored: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = (try? encoder.encode(self)) ?? Data()
        return Self.prefix + data.base64EncodedString()
    }

    init(localId: String, cloudId: String?, takenAt: Date, sessionId: UUID) {
        self.localId = localId
        self.cloudId = cloudId
        self.takenAt = takenAt
        self.sessionId = sessionId
    }

    init?(stored: String?) {
        guard let stored, stored.hasPrefix(Self.prefix),
              let data = Data(base64Encoded: String(stored.dropFirst(Self.prefix.count))) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let ref = try? decoder.decode(Self.self, from: data) else { return nil }
        self = ref
    }

    static func isReference(_ stored: String?) -> Bool { stored?.hasPrefix(prefix) == true }

    /// The local cache's file name — keyed by the photo, not only the session.
    var cacheFileName: String {
        let digest = SHA256.hash(data: Data(localId.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
        return "rollcall_\(sessionId.uuidString)_\(digest).jpg"
    }
}

@MainActor
enum RollCallPhotos {
    static let albumName = "Roll calls"

    // MARK: Cache

    private static var cacheFolder: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = documents.appendingPathComponent("AttendancePhotos")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    nonisolated static func cacheURL(for ref: RollCallPhotoRef) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("AttendancePhotos").appendingPathComponent(ref.cacheFileName)
    }

    private static func writeCache(_ image: PlatformImage, for ref: RollCallPhotoRef) {
        _ = cacheFolder
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        try? data.write(to: cacheURL(for: ref), options: .atomic)
    }

    // MARK: Saving

    /// Puts the photo in Photos and returns the reference to store, or nil
    /// when Photos cannot be written (no permission) — the caller keeps the
    /// local file then.
    static func save(_ image: PlatformImage, for sessionId: UUID, takenAt: Date = Date()) async -> String? {
        guard await PhotoVault.requestAccess() else { return nil }
        guard let localId = await createAsset(image, takenAt: takenAt) else { return nil }
        let ref = RollCallPhotoRef(localId: localId, cloudId: cloudId(for: localId), takenAt: takenAt, sessionId: sessionId)
        writeCache(image, for: ref)
        PhotoVault.file(localIds: [localId], inAlbumNamed: albumName)
        return ref.stored
    }

    private static func createAsset(_ image: PlatformImage, takenAt: Date) async -> String? {
        var placeholderId: String?
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                request.creationDate = takenAt
                placeholderId = request.placeholderForCreatedAsset?.localIdentifier
            }
        } catch {
            debugLog("📷 roll call: could not add to Photos — \(error)")
            return nil
        }
        return placeholderId
    }

    private static func cloudId(for localId: String) -> String? {
        let mappings = PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: [localId])
        if case .success(let cloud)? = mappings[localId] { return cloud.stringValue }
        return nil
    }

    // MARK: Reading

    /// The roll-call photo for a stored value: a Photos reference (the local
    /// cache first, else the photo from this device's library — downloaded
    /// from iCloud when needed), or an old local file.
    static func image(for stored: String?) async -> PlatformImage? {
        guard let stored, !stored.isEmpty else { return nil }
        guard let ref = RollCallPhotoRef(stored: stored) else {
            return PhotoCaptureManager.shared.loadAttendancePhoto(from: stored)
        }
        if let cached = PlatformImage(contentsOfFile: cacheURL(for: ref).path) { return cached }
        if !PhotoVault.hasAccess {
            guard await PhotoVault.requestAccess() else { return nil }
        }
        let entry = VaultPhoto(localId: ref.localId, cloudId: ref.cloudId, addedAt: ref.takenAt, takenAt: ref.takenAt)
        guard let asset = PhotoVault.assets(for: [entry]).first?.asset,
              let image = await PhotoVault.fullImage(asset, side: 2048) else { return nil }
        writeCache(image, for: ref)
        return image
    }

    /// The photo at its BEST for the shared export (6 Dec 2026, Luther:
    /// "higher quality too"): the original in Photos at its full pixel size
    /// — never the device's cache, which is a recompressed copy — else what
    /// `image(for:)` finds.
    static func exportImage(for stored: String?) async -> PlatformImage? {
        if let stored, let ref = RollCallPhotoRef(stored: stored), PhotoVault.hasAccess {
            let entry = VaultPhoto(localId: ref.localId, cloudId: ref.cloudId, addedAt: ref.takenAt, takenAt: ref.takenAt)
            if let asset = PhotoVault.assets(for: [entry]).first?.asset {
                let side = CGFloat(max(asset.pixelWidth, asset.pixelHeight))
                if side > 0, let original = await PhotoVault.fullImage(asset, side: min(side, 6000)) {
                    return original
                }
            }
        }
        return await image(for: stored)
    }

    /// When the photo was taken: the reference says; an old file's date.
    static func takenAt(for stored: String) -> Date? {
        if let ref = RollCallPhotoRef(stored: stored) { return ref.takenAt }
        return PhotoCaptureManager.shared.attendancePhotoTakenDate(from: stored)
    }

    /// Forget this device's copy. The photo itself stays in Photos — it is
    /// the coach's library, and other devices may show it.
    static func removeLocalCopy(for stored: String) {
        if let ref = RollCallPhotoRef(stored: stored) {
            try? FileManager.default.removeItem(at: cacheURL(for: ref))
        } else {
            PhotoCaptureManager.shared.deleteAttendancePhoto(at: stored)
        }
    }

    // MARK: Older photos

    /// Run once a launch, only when Photos is already allowed (never asks):
    /// roll-call photos still kept as a file on THIS device go into Photos
    /// and their sessions get the reference, so the other devices see them;
    /// a reference made before its iCloud identifier existed gets it now.
    static func upgradeStoredPhotos(_ dataManager: SwiftDataManager) async {
        guard PhotoVault.status == .authorized || PhotoVault.status == .limited else { return }
        var updates: [UUID: String] = [:]
        var originals: [UUID: String] = [:]
        var moved: [String] = []
        for session in dataManager.sessionEvents {
            guard let stored = session.attendancePhotoPath, !stored.isEmpty,
                  !stored.hasPrefix("http") else { continue }
            originals[session.id] = stored
            if var ref = RollCallPhotoRef(stored: stored) {
                guard ref.cloudId == nil else { continue }
                if let cloud = cloudId(for: ref.localId) {
                    ref.cloudId = cloud
                    updates[session.id] = ref.stored
                }
                continue
            }
            guard let image = PhotoCaptureManager.shared.loadAttendancePhoto(from: stored) else { continue }
            let taken = PhotoCaptureManager.shared.attendancePhotoTakenDate(from: stored) ?? session.startTime
            guard let localId = await createAsset(image, takenAt: taken) else { break }
            let ref = RollCallPhotoRef(localId: localId, cloudId: cloudId(for: localId), takenAt: taken, sessionId: session.id)
            writeCache(image, for: ref)
            updates[session.id] = ref.stored
            moved.append(localId)
        }
        if !moved.isEmpty { PhotoVault.file(localIds: moved, inAlbumNamed: albumName) }
        if !updates.isEmpty {
            dataManager.setAttendancePhotoReferences(updates, replacing: originals)
            debugLog("📷 roll call: \(moved.count) photos moved to Photos, \(updates.count - moved.count) references completed")
        }
    }
}

import SwiftUI

/// Shows a roll-call photo from its stored value, loading it from Photos when
/// this device has no copy yet.
struct RollCallPhotoLoader<Content: View, Placeholder: View>: View {
    let stored: String
    @ViewBuilder var content: (PlatformImage) -> Content
    @ViewBuilder var placeholder: (_ failed: Bool) -> Placeholder
    @State private var image: PlatformImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image { content(image) } else { placeholder(failed) }
        }
        .task(id: stored) {
            failed = false
            image = PhotoCaptureManager.shared.loadAttendancePhoto(from: stored)
            guard image == nil else { return }
            image = await RollCallPhotos.image(for: stored)
            failed = image == nil
        }
    }
}
