import SwiftUI
import UniformTypeIdentifiers

// ATHLETES (SPEC.md §4.5, Contacts' model): groups | the indexed list | the
// card. The list is A–Z by pinyin with an index rail (Chinese first in
// Chinese), searched with ⌘F the way every name search in the app is (tones
// and spaces never matter). Click shows the card; double-click or ⌥⏎ opens
// the athlete in a window of its own; ⌘-click and ⇧-click select several
// (Add to Class ▸, Delete…). An athlete dragged onto a class or team joins it.

struct AthletesPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.undoManager) private var undoManager
    let model: WindowModel

    @SceneStorage("athletes.group") private var groupRaw = ""
    @State private var selection = Set<UUID>()
    @State private var query = ""
    @State private var editing = false
    @State private var sheet: AthleteSheet?
    @FocusState private var searchFocused: Bool
    @State private var importingClassList = false
    @State private var classListFile: Data?
    @State private var creating = false
    @State private var note: String?
    @State private var tool: AthletesTool?

    enum AthletesTool: String, Identifiable { case photoBatch, levels, export, importing; var id: String { rawValue } }

    private var group: AthleteGroup { AthleteGroup(stored: groupRaw) ?? .all }

    private var students: [Student] { data.scoped.students }

    /// The group's athletes matching the search, A–Z by pinyin.
    private var listed: [Student] {
        data.athletes(in: group, among: students)
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { index($0).sortKey < index($1).sortKey }
    }

    private func index(_ s: Student) -> NameIndex { NameIndex.cached(name: s.name, secondary: s.chineseName) }

    var body: some View {
        let list = listed
        let groupBinding = Binding(get: { group }, set: { groupRaw = $0.stored; selection.removeAll() })
        GeometryReader { geo in
            // Three columns when there is room (Contacts); in a narrow window
            // the groups fold into a menu over the list.
            let wide = geo.size.width >= 1020
            HStack(spacing: 0) {
                if wide {
                    AthleteGroupsColumn(students: students, group: groupBinding, dropped: enrol)
                        .frame(width: 200)
                    Divider()
                }
                VStack(spacing: 0) {
                    if !wide {
                        AthleteGroupMenu(students: students, group: groupBinding)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                        Divider()
                    }
                    AthleteList(students: list, selection: $selection, sheet: $sheet, query: query,
                                open: openInWindow, addToClass: enrol)
                }
                .frame(width: wide ? 290 : 260)
                Divider()
                detail(list)
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search athletes", "搜索学员")))
        .searchFocused($searchFocused)
        .onChange(of: model.pendingFind) { _, now in if now { model.pendingFind = false; searchFocused = true } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label(tr("New Athlete", "新建学员"), systemImage: "person.badge.plus") }
                    .help(tr("New Athlete", "新建学员") + "  ⇧⌘N")
                    .accessibilityIdentifier("athletes.new")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("Import Class List…", "导入上课名单…")) { importingClassList = true }
                    Button(tr("Export Class List…", "导出上课名单…")) { exportClassList() }
                } label: {
                    Label(tr("Class List", "上课名单"), systemImage: "tablecells")
                }
                .help(tr("The class list spreadsheet (上课名单.xlsx)", "上课名单表格（.xlsx）"))
                .accessibilityIdentifier("athletes.classList")
            }
            // LEDGER ATL-010 … 013 (AthleteTools.swift).
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("Remove Photo Backgrounds…", "去除照片背景…")) { tool = .photoBatch }
                        .accessibilityIdentifier("athletes.photoBatch")
                    Button(tr("Evaluate Levels and Set Backgrounds…", "评估水平并设置背景…")) { tool = .levels }
                        .accessibilityIdentifier("athletes.levels")
                    Divider()
                    Button(tr("Export Athletes…", "导出学员…")) { tool = .export }
                        .accessibilityIdentifier("athletes.export")
                    Button(tr("Import Athletes…", "导入学员…")) { tool = .importing }
                        .accessibilityIdentifier("athletes.import")
                } label: {
                    Label(tr("More", "更多"), systemImage: "ellipsis.circle")
                }
                .help(tr("Photo backgrounds, levels, export and import", "照片背景、水平、导出和导入"))
                .accessibilityIdentifier("athletes.more")
            }
        }
        .sheet(isPresented: $importingClassList) { ClassListImportSheet() }
        .sheet(item: $tool) { t in
            switch t {
            case .photoBatch: PhotoBackgroundBatchSheetMac()
            case .levels: LevelEvaluationSheetMac()
            case .export: StudentExportSheetMac()
            case .importing: StudentImportSheetMac()
            }
        }
        .fileExporter(isPresented: Binding(get: { classListFile != nil }, set: { if !$0 { classListFile = nil } }),
                      document: DataDocument(data: classListFile ?? Data()), contentType: .spreadsheet,
                      defaultFilename: ClassList.exportFilename()) { _ in }
        .overlay(alignment: .bottom) {
            if let note {
                Text(note).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 18)
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $creating) {
            NewAthleteSheet { id in
                groupRaw = AthleteGroup.all.stored
                selection = [id]
            }
        }
        .sheet(item: Binding(get: { sheet.flatMap { $0.isDialog ? nil : $0 } }, set: { sheet = $0 })) { s in
            sheetView(s)
        }
        .confirmationDialog(deleteTitle, isPresented: Binding(
            get: { sheet?.isDialog ?? false }, set: { if !$0 { sheet = nil } }), titleVisibility: .visible) {
            Button(tr("Delete", "删除"), role: .destructive) { deleteConfirmed() }
            Button(tr("Cancel", "取消"), role: .cancel) { sheet = nil }
        } message: {
            Text(deleteMessage)
        }
        .focusedSceneValue(\.athleteCommands, commands)
        .onChange(of: selection) { _, _ in editing = false }
        .onAppear {
            #if DEBUG
            // HOOPWISE_MAC_ATHLETES_TOOL=photoBatch|levels|export|importing (screenshots).
            if let raw = ProcessInfo.processInfo.environment["HOOPWISE_MAC_ATHLETES_TOOL"], let t = AthletesTool(rawValue: raw) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { tool = t }
            }
            #endif
            takePending()
            if model.pendingFind { model.pendingFind = false; DispatchQueue.main.async { searchFocused = true } }
        }
        .onChange(of: model.pendingAthlete) { _, _ in takePending() }
        .onChange(of: model.pendingNewAthlete) { _, wanted in
            if wanted { model.pendingNewAthlete = false; creating = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseStudentDeleted)) { note in
            if let id = note.object as? UUID { selection.remove(id) }
        }
    }

    @ViewBuilder
    private func detail(_ list: [Student]) -> some View {
        if selection.count == 1, let id = selection.first {
            AthleteCard(studentId: id, editing: $editing, sheet: $sheet)
                .id(id)
        } else if selection.count > 1 {
            ContentUnavailableView {
                Label(tr("\(selection.count) Athletes", "\(selection.count) 名学员"), systemImage: "person.2")
            } description: {
                Text(tr("Add them to a class from the list's menu, or drag them onto a class or team.",
                        "可在列表菜单中加入训练班，或把他们拖到训练班或球队上。"))
            } actions: {
                Button(tr("Delete \(selection.count) Athletes…", "删除 \(selection.count) 名学员…"), role: .destructive) {
                    sheet = .deleteMany(Array(selection))
                }
            }
        } else if list.isEmpty {
            ContentUnavailableView {
                Label(query.isEmpty ? tr("No Athletes Here", "这里没有学员") : tr("No Matches", "没有匹配的学员"),
                      systemImage: "person.crop.circle.badge.questionmark")
            } description: {
                Text(query.isEmpty ? tr("This group is empty.", "这个分组是空的。")
                                   : tr("No athlete in \(data.title(of: group)) matches “\(query)”.", "\(data.title(of: group)) 中没有学员匹配“\(query)”。"))
            } actions: {
                Button(tr("New Athlete", "新建学员")) { creating = true }
            }
        } else {
            ContentUnavailableView(tr("Choose an Athlete", "选择一名学员"), systemImage: "person.crop.rectangle",
                                   description: Text(tr("\(list.count) athletes in \(data.title(of: group))", "\(data.title(of: group))共 \(list.count) 名学员")))
        }
    }

    @ViewBuilder
    private func sheetView(_ s: AthleteSheet) -> some View {
        switch s {
        case .evaluate(let id):
            if let student = data.students.first(where: { $0.id == id }) { EvaluateEveryoneSheet(students: [student]) }
        case .logContact(let id): LogContactSheet(studentId: id)
        case .versions(let id): StudentVersionsSheet(studentId: id)
        case .level(let id): LevelPathSheet(studentId: id)
        case .playerCard(let id): PlayerCardSheet(studentId: id)
        case .report(let id): ProgressReportExportSheet(studentId: id)
        case .post(let id): AthletePostSheet(studentId: id)
        case .moveOrganization(let id):
            if let st = data.students.first(where: { $0.id == id }) {
                MacOrganizationMoveSheet(title: st.primaryDisplayName, current: data.organizationScope.of(st),
                                         plan: { _ in data.organizationMovePlan(forStudent: st) })
            }
        case .delete, .deleteMany: EmptyView()
        }
    }

    // MARK: Commands

    private var selected: Student? {
        guard selection.count == 1, let id = selection.first else { return nil }
        return data.students.first { $0.id == id }
    }

    private var commands: AthleteCommands {
        AthleteCommands(
            new: { creating = true },
            edit: selected.map { _ in { editing = true } },
            evaluate: selected.map { s in { sheet = .evaluate(s.id) } },
            logContact: selected.map { s in { sheet = .logContact(s.id) } },
            openInWindow: selected.map { s in { openInWindow(s.id) } },
            delete: selection.isEmpty ? nil : {
                sheet = selection.count == 1 ? .delete(selection.first!) : .deleteMany(Array(selection))
            },
            card: selected.map { s in { sheet = .playerCard(s.id) } },
            report: selected.map { s in { sheet = .report(s.id) } },
            post: selected.map { s in { sheet = .post(s.id) } })
    }

    private func openInWindow(_ id: UUID) { openWindow(value: MacRoute.athlete(id)) }

    private func exportClassList() {
        classListFile = try? ClassListFile.data(data)
        if classListFile == nil { note = tr("The class list could not be written", "无法生成上课名单") }
    }

    private func takePending() {
        #if DEBUG
        // HOOPWISE_MAC_ATHLETE=<first | name> selects an athlete (screenshots);
        // HOOPWISE_MAC_ATHLETE_EDIT=1 opens it in edit mode.
        let env = ProcessInfo.processInfo.environment
        if model.pendingAthlete == nil, selection.isEmpty, let want = env["HOOPWISE_MAC_ATHLETE"] {
            let pick = want == "first" ? listed.first : students.first { $0.matchesSearch(want) }
            if let pick {
                selection = [pick.id]
                if env["HOOPWISE_MAC_ATHLETE_EDIT"] == "1" { DispatchQueue.main.async { editing = true } }
                // HOOPWISE_MAC_ATHLETE_SHEET=card|report|post opens an export.
                let id = pick.id
                switch env["HOOPWISE_MAC_ATHLETE_SHEET"] {
                case "card": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { sheet = .playerCard(id) }
                case "report": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { sheet = .report(id) }
                case "post": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { sheet = .post(id) }
                default: break
                }
            }
            return
        }
        #endif
        guard let id = model.pendingAthlete else { return }
        model.pendingAthlete = nil
        if !data.athletes(in: group, among: students).contains(where: { $0.id == id }) { groupRaw = AthleteGroup.all.stored }
        query = ""
        selection = [id]
    }

    // MARK: Enrol (drag onto a class or team, or Add to Class ▸)

    private func enrol(_ target: AthleteGroup, _ ids: [UUID]) {
        switch target {
        case .classGroup(let programId):
            guard let program = data.programs.first(where: { $0.id == programId }) else { return }
            let joining = ids.filter { !program.enrolledStudentIds.contains($0) }
            for id in joining { data.addStudentEnrollment(studentId: id, programId: programId) }
            if !joining.isEmpty {
                undoManager?.registerUndo(withTarget: data) { dm in
                    for id in joining { dm.removeStudentEnrollment(studentId: id, programId: programId) }
                }
                undoManager?.setActionName(tr("Add to Class", "加入训练班"))
            }
            show(joining.isEmpty ? tr("Already in \(program.name)", "已在\(program.name)中")
                                 : tr("\(joining.count) added to \(program.name) and its upcoming sessions", "\(joining.count) 人已加入\(program.name)及其之后的课程"))
        case .team(let teamId):
            guard var team = data.teams.first(where: { $0.id == teamId }) else { return }
            let before = team
            let joining = ids.filter { !team.playerIds.contains($0) }
            team.playerIds.append(contentsOf: joining)
            if !joining.isEmpty {
                data.updateTeam(team)
                undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
                undoManager?.setActionName(tr("Add to Team", "加入球队"))
            }
            show(joining.isEmpty ? tr("Already on \(team.name)", "已在\(team.name)中")
                                 : tr("\(joining.count) added to \(team.name)", "\(joining.count) 人已加入\(team.name)"))
        default:
            break
        }
    }

    private func show(_ text: String) {
        withAnimation { note = text }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation { if note == text { note = nil } }
        }
    }

    // MARK: Delete

    private var doomed: [Student] {
        switch sheet {
        case .delete(let id): data.students.filter { $0.id == id }
        case .deleteMany(let ids): data.students.filter { ids.contains($0.id) }
        default: []
        }
    }

    private var deleteTitle: String {
        let d = doomed
        if d.count == 1 { return tr("Delete \(d[0].primaryDisplayName)?", "删除\(d[0].primaryDisplayName)？") }
        return tr("Delete \(d.count) athletes?", "删除 \(d.count) 名学员？")
    }

    private var deleteMessage: String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let d = doomed
        if d.count == 1 { return data.athleteDeletionMessage(for: d[0].id, chinese: zh) }
        return tr("This can't be undone. Their profiles, photos, guardian details, contracts and payments are removed; past sessions keep their attendance.",
                  "此操作不可撤销。他们的资料、照片、家长信息、合同和付款记录都会删除；过去课程的考勤记录保留。")
    }

    private func deleteConfirmed() {
        for s in doomed {
            data.deleteStudent(s)
            NotificationCenter.default.post(name: .hoopwiseStudentDeleted, object: s.id)
        }
        selection.removeAll()
        editing = false
        sheet = nil
    }
}

extension AthleteSheet {
    /// Deletes ask with a confirmation dialog, not a sheet.
    var isDialog: Bool {
        switch self {
        case .delete, .deleteMany: true
        default: false
        }
    }
}

// MARK: - The list

private struct AthleteList: View {
    @EnvironmentObject private var data: DataManager
    let students: [Student]
    @Binding var selection: Set<UUID>
    @Binding var sheet: AthleteSheet?
    let query: String
    let open: (UUID) -> Void
    let addToClass: (AthleteGroup, [UUID]) -> Void

    private var sections: [(letter: String, students: [Student])] {
        var out: [(String, [Student])] = []
        for s in students {
            let letter = NameIndex.cached(name: s.name, secondary: s.chineseName).section
            if out.last?.0 == letter { out[out.count - 1].1.append(s) } else { out.append((letter, [s])) }
        }
        return out
    }

    private var classes: [Program] {
        data.scoped.programs
            .filter { $0.status != .archived && !SessionPrivacy.isPrivate($0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let grouped = sections
        ScrollViewReader { proxy in
            HStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(grouped, id: \.letter) { section in
                        Section {
                            ForEach(section.students) { s in
                                AthleteRow(student: s)
                                    .tag(s.id)
                                    .draggable(s.id.uuidString)
                            }
                        } header: {
                            Text(section.letter).id("letter.\(section.letter)")
                        }
                    }
                }
                .listStyle(.inset)
                .contextMenu(forSelectionType: UUID.self) { ids in
                    menu(Array(ids))
                } primaryAction: { ids in
                    if ids.count == 1, let id = ids.first { open(id) }
                }
                .onKeyPress(keys: [.return], phases: .down) { press in
                    guard press.modifiers.contains(.option), selection.count == 1, let id = selection.first else { return .ignored }
                    open(id)
                    return .handled
                }
                .accessibilityIdentifier("athletes.list")

                if grouped.count > 4 && query.isEmpty {
                    VStack(spacing: 1) {
                        ForEach(grouped.map(\.letter), id: \.self) { letter in
                            Button(letter) { withAnimation { proxy.scrollTo("letter.\(letter)", anchor: .top) } }
                                .buttonStyle(.plain)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .frame(width: 16)
                    .padding(.trailing, 2)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(tr("Index", "索引"))
                }
            }
        }
    }

    @ViewBuilder
    private func menu(_ ids: [UUID]) -> some View {
        if ids.count == 1, let id = ids.first {
            Button(tr("Open in New Window", "在新窗口中打开")) { open(id) }
            Divider()
            Button(tr("Evaluate…", "评估…")) { selection = [id]; sheet = .evaluate(id) }
            Button(tr("Log Contact…", "记录联系…")) { selection = [id]; sheet = .logContact(id) }
            if let s = data.students.first(where: { $0.id == id }) {
                Button(tr("Copy Name", "拷贝姓名")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(s.primaryDisplayName, forType: .string)
                }
            }
        }
        if !ids.isEmpty {
            Menu(tr("Add to Class", "加入训练班")) {
                ForEach(classes) { p in Button(p.name) { addToClass(.classGroup(p.id), ids) } }
            }
            .disabled(classes.isEmpty)
            Divider()
            Button(ids.count == 1 ? tr("Delete Athlete…", "删除学员…") : tr("Delete \(ids.count) Athletes…", "删除 \(ids.count) 名学员…"),
                   role: .destructive) {
                sheet = ids.count == 1 ? .delete(ids[0]) : .deleteMany(ids)
            }
        }
    }
}

private struct AthleteRow: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    var body: some View {
        HStack(spacing: 10) {
            AthleteAvatar(student: student, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(student.primaryDisplayName).lineLimit(1)
                    MediaIndicator(student: student)
                    MacOrganizationTag(organization: data.organizationScope.of(student))
                }
                if let second = student.secondaryNameLine {
                    Text(second).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if data.medicalNote(for: student.id) != nil {
                Image(systemName: "cross.case.fill").foregroundStyle(.red).font(.caption)
                    .help(tr("Has a medical note", "有健康提示"))
            }
            if let line = data.headlineLine(for: student.id), line.needsRenewal {
                Text(line.left.map { "\($0)" } ?? "0").font(.caption.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(.orange)
                    .help(tr("Sessions left", "剩余课时"))
            }
            if let tier = data.skillTier(for: student.id) {
                Circle().fill(Color(hex: tier.hex)).frame(width: 7, height: 7)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("athletes.row")
    }
}

// MARK: - Commands

struct AthleteCommands {
    var new: () -> Void
    var edit: (() -> Void)?
    var evaluate: (() -> Void)?
    var logContact: (() -> Void)?
    var openInWindow: (() -> Void)?
    var delete: (() -> Void)?
    var card: (() -> Void)? = nil
    var report: (() -> Void)? = nil
    var post: (() -> Void)? = nil
}

extension FocusedValues {
    @Entry var athleteCommands: AthleteCommands?
}

/// Menu bar ▸ Athlete (SPEC.md §5): enabled with an athlete in the key window.
struct AthleteMenu: Commands {
    @FocusedValue(\.athleteCommands) private var athlete

    var body: some Commands {
        CommandMenu(tr("Athlete", "学员")) {
            Button(tr("Edit", "编辑")) { athlete?.edit?() }
                .keyboardShortcut("l")
                .disabled(athlete?.edit == nil)
            Button(tr("Evaluate…", "评估…")) { athlete?.evaluate?() }
                .disabled(athlete?.evaluate == nil)
            Button(tr("Log Contact…", "记录联系…")) { athlete?.logContact?() }
                .disabled(athlete?.logContact == nil)
            Divider()
            Button(tr("Player Card…", "球员卡…")) { athlete?.card?() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(athlete?.card == nil)
            Button(tr("Progress Report…", "成长报告…")) { athlete?.report?() }
                .disabled(athlete?.report == nil)
            Button(tr("Make a Post…", "制作图片…")) { athlete?.post?() }
                .disabled(athlete?.post == nil)
            Divider()
            Button(tr("Open in New Window", "在新窗口中打开")) { athlete?.openInWindow?() }
                .keyboardShortcut(.return, modifiers: .option)
                .disabled(athlete?.openInWindow == nil)
            Divider()
            Button(tr("Delete Athlete…", "删除学员…")) { athlete?.delete?() }
                .disabled(athlete?.delete == nil)
        }
    }
}

/// An athlete in a window of its own (SPEC.md §2).
struct AthleteWindow: View {
    @EnvironmentObject private var data: DataManager
    let studentId: UUID
    @State private var editing = false
    @State private var sheet: AthleteSheet?

    var body: some View {
        AthleteCard(studentId: studentId, editing: $editing, sheet: $sheet)
            .frame(minWidth: 640, minHeight: 560)
            .navigationTitle(data.students.first { $0.id == studentId }?.primaryDisplayName ?? tr("Athlete", "学员"))
            .sheet(item: Binding(get: { sheet.flatMap { $0.isDialog ? nil : $0 } }, set: { sheet = $0 })) { s in
                switch s {
                case .evaluate(let id):
                    if let student = data.students.first(where: { $0.id == id }) { EvaluateEveryoneSheet(students: [student]) }
                case .logContact(let id): LogContactSheet(studentId: id)
                case .versions(let id): StudentVersionsSheet(studentId: id)
                case .level(let id): LevelPathSheet(studentId: id)
                case .playerCard(let id): PlayerCardSheet(studentId: id)
                case .report(let id): ProgressReportExportSheet(studentId: id)
                case .post(let id): AthletePostSheet(studentId: id)
                case .moveOrganization(let id):
                    if let st = data.students.first(where: { $0.id == id }) {
                        MacOrganizationMoveSheet(title: st.primaryDisplayName, current: data.organizationScope.of(st),
                                                 plan: { _ in data.organizationMovePlan(forStudent: st) })
                    }
                default: EmptyView()
                }
            }
            .confirmationDialog(tr("Delete this athlete?", "删除这名学员？"), isPresented: Binding(
                get: { sheet?.isDialog ?? false }, set: { if !$0 { sheet = nil } }), titleVisibility: .visible) {
                Button(tr("Delete", "删除"), role: .destructive) {
                    if let s = data.students.first(where: { $0.id == studentId }) {
                        data.deleteStudent(s)
                        NotificationCenter.default.post(name: .hoopwiseStudentDeleted, object: s.id)
                    }
                    sheet = nil
                }
                Button(tr("Cancel", "取消"), role: .cancel) { sheet = nil }
            } message: {
                Text(data.athleteDeletionMessage(for: studentId, chinese: LocalizationManager.shared.currentLanguage == .chinese))
            }
            .focusedSceneValue(\.athleteCommands, AthleteCommands(
                new: {}, edit: { editing = true }, evaluate: { sheet = .evaluate(studentId) },
                logContact: { sheet = .logContact(studentId) }, openInWindow: nil,
                delete: { sheet = .delete(studentId) },
                card: { sheet = .playerCard(studentId) }, report: { sheet = .report(studentId) },
                post: { sheet = .post(studentId) }))
    }
}
