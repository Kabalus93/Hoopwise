import Combine
import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import OSLog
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
            return GuidePhaseGridDrill(name: drill.name, nameZh: drill.chineseDrillName, drillId: drill.id)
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
    /// A page of the main window: that window sets the smallest size. In a
    /// window of its own the planner does (Mac).
    var embedded = false

    @State private var shown: GuidePhaseGridTarget
    #if os(iOS)
    @State private var hideDrills = false
    @State private var planSettings = false
    @State private var editor: PhaseMove?
    #endif
    @State private var visibleColumns = GuidePhaseGrid.columnsPerPage
    @State private var dropHover: String?
    @State private var undoGrid: [[String: GuidePhaseGridReplacement]] = []
    @State private var gridNotice = ""
    @State private var page = 0
    @State private var query = ""
    @State private var skill: DrillAttribute?
    @State private var selectedDrills: Set<PhaseDrillSelection> = []
    @State private var chineseFirst = UserDefaults.standard.object(forKey: "guide.phaseGrid.chineseFirst") as? Bool ?? true
    @State private var pages: [AnyView] = []
    @State private var facts: GuidePhaseGridFacts?
    @State private var saving = false
    @State private var showingPDF = false
    @State private var exportWholePhase = true
    @State private var exportFrom = 1
    @State private var exportTo = 5
    @State private var showingGuidePages = false
    @State private var columnWidth: CGFloat = 140
    @State private var pickerBarWidth: CGFloat = 0
    @State private var draftEdits: [String: GuidePhaseGridReplacement] = [:]
    @State private var draftShape = GuidePhaseGridShape()
    @State private var dirty = false
    @State private var boxes: [GuidePhaseGrid.Box] = []
    @State private var catalog: [PhasePickerRow] = []
    @State private var suggestions: [PhasePickerRow] = []
    @State private var remaining: [PhasePickerRow] = []
    @State private var alphabetical = false
    @State private var stretchPreview: PhaseStretchPreview?
    @State private var stretchOrigin: GuidePhaseGrid.Drill?
    @State private var reorderPreview: PhaseReorderPreview?
    @State private var chipHeights: [String: CGFloat] = [:]
    @State private var chipFrames: [String: CGRect] = [:]
    @State private var quick: PhaseQuickDrill?
    @State private var pendingLibrary: [String: LibraryEdit] = [:]
    @State private var pendingOwn: [UUID: DrillItem] = [:]

    init(target: GuidePhaseGridTarget, embedded: Bool = false) {
        self.target = target
        self.embedded = embedded
        _shown = State(initialValue: target)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var pathway: Guide.Pathway? { Guide.shared.pathway(age: shown.age, track: shown.track) }
    private var phase: Guide.Phase? { pathway.flatMap { GuidePhaseGrid.phaseModel(pathway: $0, phase: shown.phase) } }
    private var program: Program? { shown.programId.flatMap { id in data.programs.first { $0.id == id } } }
    private var sessionTotal: Int { GuidePhaseGrid.sessionCount(age: shown.age, track: shown.track, shape: draftShape) }
    private var phaseTotal: Int { GuidePhaseGrid.phaseCount(age: shown.age, track: shown.track, shape: draftShape) }

    private var pageCount: Int { max(1,(sessionTotal + visibleColumns - 1) / visibleColumns) }
    private var pageSessions: [Int] {
        let start = min(max(0,page),pageCount - 1) * visibleColumns + 1
        return Array(start..<min(start + visibleColumns,sessionTotal + 1))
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
            #if os(iOS)
            if isPad {
                tablet(geo.size)
            } else {
                VStack(spacing:0) {
                    drillSidebar(stacked:true).frame(height:248)
                    Divider()
                    planningSurface
                }
            }
            #else
            let side = geo.size.width >= 700
            let sidebarWidth = min(292, geo.size.width * 0.32)
            let stackedHeight: CGFloat = 220
            Group {
                if side {
                    HStack(spacing: 0) {
                        drillSidebar(stacked: false).frame(width: sidebarWidth)
                        Divider()
                        planningSurface
                    }
                } else {
                    VStack(spacing: 0) {
                        drillSidebar(stacked: true).frame(height: stackedHeight)
                        Divider()
                        planningSurface
                    }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: embedded ? nil : 980, minHeight: embedded ? nil : 640)
        #endif
        .navigationTitle(windowTitle)
        .toolbar { toolbar }
        #if os(iOS)
        .safeAreaInset(edge:.top,spacing:0) { if !isPad { pickerBar } }
        .toolbar(isPad ? .hidden : .automatic, for:.tabBar)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .safeAreaInset(edge:.top,spacing:0) { pickerBar }
        #endif
        .onAppear {
            #if os(macOS)
            GuidePhaseGridWindow.remember(shown)
            #endif
            #if DEBUG
            debugApplyLaunchTarget()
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
            if let which = ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_QUICK"], !which.isEmpty {
                let pick = which == "1" ? ActivityLibrary.shared.plannable.first
                    : ActivityLibrary.shared.plannable.first { $0.key == which || $0.name.localizedCaseInsensitiveContains(which) }
                if let pick { quick = .library(pick) }
            }
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_PDF"] == "1" {
                debugApplyExportRange()
                showingPDF = true
                buildPDF()
                debugWritePDF()
            }
            #endif
        }
        .onChange(of: shown) { _, now in
            #if os(macOS)
            GuidePhaseGridWindow.remember(now)
            #endif
            page = 0
            undoGrid = []
            gridNotice = ""
            selectedDrills = []
            refreshBoxes()
            refreshLists()
        }
        .onChange(of: chineseFirst) { _, _ in
            UserDefaults.standard.set(chineseFirst, forKey: "guide.phaseGrid.chineseFirst")
            if showingPDF { buildPDF() }
        }
        .onReceive(data.$cachedDrills.debounce(for:.milliseconds(500),scheduler:RunLoop.main)) { _ in
            refreshLists()
            refreshBoxes()
        }
        .onChange(of: query) { _, _ in filterPicker(catalog) }
        .onChange(of: skill) { _, _ in filterPicker(catalog) }
        .onChange(of: alphabetical) { _, _ in filterPicker(catalog) }
        .sheet(isPresented: $showingPDF) { pdfSheet }
        .sheet(isPresented: $showingGuidePages) { guidePagesSheet }
        .sheet(item: $quick) { item in
            PhaseDrillQuickView(item: item, chinese: zh, drawing: drawing(for: item)) { saved in
                rememberQuick(saved)
                quick = nil
                refreshLists()
                refreshBoxes()
            } onCancel: {
                quick = nil
            }
        }
        .fileExporter(isPresented: $saving,
                      document: GuidePhaseGridPDFFile(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)),
                      contentType: .pdf, defaultFilename: (facts?.fileStem ?? "PhasePlan") + ".pdf") { _ in }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("phaseGrid.planner")
    }

    private var windowTitle: String {
        if let program { return tr("Phase Plan · \(program.name)", "阶段计划 · \(program.name)") }
        return tr("Phase Plan · \(shown.age) \(shown.track) · Phase \(shown.phase)",
                  "阶段计划 · \(shown.age) \(shown.track)级 · 第 \(shown.phase) 阶段")
    }

    #if os(iOS)
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func tablet(_ size: CGSize) -> some View {
        let docked = size.width >= 680 && !hideDrills
        let libraryWidth = min(300,max(220,size.width * 0.225))
        let available = size.width - (docked ? libraryWidth + 1 : 0) - 24
        let columns = min(5,max(1,Int((available - 80) / 135)))
        return VStack(spacing:0) {
            if !docked && !hideDrills {
                drillSidebar(stacked:true).frame(height:min(224,max(150,size.height * 0.36)))
                Divider()
            }
            HStack(spacing:0) {
                if docked {
                    drillSidebar(stacked: false).frame(width: libraryWidth)
                    Divider()
                }
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Button {
                            hideDrills.toggle()
                        } label: {
                            Label(tr("Drills","训练库"),systemImage: size.width >= 680 ? "sidebar.left" : "rectangle.topthird.inset.filled")
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("phaseGrid.drills")
                        Button { planSettings = true } label: {
                            Label(tr("Plan","计划"),systemImage: "slider.horizontal.3").frame(minHeight: 44)
                        }
                        Button { showingGuidePages = true } label: {
                            Label(tr("Ages","年龄组"),systemImage: "map").frame(minHeight: 44)
                        }.accessibilityIdentifier("phaseGrid.ages")
                        Spacer(minLength: 0)
                        if dirty {
                            ViewThatFits(in:.horizontal) {
                                Text(tr("Unsaved","未保存")).font(.caption).fixedSize()
                                Circle().frame(width:8,height:8)
                            }.foregroundStyle(.orange).accessibilityLabel(tr("Unsaved","未保存"))
                        }
                        Button {
                            if let previous = undoGrid.popLast() {
                                draftEdits = previous
                                selectedDrills = []
                                gridNotice = ""
                                dirty = true
                                refreshBoxes()
                            }
                        } label: {
                            Image(systemName: "arrow.uturn.backward").frame(width:44,height:44)
                        }.disabled(undoGrid.isEmpty).accessibilityLabel(tr("Undo","撤销"))
                    }
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 2) {
                        VStack(alignment: .leading,spacing: 2) {
                            if let program { Text(program.name).font(.caption).foregroundStyle(.secondary) }
                            if let phase { Text(phase.purpose(chinese: zh)).font(.headline) }
                        }.lineLimit(1)
                        Spacer(minLength:0)
                        Button { page = max(0,page-1) } label: {
                            Image(systemName:"chevron.left").frame(width:44,height:44)
                        }.disabled(page == 0).accessibilityIdentifier("phaseGrid.prev")
                        Text("\(pageSessions.first ?? 1)–\(pageSessions.last ?? 1) / \(sessionTotal)")
                            .font(.subheadline.bold()).monospacedDigit().fixedSize()
                        Button { page = min(pageCount-1,page+1) } label: {
                            Image(systemName:"chevron.right").frame(width:44,height:44)
                        }.disabled(page >= pageCount-1).accessibilityIdentifier("phaseGrid.next")
                    }
                    if !gridNotice.isEmpty { Text(gridNotice).font(.caption).foregroundStyle(.orange) }
                    PhaseCanvas(boxes: boxes, sessions: pageSessions, total: sessionTotal, zh: zh,
                        age: shown.age, changeRule: changeRule,
                                tint: { PhaseGridSkill.main(for: $0, coachDrills: data.drills).planTint },
                                selection: $selectedDrills, commit: applyMotion, add: insertSidebar,
                                hover: $dropHover, inspect: { editor = $0 })
                        .id("\(shown.id)-\(page)-\(visibleColumns)")
                        .accessibilityIdentifier("phaseGrid.screen")
                }
                .padding(.horizontal,12).padding(.bottom,8)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .onChange(of: columns, initial:true) { _, n in
            let anchor = page * visibleColumns
            visibleColumns = n
            page = min(pageCount - 1,anchor / n)
        }
        .sheet(isPresented:$planSettings) { tabletSettings }
        .sheet(item:$editor) { item in
            PhaseTouchEditor(item:item, total:sessionTotal, zh:zh, commit:applyMotion)
        }
    }

    private var tabletSettings: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(tr("Age","年龄组"),selection:ageBinding) {
                        ForEach(ages,id:\.self) { Text($0).tag($0) }
                    }
                    Picker(tr("Level","级别"),selection:trackBinding) {
                        ForEach(["C","B","A"],id:\.self) { Text($0).tag($0) }
                    }
                    Picker(tr("Phase","阶段"),selection:phaseBinding) {
                        ForEach(1...phaseTotal,id:\.self) { Text(String($0)).tag($0) }
                    }
                    Picker(tr("Plan","计划"),selection:classBinding) {
                        Text(tr("Guide","指南")).tag(Optional<UUID>.none)
                        ForEach(followingClasses) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section {
                    Stepper(tr("Sessions","节数") + "   \(sessionTotal)",value:sessionsBinding,in:1...40)
                        .accessibilityIdentifier("phaseGrid.sessions")
                    Stepper(tr("Phases","阶段数") + "   \(phaseTotal)",value:phasesBinding,in:1...12)
                        .accessibilityIdentifier("phaseGrid.phases")
                    Picker(tr("PDF language","打印语言"),selection:$chineseFirst) {
                        Text("中文在前").tag(true)
                        Text("English first").tag(false)
                    }
                }
            }
            .navigationTitle(tr("Phase plan","阶段计划")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button(tr("Done","完成")) { planSettings = false } } }
        }
    }

    #endif

    private var pickerBar: some View {
        #if os(iOS)
        Group {
            if pickerBarWidth > 0 && pickerBarWidth < 700 {
                pickerPhoneRows
            } else {
                ViewThatFits(in: .horizontal) {
                    pickerControls(spacing: 12)
                    VStack(alignment: .leading, spacing: 8) {
                        pickerLeadingControls(spacing: 12)
                        pickerTrailingControls(spacing: 12)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pickerBarWidth = $0 }
        #else
        ScrollView(.horizontal, showsIndicators: false) {
            pickerControls(spacing: 16)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
        }
        .background(.bar)
        #endif
    }

    /// iPhone width: age, level and phase; then the two counts; then plan, language and Ages.
    private var pickerPhoneRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 12) {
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
            }
            HStack(alignment: .bottom, spacing: 12) {
                labeledPicker(tr("Sessions", "节数")) {
                    countStepper(value: sessionsBinding, range: 1...40, shown: sessionTotal)
                }
                .accessibilityIdentifier("phaseGrid.sessions")
                labeledPicker(tr("Phases", "阶段数")) {
                    countStepper(value: phasesBinding, range: 1...12, shown: phaseTotal)
                }
                .accessibilityIdentifier("phaseGrid.phases")
            }
            ViewThatFits(in: .horizontal) {
                pickerTrailingControls(spacing: 12)
                VStack(alignment: .leading, spacing: 8) {
                    labeledPicker(tr("Language", "语言")) {
                        Picker(tr("Language", "语言"), selection: $chineseFirst) {
                            Text("中文在前").tag(true)
                            Text("English first").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 168)
                    }
                    HStack(alignment: .bottom, spacing: 12) {
                        labeledPicker(tr("Plan", "计划")) {
                            Picker(tr("Plan", "计划"), selection: classBinding) {
                                Text(tr("Guide", "指南")).tag(Optional<UUID>.none)
                                ForEach(followingClasses) { p in
                                    Text(p.name).tag(Optional(p.id))
                                }
                            }
                            .labelsHidden()
                            .frame(minWidth: 100)
                        }
                        Button { showingGuidePages = true } label: {
                            Label(zh ? "年龄组" : "Ages", systemImage: "map")
                                .font(.callout)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("phaseGrid.ages")
                    }
                }
            }
        }
    }

    private func pickerControls(spacing: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
            pickerLeadingControls(spacing: spacing)
            pickerTrailingControls(spacing: spacing)
        }
    }

    private func pickerLeadingControls(spacing: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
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
                countStepper(value: sessionsBinding, range: 1...40, shown: sessionTotal)
            }
            .accessibilityIdentifier("phaseGrid.sessions")
            labeledPicker(tr("Phases", "阶段数")) {
                countStepper(value: phasesBinding, range: 1...12, shown: phaseTotal)
            }
            .accessibilityIdentifier("phaseGrid.phases")
        }
    }

    private func pickerTrailingControls(spacing: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
            labeledPicker(tr("Plan", "计划")) {
                Picker(tr("Plan", "计划"), selection: classBinding) {
                    Text(tr("Guide", "指南")).tag(Optional<UUID>.none)
                    ForEach(followingClasses) { p in
                        Text(p.name).tag(Optional(p.id))
                    }
                }
                .labelsHidden()
                .frame(minWidth: 100)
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
            Button { showingGuidePages = true } label: {
                Label(zh ? "年龄组" : "Ages", systemImage: "map")
                    .font(.callout)
            }
            .buttonStyle(.bordered)
            .padding(.bottom, 2)
            .help(zh ? "年龄组、级别和技能" : "Ages, levels, and skills")
            .accessibilityIdentifier("phaseGrid.ages")
        }
    }

    private func labeledPicker<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    /// The count sits against its minus and plus. A bare Stepper stretches and
    /// leaves the number behind on the left.
    private func countStepper(value: Binding<Int>, range: ClosedRange<Int>, shown: Int) -> some View {
        HStack(spacing: 6) {
            Text("\(shown)")
                .font(.callout)
                .monospacedDigit()
                .frame(minWidth: 18, alignment: .trailing)
            Stepper("", value: value, in: range)
                .labelsHidden()
        }
        .fixedSize()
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
            Button { prepareExportRange(); showingPDF = true; buildPDF() } label: {
                Label(tr("Preview PDF", "预览 PDF"), systemImage: "doc.richtext")
            }
            .help(tr("The phase plan as a PDF for coaches", "给教练看的阶段计划 PDF"))
            #if os(iOS)
            Menu {
                Button { share() } label: { Label(tr("Share PDF","分享 PDF"),systemImage:"square.and.arrow.up") }
                Button { printPDF() } label: { Label(tr("Print","打印"),systemImage:"printer") }
                Button { buildPDF(); saving = true } label: { Label(tr("Save PDF","保存 PDF"),systemImage:"square.and.arrow.down") }
            } label: { Label(tr("Export","导出"),systemImage:"square.and.arrow.up") }
            #else
            Button { prepareExportRange(); share() } label: { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
            Button { prepareExportRange(); printPDF() } label: { Label(tr("Print…", "打印…"), systemImage: "printer") }
            Button { prepareExportRange(); saving = true; buildPDF() } label: { Label(tr("Save PDF…", "保存 PDF…"), systemImage: "square.and.arrow.down") }
            #endif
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

    private func drillSidebar(stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField(tr("Search all drills","搜索全部训练"),text:$query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel(tr("Clear","清空"))
                    }
                }
                .padding(8)
                .background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8))
                if query.isEmpty {
                    pickerOptions
                } else {
                    Text(tr("Searching all ages and skills","搜索所有年龄组和技能")).font(.caption).foregroundStyle(.secondary)
                }
                if !stacked {
                    Text(tr("Drag a drill onto a session.","将训练拖到对应课次。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.padding(stacked ? 6 : 12)
            Divider()
            pickerList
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

    private func sidebarLibrary(_ a: LibraryActivity) -> some View {
        let axis = PhaseGridSkill.profile(for:a).main.first
        return sidebarRow(title:zh ? (a.nameZh ?? a.name) : a.name,
                          subtitle:zh ? a.name : (a.nameZh ?? ""),skill:axis,tint:(axis ?? .gameIQ).planTint)
            .onDrag { NSItemProvider(object:PhaseGridDrag.library(a.key) as NSString) }
            .onTapGesture { quick = .library(a) }
            .accessibilityAddTraits(.isButton)
    }

    private func sidebarOwn(_ d: DrillItem) -> some View {
        let axis = d.attributes.main.first
        return sidebarRow(title:zh ? (d.chineseDrillName ?? d.name) : d.name,subtitle:zh ? d.name : (d.chineseDrillName ?? tr("Personal","个人")),skill:axis,tint:(axis ?? .gameIQ).planTint)
            .onDrag { NSItemProvider(object:PhaseGridDrag.own(d.id) as NSString) }
            .onTapGesture { quick = .own(d) }
            .accessibilityAddTraits(.isButton)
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
        let goals = Set(phase.map { Guide.shared.rungs(in:$0).map(\.id) } ?? [])
        let stored = Dictionary(data.drills.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        var rows: [PhasePickerRow] = []
        for original in ActivityLibrary.shared.plannable {
            let record = stored[original.id]
            var a = original.applying(pendingLibrary[original.key] ?? record?.libraryEdit)
            if a.nameZh?.isEmpty != false { a.nameZh = record?.chineseDrillName }
            let ages = (a.suits ?? []).isEmpty ? [a.age.rawValue] : (a.suits ?? [])
            let rungs = a.rungs ?? []
            let match = PhasePickerMatch.rank(age:shown.age,track:shown.track,ages:ages,phase:goals,
                rungs:rungs,level:nil,preference:record?.preference ?? .normal,favorite:record?.isFavorite ?? false,zh:zh)
            let names = [a.name,a.nameZh ?? "",a.fibaNameZh ?? ""].map(PhasePickerMatch.folded)
            var fields = names + ages + rungs
            fields += [a.type.rawValue,a.howItRuns,a.howItRunsZh ?? "",a.group ?? ""]
            fields += a.steps ?? []
            fields += a.stepsZh ?? []
            rows.append(.init(id:"lib:"+a.key,source:.library(a),names:names,
                text:PhasePickerMatch.folded(fields.joined(separator:" ")),match:match,profile:PhaseGridSkill.profile(for:a)))
        }
        for original in data.drills where !original.isLibraryDrill && !original.isHiddenFromLibrary && original.guideCheck == nil && original.trackedShooting == nil {
            let d = pendingOwn[original.id] ?? original
            let tags = d.tags.filter { !$0.hasPrefix(DrillChinese.prefix) && !$0.hasPrefix("libedit:") && !$0.hasPrefix("track:") }
            let ages = PhasePickerMatch.ageTags(tags)
            let match = PhasePickerMatch.rank(age:shown.age,track:shown.track,ages:ages,phase:goals,
                rungs:[],level:d.difficulty.level,preference:d.preference,favorite:d.isFavorite,zh:zh)
            let chinese = d.chineseDrillName ?? ""
            let fields = [d.name,chinese,d.description,d.category.rawValue,d.difficulty.rawValue] + d.instructions + tags + ages
            rows.append(.init(id:"own:"+d.id.uuidString,source:.personal(d),names:[PhasePickerMatch.folded(d.name),PhasePickerMatch.folded(chinese)],
                text:PhasePickerMatch.folded(fields.joined(separator:" ")),match:match,profile:d.attributes))
        }
        catalog = rows
        filterPicker(rows)
    }

    private func filterPicker(_ rows:[PhasePickerRow]) {
        let q = PhasePickerMatch.folded(query.trimmingCharacters(in:.whitespacesAndNewlines))
        var matches: [PhasePickerRow] = []
        for var row in rows {
            if q.isEmpty, let skill, row.profile[skill] < 2 { continue }
            row.relevance = PhasePickerMatch.search(q,names:row.names,text:row.text)
            if row.relevance > 0 { matches.append(row) }
        }
        matches.sort { a,b in
            if a.relevance != b.relevance { return a.relevance > b.relevance }
            if !q.isEmpty && a.match.score != b.match.score { return a.match.score > b.match.score }
            let first = a.names.first ?? ""
            let second = b.names.first ?? ""
            return first == second ? a.id < b.id : first < second
        }
        let best = matches.filter { $0.match.score > 0 }.sorted {
            if $0.match.score != $1.match.score { return $0.match.score > $1.match.score }
            return $0.id < $1.id
        }
        let picks = q.isEmpty && !alphabetical ? Array(best.prefix(8)) : []
        suggestions = picks
        let ids = Set(picks.map(\.id))
        remaining = matches.filter { !ids.contains($0.id) }
    }

    @ViewBuilder private func pickerRow(_ row:PhasePickerRow) -> some View {
        switch row.source {
        case .library(let a): sidebarLibrary(a)
        case .personal(let d): sidebarOwn(d)
        }
    }

    private var pickerOptions: some View {
        HStack(spacing:6) {
            Menu {
                Button(tr("All skills","全部技能")) { skill = nil }
                ForEach(DrillAttribute.allCases) { axis in
                    Button(axis.title(chinese:zh)) { skill = axis }
                }
            } label: {
                Label(skill?.title(chinese:zh) ?? tr("All skills","全部技能"), systemImage:"line.3.horizontal.decrease.circle")
                    .lineLimit(1)
            }
            Spacer(minLength:0)
            Button { alphabetical.toggle() } label: {
                Text(alphabetical ? tr("Suggested","推荐") : tr("All A–Z","全部 A–Z")).fixedSize()
            }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
        }.font(.caption.weight(.semibold))
    }

    private var pickerList: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:6) {
                if !suggestions.isEmpty {
                    Text(tr("Suggested","推荐") + " · \(shown.age) \(shown.track) · " + (zh ? "第 \(shown.phase) 阶段" : "Phase \(shown.phase)"))
                        .font(.caption.bold()).foregroundStyle(.secondary)
                    ForEach(suggestions) { row in
                        VStack(alignment:.leading,spacing:2) {
                            Text(row.match.reason).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                            pickerRow(row)
                        }
                    }
                }
                if !remaining.isEmpty {
                    Text((!query.isEmpty ? tr("Results","搜索结果") : suggestions.isEmpty ? tr("All drills","全部训练") : tr("More drills","其他训练")) + " · \(remaining.count)")
                        .font(.caption.bold()).foregroundStyle(.secondary)
                    ForEach(remaining) { row in pickerRow(row) }
                } else if suggestions.isEmpty {
                    Button(tr("No matches · Reset","未找到训练 · 重置")) { query = ""; skill = nil }
                }
            }
            .padding(.horizontal,10).padding(.vertical,10)
        }
        .id("\(shown.id)|\(query)|\(skill?.rawValue ?? "")|\(alphabetical)")
    }

    // MARK: Grid

    private var planningSurface: some View {
        VStack(alignment: .leading, spacing: {
            #if os(iOS)
            8
            #else
            16
            #endif
        }()) {
            header
            pager
            #if os(macOS)
            HStack {
                Text(gridNotice.isEmpty ? tr("Double-click for details · ⌘-click or drag on empty space to select · Drag edges to resize", "双击查看详情 · 按住 ⌘ 点选或在空白处框选 · 拖动边缘调整课次") : gridNotice)
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !selectedDrills.isEmpty {
                    Button(action: deleteSelectedDrills) {
                        Label(tr("Remove (\(selectedDrills.count))", "移除（\(selectedDrills.count)）"), systemImage: "trash")
                    }
                    .help(tr("Remove selected drills from all sessions in their spans", "移除所选训练涵盖的全部课次安排"))
                }
                Button {
                    if let previous = undoGrid.popLast() {
                        draftEdits = previous
                        selectedDrills = []
                        gridNotice = ""
                        dirty = true
                        refreshBoxes()
                    }
                } label: { Label(tr("Undo", "撤销"), systemImage: "arrow.uturn.backward") }
                .disabled(undoGrid.isEmpty)
            }
            PhaseCanvas(boxes: boxes, sessions: pageSessions, total: sessionTotal, zh: zh,
                        age: shown.age, changeRule: changeRule,
                        tint: { PhaseGridSkill.main(for: $0, coachDrills: data.drills).planTint },
                        selection: $selectedDrills, commit: applyMotion, add: insertSidebar, hover: $dropHover, showDetails: showDetails, removeSelection: deleteSelectedDrills)
                .id(shown.id + String(page))
                .onChange(of: page) { _, _ in selectedDrills = [] }
            #else
            GeometryReader { geo in
                let cols = CGFloat(max(pageSessions.count, 1))
                #if os(iOS)
                let label: CGFloat = 96
                let fitted = (geo.size.width - label) / cols
                let width = max(1, fitted)
                grid(columnWidth: width, height: geo.size.height, labelWidth: label)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .clipped()
                    .onAppear { columnWidth = width }
                    .onChange(of: width) { _, now in columnWidth = now }
                #endif
            }
            #endif
        }
        #if os(iOS)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        #else
        .padding(22)
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("phaseGrid.screen")
    }

    private func cellHorizontalPadding(_ columnWidth: CGFloat) -> CGFloat {
        #if os(iOS)
        columnWidth < 120 ? 4 : 10
        #else
        10
        #endif
    }

    private func chipTitleFont(_ columnWidth: CGFloat) -> Font {
        #if os(iOS)
        columnWidth < 110 ? .caption.weight(.medium) : .callout.weight(.medium)
        #else
        .callout.weight(.medium)
        #endif
    }

    private var chipTitleLineLimit: Int? {
        #if os(iOS)
        nil
        #else
        3
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(zh ? "\(shown.age) \(shown.track)级 · 第 \(shown.phase) 阶段"
                    : "\(shown.age) · Level \(shown.track) · Phase \(shown.phase)")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if let phase {
                #if os(iOS)
                Text(phase.purpose(chinese: zh)).font(.headline.weight(.bold))
                #else
                Text(phase.purpose(chinese: zh)).font(.title3.weight(.bold))
                #endif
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

    private func grid(columnWidth: CGFloat, height: CGFloat, labelWidth: CGFloat = 108) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: labelWidth)
                ForEach(pageSessions, id: \.self) { n in
                    Text(zh ? "第 \(n) 节" : "Session \(n)")
                        .font(.caption.weight(.bold))
                        .frame(width: columnWidth)
                        .padding(.vertical, {
                            #if os(iOS)
                            6
                            #else
                            8
                            #endif
                        }())
                }
            }
            ForEach(GuidePhaseGrid.stages, id: \.self) { stage in
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(GuidePhaseGrid.stageTitle(stage, chinese: zh)).font(.callout.weight(.semibold))
                        Text(zh ? "\(GuidePhaseGrid.stageMinutes(stage)) 分钟" : "\(GuidePhaseGrid.stageMinutes(stage)) min")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(width: labelWidth, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, {
                        #if os(iOS)
                        8
                        #else
                        14
                        #endif
                    }())
                    ForEach(pageSessions, id: \.self) { session in
                        cell(session: session, stage: stage, columnWidth: columnWidth)
                            // A stretching chip grows across the next column.
                            // Later cells are drawn on top, so the start cell
                            // has to rise or the growing bar disappears under them.
                            .zIndex(stretchPreview?.stage == stage && stretchPreview?.session == session ? 4 : 0)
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

    /// Drills of this session. Order stays put while a drag is in progress;
    /// the dragged chip follows the finger and the others slide to make room.
    private func shownDrills(session: Int, stage: String) -> [GuidePhaseGrid.Drill] {
        GuidePhaseGrid.box(boxes, session: session, stage: stage)?.drills ?? []
    }

    private func chipHeightKey(_ drill: GuidePhaseGrid.Drill, stage: String) -> String {
        stage + "|" + drill.id
    }

    private func chipFrameKey(_ drill: GuidePhaseGrid.Drill, stage: String, session: Int) -> String {
        "\(session)|" + chipHeightKey(drill, stage: stage)
    }

    private func chipHeight(_ drill: GuidePhaseGrid.Drill, stage: String) -> CGFloat {
        if let height = chipHeights[chipHeightKey(drill, stage: stage)] { return height }
        if let frame = chipFrames.first(where: { $0.key.hasSuffix(chipHeightKey(drill, stage: stage)) })?.value {
            return frame.height
        }
        return 52
    }

    /// Where the dragged chip would land, from the finger and the measured rows.
    /// A small margin keeps the landing slot from flipping back and forth when
    /// the finger sits on the boundary between two rows.
    private func reorderTarget(origin: Int, translation: CGFloat, drills: [GuidePhaseGrid.Drill], stage: String,
                               current: Int) -> Int {
        guard !drills.isEmpty else { return 0 }
        let spacing: CGFloat = 8
        let heights = drills.map { drawnLaneHeight($0, stage: stage) }
        var centers: [CGFloat] = []
        var y: CGFloat = 0
        for height in heights {
            centers.append(y + height / 2)
            y += height + spacing
        }
        let start = min(max(0, origin), centers.count - 1)
        let finger = centers[start] + translation
        var best = start
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (index, center) in centers.enumerated() {
            let distance = abs(center - finger)
            if distance < bestDistance {
                bestDistance = distance
                best = index
            }
        }
        let held = min(max(0, current), centers.count - 1)
        if best != held, abs(centers[best] - finger) + 10 >= abs(centers[held] - finger) {
            return held
        }
        return best
    }

    private func reorderOffset(drill: GuidePhaseGrid.Drill, stage: String, session: Int, index: Int,
                               drills: [GuidePhaseGrid.Drill]) -> CGFloat {
        guard let reorderPreview, reorderPreview.stage == stage, reorderPreview.session == session else { return 0 }
        if reorderPreview.drillId == drill.id { return reorderPreview.offset }
        guard let dragged = drills.first(where: { $0.id == reorderPreview.drillId }) else { return 0 }
        let origin = reorderPreview.origin
        let stride = drawnLaneHeight(dragged, stage: stage) + 8
        let shift = reorderPreview.offset
        // Neighbors slide with the finger, so the dragged chip does not sit on
        // top of the row it is passing.
        if origin > index, shift < 0 {
            let passed = CGFloat(origin - index - 1) * stride
            // The dragged chip and this row move toward each other, so the row
            // has to travel farther than the finger or the two titles overlap.
            let opened = -shift - passed + drawnLaneHeight(drill, stage: stage) * min(1, max(0, -shift - passed) / max(stride, 1))
            return min(stride, max(0, opened))
        }
        if origin < index, shift > 0 {
            let passed = CGFloat(index - origin - 1) * stride
            let opened = shift - passed + drawnLaneHeight(drill, stage: stage) * min(1, max(0, shift - passed) / max(stride, 1))
            return -min(stride, max(0, opened))
        }
        return 0
    }

    /// The sessions of this phase. Lanes are decided for the whole phase, so a
    /// chip keeps its lane when the page turns.
    private var phaseSessions: [Int] { Array(1...max(sessionTotal, 1)) }

    /// How far this chip may stretch before its lane is taken.
    private func stretchLimit(drill: GuidePhaseGrid.Drill, stage: String) -> (start: Int, end: Int) {
        GuidePhaseGrid.allowedStretch(boxes: boxes, stage: stage, drill: drill,
                                      start: 1, end: sessionTotal, sessions: phaseSessions)
    }

    private func chipRestWidth(drill: GuidePhaseGrid.Drill, columnWidth: CGFloat) -> CGFloat {
        let pageFirst = pageSessions.first ?? drill.spanStart
        let pageLast = pageSessions.last ?? drill.spanEnd
        let visibleStart = max(drill.spanStart, pageFirst)
        let visibleEnd = min(drill.spanEnd, pageLast)
        let columns = max(1, visibleEnd - visibleStart + 1)
        if drill.spans { return columnWidth * CGFloat(columns) - 16 }
        return max(44, columnWidth - cellHorizontalPadding(columnWidth) * 2)
    }

    /// Live width and horizontal shift while a handle is dragged. Span snaps on release.
    private func stretchLayout(drill: GuidePhaseGrid.Drill, stage: String, columnWidth: CGFloat) -> (width: CGFloat?, shift: CGFloat) {
        let rest = chipRestWidth(drill: drill, columnWidth: columnWidth)
        guard let stretchPreview, stretchPreview.drillId == drill.id, stretchPreview.stage == stage,
              stretchPreview.session == drill.spanStart else {
            return (drill.spans ? rest : nil, 0)
        }
        let pageFirst = pageSessions.first ?? drill.spanStart
        let pageLast = pageSessions.last ?? drill.spanEnd
        let visibleStart = max(drill.spanStart, pageFirst)
        let visibleEnd = min(drill.spanEnd, pageLast)
        let columns = max(1, visibleEnd - visibleStart + 1)
        let minWidth = max(44, columnWidth - cellHorizontalPadding(columnWidth) * 2)
        let limit = stretchLimit(drill: drill, stage: stage)
        if stretchPreview.leading {
            let grow = CGFloat(max(0, drill.spanStart - limit.start)) * columnWidth
            let shrink = CGFloat(max(0, columns - 1)) * columnWidth
            let delta = min(max(-stretchPreview.translation, -shrink), grow)
            return (max(minWidth, rest + delta), -delta)
        } else {
            let grow = CGFloat(max(0, limit.end - drill.spanEnd)) * columnWidth
            let shrink = CGFloat(max(0, columns - 1)) * columnWidth
            let delta = min(max(stretchPreview.translation, -shrink), grow)
            return (max(minWidth, rest + delta), 0)
        }
    }

    private func snappedStretch(origin: GuidePhaseGrid.Drill, stage: String, leading: Bool, translation: CGFloat) -> (start: Int, end: Int) {
        let steps = Int((translation / max(columnWidth, 1)).rounded())
        var start = origin.spanStart
        var end = origin.spanEnd
        if leading {
            start = min(max(1, origin.spanStart + steps), origin.spanEnd)
        } else {
            end = min(max(origin.spanStart, origin.spanEnd + steps), sessionTotal)
        }
        return GuidePhaseGrid.allowedStretch(boxes: boxes, stage: stage, drill: origin,
                                             start: start, end: end, sessions: phaseSessions)
    }

    private func lanePlaces(stage: String) -> [GuidePhaseGrid.LanePlace] {
        GuidePhaseGrid.lanePlaces(boxes: boxes, stage: stage, sessions: phaseSessions)
            .filter { place in pageSessions.contains { place.spanStart <= $0 && $0 <= place.spanEnd } }
    }

    private func drawnLaneHeight(_ drill: GuidePhaseGrid.Drill, stage: String) -> CGFloat {
        let lane = lanePlaces(stage: stage).first { $0.key == GuidePhaseGrid.laneKey(drill) }?.lane ?? 0
        return laneHeight(lane, stage: stage)
    }

    private func laneHeight(_ lane: Int, stage: String) -> CGFloat {
        let places = lanePlaces(stage: stage).filter { $0.lane == lane }
        let heights = places.compactMap { place -> CGFloat? in
            guard let drill = drill(for: place, stage: stage) else { return nil }
            return chipHeight(drill, stage: stage)
        }
        return max(heights.max() ?? 52, 36)
    }

    private func drill(for place: GuidePhaseGrid.LanePlace, stage: String) -> GuidePhaseGrid.Drill? {
        for session in pageSessions {
            if let drill = GuidePhaseGrid.box(boxes, session: session, stage: stage)?.drills.first(where: {
                GuidePhaseGrid.laneKey($0) == place.key
            }) {
                return drill
            }
        }
        return nil
    }

    /// Chips drawn in this session, top to bottom, in lane order.
    private func drawnDrills(session: Int, stage: String) -> [GuidePhaseGrid.Drill] {
        let pageFirst = pageSessions.first ?? session
        return lanePlaces(stage: stage)
            .filter { place in
                let visibleStart = max(place.spanStart, pageFirst)
                return visibleStart == session
            }
            .sorted { $0.lane < $1.lane }
            .compactMap { drill(for: $0, stage: stage) }
    }

    private func cell(session: Int, stage: String, columnWidth: CGFloat) -> some View {
        let box = GuidePhaseGrid.box(boxes, session: session, stage: stage)
        let places = lanePlaces(stage: stage)
        let laneCount = (places.map(\.lane).max() ?? -1) + 1
        let local = drawnDrills(session: session, stage: stage)
        let pageFirst = pageSessions.first ?? session
        return VStack(alignment: .leading, spacing: 8) {
            if stage != "game", let box, box.stillToFill, local.isEmpty, places.allSatisfy({ !($0.spanStart <= session && session <= $0.spanEnd) }) {
                Text(zh ? "待填写" : "Still to fill").font(.caption).foregroundStyle(.orange)
            }
            ForEach(0..<laneCount, id: \.self) { lane in
                let height = laneHeight(lane, stage: stage)
                if let place = places.first(where: { $0.lane == lane && $0.spanStart <= session && session <= $0.spanEnd }),
                   let drill = drill(for: place, stage: stage) {
                    let visibleStart = max(drill.spanStart, pageFirst)
                    if visibleStart == session {
                        let index = local.firstIndex(where: { $0.id == drill.id }) ?? 0
                        let dragging = reorderPreview?.drillId == drill.id && reorderPreview?.stage == stage && reorderPreview?.session == session
                        let stretching = stretchPreview?.drillId == drill.id && stretchPreview?.stage == stage && stretchPreview?.session == drill.spanStart
                        drillChip(drill, stage: stage, session: session, columnWidth: columnWidth, index: index, drills: local)
                            .frame(height: height, alignment: .top)
                            .zIndex(dragging ? 20 : (stretching || drill.spans ? 2 : 0))
                            .transaction { transaction in
                                if reorderPreview != nil || stretchPreview != nil {
                                    transaction.disablesAnimations = true
                                    transaction.animation = nil
                                }
                            }
                    } else {
                        // The spanning chip is drawn in its first column. Later
                        // columns keep the same lane, and the last one carries the end handle.
                        incomingSpanSlot(drill, stage: stage, session: session, height: height)
                    }
                } else {
                    Color.clear.frame(height: height)
                }
            }
            if stage == "game" {
                PhaseGameRules(age: shown.age, session: session, total: sessionTotal,
                               rules: box?.rules ?? [], change: changeRule)
            }
            if box?.handChanged == true {
                Text(zh ? "课上已改" : "Changed").font(.caption2).foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, cellHorizontalPadding(columnWidth))
        .padding(.vertical, {
            #if os(iOS)
            8
            #else
            12
            #endif
        }())
        .frame(width: columnWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        // The handle sits on the chip edge, and a drag that starts there often
        // never reaches the chip. The cell sees that touch, so the stretch
        // starts here when the finger lands in a handle zone.
        .simultaneousGesture(cellHandleGesture(session: session, stage: stage))
        .onTapGesture { selectedDrills = [] }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let box else { return false }
            guard let drill = PhaseGridDrag.parse(raw) else { return false }
            place(drill, onto: box, add: true)
            return true
        }
        .accessibilityIdentifier("phaseGrid.box.\(session).\(stage)")
    }

    private func drillChip(_ drill: GuidePhaseGrid.Drill, stage: String, session: Int, columnWidth: CGFloat, index: Int,
                           drills: [GuidePhaseGrid.Drill]) -> some View {
        let axis = PhaseGridSkill.main(for: drill, coachDrills: data.drills)
        let tint = axis.planTint
        let stretch = stretchLayout(drill: drill, stage: stage, columnWidth: columnWidth)
        let chosen = selectedDrills.contains(.init(drillId: drill.id, stage: stage, session: drill.spanStart))
        let dragging = reorderPreview?.drillId == drill.id && reorderPreview?.stage == stage && reorderPreview?.session == session
        let stretching = stretchPreview?.drillId == drill.id && stretchPreview?.stage == stage && stretchPreview?.session == drill.spanStart
        let restWidth = drill.spans ? chipRestWidth(drill: drill, columnWidth: columnWidth) : nil
        let lifted = dragging || stretching
        // Gestures stay on a resting layer that never moves, resizes, or fades.
        // Hiding that layer cancelled the handle drag, and moving it made the
        // chip shake under the finger.
        return ZStack(alignment: .topLeading) {
            if lifted {
                chipFace(drill, stage: stage, session: session, columnWidth: columnWidth, index: index, drills: drills,
                         tint: tint, chosen: true, width: stretching ? stretch.width : restWidth,
                         handles: false, solid: true)
                    .offset(x: stretching ? stretch.shift : 0,
                            y: dragging ? (reorderPreview?.offset ?? 0) : 0)
                    .allowsHitTesting(false)
            }
            chipFace(drill, stage: stage, session: session, columnWidth: columnWidth, index: index, drills: drills,
                     tint: tint, chosen: chosen, width: restWidth, handles: true, solid: false)
                .opacity(lifted ? 0 : 1)
                .accessibilityHidden(lifted)
        }
        .offset(y: dragging ? 0 : reorderOffset(drill: drill, stage: stage, session: session, index: index, drills: drills))
        .transaction { transaction in
            // Neighbors have to slide on the same frame as the finger.
            // An implicit animation lets the dragged chip cover them.
            if reorderPreview != nil || stretchPreview != nil {
                transaction.disablesAnimations = true
                transaction.animation = nil
            }
        }
        .help(tr("Click to select. Drag the edges to cover more sessions. Drag the drill to reorder it.",
                 "点一下选中。拖左右边跨更多课。拖这项训练可以换顺序。"))
    }

    private func chipFace(_ drill: GuidePhaseGrid.Drill, stage: String, session: Int, columnWidth: CGFloat,
                          index: Int, drills: [GuidePhaseGrid.Drill], tint: Color, chosen: Bool,
                          width: CGFloat?, handles: Bool, solid: Bool) -> some View {
        HStack(spacing: 0) {
            if handles {
                stretchHandle(drill: drill, stage: stage, session: session, leading: true, tint: tint)
            } else {
                stretchGlyph(tint: tint)
            }
            chipTitle(drill, stageTint: tint, columnWidth: columnWidth)
            if handles && !(drill.spans && drill.spanEnd > session) {
                stretchHandle(drill: drill, stage: stage, session: session, leading: false, tint: tint)
            } else {
                stretchGlyph(tint: tint)
            }
        }
        .contentShape(Rectangle())
        // One drag on the resting chip. The outer edge stretches; the middle
        // reorders. A gesture that lived only on the 22 pt handle never started.
        .highPriorityGesture(chipGesture(drill: drill, stage: stage, session: session, index: index, drills: drills,
                                         columnWidth: columnWidth, width: width),
                             including: handles ? .all : .none)
        .frame(width: width, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(chipCardFill)
                .opacity(solid ? 1 : 0)
            // The lifted chip has to hide the row it is passing. The card fill
            // alone still lets the neighbor's title show through.
            if solid {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(chipSolidFill)
            }
        }
        .background(tint.opacity(chosen ? 0.24 : 0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(tint.opacity(chosen ? 0.85 : 0.28), lineWidth: chosen ? 2 : 1))
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            // Only the resting face stays put. The lifted copy moves with the finger.
            guard handles else { return }
            let sizeKey = chipHeightKey(drill, stage: stage)
            if chipHeights[sizeKey] != frame.height { chipHeights[sizeKey] = frame.height }
            let frameKey = chipFrameKey(drill, stage: stage, session: session)
            if chipFrames[frameKey] != frame { chipFrames[frameKey] = frame }
        }
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            guard handles else { return }
            selectedDrills = [.init(drillId: drill.id, stage: stage, session: drill.spanStart)]
        }
        .contextMenu {
            if handles {
                Button(tr("Delete", "删除"), role: .destructive) {
                    delete(drill, stage: stage)
                }
            }
        }
    }

    private func chipTitle(_ drill: GuidePhaseGrid.Drill, stageTint: Color, columnWidth: CGFloat) -> some View {
        let skill = PhaseGridSkill.main(for: drill, coachDrills: data.drills).short(chinese: zh)
        return VStack(alignment: .leading, spacing: 3) {
            Text(drill.title(chinese: zh))
                .font(chipTitleFont(columnWidth))
                .lineLimit(chipTitleLineLimit)
                .fixedSize(horizontal: false, vertical: true)
            Text(skill)
                .font(.caption.weight(.semibold))
                .foregroundStyle(stageTint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, chipTitlePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chipTitlePadding: CGFloat {
        #if os(iOS)
        6
        #else
        8
        #endif
    }

    private var chipCardFill: Color {
        #if os(iOS)
        Color(.secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    private var chipSolidFill: Color {
        #if os(iOS)
        Color(.systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// Slot under a chip that started in an earlier session. The last covered
    /// session carries the trailing handle, because the chip's own handle is
    /// drawn outside its column and the later cell takes the touch.
    private func incomingSpanSlot(_ drill: GuidePhaseGrid.Drill, stage: String, session: Int, height: CGFloat) -> some View {
        let pageLast = pageSessions.last ?? session
        let endsHere = drill.spanEnd == session || (drill.spanEnd > pageLast && session == pageLast)
        let tint = PhaseGridSkill.main(for: drill, coachDrills: data.drills).planTint
        return ZStack(alignment: .topTrailing) {
            Color.clear
            if endsHere {
                Color.clear
                    .frame(width: 36, height: chipHeight(drill, stage: stage))
                    .contentShape(Rectangle())
                    .overlay(alignment: .trailing) {
                        stretchHandle(drill: drill, stage: stage, session: drill.spanStart, leading: false, tint: tint)
                    }
                    .highPriorityGesture(stretchDrag(drill: drill, stage: stage, leading: false))
            }
        }
        .frame(height: height, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .allowsHitTesting(endsHere)
        .accessibilityHidden(!endsHere)
        .id("span-\(drill.id)-\(session)")
    }

    private func stretchGlyph(tint: Color) -> some View {
        Capsule()
            .fill(tint.opacity(0.55))
            .frame(width: 4, height: 18)
            .padding(.horizontal, 8)
            .accessibilityHidden(true)
    }

    private func stretchHandle(drill: GuidePhaseGrid.Drill, stage: String, session: Int, leading: Bool, tint: Color) -> some View {
        Capsule()
            .fill(tint.opacity(0.55))
            .frame(width: 4, height: 18)
            .padding(.horizontal, 8)
            .frame(width: 22, height: 36)
            .contentShape(Rectangle())
            // The handle is only a picture. The chip under it owns the drag,
            // because a gesture that lived only on this 22 pt handle never started.
            .allowsHitTesting(false)
            .help(leading ? tr("Drag to start earlier or later", "拖动，让这项训练提早或推迟开始")
                          : tr("Drag to cover later sessions", "拖动，让这项训练跨到后面的课"))
            .accessibilityIdentifier(leading ? "phaseGrid.stretch.leading" : "phaseGrid.stretch.trailing")
            .accessibilityLabel(leading ? tr("Start handle", "开始边") : tr("End handle", "结束边"))
    }

    /// One drag on the resting chip: the outer 28 pt stretches, the middle reorders.
    /// Local space is stable because this resting face does not move or resize.
    private func chipGesture(drill: GuidePhaseGrid.Drill, stage: String, session: Int, index: Int,
                             drills: [GuidePhaseGrid.Drill], columnWidth: CGFloat, width: CGFloat?) -> some Gesture {
        let endsHere = !(drill.spans && drill.spanEnd > session)
        let edge: CGFloat = 32
        return DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                if let stretchPreview, stretchPreview.drillId == drill.id, stretchPreview.stage == stage {
                    updateStretch(drill: drill, stage: stage, leading: stretchPreview.leading,
                                  translation: value.translation.width)
                    return
                }
                if reorderPreview?.drillId == drill.id, reorderPreview?.session == session, reorderPreview?.stage == stage {
                    updateReorder(drill: drill, stage: stage, session: session, index: index, drills: drills,
                                  translation: value.translation.height)
                    return
                }
                let frame = chipFrames[chipFrameKey(drill, stage: stage, session: session)]
                let chipWidth = frame?.width ?? width ?? max(44, columnWidth - cellHorizontalPadding(columnWidth) * 2)
                let localX = frame.map { value.startLocation.x - $0.minX } ?? value.startLocation.x
                if localX <= edge {
                    updateStretch(drill: drill, stage: stage, leading: true, translation: value.translation.width)
                } else if endsHere, localX >= chipWidth - edge {
                    updateStretch(drill: drill, stage: stage, leading: false, translation: value.translation.width)
                } else {
                    updateReorder(drill: drill, stage: stage, session: session, index: index, drills: drills,
                                  translation: value.translation.height)
                }
            }
            .onEnded { _ in
                if stretchPreview != nil { finishStretch() }
                else if reorderPreview != nil { finishReorder() }
            }
    }

    private func cellHandleGesture(session: Int, stage: String) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                if let preview = stretchPreview, preview.stage == stage {
                    guard let drill = stretchDrill(preview) else { return }
                    updateStretch(drill: drill, stage: stage, leading: preview.leading,
                                  translation: value.translation.width)
                    return
                }
                let hit = handleHit(at: value.startLocation, session: session, stage: stage)
                guard stretchPreview == nil, reorderPreview == nil, let hit else { return }
                updateStretch(drill: hit.drill, stage: stage, leading: hit.leading,
                              translation: value.translation.width)
            }
            .onEnded { _ in
                if stretchPreview?.stage == stage { finishStretch() }
            }
    }

    private func stretchDrill(_ preview: PhaseStretchPreview) -> GuidePhaseGrid.Drill? {
        GuidePhaseGrid.box(boxes, session: preview.session, stage: preview.stage)?
            .drills.first { $0.id == preview.drillId }
    }

    /// A touch in the leading or trailing handle zone of a chip drawn in this cell.
    private func handleHit(at point: CGPoint, session: Int, stage: String) -> (drill: GuidePhaseGrid.Drill, leading: Bool)? {
        let zone: CGFloat = 36
        let pageLast = pageSessions.last ?? session
        for drill in shownDrills(session: session, stage: stage) {
            guard let frame = chipFrames[chipFrameKey(drill, stage: stage, session: drill.spanStart)] else { continue }
            guard point.y >= frame.minY - 6, point.y <= frame.maxY + 6 else { continue }
            if drill.spanStart == session, point.x >= frame.minX - 8, point.x <= frame.minX + zone {
                return (drill, true)
            }
            let endsHere = drill.spanEnd == session || (drill.spanEnd > pageLast && session == pageLast)
            if endsHere, point.x <= frame.maxX + 8, point.x >= frame.maxX - zone {
                return (drill, false)
            }
        }
        return nil
    }

    private func stretchDrag(drill: GuidePhaseGrid.Drill, stage: String, leading: Bool) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                updateStretch(drill: drill, stage: stage, leading: leading, translation: value.translation.width)
            }
            .onEnded { _ in finishStretch() }
    }

    private func withoutDragAnimation(_ update: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        transaction.animation = nil
        withTransaction(transaction, update)
    }

    private func updateStretch(drill: GuidePhaseGrid.Drill, stage: String, leading: Bool, translation: CGFloat) {
        let origin = stretchOrigin ?? originalDrill(drill, stage: stage)
        withoutDragAnimation {
            if stretchOrigin == nil { stretchOrigin = origin }
            stretchPreview = PhaseStretchPreview(drillId: origin.id, stage: stage, session: origin.spanStart,
                                                 leading: leading, translation: translation)
        }
    }

    private func finishStretch() {
        withoutDragAnimation {
            guard let origin = stretchOrigin, let preview = stretchPreview else {
                stretchPreview = nil
                stretchOrigin = nil
                return
            }
            let snapped = snappedStretch(origin: origin, stage: preview.stage, leading: preview.leading, translation: preview.translation)
            if snapped.start != origin.spanStart || snapped.end != origin.spanEnd {
                stretch(origin, stage: preview.stage, from: snapped.start, through: snapped.end)
            }
            stretchPreview = nil
            stretchOrigin = nil
        }
    }

    private func updateReorder(drill: GuidePhaseGrid.Drill, stage: String, session: Int, index: Int,
                               drills: [GuidePhaseGrid.Drill], translation: CGFloat) {
        let same = reorderPreview?.drillId == drill.id && reorderPreview?.session == session && reorderPreview?.stage == stage
        let origin = same ? (reorderPreview?.origin ?? index) : index
        let current = same ? (reorderPreview?.index ?? origin) : origin
        let target = reorderTarget(origin: origin, translation: translation, drills: drills, stage: stage, current: current)
        withoutDragAnimation {
            reorderPreview = PhaseReorderPreview(drillId: drill.id, stage: stage, session: session,
                                                 origin: origin, index: target, offset: translation)
        }
    }

    private func finishReorder() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            guard let reorderPreview,
                  let box = GuidePhaseGrid.box(boxes, session: reorderPreview.session, stage: reorderPreview.stage) else {
                self.reorderPreview = nil
                return
            }
            commitReorder(reorderPreview, in: box)
            self.reorderPreview = nil
        }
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
        undoGrid = []
        gridNotice = ""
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
        let byID = Dictionary(data.drills.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        var updated = boxes
        for i in updated.indices {
            for j in updated[i].drills.indices {
                let item = updated[i].drills[j]
                guard item.nameZh?.isEmpty != false,let id = item.drillId,let source = byID[id],source.name == item.name else { continue }
                updated[i].drills[j].nameZh = source.chineseDrillName
            }
        }
        boxes = updated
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

    private func insertSidebar(_ raw: String, _ n: Int, _ stage: String) {
        guard var item = PhaseGridDrag.parse(raw) else { return }
        if let key = item.libraryKey, let edit = pendingLibrary[key] ?? data.drills.first(where: { $0.id == item.drillId })?.libraryEdit {
            if let name = edit.name { item.name = name }
            if let nameZh = edit.nameZh { item.nameZh = nameZh }
        } else if let id = item.drillId, let personal = pendingOwn[id] { item.name = personal.name }
        let d = GuidePhaseGrid.Drill(name: item.name, nameZh: item.nameZh, drillId: item.drillId, libraryKey: item.libraryKey, spanStart: n, spanEnd: n)
        applyMotion(.init(source: "", drill: d, stage: stage, start: n, end: n))
    }

    private func changeRule(_ sessions: ClosedRange<Int>, _ change: PhaseRuleChange) {
        var edits: [String: GuidePhaseGridReplacement] = [:]
        for n in sessions {
            guard GuidePhaseGrid.box(boxes, session: n, stage: "game") != nil else { continue }
            let key = placeKey(session: n, stage: "rules")
            var changes = draftEdits[key]?.ruleChanges ?? []
            guard !changes.contains(change) else { continue }
            changes.removeAll { $0.key == change.key }
            changes.append(change)
            var edit = GuidePhaseGridReplacement(kind: .guide, through: n)
            edit.ruleChanges = changes
            edits[key] = edit
        }
        if !edits.isEmpty { applyGridEdits(edits) }
    }

    private func applyMotion(_ move: PhaseMove) {
        guard let edits = move.changes(in: boxes, total: sessionTotal) else {
            gridNotice = tr("This session has its own changes. Edit it directly.", "该课次已单独修改，请在课程中编辑。")
            return
        }
        guard !edits.isEmpty else {
            if move.source.isEmpty { gridNotice = tr("Already scheduled here","该课次已有此训练") }
            return
        }
        applyGridEdits(edits)
        if !move.remove && !pageSessions.contains(where: { move.start <= $0 && $0 <= move.end }) {
            page = (move.start - 1) / visibleColumns
        }
    }

    private func applyGridEdits(_ edits: [(GuidePhaseGrid.Box, GuidePhaseGridReplacement)]) {
        var replacements: [String: GuidePhaseGridReplacement] = [:]
        for (box, edit) in edits {
            replacements[placeKey(session: box.session, stage: box.stage)] = edit
        }
        applyGridEdits(replacements)
    }

    private func applyGridEdits(_ replacements: [String: GuidePhaseGridReplacement]) {
        undoGrid = Array(undoGrid.suffix(29)) + [draftEdits]
        draftEdits.merge(replacements) { _, latest in latest }
        dirty = true
        selectedDrills = []
        gridNotice = ""
        refreshBoxes()
    }

    #if os(macOS)
    private func showDetails(_ drill: GuidePhaseGrid.Drill) {
        let record = data.drills.first { $0.id == drill.drillId }
        if let activity = ActivityLibrary.shared.items.first(where: { $0.key == drill.libraryKey || $0.id == drill.drillId }) {
            quick = .library(activity.applying(pendingLibrary[activity.key] ?? record?.libraryEdit))
        } else if let record {
            quick = .own(pendingOwn[record.id] ?? record)
        } else {
            gridNotice = tr("This drill is no longer in the library.", "训练库中已找不到此训练。")
        }
    }

    private func deleteSelectedDrills() {
        guard let edits = PhaseDrillSelection.removals(selectedDrills, in: boxes, total: sessionTotal) else {
            gridNotice = tr("Selection includes a session override. Edit it directly.", "所选训练包含单独修改的课次，请在课程中编辑。")
            return
        }
        if !edits.isEmpty { applyGridEdits(edits) }
    }
    #endif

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
        selectedDrills = []
    }

    private func commitReorder(_ preview: PhaseReorderPreview, in box: GuidePhaseGrid.Box) {
        var drawn = drawnDrills(session: box.session, stage: box.stage)
        guard let from = drawn.firstIndex(where: { $0.id == preview.drillId }) else { return }
        let item = drawn.remove(at: from)
        let to = min(max(0, preview.index), drawn.count)
        drawn.insert(item, at: to)
        let drawnKeys = Set(drawn.map { GuidePhaseGrid.laneKey($0) })
        var nextDrawn = drawn.makeIterator()
        let drills: [GuidePhaseGridDrill] = box.drills.compactMap { drill in
            let chosen = drawnKeys.contains(GuidePhaseGrid.laneKey(drill)) ? nextDrawn.next() : drill
            guard let chosen else { return nil }
            var stored = chosen.stored
            stored.through = chosen.spanEnd
            return stored
        }
        write(session: box.session, stage: box.stage, .init(kind: .drills, drills: drills, through: box.session))
    }

    private func originalDrill(_ drill: GuidePhaseGrid.Drill, stage: String) -> GuidePhaseGrid.Drill {
        GuidePhaseGrid.box(boxes, session: drill.spanStart, stage: stage)?.drills.first { $0.id == drill.id } ?? drill
    }

    private func stretch(_ drill: GuidePhaseGrid.Drill, stage: String, from newStart: Int, through newEnd: Int) {
        let allowed = GuidePhaseGrid.allowedStretch(boxes: boxes, stage: stage, drill: drill,
                                                    start: newStart, end: newEnd, sessions: phaseSessions)
        let start = max(1, min(allowed.start, allowed.end))
        let end = min(sessionTotal, max(allowed.start, allowed.end))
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

    /// The coach's own drawing first, else the library diagram.
    private func drawing(for item: PhaseQuickDrill) -> DrillDrawing? {
        let record: DrillItem?
        let library: LibraryActivity?
        switch item {
        case .library(let activity, _):
            library = activity
            record = data.drills.first { $0.id == activity.id }
        case .own(let drill):
            library = drill.libraryEntry
            record = pendingOwn[drill.id] ?? drill
        }
        if let record,
           let own = record.media.sorted(by: { $0.sortOrder < $1.sortOrder }).compactMap({ DrillDrawingMedia.drawing(for: $0) }).first {
            return own
        }
        if let diagram = library?.diagram, !diagram.steps.isEmpty { return diagram }
        return nil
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

    private func debugApplyLaunchTarget() {
        let env = ProcessInfo.processInfo.environment
        let age = env["HOOPWISE_PHASEGRID_AGE"] ?? shown.age
        let track = env["HOOPWISE_PHASEGRID_TRACK"] ?? shown.track
        let phase = Int(env["HOOPWISE_PHASEGRID_PHASE"] ?? "") ?? shown.phase
        if age != shown.age || track != shown.track || phase != shown.phase {
            shown = GuidePhaseGridTarget(age: age, track: track, phase: phase, programId: nil)
        }
        if let n = Int(env["HOOPWISE_PHASEGRID_PAGE"] ?? "") { page = max(0, n) }
    }

    private func debugApplyExportRange() {
        let env = ProcessInfo.processInfo.environment
        if let from = Int(env["HOOPWISE_PHASEGRID_FROM"] ?? ""),
           let to = Int(env["HOOPWISE_PHASEGRID_TO"] ?? "") {
            exportWholePhase = false
            exportFrom = min(from, to)
            exportTo = max(from, to)
        }
    }

    private func debugWritePDF() {
        guard ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_PDF_WRITE"] == "1" else { return }
        guard let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) else { return }
        let folder = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent((facts?.fileStem ?? "PhasePlan") + ".pdf")
        try? pdfData().write(to: url)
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
            // updateDrill keeps the store's Chinese tag, so a coach's Chinese
            // edits from this sheet are written after that save.
            data.setDrillChinese(drill.id, DrillChinese.read(drill.tags))
        }
        data.commitGuidePhaseGrid(edits: draftEdits, shape: draftShape, age: shown.age, track: shown.track)
        loadDraft()
        refreshBoxes()
        refreshLists()
    }

    // MARK: PDF

    @ViewBuilder
    private var guidePagesSheet: some View {
        #if os(iOS)
        NavigationStack {
            AgeCategoriesScreen()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(zh ? "完成" : "Done") { showingGuidePages = false }
                    }
                }
        }
        #else
        GuidePage(model: WindowModel())
            .frame(minWidth: 980, minHeight: 640)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Done", "完成")) { showingGuidePages = false }
                }
            }
        #endif
    }

    private var pdfSheet: some View {
        VStack(spacing: 0) {
            exportRangeBar
            Divider()
            GeometryReader { geo in
                let size = GuideSheetRenderer.landscapeSize
                let scale = min((geo.size.width - 40) / size.width, (geo.size.height - 24) / size.height, 1.2)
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
        #if os(macOS)
        .frame(minWidth: 860, minHeight: 640)
        #endif
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_PDF_SCROLL"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { Self.scrollPDFPreviewToEnd() }
            }
            #endif
        }
        .accessibilityIdentifier("phaseGrid.pdfPreview")
    }

    private var exportRangeBar: some View {
        HStack(alignment: .center, spacing: 16) {
            Picker(tr("Export", "导出"), selection: $exportWholePhase) {
                Text(tr("Whole phase", "整个阶段")).tag(true)
                Text(tr("Chosen sessions", "选定课次")).tag(false)
            }
            .pickerStyle(.segmented)
            .frame(width: 280)
            .accessibilityIdentifier("phaseGrid.exportScope")
            if !exportWholePhase {
                labeledPicker(tr("From", "从")) {
                    countStepper(value: exportFromBinding, range: 1...max(sessionTotal, 1), shown: exportFrom)
                }
                labeledPicker(tr("To", "到")) {
                    countStepper(value: exportToBinding, range: 1...max(sessionTotal, 1), shown: exportTo)
                }
                Text(tr("Sessions \(min(exportFrom, exportTo))–\(max(exportFrom, exportTo))",
                        "第 \(min(exportFrom, exportTo))–\(max(exportFrom, exportTo)) 节"))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .onChange(of: exportWholePhase) { _, _ in buildPDF() }
        .onChange(of: exportFrom) { _, _ in if !exportWholePhase { buildPDF() } }
        .onChange(of: exportTo) { _, _ in if !exportWholePhase { buildPDF() } }
    }

    private var exportFromBinding: Binding<Int> {
        Binding(get: { exportFrom }, set: { exportFrom = min(max(1, $0), sessionTotal); if exportFrom > exportTo { exportTo = exportFrom } })
    }
    private var exportToBinding: Binding<Int> {
        Binding(get: { exportTo }, set: { exportTo = min(max(1, $0), sessionTotal); if exportTo < exportFrom { exportFrom = exportTo } })
    }

    /// Toolbar Share / Print / Save start from the sessions on screen.
    private func prepareExportRange() {
        if exportWholePhase {
            exportFrom = pageSessions.first ?? 1
            exportTo = pageSessions.last ?? exportFrom
        }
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
            if exportWholePhase {
                made.sessionFrom = nil
                made.sessionTo = nil
            } else {
                made.sessionFrom = min(exportFrom, exportTo)
                made.sessionTo = max(exportFrom, exportTo)
            }
            facts = made
        }
        let notes: [GuidePhaseGridDrillNote]
        if let range = facts?.sessionRange {
            notes = GuidePhaseGridNotes.notes(boxes: boxes, range: range, drills: data.drills,
                                              pendingLibrary: pendingLibrary, pendingOwn: pendingOwn)
        } else {
            notes = []
        }
        pages = facts.map { GuidePhaseGridRenderer.pages($0, notes: notes) } ?? []
    }

    #if DEBUG
    /// Scrolls the PDF preview so a snapshot can show the drill-notes pages.
    private static func scrollPDFPreviewToEnd() {
        #if canImport(AppKit)
        for window in NSApp.windows where window.isVisible {
            scrollPreviewToEnd(in: window.contentView)
        }
        #endif
    }

    #if canImport(AppKit)
    private static func scrollPreviewToEnd(in view: NSView?) {
        guard let view else { return }
        if let scroll = view as? NSScrollView, let document = scroll.documentView {
            let maxY = max(0, document.bounds.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: maxY))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        view.subviews.forEach { scrollPreviewToEnd(in: $0) }
    }
    #endif
    #endif

    private func pdfData() -> Data { GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize) }

    private func share() {
        buildPDF()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((facts?.fileStem ?? "PhasePlan") + ".pdf")
        try? pdfData().write(to: url)
        #if canImport(AppKit)
        NSSharingServicePicker(items: [url]).show(relativeTo: .zero, of: NSApp.keyWindow?.contentView ?? NSView(), preferredEdge: .minY)
        #elseif canImport(UIKit)
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        guard let presenter = pdfPresenter else { return }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.maxY - 30, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller,animated:true)
        #endif
    }

    #if os(iOS)
    private var pdfPresenter: UIViewController? {
        var current = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let next = current?.presentedViewController { current = next }
        return current
    }
    #endif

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
        if isPad, let view = pdfPresenter?.view {
            controller.present(from:CGRect(x:view.bounds.midX,y:view.bounds.maxY - 30,width:1,height:1),in:view,animated:true)
        } else { controller.present(animated:true) }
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
    var session: Int
    var leading: Bool
    var translation: CGFloat
}

private struct PhaseReorderPreview: Equatable {
    var drillId: String
    var stage: String
    var session: Int
    var origin: Int
    var index: Int
    var offset: CGFloat
}

struct PhaseDrillSelection: Hashable {
    var drillId: String
    var stage: String
    var session: Int

    // Filter each box once so overlapping selections cannot restore one another.
    static func removals(_ selection: Set<Self>, in boxes: [GuidePhaseGrid.Box], total: Int)
        -> [(GuidePhaseGrid.Box, GuidePhaseGridReplacement)]? {
        var edits: [(GuidePhaseGrid.Box, GuidePhaseGridReplacement)] = []
        for box in boxes {
            let kept = box.drills.filter {
                !selection.contains(Self(drillId: $0.id, stage: box.stage, session: $0.spanStart))
            }
            guard kept.count != box.drills.count else { continue }
            guard !box.handChanged else { return nil }
            edits.append((box, PhaseMove.replacement(kept, session: box.session, total: total)))
        }
        return edits
    }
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
    let drawing: DrillDrawing?
    var onSave: (PhaseQuickDrill) -> Void
    var onCancel: () -> Void

    @State private var name = ""
    @State private var nameZh = ""
    @State private var detail = ""
    @State private var detailZh = ""
    @State private var steps = ""
    @State private var stepsZh = ""
    @State private var points = ""
    @State private var pointsZh = ""
    @State private var equipment = ""
    @State private var equipmentZh = ""
    @State private var editing = false
    @State private var drawingStep = 0
    @State private var drawingPlaying = false
    @State private var showChineseDetail = false
    @State private var showChineseSteps = false
    @State private var showChinesePoints = false
    @State private var showChineseEquipment = false

    private var ownDrill: Bool {
        if case .own = item { return true }
        return false
    }

    private var pointText: String { chinese && !detailZh.isEmpty ? detailZh : detail }
    private var otherPoint: String { chinese ? detail : detailZh }
    private var pointLines: [String] { lines(chinese && !pointsZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? pointsZh : points) }
    private var otherPoints: [String] { lines(chinese ? points : pointsZh) }
    private var stepLines: [String] { lines(chinese && !stepsZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? stepsZh : steps) }
    private var otherSteps: [String] { lines(chinese ? steps : stepsZh) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if editing { editor } else { reader }
            Divider()
            HStack {
                if !editing {
                    Button(chinese ? "编辑" : "Edit") { editing = true }
                }
                Spacer()
                Button(chinese ? "取消" : "Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(chinese ? "完成" : "Done") { onSave(edited()) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
        .frame(minWidth: 420, idealWidth: 640, minHeight: 520)
        #if os(macOS)
        .frame(minWidth: 620, idealWidth: 680, minHeight: 680, idealHeight: drawing == nil ? 720 : 820)
        #endif
        .onAppear {
            load()
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_QUICK_EDIT"] == "1" { editing = true }
            #if os(macOS)
            if ProcessInfo.processInfo.environment["HOOPWISE_PHASEGRID_QUICK_SCROLL"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { Self.scrollSheetToEnd() }
            }
            #endif
            #endif
        }
        .accessibilityIdentifier("phaseGrid.drillSheet")
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(chinese && !nameZh.isEmpty ? nameZh : name)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
                let other = chinese ? name : nameZh
                if !other.isEmpty, other != (chinese && !nameZh.isEmpty ? nameZh : name) {
                    Text(other).font(.callout).foregroundStyle(.secondary)
                }
                if case .library(let a, _) = item {
                    Text("\(a.age.rawValue) · \(a.block.title) · \(a.type.title)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 8)
    }

    private var reader: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let drawing {
                    drawingCard(drawing)
                }
                if !pointText.isEmpty {
                    PhaseDrillReadCard(title: chinese ? "这个训练" : "The point") {
                        Text(pointText).font(.body).textSelection(.enabled)
                        if !otherPoint.isEmpty, otherPoint != pointText {
                            Text(otherPoint).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                }
                if !pointLines.isEmpty {
                    PhaseDrillReadCard(title: chinese ? "要点" : "Key points") {
                        ForEach(Array(pointLines.enumerated()), id: \.offset) { _, line in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(.secondary)
                                Text(line).textSelection(.enabled)
                            }
                        }
                        if !otherPoints.isEmpty, otherPoints != pointLines {
                            ForEach(Array(otherPoints.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
                if !stepLines.isEmpty {
                    PhaseDrillReadCard(title: chinese ? "怎么练" : "How it runs") {
                        ForEach(Array(stepLines.enumerated()), id: \.offset) { i, line in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit()
                                Text(line).textSelection(.enabled)
                            }
                        }
                        if !otherSteps.isEmpty, otherSteps != stepLines {
                            ForEach(Array(otherSteps.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
                if ownDrill, !lines(equipment).isEmpty {
                    PhaseDrillReadCard(title: chinese ? "器材" : "Equipment") {
                        Text(lines(equipment).joined(separator: " · ")).textSelection(.enabled)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func drawingCard(_ drawing: DrillDrawing) -> some View {
        #if os(macOS)
        PlayPlayer(steps: drawing.steps.map { PlayPlayer.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) },
                   court: drawing.court, index: $drawingStep, playing: $drawingPlaying, showsText: false)
            .frame(height: 320)
            .accessibilityIdentifier("phaseGrid.drillSheet.drawing")
        #else
        DrillDrawingPlayer(drawing: drawing, viewportHeight: 280)
            .accessibilityIdentifier("phaseGrid.drillSheet.drawing")
        #endif
    }

    private var editor: some View {
        Form {
            Section(chinese ? "名称" : "Name") {
                TextField(chinese ? "名称" : "Name", text: $name)
                TextField(chinese ? "中文名" : "Chinese name", text: $nameZh)
            }
            Section(chinese ? "说明" : "Description") {
                compactEditor($detail, minHeight: 56)
                chineseField(chinese ? "中文说明" : "Chinese description", text: $detailZh, shown: $showChineseDetail)
            }
            Section(chinese ? "要点，一行一条" : "Key points, one a line") {
                compactEditor($points, minHeight: 44)
                chineseField(chinese ? "中文要点" : "Chinese key points", text: $pointsZh, shown: $showChinesePoints)
            }
            Section(chinese ? "步骤，一行一步" : "Steps, one a line") {
                compactEditor($steps, minHeight: 56)
                chineseField(chinese ? "中文步骤" : "Chinese steps", text: $stepsZh, shown: $showChineseSteps)
            }
            if ownDrill {
                Section(chinese ? "器材，一行一件" : "Equipment, one a line") {
                    compactEditor($equipment, minHeight: 36)
                    chineseField(chinese ? "中文器材" : "Chinese equipment", text: $equipmentZh, shown: $showChineseEquipment)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func compactEditor(_ text: Binding<String>, minHeight: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.body)
            .frame(minHeight: minHeight)
    }

    @ViewBuilder
    private func chineseField(_ title: String, text: Binding<String>, shown: Binding<Bool>) -> some View {
        if shown.wrappedValue || !text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                compactEditor(text, minHeight: 44)
            }
        } else {
            Button(chinese ? "添加\(title)" : "Add \(title.lowercased())") { shown.wrappedValue = true }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    #if DEBUG && os(macOS)
    /// Scrolls the open drill sheet so a snapshot can show the lower fields.
    private static func scrollSheetToEnd() {
        for window in NSApp.windows where window.isVisible {
            scrollToEnd(in: window.contentView)
        }
    }

    private static func scrollToEnd(in view: NSView?) {
        guard let view else { return }
        if let scroll = view as? NSScrollView, let document = scroll.documentView {
            let maxY = max(0, document.bounds.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: maxY))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        view.subviews.forEach { scrollToEnd(in: $0) }
    }
    #endif

    /// Original stored lines, never the language-switched display.
    private func load() {
        switch item {
        case .library(let a, _):
            name = a.name
            nameZh = a.nameZh ?? ""
            detail = a.howItRuns
            detailZh = a.howItRunsZh ?? ""
            steps = (a.steps ?? []).joined(separator: "\n")
            stepsZh = (a.stepsZh ?? []).joined(separator: "\n")
            points = (a.points ?? []).joined(separator: "\n")
            pointsZh = (a.pointsZh ?? []).joined(separator: "\n")
        case .own(let d):
            name = d.name
            nameZh = storedChinese("name", d.name, in: d) ?? d.chineseDrillName ?? ""
            detail = d.description
            detailZh = storedChinese("description", d.description, in: d) ?? ""
            steps = d.instructions.joined(separator: "\n")
            stepsZh = storedChineseLines("steps", d.instructions, in: d).joined(separator: "\n")
            points = d.keyPoints.joined(separator: "\n")
            pointsZh = storedChineseLines("points", d.keyPoints, in: d).joined(separator: "\n")
            equipment = d.equipmentNeeded.joined(separator: "\n")
            equipmentZh = storedChineseLines("equipment", d.equipmentNeeded, in: d).joined(separator: "\n")
        }
        showChineseDetail = !detailZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        showChineseSteps = !stepsZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        showChinesePoints = !pointsZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        showChineseEquipment = !equipmentZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func storedChinese(_ field: String, _ source: String, in drill: DrillItem) -> String? {
        DrillChinese.read(drill.tags).match(field, source)
    }

    private func storedChineseLines(_ field: String, _ values: [String], in drill: DrillItem) -> [String] {
        let cache = DrillChinese.read(drill.tags)
        return values.enumerated().map { cache.match("\(field).\($0)", $1) ?? "" }
    }

    private func edited() -> PhaseQuickDrill {
        let stepList = lines(steps)
        let stepZhList = aligned(stepsZh, count: stepList.count)
        let pointList = lines(points)
        let pointZhList = aligned(pointsZh, count: pointList.count)
        let equipmentList = lines(equipment)
        let equipmentZhList = aligned(equipmentZh, count: equipmentList.count)
        switch item {
        case .library(let a, _):
            var edit = a.edit ?? LibraryEdit()
            if name != a.name { edit.name = name }
            if nameZh != (a.nameZh ?? "") { edit.nameZh = nameZh }
            if detail != a.howItRuns { edit.howItRuns = detail }
            if detailZh != (a.howItRunsZh ?? "") { edit.howItRunsZh = detailZh }
            let keptStepsZh = stepZhList.contains(where: { !$0.isEmpty }) ? stepZhList : []
            let keptPointsZh = pointZhList.contains(where: { !$0.isEmpty }) ? pointZhList : []
            if stepList != (a.steps ?? []) || keptStepsZh != (a.stepsZh ?? []) {
                edit.steps = stepList
                edit.stepsZh = keptStepsZh
            }
            if pointList != (a.points ?? []) || keptPointsZh != (a.pointsZh ?? []) {
                edit.points = pointList
                edit.pointsZh = keptPointsZh
            }
            edit.by = "coach"
            edit.at = Date()
            var copy = a
            copy.name = name
            copy.nameZh = nameZh.isEmpty ? nil : nameZh
            copy.howItRuns = detail
            copy.howItRunsZh = detailZh.isEmpty ? nil : detailZh
            copy.steps = stepList
            copy.stepsZh = keptStepsZh.isEmpty ? nil : keptStepsZh
            copy.points = pointList
            copy.pointsZh = keptPointsZh.isEmpty ? nil : keptPointsZh
            copy.edit = edit.isEmpty ? a.edit : edit
            return .library(copy, edit.isEmpty ? nil : edit)
        case .own(var d):
            d.name = name
            d.description = detail
            d.instructions = stepList
            d.keyPoints = pointList
            d.equipmentNeeded = equipmentList
            d.tags = chineseTags(on: d, name: name, nameZh: nameZh, detail: detail, detailZh: detailZh,
                                 steps: stepList, stepsZh: stepZhList, points: pointList, pointsZh: pointZhList,
                                 equipment: equipmentList, equipmentZh: equipmentZhList)
            return .own(d)
        }
    }

    private func lines(_ text: String) -> [String] {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Keep Chinese lines beside the English ones, including a blank.
    private func aligned(_ text: String, count: Int) -> [String] {
        var values = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if values.count < count { values += Array(repeating: "", count: count - values.count) }
        if values.count > count { values = Array(values.prefix(count)) }
        return values
    }

    private func chineseTags(on drill: DrillItem, name: String, nameZh: String, detail: String, detailZh: String,
                             steps: [String], stepsZh: [String], points: [String], pointsZh: [String],
                             equipment: [String], equipmentZh: [String]) -> [String] {
        var cache = DrillChinese.read(drill.tags)
        func put(_ key: String, source: String, text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { cache.lines.removeValue(forKey: key) }
            else { cache.lines[key] = .init(fingerprint: DrillChinese.fingerprint(source), text: trimmed) }
        }
        put("name", source: name, text: nameZh)
        put("description", source: detail, text: detailZh)
        func rewrite(_ prefix: String, _ sources: [String], _ translations: [String]) {
            cache.lines = cache.lines.filter { !$0.key.hasPrefix(prefix) }
            for (i, source) in sources.enumerated() {
                put("\(prefix)\(i)", source: source, text: i < translations.count ? translations[i] : "")
            }
        }
        rewrite("steps.", steps, stepsZh)
        rewrite("points.", points, pointsZh)
        rewrite("equipment.", equipment, equipmentZh)
        var tags = drill.tags.filter { !$0.hasPrefix(DrillChinese.prefix) }
        if !cache.lines.isEmpty, let tag = try? cache.tag() { tags.append(tag) }
        return tags
    }
}

private struct PhaseDrillReadCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

#if os(iOS)
extension PhaseMove: Identifiable {
    var id: String { "\(source)|\(drill.id)|\(start)" }
}

private struct PhaseTouchEditor: View {
    @Environment(\.dismiss) private var dismiss
    let item: PhaseMove
    let total: Int
    let zh: Bool
    let commit: (PhaseMove) -> Void
    @State private var stage: String
    @State private var start: Int
    @State private var end: Int

    init(item:PhaseMove,total:Int,zh:Bool,commit:@escaping (PhaseMove)->Void) {
        self.item = item
        self.total = total
        self.zh = zh
        self.commit = commit
        _stage = State(initialValue:item.stage)
        _start = State(initialValue:min(total,item.start))
        _end = State(initialValue:min(total,item.end))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.drill.title(chinese:zh)).font(.headline)
                    Picker(zh ? "训练环节" : "Block",selection:$stage) {
                        ForEach(GuidePhaseGrid.stages,id:\.self) { key in
                            Text(GuidePhaseGrid.stageTitle(key,chinese:zh)).tag(key)
                        }
                    }.pickerStyle(.segmented)
                }
                Section {
                    Stepper((zh ? "开始课次" : "First session") + "   \(start)",value:$start,in:1...total)
                        .onChange(of:start) { _,n in end = max(n,end) }
                    Stepper((zh ? "结束课次" : "Last session") + "   \(end)",value:$end,in:1...total)
                        .onChange(of:end) { _,n in start = min(n,start) }
                }
                if !item.source.isEmpty {
                    Button(zh ? "从计划移除" : "Remove from plan",role:.destructive) {
                        var move = item
                        move.remove = true
                        commit(move)
                        dismiss()
                    }
                }
            }
            .navigationTitle(zh ? "安排训练" : "Schedule drill").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(zh ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(zh ? "应用" : "Apply") {
                        commit(.init(source:item.source,drill:item.drill,stage:stage,start:start,end:end))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium,.large])
    }
}
#endif

private struct PhaseMove {
    let source: String
    let drill: GuidePhaseGrid.Drill
    let stage: String
    let start: Int
    let end: Int
    var index: Int? = nil
    var remove = false
}

private struct PhaseGameRules: View {
    let age: String
    let session: Int
    let total: Int
    let rules: [SessionRule]
    let change: (ClosedRange<Int>, PhaseRuleChange) -> Void
    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { adding = true } label: {
                Label(tr("Add rule", "添加规则"), systemImage: "plus.circle")
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("phaseGrid.rule.add.\(session)")
            ForEach(rules) { rule in
                Menu {
                    Text(rule.title)
                    if let detail = rule.detail, !detail.isEmpty { Text(detail) }
                    if session < total {
                        Menu(tr("Apply through", "应用至")) {
                            ForEach((session + 1)...total, id: \.self) { end in
                                Button(tr("Session \(end)", "第 \(end) 节")) {
                                    change((session + 1)...end, .init(text: rule.text, libraryKey: rule.libraryKey, removed: false))
                                }
                            }
                        }
                    }
                    Button(tr("Remove from this session", "从本节课移除"), role: .destructive) {
                        change(session...session, .init(text: rule.text, libraryKey: rule.libraryKey, removed: true))
                    }
                } label: {
                    Label(rule.title, systemImage: "flag")
                        .font(.callout).lineLimit(2).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                        .padding(.horizontal, 6)
                        .background(Color.indigo.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
                }
                #if os(macOS)
                .menuStyle(.borderlessButton)
                #endif
                .help([rule.title, rule.detail].compactMap { $0 }.joined(separator: "\n"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $adding) {
            #if os(macOS)
            AddRuleSheet(age: ActivityAge(rawValue: age), existing: rules, onAdd: add)
            #else
            SessionRuleSheet(age: ActivityAge(rawValue: age), existing: rules, onAdd: add)
            #endif
        }
    }

    private func add(_ rule: SessionRule) {
        change(session...session, .init(text: rule.text, libraryKey: rule.libraryKey, removed: false))
    }
}

private struct PhaseCanvas: View {
    typealias Grid = GuidePhaseGrid
    let boxes: [Grid.Box]
    let sessions: [Int]
    let total: Int
    let zh: Bool
    let age: String
    let changeRule: (ClosedRange<Int>, PhaseRuleChange) -> Void
    let tint: (Grid.Drill) -> Color
    @Binding var selection: Set<PhaseDrillSelection>
    let commit: (PhaseMove) -> Void
    let add: (String, Int, String) -> Void
    @GestureState private var active: Motion?
    @Binding var hover: String?
    #if os(iOS)
    let inspect: (PhaseMove) -> Void
    private let gutter: CGFloat = 80
    private let pitch: CGFloat = 86
    private let minimum: CGFloat = 132
    private let edge: CGFloat = 26
    private let fill = Color(uiColor:.secondarySystemGroupedBackground)
    #else
    let showDetails: (Grid.Drill) -> Void
    let removeSelection: () -> Void
    @FocusState private var gridFocused: Bool
    @GestureState private var marquee: CGRect?
    private let minimum: CGFloat = 146
    private let edge: CGFloat = 20
    private let fill = Color(nsColor:.controlBackgroundColor)
    private let gutter: CGFloat = 102
    private let pitch: CGFloat = 60
    #endif
    private let top: CGFloat = 36
    private var first: Int { sessions.first ?? 1 }
    private var last: Int { sessions.last ?? first }
    private struct Motion {
        let key: String
        let dx: CGFloat
        let dy: CGFloat
        let grow: CGFloat
        let move: PhaseMove
    }
    private struct Band {
        let stage: String
        let y: CGFloat
        let height: CGFloat
        let places: [Grid.LanePlace]
    }
    private func bands(_ available: CGFloat) -> [Band] {
        let groups = Grid.stages.map { Grid.lanePlaces(boxes: boxes, stage: $0, sessions: sessions) }
        let heights = groups.indices.map { i -> CGFloat in
            let lanes = CGFloat((groups[i].map(\.lane).max() ?? 0) + 1) * pitch
            guard Grid.stages[i] == "game" else { return lanes + 20 }
            let count = sessions.map { Grid.box(boxes, session: $0, stage: "game")?.rules.count ?? 0 }.max() ?? 0
            return lanes + 88 + CGFloat(count) * 50
        }
        let extra = max(0, available - top - heights.reduce(0,+)) / CGFloat(groups.count)
        var y = top
        return groups.indices.map { i in
            let h = heights[i] + extra
            defer { y += h }
            return Band(stage: Grid.stages[i], y: y, height: h, places: groups[i])
        }
    }

    var body: some View {
        GeometryReader { geo in
            let rows = bands(geo.size.height)
            let unit = max(minimum, (geo.size.width - gutter) / CGFloat(max(1, sessions.count)))
            let width = gutter + unit * CGFloat(sessions.count)
            ScrollView(width > geo.size.width + 0.5 ? [.horizontal,.vertical] : .vertical) {
                ZStack(alignment: .topLeading) {
                    ForEach(sessions, id: \.self) { n in
                        Text(zh ? "第 \(n) 节" : "Session \(n)")
                            .font(.subheadline.bold()).monospacedDigit()
                            .frame(width: unit, height: top)
                            .offset(x: gutter + CGFloat(n - first) * unit)
                    }
                    ForEach(rows, id: \.stage) { row in
                        band(row, rows: rows, unit: unit)
                            .offset(y: row.y)
                            .zIndex(active?.move.source == row.stage ? 2 : 0)
                    }
                }
                .frame(width: width, height: rows.last.map { $0.y + $0.height } ?? 0, alignment: .topLeading)
                #if os(macOS)
                .overlay(alignment: .topLeading) {
                    if let marquee {
                        Rectangle().fill(Color.accentColor.opacity(0.12))
                            .overlay { Rectangle().strokeBorder(Color.accentColor) }
                            .frame(width: marquee.width, height: marquee.height)
                            .offset(x: marquee.minX, y: marquee.minY)
                            .allowsHitTesting(false)
                    }
                }
                #endif
                .coordinateSpace(name: "planCanvas")
                .background(.secondary.opacity(0.055))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            #if os(macOS)
            .focusable()
            .focusEffectDisabled()
            .focused($gridFocused)
            .onKeyPress(keys: [.delete, .deleteForward, .escape], phases: .down) { press in
                guard !selection.isEmpty else { return .ignored }
                if press.key == .escape { selection = [] } else { removeSelection() }
                return .handled
            }
            .onDeleteCommand { if !selection.isEmpty { removeSelection() } }
            #endif
        }
    }

    private func cardFrame(_ place: Grid.LanePlace, unit: CGFloat) -> CGRect {
        let start = max(first, place.spanStart)
        return CGRect(x: gutter + CGFloat(start - first) * unit + 5,
                      y: 8 + CGFloat(place.lane) * pitch,
                      width: CGFloat(min(last, place.spanEnd) - start + 1) * unit - 10,
                      height: pitch - 7)
    }

    #if os(macOS)
    private func selectionDrag(rows: [Band], unit: CGFloat) -> some Gesture {
        func bounds(_ value: DragGesture.Value) -> CGRect {
            CGRect(origin: value.startLocation, size: value.translation).standardized
        }
        return DragGesture(minimumDistance: 3, coordinateSpace: .named("planCanvas"))
            .updating($marquee) { value, state, _ in state = bounds(value) }
            .onEnded { value in
                gridFocused = true
                let rect = bounds(value)
                var hits: Set<PhaseDrillSelection> = []
                for row in rows {
                    for place in row.places where rect.intersects(cardFrame(place, unit: unit).offsetBy(dx: 0, dy: row.y)) {
                        hits.insert(.init(drillId: place.drillId, stage: row.stage, session: place.spanStart))
                    }
                }
                selection = NSEvent.modifierFlags.contains(.command) ? selection.union(hits) : hits
            }
    }
    #endif

    private func band(_ row: Band, rows: [Band], unit: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(Grid.stageTitle(row.stage, chinese: zh)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.75)
                    Text("\(Grid.stageMinutes(row.stage)) " + (zh ? "分钟" : "min")).font(.caption).foregroundStyle(.secondary)
                }.frame(width: gutter, height: row.height)
                ForEach(sessions, id: \.self) { n in
                    let box = Grid.box(boxes, session: n, stage: row.stage)
                    let target = active?.move
                    let lit = target?.stage == row.stage && n >= (target?.start ?? 0) && n <= (target?.end ?? 0)
                    let highlighted = lit || hover == row.stage + String(n)
                    Rectangle().fill(highlighted ? Color.accentColor.opacity(0.16) : Color.primary.opacity(n % 2 == 0 ? 0.025 : 0.001))
                        .frame(width: unit, height: row.height)
                        .overlay(alignment: .leading) { Divider() }
                        .overlay(alignment: .bottom) {
                            if box?.handChanged == true {
                                Text(zh ? "课上已改" : "Session override").font(.caption).foregroundStyle(.orange)
                            } else if box?.stillToFill == true && row.stage != "game" {
                                Text(zh ? "＋ 拖入训练" : "+ Drop drill").font(.caption).foregroundStyle(.secondary).padding(.bottom, 10)
                            }
                        }
                        .accessibilityIdentifier("phaseGrid.box.\(n).\(row.stage)")
                }
            }
            .contentShape(Rectangle())
            #if os(macOS)
            .gesture(selectionDrag(rows: rows, unit: unit))
            #endif
            .onTapGesture { selection = [] }
            if row.stage == "game" {
                let lanes = CGFloat((row.places.map(\.lane).max() ?? 0) + 1)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(sessions, id: \.self) { n in
                        PhaseGameRules(age: age, session: n, total: total,
                                       rules: Grid.box(boxes, session: n, stage: row.stage)?.rules ?? [],
                                       change: changeRule)
                            .padding(.horizontal, 6).frame(width: unit)
                    }
                }
                .offset(x: gutter, y: lanes * pitch + 10)
            }
            ForEach(row.places, id: \.key) { p in
                if let d = Grid.box(boxes, session: max(first,p.spanStart), stage: row.stage)?.drills.first(where: { Grid.laneKey($0) == p.key }) {
                    card(d, p: p, row: row, rows: rows, unit: unit)
                }
            }
        }
        .overlay(alignment: .top) { Divider() }
        .contentShape(Rectangle())
        .onDrop(of: [.plainText], delegate: PhaseDrop(stage: row.stage, sessions: sessions, gutter: gutter, unit: unit, hover: $hover, add: add))
    }

    private func card(_ d: Grid.Drill, p: Grid.LanePlace, row: Band, rows: [Band], unit: CGFloat) -> some View {
        let key = row.stage + p.key
        let motion = active?.key == key ? active : nil
        let color = tint(d)
        let item = PhaseDrillSelection(drillId: d.id, stage: row.stage, session: d.spanStart)
        let frame = cardFrame(p, unit: unit)
        #if os(macOS)
        let selected = marquee.map {
            $0.intersects(frame.offsetBy(dx: 0, dy: row.y)) || (NSEvent.modifierFlags.contains(.command) && selection.contains(item))
        } ?? selection.contains(item)
        #else
        let selected = selection.contains(item)
        #endif
        let x = frame.minX
        let y = frame.minY
        let w = frame.width
        let start = motion?.move.start ?? d.spanStart
        let end = motion?.move.end ?? d.spanEnd
        return HStack(spacing: 0) {
            #if os(macOS)
            grip(color, clipped: d.spanStart < first, leading: true)
            #endif
            VStack(alignment: .leading, spacing: 2) {
                #if os(iOS)
                Text(d.title(chinese:zh)).font(.subheadline.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.85)
                #else
                Text(d.title(chinese: zh)).font(.callout.weight(.semibold)).lineLimit(2)
                #endif
                if start != end || motion != nil {
                    Text((zh ? "课次 " : "Sessions ") + (start == end ? "\(start)" : "\(start)–\(end)"))
                        .font(.caption2.bold()).monospacedDigit().foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            #if os(iOS)
            .padding(.horizontal,13)
            #endif
            #if os(macOS)
            grip(color, clipped: d.spanEnd > last, leading: false)
            #endif
        }
        .frame(width: max(72,w + (motion?.grow ?? 0)), height: frame.height)
        .background(fill)
        #if os(iOS)
        .overlay {
            HStack(spacing:0) {
                grip(color,clipped:d.spanStart < first,leading:true)
                Spacer()
                grip(color,clipped:d.spanEnd > last,leading:false)
            }.allowsHitTesting(false)
        }
        #endif
        .overlay { RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.09)).allowsHitTesting(false) }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? Color.accentColor : color.opacity(motion != nil ? 1 : 0.45), lineWidth: selected || motion != nil ? 2 : 1) }
        .shadow(color: .black.opacity(motion == nil ? 0 : 0.16), radius: 5, y: 3)
        .contentShape(Rectangle())
        .highPriorityGesture(gesture(d, key: key, row: row, rows: rows, unit: unit, width: w, x: x))
        #if os(iOS)
        .onTapGesture { inspect(.init(source:row.stage,drill:d,stage:row.stage,start:d.spanStart,end:d.spanEnd)) }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(d.title(chinese:zh) + "  " + String(start) + "–" + String(end))
        #else
        .onTapGesture {
            gridFocused = true
            if NSEvent.modifierFlags.contains(.command) {
                selection.formSymmetricDifference([item])
            } else {
                selection = [item]
            }
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { showDetails(d) })
        .contextMenu {
            Button(zh ? "训练详情" : "Drill details") { showDetails(d) }
            if selected && selection.count > 1 {
                Button(zh ? "移除所选训练" : "Remove selected drills", role: .destructive, action: removeSelection)
            } else {
                commands(d, stage: row.stage)
            }
        }
        #endif
        .help(d.title(chinese: zh) + (zh ? " · 拖动中间移动，两端调整课次" : " · Drag to move, pull either edge to resize"))
        .offset(x: x + (motion?.dx ?? 0), y: y + (motion?.dy ?? 0))
        .zIndex(motion == nil ? 1 : 10)
    }

    private func grip(_ color: Color, clipped: Bool, leading: Bool) -> some View {
        #if os(iOS)
        Capsule().fill(color.opacity(clipped ? 0.2 : 0.8)).frame(width:3,height:23).frame(width:12)
        #else
        Image(systemName: clipped ? (leading ? "chevron.left" : "chevron.right") : "pause.fill")
            .font(.system(size: 9)).foregroundStyle(color).frame(width: 20, height: 48)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside && !clipped { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
            }
        #endif
    }

    private func gesture(_ d: Grid.Drill, key: String, row: Band, rows: [Band], unit: CGFloat, width: CGFloat, x: CGFloat) -> some Gesture {
        func resolve(_ v: DragGesture.Value) -> Motion? {
            let tx = v.translation.width
            let ty = v.translation.height
            let steps = Int((tx / unit).rounded())
            var m = PhaseMove(source: row.stage, drill: d, stage: row.stage, start: d.spanStart, end: d.spanEnd)
            if (v.startLocation.x - x) <= edge && d.spanStart >= first {
                let dx = min(width - unit + 10, max(CGFloat(first - d.spanStart) * unit, tx))
                m = .init(source: row.stage, drill: d, stage: row.stage, start: min(min(last,d.spanEnd),max(first,d.spanStart + steps)), end: d.spanEnd)
                return Motion(key: key, dx: dx, dy: 0, grow: -dx, move: m)
            }
            if (v.startLocation.x - x) >= width - edge && d.spanEnd <= last {
                let dx = min(CGFloat(last - d.spanEnd) * unit, max(unit - 10 - width,tx))
                m = .init(source: row.stage, drill: d, stage: row.stage, start: d.spanStart, end: min(last,max(max(first,d.spanStart),d.spanEnd + steps)))
                return Motion(key: key, dx: 0, dy: 0, grow: dx, move: m)
            }
            let pointer = v.location.y
            guard let dest = rows.first(where: { pointer >= $0.y && pointer < $0.y + $0.height }) else { return nil }
            let cursor = v.location.x - gutter
            guard cursor >= 0, cursor < unit * CGFloat(sessions.count) else { return nil }
            let delta = max(1 - d.spanStart, min(total - d.spanEnd, steps))
            let lane = max(0,Int((pointer - dest.y - 5) / pitch))
            let index = dest.places.filter { $0.spanStart <= d.spanStart + delta && $0.spanEnd >= d.spanStart + delta && $0.lane < lane && !(dest.stage == row.stage && $0.key == Grid.laneKey(d)) }.count
            m = .init(source: row.stage, drill: d, stage: dest.stage, start: d.spanStart + delta, end: d.spanEnd + delta, index: index)
            return Motion(key: key, dx: tx, dy: ty, grow: 0, move: m)
        }
        return DragGesture(minimumDistance: edge > 20 ? 8 : 3, coordinateSpace: .named("planCanvas"))
            .updating($active) { value, state, transaction in
                transaction.disablesAnimations = true
                state = resolve(value)
            }.onEnded { v in if let motion = resolve(v) { commit(motion.move) } }
    }

    @ViewBuilder private func commands(_ d: Grid.Drill, stage: String) -> some View {
        let length = d.spanEnd - d.spanStart
        Menu(zh ? "移动到" : "Move to") {
            ForEach(1...max(1,total - length), id: \.self) { n in
                Button(zh ? "第 \(n) 节" : "Session \(n)") {
                    commit(.init(source: stage, drill: d, stage: stage, start: n, end: n + length))
                }
            }
        }
        Menu(zh ? "结束课次" : "End at") {
            ForEach(d.spanStart...max(d.spanStart,total), id: \.self) { n in
                Button("\(n)") { commit(.init(source: stage, drill: d, stage: stage, start: d.spanStart, end: n)) }
            }
        }
        Button(zh ? "移除训练" : "Remove drill", role: .destructive) {
            commit(.init(source: stage, drill: d, stage: stage, start: d.spanStart, end: d.spanEnd, remove: true))
        }
    }
}

private struct PhaseDrop: DropDelegate {
    let stage: String
    let sessions: [Int]
    let gutter: CGFloat
    let unit: CGFloat
    @Binding var hover: String?
    let add: (String, Int, String) -> Void
    func session(_ info: DropInfo) -> Int? {
        let i = Int(floor((info.location.x - gutter) / unit))
        return sessions.indices.contains(i) ? sessions[i] : nil
    }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        let n = session(info)
        hover = n.map { stage + String($0) }
        return DropProposal(operation: n == nil ? .forbidden : .copy)
    }
    func dropExited(info: DropInfo) { hover = nil }
    func performDrop(info: DropInfo) -> Bool {
        hover = nil
        guard let n = session(info), let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let callback = add
        let destination = stage
        provider.loadObject(ofClass: NSString.self) { item, _ in
            guard let raw = item as? String else { return }
            DispatchQueue.main.async { callback(raw, n, destination) }
        }
        return true
    }
}

private extension PhaseMove {
    // Replace only the union of source and destination, from one immutable snapshot.
    // The existing resolver fuses consecutive copies when the grid is reloaded.
    func changes(in boxes: [GuidePhaseGrid.Box], total: Int) -> [(GuidePhaseGrid.Box, GuidePhaseGridReplacement)]? {
        guard start >= 1, end >= start, end <= total else { return nil }
        var result: [(GuidePhaseGrid.Box, GuidePhaseGridReplacement)] = []
        for box in boxes {
            let n = box.session
            let origin = source == box.stage && drill.spanStart <= n && n <= drill.spanEnd
            let destination = !remove && stage == box.stage && start <= n && n <= end
            guard origin || destination else { continue }
            guard !box.handChanged else { return nil }
            var items = box.drills
            let old = items.firstIndex { GuidePhaseGrid.sameDrill($0,drill) }
            if origin, let old { items.remove(at: old) }
            if destination && !items.contains(where: { GuidePhaseGrid.sameDrill($0,drill) }) {
                var copy = drill
                copy.spanStart = start
                copy.spanEnd = end
                let position = index ?? (origin ? old : nil) ?? items.count
                items.insert(copy, at: min(max(0,position),items.count))
            }
            if items == box.drills { continue }
            result.append((box, Self.replacement(items, session: n, total: total)))
        }
        return result
    }

    static func replacement(_ items: [GuidePhaseGrid.Drill], session: Int, total: Int) -> GuidePhaseGridReplacement {
        let stored = items.map { item -> GuidePhaseGridDrill in
            var value = item.stored
            value.through = min(total, item.spanEnd)
            return value
        }
        return .init(kind: stored.isEmpty ? .empty : .drills, drills: stored, through: session)
    }
}

// The phase is specific to both age and track. The library's difficulty is
// generated from filing age, so only a real Guide rung can establish a phase fit.
private struct PhasePickerMatch {
    let score: Int
    let reason: String

    static func rank(age: String, track: String, ages: [String], phase: Set<String>,
                     rungs: [String], level: Int?, preference: DrillPreference,
                     favorite: Bool, zh: Bool) -> Self {
        let ageOK = ages.contains(age.uppercased())
        let levelOK = level == (track == "C" ? 1 : track == "B" ? 2 : 3)
        let phaseOK = !phase.isDisjoint(with:rungs)
        guard preference != .never, preference != .less, ageOK || ages.isEmpty else {
            return .init(score:0, reason:"")
        }
        let base: Int
        let label: String
        if ageOK && phaseOK {
            base = 40
            label = zh ? "阶段目标" : "Phase goal"
        } else if ageOK && levelOK {
            base = 30
            label = zh ? "年龄与级别" : "Age and level"
        } else if ageOK && level == nil && rungs.isEmpty {
            base = 20
            label = zh ? "适合该年龄" : "Age match"
        } else if ages.isEmpty && levelOK {
            base = 10
            label = zh ? "级别匹配" : "Level match"
        } else {
            return .init(score:0, reason:"")
        }
        return .init(score:base + (preference == .more ? 2 : 0) + (favorite ? 1 : 0), reason:label)
    }

    static func folded(_ text:String) -> String {
        text.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:.current)
    }

    static func ageTags(_ tags:[String]) -> [String] {
        tags.compactMap { tag in
            var value = tag.uppercased().replacingOccurrences(of:" ",with:"").replacingOccurrences(of:"-",with:"")
            for prefix in ["AGES:","AGE:"] where value.hasPrefix(prefix) { value.removeFirst(prefix.count) }
            if ["ADULT","PRO","SENIOR"].contains(value) { return "ADULT" }
            guard value.first == "U", Int(value.dropFirst()) != nil else { return nil }
            return value
        }
    }

    static func search(_ q:String, names:[String], text:String) -> Int {
        if q.isEmpty { return 1 }
        if names.contains(q) { return 4 }
        if names.contains(where: { $0.hasPrefix(q) }) { return 3 }
        let words = q.split(whereSeparator: \.isWhitespace)
        if names.contains(where: { name in words.allSatisfy { name.contains($0) } }) { return 2 }
        return words.allSatisfy { text.contains($0) } ? 1 : 0
    }
}

private struct PhasePickerRow: Identifiable {
    enum Source { case library(LibraryActivity), personal(DrillItem) }
    let id: String
    let source: Source
    let names: [String]
    let text: String
    let match: PhasePickerMatch
    let profile: AttributeProfile
    var relevance = 1
}
