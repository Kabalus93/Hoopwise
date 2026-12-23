import SwiftUI

// DRILLS (SPEC.md §4.11; LEDGER DRL-001…020): a filter column — the eight
// skills, age, block, type, where a drill comes from, the order — the list,
// and the drill beside it. Search covers the whole library (every typed word
// in name, Chinese name, how it runs, the steps); Return asks AI when the
// key is set (Settings ▸ AI), else the on-device ranking. Space shows the
// selected drill (Quick Look). File ▸ New Drill (⇧⌘D).

struct DrillFilters: Equatable {
    var skill: DrillAttribute?
    var age: ActivityAge?
    var block: ActivityBlock?
    var type: ActivityType?
    var source: Source = .all
    var sort: Sort = .suggested

    enum Source: String, CaseIterable, Identifiable {
        case all, library, personal, favourites, tracked, media, guideChecks
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: tr("All drills", "全部训练")
            case .library: tr("Library", "训练库")
            case .personal: tr("Personal", "个人")
            case .favourites: tr("Favourites", "收藏")
            case .tracked: tr("Tracked", "可记录成绩")
            case .media: tr("Media drills", "视频训练")
            case .guideChecks: tr("Guide checks", "指南测试")
            }
        }
    }

    enum Sort: String, CaseIterable, Identifiable {
        case suggested, name, age, duration
        var id: String { rawValue }
        var title: String {
            switch self {
            case .suggested: tr("Suggested", "推荐")
            case .name: tr("Name", "名称")
            case .age: tr("Age", "年龄")
            case .duration: tr("Length", "时长")
            }
        }
    }

    var isEmpty: Bool { self == DrillFilters() }

    func keeps(_ d: DrillItem) -> Bool {
        switch source {
        case .all: break
        case .library: guard d.isLibraryDrill else { return false }
        case .personal: guard !d.isLibraryDrill, d.guideCheck == nil, d.trackedShooting == nil else { return false }
        case .favourites: guard d.isFavorite else { return false }
        case .tracked: guard d.tracking != nil || d.trackedShooting != nil else { return false }
        case .media: guard d.isMediaDrill else { return false }
        case .guideChecks: guard d.guideCheck != nil else { return false }
        }
        if let age {
            // "Include earlier ages" (the age's guidance sheet): each age adds to the ones before.
            let ages = UserDefaults.standard.bool(forKey: "library.includeEarlier") ? age.upToHere : [age]
            guard let a = d.libraryEntry?.age, ages.contains(a) else { return false }
        }
        if let block { guard d.libraryEntry?.block == block else { return false } }
        if let type { guard d.libraryEntry?.type == type else { return false } }
        if let skill { guard d.attributes[skill] >= 2 else { return false } }
        return true
    }
}

struct DrillsPage: View {
    @EnvironmentObject private var data: DataManager
    let model: WindowModel
    @SceneStorage("drills.selected") private var selectedRaw = ""
    @State private var filters = DrillFilters()
    @State private var query = ""
    @State private var lookingAt: DrillItem?
    @State private var creating = false
    @State private var creatingMedia = false
    @State private var seriesShown = false
    @State private var claude: DrillFinderResult?
    @State private var asking = false
    @State private var askedFor = ""
    @State private var openRule: LibraryActivity?
    @State private var guidanceShown = false
    @AppStorage("library.includeEarlier") private var includeEarlier = false

    private var selected: UUID? { UUID(uuidString: selectedRaw) }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var drills: [DrillItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = data.drills
            .filter { !$0.isHiddenFromLibrary }
            .filter { searching || filters.keeps($0) }
            .filter { d in
                q.isEmpty || DrillFinder.typedMatch(q, in: [d.localizedName, d.name, d.chineseDrillName ?? "", d.localizedDescription] + d.localizedInstructions)
            }
        return list.sorted(by: order)
    }

    private func order(_ a: DrillItem, _ b: DrillItem) -> Bool {
        switch filters.sort {
        case .suggested:
            if let skill = filters.skill, a.attributes[skill] != b.attributes[skill] { return a.attributes[skill] > b.attributes[skill] }
            let ia = a.libraryEntry.flatMap { LibraryOrder.index[$0.key] } ?? Int.max
            let ib = b.libraryEntry.flatMap { LibraryOrder.index[$0.key] } ?? Int.max
            if ia != ib { return ia < ib }
        case .age:
            let aa = a.libraryEntry.map { ActivityAge.allCases.firstIndex(of: $0.age) ?? 99 } ?? 99
            let ab = b.libraryEntry.map { ActivityAge.allCases.firstIndex(of: $0.age) ?? 99 } ?? 99
            if aa != ab { return aa < ab }
        case .duration:
            if a.durationMinutes != b.durationMinutes { return a.durationMinutes < b.durationMinutes }
        case .name: break
        }
        return a.localizedName.localizedStandardCompare(b.localizedName) == .orderedAscending
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                if geo.size.width >= 980 {
                    DrillFilterColumn(filters: $filters)
                        .frame(width: 230)
                    Divider()
                }
                list
                    .frame(width: geo.size.width >= 980 ? 360 : 320)
                Divider()
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .toolbar {
                if geo.size.width < 980 {
                    ToolbarItem {
                        Menu {
                            DrillFilterMenu(filters: $filters)
                        } label: {
                            Label(tr("Filters", "筛选"), systemImage: filters.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        }
                    }
                }
                if let age = filters.age {
                    ToolbarItem {
                        Button { guidanceShown = true } label: { Label(tr("\(age.title) Guidance", "\(age.title) 指引"), systemImage: "info.circle") }
                            .help(tr("What this age works on, and earlier ages in the list", "这个年龄段的训练重点，以及是否包含更低年龄段"))
                            .accessibilityIdentifier("library.info")
                    }
                }
                ToolbarItem {
                    Button { seriesShown = true } label: { Label(tr("Series", "系列"), systemImage: "stairs") }
                        .help(tr("Ladders of drills, easiest first", "由易到难的训练系列"))
                        .accessibilityIdentifier("drills.series")
                }
                ToolbarItem {
                    Menu {
                        Button(tr("New Drill…", "新建训练…")) { creating = true }
                        Button(tr("New Media Drill…", "新建视频训练…")) { creatingMedia = true }
                    } label: {
                        Label(tr("New Drill", "新建训练"), systemImage: "plus")
                    } primaryAction: {
                        creating = true
                    }
                    .help(tr("New Drill (⇧⌘D)", "新建训练 (⇧⌘D)"))
                    .accessibilityIdentifier("drills.new")
                }
            }
        }
        .takingOpen(model) { route in
            guard case .drill(let id) = route else { return false }
            selectedRaw = id.uuidString
            return true
        }
        .navigationTitle(tr("Drills", "训练"))
        .navigationSubtitle(tr("\(drills.count) drills", "\(drills.count) 个训练"))
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search all drills — Return asks AI", "搜索全部训练 — 回车请 AI 找")))
        .onSubmit(of: .search) { ask() }
        .onChange(of: query) { _, new in if new != askedFor { claude = nil } }
        .sheet(item: $lookingAt) { DrillQuickLook(drill: $0) }
        .sheet(item: $openRule) { LibraryRuleSheetMac(rule: $0) }
        .sheet(isPresented: $guidanceShown) {
            if let age = filters.age { LibraryGuidanceSheetMac(age: age, includeEarlier: $includeEarlier) }
        }
        .sheet(isPresented: $creating) {
            DrillForm(editing: nil) { id in selectedRaw = id.uuidString }.environmentObject(data)
        }
        .sheet(isPresented: $creatingMedia) {
            NewMediaDrillSheet { id in selectedRaw = id.uuidString }.environmentObject(data)
        }
        .sheet(isPresented: $seriesShown) {
            NavigationStack { DrillSeriesList { id in selectedRaw = id.uuidString } }.environmentObject(data)
        }
        .focusedSceneValue(\.drillLibraryCommands, DrillLibraryCommands(new: { creating = true }))
        .onAppear {
            if model.pendingNewDrill { model.pendingNewDrill = false; creating = true }
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if let which = env["HOOPWISE_MAC_DRILL"], selectedRaw.isEmpty {
                let pick = which == "first" ? drills.first
                    : data.drills.first { $0.libraryEntry?.key == which || $0.name.localizedCaseInsensitiveContains(which) }
                if let pick { selectedRaw = pick.id.uuidString }
            }
            if env["HOOPWISE_MAC_NEW_DRILL"] == "1" { creating = true }
            if env["HOOPWISE_MAC_DRILL_SERIES"] == "1" { seriesShown = true }
            #endif
        }
        .onChange(of: model.pendingNewDrill) { _, now in if now { model.pendingNewDrill = false; creating = true } }
    }

    // MARK: - The list

    private var list: some View {
        let drills = drills
        return List(selection: Binding(get: { selected }, set: { selectedRaw = $0?.uuidString ?? "" })) {
            if let claude, searching {
                Section(asking ? tr("AI is looking…", "AI 正在找…") : tr("AI suggests", "AI 推荐")) {
                    if !claude.note.isEmpty { Text(claude.note).font(.caption).foregroundStyle(.secondary) }
                    ForEach(claude.matches, id: \.drillId) { pick in
                        if let d = data.drills.first(where: { $0.id == pick.drillId }) {
                            DrillRow(drill: d, why: pick.why).tag(d.id)
                                .draggable(PlanDrop.payload(.drill(d.id)))
                        }
                    }
                }
            }
            Section(searching ? tr("Matches", "匹配") : filters.source.title) {
                ForEach(drills) { d in
                    DrillRow(drill: d, skill: filters.skill).tag(d.id)
                        .draggable(PlanDrop.payload(.drill(d.id)))
                        .contextMenu { rowMenu(d) }
                }
            }
            let rules = rules
            if !rules.isEmpty {
                Section(tr("Rule options · \(rules.count)", "规则选项 · \(rules.count)")) {
                    ForEach(rules) { rule in
                        Button { openRule = rule } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.displayName).lineLimit(1)
                                Text(rule.localizedHowItRuns).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                if filters.age == nil || includeEarlier {
                                    Text(rule.age.rawValue).font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("library.rule")
                    }
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if drills.isEmpty && claude == nil {
                ContentUnavailableView {
                    Label(searching ? tr("No Matches", "没有匹配") : tr("No Drills Here", "这里没有训练"), systemImage: "figure.basketball")
                } description: {
                    Text(searching ? tr("Press Return to ask AI to find it from your description.", "按回车，让 AI 按描述找。") : "")
                } actions: {
                    if !filters.isEmpty { Button(tr("Clear Filters", "清除筛选")) { filters = DrillFilters() } }
                }
            }
        }
        .onKeyPress(.space) {
            guard let id = selected, let d = data.drills.first(where: { $0.id == id }) else { return .ignored }
            lookingAt = d
            return .handled
        }
        .accessibilityIdentifier("drills.list")
    }

    /// Rule options (not drills, never planned): under Game, or when chosen
    /// as the type; searched with everything else.
    private var rules: [LibraryActivity] {
        let all = ActivityLibrary.shared.items.filter(\.isRule)
        if searching {
            return all.filter { DrillFinder.typedMatch(query, in: [$0.name, $0.howItRuns, $0.nameZh ?? "", $0.howItRunsZh ?? ""]) }
        }
        guard filters.skill == nil, filters.source == .all || filters.source == .library,
              filters.type == .rules || (filters.type == nil && filters.block == .game) else { return [] }
        let ages = filters.age.map { includeEarlier ? $0.upToHere : [$0] } ?? ActivityAge.allCases
        return all.filter { ages.contains($0.age) }
    }

    @ViewBuilder
    private func rowMenu(_ d: DrillItem) -> some View {
        Button(tr("Quick Look", "快速查看")) { lookingAt = d }
        Button(d.isFavorite ? tr("Remove from Favourites", "取消收藏") : tr("Add to Favourites", "收藏")) { data.toggleDrillFavorite(d) }
        Menu(tr("In My Plans", "在我的计划中")) {
            ForEach(DrillPreference.allCases) { p in
                Button(p.title(chinese: zh)) { data.setDrillPreference(d.id, p, reason: nil) }
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let id = selected, data.drills.contains(where: { $0.id == id }) {
            DrillPage(drillId: id, onDeleted: { selectedRaw = "" }, onOpen: { selectedRaw = $0.uuidString }).id(id)
        } else {
            ContentUnavailableView(tr("Choose a Drill", "选择一个训练"), systemImage: "figure.basketball",
                                   description: Text(tr("Space shows the selected drill.", "空格可快速查看选中的训练。")))
        }
    }

    // MARK: - AI

    private func ask() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        askedFor = query
        let entries = DrillFinder.entries(for: data.drills.filter { !$0.isHiddenFromLibrary })
        let provider = DrillProvider.current
        guard let key = provider.key else {
            claude = DrillFinder.rankOnDevice(q, entries: entries)
            return
        }
        asking = true
        claude = DrillFinderResult(matches: [], note: "", source: .claude)
        Task {
            let body = DrillFinder.requestBody(description:q,entries:entries,chinese:zh)
            let result = try? DrillFinder.parse(await provider.structured(body,key:key),entries:entries)
            guard askedFor == query else { return }
            claude = result ?? DrillFinder.rankOnDevice(q, entries: entries)
            asking = false
        }
    }
}

/// One drill in the list: its name, where it sits, what it works on, the
/// coach's mark.
struct DrillRow: View {
    let drill: DrillItem
    var skill: DrillAttribute? = nil
    var why: String? = nil
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(drill.localizedName).lineLimit(1)
                    if drill.isFavorite { Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.red) }
                    if drill.preference != .normal {
                        Image(systemName: drill.preference.icon).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Text(meta).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if let why, !why.isEmpty { Text(why).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer(minLength: 4)
            if let skill {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(i < drill.attributes[skill] ? Color.accentColor : Color.secondary.opacity(0.25)).frame(width: 5, height: 5)
                    }
                }
                .padding(.top, 5)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("drills.row")
    }

    private var meta: String {
        if let e = drill.libraryEntry { return "\(e.age.rawValue) · \(e.block.title) · \(e.type.title)" }
        if drill.isMediaDrill { return tr("Media drill", "视频训练") }
        if drill.trackedShooting != nil { return tr("Tracked shooting", "投篮记录") }
        if drill.guideCheck != nil { return tr("Guide check", "指南测试") }
        return tr("Personal", "个人") + " · " + drill.category.displayName
    }
}

/// The filters as a column (SPEC.md §4.11: Finder's sidebar for drills).
struct DrillFilterColumn: View {
    @Binding var filters: DrillFilters
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        List {
            Section(tr("Skill", "技能")) {
                row(tr("All skills", "全部技能"), on: filters.skill == nil) { filters.skill = nil }
                ForEach(DrillAttribute.allCases) { a in
                    row(a.title(chinese: zh), on: filters.skill == a) { filters.skill = a }
                }
            }
            Section(tr("Show", "显示")) {
                ForEach(DrillFilters.Source.allCases) { s in
                    row(s.title, on: filters.source == s) { filters.source = s }
                }
            }
            Section(tr("Narrow", "细分")) {
                DrillFilterMenu(filters: $filters, pickersOnly: true)
            }
            if !filters.isEmpty {
                Button(tr("Clear All Filters", "清除全部筛选")) { filters = DrillFilters() }
                    .accessibilityIdentifier("drills.clearFilters")
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("drills.filters")
    }

    private func row(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Age, block, type and order as pickers (the column's lower half, or the
/// toolbar's menu in a narrow window).
struct DrillFilterMenu: View {
    @Binding var filters: DrillFilters
    var pickersOnly = false
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        if !pickersOnly {
            Picker(tr("Skill", "技能"), selection: $filters.skill) {
                Text(tr("All skills", "全部技能")).tag(DrillAttribute?.none)
                ForEach(DrillAttribute.allCases) { Text($0.title(chinese: zh)).tag(Optional($0)) }
            }
            Picker(tr("Show", "显示"), selection: $filters.source) {
                ForEach(DrillFilters.Source.allCases) { Text($0.title).tag($0) }
            }
        }
        Picker(tr("Age", "年龄"), selection: $filters.age) {
            Text(tr("Any age", "任意年龄")).tag(ActivityAge?.none)
            ForEach(ActivityAge.allCases) { Text($0.rawValue).tag(Optional($0)) }
        }
        Picker(tr("Block", "环节"), selection: $filters.block) {
            Text(tr("Any block", "任意环节")).tag(ActivityBlock?.none)
            ForEach(ActivityBlock.allCases) { Text($0.title).tag(Optional($0)) }
        }
        Picker(tr("Type", "类型"), selection: $filters.type) {
            Text(tr("Any type", "任意类型")).tag(ActivityType?.none)
            ForEach(ActivityType.allCases) { Text($0.title).tag(Optional($0)) }
        }
        Picker(tr("Order", "排序"), selection: $filters.sort) {
            ForEach(DrillFilters.Sort.allCases) { Text($0.title).tag($0) }
        }
    }
}

struct DrillLibraryCommands {
    var new: () -> Void
}

extension FocusedValues {
    @Entry var drillLibraryCommands: DrillLibraryCommands?
}

/// The library's own order (its file's order: age, block, type).
enum LibraryOrder {
    static let index: [String: Int] = Dictionary(
        ActivityLibrary.shared.items.enumerated().map { ($1.key, $0) }, uniquingKeysWith: { a, _ in a })
}

/// A rule option: what it does and where it comes from. Read-only (the
/// library is bundled).
struct LibraryRuleSheetMac: View {
    @Environment(\.dismiss) private var dismiss
    let rule: LibraryActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(rule.displayName).font(.mac(.title2))
            HStack(spacing: 6) {
                ForEach([rule.age.title, rule.block.title, rule.type.title], id: \.self) { t in
                    Text(t).font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                }
            }
            ScrollView { Text(rule.localizedHowItRuns).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("SOURCE", "来源")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if let s = rule.sourceUrl, let url = URL(string: s) { Link(rule.sourceLine, destination: url) } else { Text(rule.sourceLine) }
                if rule.isUnverifiable {
                    Label(tr("Source could not be traced — flagged for review", "来源无法核实，待教练审阅"), systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20)
        .frame(width: 520, height: 440)
        .accessibilityIdentifier("library.rule.sheet")
    }
}

/// The age's guidance, and the switch that adds younger ages to the list.
struct LibraryGuidanceSheetMac: View {
    @Environment(\.dismiss) private var dismiss
    let age: ActivityAge
    @Binding var includeEarlier: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("\(age.title) Guidance", "\(age.title) 指引")).font(.mac(.title2))
            if age != .u6 {
                Toggle(isOn: $includeEarlier) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Include earlier ages", "包含更低年龄段"))
                        Text(tr("Each age adds to the ones before it", "每个年龄段在前一个的基础上增加")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("library.includeEarlier")
                Divider()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array((ActivityLibrary.shared.tab(age)?.localizedGuidance ?? []).enumerated()), id: \.offset) { _, line in
                        Text(LocalizedStringKey(line)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20)
        .frame(width: 560, height: 520)
        .accessibilityIdentifier("library.guidance")
    }
}
