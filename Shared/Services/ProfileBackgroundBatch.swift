import SwiftUI
import ImageIO
import OSLog
import CryptoKit

/// EVERY PHOTO AT ONCE (26 Nov 2026, Luther: "a button to auto remove
/// background from all photos and fill backgrounds"). Photos taken before the
/// level colours — or picked from the library — still carry their own
/// background, so no level shows behind them. This runs the same on-device
/// cut-out as the camera over every athlete photo that still has a
/// background, and stores the result transparent; the level colour is then
/// drawn behind it like any other.
///
/// IT CAN BE UNDONE (same day, Luther: "that's too high risk, I still want to
/// be able to undo"). Before a photo is replaced its ORIGINAL is put aside as
/// a file on this device (Application Support/PhotoOriginals/<athlete id>),
/// with a fingerprint of the cut-out written in its place. "Put the original
/// photos back" restores each original — but only where the athlete's photo
/// is still that cut-out, so a photo retaken since is never overwritten by an
/// older one. The originals are files on THIS device, not synced (a synced
/// original would be a schema field): undo works on the device that ran it.
/// A photo in which no person is found is left exactly as it was.
enum ProfileBackgroundBatch {
    /// Athletes whose photo still has its own background.
    static func candidates(in students: [Student]) -> [Student] {
        students.filter { student in
            guard let data = student.profileImageData else { return false }
            return !ProfilePhotoEncoding.isTransparent(data: data)
        }
    }

    /// The photo cut out, and its thumbnail. Nil when no person was found
    /// (always nil on the simulator — Vision's model does not run there).
    nonisolated static func cutOut(_ data: Data) -> (photo: Data, thumbnail: Data?)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              // Upright, at the stored size (a photo keeps its orientation in metadata).
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 2400,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary),
              let cutout = ProfileBackgroundRemoval.cutOut(image),
              let transparent = ProfileBackgroundRemoval.transparent(cutout),
              ProfilePhotoEncoding.isTransparent(transparent),
              let photo = ProfilePhotoEncoding.data(for: transparent, quality: 0.8) else { return nil }
        return (photo, ProfilePhotoEncoding.thumbnail(from: photo, maxDimension: 360))
    }
}

// MARK: - The originals, kept for undo

extension ProfileBackgroundBatch {
    private static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("PhotoOriginals", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func originalURL(_ id: UUID) -> URL? { folder?.appendingPathComponent(id.uuidString + ".original") }
    private static func markURL(_ id: UUID) -> URL? { folder?.appendingPathComponent(id.uuidString + ".cutout") }

    nonisolated static func fingerprint(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Puts the original aside before it is replaced. False = it could not be
    /// kept, and then the photo must NOT be replaced.
    static func keepOriginal(_ original: Data, cutout: Data, for id: UUID) -> Bool {
        guard let file = originalURL(id), let mark = markURL(id) else { return false }
        do {
            try original.write(to: file, options: .atomic)
            try Data(fingerprint(cutout).utf8).write(to: mark, options: .atomic)
            return true
        } catch {
            try? FileManager.default.removeItem(at: file)
            return false
        }
    }

    /// The athletes whose original can be put back now: an original is kept
    /// and their photo is still the cut-out made from it.
    static func restorable(in students: [Student]) -> [Student] {
        students.filter { student in
            guard let file = originalURL(student.id), let mark = markURL(student.id),
                  FileManager.default.fileExists(atPath: file.path),
                  let wanted = try? String(contentsOf: mark, encoding: .utf8),
                  let current = student.profileImageData else { return false }
            return fingerprint(current) == wanted
        }
    }

    static func original(for id: UUID) -> Data? {
        originalURL(id).flatMap { try? Data(contentsOf: $0) }
    }

    /// Once put back (or no longer wanted), the kept original goes.
    static func forgetOriginal(for id: UUID) {
        for url in [originalURL(id), markURL(id)].compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
    }
}

#if DEBUG
extension ProfileBackgroundBatch {
    /// HOOPWISE_PHOTO_BATCH=1 (demo store only): runs the batch at launch and
    /// logs counts to hoopwise.mac / background — no names, no photos.
    @MainActor static func debugRunIfAsked(dataManager: DataManager) {
        let mode = ProcessInfo.processInfo.environment["HOOPWISE_PHOTO_BATCH"]
        guard mode == "1" || mode == "undo", ScreenshotStore.url != nil else { return }
        let log = Logger(subsystem: "hoopwise.mac", category: "background")
        Task {
            try? await Task.sleep(for: .seconds(3))
            if mode == "undo" {
                // =undo: puts every restorable original back.
                var back = 0
                for student in restorable(in: dataManager.students) {
                    guard var stored = dataManager.students.first(where: { $0.id == student.id }),
                          let original = original(for: student.id) else { continue }
                    stored.profileImageData = original
                    stored.thumbnailImageData = makeProfileThumbnailData(from: original)
                    dataManager.updateStudent(stored)
                    forgetOriginal(for: student.id)
                    back += 1
                }
                log.notice("photoBatch undo back \(back, privacy: .public) candidates \(candidates(in: dataManager.students).count, privacy: .public) restorable \(restorable(in: dataManager.students).count, privacy: .public)")
                return
            }
            let ids = candidates(in: dataManager.students).map(\.id)
            log.notice("photoBatch candidates \(ids.count, privacy: .public) of \(dataManager.students.filter { $0.profileImageData != nil }.count, privacy: .public) photos")
            var done = 0, unchanged = 0
            for id in ids {
                guard var student = dataManager.students.first(where: { $0.id == id }), let data = student.profileImageData else { continue }
                let result = await Task.detached { cutOut(data) }.value
                if let result, keepOriginal(data, cutout: result.photo, for: id) {
                    student.profileImageData = result.photo
                    student.thumbnailImageData = result.thumbnail
                    dataManager.updateStudent(student)
                    done += 1
                } else { unchanged += 1 }
            }
            log.notice("photoBatch done \(done, privacy: .public) unchanged \(unchanged, privacy: .public) left \(candidates(in: dataManager.students).count, privacy: .public) restorable \(restorable(in: dataManager.students).count, privacy: .public)")
        }
    }
}
#endif
