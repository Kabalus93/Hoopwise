import SwiftUI
import CloudKit

/// Never infer deletion from a directory listing. Only previously referenced
/// movies can retire, and an undo or a new reference cancels retirement.
nonisolated struct ClipRetirement: Codable {
    var active = Set<String>()
    var removed = [String: Date]()
    static let grace: TimeInterval = 7 * 86400

    mutating func observe(_ current: Set<String>, now: Date) {
        for name in active.subtracting(current) where Self.valid(name) { removed[name] = now }
        for name in current { removed[name] = nil }
        active = current
    }

    static func valid(_ name: String) -> Bool {
        guard name.hasSuffix(".mov"), UUID(uuidString: String(name.prefix(36))) != nil else { return false }
        let bits = name.dropFirst(36).dropLast(4).split(separator: "-", omittingEmptySubsequences: false)
        guard bits.count == 3, bits[0].isEmpty,
              let a = UInt64(bits[1]), let b = UInt64(bits[2]) else { return false }
        let start = Double(bitPattern: a), end = Double(bitPattern: b)
        return start.isFinite && end.isFinite && start >= 0 && end > start
    }

    func eligible(now: Date, referenced: Set<String>) -> Set<String> {
        Set(removed.compactMap { name, date in
            Self.valid(name) && now.timeIntervalSince(date) >= Self.grace &&
            !active.contains(name) && !referenced.contains(name) ? name : nil
        })
    }

    @MainActor static var ledger: Self {
        get {
            guard let bytes = UserDefaults.standard.data(forKey: "clips.retirement.v1"),
                  let saved = try? JSONDecoder().decode(Self.self, from: bytes) else { return Self() }
            return saved
        }
        set {
            if let bytes = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(bytes, forKey: "clips.retirement.v1")
            }
        }
    }

    @MainActor static func update(active: Set<String>) {
        var saved = ledger
        guard saved.active != active else { return }
        saved.observe(active, now: Date())
        ledger = saved
    }
}

nonisolated struct ClipInventory: Sendable {
    var bytes: Int64 = 0
    var total = 0, ready = 0, uploading = 0, uploaded = 0
    var cloud = false
    var errors = [String: String]()
    var eligible = Set<String>()
    var waiting = [String]()
    var timestamp: Date?

    static func scan(local: URL, names: [String: String], failures: [String: String], retired: ClipRetirement) -> Self {
        let fm = FileManager.default
        let cloud = FilmFiles.cloudRoot()?.deletingLastPathComponent().appendingPathComponent("Clips", isDirectory: true)
        var result = Self()
        result.cloud = cloud != nil
        result.total = names.count
        let files = (try? fm.contentsOfDirectory(at: local, includingPropertiesForKeys: [.fileSizeKey], options: .skipsHiddenFiles)) ?? []
        var present = Set<String>()
        for file in files where ClipRetirement.valid(file.lastPathComponent) {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > 0 { present.insert(file.lastPathComponent); result.bytes += Int64(size) }
        }
        for (name, title) in names {
            let here = present.contains(name)
            if here { result.ready += 1 } else { result.waiting.append(title) }
            let info = try? cloud?.appendingPathComponent(name).resourceValues(forKeys: [
                .ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey, .ubiquitousItemDownloadingErrorKey
            ])
            let problem = here ? info?.ubiquitousItemUploadingError : info?.ubiquitousItemDownloadingError
            if let reason = problem?.localizedDescription ?? failures[name] {
                result.errors[name] = title + " — " + reason
            } else if here {
                if info?.ubiquitousItemIsUploaded == true { result.uploaded += 1 }
                else { result.uploading += 1 }
            }
        }
        result.eligible = retired.eligible(now: Date(), referenced: Set(names.keys))
        result.timestamp = Date()
        return result
    }

    /// Keep a local recovery copy if a coordinated cloud deletion fails.
    static func remove(_ name: String, local: URL) -> Bool {
        guard ClipRetirement.valid(name), let root = FilmFiles.cloudRoot() else { return false }
        let fm = FileManager.default
        let folder = root.deletingLastPathComponent().appendingPathComponent("Clips", isDirectory: true)
        let remote = folder.appendingPathComponent(name)
        let placeholder = folder.appendingPathComponent("." + name + ".icloud")
        if fm.fileExists(atPath: remote.path) || fm.isUbiquitousItem(at: remote) || fm.fileExists(atPath: placeholder.path) {
            var error: NSError?
            var deleted = false
            NSFileCoordinator().coordinate(writingItemAt: remote, options: .forDeleting, error: &error) { url in
                do { try fm.removeItem(at: url); deleted = true } catch { deleted = false }
            }
            guard error == nil && deleted else { return false }
        }
        let file = local.appendingPathComponent(name)
        if fm.fileExists(atPath: file.path) {
            do { try fm.removeItem(at: file) } catch { return false }
        }
        return true
    }
}

struct ClipStorageView: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var monitor = CloudSyncMonitor.shared
    @State private var inventory = ClipInventory()
    @State private var confirming = false
    @State private var cleaning = false
    @State private var working = false
    @State private var result = ""
    @State private var revision = 0
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var title: String { zh ? "片段存储与同步" : "Clip Storage & Sync" }

    var body: some View {
        #if os(macOS)
        VStack {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button(zh ? "完成" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal).padding(.top)
            settings
        }.frame(width: 520, height: 550)
        #else
        settings.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var settings: some View {
        Form {
            Section {
                if inventory.timestamp == nil { ProgressView() }
                else {
                    LabeledContent(zh ? "本机占用" : "Device storage", value: ByteCountFormatter.string(fromByteCount: inventory.bytes, countStyle: .file))
                    LabeledContent(zh ? "可离线播放" : "Available offline", value: "\(inventory.ready) / \(inventory.total)")
                    if inventory.total > 0 {
                        ProgressView(value: Double(inventory.ready), total: Double(inventory.total))
                    }
                    LabeledContent(zh ? "iCloud 已确认上传" : "Upload confirmed", value: String(inventory.uploaded))
                    LabeledContent(zh ? "等待上传确认" : "Awaiting upload", value: String(inventory.uploading))
                    DisclosureGroup(zh ? "待下载或生成 · \(inventory.waiting.count)" : "Waiting for download or export · \(inventory.waiting.count)") {
                        ForEach(Array(inventory.waiting.sorted().enumerated()), id: \.offset) { _, name in Text(name).font(.callout) }
                    }
                    if !inventory.cloud {
                        Label(zh ? "iCloud 云盘不可用，片段保留在本机。" : "iCloud Drive unavailable. Local clips stay on this device.", systemImage: "icloud.slash")
                    }
                }
            } footer: {
                Text(zh ? "同一片段只计算一次。占用空间包含待清理片段，不含“照片”中的原片。" : "Shared clips count once. Storage includes retired clips and excludes original recordings in Photos.")
            }
            Section {
                LabeledContent(zh ? "传输失败" : "Transfer failures", value: String(inventory.errors.count))
                ForEach(inventory.errors.keys.sorted(), id: \.self) { key in
                    Text(inventory.errors[key] ?? "").font(.callout).foregroundStyle(.orange)
                }
                Button {
                    FilmPreviews.reconcile(data, retryAll: true)
                    working = true
                    revision += 1
                } label: {
                    HStack {
                        Text(zh ? "重新检查并重试" : "Check and retry")
                        if working { ProgressView().controlSize(.small) }
                    }
                }.disabled(working || cleaning || !FilmPreviews.canManage(data))
                if let date = inventory.timestamp {
                    LabeledContent(zh ? "上次检查" : "Last checked") { Text(date, style: .time) }
                }
                #if os(iOS)
                if let error = UserDefaults.standard.string(forKey: "clips.backgroundError") {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
                if let date = UserDefaults.standard.object(forKey: "clips.lastBackgroundPass") as? Date {
                    LabeledContent(zh ? "上次后台检查" : "Last background check") { Text(date, style: .relative) }
                }
                #endif
            }
            Section {
                Button(role: .destructive) { confirming = true } label: {
                    Text(zh ? "清理未使用片段（\(inventory.eligible.count)）" : "Remove unused clips (\(inventory.eligible.count))")
                }.disabled(inventory.eligible.isEmpty || !canClean || cleaning)
                if cleaning { ProgressView() }
                if !result.isEmpty { Text(result).font(.footnote) }
                if let error = monitor.lastErrorMessage { Text(error).font(.footnote).foregroundStyle(.orange) }
            } footer: {
                Text(zh ? "片段移除 7 天后才可清理。请先同步所有设备。清理会删除本机和 iCloud 中的副本，保留原录像。" : "Clips become eligible 7 days after their last reference is removed. Sync all devices first. Cleanup removes local and iCloud copies and keeps the original recordings.")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(zh ? "从本机和 iCloud 删除未使用的片段？" : "Delete unused clips from this device and iCloud?", isPresented: $confirming, titleVisibility: .visible) {
            Button(zh ? "删除片段" : "Delete clips", role: .destructive) {
                let selected = inventory.eligible
                cleaning = true
                Task { await cleanup(selected) }
            }
        }
        .task(id: revision) {
            guard FilmPreviews.canManage(data) else {
                inventory.timestamp = Date()
                return
            }
            await monitor.refreshAccountStatus()
            while !Task.isCancelled {
                let files = FilmPreviews.references(data)
                let names = Dictionary(uniqueKeysWithValues: files.map { file, clip in
                    (file.lastPathComponent, (clip.trimmedNote ?? String(file.lastPathComponent.prefix(8))) + " · " + FilmStudy.label(clip.trim?.start ?? 0))
                })
                let errors = Dictionary(uniqueKeysWithValues: FilmPreviews.failures.map { ($0.key.lastPathComponent, $0.value) })
                let local = FilmPreviews.directory, retired = ClipRetirement.ledger
                let current = await Task.detached(priority: .utility) {
                    ClipInventory.scan(local: local, names: names, failures: errors, retired: retired)
                }.value
                if Task.isCancelled { return }
                inventory = current
                working = FilmPreviews.busy
                try? await Task.sleep(for: .seconds(working ? 2 : 8))
            }
        }
    }

    private var canClean: Bool {
        inventory.cloud && FilmPreviews.canManage(data) && !data.isLoading && data.errorMessage == nil &&
        !monitor.isSyncing && monitor.accountStatus == .available && monitor.lastErrorMessage == nil && !FilmPreviews.busy
    }

    private func cleanup(_ selected: Set<String>) async {
        defer { cleaning = false; revision += 1 }
        var count = 0
        let local = FilmPreviews.directory
        for name in selected {
            guard canClean else { break }
            let live = Set(FilmPreviews.references(data).keys.map(\.lastPathComponent))
            guard ClipRetirement.ledger.eligible(now: Date(), referenced: live).contains(name) else { continue }
            if await Task.detached(priority: .utility, operation: { ClipInventory.remove(name, local: local) }).value {
                ClipRetirement.ledger.removed[name] = nil
                count += 1
            }
        }
        result = zh ? "已清理 \(count) / \(selected.count) 个片段" : "Removed \(count) of \(selected.count) clips"
    }
}
