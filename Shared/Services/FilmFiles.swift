import AVFoundation
import Foundation
import Photos
import SwiftUI
import UniformTypeIdentifiers

// GAME FILM IN FILES (18 Dec 2026, Luther: "check if the clips being saved in
// files (not only photos) would work … it would be nice to not have my
// personal photos on iCloud be populated by game stuff"). A game film can be a
// FILE instead of a Photos video: it lives in iCloud Drive › Hoopsidian › Game
// Film (the app's own iCloud container, so it reaches the iPhone, iPad and Mac
// like the Photos films do, and shows in the Files app), or — with iCloud
// Drive off for the app — in the app's own storage on this device.
//
// The film's media is still a `VaultPhoto` (films, highlights, reels and
// session clips all carry one): `file` names the film by its path inside the
// Hoopsidian folder, and `localId` is "file:<path>" so no Photos lookup ever
// matches it. Everything that plays a film goes through `FilmFiles.video` /
// `FilmFiles.load`, which take either kind.

/// Where game films kept as files live.
nonisolated enum FilmFiles {
    static let container = "iCloud.com.hoopwise.Hoopwise"
    static let folder = "Game Film"
    static let idPrefix = "file:"
    static let types: [UTType] = [.movie, .video, .mpeg4Movie, .quickTimeMovie]

    // MARK: Folders

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cachedCloud: URL??

    /// iCloud Drive › Hoopsidian (the container's Documents), or nil when iCloud
    /// Drive is off for the app / not signed in / not entitled. Never call on
    /// the main thread the first time (the system may take a moment).
    static func cloudRoot() -> URL? {
        lock.lock()
        if let cached = cachedCloud { lock.unlock(); return cached }
        lock.unlock()
        let url = FileManager.default.url(forUbiquityContainerIdentifier: container)?
            .appendingPathComponent("Documents", isDirectory: true)
        lock.lock(); cachedCloud = .some(url); lock.unlock()
        return url
    }

    /// The app's own storage on this device (not in Photos, not in iCloud).
    static func localRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Hoopwise Files", isDirectory: true)
    }

    /// Where a new film goes: iCloud Drive when it's on, else this device.
    static func saveRoot() async -> (url: URL, inCloud: Bool) {
        let cloud = await Task.detached { cloudRoot() }.value
        if let cloud { return (cloud, true) }
        return (localRoot(), false)
    }

    /// Is this media a film kept as a file?
    static func isFile(_ media: VaultPhoto) -> Bool { media.file != nil }

    /// The file's URL on this device: iCloud Drive first, then local storage.
    static func url(for media: VaultPhoto) -> URL? {
        guard let path = media.file else { return nil }
        if let cloud = cloudRoot() {
            let url = cloud.appendingPathComponent(path)
            if FileManager.default.fileExists(atPath: url.path) || isUbiquitous(url) { return url }
        }
        let local = localRoot().appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: local.path) ? local : nil
    }

    private static func isUbiquitous(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true
    }

    // MARK: Filing a picked file

    struct Filed: Sendable {
        let media: VaultPhoto
        let duration: Double
        let shot: Date?
        let inCloud: Bool
    }

    enum FileError: LocalizedError {
        case unreadable, notAVideo
        var errorDescription: String? {
            switch self {
            case .unreadable: "The file could not be read"
            case .notAVideo: "That file isn't a video"
            }
        }
    }

    /// Files a video the coach picked in Files / Finder as a game film. A file
    /// already in the Hoopsidian folder is used where it is; any other is
    /// COPIED in (the original is left alone).
    static func file(_ picked: URL, sessionId: UUID?) async throws -> Filed {
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        let (root, inCloud) = await saveRoot()
        let path: String
        if let inside = relativePath(of: picked, in: root) {
            path = inside
        } else {
            path = try await Task.detached { try copyIn(picked, root: root) }.value
        }
        let url = root.appendingPathComponent(path)
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration > 0,
              let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else {
            throw FileError.notAVideo
        }
        let shot = await shotDate(asset, url: url)
        let media = VaultPhoto(localId: idPrefix + path, cloudId: nil, addedAt: Date(), takenAt: shot,
                               sessionId: sessionId, file: path)
        return Filed(media: media, duration: duration, shot: shot, inCloud: inCloud)
    }

    private static func relativePath(of url: URL, in root: URL) -> String? {
        let r = root.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        let u = url.standardizedFileURL.resolvingSymlinksInPath().path
        guard u.hasPrefix(r) else { return nil }
        return String(u.dropFirst(r.count))
    }

    /// Copies the file into Game Film under a name not yet taken.
    private static func copyIn(_ source: URL, root: URL) throws -> String {
        let fm = FileManager.default
        let dir = root.appendingPathComponent(folder, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        var name = "\(base).\(ext)"
        var n = 2
        while fm.fileExists(atPath: dir.appendingPathComponent(name).path) {
            name = "\(base) \(n).\(ext)"; n += 1
        }
        let dest = dir.appendingPathComponent(name)
        var coordError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], writingItemAt: dest,
                                       options: .forReplacing, error: &coordError) { from, to in
            do { try fm.copyItem(at: from, to: to) } catch { copyError = error }
        }
        if let e = coordError ?? copyError { throw e }
        return "\(folder)/\(name)"
    }

    /// When it was shot: the video's own creation date, else the file's.
    private static func shotDate(_ asset: AVURLAsset, url: URL) async -> Date? {
        if let item = try? await asset.load(.creationDate), let date = try? await item.load(.dateValue) { return date }
        let values = try? url.resourceValues(forKeys: [.creationDateKey])
        return values?.creationDate
    }

    // MARK: Opening

    /// The film's video, from Files or Photos, with no progress (the quiet path
    /// for highlights, reels, line-up by sound).
    @MainActor
    static func video(_ media: VaultPhoto) async -> AVAsset? {
        if case .success(let av) = await load(media, progress: { _ in }) { return av }
        return nil
    }

    /// The film's video from Files or Photos, reporting a download (0…1).
    @MainActor
    static func load(_ media: VaultPhoto,
                     progress: @escaping @Sendable (Double) -> Void) async -> Result<AVAsset, VideoPost.LoadProblem> {
        if let parts = media.parts {
            do { return .success(try await joined(parts, localOnly: false, progress: progress)) }
            catch { return .failure(VideoPost.LoadProblem(message: error.localizedDescription, inCloud: false,
                                                         cancelled: Task.isCancelled, notHere: false)) }
        }
        if media.file != nil {
            return await loadFile(media, progress: progress)
        }
        guard await PhotoVault.requestAccess(), let found = PhotoVault.assets(for: [media]).first?.asset else {
            return .failure(VideoPost.LoadProblem(message: "Not in Photos on this device", inCloud: true,
                                                  cancelled: false, notHere: true))
        }
        return await VideoPost.loadVideo(found, progress: progress)
    }

    /// A film file, downloaded from iCloud Drive first when it isn't here yet.
    @MainActor
    private static func loadFile(_ media: VaultPhoto,
                                 progress: @escaping @Sendable (Double) -> Void) async -> Result<AVAsset, VideoPost.LoadProblem> {
        guard let url = await Task.detached(operation: { url(for: media) }).value else {
            return .failure(VideoPost.LoadProblem(message: "Not in iCloud Drive › Hoopsidian on this device",
                                                  inCloud: true, cancelled: false, notHere: true))
        }
        if isUbiquitous(url), !isDownloaded(url) {
            do {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
            } catch {
                return .failure(VideoPost.LoadProblem(message: error.localizedDescription, inCloud: true,
                                                      cancelled: false))
            }
            let watch = DownloadWatch(url: url, progress: progress)
            watch.start()
            defer { watch.stop() }
            while !isDownloaded(url) {
                if Task.isCancelled {
                    return .failure(VideoPost.LoadProblem(message: "Cancelled", inCloud: true, cancelled: true))
                }
                if let error = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingErrorKey]))?
                    .ubiquitousItemDownloadingError {
                    return .failure(VideoPost.LoadProblem(message: error.localizedDescription, inCloud: true,
                                                          cancelled: false))
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        return .success(AVURLAsset(url: url))
    }

    static func isDownloaded(_ url: URL) -> Bool {
        guard isUbiquitous(url) else { return FileManager.default.fileExists(atPath: url.path) }
        var u = url
        u.removeAllCachedResourceValues()
        let status = (try? u.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus
        return status == .current
    }

    // MARK: Thumbnails

    /// A frame of a film file — only when it's on this device (a thumbnail
    /// never pulls a whole game down from iCloud).
    static func thumbnail(_ media: VaultPhoto, side: CGFloat) async -> CGImage? {
        await Task.detached(priority: .utility) { () -> CGImage? in
            guard let url = url(for: media), isDownloaded(url) else { return nil }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: side * 2, height: side * 2)
            return try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
        }.value
    }
}

/// The iCloud Drive download of one file, as a fraction, from Spotlight's
/// ubiquitous-item metadata (the only place the system reports it).
@MainActor
private final class DownloadWatch {
    private let url: URL
    private let progress: @Sendable (Double) -> Void
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    init(url: URL, progress: @escaping @Sendable (Double) -> Void) {
        self.url = url
        self.progress = progress
    }

    func start() {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, url.lastPathComponent)
        let report: (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.read() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering,
                                                                object: query, queue: .main, using: report))
        observers.append(NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate,
                                                                object: query, queue: .main, using: report))
        query.start()
    }

    private func read() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        for case let item as NSMetadataItem in query.results {
            guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  URL(fileURLWithPath: path).standardizedFileURL.path == url.standardizedFileURL.path,
                  let percent = item.value(forAttribute: NSMetadataUbiquitousItemPercentDownloadedKey) as? Double
            else { continue }
            progress(min(1, max(0, percent / 100)))
        }
    }

    func stop() {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}

/// A film's picture: from Photos, or a frame of its file.
struct FilmFileThumb: View {
    let media: VaultPhoto
    var side: CGFloat = 220
    @State private var image: CGImage?

    var body: some View {
        Color.gray.opacity(0.18)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else {
                    Image(systemName: "film").font(.title3).foregroundStyle(.secondary)
                }
            }
            .clipped()
            .task(id: media.file) { image = await FilmFiles.thumbnail(media, side: side) }
    }
}

extension FilmFiles {
    @MainActor
    static func joined(_ parts: [FilmSourcePart], localOnly: Bool,
                       progress: @escaping @Sendable (Double) -> Void) async throws -> AVAsset {
        let composition = AVMutableComposition()
        guard !parts.isEmpty,
              let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw FileError.notAVideo }
        var audio: AVMutableCompositionTrack?
        var size: CGSize?
        var cursor = CMTime.zero
        for (index, part) in parts.enumerated() {
            try Task.checkCancellation()
            guard part.media.parts == nil, part.duration.isFinite, part.duration > 0 else { throw FileError.unreadable }
            let asset: AVAsset
            if localOnly {
                guard let local = await HighlightFrameMaker.localVideo(part.media) else { throw FileError.unreadable }
                asset = local
            } else {
                let result = await load(part.media) { p in progress((Double(index) + p) / Double(parts.count)) }
                guard case .success(let loaded) = result else { throw FileError.unreadable }
                asset = loaded
            }
            guard let source = try await asset.loadTracks(withMediaType: .video).first else { throw FileError.notAVideo }
            let transform = try await source.load(.preferredTransform)
            let dimensions = try await source.load(.naturalSize)
            if let size, size != dimensions || transform != video.preferredTransform {
                throw SequenceError.incompatible
            }
            size = dimensions
            video.preferredTransform = transform
            let length = CMTime(seconds: part.duration, preferredTimescale: 60000)
            let range = CMTimeRange(start: .zero, duration: length)
            let trackRange = try await source.load(.timeRange)
            let visible = CMTimeRangeGetIntersection(range, otherRange: trackRange)
            guard visible.duration.seconds >= part.duration - 0.25, visible.duration.seconds > 0 else { throw FileError.unreadable }
            try video.insertTimeRange(visible, of: source, at: cursor + visible.start)
            if let sound = try await asset.loadTracks(withMediaType: .audio).first {
                let audible = CMTimeRangeGetIntersection(range, otherRange: try await sound.load(.timeRange))
                if audible.duration.seconds > 0 {
                    if audio == nil { audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
                    try audio?.insertTimeRange(audible, of: sound, at: cursor + audible.start)
                }
            }
            cursor = cursor + length
            progress(Double(index + 1) / Double(parts.count))
        }
        return composition
    }

    enum SequenceError: LocalizedError {
        case incompatible
        var errorDescription: String? { "Choose recordings with matching resolution and orientation." }
    }
}

/// Disposable, device-only viewing copies. Never a source for editing or export.
@MainActor
enum FilmPreviews {
    static let didChange = Notification.Name("HoopwiseClipPreviewsChanged")
    private static let directory = URL.cachesDirectory.appendingPathComponent("HoopwiseClipPreviews", isDirectory: true)
    private static var queue: [FilmEvidence] = []
    private static var working = false
    private static var preparing = [URL: Task<URL?, Never>]()

    static func url(film: UUID, cut: UUID, start: Double, end: Double) -> URL {
        directory.appendingPathComponent("\(film)-\(cut)-\(start.bitPattern)-\(end.bitPattern).mov")
    }

    static func url(_ item: FilmEvidence) -> URL {
        url(film: item.film.id, cut: item.id, start: item.cut.start, end: item.cut.end)
    }

    static func ready(_ item: FilmEvidence) -> Bool {
        FileManager.default.fileExists(atPath: url(item).path)
    }

    /// A cut inside part 3 needs only part 3. A cut across a join needs both adjacent takes.
    nonisolated static func sources(_ parts: [FilmSourcePart], start: Double, end: Double) -> (parts: [FilmSourcePart], offset: Double) {
        var offset = 0.0, cursor = 0.0
        var used: [FilmSourcePart] = []
        for part in parts {
            let next = cursor + part.duration
            if cursor < end && next > start {
                if used.isEmpty { offset = cursor }
                used.append(part)
            }
            cursor = next
        }
        return (used, offset)
    }

    static func changed(from old: StudyFilm, to film: StudyFilm?) {
        guard old.game != nil else { return }
        let current = film?.cuts ?? []
        let keep = Set(current.map { url(film: old.id, cut: $0.id, start: $0.start, end: $0.end) })
        for cut in old.cuts {
            let file = url(film: old.id, cut: cut.id, start: cut.start, end: cut.end)
            guard !keep.contains(file) else { continue }
            preparing[file]?.cancel()
            queue.removeAll { url($0) == file }
            try? FileManager.default.removeItem(at: file)
        }
        guard let film else { return }
        for cut in current where cut.end - cut.start <= 90 {
            if let previous = old.cut(cut.id), previous.start == cut.start, previous.end == cut.end { continue }
            queue.append(FilmEvidence(film: film, cut: cut))
        }
        guard !working, !queue.isEmpty else { return }
        working = true
        Task(priority: .utility) {
            while !queue.isEmpty {
                let item = queue.removeFirst()
                _ = await prepare(item, localOnly: true)
            }
            working = false
        }
    }

    static func prepare(_ item: FilmEvidence, localOnly: Bool = false,
                        progress: @escaping @Sendable (Double) -> Void = { _ in }) async -> URL? {
        let file = url(item)
        if ready(item) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
            return file
        }
        if let job = preparing[file] {
            if let result = await job.value { return result }
            if localOnly || Task.isCancelled { return nil }
            // A local-only attempt may have completed without a local asset.
            await Task.yield()
            if let retry = preparing[file] { return await retry.value }
        }
        let job = Task { await render(item, to: file, localOnly: localOnly, progress: progress) }
        preparing[file] = job
        defer { preparing[file] = nil }
        return await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
    }

    private static func render(_ item: FilmEvidence, to file: URL, localOnly: Bool,
                               progress: @escaping @Sendable (Double) -> Void) async -> URL? {
        let cut = item.cut
        guard cut.start.isFinite, cut.end.isFinite, cut.end > cut.start, cut.start >= 0 else { return nil }
        var media = item.film.media
        var offset = 0.0
        if let parts = media.parts {
            let selection = sources(parts, start: cut.start, end: cut.end)
            guard let first = selection.parts.first else { return nil }
            offset = selection.offset
            if selection.parts.count == 1 { media = first.media }
            else { media.parts = selection.parts }
        }
        let asset: AVAsset
        if let local = await HighlightFrameMaker.localVideo(media) {
            asset = local
        } else {
            guard !localOnly, !Task.isCancelled,
                  case .success(let av) = await FilmFiles.load(media, progress: progress) else { return nil }
            asset = av
        }
        let fm = FileManager.default
        let duration = cut.end - cut.start
        // Fast remux for short clips. Transcode longer clips or incompatible formats.
        let presets = duration > 12 ? [AVAssetExportPreset1280x720, AVAssetExportPresetPassthrough]
                                    : [AVAssetExportPresetPassthrough, AVAssetExportPreset1280x720]
        for preset in presets {
            guard !Task.isCancelled else { return nil }
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            let temp = directory.appendingPathComponent(UUID().uuidString + ".mov")
            defer { try? fm.removeItem(at: temp) }
            do {
                try fm.createDirectory(at: directory, withIntermediateDirectories: true)
                session.timeRange = CMTimeRange(start: CMTime(seconds: cut.start - offset, preferredTimescale: 60000),
                                                duration: CMTime(seconds: duration, preferredTimescale: 60000))
                try await session.export(to: temp, as: .mov)
                try Task.checkCancellation()
                let preview = AVURLAsset(url: temp)
                guard try await preview.loadTracks(withMediaType: .video).first != nil,
                      abs((try await preview.load(.duration)).seconds - duration) < 0.15 else { continue }
                try Task.checkCancellation()
                try fm.moveItem(at: temp, to: file)
                trim()
                NotificationCenter.default.post(name: didChange, object: nil)
                return ready(item) ? file : nil
            } catch { continue }
        }
        return nil
    }

    private static func trim() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        let sizes = files.compactMap { url -> (URL, Date, Int)? in
            guard url.lastPathComponent.count > 40, let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, values.contentModificationDate ?? .distantPast, values.fileSize ?? 0)
        }
        var bytes = 0
        for (file, _, size) in sizes.sorted(by: { $0.1 > $1.1 }) {
            bytes += size
            if bytes > 512 * 1024 * 1024 { try? FileManager.default.removeItem(at: file) }
        }
    }
}
