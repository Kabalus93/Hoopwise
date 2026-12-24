import SwiftUI
import UniformTypeIdentifiers

// THE ATHLETES PAGE'S TOOLS (LEDGER ATL-010 … ATL-013), from the toolbar's
// More menu: Remove Photo Backgrounds… (every photo that still has its
// background cut out on this Mac; the originals kept so they can be put back),
// Evaluate Levels and Set Backgrounds… (the levels worked out again, how many
// at each, the photos' state), Export Athletes… (chosen athletes as a
// .hoopwise.json file with their profiles, contracts and history) and Import
// Athletes… (such a file: what it holds, then Import; Edit ▸ Undo takes the
// new athletes out again).

// MARK: - Remove photo backgrounds

struct PhotoBackgroundBatchSheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable { case ready, running, finished }
    private enum Job { case remove, undo }
    @State private var phase: Phase = .ready
    @State private var job: Job = .remove
    @State private var total = 0
    @State private var done = 0
    @State private var unchanged = 0
    @State private var work: Task<Void, Never>?

    private var waiting: Int { ProfileBackgroundBatch.candidates(in: data.students).count }
    private var restorable: Int { ProfileBackgroundBatch.restorable(in: data.students).count }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                Image(systemName: "person.crop.circle.badge.minus")
                    .font(.system(size: 40, weight: .light)).foregroundStyle(Color.accentColor)
                switch phase {
                case .ready: ready
                case .running:
                    Text(tr("Working on \(min(done + unchanged + 1, total)) of \(total)", "正在处理 \(min(done + unchanged + 1, total)) / \(total)"))
                        .font(.title3.weight(.semibold)).monospacedDigit()
                    ProgressView(value: Double(done + unchanged), total: Double(max(total, 1)))
                    Button(tr("Stop", "停止"), role: .destructive) { work?.cancel() }
                        .accessibilityIdentifier("photoBatch.stop")
                case .finished:
                    Text(job == .remove ? tr("\(plural(done, "photo")) cut out", "已去除 \(done) 张照片的背景")
                                        : tr("\(plural(done, "original photo")) put back", "已恢复 \(done) 张原始照片"))
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("photoBatch.result")
                    if unchanged > 0 {
                        Text(job == .remove
                             ? tr("\(plural(unchanged, "photo")) left as they were: no person was found, or the original could not be kept.",
                                  "\(unchanged) 张保持原样：未找到人物，或无法保留原图。")
                             : tr("\(plural(unchanged, "photo")) not put back.", "\(unchanged) 张未恢复。"))
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if job == .remove, done > 0 {
                        Text(tr("The originals are kept on this Mac — you can put them back from here at any time.",
                                "原始照片保留在这台 Mac 上，可随时在这里恢复。"))
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Spacer()
                Button(phase == .ready ? tr("Close", "关闭") : tr("Done", "完成")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(phase == .running)
            }
            .padding(12)
        }
        .frame(width: 500, height: 420)
        .interactiveDismissDisabled(phase == .running)
        .onDisappear { work?.cancel() }
        .accessibilityIdentifier("photoBatch.sheet")
    }

    @ViewBuilder private var ready: some View {
        Text(waiting == 0 ? tr("No photo has a background left to remove", "没有带背景的照片了")
                          : tr("\(plural(waiting, "photo")) still with a background", "\(waiting) 张照片仍带有背景"))
            .font(.title3.weight(.semibold))
            .accessibilityIdentifier("photoBatch.waiting")
        Text(tr("The person is cut out of each photo on this Mac. Every original is kept on this Mac, and you can put them back from here. A photo in which no person is found is left as it is. Photos never leave the Mac.",
                "在这台 Mac 上把人物从每张照片里抠出来。每张原始照片都保留在这台 Mac 上，可以在这里恢复。找不到人物的照片保持原样。照片不会离开设备。"))
            .foregroundStyle(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        if waiting > 0 {
            Button(tr("Remove the Background of \(plural(waiting, "Photo"))", "去除 \(waiting) 张照片的背景")) { run(.remove) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .accessibilityIdentifier("photoBatch.start")
        }
        if restorable > 0 {
            Button { run(.undo) } label: {
                Label(tr("Put \(plural(restorable, "Original Photo")) Back", "恢复 \(restorable) 张原始照片"), systemImage: "arrow.uturn.backward")
            }
            .accessibilityIdentifier("photoBatch.undo")
            Text(tr("Only on the device that removed the backgrounds. A photo retaken since is not replaced.",
                    "只在执行过去除背景的设备上可以恢复。之后重拍过的照片不会被替换。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func run(_ which: Job) {
        job = which
        let ids = (which == .remove ? ProfileBackgroundBatch.candidates(in: data.students)
                                    : ProfileBackgroundBatch.restorable(in: data.students)).map(\.id)
        total = ids.count; done = 0; unchanged = 0
        phase = .running
        work = Task {
            for id in ids {
                if Task.isCancelled { break }
                // The stored record as it is NOW (an edit elsewhere is kept).
                guard var student = data.students.first(where: { $0.id == id }),
                      let photo = student.profileImageData else { unchanged += 1; continue }
                switch which {
                case .remove:
                    let result = await Task.detached(priority: .userInitiated) { ProfileBackgroundBatch.cutOut(photo) }.value
                    if Task.isCancelled { break }
                    // Only ever replaced when it can be put back.
                    if let result, ProfileBackgroundBatch.keepOriginal(photo, cutout: result.photo, for: id) {
                        student.profileImageData = result.photo
                        student.thumbnailImageData = result.thumbnail
                        data.updateStudent(student)
                        done += 1
                    } else {
                        unchanged += 1
                    }
                case .undo:
                    if let original = ProfileBackgroundBatch.original(for: id) {
                        student.profileImageData = original
                        student.thumbnailImageData = makeProfileThumbnailData(from: original)
                        data.updateStudent(student)
                        ProfileBackgroundBatch.forgetOriginal(for: id)
                        done += 1
                    } else {
                        unchanged += 1
                    }
                }
                await Task.yield()
            }
            phase = .finished
        }
    }
}

// MARK: - Evaluate levels

/// The levels worked out again now, and where everyone stands: how many at
/// each level (in its colour), how many have none, and the photos' state —
/// the colour behind a cut-out IS the level, so nothing is written into photos.
struct LevelEvaluationSheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var evaluatedAt: Date?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let students = data.students
        let tiers = students.compactMap { data.skillTier(for: $0.id) }
        let none = students.count - tiers.count
        let cutOuts = students.filter { $0.profileImageData.map(ProfilePhotoEncoding.isTransparent(data:)) ?? false }.count
        let withBackground = ProfileBackgroundBatch.candidates(in: students).count
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(SkillTier.allCases, id: \.self) { tier in
                        row(Color(hex: tier.hex), tier.title(chinese: zh), tiers.filter { $0 == tier }.count)
                    }
                    row(Color(hex: PhotoPalette.unranked), tr("No level", "没有水平"), none)
                } header: {
                    Text(tr("Level in the Class", "班内水平"))
                } footer: {
                    Text(tr("A level is the athlete's skill average — your ratings, moved by games, drills and the Guide (the rating preset) — against their class's. It needs four rated skills and three ranked athletes in the class. Private clients have no level. Level names are for you only.",
                            "水平是学员的技能平均分（你的评分，经比赛、练习和训练指南按评定方式调整）与本班平均的比较。需要评估四项技能，且班里至少三名学员可比较。私教学员没有水平。水平名称只给教练看。"))
                }
                Section {
                    row(nil, tr("Photos with the background removed", "已去除背景的照片"), cutOuts)
                    row(nil, tr("Photos that still have a background", "仍带背景的照片"), withBackground)
                } header: {
                    Text(tr("Photo Backgrounds", "照片背景"))
                } footer: {
                    Text(tr("The level's colour shows behind a photo whose background was removed and follows the level by itself. A photo that still has its background shows none — use Remove Photo Backgrounds for those.",
                            "水平的颜色显示在已去除背景的照片后面，并随水平变化自动更新。仍带背景的照片不显示水平——可在“去除照片背景”中处理。"))
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let evaluatedAt {
                    Text(tr("Evaluated at ", "已于 ") + evaluatedAt.shown(date: .omitted, time: .standard))
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("levels.evaluatedAt")
                }
                Spacer()
                Button { data.rebuildSkillTiers(); evaluatedAt = Date() } label: {
                    Label(tr("Evaluate Again", "重新评估"), systemImage: "arrow.clockwise")
                }
                .accessibilityIdentifier("levels.evaluate")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 520, height: 600)
        .onAppear { data.rebuildSkillTiers(); evaluatedAt = Date() }
        .accessibilityIdentifier("levels.sheet")
    }

    private func row(_ colour: Color?, _ title: String, _ count: Int) -> some View {
        LabeledContent {
            Text("\(count)").monospacedDigit()
        } label: {
            HStack(spacing: 8) {
                if let colour { Circle().fill(colour).frame(width: 11, height: 11) }
                Text(title)
            }
        }
    }
}

// MARK: - Export athletes

/// Choose athletes (search, select all), then save the .hoopwise.json file or
/// share it; it carries their profiles, contracts, measurements and history.
struct StudentExportSheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Set<UUID>()
    @State private var query = ""
    @State private var saving: Data?
    @State private var shareURL: URL?

    private var listed: [Student] {
        data.scoped.students
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { NameIndex.cached(name: $0.name, secondary: $0.chineseName).sortKey < NameIndex.cached(name: $1.name, secondary: $1.chineseName).sortKey }
    }

    static func summary(_ ids: Set<UUID>, in data: DataManager) -> String {
        let players = data.players.filter { ids.contains($0.studentId) }.count
        let contracts = data.contracts.filter { ids.contains($0.studentId) }.count
        let measurements = data.measurements.filter { ids.contains($0.studentId) }.count
        var parts = [tr(plural(ids.count, "athlete"), "\(ids.count) 名学员")]
        if players > 0 { parts.append(tr(plural(players, "profile"), "\(players) 份资料")) }
        if contracts > 0 { parts.append(tr(plural(contracts, "contract"), "\(contracts) 份合同")) }
        if measurements > 0 { parts.append(tr(plural(measurements, "measurement"), "\(measurements) 条测量")) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        let listed = listed
        VStack(spacing: 0) {
            HStack {
                Text(tr("Export Athletes", "导出学员")).font(.headline)
                Spacer()
                TextField(tr("Search", "搜索"), text: $query).textFieldStyle(.roundedBorder).frame(width: 200)
                    .accessibilityIdentifier("transfer.search")
                Button(listed.allSatisfy { chosen.contains($0.id) } && !listed.isEmpty ? tr("Select None", "全不选") : tr("Select All", "全选")) {
                    if listed.allSatisfy({ chosen.contains($0.id) }) { chosen.subtract(listed.map(\.id)) } else { chosen.formUnion(listed.map(\.id)) }
                }
                .keyboardShortcut("a")
                .accessibilityIdentifier("transfer.selectAll")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            List(listed) { s in
                Toggle(isOn: Binding(get: { chosen.contains(s.id) },
                                     set: { if $0 { chosen.insert(s.id) } else { chosen.remove(s.id) } })) {
                    HStack(spacing: 10) {
                        AthleteAvatar(student: s, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.primaryDisplayName)
                            if let second = s.secondaryNameLine { Text(second).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("transfer.athlete")
            }
            Divider()
            HStack {
                Text(chosen.isEmpty ? tr("Pick at least one athlete. Profile photos and history are included.", "至少选一名学员。头像和历史记录会一起导出。")
                                    : tr("Includes \(Self.summary(chosen, in: data)). Open it in Hoopsidian ▸ Import Athletes.", "包括 \(Self.summary(chosen, in: data))。在 Hoopsidian ▸ 导入学员 中打开。"))
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("transfer.summary")
                Spacer()
                if let shareURL { ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                Button(tr("Save…", "存储…")) { saving = file() }.disabled(chosen.isEmpty)
                    .accessibilityIdentifier("transfer.save")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(width: 620, height: 620)
        .task(id: chosen) { shareURL = chosen.isEmpty ? nil : file().flatMap { ExportFiles.write($0, name: StudentTransferBundle.fileName()) } }
        .fileExporter(isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } }),
                      document: DataDocument(data: saving ?? Data()), contentType: .json,
                      defaultFilename: StudentTransferBundle.fileName()) { _ in }
    }

    private func file() -> Data? {
        let picked = data.students.filter { chosen.contains($0.id) }
        return StudentTransferBundle.encode(StudentTransferBundle.make(students: picked, dataManager: data))
    }
}

// MARK: - Import athletes

struct StudentImportSheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    @State private var bundle: StudentTransferBundle?
    @State private var picking = false
    @State private var error: String?
    @State private var result: (added: Int, skipped: Int)?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Import Athletes", "导入学员")).font(.headline)
                Spacer()
                Button(tr("Choose a File…", "选择文件…")) { picking = true }
                    .accessibilityIdentifier("transfer.choose")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                if let error { Text(error).foregroundStyle(.red).font(.callout) }
                Spacer()
                if let bundle, result == nil {
                    Button(tr("Cancel", "取消")) { self.bundle = nil }
                    Button(tr("Import", "导入")) { run(bundle) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("transfer.import")
                } else {
                    Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(12)
        }
        .frame(width: 560, height: 600)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .data]) { r in
            guard case .success(let url) = r else { return }
            load(url)
        }
    }

    @ViewBuilder private var content: some View {
        if let result {
            ContentUnavailableView {
                Label(tr("Imported \(plural(result.added, "athlete"))", "已导入 \(result.added) 名学员"), systemImage: "checkmark.seal.fill")
            } description: {
                Text(result.skipped > 0 ? tr("\(result.skipped) skipped (already here). Edit ▸ Undo takes the new athletes out again.", "\(result.skipped) 名已存在，已跳过。编辑 ▸ 撤销可移除新导入的学员。")
                                        : tr("Edit ▸ Undo takes them out again.", "编辑 ▸ 撤销可移除它们。"))
            }
            .accessibilityIdentifier("transfer.result")
        } else if let bundle {
            Form {
                Section {
                    LabeledContent(tr("Exported", "导出于"), value: bundle.exportedAt.shown(date: .abbreviated, time: .shortened))
                    if let by = bundle.exportedBy { LabeledContent(tr("From", "来自"), value: by) }
                    LabeledContent(tr("Athletes", "学员"), value: "\(bundle.students.count)")
                    LabeledContent(tr("Profiles", "资料"), value: "\(bundle.players.count)")
                    LabeledContent(tr("Contracts", "合同"), value: "\(bundle.contracts.count)")
                    LabeledContent(tr("Measurements", "测量"), value: "\(bundle.measurements.count)")
                }
                Section(tr("Will Be Imported", "将导入")) {
                    let here = Set(data.students.map(\.id))
                    let collisions = bundle.students.filter { here.contains($0.id) }.count
                    if collisions > 0 {
                        Label(tr("\(collisions) already here — they will be skipped.", "\(collisions) 名已存在——将跳过。"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    if data.organizationForNewRecords == nil {
                        Label(tr("Choose one organization in the sidebar first.", "先在侧边栏选择一个机构。"), systemImage: "building.2")
                            .foregroundStyle(.orange)
                    }
                    ForEach(bundle.students.prefix(30)) { s in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.primaryDisplayName)
                            if let second = s.secondaryNameLine { Text(second).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    if bundle.students.count > 30 { Text(tr("and \(bundle.students.count - 30) more", "还有 \(bundle.students.count - 30) 名")).foregroundStyle(.secondary) }
                }
            }
            .formStyle(.grouped)
            .accessibilityIdentifier("transfer.preview")
        } else {
            ContentUnavailableView {
                Label(tr("Choose an Export File", "选择导出文件"), systemImage: "tray.and.arrow.down")
            } description: {
                Text(tr("A Hoopsidian-Students-….hoopwise.json file from another coach's Hoopsidian.", "另一位教练的 Hoopsidian 导出的 Hoopsidian-Students-….hoopwise.json 文件。"))
            } actions: {
                Button(tr("Choose a File…", "选择文件…")) { picking = true }
            }
        }
    }

    private func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let parsed = try StudentTransferBundle.decode(Data(contentsOf: url))
            guard parsed.schemaVersion <= StudentTransferBundle.currentSchemaVersion else {
                error = tr("This file was exported by a newer version of Hoopsidian.", "这个文件来自更新版本的 Hoopsidian。")
                return
            }
            bundle = parsed; error = nil; result = nil
        } catch {
            self.error = tr("Couldn't read this file. It may be damaged or not a Hoopsidian export.", "无法读取这个文件，可能已损坏或不是 Hoopsidian 导出文件。")
        }
    }

    private func run(_ bundle: StudentTransferBundle) {
        guard data.organizationForNewRecords != nil else {
            error = tr("Choose one organization in the sidebar first, then import.", "先在侧边栏选择一个机构，再导入。")
            return
        }
        let before = Set(data.students.map(\.id))
        result = data.importStudentBundle(bundle)
        let added = data.students.filter { !before.contains($0.id) }
        undoManager?.registerUndo(withTarget: data) { dm in
            for s in added { if let current = dm.students.first(where: { $0.id == s.id }) { dm.deleteStudent(current) } }
        }
        undoManager?.setActionName(tr("Import Athletes", "导入学员"))
    }
}
