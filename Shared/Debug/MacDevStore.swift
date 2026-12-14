import Foundation

#if HOOPWISE_MACDEV
/// The store the native Mac's DEVELOPMENT build opens (decisions.md D3, D4).
///
/// The dev build runs as OKTO.SAMp.macdev with no iCloud entitlement, in its
/// own sandbox, so it can never reach the coach's live store, preferences,
/// keychain or CloudKit. It opens one of two files in its own container:
/// - COPY (default): a copy of the 11 Dec 2026 iPhone backup's Production
///   store, with its photos — full size, for speed and correctness checks.
///   Copied once; delete `dev/copy` in the container to take a fresh copy.
/// - DEMO (HOOPWISE_MAC_DEMO=1): an empty store the sample season fills, for
///   every screenshot that goes into the repo (real athletes are children).
enum MacDevStore {
    static var isDemo: Bool {
        ProcessInfo.processInfo.environment["HOOPWISE_MAC_DEMO"] == "1"
    }

    /// The backup, read-only (the dev entitlement allows ~/HoopwiseBackups/).
    static var backupFolder: URL {
        // The real home folder, not the sandbox container's.
        let home = URL(fileURLWithPath: String(cString: getpwuid(getuid()).pointee.pw_dir))
        return home.appendingPathComponent("HoopwiseBackups/2026-12-11-before-organizations/iphone/AppSupport", isDirectory: true)
    }

    private static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("dev", isDirectory: true)
    }

    /// Where the store is, after making it ready. nil only if nothing could be
    /// prepared (then the app falls through to its usual store code, which
    /// has no CloudKit entitlement in this build and stays local).
    static func prepare() -> URL? {
        let fm = FileManager.default
        if isDemo {
            // HOOPWISE_MAC_STORE_TAG=<name>: a demo store of its own, so two
            // copies of the dev app launched at once never share one SQLite file.
            let tag = ProcessInfo.processInfo.environment["HOOPWISE_MAC_STORE_TAG"].map { "demo-" + $0 } ?? "demo"
            let folder = root.appendingPathComponent(tag, isDirectory: true)
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder.appendingPathComponent("demo.store")
        }
        let folder = root.appendingPathComponent("copy", isDirectory: true)
        let store = folder.appendingPathComponent("production.store")
        if fm.fileExists(atPath: store.path) { return store }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["production.store", "production.store-wal", "production.store-shm", ".production_SUPPORT"] {
            let source = backupFolder.appendingPathComponent(name)
            guard fm.fileExists(atPath: source.path) else { continue }
            do {
                try fm.copyItem(at: source, to: folder.appendingPathComponent(name))
            } catch {
                debugLog("MacDevStore: could not copy \(name): \(error)")
            }
        }
        // The backup is read-only; the copy must be writable.
        if let walker = fm.enumerator(at: folder, includingPropertiesForKeys: nil) {
            for case let url as URL in walker {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            }
        }
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        return fm.fileExists(atPath: store.path) ? store : folder.appendingPathComponent("empty.store")
    }
}
#endif
