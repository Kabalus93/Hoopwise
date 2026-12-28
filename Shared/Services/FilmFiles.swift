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
    nonisolated(unsafe) private static var cachedCloud: URL?

    /// iCloud Drive › Hoopsidian (the container's Documents), or nil when iCloud
    /// Drive is off for the app / not signed in / not entitled. Never call on
    /// the main thread the first time (the system may take a moment).
    static func cloudRoot() -> URL? {
        lock.lock()
        if let cached = cachedCloud { lock.unlock(); return cached }
        lock.unlock()
        let url = FileManager.default.url(forUbiquityContainerIdentifier: container)?
            .appendingPathComponent("Documents", isDirectory: true)
        lock.lock(); cachedCloud = url; lock.unlock()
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
        guard let path = media.file, !path.hasPrefix("external:") else { return nil }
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
        case unreadable, notAVideo, durationMismatch
        var errorDescription: String? {
            switch self {
            case .durationMismatch: "Choose the original recording. The duration does not match."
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
        if linked(media) {
            if let asset = await Task.detached(operation: { localAsset(media) }).value { return .success(asset) }
            return .failure(VideoPost.LoadProblem(message: "Connect the external drive on your Mac or relink the recording.",
                                                  inCloud: false, cancelled: false, notHere: true))
        }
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
    static func thumbnail(_ media: VaultPhoto, side: CGFloat, local: URL? = nil) async -> CGImage? {
        await Task.detached(priority: .utility) { () -> CGImage? in
            let asset: AVURLAsset
            if let local, isDownloaded(local) { asset = AVURLAsset(url: local) }
            else if local == nil, let original = localAsset(media) { asset = original }
            else { return nil }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: side * 2, height: side * 2)
            return try? await generator.image(at: local == nil ? CMTime(seconds: 1, preferredTimescale: 600) : .zero).image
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
    var local: URL? = nil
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
            .task(id: local?.path ?? media.file) { image = await FilmFiles.thumbnail(media, side: side, local: local) }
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
        #if os(macOS)
        var linkedSources: [AVAsset] = []
        #endif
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
            #if os(macOS)
            if linked(part.media) { linkedSources.append(asset) }
            #endif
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
        #if os(macOS)
        retainAccess(from: linkedSources, on: composition)
        #endif
        return composition
    }

    enum SequenceError: LocalizedError {
        case incompatible
        var errorDescription: String? { "Choose recordings with matching resolution and orientation." }
    }
}

/// Immutable, full-quality cuts. The local copy survives cache eviction.
/// The private iCloud container transports the same bytes independently of Photos.
@MainActor
enum FilmPreviews {
    static let didChange = Notification.Name("HoopwiseClipPreviewsChanged")
    static let directory = FilmFiles.localRoot().appendingPathComponent("Clips", isDirectory: true)
    private static var preparing = [URL: Task<URL?, Never>]()
    private static var synced = Set<URL>()
    private static var pending: Task<Void, Never>?
    private static var retry: Task<Void, Never>?
    private static let opened = NSMapTable<NSUUID, AVAsset>.strongToWeakObjects()

    static func sourceOpened(_ media: VaultPhoto, asset: AVAsset) {
        opened.setObject(asset, forKey: media.id as NSUUID)
        startWorker()
    }

    private static var worker: Task<Void, Never>?
    private static var wanted = [URL: SessionClip]()

    // A cut filed under multiple athletes, drills or reels shares one file.
    static func url(media: VaultPhoto, start: Double, end: Double) -> URL {
        directory.appendingPathComponent("\(media.id)-\(start.bitPattern)-\(end.bitPattern).mov")
    }

    static func url(_ item: FilmEvidence) -> URL {
        url(media: item.film.media, start: item.cut.start, end: item.cut.end)
    }

    static func url(_ clip: SessionClip) -> URL? {
        guard let trim = clip.trim, trim.start.isFinite, trim.end.isFinite,
              trim.start >= 0, trim.end > trim.start else { return nil }
        return url(media: clip.media, start: trim.start, end: trim.end)
    }

    static func ready(_ item: FilmEvidence) -> Bool {
        FileManager.default.fileExists(atPath: url(item).path)
    }

    static func local(_ clip: SessionClip) -> URL? {
        guard let file = url(clip), FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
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

    static func canManage(_ data: SwiftDataManager) -> Bool {
        #if DEBUG
        if ScreenshotStore.isActive { return false }
        #endif
        return !data.isEphemeralTestInstance
    }

    /// Run after both local edits and SwiftData imports. Metadata may arrive
    /// minutes before Drive delivers the movie, so retry outstanding transfers.
    static func schedule(_ data: SwiftDataManager) {
        guard canManage(data) else { return }
        pending?.cancel()
        pending = Task(priority: .utility) { [weak data] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let data else { return }
            reconcile(data)
        }
    }

    static func references(_ data: SwiftDataManager) -> [URL: SessionClip] {
        var clips = data.studyFilms.flatMap { film in film.cuts.map { $0.clip(of: film) } }
        clips += data.sessionEvents.flatMap { $0.curriculum.clips }
        clips += data.drills.flatMap { $0.clips }
        clips += PlayFootageStore.shared.records.flatMap { $0.clips }
        clips += PlayerStudyStore.shared.players.flatMap { $0.aspects.flatMap { $0.clips } }
        for reel in data.studyReels {
            for clip in reel.clips {
                clips.append(SessionClip(id: clip.id, media: clip.media, trim: ClipTrim(start: clip.start, end: clip.end)))
            }
        }
        var next = [URL: SessionClip]()
        for clip in clips {
            if let file = url(clip) { next[file] = clip }
        }
        return next
    }

    static func reconcile(_ data: SwiftDataManager, retryAll: Bool = false) {
        guard canManage(data) else { return }
        let next = references(data)
        ClipRetirement.update(active: Set(next.keys.map(\.lastPathComponent)))
        for file in wanted.keys where next[file] == nil {
            preparing[file]?.cancel()
            synced.remove(file)
            failures[file] = nil
        }
        wanted = next
        if retryAll { synced.removeAll() }
        startWorker()
    }

    static func runBackground(_ data: SwiftDataManager) async -> Bool {
        guard !Task.isCancelled, canManage(data), data.errorMessage == nil else { return false }
        pending?.cancel()
        reconcile(data, retryAll: true)
        while worker != nil {
            do { try await Task.sleep(for: .milliseconds(200)) }
            catch {
                #if os(iOS)
                if UIApplication.shared.applicationState == .background {
                    worker?.cancel()
                    for job in preparing.values { job.cancel() }
                }
                #endif
                return false
            }
        }
        return failures.isEmpty && !Task.isCancelled
    }

    private(set) static var failures = [URL: String]()
    static var busy: Bool { worker != nil || !preparing.isEmpty }

    private static func startWorker() {
        guard worker == nil else { return }
        retry?.cancel()
        worker = Task(priority: .utility) {
            var attempted = Set<URL>()
            while !Task.isCancelled {
                let batch = wanted.filter { !synced.contains($0.key) && !attempted.contains($0.key) }
                if batch.isEmpty { break }
                for (file, clip) in batch where wanted[file] != nil {
                    if Task.isCancelled { break }
                    attempted.insert(file)
                    _ = await prepare(clip, localOnly: true, progress: { _ in })
                }
            }
            worker = nil
            if !Task.isCancelled && !wanted.keys.allSatisfy({ synced.contains($0) }) {
                retry = Task(priority: .utility) {
                    try? await Task.sleep(for: .seconds(45))
                    if !Task.isCancelled { startWorker() }
                }
            }
        }
    }

    static func prepare(_ item: FilmEvidence, localOnly: Bool = false,
                        progress: @escaping @Sendable (Double) -> Void = { _ in }) async -> URL? {
        await prepare(item.cut.clip(of: item.film), localOnly: localOnly, progress: progress)
    }

    private static func prepare(_ clip: SessionClip, localOnly: Bool,
                                progress: @escaping @Sendable (Double) -> Void) async -> URL? {
        guard let file = url(clip), let trim = clip.trim else { return nil }
        if !localOnly, let existing = local(clip) { return existing }
        if let job = preparing[file] {
            let result = await job.value
            if result != nil || localOnly || Task.isCancelled { return result }
            if let retry = preparing[file] { return await retry.value }
        }
        let job = Task<URL?, Never> {
            defer { preparing[file] = nil }
            let wasLocal = local(clip) != nil
            let state = await Task.detached(priority: .utility) { exchange(file) }.value
            record(state, file: file)
            if let existing = local(clip) {
                if !wasLocal { NotificationCenter.default.post(name: didChange, object: nil) }
                return existing
            }
            guard !Task.isCancelled else { return nil }
            if case .waiting = state { return nil }
            if case .failed = state, localOnly { return nil }
            guard let saved = await render(clip.media, trim: trim, to: file, localOnly: localOnly, progress: progress)
            else { return nil }
            let result = await Task.detached(priority: .utility) { exchange(file) }.value
            record(result, file: file)
            return saved
        }
        preparing[file] = job
        return await job.value
    }

    nonisolated private enum Transfer { case complete, waiting, absent, failed(String) }

    private static func record(_ state: Transfer, file: URL) {
        failures[file] = nil
        if case .complete = state { synced.insert(file) }
        else { synced.remove(file) }
        if case .failed(let reason) = state { failures[file] = reason }
    }

    /// Only coordinate short, immutable movies. Never initiate a Photos
    /// download for automatic reconciliation on a receiving device.
    nonisolated private static func exchange(_ file: URL) -> Transfer {
        let fm = FileManager.default
        guard let root = FilmFiles.cloudRoot() else { return .absent }
        let dir = root.deletingLastPathComponent().appendingPathComponent("Clips", isDirectory: true)
        let remote = dir.appendingPathComponent(file.lastPathComponent)
        let here = fm.fileExists(atPath: file.path)
        let there = fm.fileExists(atPath: remote.path) || fm.isUbiquitousItem(at: remote)
            || fm.fileExists(atPath: dir.appendingPathComponent("." + file.lastPathComponent + ".icloud").path)
        if here && there {
            let info = try? remote.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey])
            if let error = info?.ubiquitousItemUploadingError { return .failed(error.localizedDescription) }
            return info?.ubiquitousItemIsUploaded == true ? .complete : .waiting
        }
        if !here && !there { return .absent }
        if there && !FilmFiles.isDownloaded(remote) {
            do { try fm.startDownloadingUbiquitousItem(at: remote) }
            catch { return .failed(error.localizedDescription) }
            return .waiting
        }
        var error: NSError?
        var copied = false
        let coordinator = NSFileCoordinator()
        if here {
            do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
            catch { return .failed(error.localizedDescription) }
            coordinator.coordinate(writingItemAt: remote, options: [], error: &error) { destination in
                copied = copyMovie(from: file, to: destination)
            }
        } else {
            coordinator.coordinate(readingItemAt: remote, options: [], error: &error) { source in
                copied = copyMovie(from: source, to: file)
            }
        }
        if let error { return .failed(error.localizedDescription) }
        guard copied else { return .failed(CocoaError(.fileWriteUnknown).localizedDescription) }
        return here ? .waiting : .complete
    }

    /// Publish only a complete file. If another device got here first, keep it.
    nonisolated static func copyMovie(from source: URL, to destination: URL) -> Bool {
        let fm = FileManager.default
        let folder = destination.deletingLastPathComponent()
        let temp = folder.appendingPathComponent("." + UUID().uuidString + ".partial")
        defer { try? fm.removeItem(at: temp) }
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) { return true }
            try fm.copyItem(at: source, to: temp)
            guard (try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0 else { return false }
            try fm.moveItem(at: temp, to: destination)
            return true
        } catch { return false }
    }

    private static func render(_ original: VaultPhoto, trim cut: ClipTrim, to file: URL, localOnly: Bool,
                               progress: @escaping @Sendable (Double) -> Void) async -> URL? {
        var media = original
        var offset = 0.0
        if let parts = media.parts {
            let selection = sources(parts, start: cut.start, end: cut.end)
            guard let first = selection.parts.first else { return nil }
            offset = selection.offset
            if selection.parts.count == 1 { media = first.media }
            else { media.parts = selection.parts }
        }
        let asset: AVAsset
        if let active = opened.object(forKey: original.id as NSUUID) {
            asset = active
            offset = 0
        } else if let local = await HighlightFrameMaker.localVideo(media) {
            asset = local
        } else {
            guard !localOnly, !Task.isCancelled,
                  case .success(let av) = await FilmFiles.load(media, progress: progress) else { return nil }
            asset = av
        }
        defer { withExtendedLifetime(asset) {} }
        let fm = FileManager.default
        let duration = cut.end - cut.start
        // Passthrough preserves the recorded samples, including HDR and audio.
        // Never silently substitute a smaller export for an unsupported source.
        guard !Task.isCancelled else { return nil }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            failures[file] = LocalizationManager.shared.currentLanguage == .chinese ? "无法按原画质导出" : "Original-quality export unavailable"
            return nil
        }
        let temp = directory.appendingPathComponent(UUID().uuidString + ".mov")
        defer { try? fm.removeItem(at: temp) }
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            session.timeRange = CMTimeRange(start: CMTime(seconds: cut.start - offset, preferredTimescale: 60000),
                                            duration: CMTime(seconds: duration, preferredTimescale: 60000))
            try await session.export(to: temp, as: .mov)
            let movie = AVURLAsset(url: temp)
            guard try await movie.loadTracks(withMediaType: .video).first != nil,
                  abs((try await movie.load(.duration)).seconds - duration) < 0.15 else {
                failures[file] = LocalizationManager.shared.currentLanguage == .chinese ? "导出的片段不完整" : "Exported clip is incomplete"
                return nil
            }
            try Task.checkCancellation()
            try fm.moveItem(at: temp, to: file)
            NotificationCenter.default.post(name: didChange, object: nil)
            return file
        } catch {
            if !Task.isCancelled { failures[file] = error.localizedDescription }
            debugLog("Clip storage: \(error)")
            return nil
        }
    }
}

// Synced film metadata contains only an opaque identifier. A Mac grants access
// to the original independently. Never interpret the marker as a relative path.
nonisolated extension FilmFiles {
    static func linked(_ media: VaultPhoto) -> Bool {
        media.file == "external:\(media.id.uuidString)"
    }

    static func hasLinkedSource(_ media: VaultPhoto) -> Bool {
        linked(media) || media.parts?.contains(where: { linked($0.media) }) == true
    }

    static func localAsset(_ media: VaultPhoto) -> AVURLAsset? {
        #if os(macOS)
        if linked(media) { return linkedAsset(media) }
        #endif
        guard let url = url(for: media), isDownloaded(url) else { return nil }
        return AVURLAsset(url: url)
    }

    #if os(macOS)
    private static func bookmarkKey(_ id: UUID) -> String { "film.external.v1." + id.uuidString }

    private static func bookmark(_ url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                             includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Replacing a bookmark leaves all film, angle, cut and iCloud clip IDs intact.
    static func link(_ picked: URL, sessionId: UUID?, replacing: VaultPhoto? = nil,
                     expectedDuration: Double? = nil) async throws -> Filed {
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        guard picked.isFileURL else { throw FileError.unreadable }
        let asset = AVURLAsset(url: picked)
        guard let duration = try? await asset.load(.duration).seconds, duration.isFinite, duration > 0,
              let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else {
            throw FileError.notAVideo
        }
        if let expectedDuration, expectedDuration > 0, abs(duration - expectedDuration) > 0.25 {
            throw FileError.durationMismatch
        }
        let shot = await shotDate(asset, url: picked)
        let id = replacing?.id ?? UUID()
        let marker = "external:" + id.uuidString
        let media = replacing ?? VaultPhoto(id: id, localId: idPrefix + marker, addedAt: Date(),
                                            takenAt: shot, sessionId: sessionId, file: marker)
        guard linked(media) else { throw FileError.unreadable }
        let bytes = try bookmark(picked)
        // Check that the bookmark can actually be reopened before replacing a working link.
        guard resolve(bytes) != nil else { throw FileError.unreadable }
        try Task.checkCancellation()
        lock.withLock { UserDefaults.standard.set(bytes, forKey: bookmarkKey(id)) }
        return Filed(media: media, duration: duration, shot: shot, inCloud: false)
    }

    /// AVFoundation reads lazily, including after the picker or desk has closed.
    /// Each open has its own balanced lease, retained for the asset's lifetime.
    private final class Access {
        let url: URL
        init?(_ url: URL) {
            guard url.startAccessingSecurityScopedResource() else { return nil }
            self.url = url
        }
        deinit { url.stopAccessingSecurityScopedResource() }
    }

    private static func resolve(_ bytes: Data) -> (access: Access, stale: Bool)? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bytes,
                                 options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              let access = Access(url), FileManager.default.isReadableFile(atPath: url.path) else { return nil }
        return (access, stale)
    }

    nonisolated(unsafe) private static var accessKey: UInt8 = 0

    private static func linkedAsset(_ media: VaultPhoto) -> AVURLAsset? {
        let key = bookmarkKey(media.id)
        let defaults = UserDefaults.standard
        guard let bytes = defaults.data(forKey: key), let result = resolve(bytes) else { return nil }
        if result.stale, let fresh = try? bookmark(result.access.url) {
            lock.withLock {
                if defaults.data(forKey: key) == bytes { defaults.set(fresh, forKey: key) }
            }
        }
        let asset = AVURLAsset(url: result.access.url)
        objc_setAssociatedObject(asset, &accessKey, [result.access], .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return asset
    }

    /// Composition tracks store URLs, so keep the source leases on the composition too.
    static func retainAccess(from sources: [AVAsset], on composition: AVMutableComposition) {
        let leases = sources.flatMap { objc_getAssociatedObject($0, &accessKey) as? [Access] ?? [] }
        if !leases.isEmpty {
            objc_setAssociatedObject(composition, &accessKey, leases, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    #endif
}
