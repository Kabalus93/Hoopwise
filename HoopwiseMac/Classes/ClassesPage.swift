import SwiftUI

// CLASSES (SPEC.md §4.6; LEDGER CLS-*): the list grouped by weekday (Private
// lessons, No fixed day after; archived classes behind a switch) | the class:
// header and figures, Schedule (next session, how far it is scheduled, Add
// weeks), Phases (each opens its page), Phase balance, the Roster table,
// Insights, Group fit, Objectives. The inspector (⌥⌘I) is the Edit Class form.

struct ClassesPage: View {
    @EnvironmentObject private var data: DataManager
    let model: WindowModel
    @SceneStorage("classes.selected") private var selectedRaw = ""
    @SceneStorage("classes.inspector") private var inspectorShown = false
    @State private var showArchived = false
    @State private var query = ""
    @State private var creating = false

    private var selected: UUID? { UUID(uuidString: selectedRaw) }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var classes: [Program] {
        data.scoped.programs
            .filter { showArchived || $0.status != .archived }
            .filter { query.isEmpty || SearchText.matches($0.name, query) || SearchText.matches($0.locationName ?? "", query) }
    }

    /// Weekdays in week order, then Private lessons, then No fixed day.
    private var groups: [(ProgramListGroup, [Program])] {
        let grouped = Dictionary(grouping: classes, by: ProgramListGroup.of)
        let days: [ProgramListGroup] = Weekday.allCases.map { .day($0) }
        return (days + [.privateLessons, .noFixedDay]).compactMap { g in
            guard let list = grouped[g], !list.isEmpty else { return nil }
            return (g, list.sorted { time($0) < time($1) })
        }
    }

    private func time(_ p: Program) -> Int {
        guard let t = p.defaultSessionTime else { return 24 * 60 }
        let c = Calendar.current.dateComponents([.hour, .minute], from: t)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    var body: some View {
        HStack(spacing: 0) {
            List(selection: Binding(get: { selected }, set: { selectedRaw = $0?.uuidString ?? "" })) {
                ForEach(groups, id: \.0) { group in
                    Section(group.0.title(chinese: zh)) {
                        ForEach(group.1) { p in classRow(p).tag(p.id) }
                    }
                }
            }
            .listStyle(.inset)
            .safeAreaInset(edge: .bottom) {
                Toggle(tr("Show archived", "显示已归档"), isOn: $showArchived)
                    .toggleStyle(.checkbox).controlSize(.small)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.bar)
            }
            .frame(width: 280)
            .accessibilityIdentifier("classes.list")
            Divider()
            Group {
                if let id = selected, data.programs.contains(where: { $0.id == id }) {
                    ClassDetail(programId: id, model: model).id(id)
                } else if data.scoped.programs.isEmpty {
                    // LEDGER SES-013: nothing made yet.
                    ContentUnavailableView {
                        Label(tr("No Classes Yet", "还没有训练班"), systemImage: "rectangle.stack.person.crop")
                    } description: {
                        Text(tr("A class is the group that meets each week — its sessions, phases and athletes live here.",
                                "训练班是每周上课的那一组——它的课程、阶段和学员都在这里。"))
                    } actions: {
                        Button(tr("New Class…", "新建训练班…")) { creating = true }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("classes.empty.new")
                    }
                    .accessibilityIdentifier("classes.empty")
                } else {
                    ContentUnavailableView(tr("Choose a Class", "选择一个训练班"), systemImage: "rectangle.stack.person.crop",
                                           description: Text(tr("\(classes.count) classes", "共 \(classes.count) 个训练班")))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search classes", "搜索训练班")))
        .inspector(isPresented: $inspectorShown) {
            Group {
                if let id = selected, let p = data.programs.first(where: { $0.id == id }) {
                    ClassInspector(program: p).id(p.id)
                } else {
                    Text(tr("Choose a class to edit it here.", "选择一个训练班，在这里编辑。")).foregroundStyle(.secondary).padding()
                }
            }
            .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
        }
        .sheet(isPresented: $creating) {
            NewClassSheet { program in selectedRaw = program.id.uuidString }
        }
        .onChange(of: model.pendingNewClass) { _, wanted in if wanted { model.pendingNewClass = false; creating = true } }
        .takingOpen(model) { route in
            guard case .program(let id) = route else { return false }
            selectedRaw = id.uuidString
            return true
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label(tr("New Class", "新建训练班"), systemImage: "plus") }
                    .help(tr("New Class", "新建训练班") + "  ⌃⌘C")
                    .accessibilityIdentifier("classes.new")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { inspectorShown.toggle() } label: { Label(tr("Edit Class", "编辑训练班"), systemImage: "sidebar.trailing") }
                    .keyboardShortcut("l")
                    .help(tr("Edit Class", "编辑训练班") + "  ⌘L")
                    .accessibilityIdentifier("classes.inspector")
            }
        }
        .onAppear {
            if model.pendingNewClass { model.pendingNewClass = false; creating = true }
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_NEW_CLASS"] == "1" { creating = true }
            // HOOPWISE_MAC_CLASS=first selects a class; HOOPWISE_MAC_CLASS_EDIT=1 opens the form.
            let env = ProcessInfo.processInfo.environment
            if selected == nil, env["HOOPWISE_MAC_CLASS"] != nil,
               let first = groups.first?.1.first(where: { !SessionPrivacy.isPrivate($0) }) ?? groups.first?.1.first {
                selectedRaw = first.id.uuidString
                inspectorShown = env["HOOPWISE_MAC_CLASS_EDIT"] == "1"
            }
            #endif
        }
    }

    private func classRow(_ p: Program) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: p.colorHex)).frame(width: 5, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(p.name).lineLimit(1)
                    MacOrganizationTag(organization: data.organizationScope.of(p))
                }
                Text(ClassText.scheduleLine(p)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text("\(p.enrolledStudentIds.count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                .help(tr("Athletes", "学员"))
        }
        .opacity(p.status == .archived ? 0.5 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("classes.row")
    }
}

/// Words a class page repeats.
enum ClassText {
    static func type(_ t: ProgramType) -> String {
        switch t {
        case .group: tr("Group Training", "团体训练")
        case .privateSessions: tr("Private Sessions", "私教课")
        case .coachWorkshop: tr("Coach Workshop", "教练培训")
        case .team: tr("Team Class", "球队训练班")
        case .clinic: tr("Clinic/Camp", "训练营")
        case .school: tr("School Class", "学校训练班")
        }
    }

    static func scheduleLine(_ p: Program) -> String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        var parts: [String] = []
        if !p.recurringDays.isEmpty {
            parts.append(p.recurringDays.sorted { $0.rawValue < $1.rawValue }.map { zh ? dayZh($0) : String($0.displayName.prefix(3)) }.joined(separator: zh ? "、" : ", "))
        }
        if let t = p.defaultSessionTime { parts.append(t.shown(date: .omitted, time: .shortened)) }
        if p.defaultSessionDurationMinutes > 0 { parts.append(tr("\(p.defaultSessionDurationMinutes) min", "\(p.defaultSessionDurationMinutes) 分钟")) }
        if let venue = p.locationName, !venue.isEmpty { parts.append(venue) }
        return parts.isEmpty ? (SessionPrivacy.isPrivate(p) ? tr("Booked one at a time", "逐次预约") : tr("No fixed day", "没有固定上课日")) : parts.joined(separator: " · ")
    }

    static func dayZh(_ d: Weekday) -> String { ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.rawValue - 1] }
}
