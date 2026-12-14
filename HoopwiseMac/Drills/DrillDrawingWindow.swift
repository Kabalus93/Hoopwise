import SwiftUI

// A DRILL'S DRAWING in its own window (LEDGER DRL-044, SPEC.md §4.11: "drawing
// a drill opens the play editor in drill mode"): the shared step editor with
// players and cones, kept on the drill as it changes (DrillDrawingMedia — the
// drawing, its picture, its sync payload; the first change of a new drawing
// adds it to the drill). Court half / full converts it; Clear empties it.

struct DrillDrawingTarget: Codable, Hashable {
    var drill: UUID
    /// The drawing's media id; nil = a new drawing.
    var media: UUID?
}

struct DrillDrawingWindow: View {
    static let id = "drillDrawing"
    @EnvironmentObject private var data: DataManager
    let target: DrillDrawingTarget
    @State private var model: StepEditorModel?
    @State private var mediaId: UUID?
    @State private var pending: Task<Void, Never>?
    @State private var confirmingClear = false

    private var drill: DrillItem? { data.drills.first { $0.id == target.drill } }

    var body: some View {
        Group {
            if let model, let drill {
                StepEditorView(model: model) { section(model) }
                    .id(ObjectIdentifier(model))
                    .navigationTitle(drill.localizedName)
                    .navigationSubtitle(tr("Drill drawing", "训练图"))
            } else if drill == nil {
                ContentUnavailableView(tr("This Drill Is Gone", "这个训练已删除"), systemImage: "figure.basketball")
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .onAppear(perform: load)
        .onDisappear { writeNow() }
        .confirmationDialog(tr("Clear the drawing?", "清空这张图？"), isPresented: $confirmingClear, titleVisibility: .visible) {
            Button(tr("Clear", "清空"), role: .destructive) {
                guard let court = model?.court else { return }
                model?.replaceAll(with: .empty(court: court), name: tr("Clear", "清空"))
            }
        } message: {
            Text(tr("Every step goes. Edit ▸ Undo brings them back.", "所有步骤都会删除。可用“编辑 ▸ 撤销”恢复。"))
        }
    }

    @ViewBuilder
    private func section(_ model: StepEditorModel) -> some View {
        Section(tr("Drawing", "图")) {
            Picker(tr("Court", "场地"), selection: Binding(get: { model.court }, set: { changeCourt($0) })) {
                Text(tr("Half court", "半场")).tag(JournalCourtKind.half)
                Text(tr("Full court", "全场")).tag(JournalCourtKind.full)
            }
            .pickerStyle(.segmented)
            Toggle(tr("Lanes", "分道线"), isOn: Binding(get: { model.diagram.lanes }, set: { _ in model.toggleLanes() }))
            Menu(tr("Drawing Style", "绘图样式")) { PlayThemeMenu() }
            Button(tr("Clear…", "清空…"), role: .destructive) { confirmingClear = true }
        }
    }

    private func load() {
        guard model == nil, let drill else { return }
        mediaId = target.media
        let existing = target.media.flatMap { id in drill.media.first { $0.id == id } }
        let drawing = existing.flatMap { DrillDrawingMedia.drawing(for: $0) } ?? .new(court: .half)
        open(drawing)
    }

    private func open(_ drawing: DrillDrawing) {
        let m = StepEditorModel(court: drawing.court,
                                steps: drawing.steps.map { StepEditorModel.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) },
                                isDrill: true)
        m.onChange = { _ in schedule() }
        model = m
    }

    private func changeCourt(_ court: JournalCourtKind) {
        guard let model, court != model.court else { return }
        var new = model.drawing
        new.steps = new.steps.map { var s = $0; s.diagram = JournalPlayMath.converted($0.diagram, from: model.court, to: court); return s }
        new.court = court
        open(new)
        writeNow()
    }

    private func schedule() {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            writeNow()
        }
    }

    /// The drawing onto the drill: a new one is added the first time.
    private func writeNow() {
        pending?.cancel()
        pending = nil
        guard let model, let drill = data.drills.first(where: { $0.id == target.drill }) else { return }
        let existing = mediaId.flatMap { id in drill.media.first { $0.id == id } }
        let order = existing?.sortOrder ?? (drill.media.map(\.sortOrder).max() ?? -1) + 1
        guard let media = DrillDrawingMedia.save(model.drawing, drillId: drill.id, existing: existing, sortOrder: order) else { return }
        if existing == nil {
            data.addDrillMedia(media, toDrillId: drill.id)
            mediaId = media.id
        } else {
            data.updateDrillMedia(media)
        }
    }
}
