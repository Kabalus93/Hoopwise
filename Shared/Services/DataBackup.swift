import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A FULL BACKUP of everything the app stores (7 Dec 2026, Luther, before the
/// audit fixes: "make sure a full backup export/restore of all data exists").
///
/// EXPORT: every row of every model — athletes, sessions with their games and
/// plan JSON, contracts with their charges and payments, plays, drills,
/// revisions, everything in `SwiftDataManager.modelTypes` — and every photo
/// kept beside the store (external storage), copied into a fresh store by the
/// same Core Data copy the move to Production used (`ProductionMove.copy`:
/// every attribute and relationship, then every row compared field by field).
/// That store and its files go into one .zip with a manifest.
///
/// RESTORE: the coach picks a backup; it is checked and STAGED, the app
/// closes, and at the next launch — before SwiftData opens the store — the
/// backup's rows are copied into the live store with the same copy. A row
/// with the same id is REPLACED by the backup's; rows made since the backup
/// stay; rows deleted since come back. The backup file is never changed.
/// The live store is written in one transaction: a backup that fails to read
/// changes nothing.
enum DataBackup {

    struct Manifest: Codable, Equatable {
        var format = 1
        var createdAt: Date
        var appVersion: String
        var report: ProductionMove.Report

        func count(_ entity: String) -> Int { report.lines.first { $0.entity == entity }?.copied ?? 0 }
    }

    enum BackupError: Error, LocalizedError, Equatable {
        case copyFailed(String)
        case notABackup
        case unsafeEntry(String)

        var errorDescription: String? {
            switch self {
            case .copyFailed(let why): return "The backup could not be made: \(why)"
            case .notABackup: return "This file is not a Hoopsidian backup."
            case .unsafeEntry(let name): return "The backup holds an unexpected file (\(name))."
            }
        }
    }

    static let storeName = "backup.store"
    static let manifestName = "manifest.json"

    // MARK: Export

    /// A backup of `store` as one .zip archive.
    static func makeArchive(from store: URL = ProductionMove.liveStoreURL, now: Date = Date()) throws -> (data: Data, manifest: Manifest) {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("backup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let destination = temp.appendingPathComponent(storeName)

        let report = ProductionMove.move(from: store, to: destination)
        guard report.ok else { throw BackupError.copyFailed(report.error ?? "\(report.mismatches) rows differ after the copy") }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let manifest = Manifest(createdAt: now, appVersion: "\(version) (\(build))", report: report)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        var parts: [(String, Data)] = [(manifestName, try encoder.encode(manifest))]
        for path in try files(under: temp) {
            parts.append((path, try Data(contentsOf: temp.appendingPathComponent(path))))
        }
        return (XLSXZipWriter.storedArchive(parts), manifest)
    }

    /// Every regular file under `root`, as paths relative to it (hidden
    /// folders included: photos live in ".backup_SUPPORT").
    private static func files(under root: URL) throws -> [String] {
        let rootPath = root.standardizedFileURL.path
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var out: [String] = []
        for case let url as URL in walker {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(rootPath + "/") else { continue }
            out.append(String(path.dropFirst(rootPath.count + 1)))
        }
        return out.sorted()
    }

    /// "Hoopsidian Backup 2026-12-07 0315.zip"
    static func fileName(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd HHmm"
        return "Hoopsidian Backup \(f.string(from: date)).zip"
    }

    // MARK: Reading a backup

    /// The manifest of a backup archive, without writing anything.
    static func manifest(of archive: Data) throws -> Manifest {
        let zip: XLSXZipReader
        do { zip = try XLSXZipReader(data: archive) } catch { throw BackupError.notABackup }
        guard let entry = zip.entry(named: manifestName), zip.entry(named: storeName) != nil else { throw BackupError.notABackup }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(Manifest.self, from: zip.contents(of: entry)) } catch { throw BackupError.notABackup }
    }

    /// Writes the archive's files into `folder` (created). Returns the store's URL.
    static func extract(_ archive: Data, into folder: URL) throws -> URL {
        _ = try manifest(of: archive)
        let zip = try XLSXZipReader(data: archive)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for entry in zip.entries where entry.name != manifestName {
            let parts = entry.name.split(separator: "/")
            guard !entry.name.hasPrefix("/"), !parts.contains(".."), !parts.isEmpty else { throw BackupError.unsafeEntry(entry.name) }
            let url = folder.appendingPathComponent(entry.name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try zip.contents(of: entry).write(to: url, options: .atomic)
        }
        return folder.appendingPathComponent(storeName)
    }

    /// The backup's rows copied into `store` (one transaction).
    static func restore(_ archive: Data, into store: URL) throws -> ProductionMove.Report {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("restore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let source = try extract(archive, into: temp)
        return try ProductionMove.copy(from: source, to: store)
    }

    // MARK: Restore at launch

    private static var folder: URL { ProductionMove.developmentStoreURL.deletingLastPathComponent() }
    static var stagedURL: URL { folder.appendingPathComponent("restore-pending.zip") }
    static var reportURL: URL { folder.appendingPathComponent("restore-report.json") }

    /// Checks the archive and keeps it for the next launch. Returns its manifest.
    @discardableResult
    static func stageRestore(_ archive: Data) throws -> Manifest {
        let manifest = try manifest(of: archive)
        try archive.write(to: stagedURL, options: .atomic)
        return manifest
    }

    /// At launch, before SwiftData opens the store: a staged backup is copied
    /// in, its report written, and the staged file removed (even when the copy
    /// failed — a broken backup must not be retried at every launch).
    static func runPendingRestoreIfNeeded(into store: URL = ProductionMove.liveStoreURL) {
        guard let archive = try? Data(contentsOf: stagedURL) else { return }
        try? FileManager.default.removeItem(at: stagedURL)
        let report: ProductionMove.Report
        do {
            report = try restore(archive, into: store)
        } catch {
            report = ProductionMove.Report(lines: [], mismatches: 0, mismatchSamples: [], replacedSeeded: 0,
                                           error: String(describing: error), date: Date())
        }
        if let data = try? JSONEncoder().encode(report) { try? data.write(to: reportURL, options: .atomic) }
    }

    static var lastRestoreReport: ProductionMove.Report? {
        (try? Data(contentsOf: reportURL)).flatMap { try? JSONDecoder().decode(ProductionMove.Report.self, from: $0) }
    }
}

/// The backup as a document for the system's file exporter.
struct DataBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
