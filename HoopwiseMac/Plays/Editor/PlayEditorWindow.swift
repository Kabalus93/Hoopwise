import SwiftData
import SwiftUI

// THE PLAY EDITOR WINDOW (SPEC.md §2, §4.10; LEDGER PLY-110…): a play's part
// drawn in a window of its own — "Edit Steps" or a double-click on a step of
// the play page opens it on that step; it comes back on relaunch on the same
// step. Changes are kept as they happen (no Done, nothing to lose; Edit ▸
// Undo takes each back), written onto the part's step records in order —
// steps added, moved and deleted as the strip says. "Wrinkle from here" /
// "Variation from here" start a new part where the step on screen leaves
// everyone and the window turns to it.

struct PlayEditorTarget: Codable, Hashable {
    /// The play's plan key (starter or creation time — the same on every device).
    var play: String
    /// The part, by its place in the play's parts (concept first).
    var part: Int
    var step: Int
}

struct PlayEditorWindow: View {
    static let id = "playEditor"
    @Environment(\.modelContext) private var context
    @Query private var plays: [JournalPlay]
    let target: PlayEditorTarget

    @State private var partIndex: Int?
    @State private var model: StepEditorModel?
    @State private var records: [UUID: JournalPlayStep] = [:]
    @State private var pendingWrite: Task<Void, Never>?
    @State private var branching: JournalPlayPartKind?
    @State private var branchName = ""

    private var play: JournalPlay? { plays.first { $0.planRef.key == target.play } }
    private var part: JournalPlayPart? {
        guard let play else { return nil }
        let parts = play.sortedParts
        let i = partIndex ?? target.part
        return parts.indices.contains(i) ? parts[i] : play.conceptPart
    }

    var body: some View {
        Group {
            if let model, let play, let part {
                StepEditorView(model: model) { extras(play, part) }
                    .navigationTitle(play.name)
                    .navigationSubtitle(part.kind == .concept ? jp(JournalPlayPartKind.concept.label) : part.name)
            } else if play == nil, !plays.isEmpty {
                ContentUnavailableView(tr("This Play Is Gone", "这个战术已删除"), systemImage: "sportscourt",
                                       description: Text(tr("It was deleted on this Mac or another device.", "它已在这台 Mac 或其他设备上删除。")))
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .onAppear(perform: load)
        .onChange(of: plays.count) { _, _ in if model == nil { load() } }
        .onDisappear { writeNow() }
        .alert(branching == .variation ? tr("New Variation", "新变化") : tr("New Wrinkle", "新变招"),
               isPresented: Binding(get: { branching != nil }, set: { if !$0 { branching = nil } })) {
            TextField(tr("Name", "名称"), text: $branchName)
            Button(tr("Create", "创建")) { createBranch() }
            Button(tr("Cancel", "取消"), role: .cancel) { branching = nil }
        } message: {
            Text(tr("It starts where this step leaves everyone.", "从这一步结束时的位置开始。"))
        }
    }

    // MARK: - The host's controls

    @ViewBuilder
    private func extras(_ play: JournalPlay, _ part: JournalPlayPart) -> some View {
        Section(tr("Play", "战术")) {
            Picker(tr("Part", "部分"), selection: Binding(
                get: { play.sortedParts.firstIndex { $0 === part } ?? 0 },
                set: { switchTo($0) })) {
                ForEach(Array(play.sortedParts.enumerated()), id: \.offset) { i, p in
                    Text(p.kind == .concept ? jp(JournalPlayPartKind.concept.label) + " · " + p.name : p.name).tag(i)
                }
            }
            .accessibilityIdentifier("editor.part")
            Button(tr("Wrinkle from Here…", "从这里开始变招…")) { branchName = ""; branching = .wrinkle }
                .accessibilityIdentifier("editor.branch.wrinkle")
            Button(tr("Variation from Here…", "从这里开始变化…")) { branchName = ""; branching = .variation }
                .accessibilityIdentifier("editor.branch.variation")
            Menu(tr("Drawing Style", "绘图样式")) { PlayThemeMenu() }
            Toggle(tr("Lanes", "分道线"), isOn: Binding(get: { model?.diagram.lanes ?? false }, set: { _ in model?.toggleLanes() }))
                .accessibilityIdentifier("editor.lanes")
        }
    }

    // MARK: - Load and keep

    private func load() {
        guard model == nil, let play, let part else { return }
        let steps = part.sortedSteps
        var map: [UUID: JournalPlayStep] = [:]
        let values = steps.map { record -> StepEditorModel.Step in
            let step = StepEditorModel.Step(diagram: record.diagram, caption: record.caption, text: record.text)
            map[step.id] = record
            return step
        }
        records = map
        let m = StepEditorModel(court: play.court, steps: values, current: partIndex == nil ? target.step : 0, isDrill: false)
        #if DEBUG
        // HOOPWISE_MAC_EDITOR_DEMO=1: man defense and a line selected, on
        // screen only (set before the editor keeps anything).
        if ProcessInfo.processInfo.environment["HOOPWISE_MAC_EDITOR_DEMO"] == "1" {
            m.setDefense(.man)
            if !m.diagram.actions.isEmpty { m.selection = .action(0) }
        }
        if ProcessInfo.processInfo.environment["HOOPWISE_MAC_EDITOR_INK"] == "1" {
            m.annotating = true
            m.addInk((0...24).map { i in CGPoint(x: 260 + Double(i) * 14, y: 420 - sin(Double(i) / 4) * 60) }, width: 840)
        }
        #endif
        m.onChange = { _ in scheduleWrite() }
        if values.isEmpty { scheduleWrite() }   // a part with no step gets its first one written
        model = m
    }

    private func scheduleWrite() {
        pendingWrite?.cancel()
        pendingWrite = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            writeNow()
        }
    }

    /// The part's step records become the editor's steps, in order.
    private func writeNow() {
        pendingWrite?.cancel()
        pendingWrite = nil
        guard let model, let part, let play else { return }
        PlayEditorWriter.write(model.keptSteps, records: &records, part: part, context: context)
        PlayActivity.edited(play)
    }

    private func switchTo(_ index: Int) {
        writeNow()
        model?.undoManager?.removeAllActions()
        partIndex = index
        model = nil
        records = [:]
        load()
    }

    private func createBranch() {
        guard let kind = branching, let play, let model else { return }
        let name = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        branching = nil
        guard !name.isEmpty else { return }
        writeNow()
        let start = JournalPlayMath.startOfNextStep(after: model.diagram, court: play.court)
        let new = play.addPart(kind, name: name, start: start, in: context)
        try? context.save()
        switchTo(play.sortedParts.firstIndex { $0 === new } ?? 0)
    }
}

/// Writes the editor's steps onto a part's step records: existing ones by the
/// editor's step id, new ones inserted, the order set, records the editor no
/// longer holds deleted. Only what changed is written.
@MainActor
enum PlayEditorWriter {
    static func write(_ steps: [StepEditorModel.Step], records: inout [UUID: JournalPlayStep],
                      part: JournalPlayPart, context: ModelContext) {
        var kept = Set<PersistentIdentifier>()
        for (order, step) in steps.enumerated() {
            let record: JournalPlayStep
            if let existing = records[step.id], existing.modelContext != nil, existing.part === part {
                record = existing
            } else {
                record = JournalPlayStep(order: order)
                context.insert(record)
                part.steps?.append(record)
                records[step.id] = record
            }
            kept.insert(record.persistentModelID)
            if record.order != order { record.order = order }
            let caption = step.caption.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = step.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if record.caption != caption { record.caption = caption }
            if record.text != text { record.text = text }
            if record.diagram != step.diagram { record.diagram = step.diagram }
        }
        for record in part.steps ?? [] where !kept.contains(record.persistentModelID) {
            context.delete(record)
        }
        try? context.save()
    }
}
