import SwiftUI
import UniformTypeIdentifiers

// SHARE & IMPORT ON THE MAC (LEDGER ORG-012, ORG-013, and the class list):
// the organization's data as a .hoopwise file for another coach (private
// athletes left out) and a .hoopwise file taken in after a preview of what it
// would change; the coach's class list spreadsheet (上课名单.xlsx) taken in —
// students, balances, classes, calendar — after a preview, undoable, and
// written back with the live numbers. Every decision is the shared code's
// (HoopwiseBundle, ClassList); these are the screens.

extension UTType {
    static var hoopwiseBundle: UTType { UTType(filenameExtension: "hoopwise") ?? .json }
    static var spreadsheet: UTType { UTType(filenameExtension: "xlsx") ?? .data }
}

// MARK: - The organization bundle

struct BundleShareSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var saving = false
    @State private var failed: String?

    private var organization: UUID? { data.organizationSelection.organization }
    private var mustChoose: Bool { OrganizationStore.hasSeveral && organization == nil }

    var body: some View {
        let stats = HoopwiseBundleExporter(dataManager: data, organization: organization).previewStats()
        VStack(alignment: .leading, spacing: 14) {
            Label(tr("Share Organization Data", "共享组织数据"), systemImage: "square.and.arrow.up").font(.title2.weight(.semibold))
            Text(tr("A .hoopwise file another coach opens in Hoopsidian: athletes, drills, coaches and venues. Photos of athletes go with them; money and guardians' private notes do not.",
                    "一个 .hoopwise 文件，另一位教练可以在 Hoopsidian 中打开：学员、训练、教练和场地。"))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if mustChoose {
                Label(tr("Choose one organization with the switch first.", "先用切换选择一个机构。"), systemImage: "building.2").foregroundStyle(.orange)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    row(tr("Athletes", "学员"), stats.studentCount)
                    row(tr("Drills", "训练"), stats.drillCount)
                    row(tr("Coaches", "教练"), stats.coachCount)
                    row(tr("Venues", "场地"), stats.locationCount)
                }
                if stats.excludedStudentCount > 0 {
                    Label(tr("\(stats.excludedStudentCount) private athletes are left out", "\(stats.excludedStudentCount) 位私密学员不会被分享"), systemImage: "lock.shield.fill")
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                if let file { ShareLink(item: file) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                Button(tr("Save…", "存储…")) { saving = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(file == nil)
                    .accessibilityIdentifier("bundle.save")
            }
        }
        .padding(20)
        .frame(width: 480, height: 340)
        .task {
            guard !mustChoose, stats.studentCount > 0 else { return }
            do { file = try HoopwiseBundleExporter(dataManager: data, organization: organization).exportToTempFile() }
            catch { failed = "\(error)" }
        }
        .fileExporter(isPresented: $saving, document: DataDocument(data: file.flatMap { try? Data(contentsOf: $0) } ?? Data()),
                      contentType: .hoopwiseBundle, defaultFilename: file?.lastPathComponent) { result in
            if case .failure(let error) = result { failed = error.localizedDescription } else { dismiss() }
        }
        .alert(tr("The file could not be made", "无法生成文件"), isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) {
            Button(tr("OK", "好")) {}
        } message: { Text(failed ?? "") }
    }

    private func row(_ title: String, _ n: Int) -> some View {
        GridRow {
            Text(title)
            Text("\(n)").monospacedDigit().fontWeight(.semibold)
        }
    }
}

/// A .hoopwise file read, its changes shown, merged on Import.
struct BundleImportSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    /// A file opened from Finder: read at once, no chooser.
    var url: URL? = nil
    @State private var picking = false
    @State private var plan: HoopwiseBundleImporter.ImportPlan?
    @State private var problem: String?
    @State private var done: String?

    private var organization: UUID? { data.organizationSelection.organization }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let done {
                    ContentUnavailableView(tr("Imported", "已导入"), systemImage: "checkmark.circle", description: Text(done))
                } else if let plan {
                    preview(plan)
                } else if let problem {
                    ContentUnavailableView(tr("Could Not Read the File", "无法读取文件"), systemImage: "exclamationmark.triangle", description: Text(problem))
                } else {
                    ContentUnavailableView(tr("Choose a .hoopwise File", "选择 .hoopwise 文件"), systemImage: "square.and.arrow.down",
                                           description: Text(tr("What would change is shown before anything is merged.", "合并前会先显示将要更改的内容。")))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                if done == nil { Button(tr("Choose File…", "选择文件…")) { picking = true } }
                Spacer()
                Button(done == nil ? tr("Cancel", "取消") : tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
                if let plan, done == nil {
                    Button(tr("Import", "导入")) { apply(plan) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(plan.summary.totalChanges == 0)
                        .accessibilityIdentifier("bundle.import")
                }
            }
            .padding(12)
        }
        .frame(width: 520, height: 520)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.hoopwiseBundle, .json]) { result in
            switch result {
            case .failure(let error): problem = error.localizedDescription
            case .success(let url): read(url)
            }
        }
        .onAppear { if let url { read(url) } else { picking = true } }
    }

    private func read(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do { plan = try HoopwiseBundleImporter(dataManager: data, organization: organization).analyze(url: url); problem = nil }
        catch { problem = (error as? LocalizedError)?.errorDescription ?? "\(error)"; plan = nil }
    }

    private func preview(_ plan: HoopwiseBundleImporter.ImportPlan) -> some View {
        let s = plan.summary
        return Form {
            Section {
                LabeledContent(tr("From", "来自"), value: s.sourceCoachName)
                LabeledContent(tr("Made", "导出时间"), value: s.bundleExportedAt.shown(date: .abbreviated, time: .shortened))
            }
            if s.totalChanges == 0 {
                Text(tr("Everything in this file is already up to date. Nothing to import.", "此文件中的所有数据已是最新版本，没有需要更新的内容。"))
                    .foregroundStyle(.secondary)
            } else {
                Section(tr("Athletes", "学员")) { counts(s.newStudents, s.updatedStudents, s.skippedStudents) }
                Section(tr("Drills", "训练")) { counts(s.newDrills, s.updatedDrills, s.skippedDrills) }
                Section(tr("Coaches", "教练")) { counts(s.newCoaches, s.updatedCoaches, s.skippedCoaches) }
                Section(tr("Venues", "场地")) { counts(s.newLocations, s.updatedLocations, s.skippedLocations) }
                if s.attendanceUpdates > 0 { LabeledContent(tr("Attendance updates", "考勤更新"), value: "\(s.attendanceUpdates)") }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func counts(_ new: Int, _ updated: Int, _ skipped: Int) -> some View {
        LabeledContent(tr("New", "新增")) { Text("\(new)").monospacedDigit().foregroundStyle(new > 0 ? .green : .secondary) }
        LabeledContent(tr("Updated", "更新")) { Text("\(updated)").monospacedDigit().foregroundStyle(updated > 0 ? .orange : .secondary) }
        LabeledContent(tr("Already up to date", "已是最新")) { Text("\(skipped)").monospacedDigit().foregroundStyle(.secondary) }
    }

    private func apply(_ plan: HoopwiseBundleImporter.ImportPlan) {
        do {
            try HoopwiseBundleImporter(dataManager: data, organization: organization).apply(plan)
            let s = plan.summary
            done = tr("From \(s.sourceCoachName): \(s.newStudents) new athletes, \(s.updatedStudents) updated; \(s.newDrills) new drills, \(s.updatedDrills) updated.",
                      "已从 \(s.sourceCoachName) 导入：\(s.newStudents) 位新学员，更新 \(s.updatedStudents) 位；\(s.newDrills) 个新训练，更新 \(s.updatedDrills) 个。")
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            self.plan = nil
        }
    }
}

// MARK: - The class list spreadsheet

struct ClassListImportSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager

    @State private var picking = true
    @State private var fileName: String?
    @State private var sheet: ClassList.Sheet?
    @State private var through = Calendar.current.date(byAdding: .weekOfYear, value: 12, to: Date()) ?? Date()
    @State private var problem: String?
    @State private var imported: SwiftDataManager.ClassListImportResult?
    @State private var done: String?

    private var mustChoose: Bool { OrganizationStore.hasSeveral && data.organizationForNewRecords == nil }

    private var plan: ClassList.Plan? {
        guard let sheet else { return nil }
        return ClassList.plan(sheet, students: data.scoped.students, contracts: data.scoped.contracts,
                              programs: data.scoped.programs, sessions: data.scoped.sessionEvents,
                              coaches: data.scoped.staffCoaches, accountCoach: (data.coach.id, data.coach.name),
                              options: ClassList.Options(from: Calendar.current.startOfDay(for: Date()), through: through))
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let done {
                    VStack(spacing: 14) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(.green)
                        Text(done).multilineTextAlignment(.center)
                        if imported != nil {
                            Button(tr("Undo This Import", "撤销这次导入"), role: .destructive) { undo() }
                                .accessibilityIdentifier("classList.undo")
                        }
                    }
                    .padding()
                } else if mustChoose {
                    ContentUnavailableView(tr("Choose an Organization First", "先选择机构"), systemImage: "building.2",
                                           description: Text(tr("A class list goes into one organization: pick which one with the switch.", "上课名单只导入一个机构：用切换选择要导入的机构。")))
                } else if let plan {
                    preview(plan)
                } else if let problem {
                    ContentUnavailableView(tr("Could Not Read the File", "无法读取"), systemImage: "exclamationmark.triangle", description: Text(problem))
                } else {
                    ContentUnavailableView(tr("Choose a Class List", "选择上课名单"), systemImage: "tablecells",
                                           description: Text(tr("An Excel file (.xlsx)", "Excel 文件（.xlsx）")))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                if done == nil { Button(tr("Choose File…", "选择文件…")) { picking = true } }
                Spacer()
                Button(done == nil ? tr("Cancel", "取消") : tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
                if let plan, done == nil, !mustChoose {
                    Button(tr("Import", "导入")) { apply(plan) }.keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("classList.import")
                }
            }
            .padding(12)
        }
        .frame(width: 620, height: 680)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.spreadsheet]) { load($0) }
    }

    private func preview(_ plan: ClassList.Plan) -> some View {
        Form {
            Section {
                LabeledContent(tr("New athletes", "新学员"), value: "\(plan.newStudentCount)")
                LabeledContent(tr("Balances", "课时余额"), value: "\(plan.balanceCount)")
                LabeledContent(tr("New classes", "新班级"), value: "\(plan.newClassCount)")
                LabeledContent(tr("Sessions on the calendar", "课程（日历）"), value: "\(plan.sessionCount)")
                DatePicker(tr("Schedule through", "排课至"), selection: $through, in: Date()..., displayedComponents: .date)
            } header: {
                Text(fileName ?? "")
            } footer: {
                Text(tr("Sessions are \(plan.options.durationMinutes) minutes. Month balances become sessions at 4 a month (one class a week). Phases can be added later.",
                        "每节课 \(plan.options.durationMinutes) 分钟。按月的余额按每月 4 节（每周一次）换算成课时。阶段可以之后再添加。"))
            }
            if !plan.issues.isEmpty {
                Section(tr("Check these", "请检查")) {
                    ForEach(plan.issues) { issue in
                        Label((issue.row.map { tr("Row \($0) · ", "第 \($0) 行 · ") } ?? "") + issue.message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            ForEach(plan.classes) { planned in
                Section {
                    ForEach(planned.studentIds, id: \.self) { id in studentRow(plan.students.first { $0.id == id }) }
                } header: {
                    HStack {
                        Text(planned.block.canonicalTitle)
                        Spacer()
                        Text(planned.isNew ? tr("New", "新建") : tr("Existing", "已有"))
                    }
                } footer: {
                    Text(tr("\(planned.block.coach ?? "No coach") · \(planned.sessionStarts.count) sessions added",
                            "\(planned.block.coach ?? "未指定教练") · 新增 \(planned.sessionStarts.count) 节课"))
                }
            }
            if !plan.withoutClass.isEmpty {
                Section(tr("No class (long-term absent)", "无班级（长期不来）")) {
                    ForEach(plan.withoutClass, id: \.self) { id in studentRow(plan.students.first { $0.id == id }) }
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func studentRow(_ student: ClassList.PlannedStudent?) -> some View {
        if let student {
            HStack {
                Text(student.name)
                if student.isNew { Text(tr("New", "新")).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor) }
                Spacer()
                Text(balance(student)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func balance(_ s: ClassList.PlannedStudent) -> String {
        if let kept = s.keptExistingBalance { return tr("keeps \(kept)", "保留 \(kept) 节") }
        guard let n = s.balanceSessions else { return "—" }
        if s.monthsBased, let months = s.monthsLeft { return tr("\(months.formatted()) mo = \(n)", "\(months.formatted()) 月 = \(n) 节") }
        return tr("\(n) sessions", "\(n) 节")
    }

    private func load(_ result: Result<URL, Error>) {
        problem = nil
        switch result {
        case .failure(let error): problem = error.localizedDescription
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                guard let parsed = ClassList.parse(try XLSX.read(try Data(contentsOf: url))) else {
                    problem = tr("No 课程 · 教练 · 学生 header row was found.", "没有找到「课程 · 教练 · 学生」表头。")
                    return
                }
                fileName = url.lastPathComponent
                sheet = parsed
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func apply(_ plan: ClassList.Plan) {
        let result = data.applyClassListImport(plan, organization: data.organizationForNewRecords)
        imported = result
        undoManager?.registerUndo(withTarget: data) { dm in dm.undoClassListImport(result) }
        undoManager?.setActionName(tr("Import Class List", "导入上课名单"))
        done = tr("Imported \(plan.students.count) athletes, \(plan.classes.count) classes and \(plan.sessionCount) sessions.",
                  "已导入 \(plan.students.count) 名学员、\(plan.classes.count) 个班级、\(plan.sessionCount) 节课。")
    }

    private func undo() {
        guard let imported else { return }
        // The import is the last thing done here: Edit ▸ Undo takes it back.
        if undoManager?.undoActionName == tr("Import Class List", "导入上课名单") {
            undoManager?.undo()
        } else {
            data.undoClassListImport(imported)
        }
        self.imported = nil
        done = tr("The import was undone.", "已撤销这次导入。")
    }
}

/// The class list written back with today's numbers.
enum ClassListFile {
    @MainActor
    static func data(_ data: DataManager) throws -> Data {
        let sheets = ClassList.export(programs: data.scoped.programs, students: data.scoped.students,
                                      contracts: data.scoped.contracts, coaches: data.scoped.staffCoaches,
                                      accountCoach: (data.coach.id, data.coach.name))
        return try XLSX.write(sheets, stylesheet: ClassList.exportStylesheet)
    }
}
