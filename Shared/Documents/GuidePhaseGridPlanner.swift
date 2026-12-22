import SwiftUI
import PDFKit
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

// The phase plan on the Mac and the iPad. Drills sit in a sidebar so they can
// be dragged onto the grid. Each drill is a soft box, coloured by the skill it
// works. Drag a box's edge to cover later or earlier sessions, from either
// side. Edits stay on screen until Save. Save writes Guide sessions past and future.

enum PhaseGridDrag {
    static let prefix = "phasegrid:"
    static func library(_ key: String) -> String { prefix + "lib:" + key }
    static func own(_ id: UUID) -> String { prefix + "own:" + id.uuidString }
    static func move(stage: String, session: Int, drillId: String) -> String {
        prefix + "move:" + stage + ":" + String(session) + ":" + drillId
    }
    static func parseMove(_ raw: String) -> (stage: String, session: Int, drillId: String)? {
        guard raw.hasPrefix(prefix + "move:") else { return nil }
        let parts = String(raw.dropFirst((prefix + "move:").count)).split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count == 3, let session = Int(parts[1]) else { return nil }
        return (parts[0], session, parts[2])
    }

    static func parse(_ raw: String) -> GuidePhaseGridDrill? {
        guard raw.hasPrefix(prefix) else { return nil }
        let body = String(raw.dropFirst(prefix.count))
        if body.hasPrefix("lib:") {
            let key = String(body.dropFirst(4))
            guard let item = ActivityLibrary.shared.items.first(where: { $0.key == key }) else { return nil }
            return GuidePhaseGridDrill(name: item.name, nameZh: item.nameZh,
                                       drillId: ActivityLibrary.drillId(forKey: key), libraryKey: key)
        }
        if body.hasPrefix("own:"), let id = UUID(uuidString: String(body.dropFirst(4))),
           let drill = DataManager.shared.drills.first(where: { $0.id == id }) {
            return GuidePhaseGridDrill(name: drill.name, drillId: drill.id)
        }
        return nil
    }
}

extension DrillAttribute {
    /// Soft wash for a phase-plan box. Same eight skill areas as the drill library.
    var planTint: Color {
        switch self {
        case .ballHandling: Color(red: 0.22, green: 0.48, blue: 0.78)
        case .passing: Color(red: 0.16, green: 0.55, blue: 0.42)
        case .shooting: Color(red: 0.82, green: 0.42, blue: 0.16)
        case .finishing: Color(red: 0.74, green: 0.28, blue: 0.32)
        case .playmaking: Color(red: 0.48, green: 0.34, blue: 0.70)
        case .gameIQ: Color(red: 0.28, green: 0.40, blue: 0.62)
        case .defense: Color(red: 0.46, green: 0.36, blue: 0.22)
        case .footwork: Color(red: 0.22, green: 0.50, blue: 0.52)
        }
    }
}

enum PhaseGridSkill {
    @MainActor
    static func profile(for drill: GuidePhaseGrid.Drill, coachDrills: [DrillItem]) -> AttributeProfile {
        if let id = drill.drillId, let item = coachDrills.first(where: { $0.id == id }) {
            return item.attributes
        }
        if let key = drill.libraryKey {
            if let rated = ActivityLibraryAttributes.ratings[key] { return AttributeProfile(array: rated) }
            if let item = ActivityLibrary.shared.items.first(where: { $0.key == key }) {
                return AttributeProfile.guess(type: item.type, category: .skills)
            }
        }
        if let found = coachDrills.first(where: { $0.name.caseInsensitiveCompare(drill.name) == .orderedSame }) {
            return found.attributes
        }
        return AttributeProfile.guess(type: nil, category: .skills)
    }

    @MainActor
    static func main(for drill: GuidePhaseGrid.Drill, coachDrills: [DrillItem]) -> DrillAttribute {
        profile(for: drill, coachDrills: coachDrills).main.first ?? .gameIQ
    }

    @MainActor
    static func profile(for activity: LibraryActivity) -> AttributeProfile {
        if let rated = ActivityLibraryAttributes.ratings[activity.key] { return AttributeProfile(array: rated) }
        return AttributeProfile.guess(type: activity.type, category: .skills)
    }
}

struct GuidePhaseGridPlanner: View {
    @EnvironmentObject private var data: DataManager
    let target: GuidePhaseGridTarget

    @State private var shown: GuidePhaseGridTarget
    @State private var page = 0
    @State private var query = ""
    @State private var skill: DrillAttribute?
    @State private var selectedDrill: PhaseDrillSelection?
    @State private var chineseFirst = UserDefaults.standard.object(forKey: "guide.phaseGrid.chineseFirst") as? Bool ?? true
    @State private var pages: [AnyView] = []
    @State private var facts: GuidePhaseGridFacts?
    @State private var saving = false
    @State private var showingPDF = false
    @State private var columnWidth: CGFloat = 140
    @State private var draftEdits: [String: GuidePhaseGridReplacement] = [:]
    @State private var draftShape = GuidePhaseGridShape()
    @State private var dirty = false
    @State private var boxes: [GuidePhaseGrid.Box] = []
    @State private var libraryRows: [LibraryActivity] = []
    @State private var ownRows: [DrillItem] = []
    @State private var stretchPreview: PhaseStretchPreview?
    @State private var stretchOrigin: GuidePhaseGrid.Drill?
    @State private var reorderPreview: PhaseReorderPreview?
    @State private var quick: PhaseQuickDrill?
    @State private var pendingLibrary: [String: LibraryEdit] = [:]
    @State private var pendingOwn: [UUID: DrillItem] = [:]

    init(target: GuidePhaseGridTarget) {
        self.target = target
        _shown = State(initialValue: target)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var pathway: Guide.Pathway? { Guide.shared.pathway(age: shown.age, track: shown.track) }
    private var phase: Guide.Phase? { pathway.flatMap { GuidePhaseGrid.phaseModel(pathway: $0, phase: shown.phase) } }
    private var program: Program? { shown.programId.flatMap { id in data.programs.first { $0.id == id } } }
    private var sessionTotal: Int { GuidePhaseGrid.sessionCount(age: shown.age, track: shown.track, shape: draftShape) }
    private var phaseTotal: Int { GuidePhaseGrid.phaseCount(age: shown.age, track: shown.track, shape: draftShape) }

    private var pageCount: Int { max(1, (sessionTotal + GuidePhaseGrid.columnsPerPage - 1) / GuidePhaseGrid.columnsPerPage) }

    private var pageSessions: [Int] {
        let start = page * GuidePhaseGrid.columnsPerPage + 1
        return Array(start..<min(start + GuidePhaseGrid.columnsPerPage, sessionTotal + 1))
    }

    private var ages: [String] {
        Array(Set(Guide.shared.pathways.map(\.age))).sorted()
    }

    private var followingClasses: [Program] {
        data.programs.filter {
            guard let g = $0.skillTargets?.guide else { return false }
            return g.age == shown.age && g.track == shown.track
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        GeometryReader { geo in
            let side = geo.size.width >= 700
            Group {
                if side {
                    HStack(spacing: 0) {
                        drillSidebar.frame(width: min(292, geo.size.width * 0.32))
                        Divider()
                        planningSurface
                    }
                } else {
                    VStack(spacing: 0) {
                        drillSidebar.frame(height: 220)
                        Divider()
                        planningSurface
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 980, minHeight: 640)
        #endif
        .navigationTitle(windowTitle)
        .toolbar { toolbar }
        .safeAreaInset(edge: .top, spacing: 0) { pickerBar }
        .onAppear {
            #if os(macOS)
            GuidePhaseGridWindow.remember(shown)
            #endif
            loadDraft()
            refreshBoxes()
            refreshLists()
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_STRETCH"] == "1" {
                debugStretchFirstRoutine()
            }
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_SHRINK"] == "1" {
                debugShrinkFirstRoutine()
            }
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_QUICK"] == "1",
               let first = libraryRows.first {
                quick = .library(first)
            }
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_PDF"] == "1" {
                buildPDF()
                showingPDF = true
            }
            #endif
        }
        .onChange(of: shown) { _, now in
            #if os(macOS)
            GuidePhaseGridWindow.remember(now)
            #endif
            page = 0
            selectedDrill = nil
            refreshBoxes()
            refreshLists()
        }
        .onChange(of: chineseFirst) { _, _ in
            UserDefaults.standard.set(chineseFirst, forKey: "guide.phaseGrid.chineseFirst")
        }
        .onChange(of: query) { _, _ in refreshLists() }
        .onChange(of: skill) { _, _ in refreshLists() }
        .sheet(isPresented: $showingPDF) { pdfSheet }
        .sheet(item: $quick) { item in
            PhaseDrillQuickView(item: item, chinese: zh) { saved in
                rememberQuick(saved)
                quick = nil
                refreshLists()
                refreshBoxes()
            } onCancel: {
                quick = nil
            }
        }
        #if os(macOS)
        .onDeleteCommand { deleteSelectedDrill() }
        #endif
        .fileExporter(isPresented: $saving,
                      document: GuidePhaseGridPDFFile(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)),
                      contentType: .pdf, defaultFilename: (facts?.fileStem ?? "PhasePlan") + ".pdf") { _ in }
        .accessibilityIdentifier("phaseGrid.planner")
    }

    private var windowTitle: String {
        if let program { return tr("Phase Plan · \(program.name)", "阶段计划 · \(program.name)") }
        return tr("Phase Plan · \(shown.age) \(shown.track) · Phase \(shown.phase)",
                  "阶段计划 · \(shown.age) \(shown.track)级 · 第 \(shown.phase) 阶段")
    }

    private var pickerBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 16) {
                labeledPicker(tr("Age", "年龄组")) {
                    Picker(tr("Age", "年龄组"), selection: ageBinding) {
                        ForEach(ages, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 72)
                }
                labeledPicker(tr("Level", "级别")) {
                    Picker(tr("Level", "级别"), selection: trackBinding) {
                        ForEach(["C", "B", "A"], id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 120)
                }
                labeledPicker(tr("Phase", "阶段")) {
                    Picker(tr("Phase", "阶段"), selection: phaseBinding) {
                        ForEach(1...phaseTotal, id: \.self) { n in
                            Text(zh ? "第 \(n) 阶段" : "Phase \(n)").tag(n)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 118)
                }
                labeledPicker(tr("Sessions", "节数")) {
                    Stepper(value: sessionsBinding, in: 1...40) {
                        Text("\(sessionTotal)").font(.callout).monospacedDigit()
                    }
                }
                .accessibilityIdentifier("phaseGrid.sessions")
                labeledPicker(tr("Phases", "阶段数")) {
                    Stepper(value: phasesBinding, in: 1...12) {
                        Text("\(phaseTotal)").font(.callout).monospacedDigit()
                    }
                }
                .accessibilityIdentifier("phaseGrid.phases")
                labeledPicker(tr("Plan", "计划")) {
                    Picker(tr("Plan", "计划"), selection: classBinding) {
                        Text(tr("Guide", "指南")).tag(Optional<UUID>.none)
                        ForEach(followingClasses) { p in
                            Text(p.name).tag(Optional(p.id))
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 120)
                }
                labeledPicker(tr("Language", "语言")) {
                    Picker(tr("Language", "语言"), selection: $chineseFirst) {
                        Text("中文在前").tag(true)
                        Text("English first").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 168)
                }
                if dirty {
                    Text(tr("Not saved yet", "还没保存")).font(.caption).foregroundStyle(.orange)
                        .padding(.bottom, 6)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }

    private func labeledPicker<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { saveDraft() } label: {
                Label(tr("Save", "保存"), systemImage: "checkmark.circle")
            }
            .disabled(!dirty)
            .help(tr("Write this plan into Guide sessions, past and future", "把这份计划写进指南课程，过去和将来都算"))
            .accessibilityIdentifier("phaseGrid.save")
            Button { showingPDF = true; buildPDF() } label: {
                Label(tr("Preview PDF", "预览 PDF"), systemImage: "doc.richtext")
            }
            .help(tr("The phase plan as a PDF for coaches", "给教练看的阶段计划 PDF"))
            Button { share() } label: { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
            Button { printPDF() } label: { Label(tr("Print…", "打印…"), systemImage: "printer") }
            Button { saving = true; buildPDF() } label: { Label(tr("Save PDF…", "保存 PDF…"), systemImage: "square.and.arrow.down") }
        }
    }

    private var ageBinding: Binding<String> {
        Binding(get: { shown.age }, set: { age in
            let track = Guide.shared.pathway(age: age, track: shown.track) != nil ? shown.track : "C"
            shown = GuidePhaseGridTarget(age: age, track: track, phase: 1, programId: nil)
        })
    }
    private var trackBinding: Binding<String> {
        Binding(get: { shown.track }, set: { track in
            shown = GuidePhaseGridTarget(age: shown.age, track: track, phase: 1, programId: nil)
        })
    }
    private var phaseBinding: Binding<Int> {
        Binding(get: { shown.phase }, set: { phase in
            shown.phase = phase
            shown.programId = followingClasses.contains(where: { $0.id == shown.programId }) ? shown.programId : nil
        })
    }
    private var classBinding: Binding<UUID?> {
        Binding(get: { shown.programId }, set: { shown.programId = $0 })
    }
    private var sessionsBinding: Binding<Int> {
        Binding(get: { sessionTotal }, set: { n in
            draftShape.sessionsPerPhase[GuidePhaseGridShape.key(age: shown.age, track: shown.track)] = n
            dirty = true
            if page >= pageCount { page = max(0, pageCount - 1) }
            refreshBoxes()
        })
    }
    private var phasesBinding: Binding<Int> {
        Binding(get: { phaseTotal }, set: { n in
            draftShape.phaseCount[GuidePhaseGridShape.key(age: shown.age, track: shown.track)] = n
            if shown.phase > n { shown.phase = n }
            dirty = true
            refreshBoxes()
        })
    }

    // MARK: Drill sidebar

    private var drillSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Drills", "训练")).font(.headline)
                Text(tr("Click a drill to open it. Drag it onto a session to place it.",
                          "点一项训练打开。拖到一节课上放下。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(tr("Search every drill", "搜索所有训练"), text: $query)
                        .textFieldStyle(.plain)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                skillFilters
            }
            .padding(14)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if !ownRows.isEmpty {
                        Text(tr("YOUR DRILLS", "我的训练"))
                            .font(.caption2.weight(.bold)).tracking(0.6)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                        ForEach(ownRows) { d in
                            sidebarOwn(d)
                        }
                    }
                    Text(tr("LIBRARY", "资料库"))
                        .font(.caption2.weight(.bold)).tracking(0.6)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    ForEach(libraryRows, id: \.key) { a in
                        sidebarLibrary(a)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 16)
            }
        }
        .background(sidebarFill)
        .accessibilityIdentifier("phaseGrid.sidebar")
    }

    private var sidebarFill: Color {
        #if canImport(AppKit)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemBackground)
        #endif
    }

    private var skillFilters: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(DrillAttribute.allCases) { axis in
                Button {
                    skill = skill == axis ? nil : axis
                } label: {
                    HStack(spacing: 4) {
                        Circle().fill(axis.planTint).frame(width: 7, height: 7)
                        Text(axis.short(chinese: zh)).font(.caption2.weight(.semibold)).lineLimit(1)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .background(axis.planTint.opacity(skill == axis ? 0.28 : 0.10),
                                in: Capsule())
                    .overlay(Capsule().stroke(axis.planTint.opacity(skill == axis ? 0.7 : 0.18), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help(axis.title(chinese: zh))
            }
        }
    }

    private func sidebarLibrary(_ a: LibraryActivity) -> some View {
        let shownItem = a.applying(pendingLibrary[a.key])
        let tint = (PhaseGridSkill.profile(for: shownItem).main.first ?? .gameIQ).planTint
        return Button { quick = .library(shownItem) } label: {
            sidebarRow(title: zh ? (shownItem.nameZh ?? shownItem.name) : shownItem.name,
                       subtitle: zh ? shownItem.name : (shownItem.nameZh ?? ""),
                       skill: PhaseGridSkill.profile(for: shownItem).main.first,
                       tint: tint)
        }
        .buttonStyle(.plain)
        .draggable(PhaseGridDrag.library(a.key))
    }

    private func sidebarOwn(_ d: DrillItem) -> some View {
        let item = pendingOwn[d.id] ?? d
        let axis = item.attributes.main.first
        return Button { quick = .own(item) } label: {
            sidebarRow(title: item.name, subtitle: tr("Personal", "个人"), skill: axis, tint: (axis ?? .gameIQ).planTint)
        }
        .buttonStyle(.plain)
        .draggable(PhaseGridDrag.own(d.id))
    }

    private func sidebarRow(title: String, subtitle: String, skill: DrillAttribute?, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium)).lineLimit(2)
                HStack(spacing: 6) {
                    if let skill {
                        Text(skill.short(chinese: zh)).font(.caption2.weight(.semibold)).foregroundStyle(tint)
                    }
                    if !subtitle.isEmpty, subtitle != title {
                        Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(tint.opacity(0.16), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func refreshLists() {
        let all = ActivityLibrary.shared.items.filter { !$0.isRemoved && $0.kind != "rule" }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let aged = q.isEmpty
            ? all.filter { $0.age.rawValue == shown.age || ($0.suits ?? []).contains(shown.age) }
            : all.filter { SearchText.matches([$0.name, $0.nameZh ?? "", $0.howItRuns, $0.howItRunsZh ?? ""].joined(separator: " "), q) }
        let skilled = skill.map { axis in
            aged.filter { PhaseGridSkill.profile(for: $0)[axis] >= 2 }
        } ?? aged
        libraryRows = Array(skilled.prefix(160))

        let own = data.drills.filter {
            !$0.isLibraryDrill && !$0.isHiddenFromLibrary && $0.guideCheck == nil && $0.trackedShooting == nil
        }
        let list = q.isEmpty ? own : own.filter { SearchText.matches($0.name, q) }
        let ownSkilled = skill.map { axis in list.filter { $0.attributes[axis] >= 2 } } ?? list
        ownRows = Array(ownSkilled.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }.prefix(60))
    }

    // MARK: Grid

    private var planningSurface: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            pager
            GeometryReader { geo in
                let label: CGFloat = 108
                let cols = CGFloat(max(pageSessions.count, 1))
                let fitted = (geo.size.width - label - 12) / cols
                let width = max(132, fitted)
                ScrollView(.horizontal, showsIndicators: fitted < 132) {
                    grid(columnWidth: width, height: geo.size.height)
                        .frame(width: label + width * cols, height: geo.size.height, alignment: .topLeading)
                }
                .onAppear { columnWidth = width }
                .onChange(of: width) { _, now in columnWidth = now }
            }
            Text(zh ? "点一项训练来选中它。同样的训练连着几节课会合成一项。拖左边的训练放进格子，拖格子里的训练可以换顺序。右键一项训练再选删除。改动先留在这个窗口，点保存才写进指南课程。"
                    : "Click a drill to select it. The same drill in consecutive sessions becomes one drill. Drag a drill from the left onto a session, and drag a drill in the grid to reorder it. Right-click a drill, then Delete. Changes stay in this window until Save.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("phaseGrid.screen")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(zh ? "\(shown.age) \(shown.track)级 · 第 \(shown.phase) 阶段"
                    : "\(shown.age) · Level \(shown.track) · Phase \(shown.phase)")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if let phase {
                Text(phase.purpose(chinese: zh)).font(.title3.weight(.bold))
            }
            if let program {
                Text(program.name).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var pager: some View {
        HStack {
            Button { page = max(0, page - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(page == 0)
                .accessibilityIdentifier("phaseGrid.prev")
            Spacer()
            Text(zh ? "第 \(pageSessions.first ?? 1)–\(pageSessions.last ?? 5) 节"
                    : "Sessions \(pageSessions.first ?? 1)–\(pageSessions.last ?? 5)")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button { page = min(pageCount - 1, page + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(page >= pageCount - 1)
                .accessibilityIdentifier("phaseGrid.next")
        }
    }

    private func grid(columnWidth: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 108)
                ForEach(pageSessions, id: \.self) { n in
                    Text(zh ? "第 \(n) 节" : "Session \(n)")
                        .font(.caption.weight(.bold))
                        .frame(width: columnWidth)
                        .padding(.vertical, 8)
                }
            }
            ForEach(GuidePhaseGrid.stages, id: \.self) { stage in
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(GuidePhaseGrid.stageTitle(stage, chinese: zh)).font(.callout.weight(.semibold))
                        Text(zh ? "\(GuidePhaseGrid.stageMinutes(stage)) 分钟" : "\(GuidePhaseGrid.stageMinutes(stage)) min")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(width: 108, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 14)
                    ForEach(pageSessions, id: \.self) { session in
                        cell(session: session, stage: stage, columnWidth: columnWidth)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
                }
            }
        }
        .frame(height: height, alignment: .top)
        .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func displayDrill(_ drill: GuidePhaseGrid.Drill) -> GuidePhaseGrid.Drill {
        guard let stretchPreview, stretchPreview.drillId == drill.id else { return drill }
        var copy = drill
        copy.spanStart = stretchPreview.start
        copy.spanEnd = stretchPreview.end
        return copy
    }

    /// Drills of this session, with a live reorder applied while a drag is in progress.
    private func shownDrills(session: Int, stage: String) -> [GuidePhaseGrid.Drill] {
        let box = GuidePhaseGrid.box(boxes, session: session, stage: stage)
        var drills = (box?.drills ?? []).map(displayDrill)
        guard let reorderPreview, reorderPreview.stage == stage, reorderPreview.session == session,
              let from = drills.firstIndex(where: { $0.id == reorderPreview.drillId }) else { return drills }
        let item = drills.remove(at: from)
        let to = min(max(0, reorderPreview.index), drills.count)
        drills.insert(item, at: to)
        return drills
    }

    private func cell(session: Int, stage: String, columnWidth: CGFloat) -> some View {
        let box = GuidePhaseGrid.box(boxes, session: session, stage: stage)
        let drills = shownDrills(session: session, stage: stage)
        let local = drills.filter { $0.spanStart == session || ($0.spanStart < (pageSessions.first ?? session) && session == pageSessions.first) }
        let incoming = drills.filter { $0.spanEnd > $0.spanStart && $0.spanStart < session && $0.spanEnd >= session }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(incoming) { d in
                Color.clear.frame(height: 58)
                    .accessibilityHidden(true)
                    .id("span-\(d.id)-\(session)")
            }
            if let box, box.stillToFill, local.isEmpty, incoming.isEmpty {
                Text(zh ? "待填写" : "Still to fill").font(.caption).foregroundStyle(.orange)
            }
            ForEach(Array(local.enumerated()), id: \.element.id) { index, d in
                drillChip(d, stage: stage, session: session, columnWidth: columnWidth, index: index)
                    .zIndex(d.spans ? 2 : 0)
                    .animation(.snappy(duration: 0.18), value: reorderPreview)
            }
            if box?.handChanged == true {
                Text(zh ? "课上已改" : "Changed").font(.caption2).foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(width: columnWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { selectedDrill = nil }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let box else { return false }
            guard let drill = PhaseGridDrag.parse(raw) else { return false }
            place(drill, onto: box, add: true)
            return true
        }
        .accessibilityIdentifier("phaseGrid.box.\(session).\(stage)")
    }

    private func drillChip(_ drill: GuidePhaseGrid.Drill, stage: String, session: Int, columnWidth: CGFloat, index: Int) -> some View {
        let axis = PhaseGridSkill.main(for: drill, coachDrills: data.drills)
        let tint = axis.planTint
        let pageFirst = pageSessions.first ?? session
        let pageLast = pageSessions.last ?? session
        let visibleStart = max(drill.spanStart, pageFirst)
        let visibleEnd = min(drill.spanEnd, pageLast)
        let columns = max(1, visibleEnd - visibleStart + 1)
        let width = columnWidth * CGFloat(columns) - 16
        let chosen = selectedDrill?.drillId == drill.id && selectedDrill?.stage == stage
        return HStack(spacing: 0) {
            stretchHandle(drill: drill, stage: stage, leading: true, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(drill.title(chinese: zh))
                    .font(.callout.weight(.medium))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(axis.short(chinese: zh))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            stretchHandle(drill: drill, stage: stage, leading: false, tint: tint)
        }
        .frame(width: drill.spans ? width : nil, alignment: .leading)
        .background(tint.opacity(chosen ? 0.24 : 0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(tint.opacity(chosen ? 0.85 : 0.28), lineWidth: chosen ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            selectedDrill = PhaseDrillSelection(drillId: drill.id, stage: stage, session: drill.spanStart)
        }
        .offset(y: reorderPreview?.drillId == drill.id && reorderPreview?.stage == stage ? reorderPreview?.offset ?? 0 : 0)
        .gesture(reorderGesture(drill: drill, stage: stage, session: session, index: index))
        .contextMenu {
            Button(tr("Delete", "删除"), role: .destructive) {
                delete(drill, stage: stage)
            }
        }
        .help(tr("Click to select. Drag the edges to cover more sessions. Drag the drill to reorder it.",
                 "点一下选中。拖左右边跨更多课。拖这项训练可以换顺序。"))
    }

    private func stretchHandle(drill: GuidePhaseGrid.Drill, stage: String, leading: Bool, tint: Color) -> some View {
        Capsule()
            .fill(tint.opacity(0.55))
            .frame(width: 4, height: 18)
            .padding(.horizontal, 4)
            .contentShape(Rectangle().inset(by: -4))
            .highPriorityGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let origin = stretchOrigin ?? originalDrill(drill, stage: stage)
                        if stretchOrigin == nil { stretchOrigin = origin }
                        let steps = Int((value.translation.width / max(columnWidth, 1)).rounded())
                        var start = origin.spanStart
                        var end = origin.spanEnd
                        if leading {
                            start = min(max(1, origin.spanStart + steps), origin.spanEnd)
                        } else {
                            end = min(max(origin.spanStart, origin.spanEnd + steps), sessionTotal)
                        }
                        stretchPreview = PhaseStretchPreview(drillId: origin.id, stage: stage, start: start, end: end)
                    }
                    .onEnded { _ in
                        guard let stretchPreview, let origin = stretchOrigin else { return }
                        stretch(origin, stage: stage, from: stretchPreview.start, through: stretchPreview.end)
                        self.stretchPreview = nil
                        self.stretchOrigin = nil
                    }
            )
            .help(leading ? tr("Drag to start earlier or later", "拖动，让这项训练提早或推迟开始")
                          : tr("Drag to cover later sessions", "拖动，让这项训练跨到后面的课"))
            .accessibilityIdentifier(leading ? "phaseGrid.stretch.leading" : "phaseGrid.stretch.trailing")
    }

    // MARK: Draft

    private func placeKey(session: Int, stage: String) -> String {
        if let id = shown.programId {
            return GuidePhaseGridEdits.classPlace(programId: id, age: shown.age, track: shown.track,
                                                  phase: shown.phase, session: session, stage: stage)
        }
        return GuidePhaseGridEdits.guidePlace(age: shown.age, track: shown.track, phase: shown.phase, session: session, stage: stage)
    }

    private func loadDraft() {
        draftEdits = GuidePhaseGridEditStore.shared.edits
        draftShape = GuidePhaseGridEditStore.shared.shape
        dirty = false
        pendingLibrary = [:]
        pendingOwn = [:]
    }

    private func refreshBoxes() {
        if let program {
            let byId = Dictionary(data.drills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            boxes = GuidePhaseGrid.classBoxes(program: program, phase: shown.phase,
                                              sessions: data.sessionEvents, drills: byId,
                                              edits: draftEdits, shape: draftShape)
        } else {
            boxes = GuidePhaseGrid.guideBoxes(age: shown.age, track: shown.track, phase: shown.phase,
                                              edits: draftEdits, shape: draftShape)
        }
    }

    private func write(session: Int, stage: String, _ replacement: GuidePhaseGridReplacement) {
        var r = replacement
        r.editedAt = Date()
        if r.through == 0 { r.through = session }
        draftEdits[placeKey(session: session, stage: stage)] = r
        dirty = true
        refreshBoxes()
    }

    private func snapshot(_ box: GuidePhaseGrid.Box) -> [GuidePhaseGridDrill] {
        box.drills.map { d in
            var stored = d.stored
            stored.through = d.spanEnd
            return stored
        }
    }

    private func place(_ drill: GuidePhaseGridDrill, onto box: GuidePhaseGrid.Box, add: Bool) {
        var drills = add && !box.stillToFill ? snapshot(box) : []
        var next = drill
        next.through = box.session
        if !drills.contains(where: { ($0.libraryKey != nil && $0.libraryKey == next.libraryKey) || ($0.drillId != nil && $0.drillId == next.drillId) }) {
            drills.append(next)
        }
        write(session: box.session, stage: box.stage, .init(kind: .drills, drills: drills, through: max(box.session, drills.compactMap(\.through).max() ?? box.session)))
    }

    private func deleteSelectedDrill() {
        guard let selectedDrill,
              let box = GuidePhaseGrid.box(boxes, session: selectedDrill.session, stage: selectedDrill.stage),
              let drill = box.drills.first(where: { $0.id == selectedDrill.drillId }) else { return }
        delete(drill, stage: selectedDrill.stage)
    }

    private func delete(_ drill: GuidePhaseGrid.Drill, stage: String) {
        for session in drill.spanStart...drill.spanEnd {
            guard let box = GuidePhaseGrid.box(boxes, session: session, stage: stage) else { continue }
            let kept = box.drills.filter { $0.id != drill.id }.map { d -> GuidePhaseGridDrill in
                var stored = d.stored
                stored.through = d.spanEnd > session ? d.spanEnd : session
                return stored
            }
            if kept.isEmpty {
                write(session: session, stage: stage, .init(kind: .empty, through: session))
            } else {
                write(session: session, stage: stage, .init(kind: .drills, drills: kept, through: session))
            }
        }
        selectedDrill = nil
    }

    private func reorderGesture(drill: GuidePhaseGrid.Drill, stage: String, session: Int, index: Int) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let row: CGFloat = 66
                let origin = reorderPreview?.drillId == drill.id ? (reorderPreview?.origin ?? index) : index
                let shift = Int((value.translation.height / row).rounded())
                let count = GuidePhaseGrid.box(boxes, session: session, stage: stage)?.drills.count ?? 1
                let target = min(max(0, origin + shift), max(0, count - 1))
                reorderPreview = PhaseReorderPreview(drillId: drill.id, stage: stage, session: session,
                                                     origin: origin, index: target, offset: value.translation.height)
            }
            .onEnded { _ in
                guard let reorderPreview,
                      let box = GuidePhaseGrid.box(boxes, session: reorderPreview.session, stage: reorderPreview.stage) else {
                    self.reorderPreview = nil
                    return
                }
                commitReorder(reorderPreview, in: box)
                self.reorderPreview = nil
            }
    }

    private func commitReorder(_ preview: PhaseReorderPreview, in box: GuidePhaseGrid.Box) {
        var drills = snapshot(box)
        guard let from = drills.firstIndex(where: { drillId($0) == preview.drillId }) else { return }
        let item = drills.remove(at: from)
        let to = min(max(0, preview.index), drills.count)
        drills.insert(item, at: to)
        write(session: box.session, stage: box.stage, .init(kind: .drills, drills: drills, through: box.session))
    }

    private func originalDrill(_ drill: GuidePhaseGrid.Drill, stage: String) -> GuidePhaseGrid.Drill {
        GuidePhaseGrid.box(boxes, session: drill.spanStart, stage: stage)?.drills.first { $0.id == drill.id } ?? drill
    }

    private func drillId(_ drill: GuidePhaseGridDrill) -> String {
        (drill.libraryKey ?? drill.drillId?.uuidString ?? drill.name) + "|" + (drill.nameZh ?? "")
    }

    private func stretch(_ drill: GuidePhaseGrid.Drill, stage: String, from newStart: Int, through newEnd: Int) {
        let start = max(1, min(newStart, newEnd))
        let end = min(sessionTotal, max(newStart, newEnd))
        for item in GuidePhaseGrid.spanReplacements(boxes: boxes, drill: drill, stage: stage, start: start, end: end) {
            var replacement = item.replacement
            replacement.editedAt = Date()
            draftEdits[placeKey(session: item.session, stage: stage)] = replacement
        }
        dirty = true
        refreshBoxes()
    }

    private func rememberQuick(_ item: PhaseQuickDrill) {
        switch item {
        case .library(let activity, let edit):
            pendingLibrary[activity.key] = edit
        case .own(let drill):
            pendingOwn[drill.id] = drill
        }
        dirty = true
    }

    #if DEBUG
    private func debugStretchFirstRoutine() {
        guard let box = GuidePhaseGrid.box(boxes, session: 1, stage: "routine"),
              let drill = box.drills.first else { return }
        stretch(drill, stage: "routine", from: 1, through: 2)
    }

    private func debugShrinkFirstRoutine() {
        guard let box = GuidePhaseGrid.box(boxes, session: 1, stage: "routine"),
              let drill = box.drills.first else { return }
        stretch(drill, stage: "routine", from: 1, through: 3)
    }
    #endif

    private func saveDraft() {
        for (key, edit) in pendingLibrary {
            let id = ActivityLibrary.drillId(forKey: key)
            if data.drills.contains(where: { $0.id == id }) {
                data.setLibraryEdit(id, edit)
            }
        }
        for drill in pendingOwn.values {
            data.updateDrill(drill)
        }
        data.commitGuidePhaseGrid(edits: draftEdits, shape: draftShape, age: shown.age, track: shown.track)
        loadDraft()
        refreshBoxes()
        refreshLists()
    }

    // MARK: PDF

    private var pdfSheet: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let size = GuideSheetRenderer.landscapeSize
                let scale = min((geo.size.width - 40) / size.width, 1.2)
                ScrollView {
                    VStack(spacing: 18) {
                        ForEach(pages.indices, id: \.self) { i in
                            pages[i]
                                .compositingGroup()
                                .scaleEffect(scale)
                                .frame(width: size.width * scale, height: size.height * scale)
                                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                        }
                    }
                    .padding(20)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Share…", "分享…")) { share() }
                Button(tr("Print…", "打印…")) { printPDF() }
                Button(tr("Save PDF…", "保存 PDF…")) { saving = true }
                Button(tr("Done", "完成")) { showingPDF = false }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(minWidth: 640, minHeight: 520)
        #if os(macOS)
        .frame(minWidth: 860, minHeight: 640)
        #endif
    }

    private func buildPDF() {
        if let id = shown.programId, let program = data.programs.first(where: { $0.id == id }) {
            facts = GuidePhaseGridFacts.ofClass(program, sessions: data.sessionEvents, drills: data.drills,
                                                phase: shown.phase, chineseFirst: chineseFirst)
        } else {
            facts = GuidePhaseGridFacts.guide(age: shown.age, track: shown.track, phase: shown.phase, chineseFirst: chineseFirst)
        }
        if var made = facts {
            made.boxes = boxes
            facts = made
        }
        pages = facts.map { GuidePhaseGridRenderer.pages($0) } ?? []
    }

    private func pdfData() -> Data { GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize) }

    private func share() {
        buildPDF()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((facts?.fileStem ?? "PhasePlan") + ".pdf")
        try? pdfData().write(to: url)
        #if canImport(AppKit)
        NSSharingServicePicker(items: [url]).show(relativeTo: .zero, of: NSApp.keyWindow?.contentView ?? NSView(), preferredEdge: .minY)
        #elseif canImport(UIKit)
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .rootViewController?
            .present(controller, animated: true)
        #endif
    }

    private func printPDF() {
        buildPDF()
        #if canImport(AppKit)
        guard let doc = PDFDocument(data: pdfData()) else { return }
        let info = NSPrintInfo.shared
        info.orientation = .landscape
        doc.printOperation(for: info, scalingMode: .pageScaleDownToFit, autoRotate: true)?.run()
        #elseif canImport(UIKit)
        let controller = UIPrintInteractionController.shared
        controller.printingItem = pdfData()
        controller.present(animated: true)
        #endif
    }
}

private struct GuidePhaseGridPDFFile: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct PhaseStretchPreview: Equatable {
    var drillId: String
    var stage: String
    var start: Int
    var end: Int
}

private struct PhaseReorderPreview: Equatable {
    var drillId: String
    var stage: String
    var session: Int
    var origin: Int
    var index: Int
    var offset: CGFloat
}

private struct PhaseDrillSelection: Equatable {
    var drillId: String
    var stage: String
    var session: Int
}

private enum PhaseQuickDrill: Identifiable {
    case library(LibraryActivity, LibraryEdit?)
    case own(DrillItem)

    var id: String {
        switch self {
        case .library(let a, _): return "lib-" + a.key
        case .own(let d): return d.id.uuidString
        }
    }

    static func library(_ activity: LibraryActivity) -> PhaseQuickDrill {
        .library(activity, nil)
    }
}

private struct PhaseDrillQuickView: View {
    let item: PhaseQuickDrill
    let chinese: Bool
    var onSave: (PhaseQuickDrill) -> Void
    var onCancel: () -> Void

    @State private var name = ""
    @State private var nameZh = ""
    @State private var detail = ""
    @State private var detailZh = ""
    @State private var steps = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(chinese ? "训练" : "Drill").font(.title2.weight(.semibold))
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 8)
            Form {
                Section(chinese ? "名称" : "Name") {
                    TextField(chinese ? "名称" : "Name", text: $name)
                    TextField(chinese ? "中文名" : "Chinese name", text: $nameZh)
                }
                Section(chinese ? "说明" : "Description") {
                    TextEditor(text: $detail)
                        .font(.body)
                        .frame(minHeight: 110)
                    TextEditor(text: $detailZh)
                        .font(.body)
                        .frame(minHeight: 72)
                        .overlay(alignment: .topLeading) {
                            if detailZh.isEmpty {
                                Text(chinese ? "中文说明" : "Chinese description")
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
                Section(chinese ? "步骤，一行一步" : "Steps, one a line") {
                    TextEditor(text: $steps)
                        .font(.body)
                        .frame(minHeight: 120)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(chinese ? "取消" : "Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(chinese ? "完成" : "Done") { onSave(edited()) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
        .frame(minWidth: 420, idealWidth: 600, minHeight: 520)
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 620)
        #endif
        .onAppear(perform: load)
    }

    private func load() {
        switch item {
        case .library(let a, _):
            name = a.name
            nameZh = a.nameZh ?? ""
            detail = a.howItRuns
            detailZh = a.howItRunsZh ?? ""
            steps = (a.steps ?? []).joined(separator: "\n")
        case .own(let d):
            name = d.name
            nameZh = ""
            detail = d.description
            detailZh = ""
            steps = d.instructions.joined(separator: "\n")
        }
    }

    private func edited() -> PhaseQuickDrill {
        let stepList = steps.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        switch item {
        case .library(let a, _):
            var edit = LibraryEdit()
            if name != a.name { edit.name = name }
            if nameZh != (a.nameZh ?? "") { edit.nameZh = nameZh }
            if detail != a.howItRuns { edit.howItRuns = detail }
            if detailZh != (a.howItRunsZh ?? "") { edit.howItRunsZh = detailZh }
            if stepList != (a.steps ?? []) { edit.steps = stepList }
            edit.by = "coach"
            edit.at = Date()
            var copy = a
            copy.name = name
            copy.nameZh = nameZh.isEmpty ? nil : nameZh
            copy.howItRuns = detail
            copy.howItRunsZh = detailZh.isEmpty ? nil : detailZh
            copy.steps = stepList
            return .library(copy, edit.isEmpty ? nil : edit)
        case .own(var d):
            d.name = name
            d.description = detail
            d.instructions = stepList
            return .own(d)
        }
    }
}
