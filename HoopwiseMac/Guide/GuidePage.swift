import SwiftUI

// GUIDE (SPEC.md §4.13; LEDGER GDE-001…011): Finder column browsing —
// Ages | Levels (C · B · A, and the age's skill map) | Phases (or, for the skill
// map, its areas) | Skills — with the page of the deepest choice on the right:
// an age (which level fits your group, how a season runs, what a session looks
// like, the rules, the classes following it), a level (the season as a
// timeline), a phase (one session's three blocks in plain words, the checks;
// the Phase Sheet to print), a skill (what the player learns, the drill ladder
// — each drill opens —, the game, other places, sources last). The curriculum
// is bundled and read-only; age categories are edited here (device-local, as on
// the iPhone).

struct GuidePage: View {
    let model: WindowModel
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @SceneStorage("guide.age") private var ageRaw = ""
    @SceneStorage("guide.level") private var level = ""
    @SceneStorage("guide.phase") private var phaseRaw = 0
    @SceneStorage("guide.skill") private var skillRaw = ""
    @State private var editing: CustomAgeCategory?
    @State private var adding = false
    @State private var sheet: ContractDocument?
    @State private var drillShown: UUID?
    @State private var weeklyAge: String?

    private let g = Guide.shared
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var categories: [CustomAgeCategory] { data.ageCategories.sorted { $0.minAge < $1.minAge } }
    private var category: CustomAgeCategory? { categories.first { $0.id.uuidString == ageRaw } }
    private var ageId: String? { category.flatMap { g.ageId(for: $0) } }
    private var pathway: Guide.Pathway? { ageId.flatMap { g.pathway(age: $0, track: level) } }
    private var phase: Guide.Phase? { pathway?.phases.first { $0.phase == phaseRaw } }
    private var skill: GuideRung? { GuideRung(skillRaw) }
    private var onMap: Bool { level == "map" }
    private var compactAges: Bool { !level.isEmpty }

    var body: some View {
        // Finder's columns: each appears once the one before it has a choice;
        // deeper in, the ages fold to their badges so the page keeps its room.
        HStack(spacing: 0) {
            agesColumn.frame(width: compactAges ? 66 : 210)
            Divider()
            if ageId != nil {
                levelsColumn.frame(width: 180)
                Divider()
            }
            if !level.isEmpty {
                thirdColumn.frame(width: 200)
                Divider()
            }
            if phase != nil {
                skillsColumn.frame(width: 200)
                Divider()
            }
            pageView.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.easeOut(duration: 0.15), value: compactAges)
        .navigationTitle(tr("Guide", "训练指南"))
        .toolbar { toolbar }
        .sheet(isPresented: $adding) { AgeCategoryForm(category: nil) { ageRaw = $0.uuidString } }
        .sheet(item: $editing) { c in AgeCategoryForm(category: c) { _ in } }
        .sheet(item: $sheet) { ContractDocumentSheet(document: $0) }
        .sheet(item: Binding(get: { weeklyAge.map(GuideWeeklyAgeBox.init) }, set: { weeklyAge = $0?.id })) { box in
            GuideWeeklySheetMac(age: box.id).environmentObject(data)
        }
        .sheet(item: Binding(get: { drillShown.map(GuideIDBox.init) }, set: { drillShown = $0?.id })) { box in
            VStack(spacing: 0) {
                DrillPage(drillId: box.id)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { drillShown = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 820, height: 720)
        }
        .onAppear {
            if category == nil { ageRaw = categories.first { g.ageId(for: $0) == "U10" }?.id.uuidString ?? categories.first?.id.uuidString ?? "" }
            #if DEBUG
            // After the window's restored state, which would otherwise win.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { debugOpen() }
            #endif
        }
        .onChange(of: data.ageCategories) { _, _ in if category == nil { ageRaw = categories.first?.id.uuidString ?? "" } }
        .accessibilityIdentifier("guide.screen")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if let ageId {
                Button { openPhasePlan(age: ageId) } label: {
                    Label(tr("Phase Plan", "阶段计划"), systemImage: "square.grid.3x3")
                }
                .help(tr("This age as a grid of every session and stage", "这个年龄组每一节课、每一部分的计划表"))
                .accessibilityIdentifier("guide.phasePlan")
            }
            if let pathway, let phase {
                Button { printPhase() } label: { Label(tr("Phase Sheet…", "阶段计划单…"), systemImage: "doc.richtext") }
                    .help(tr("The phase as a printable A4 sheet", "这个阶段的 A4 计划单"))
                    .accessibilityIdentifier("guidePhase.sheet")
            }
            if let ageId, g.pathways.contains(where: { $0.age == ageId }) {
                Button { weeklyAge = ageId } label: { Label(tr("Weekly Sheet…", "每周训练单…"), systemImage: "square.and.arrow.up") }
                    .help(tr("Share this age's week with your coaches: each level, the Guide's three blocks, as a PDF",
                             "把这个年龄组这一周的内容分享给教练：每个级别、指南的三个板块，生成 PDF"))
                    .accessibilityIdentifier("guide.weeklySheet")
            }
            Button { if let category { editing = category } } label: { Label(tr("Edit Age Category…", "编辑年龄组…"), systemImage: "pencil") }
                .disabled(category == nil)
                .accessibilityIdentifier("ageCategory.edit")
            Button { adding = true } label: { Label(tr("Add Age Category", "添加年龄组"), systemImage: "plus") }
                .accessibilityIdentifier("ages.add")
        }
    }

    // MARK: Columns

    private var agesColumn: some View {
        List(selection: Binding(get: { category?.id.uuidString }, set: { v in
            guard let v, v != ageRaw else { return }
            ageRaw = v; level = ""; phaseRaw = 0; skillRaw = ""
        })) {
            Section(compactAges ? "" : tr("Ages", "年龄组")) {
                ForEach(categories) { c in
                    HStack(spacing: 10) {
                        GuideAgeChip(category: c)
                        if !compactAges { VStack(alignment: .leading, spacing: 1) {
                            Text(c.name).lineLimit(1)
                            Text(g.ageId(for: c) == nil ? tr("Not in the Guide yet", "训练指南暂无")
                                                        : tr("Ages \(c.minAge)–\(c.maxAge)", "\(c.minAge)–\(c.maxAge) 岁"))
                                .font(.caption).foregroundStyle(.secondary)
                        } }
                    }
                    .help(c.name)
                    .opacity(c.isActive ? 1 : 0.55)
                    .tag(c.id.uuidString)
                    .contextMenu {
                        Button(tr("Edit…", "编辑…")) { editing = c }
                        Button(tr("Delete…", "删除…"), role: .destructive) { delete(c) }
                    }
                    .accessibilityIdentifier("ages.row")
                }
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private var levelsColumn: some View {
        if let age = ageId, let group = g.ageGroup(age) {
            List(selection: Binding(get: { level.isEmpty ? nil : level }, set: { v in
                guard let v, v != level else { return }
                level = v; phaseRaw = 0; skillRaw = ""
            })) {
                Section(tr("Levels", "级别")) {
                    ForEach(["C", "B", "A"], id: \.self) { t in
                        let span = group.tracks[t] ?? [1, 1]
                        let p = g.pathway(age: age, track: t)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(t).font(.headline.monospaced()).foregroundStyle(GuideTint.track(t))
                                Text(g.trackTitle(t, chinese: zh).components(separatedBy: " · ").last ?? "").lineLimit(1)
                                if p?.isDraft == true { Image(systemName: "pencil.and.outline").foregroundStyle(.orange).help(tr("Draft · not yet reviewed", "草稿 · 尚未审核")) }
                            }
                            GuideMiniStages(low: span.first ?? 1, high: span.last ?? 1, tint: GuideTint.track(t))
                            if p == nil { Text(tr("Not written yet", "还没有编写")).font(.caption).foregroundStyle(.tertiary) }
                        }
                        .padding(.vertical, 2)
                        .tag(t)
                        .accessibilityIdentifier("ageCategory.track.\(t)")
                    }
                }
                if g.slotCounts(age: age).total > 0 {
                    Section(tr("Skills", "技能")) {
                        Label(tr("Skill Map", "技能图"), systemImage: "square.grid.3x3").tag("map")
                            .accessibilityIdentifier("ageCategory.rungMap")
                    }
                }
            }
            .listStyle(.sidebar)
        } else {
            emptyColumn(tr("No levels", "没有级别"))
        }
    }

    @ViewBuilder
    private var thirdColumn: some View {
        if let pathway, !onMap {
            List(selection: Binding(get: { phaseRaw == 0 ? nil : phaseRaw }, set: { v in
                guard let v, v != phaseRaw else { return }
                phaseRaw = v; skillRaw = ""
            })) {
                Section(tr("Phases", "阶段")) {
                    ForEach(pathway.phases, id: \.phase) { p in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(p.phase)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                                .frame(width: 20, height: 20).background(Circle().fill(GuideTint.track(pathway.track)))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.purpose(chinese: zh)).lineLimit(2)
                                if p.entryTest == true || p.exitTest == true {
                                    Text(tr("With a test", "含测试")).font(.caption2).foregroundStyle(.orange)
                                }
                            }
                        }
                        .tag(p.phase)
                        .accessibilityIdentifier("guidePathway.phase.\(p.phase)")
                    }
                }
            }
            .listStyle(.sidebar)
        } else if onMap, let age = ageId {
            List(selection: Binding(get: { skillRaw.isEmpty ? nil : skillRaw }, set: { skillRaw = $0 ?? "" })) {
                let map = g.slots.first { $0.age == age }?.slots ?? []
                ForEach(Guide.areaOrder, id: \.self) { area in
                    let slots = map.filter { $0.guideRungs.first?.area == area }
                    if !slots.isEmpty {
                        Section(g.area(area)?.title(chinese: zh) ?? area) {
                            ForEach(slots, id: \.self) { slot in
                                if let rung = slot.guideRungs.first {
                                    HStack {
                                        let stages = slot.guideRungs.filter { $0.area == area }.map(\.stage).sorted()
                                        let text = stages.first.map { lo in lo == stages.last ? "\(lo)" : "\(lo)–\(stages.last ?? lo)" } ?? ""
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(tr("Stage \(text)", "第 \(text) 阶段"))
                                            if let learns = g.entry(for: rung)?.learns(chinese: zh) {
                                                Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                            }
                                        }
                                        .help(g.rungLabel(rung, age: age, chinese: zh))
                                        Spacer()
                                        if slot.technical.libraryKeys.isEmpty {
                                            Image(systemName: "circle.dashed").foregroundStyle(.orange).help(tr("Not in the library yet", "资料库暂缺"))
                                        }
                                    }
                                    .tag(rung.id)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        } else {
            emptyColumn(level.isEmpty ? tr("Choose a level", "选择级别") : tr("Not written yet", "还没有编写"))
        }
    }

    @ViewBuilder
    private var skillsColumn: some View {
        if let phase, let age = ageId {
            List(selection: Binding(get: { skillRaw.isEmpty ? nil : skillRaw }, set: { skillRaw = $0 ?? "" })) {
                let routine = phase.routine.compactMap { $0.guideRungs.first }
                if !routine.isEmpty {
                    Section(tr("Block 1 · Routine", "第一部分 · 常规")) { ForEach(unique(routine), id: \.id) { skillRow($0, age: age) } }
                }
                let targets = phase.targets.compactMap { $0.guideRungs.first }
                if !targets.isEmpty {
                    Section(tr("Block 2 · New Skills", "第二部分 · 新技能")) { ForEach(unique(targets), id: \.id) { skillRow($0, age: age) } }
                }
                let games = phase.game.forms.compactMap { GuideRung($0.rung) }
                if !games.isEmpty {
                    Section(tr("Block 3 · Game", "第三部分 · 比赛")) { ForEach(unique(games), id: \.id) { skillRow($0, age: age) } }
                }
            }
            .listStyle(.sidebar)
        } else if onMap {
            emptyColumn(skill == nil ? tr("Choose a skill", "选择一项技能") : "")
        } else {
            emptyColumn(pathway == nil ? "" : tr("Choose a phase", "选择一个阶段"))
        }
    }

    private func skillRow(_ rung: GuideRung, age: String) -> some View {
        let ready = g.slot(for: rung, age: age).map { !$0.technical.libraryKeys.isEmpty } ?? false
        return HStack {
            Text(g.rungLabel(rung, age: age, chinese: zh)).lineLimit(2)
            Spacer()
            if !ready { Image(systemName: "circle.dashed").foregroundStyle(.orange).help(tr("Not in the library yet", "资料库暂缺")) }
        }
        .tag(rung.id)
        .accessibilityIdentifier("guidePhase.skill")
    }

    private func unique(_ rungs: [GuideRung]) -> [GuideRung] {
        var seen = Set<String>()
        return rungs.filter { seen.insert($0.id).inserted }
    }

    private func emptyColumn(_ text: String) -> some View {
        VStack { Spacer(); Text(text).font(.callout).foregroundStyle(.tertiary); Spacer() }
            .frame(maxWidth: .infinity)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))
    }

    // MARK: The page

    @ViewBuilder
    private var pageView: some View {
        if let skill, let age = ageId {
            GuideSkillPage(rung: skill, age: age, openDrill: { drillShown = $0 }).id(skill.id + age)
        } else if let phase, let pathway {
            GuidePhasePage(pathway: pathway, phase: phase, openSkill: { skillRaw = $0.id }, print: printPhase,
                           plan: { GuidePhaseGridWindow.open(GuidePhaseGridTarget(age: pathway.age, track: pathway.track, phase: phase.phase, programId: nil)) })
                .id("\(pathway.key)-\(phase.phase)")
        } else if onMap, let age = ageId {
            GuideSkillMapPage(age: age, open: { skillRaw = $0.id })
        } else if let pathway {
            GuideLevelPage(pathway: pathway, open: { phaseRaw = $0 }).id(pathway.key)
        } else if let category {
            GuideAgePage(category: category, openLevel: { level = $0 }, edit: { editing = category }).id(category.id)
        } else {
            ContentUnavailableView(tr("Choose an Age", "选择一个年龄组"), systemImage: "map",
                                   description: Text(tr("Each age has its own Guide: its rules, three levels and how a season runs.",
                                                        "每个年龄组都有自己的训练指南：规则、三个级别和一个赛季怎么进行。")))
        }
    }

    // MARK: Actions

    private func openPhasePlan(age: String) {
        let track = ["C", "B", "A"].contains(level) ? level : "C"
        let n = phase?.phase ?? 1
        GuidePhaseGridWindow.open(GuidePhaseGridTarget(age: age, track: track, phase: n, programId: nil))
    }

    private func printPhase() {
        guard let pathway, let phase,
              let facts = GuidePhaseSheetFacts.make(age: pathway.age, track: pathway.track, phaseNumber: phase.phase,
                                                    className: "\(pathway.age) \(pathway.track)") else { return }
        if let url = GuideSheetFile.write(GuideSheetRenderer.phasePages(facts), stem: facts.fileStem) {
            sheet = ContractDocument(url: url, title: tr("Phase Sheet", "阶段计划单"))
        }
    }

    private func delete(_ c: CustomAgeCategory) {
        AgeCategoryEdits.delete(c, data: data, undo: undoManager)
        if ageRaw == c.id.uuidString { ageRaw = categories.first?.id.uuidString ?? "" }
    }

    #if DEBUG
    private func debugOpen() {
        let env = ProcessInfo.processInfo.environment
        guard let target = env["HOOPWISE_MAC_GUIDE"] else { return }
        // "U10/C/2/passing.3", "U10/map/shooting.1", "U10"
        let parts = target.split(separator: "/").map(String.init)
        if let a = parts.first, let c = categories.first(where: { g.ageId(for: $0) == a }) { ageRaw = c.id.uuidString }
        level = parts.count > 1 ? parts[1] : ""
        if parts.count > 2, let n = Int(parts[2]) { phaseRaw = n; skillRaw = parts.count > 3 ? parts[3] : "" }
        else { phaseRaw = 0; skillRaw = parts.count > 2 ? parts[2] : "" }
        if env["HOOPWISE_MAC_GUIDE_SHEET"] == "phase" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { printPhase() } }
        if env["HOOPWISE_MAC_GUIDE_SHEET"] == "weekly" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { weeklyAge = ageId } }
        if env["HOOPWISE_MAC_GUIDE_SHEET"] == "phasePlan" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if let pathway, let phase {
                    GuidePhaseGridWindow.open(GuidePhaseGridTarget(age: pathway.age, track: pathway.track, phase: phase.phase, programId: nil))
                } else if let ageId {
                    openPhasePlan(age: ageId)
                }
            }
        }
    }
    #endif
}

struct GuideIDBox: Identifiable { let id: UUID }

/// A printed Guide sheet written to a temporary file for the preview sheet.
private struct GuideWeeklyAgeBox: Identifiable { let id: String }

enum GuideSheetFile {
    @MainActor
    static func write(_ pages: [AnyView], stem: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GuideSheets-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(stem + ".pdf")
        do { try GuideSheetRenderer.pdf(pages).write(to: url); return url } catch { return nil }
    }
}

enum GuideTint {
    static func track(_ t: String) -> Color {
        switch t {
        case "C": .green
        case "B": .blue
        default: .purple
        }
    }
    static func block(_ i: Int) -> Color { [Color.teal, .orange, .green][min(max(i, 0), 2)] }
}

/// The age's badge: its short name on its colour.
struct GuideAgeChip: View {
    let category: CustomAgeCategory
    var size: CGFloat = 30

    var body: some View {
        Text(category.shortName.uppercased())
            .font(.system(size: size * 0.38, weight: .bold)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 3)
            .frame(minWidth: size, minHeight: size)
            .foregroundStyle(category.color.isPale ? Color.black.opacity(0.78) : .white)
            .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(category.color))
            .accessibilityLabel(category.name)
    }
}

/// A small eight-stage bar.
struct GuideMiniStages: View {
    let low: Int
    let high: Int
    let tint: Color
    var body: some View {
        HStack(spacing: 1.5) {
            ForEach(1...8, id: \.self) { s in
                Capsule().fill(s >= low && s <= high ? tint : Color.primary.opacity(0.1)).frame(width: 9, height: 4)
            }
        }
        .accessibilityLabel(tr("Stages \(low) to \(high) of 8", "第 \(low) 到 \(high) 阶段，共 8 阶段"))
    }
}

extension Color {
    /// A colour pale enough that white type cannot be read on it.
    var isPale: Bool {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return false }
        return 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent > 0.68
    }
}
