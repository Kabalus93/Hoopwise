import SwiftData
import SwiftUI

// PLAYS (SPEC.md §4.10; LEDGER PLY-001–016): the library arranged by WHAT A
// PLAY DOES — two halves, Offense and Defense, each made of groups (Transition,
// Set series, Triggers, Actions, Concepts, Motion, Against a zone, Dead ball ·
// Man, Zone, Press), then Other. Grid (shelves of large drawings; hovering a
// tile plays its first step) or List (a column beside the play). The toolbar's
// menu shows one half or one group; search covers the whole library. Right-
// click: Open, Move to ▸, Delete (undo with ⌘Z). File ▸ New Play ⌃⌘P.

/// What the library shows: everything, one half, or one group.
enum PlaysShown: Hashable {
    case all
    case side(JournalPlaySide)
    case group(JournalPlayGroup)

    /// The kind a new play starts as.
    var suggestedKind: JournalPlayCategory? {
        switch self {
        case .all, .side(.offense): nil
        case .side(.defense): .manDefense
        case .group(let group): group.kinds.first
        }
    }

    func includes(_ group: JournalPlayGroup) -> Bool {
        switch self {
        case .all: true
        case .side(let side): group.side == side
        case .group(let g): g == group
        }
    }
}

struct PlaysPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var plays: [JournalPlay]
    let model: WindowModel
    @SceneStorage("plays.selected") private var selectedKey = ""
    @AppStorage("mac.plays.layout") private var layout = "grid"
    @State private var shown: PlaysShown = .all
    @State private var query = ""
    @State private var creating = false
    @State private var deleting: JournalPlay?
    @State private var restoredCount: Int?
    @State private var debugOpened = false

    private var selected: JournalPlay? {
        selectedKey.isEmpty ? nil : plays.first { $0.planRef.key == selectedKey }
    }

    private var found: [JournalPlay] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return plays }
        return plays.filter { SearchText.matches($0.name, q) || SearchText.matches($0.situation, q) || SearchText.matches($0.concept, q) }
    }

    private var shelves: [JournalPlayShelf<JournalPlay>] {
        JournalPlayShelf.shelves(found) { $0.category }.filter { shown.includes($0.group) || !query.isEmpty }
    }

    var body: some View {
        Group {
            if plays.isEmpty {
                emptyLibrary
            } else if layout == "list" {
                HStack(spacing: 0) {
                    list.frame(width: 280)
                    Divider()
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if let play = selected {
                PlayDetail(play: play, onDeleted: { selectedKey = "" }).id(play.planRef.key)
            } else {
                grid
            }
        }
        .takingOpen(model) { route in
            guard case .play(let key) = route else { return false }
            selectedKey = key
            return true
        }
        .navigationTitle(selected.map { $0.name } ?? tr("Plays", "战术"))
        .navigationSubtitle(tr("\(plays.count) plays", "\(plays.count) 个战术"))
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search plays", "搜索战术")))
        .toolbar { toolbar }
        .sheet(isPresented: $creating) {
            NewPlaySheet(suggested: shown.suggestedKind) { play in selectedKey = play.planRef.key }
        }
        .confirmationDialog(tr("Delete this play?", "删除这个战术？"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { play in
            Button(tr("Delete Play", "删除战术"), role: .destructive) { delete(play) }
        } message: { _ in
            Text(tr("Its parts and steps go with it. Edit ▸ Undo brings it back.", "它的部分和步骤一起删除。可用“编辑 ▸ 撤销”恢复。"))
        }
        .alert(restoredTitle, isPresented: Binding(get: { restoredCount != nil }, set: { if !$0 { restoredCount = nil } })) {
            Button(tr("OK", "好")) { restoredCount = nil }
        }
        .focusedSceneValue(\.playLibraryCommands, PlayLibraryCommands(new: { creating = true }))
        .task {
            JournalPlayLibrary.seedIfNeeded(context)
            JournalPlayLibrary.removeDuplicateStarters(context)
            JournalPlayLibrary.repairHandoffs(context)
            if model.pendingNewPlay { model.pendingNewPlay = false; creating = true }
            #if DEBUG
            // After launch's own rebuilds (language, HOOPWISE_MAC_PLACE).
            try? await Task.sleep(for: .milliseconds(1500))
            for _ in 0..<30 where !debugOpened {
                MacPlaysDebug.open(plays: plays, done: &debugOpened, select: { selectedKey = $0 }, layout: { layout = $0 })
                try? await Task.sleep(for: .milliseconds(200))
            }
            #endif
        }
        .onChange(of: model.pendingNewPlay) { _, now in if now { model.pendingNewPlay = false; creating = true } }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            if layout == "grid", selected != nil {
                Button { selectedKey = "" } label: { Label(tr("All Plays", "全部战术"), systemImage: "square.grid.2x2").labelStyle(.titleAndIcon) }
                    .help(tr("Back to the library", "回到战术库"))
                    .accessibilityIdentifier("plays.back")
            }
        }
        ToolbarItemGroup {
            if layout == "list" || selected == nil {
                filterMenu
            }
            Picker(tr("View", "显示"), selection: $layout) {
                Label(tr("Grid", "网格"), systemImage: "square.grid.2x2").tag("grid")
                Label(tr("List", "列表"), systemImage: "list.bullet").tag("list")
            }
            .pickerStyle(.segmented)
            .help(tr("Grid or list", "网格或列表"))
            .accessibilityIdentifier("plays.layout")
            Menu {
                PlayThemeMenu()
                Toggle(tr("Advantage Map", "优势图"), isOn: Binding(get: { PlayAdvantageStore.shared.isOn },
                                                                  set: { PlayAdvantageStore.shared.isOn = $0 }))
                Divider()
                Button(tr("Add the Starter Plays Again", "重新加入入门战术")) { restoreStarters() }
            } label: {
                Label(tr("View Options", "显示选项"), systemImage: "slider.horizontal.3")
            }
            .help(tr("Drawing style, advantage map, starter plays", "绘图样式、优势图、入门战术"))
            .accessibilityIdentifier("plays.more")
            Button { creating = true } label: { Label(tr("New Play", "新建战术"), systemImage: "plus") }
                .help(tr("New Play (⌃⌘P)", "新建战术 (⌃⌘P)"))
                .accessibilityIdentifier("plays.new")
        }
    }

    private var filterMenu: some View {
        let all = JournalPlayShelf.shelves(plays) { $0.category }
        let counts = Dictionary(uniqueKeysWithValues: all.map { ($0.group, $0.count) })
        func count(_ side: JournalPlaySide) -> Int { side.groups.reduce(0) { $0 + (counts[$1] ?? 0) } }
        let title: String = switch shown {
        case .all: tr("All Plays", "全部战术")
        case .side(let side): jp(side.title)
        case .group(let group): jp(group.title)
        }
        return Menu {
            Button(tr("All Plays", "全部战术") + "  \(plays.count)") { shown = .all }
            ForEach(JournalPlaySide.allCases) { side in
                Section(jp(side.title)) {
                    Button((side == .offense ? tr("All Offense", "全部进攻") : tr("All Defense", "全部防守")) + "  \(count(side))") { shown = .side(side) }
                    ForEach(side.groups) { group in
                        Button(jp(group.title) + "  \(counts[group] ?? 0)") { shown = .group(group) }
                    }
                }
            }
            Divider()
            Button(jp(JournalPlayGroup.other.title) + "  \(counts[.other] ?? 0)") { shown = .group(.other) }
        } label: {
            Label(title, systemImage: "line.3.horizontal.decrease.circle")
        }
        .help(tr("Show one half or one group", "只显示进攻、防守或某一组"))
        .accessibilityIdentifier("plays.filter")
    }

    // MARK: - Grid (TV)

    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if shelves.isEmpty {
                    ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
                }
                ForEach(sideGroups, id: \.title) { side in
                    if let title = side.header {
                        Text(title).font(.largeTitle.weight(.bold)).padding(.top, 4)
                    }
                    ForEach(side.shelves) { shelf in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Label(jp(shelf.group.title), systemImage: shelf.group.symbol).font(.title3.weight(.semibold))
                                Text("\(shelf.count)").foregroundStyle(.secondary)
                            }
                            Text(jp(shelf.group.blurb)).font(.callout).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 16)], alignment: .leading, spacing: 18) {
                                ForEach(shelf.items) { play in
                                    PlayTile(play: play, kind: shelf.kinds.count > 1 ? jp(play.category.label) : nil)
                                        .onTapGesture { selectedKey = play.planRef.key }
                                        .draggable(PlanDrop.payload(.play(play.planRef)))
                                        .contextMenu { playMenu(play) }
                                }
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("plays.shelf.\(shelf.group.rawValue)")
                    }
                }
                if placedByName > 0 && query.isEmpty {
                    Text(tr("\(placedByName) plays were placed by their name. Right-click a play ▸ Move to, to file it elsewhere.",
                            "有 \(placedByName) 个战术是按名称归类的。右键点战术 ▸ 移到，可以改放别处。"))
                        .font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("plays.placedByName")
                }
            }
            .padding(24)
        }
    }

    private struct SideGroup {
        let title: String
        let header: String?
        let shelves: [JournalPlayShelf<JournalPlay>]
    }

    /// Offense, Defense and Other, each with its shelves (headers only when
    /// the whole library is shown).
    private var sideGroups: [SideGroup] {
        let showHeaders = shown == .all && query.isEmpty
        var out: [SideGroup] = JournalPlaySide.allCases.map { side in
            SideGroup(title: side.rawValue, header: showHeaders ? jp(side.title) : nil,
                      shelves: shelves.filter { $0.group.side == side })
        }
        out.append(SideGroup(title: "other", header: nil, shelves: shelves.filter { $0.group.side == nil }))
        return out.filter { !$0.shelves.isEmpty }
    }

    private var placedByName: Int { plays.filter(\.isPlacedByName).count }

    // MARK: - List

    private var list: some View {
        List(selection: Binding(get: { selected?.planRef.key }, set: { selectedKey = $0 ?? "" })) {
            ForEach(shelves) { shelf in
                Section(jp(shelf.group.title)) {
                    ForEach(shelf.items) { play in
                        HStack(spacing: 10) {
                            JournalPlayThumbnail(diagram: play.conceptPart?.sortedSteps.first?.diagram, court: play.court, width: 64, height: 54)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(play.name).font(.body.weight(.semibold)).lineLimit(1)
                                Text(jp(play.category.label)).font(.caption).foregroundStyle(.secondary)
                                JournalPlayContents(play: play).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                        .tag(play.planRef.key)
                        .contextMenu { playMenu(play) }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("plays.row")
                    }
                }
            }
        }
        .listStyle(.inset)
        .accessibilityIdentifier("plays.list")
    }

    @ViewBuilder
    private var detail: some View {
        if let play = selected {
            PlayDetail(play: play, onDeleted: { selectedKey = "" }).id(play.planRef.key)
        } else {
            ContentUnavailableView(tr("Choose a Play", "选择一个战术"), systemImage: "sportscourt",
                                   description: Text(tr("\(plays.count) plays", "共 \(plays.count) 个战术")))
        }
    }

    // MARK: - Menus and actions

    @ViewBuilder
    private func playMenu(_ play: JournalPlay) -> some View {
        Button(tr("Open", "打开")) { selectedKey = play.planRef.key }
        Menu(tr("Move to", "移到")) {
            ForEach(JournalPlayGroup.allCases) { group in
                if group.kinds.count > 1 {
                    Section(jp(group.title)) {
                        ForEach(group.kinds) { kind in moveButton(play, kind) }
                    }
                } else if let kind = group.kinds.first {
                    moveButton(play, kind)
                }
            }
        }
        Divider()
        Button(tr("Delete Play…", "删除战术…"), role: .destructive) { deleting = play }
    }

    private func moveButton(_ play: JournalPlay, _ kind: JournalPlayCategory) -> some View {
        Button {
            let before = play.categoryRaw
            play.category = kind
            try? context.save()
            undoManager?.registerUndo(withTarget: data) { [context] _ in play.categoryRaw = before; try? context.save() }
            undoManager?.setActionName(tr("Move Play", "移动战术"))
        } label: {
            if play.category == kind { Label(jp(kind.label), systemImage: "checkmark") } else { Text(jp(kind.label)) }
        }
    }

    private func delete(_ play: JournalPlay) {
        let snapshot = JournalPlaySnapshot(play)
        if selectedKey == play.planRef.key { selectedKey = "" }
        context.delete(play)
        try? context.save()
        let context = context
        undoManager?.registerUndo(withTarget: data) { _ in
            snapshot.restore(in: context)
            try? context.save()
        }
        undoManager?.setActionName(tr("Delete Play", "删除战术"))
        deleting = nil
    }

    private func restoreStarters() {
        restoredCount = JournalPlayLibrary.restoreStarters(context)
        try? context.save()
    }

    private var restoredTitle: String {
        guard let n = restoredCount else { return "" }
        return n == 0 ? tr("Every starter play is already in the library.", "入门战术都已在库中。")
                      : tr("\(n) starter plays added.", "加入了 \(n) 个入门战术。")
    }

    private var emptyLibrary: some View {
        ContentUnavailableView {
            Label(tr("No Plays Yet", "还没有战术"), systemImage: "sportscourt")
        } description: {
            Text(tr("Draw your own, or start from seven classic plays.", "自己画，或从七个经典战术开始。"))
        } actions: {
            Button(tr("Add the Starter Plays", "加入入门战术")) { restoreStarters() }
            Button(tr("New Play", "新建战术")) { creating = true }
        }
    }
}

/// A play in the grid: its first step drawn large (hovering plays it), its
/// name, its kind where a shelf holds several, and what it holds.
struct PlayTile: View {
    let play: JournalPlay
    var kind: String?
    @State private var hovering = false
    @State private var hoverStart = Date.now

    var body: some View {
        let first = play.conceptPart?.sortedSteps.first?.diagram ?? JournalPlayDiagram()
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if hovering {
                    let length = PlayScrub.duration(first)
                    TimelineView(.animation) { t in
                        let p = t.date.timeIntervalSince(hoverStart) / length
                        JournalPlayDiagramView(diagram: first, court: play.court,
                                               frame: JournalPlayMath.frame(first, at: p.truncatingRemainder(dividingBy: 1.3), court: play.court))
                    }
                } else {
                    JournalPlayDiagramView(diagram: first, court: play.court)
                }
            }
            .aspectRatio(JournalPlayCourt.aspectRatio(play.court), contentMode: .fit)
            .padding(6)
            .frame(maxWidth: .infinity)
            .frame(height: 170)
            .background(JPalette.courtTile, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(hovering ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.18)))
            if let kind {
                Text(kind).font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
            }
            Text(play.name).font(.headline).lineLimit(1)
            if !play.situation.isEmpty {
                Text(play.situation).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            JournalPlayContents(play: play).font(.caption).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onHover { now in
            hovering = now
            if now { hoverStart = .now }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plays.tile")
    }
}

// MARK: - Commands

struct PlayLibraryCommands {
    var new: () -> Void
}

struct PlayCommands {
    var playPause: () -> Void
    var editSteps: () -> Void
    var exportSheet: () -> Void
    var previous: (() -> Void)?
    var next: (() -> Void)?
    var editDetails: () -> Void
    var addWrinkle: () -> Void
    var addVariation: () -> Void
    var delete: () -> Void
}

extension FocusedValues {
    @Entry var playLibraryCommands: PlayLibraryCommands?
    @Entry var playCommands: PlayCommands?
}

/// Menu bar ▸ Play (SPEC.md §5): enabled with a play in the key window.
struct PlayMenu: Commands {
    @FocusedValue(\.playCommands) private var play
    @FocusedValue(\.stepEditor) private var editor

    var body: some Commands {
        CommandMenu(tr("Play", "战术")) {
            Button(tr("Play / Pause", "播放 / 暂停")) { if let editor { editor.togglePlay() } else { play?.playPause() } }
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(play == nil && editor == nil)
            Button(tr("Previous Step", "上一步")) { if let editor { editor.show(editor.current - 1) } else { play?.previous?() } }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(editor.map { $0.current == 0 } ?? (play?.previous == nil))
            Button(tr("Next Step", "下一步")) { if let editor { editor.show(editor.current + 1) } else { play?.next?() } }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(editor.map { $0.current >= $0.steps.count - 1 } ?? (play?.next == nil))
            Divider()
            Button(tr("Edit Steps…", "编辑步骤…")) { play?.editSteps() }
                .keyboardShortcut("e")
                .disabled(play == nil || editor != nil)
            Button(tr("Export Play Sheet…", "导出战术单…")) { play?.exportSheet() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(play == nil)
            Button(tr("Add Step", "添加一步")) { editor?.addStep() }
                .keyboardShortcut("=", modifiers: [.command, .shift])
                .disabled(editor == nil)
            Button(tr("Delete Step", "删除这一步")) { editor?.deleteStep() }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(editor.map { $0.steps.count < 2 } ?? true)
            Menu(tr("Tools", "工具")) {
                ForEach(EditorTool.allCases) { tool in
                    Button(jp(tool.label) + "    " + String(tool.key).uppercased()) { editor?.tool = tool }
                        .disabled(editor == nil || !(editor?.tools.flatMap { $0 }.contains(tool) ?? false))
                }
            }
            Button(tr("Lanes", "分道线")) { editor?.toggleLanes() }.disabled(editor == nil)
            Divider()
            Button(tr("Edit Details…", "编辑资料…")) { play?.editDetails() }
                .keyboardShortcut("l")
                .disabled(play == nil)
            Button(tr("Add a Wrinkle…", "添加变招…")) { play?.addWrinkle() }.disabled(play == nil)
            Button(tr("Add a Variation…", "添加变化…")) { play?.addVariation() }.disabled(play == nil)
            Divider()
            Menu(tr("Drawing Style", "绘图样式")) { PlayThemeMenu() }
            Divider()
            Button(tr("Delete Play…", "删除战术…")) { play?.delete() }.disabled(play == nil)
        }
    }
}

#if DEBUG
/// HOOPWISE_MAC_PLAY=first|<name> opens a play; HOOPWISE_MAC_PLAYS_LAYOUT=list.
@MainActor
enum MacPlaysDebug {
    static func open(plays: [JournalPlay], done: inout Bool, select: (String) -> Void, layout: (String) -> Void) {
        guard !done, !plays.isEmpty else { return }
        done = true
        let env = ProcessInfo.processInfo.environment
        if let l = env["HOOPWISE_MAC_PLAYS_LAYOUT"] { layout(l) }
        guard let which = env["HOOPWISE_MAC_PLAY"] else { return }
        let play = which == "first" ? plays.first : plays.first { $0.name.localizedCaseInsensitiveContains(which) || $0.starterKey == which }
        if let play { select(play.planRef.key) }
    }
}
#endif
