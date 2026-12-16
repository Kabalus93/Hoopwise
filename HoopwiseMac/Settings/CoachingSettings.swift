import SwiftUI
import UniformTypeIdentifiers

// Settings ▸ Coaching (LEDGER SET-020…023): organizations, the rating preset,
// how the live game reads a click, and the coach's phase templates. Every row
// writes through the same writers as the iPhone and iPad settings.

struct CoachingSettings: View {
    var body: some View {
        Form {
            OrganizationsSection()
            RatingPresetSection()
            CardBackSection()
            GameScoringSection()
            PhaseTemplatesSection()
        }
        .formStyle(.grouped)
        .frame(height: 640)
    }
}

// MARK: - Organizations (SET-020)

private struct OrganizationsSection: View {
    @EnvironmentObject private var data: DataManager
    @State private var editing: EditTarget?
    @State private var deleting: OrganizationEntry?
    @State private var refusal: String?

    enum EditTarget: Identifiable {
        case existing(UUID), new
        var id: String { switch self { case .existing(let id): id.uuidString; case .new: "new" } }
        var organizationId: UUID? { if case .existing(let id) = self { id } else { nil } }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let orgs = OrganizationStore.organizations
        Section {
            if orgs.count > 1 {
                Picker(tr("Show on this Mac", "这台 Mac 显示"), selection: Binding(
                    get: { data.organizationSelection },
                    set: { data.setOrganizationSelection($0) })) {
                    Text(tr("Both organizations", "全部机构")).tag(OrganizationSelection.all)
                    ForEach(orgs) { org in
                        Text(org.identity.displayName(chinese: zh)).tag(OrganizationSelection.only(org.id))
                    }
                }
            }
            ForEach(orgs) { org in
                row(org)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { editing = .existing(org.id) }
                    .contextMenu {
                        Button(tr("Edit…", "编辑…")) { editing = .existing(org.id) }
                        if !org.isHome {
                            Divider()
                            Button(tr("Delete…", "删除…"), role: .destructive) { askDelete(org) }
                        }
                    }
            }
            HStack {
                Spacer()
                Button(tr("Add Organization…", "添加机构…")) { editing = .new }
            }
        } header: {
            Text(tr("Organizations", "机构"))
        } footer: {
            Text(tr("Each organization has its own athletes, classes, sessions, coaches, venues and money. The drills library and plays are shared. Alerts and your calendar always include every organization.",
                    "每个机构有各自的学员、训练班、课程、教练、场馆和收入。训练库和战术共享。提醒和日历始终包含全部机构。"))
        }
        .sheet(item: $editing) { target in
            OrganizationIdentityEditor(organizationId: target.organizationId)
                .environmentObject(data)
        }
        .confirmationDialog(tr("Delete this organization?", "删除这个机构？"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { org in
            Button(tr("Delete", "删除"), role: .destructive) {
                if !data.deleteOrganization(org.id) {
                    refusal = tr("Something still belongs to it.", "仍有内容属于它。")
                }
            }
        } message: { _ in
            Text(tr("Only its name and logo go. Nothing belongs to it.", "只删除名称和标志，没有内容属于它。"))
        }
        .alert(tr("Not Deleted", "未删除"), isPresented: Binding(get: { refusal != nil }, set: { if !$0 { refusal = nil } })) {
            Button(tr("OK", "好"), role: .cancel) {}
        } message: { Text(refusal ?? "") }
    }

    private func row(_ org: OrganizationEntry) -> some View {
        HStack(spacing: 10) {
            LogoTile(logo: OrganizationStore.logo(for: org.id), size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(org.identity.isEmpty ? tr("Your organization", "你的机构") : org.identity.displayName(chinese: zh))
                        .fontWeight(.medium)
                    if org.isHome && OrganizationStore.hasSeveral {
                        Text(tr("First", "第一个")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(summary(org.id)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(tr("Edit…", "编辑…")) { editing = .existing(org.id) }
                .help(tr("Name, logo, colour and contact details", "名称、标志、颜色和联系方式"))
        }
        .accessibilityElement(children: .combine)
    }

    private func summary(_ id: UUID) -> String {
        let scope = data.organizationScope
        let athletes = data.students.filter { scope.of($0) == id }.count
        let classes = data.programs.filter { scope.of($0) == id && $0.status != .archived }.count
        return tr("\(athletes) \(athletes == 1 ? "athlete" : "athletes") · \(classes) \(classes == 1 ? "class" : "classes")",
                  "\(athletes) 名学员 · \(classes) 个训练班")
    }

    private func askDelete(_ org: OrganizationEntry) {
        let n = data.organizationMemberCount(org.id)
        if n > 0 {
            refusal = tr("\(n) athletes, classes, teams, venues or coaches still belong to it. Move them first.",
                         "仍有 \(n) 个学员、训练班、球队、场馆或教练属于它，请先移走。")
        } else {
            deleting = org
        }
    }
}

/// An organization's logo in a rounded tile; a building symbol without one.
struct LogoTile: View {
    let logo: PlatformImage?
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(.quaternary)
            if let logo {
                Image(nsImage: logo).resizable().scaledToFit().padding(size * 0.12)
            } else {
                Image(systemName: "building.2").font(.system(size: size * 0.42)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Name, logo, brand colour and contact details of one organization (a new
/// one when `organizationId` is nil). Writes through saveOrganization /
/// addOrganization on Save; Cancel and Esc leave everything as it was.
struct OrganizationIdentityEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let organizationId: UUID?
    @State private var draft: OrganizationIdentity
    @State private var logoData: Data?
    @State private var color: Color
    @State private var hasColor: Bool
    @State private var importing = false
    @State private var logoProblem: String?
    @State private var dropTargeted = false

    init(organizationId: UUID?) {
        self.organizationId = organizationId
        let entry = organizationId.map { OrganizationStore.entry(for: $0) }
        let identity = entry?.identity ?? OrganizationIdentity()
        _draft = State(initialValue: identity)
        _logoData = State(initialValue: entry?.logoData)
        _color = State(initialValue: identity.brandColor ?? .accentColor)
        _hasColor = State(initialValue: identity.brandColor != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(alignment: .top, spacing: 16) {
                        LogoTile(logo: logoData.flatMap { NSImage(data: $0) }, size: 84)
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentColor, lineWidth: dropTargeted ? 2 : 0))
                            .dropDestination(for: Data.self) { items, _ in
                                accept(items.first); return logoProblem == nil
                            } isTargeted: { dropTargeted = $0 }
                        VStack(alignment: .leading, spacing: 6) {
                            Button(logoData == nil ? tr("Choose Logo…", "选择标志…") : tr("Replace Logo…", "更换标志…")) { importing = true }
                            if logoData != nil {
                                Button(tr("Remove Logo", "移除标志"), role: .destructive) { logoData = nil }
                            }
                            Text(tr("Or drop an image on the tile. A PNG with a transparent background looks best on cards and posters.",
                                    "也可以把图片拖到方框上。背景透明的 PNG 在球员卡和海报上效果最好。"))
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let logoProblem {
                                Text(logoProblem).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                } header: { Text(tr("Logo", "标志")) }

                Section(tr("Name", "名称")) {
                    TextField(tr("Name", "名称"), text: $draft.name)
                    TextField(tr("Chinese name", "中文名称"), text: $draft.chineseName)
                    TextField(tr("Short name", "简称"), text: $draft.shortName, prompt: Text(tr("e.g. KX", "如 KX")))
                    TextField(tr("Tagline", "口号"), text: $draft.tagline)
                }

                Section {
                    Toggle(tr("Brand colour", "品牌色"), isOn: $hasColor)
                    if hasColor {
                        ColorPicker(tr("Colour", "颜色"), selection: $color, supportsOpacity: false)
                    }
                }

                Section(tr("Contact", "联系方式")) {
                    TextField(tr("Address", "地址"), text: $draft.address)
                    TextField(tr("City", "城市"), text: $draft.city)
                    TextField(tr("Phone", "电话"), text: $draft.phone)
                    TextField(tr("Email", "邮箱"), text: $draft.email)
                    TextField(tr("Website", "网站"), text: $draft.website)
                    TextField(tr("WeChat", "微信"), text: $draft.wechat)
                }

                Section(tr("Notes", "备注")) {
                    TextField(tr("Notes", "备注"), text: $draft.notes, prompt: Text(tr("Anything else worth keeping", "其他值得记录的信息")), axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) { save() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 520, height: 640)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg, .heic, .image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            accept(try? Data(contentsOf: url))
        }
    }

    private func accept(_ data: Data?) {
        guard let data, let prepared = OrganizationIdentity.preparedLogo(from: data) else {
            logoProblem = tr("That image could not be used as a logo.", "这张图片无法用作标志。")
            return
        }
        logoProblem = nil
        logoData = prepared
    }

    private func save() {
        var identity = draft
        identity.colorHex = hasColor ? Self.hex(color) : ""
        for path in [\OrganizationIdentity.name, \.chineseName, \.shortName, \.tagline, \.address,
                     \.city, \.phone, \.email, \.website, \.wechat, \.notes] {
            identity[keyPath: path] = identity[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let organizationId {
            data.saveOrganization(identity, logo: logoData, id: organizationId)
        } else {
            _ = data.addOrganization(identity, logo: logoData)
        }
        dismiss()
    }

    /// "#RRGGBB" for the stored brand colour.
    static func hex(_ color: Color) -> String {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func c(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(ns.redComponent), c(ns.greenComponent), c(ns.blueComponent))
    }
}

// MARK: - Player card back (15 Dec 2026)

private struct CardBackSection: View {
    @EnvironmentObject private var data: DataManager
    @State private var chosen = CardBackStyle.current
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Section {
            Picker(tr("Back", "背面"), selection: Binding(get: { chosen }, set: { chosen = $0; data.setCardBackStyle($0) })) {
                ForEach(CardBackStyle.allCases) { style in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(style.title(chinese: zh))
                        Text(style.summary(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .tag(style)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .accessibilityIdentifier("settings.cardBack")
        } header: {
            Text(tr("Player Card Back", "球员卡背面"))
        } footer: {
            Text(tr("One back for the whole organization. You can still change it when printing a class or sharing one card.",
                    "整个机构用同一种背面。打印全班或分享单张时仍可改。"))
        }
    }
}

// MARK: - Rating preset (SET-021)

private struct RatingPresetSection: View {
    @EnvironmentObject private var data: DataManager
    @State private var candidate = SkillBlend.Preset.current
    @State private var applied = SkillBlend.Preset.current
    @State private var changes: [SkillLevel.LevelChange] = []
    @State private var working = false
    @State private var explainShown = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Section {
            Picker(tr("Preset", "评定方式"), selection: $candidate) {
                ForEach(SkillBlend.Preset.allCases) { preset in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(preset.title(chinese: zh))
                            if preset == applied {
                                Text(tr("In use", "使用中")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Text(preset.summary(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .tag(preset)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if candidate != applied {
                VStack(alignment: .leading, spacing: 6) {
                    if working {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(tr("Working out who changes level…", "正在计算谁的水平会变化…")).foregroundStyle(.secondary)
                        }
                    } else if changes.isEmpty {
                        Text(tr("No athlete changes level.", "没有学员的水平会变化。")).foregroundStyle(.secondary)
                    } else {
                        Text(tr("\(changes.count) athletes change level under \(candidate.title(chinese: false))",
                                "切换到「\(candidate.title(chinese: true))」后有 \(changes.count) 名学员水平变化"))
                            .fontWeight(.medium)
                        ForEach(changes.prefix(12)) { change in changeRow(change) }
                        if changes.count > 12 {
                            Text(tr("and \(changes.count - 12) more", "还有 \(changes.count - 12) 名"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                HStack {
                    Button(tr("Keep \(applied.title(chinese: false))", "保留「\(applied.title(chinese: true))」")) { candidate = applied }
                    Spacer()
                    Button(tr("Use \(candidate.title(chinese: false))", "使用「\(candidate.title(chinese: true))」")) {
                        data.setRatingPreset(candidate)
                        applied = candidate
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(working)
                }
            }

            DisclosureGroup(tr("What the data is, and when it counts", "「数据」指什么，何时计入"), isExpanded: $explainShown) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(SkillBlend.sources(candidate, chinese: zh)) { source in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.title).fontWeight(.medium)
                            Text(source.detail).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(SkillBlend.notUsed(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Divider()
                    ForEach(DrillAttribute.allCases) { axis in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(axis.title(chinese: zh)).fontWeight(.medium)
                            Text(SkillBlend.feeds(axis, chinese: zh)).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Divider()
                    ForEach(Array(SkillBlend.floors(chinese: zh).enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 6)
                .textSelection(.enabled)
            }
        } header: {
            Text(tr("Rating preset", "评定方式"))
        } footer: {
            Text(tr("One preset for the whole organization; it follows to your other devices. Your ratings are never rewritten: levels, skill graphs, team balance and insights are read again under the preset, history included.",
                    "整个机构用同一种评定方式，会同步到你的其他设备。你的评分不会被改动：水平、技能图、分队和洞察都按所选方式重新计算，历史也一样。"))
        }
        .task(id: candidate) { await preview() }
    }

    private func changeRow(_ change: SkillLevel.LevelChange) -> some View {
        let student = data.students.first { $0.id == change.studentId }
        return HStack(spacing: 8) {
            Text(student?.primaryDisplayName ?? "—").frame(maxWidth: .infinity, alignment: .leading)
            level(change.from)
            Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.secondary)
            level(change.to)
            if let a = change.valueFrom, let b = change.valueTo {
                Text("\(String(format: "%.1f", a)) → \(String(format: "%.1f", b))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 72, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func level(_ tier: SkillTier?) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Color(hex: tier?.hex ?? PhotoPalette.unranked)).frame(width: 7, height: 7)
            Text(tier?.title(chinese: zh) ?? tr("None", "无")).font(.caption)
        }
    }

    private func preview() async {
        guard candidate != applied else { changes = []; return }
        working = true
        let evaluations = Dictionary(data.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        changes = SkillLevel.levelChanges(programs: data.programs, evaluations: evaluations,
                                          sessions: data.sessionEvents, from: applied, to: candidate)
        working = false
    }
}

// MARK: - Game scoring (SET-022)

private struct GameScoringSection: View {
    @AppStorage(GameScoringSettings.schemeKey) private var schemeRaw = GameScoringScheme.tapMiss.rawValue
    @AppStorage(GameScoringSettings.holdKey) private var hold = GameScoringSettings.defaultHold
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Section {
            Picker(tr("A click on a player", "点击球员"), selection: $schemeRaw) {
                Text(tr("Is a miss (hold for a basket)", "为不中（按住为进球）")).tag(GameScoringScheme.tapMiss.rawValue)
                Text(tr("Is a basket", "为进球")).tag(GameScoringScheme.classic.rawValue)
            }
            LabeledContent(tr("Hold for a basket", "按住进球")) {
                HStack {
                    Slider(value: $hold, in: GameScoringSettings.holdRange, step: 0.05)
                        .frame(width: 180)
                    Text(String(format: zh ? "%.2f 秒" : "%.2f s", GameScoringSettings.clampHold(hold)))
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
            }
            .disabled(schemeRaw == GameScoringScheme.classic.rawValue)
        } header: {
            Text(tr("Live game", "比赛记录"))
        } footer: {
            Text((GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss).detail(chinese: zh)
                 .replacingOccurrences(of: "Tap", with: "Click").replacingOccurrences(of: "tap", with: "click")
                 .replacingOccurrences(of: "点击", with: "单击"))
        }
    }
}

// MARK: - Phase templates (SET-023)

private struct PhaseTemplatesSection: View {
    @StateObject private var store = PhaseTemplateStore.shared
    @State private var editing: UserPhaseTemplate?
    @State private var age: AgeGroup = .allCases.first!

    var body: some View {
        let templates = store.userTemplates(for: age)
        Section {
            Picker(tr("Age group", "年龄组"), selection: $age) {
                ForEach(AgeGroup.allCases, id: \.self) { group in
                    Text("\(group.rawValue) · \(group.displayName)").tag(group)
                }
            }
            if templates.isEmpty {
                Text(tr("Using the FEB defaults (\(FEBPhasePresets.phases(for: age).count) phases).",
                        "使用 FEB 默认配置（\(FEBPhasePresets.phases(for: age).count) 个阶段）。"))
                    .foregroundStyle(.secondary)
            }
            ForEach(templates) { template in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(template.name).fontWeight(.medium)
                        Text(tr("\(template.phases.count) phases · \(template.phases.reduce(0) { $0 + $1.weeks }) weeks",
                                "\(template.phases.count) 个阶段 · \(template.phases.reduce(0) { $0 + $1.weeks }) 周"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tr("Edit…", "编辑…")) { editing = template }
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { editing = template }
                .contextMenu {
                    Button(tr("Edit…", "编辑…")) { editing = template }
                    Button(tr("Duplicate", "复制")) {
                        var copy = template
                        copy.id = UUID()
                        copy.name = tr("\(template.name) copy", "\(template.name) 副本")
                        store.save(copy)
                    }
                    Divider()
                    Button(tr("Delete", "删除"), role: .destructive) { store.delete(template) }
                }
            }
            HStack {
                Spacer()
                Button(tr("New from FEB Defaults…", "基于 FEB 新建…")) {
                    editing = store.seedFromFEB(name: tr("My \(age.rawValue) plan", "\(age.rawValue) 我的方案"), age: age)
                }
            }
        } header: {
            Text(tr("Phase templates", "训练阶段模板"))
        } footer: {
            Text(tr("A class planned by its own phases uses your template for its age; without one, the FEB chain.",
                    "按自己阶段规划的训练班会使用该年龄的模板；没有模板时使用 FEB 默认链。"))
        }
        .sheet(item: $editing) { template in
            PhaseTemplateEditor(template: template) { store.save($0) }
        }
    }
}

/// One template's phases: name and weeks each, reorder by dragging, delete
/// with ⌫ or the context menu. Save writes it; Cancel and Esc discard.
private struct PhaseTemplateEditor: View {
    @Environment(\.dismiss) private var dismiss
    let template: UserPhaseTemplate
    let onSave: (UserPhaseTemplate) -> Void
    @State private var name: String
    @State private var phases: [PhaseTemplate]
    @State private var selection: Set<PhaseTemplate.ID> = []

    init(template: UserPhaseTemplate, onSave: @escaping (UserPhaseTemplate) -> Void) {
        self.template = template
        self.onSave = onSave
        _name = State(initialValue: template.name)
        _phases = State(initialValue: template.phases)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Edit Template", "编辑模板")).font(.headline)
            TextField(tr("Template name", "模板名称"), text: $name)
            Text(tr("Phases (\(phases.count) · \(phases.reduce(0) { $0 + $1.weeks }) weeks)",
                    "阶段（\(phases.count) 个 · \(phases.reduce(0) { $0 + $1.weeks }) 周）"))
                .font(.subheadline).foregroundStyle(.secondary)
            List(selection: $selection) {
                ForEach($phases) { $phase in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                            .help(tr("Drag to reorder", "拖动排序"))
                        TextField(tr("Phase name", "阶段名称"), text: Binding(
                            get: { zh ? (phase.title.zh.isEmpty ? phase.title.en : phase.title.zh) : phase.title.en },
                            set: { if zh { phase.title.zh = $0 } else { phase.title.en = $0 } }))
                            .textFieldStyle(.plain)
                        Spacer()
                        Text(phase.focus.prefix(2).map(\.title).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Stepper(value: $phase.weeks, in: 1...12) {
                            Text(tr("\(phase.weeks) wk", "\(phase.weeks) 周")).monospacedDigit()
                        }
                        .fixedSize()
                    }
                    .tag(phase.id)
                    .contextMenu {
                        Button(tr("Delete", "删除"), role: .destructive) { phases.removeAll { $0.id == phase.id } }
                    }
                }
                .onMove { phases.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { phases.remove(atOffsets: $0) }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .frame(minHeight: 260)
            .onDeleteCommand { phases.removeAll { selection.contains($0.id) }; selection = [] }
            HStack {
                Button {
                    phases.append(PhaseTemplate(
                        title: LocalizedTriple(en: "New Phase", zh: "新阶段", es: "Nueva fase"),
                        weeks: 2, focus: [.shooting], intensity: 5, volume: 5))
                } label: { Label(tr("Add Phase", "添加阶段"), systemImage: "plus") }
                Button {
                    phases.removeAll { selection.contains($0.id) }; selection = []
                } label: { Label(tr("Remove", "移除"), systemImage: "minus") }
                    .disabled(selection.isEmpty)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) {
                    var updated = template
                    updated.name = name.trimmingCharacters(in: .whitespaces)
                    updated.phases = phases
                    onSave(updated)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || phases.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 560, height: 480)
    }
}
