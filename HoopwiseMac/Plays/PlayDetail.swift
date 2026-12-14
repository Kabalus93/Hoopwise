import SwiftData
import SwiftUI

// THE PLAY PAGE (SPEC.md §4.10; LEDGER PLY-030–049, PLY-050–054): the court is
// the content — the part on show played in place (concept first, a wrinkle or
// variation when picked), its steps as a strip under it (right-click: add,
// move, delete). Beside it the play's facts: kind and court, when and the
// idea, this step's caption and words (edited in place), the parts (rename,
// move, delete), game footage (ClipsList, the Photos library), the source.
// Space plays / pauses and ← → step while the court has focus.

struct PlayDetail: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @Bindable var play: JournalPlay
    var onDeleted: () -> Void = {}

    @State private var partKey: PersistentIdentifier?
    @State private var index = 0
    @State private var playing = false
    @State private var editingDetails = false
    @State private var partSheet: PartSheetMode?
    @State private var deletingPart: JournalPlayPart?
    @State private var deletingStep: JournalPlayStep?
    @State private var confirmingDelete = false
    @State private var legendShown = false
    @State private var exportShown = false
    @State private var pinTick = 0
    @FocusState private var courtFocused: Bool
    @State private var narrow = false
    @State private var factsShown = false

    private enum PartSheetMode: Identifiable {
        case add(JournalPlayPartKind)
        case edit(JournalPlayPart)
        var id: String {
            switch self {
            case .add(let k): "add-\(k.rawValue)"
            case .edit(let p): "edit-\(p.persistentModelID.hashValue)"
            }
        }
    }

    private var part: JournalPlayPart? {
        if let partKey, let p = play.sortedParts.first(where: { $0.persistentModelID == partKey }) { return p }
        return play.conceptPart ?? play.sortedParts.first
    }

    private var steps: [JournalPlayStep] { part?.sortedSteps ?? [] }
    private var currentStep: JournalPlayStep? { steps.indices.contains(index) ? steps[index] : nil }

    var body: some View {
        GeometryReader { geo in
            // Below 720 pt (a list column beside it, a small window) the facts
            // fold behind Details so the court keeps its room.
            if geo.size.width >= 720 {
                HSplitView {
                    stage
                        .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
                    facts
                        .frame(minWidth: 260, idealWidth: 310, maxWidth: 380, maxHeight: .infinity)
                }
                .onAppear { narrow = false }
            } else {
                stage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { narrow = true }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { editSteps() } label: { Label(tr("Edit Steps", "编辑步骤"), systemImage: "pencil.and.outline") }
                    .help(tr("Draw this part's steps in the editor (⌘E)", "在编辑器里画这一部分的步骤 (⌘E)"))
                    .disabled(part == nil)
                    .accessibilityIdentifier("play.editSteps")
                if narrow {
                    Button { factsShown.toggle() } label: { Label(tr("Details", "详情"), systemImage: "sidebar.right") }
                        .help(tr("The play's details, this step's words, parts and footage", "战术资料、这一步的说明、组成和录像"))
                        .popover(isPresented: $factsShown, arrowEdge: .bottom) { facts.frame(width: 340, height: 560) }
                        .accessibilityIdentifier("play.details")
                }
                Button { legendShown = true } label: { Label(tr("Legend", "图例"), systemImage: "info.circle") }
                    .help(tr("What the marks mean", "图上符号的意思"))
                    .popover(isPresented: $legendShown) { PlayLegendPopover() }
                Menu {
                    Button(tr("Edit Details…", "编辑资料…")) { editingDetails = true }
                    let _ = pinTick
                    if PlayActivity.pinnedStep(of: play) == index, part?.kind == .concept {
                        Button(tr("Remove from Today", "从今天页移除")) { PlayActivity.unpin(); pinTick += 1 }
                    } else if part?.kind == .concept {
                        Button(tr("Show This Step on Today", "在今天页显示这一步")) { PlayActivity.pin(play, step: index); pinTick += 1 }
                    }
                    Button(tr("Export Play Sheet…", "导出战术单…")) { exportShown = true }
                        .accessibilityIdentifier("play.exportSheet")
                    Divider()
                    Button(tr("Add a Wrinkle…", "添加变招…")) { partSheet = .add(.wrinkle) }
                    Button(tr("Add a Variation…", "添加变化…")) { partSheet = .add(.variation) }
                    Divider()
                    Button(tr("Delete Play…", "删除战术…"), role: .destructive) { confirmingDelete = true }
                } label: {
                    Label(tr("Play", "战术"), systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("play.more")
            }
        }
        .sheet(isPresented: $editingDetails) { PlayDetailsSheet(play: play) }
        .sheet(isPresented: $exportShown) { PlaySheetExport(play: play).environmentObject(data) }
        .sheet(item: $partSheet) { mode in
            switch mode {
            case .add(let kind):
                PlayPartSheet(mode: .add(play, kind)) { part in partKey = part.persistentModelID; index = 0 }
            case .edit(let part):
                PlayPartSheet(mode: .edit(part))
            }
        }
        .confirmationDialog(tr("Delete this play?", "删除这个战术？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Play", "删除战术"), role: .destructive, action: deletePlay)
        } message: {
            Text(tr("Its parts and steps go with it. Edit ▸ Undo brings it back.", "它的部分和步骤一起删除。可用“编辑 ▸ 撤销”恢复。"))
        }
        .confirmationDialog(tr("Delete this part?", "删除这一部分？"),
                            isPresented: Binding(get: { deletingPart != nil }, set: { if !$0 { deletingPart = nil } }),
                            titleVisibility: .visible, presenting: deletingPart) { part in
            Button(tr("Delete \(part.name)", "删除 \(part.name)"), role: .destructive) { delete(part) }
        } message: { _ in
            Text(tr("Its steps go with it. Edit ▸ Undo brings it back.", "它的步骤一起删除。可用“编辑 ▸ 撤销”恢复。"))
        }
        .confirmationDialog(tr("Delete this step?", "删除这一步？"),
                            isPresented: Binding(get: { deletingStep != nil }, set: { if !$0 { deletingStep = nil } }),
                            titleVisibility: .visible, presenting: deletingStep) { step in
            Button(tr("Delete Step", "删除这一步"), role: .destructive) { delete(step) }
        }
        .focusedSceneValue(\.playCommands, PlayCommands(
            playPause: { playing.toggle() },
            editSteps: { editSteps() },
            exportSheet: { exportShown = true },
            previous: index > 0 ? { go(index - 1) } : nil,
            next: index < steps.count - 1 ? { go(index + 1) } : nil,
            editDetails: { editingDetails = true },
            addWrinkle: { partSheet = .add(.wrinkle) },
            addVariation: { partSheet = .add(.variation) },
            delete: { confirmingDelete = true }))
        .onAppear {
            PlayActivity.opened(play)
            if let pinned = PlayActivity.pinnedStep(of: play) { index = pinned }
            index = max(0, min(index, steps.count - 1))
            #if DEBUG
            // HOOPWISE_MAC_PLAY_EDIT=1 opens the editor window on this play.
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_PLAY_EDIT"] == "1" { editSteps() }
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_PLAY_EXPORT"] == "1" { exportShown = true }
            #endif
        }
    }

    // MARK: - The court

    private var stage: some View {
        VStack(spacing: 12) {
            if steps.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Steps", "还没有步骤"), systemImage: "sportscourt")
                } actions: {
                    Button(tr("Add a Step", "添加一步")) { addStep(after: nil) }
                }
            } else {
                PlayPlayer(steps: steps.map(PlayPlayer.Step.init), court: play.court, index: $index,
                           autoplay: false, title: partTitle, playing: $playing, showsText: false)
                    .focusable()
                    .focused($courtFocused)
                    .focusEffectDisabled()
                    .onKeyPress(.space) { playing.toggle(); return .handled }
                    .onKeyPress(.leftArrow) { go(index - 1); return .handled }
                    .onKeyPress(.rightArrow) { go(index + 1); return .handled }
                    .onTapGesture { courtFocused = true }
                stepStrip
            }
        }
        .padding(20)
    }

    private var partTitle: String {
        guard let part else { return "" }
        if part.kind == .concept { return jp(JournalPlayPartKind.concept.label) }
        return part.name
    }

    private var stepStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(steps.enumerated()), id: \.element.persistentModelID) { i, step in
                    VStack(spacing: 4) {
                        JournalPlayThumbnail(diagram: step.diagram, court: play.court, width: 96, height: 76)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(i == index ? Color.accentColor : .clear, lineWidth: 2))
                        Text(step.caption.isEmpty ? tr("Step \(i + 1)", "第 \(i + 1) 步") : step.caption)
                            .font(.caption).lineLimit(1).frame(width: 96)
                            .foregroundStyle(i == index ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { go(i); editSteps() }
                    .onTapGesture { go(i) }
                    .contextMenu {
                        Button(tr("Edit Drawing…", "编辑图…")) { go(i); editSteps() }
                        Button(tr("Add a Step After", "在后面添加一步")) { addStep(after: step) }
                        Button(tr("Move Earlier", "前移")) { move(step, by: -1) }.disabled(i == 0)
                        Button(tr("Move Later", "后移")) { move(step, by: 1) }.disabled(i == steps.count - 1)
                        Divider()
                        Button(tr("Delete Step…", "删除这一步…"), role: .destructive) { deletingStep = step }
                            .disabled(steps.count == 1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(i == index ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("play.step")
                }
                Button { addStep(after: steps.last) } label: {
                    Label(tr("Add a Step", "添加一步"), systemImage: "plus")
                        .frame(width: 96, height: 76)
                        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.secondary))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("play.addStep")
            }
            .padding(.vertical, 2)
        }
        .frame(height: 104)
    }

    private func go(_ i: Int) {
        guard steps.indices.contains(i) else { return }
        playing = false
        index = i
    }

    // MARK: - The facts

    private var facts: some View {
        Form {
            Section {
                LabeledContent(tr("What it does", "作用"), value: jp(play.category.label))
                LabeledContent(tr("Court", "场地"), value: jp(play.court.label))
                if !play.situation.isEmpty { paragraph(tr("When", "使用时机"), play.situation) }
                if !play.concept.isEmpty { paragraph(tr("The idea", "思路"), play.concept) }
                Button(tr("Edit Details…", "编辑资料…")) { editingDetails = true }
                    .accessibilityIdentifier("play.editDetails")
            }
            if let step = currentStep {
                Section(tr("This step", "这一步")) {
                    TextField(tr("Caption", "标题"), text: Binding(get: { step.caption }, set: { step.caption = $0; try? context.save() }),
                              prompt: Text(tr("Caption", "标题")))
                        .labelsHidden()
                        .font(.headline)
                        .accessibilityIdentifier("play.step.caption")
                    TextField(tr("What happens", "怎么跑"), text: Binding(get: { step.text }, set: { step.text = $0; try? context.save() }),
                              prompt: Text(tr("What happens in this step", "这一步怎么跑")), axis: .vertical)
                        .labelsHidden()
                        .lineLimit(2...8)
                        .accessibilityIdentifier("play.step.text")
                }
            }
            Section(tr("Parts", "组成")) {
                ForEach(play.sortedParts) { p in partRow(p) }
                HStack {
                    Button(tr("Add a Wrinkle…", "添加变招…")) { partSheet = .add(.wrinkle) }
                    Button(tr("Add a Variation…", "添加变化…")) { partSheet = .add(.variation) }
                }
            }
            Section(tr("Game footage", "比赛录像")) {
                ClipsList(owner: .play(play.planRef.key), canEdit: true)
            }
            if !ReelStore.shared.reels(sentTo: .play, ref: play.planRef.key).isEmpty {
                Section(tr("Reels", "剪辑")) { ReelsSentList(kind: .play, ref: play.planRef.key) }
                    .accessibilityIdentifier("reels.sent")
            }
            if !play.source.isEmpty {
                Section(tr("Source", "来源")) {
                    if let link = play.sourceURL.flatMap(URL.init(string:)), link.scheme?.hasPrefix("http") == true {
                        Link(play.source, destination: link)
                    } else {
                        Text(play.source).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("play.facts")
    }

    private func paragraph(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func partRow(_ p: JournalPlayPart) -> some View {
        let same = play.parts(p.kind)
        let i = same.firstIndex { $0 === p } ?? 0
        let on = p.persistentModelID == part?.persistentModelID
        return HStack(spacing: 10) {
            JournalPlayThumbnail(diagram: p.sortedSteps.first?.diagram, court: play.court, width: 56, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(jp(p.kind == .concept ? JournalPlayPartKind.concept.label : (p.kind == .wrinkle ? "Wrinkles" : "Variations")))
                    .font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                Text(p.name.isEmpty ? play.name : p.name).font(.body.weight(on ? .semibold : .regular))
                if !p.notes.isEmpty { Text(p.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                Text(tr("\(p.sortedSteps.count) steps", "\(p.sortedSteps.count) 步")).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if on { Image(systemName: "play.circle.fill").foregroundStyle(Color.accentColor) }
        }
        .contentShape(Rectangle())
        .onTapGesture { partKey = p.persistentModelID; index = 0; playing = p.kind != .concept }
        .contextMenu {
            Button(tr("Rename…", "重命名…")) { partSheet = .edit(p) }
            if p.kind != .concept {
                Button(tr("Move Up", "上移")) { play.movePart(p, by: -1); try? context.save() }.disabled(i == 0)
                Button(tr("Move Down", "下移")) { play.movePart(p, by: 1); try? context.save() }.disabled(i == same.count - 1)
                Divider()
                Button(tr("Delete…", "删除…"), role: .destructive) { deletingPart = p }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("play.part")
    }

    /// The play editor window, on this part and step.
    private func editSteps() {
        guard let part else { return }
        playing = false
        let index = play.sortedParts.firstIndex { $0 === part } ?? 0
        openWindow(id: PlayEditorWindow.id, value: PlayEditorTarget(play: play.planRef.key, part: index, step: self.index))
    }

    // MARK: - Writes (each one undoable)

    private func addStep(after step: JournalPlayStep?) {
        guard let part else { return }
        let new = part.addStep(after: step, in: context)
        try? context.save()
        index = part.sortedSteps.firstIndex { $0 === new } ?? index
        let context = context
        undoManager?.registerUndo(withTarget: data) { _ in
            context.delete(new)
            part.renumberSteps()
            try? context.save()
        }
        undoManager?.setActionName(tr("Add Step", "添加步骤"))
    }

    private func move(_ step: JournalPlayStep, by offset: Int) {
        guard let part else { return }
        part.moveStep(step, by: offset)
        try? context.save()
        index = part.sortedSteps.firstIndex { $0 === step } ?? index
        let context = context
        undoManager?.registerUndo(withTarget: data) { _ in part.moveStep(step, by: -offset); try? context.save() }
        undoManager?.setActionName(tr("Move Step", "移动步骤"))
    }

    private func delete(_ step: JournalPlayStep) {
        guard let part else { return }
        let snapshot = JournalPlayStepSnapshot(step)
        context.delete(step)
        part.renumberSteps()
        try? context.save()
        index = max(0, min(index, part.sortedSteps.count - 1))
        let context = context
        undoManager?.registerUndo(withTarget: data) { _ in
            _ = snapshot.restore(in: context, into: part)
            try? context.save()
        }
        undoManager?.setActionName(tr("Delete Step", "删除步骤"))
        deletingStep = nil
    }

    private func delete(_ p: JournalPlayPart) {
        let snapshot = JournalPlayPartSnapshot(p)
        if partKey == p.persistentModelID { partKey = nil; index = 0 }
        context.delete(p)
        try? context.save()
        let context = context
        let play = play
        undoManager?.registerUndo(withTarget: data) { _ in
            _ = snapshot.restore(in: context, into: play)
            try? context.save()
        }
        undoManager?.setActionName(tr("Delete Part", "删除部分"))
        deletingPart = nil
    }

    private func deletePlay() {
        let snapshot = JournalPlaySnapshot(play)
        context.delete(play)
        try? context.save()
        let context = context
        undoManager?.registerUndo(withTarget: data) { _ in
            snapshot.restore(in: context)
            try? context.save()
        }
        undoManager?.setActionName(tr("Delete Play", "删除战术"))
        onDeleted()
    }
}
