import Foundation
import SwiftUI
#if os(iOS)
import UIKit
import Photos
#elseif os(macOS)
import AppKit
#endif

// MARK: - Photo Capture Manager
/// Handles photo capture and compression for attendance photos.
///
/// **Path storage policy:** photos are persisted at `Documents/AttendancePhotos/`
/// and the *relative subpath* (e.g. `"AttendancePhotos/attendance_<id>.jpg"`)
/// is stored on `SessionEvent.attendancePhotoPath`. Absolute paths are not
/// stored because the iOS app container UUID changes across reinstalls and
/// some updates, which would silently break every saved photo.
///
/// `loadAttendancePhoto(from:)` accepts either form for backward compatibility
/// with sessions saved before this change — it strips any container prefix
/// and resolves against the *current* Documents directory.
class PhotoCaptureManager {
    static let shared = PhotoCaptureManager()

    private init() {}

    private static let attendanceFolder = "AttendancePhotos"

    /// Current `Documents/AttendancePhotos` URL. Computed each call so the
    /// container UUID is always fresh.
    private var attendancePhotosDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = documents.appendingPathComponent(Self.attendanceFolder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A unique relative path per capture lets a late Photos callback
    /// distinguish the original file from a subsequent retake.
    private func relativePath(forSession sessionId: UUID) -> String {
        "\(Self.attendanceFolder)/attendance_\(sessionId.uuidString)_\(UUID().uuidString).jpg"
    }

    // MARK: - Save Compressed Photo
    /// Saves a photo with aggressive compression to minimize storage
    /// Target: ~200KB per photo (vs typical 2-5MB)
    func saveAttendancePhoto(_ image: PlatformImage, for sessionId: UUID) -> String? {
        #if os(iOS)
        return saveAttendancePhotoiOS(image, for: sessionId)
        #elseif os(macOS)
        return saveAttendancePhotomacOS(image, for: sessionId)
        #endif
    }
    
    #if os(iOS)
    private func saveAttendancePhotoiOS(_ image: UIImage, for sessionId: UUID) -> String? {
        // 2048 px wide at 0.8 (6 Dec 2026, Luther: the shared roll-call photo
        // looked soft — it was 1024 px squeezed to 200 KB). This file is only
        // the device's own copy; the original goes into Photos.
        let resizedImage = resizeImage(image, maxWidth: 2048)

        guard let imageData = resizedImage.jpegData(compressionQuality: 0.8) else {
            debugLog("❌ Failed to compress image")
            return nil
        }

        // Further compress if still too large (target: 200KB)
        let finalData = compressToTargetSize(imageData, targetSizeKB: 900, image: resizedImage)

        let relative = relativePath(forSession: sessionId)
        let filePath = attendancePhotosDirectory.appendingPathComponent((relative as NSString).lastPathComponent)

        do {
            try finalData.write(to: filePath, options: .atomic)
            let sizeKB = Double(finalData.count) / 1024.0
            debugLog("✅ Saved attendance photo: \(relative) (\(String(format: "%.1f", sizeKB))KB)")
            // Return the *relative* path so the stored value survives container
            // UUID changes across reinstalls.
            return relative
        } catch {
            debugLog("❌ Failed to save photo: \(error)")
            return nil
        }
    }
    
    private func resizeImage(_ image: UIImage, maxWidth: CGFloat) -> UIImage {
        let size = image.size
        
        if size.width <= maxWidth {
            return image
        }
        
        let ratio = maxWidth / size.width
        let newSize = CGSize(width: maxWidth, height: size.height * ratio)
        
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let resizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return resizedImage ?? image
    }
    
    private func compressToTargetSize(_ data: Data, targetSizeKB: Int, image: UIImage) -> Data {
        var currentData = data
        var quality: CGFloat = 0.8
        
        // If already under target, return as-is
        if data.count <= targetSizeKB * 1024 {
            return data
        }
        
        // Progressively reduce quality until under target
        while currentData.count > targetSizeKB * 1024 && quality > 0.5 {
            quality -= 0.1
            if let compressed = image.jpegData(compressionQuality: quality) {
                currentData = compressed
            }
        }
        
        return currentData
    }
    #else
    /// The Mac keeps the same copy as the phone: 2048 px wide, JPEG 0.8,
    /// stepped down to ~900 KB. Resized with ImageIO's thumbnailer.
    private func saveAttendancePhotomacOS(_ image: NSImage, for sessionId: UUID) -> String? {
        guard let cg = image.bitmap else { return nil }
        let scaled: CGImage
        if cg.width > 2048,
           let source = CGImageSourceCreateWithData(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])! as CFData, nil),
           let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                      kCGImageSourceThumbnailMaxPixelSize: 2048] as CFDictionary) {
            scaled = thumb
        } else {
            scaled = cg
        }
        let resized = NSImage(cgImage: scaled)
        guard var data = resized.jpegData(compressionQuality: 0.8) else { return nil }
        var quality: CGFloat = 0.8
        while data.count > 900 * 1024 && quality > 0.5 {
            quality -= 0.1
            if let smaller = resized.jpegData(compressionQuality: quality) { data = smaller }
        }
        let relative = relativePath(forSession: sessionId)
        let filePath = attendancePhotosDirectory.appendingPathComponent((relative as NSString).lastPathComponent)
        do {
            try data.write(to: filePath, options: .atomic)
            return relative
        } catch {
            debugLog("❌ Failed to save photo: \(error)")
            return nil
        }
    }
    #endif
    
    
    // MARK: - Load Photo
    /// Resolves `path` to an absolute file path under the *current* Documents
    /// directory and loads the image. Tolerates stored values from before the
    /// container-safe migration:
    ///   1. Relative form (`AttendancePhotos/attendance_<id>.jpg`) — preferred.
    ///   2. Absolute form pointing at a still-valid container path.
    ///   3. Stale absolute form from an old container — strips up to
    ///      `AttendancePhotos/` and re-resolves.
    ///   4. Bare filename — searches Documents/AttendancePhotos.
    /// Returns nil only when no candidate exists on disk.
    /// When the attendance photo was taken: its file is written at the
    /// shutter (and rewritten on a retake), so the file's date is the
    /// moment of the picture. Nil when the file cannot be found.
    func attendancePhotoTakenDate(from path: String) -> Date? {
        if let ref = RollCallPhotoRef(stored: path) { return ref.takenAt }
        guard let resolved = resolveAttendancePhotoPath(path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: resolved) else { return nil }
        return (attributes[.modificationDate] as? Date) ?? (attributes[.creationDate] as? Date)
    }

    func loadAttendancePhoto(from path: String) -> PlatformImage? {
        // A Photos reference: this device's cached copy, when it has one
        // (RollCallPhotos.image(for:) fetches it from Photos).
        if let ref = RollCallPhotoRef(stored: path) {
            return PlatformImage(contentsOfFile: RollCallPhotos.cacheURL(for: ref).path)
        }
        guard let resolved = resolveAttendancePhotoPath(path) else {
            debugLog("⚠️ Attendance photo not found for stored path: \(path)")
            return nil
        }
        #if os(iOS)
        return UIImage(contentsOfFile: resolved)
        #elseif os(macOS)
        return NSImage(contentsOfFile: resolved)
        #endif
    }

    /// Returns the canonical relative path the model *should* store for this
    /// photo, given whatever historical value is currently on disk. Callers
    /// can use this to opportunistically rewrite legacy absolute paths to
    /// the migration-safe relative form. Returns nil when the photo can't
    /// be located on disk.
    func canonicalRelativePath(for storedPath: String) -> String? {
        let trimmed = storedPath.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              let resolved = resolveAttendancePhotoPath(trimmed) else { return nil }
        // Already in the relative form we want? Hand it back unchanged.
        if !trimmed.hasPrefix("/") {
            return trimmed
        }
        // Convert the resolved absolute path back to "AttendancePhotos/<file>".
        let url = URL(fileURLWithPath: resolved)
        return "\(Self.attendanceFolder)/\(url.lastPathComponent)"
    }

    /// Locate a photo on disk regardless of whether its stored value is
    /// relative, absolute-fresh, or absolute-stale.
    private func resolveAttendancePhotoPath(_ stored: String) -> String? {
        let fm = FileManager.default

        // (1) Stored as a relative path → resolve against current Documents.
        if !stored.hasPrefix("/") {
            let absolute = attendancePhotosDirectory
                .deletingLastPathComponent() // back to Documents
                .appendingPathComponent(stored)
                .path
            if fm.fileExists(atPath: absolute) {
                return absolute
            }
            // Maybe the relative form is just `attendance_<id>.jpg` without
            // the folder prefix — try inside the folder directly.
            let inFolder = attendancePhotosDirectory
                .appendingPathComponent(stored)
                .path
            if fm.fileExists(atPath: inFolder) {
                return inFolder
            }
        }

        // (2) Absolute path that's still valid (same container).
        if fm.fileExists(atPath: stored) {
            return stored
        }

        // (3) Absolute but stale — strip up to "AttendancePhotos/" and
        // re-resolve against the current container.
        if let range = stored.range(of: "/\(Self.attendanceFolder)/") {
            let suffix = stored[range.upperBound...]
            let candidate = attendancePhotosDirectory.appendingPathComponent(String(suffix)).path
            if fm.fileExists(atPath: candidate) {
                return candidate
            }
        }

        // (4) Last-ditch: just the filename component, look in current folder.
        let filename = (stored as NSString).lastPathComponent
        if !filename.isEmpty {
            let candidate = attendancePhotosDirectory.appendingPathComponent(filename).path
            if fm.fileExists(atPath: candidate) {
                return candidate
            }
        }

        return nil
    }

    // MARK: - Save to Photo Library
    #if os(iOS)
    /// Saves an image to the user's Photos library after requesting add-only
    /// authorization. Completion is called on the main queue. Used by the
    /// session attendance "Export" flow that watermarks the roll-call photo
    /// before sharing in WeChat.
    func saveImageToPhotoLibrary(_ image: UIImage, completion: @escaping (Result<Void, Error>) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(
                        domain: "PhotoCaptureManager",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Photo library permission denied"]
                    )))
                }
                return
            }
            // Written as a JPEG at 0.92 — `creationRequestForAsset(from:)`
            // lets the system pick a much lower quality.
            let data = image.jpegData(compressionQuality: 0.92)
            PHPhotoLibrary.shared().performChanges {
                if let data {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                } else {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    if success {
                        completion(.success(()))
                    } else {
                        completion(.failure(error ?? NSError(
                            domain: "PhotoCaptureManager",
                            code: 2,
                            userInfo: [NSLocalizedDescriptionKey: "Save failed"]
                        )))
                    }
                }
            }
        }
    }
    #endif

    // MARK: - Delete Photo
    func deleteAttendancePhoto(at path: String) {
        if let resolved = resolveAttendancePhotoPath(path) {
            try? FileManager.default.removeItem(atPath: resolved)
            debugLog("🗑️ Deleted attendance photo at \(resolved)")
        } else {
            debugLog("⚠️ deleteAttendancePhoto: nothing on disk for \(path)")
        }
    }
    
    // MARK: - Get Storage Info
    func getAttendancePhotosSize() -> String {
        let photosPath = attendancePhotosDirectory

        guard let files = try? FileManager.default.contentsOfDirectory(at: photosPath, includingPropertiesForKeys: [.fileSizeKey]) else {
            return "0 KB"
        }

        var totalSize: Int64 = 0
        for file in files {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                totalSize += Int64(size)
            }
        }

        let sizeKB = Double(totalSize) / 1024.0
        let sizeMB = sizeKB / 1024.0

        if sizeMB > 1 {
            return String(format: "%.1f MB", sizeMB)
        } else {
            return String(format: "%.0f KB", sizeKB)
        }
    }
}

// Note: PlatformImage typealias is defined in FlightySessionRootView.swift
