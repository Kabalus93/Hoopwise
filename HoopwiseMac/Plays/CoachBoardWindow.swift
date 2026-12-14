import SwiftUI

// THE COACH BOARD (SPEC.md §4.15; LEDGER BRD-*, EDT-037/042/043): its own
// window (⇧⌘B, the sidebar's Tools, the palette). The court fills it with the
// step editor in drill mode (any number of players, cones); every change is
// kept on this Mac as it happens (CoachBoardStore — the same file the iPad's
// board keeps), so closing it or quitting loses nothing. Court Half / Full
// converts the drawing; Clear empties it (asks); Save as Play / Save as Drill
// copy it into the library and leave the board as it is.

struct CoachBoardWindow: View {
    static let id = "coachBoard"
    @EnvironmentObject private var data: DataManager
    @State private var model: StepEditorModel?
    @State private var confirmingClear = false
    @State private var savingPlay = false
    @State private var savingDrill = false
    @State private var note: String?

    var body: some View {
        Group {
            if let model {
                StepEditorView(model: model) { boardSection(model) }
                    .id(ObjectIdentifier(model))
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .navigationTitle(tr("Coach Board", "战术板"))
        .overlay(alignment: .top) {
            if let note {
                Label(note, systemImage: "checkmark.circle.fill")
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("board.note")
            }
        }
        .onAppear {
            if model == nil { open(CoachBoardStore.debugScene() ?? CoachBoardStore.load() ?? .empty(court: .half)) }
        }
        .focusedSceneValue(\.boardCommands, BoardCommands(
            clear: { confirmingClear = true }, saveAsPlay: { savingPlay = true }, saveAsDrill: { savingDrill = true },
            setCourt: { changeCourt($0) }))
        .confirmationDialog(tr("Clear the board?", "清空战术板？"), isPresented: $confirmingClear, titleVisibility: .visible) {
            Button(tr("Clear", "清空"), role: .destructive, action: clear).accessibilityIdentifier("board.confirmClear")
        } message: {
            Text(tr("Every step goes. Anything saved as a play or a drill stays in the library.", "所有步骤都会删除。已存为战术或训练的不受影响。"))
        }
        .sheet(isPresented: $savingPlay) {
            if let model {
                NewPlaySheet(drawing: model.drawing) { play in
                    PlayActivity.edited(play)
                    announce(tr("Saved as the play “\(play.name)”", "已存为战术「\(play.name)」"))
                }
            }
        }
        .sheet(isPresented: $savingDrill) {
            if let model {
                SaveDrawingAsDrill(drawing: model.drawing) { name in announce(tr("Saved as the drill “\(name)”", "已存为训练「\(name)」")) }
                    .environmentObject(data)
            }
        }
    }

    @ViewBuilder
    private func boardSection(_ model: StepEditorModel) -> some View {
        Section(tr("Board", "战术板")) {
            Picker(tr("Court", "场地"), selection: Binding(get: { model.court }, set: { changeCourt($0) })) {
                Text(tr("Half court", "半场")).tag(JournalCourtKind.half)
                Text(tr("Full court", "全场")).tag(JournalCourtKind.full)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("board.court")
            Toggle(tr("Lanes", "分道线"), isOn: Binding(get: { model.diagram.lanes }, set: { _ in model.toggleLanes() }))
            Menu(tr("Drawing Style", "绘图样式")) { PlayThemeMenu() }
            Button(tr("Save as Play…", "存为战术…")) { savingPlay = true }.accessibilityIdentifier("board.saveAsPlay")
            Button(tr("Save as Drill…", "存为训练…")) { savingDrill = true }.accessibilityIdentifier("board.saveAsDrill")
            Button(tr("Clear…", "清空…"), role: .destructive) { confirmingClear = true }
                .disabled(CoachBoardStore.isBlank(model.drawing))
                .accessibilityIdentifier("board.clear")
        }
    }

    // MARK: - Writes

    private func open(_ drawing: DrillDrawing) {
        let m = StepEditorModel(court: drawing.court,
                                steps: drawing.steps.map { StepEditorModel.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) },
                                isDrill: true)
        m.onChange = { CoachBoardStore.save($0) }
        model = m
    }

    private func changeCourt(_ court: JournalCourtKind) {
        guard let model, court != model.court else { return }
        var new = model.drawing
        new.steps = new.steps.map { var s = $0; s.diagram = JournalPlayMath.converted($0.diagram, from: model.court, to: court); return s }
        new.court = court
        CoachBoardStore.save(new)
        open(new)
    }

    private func clear() {
        let court = model?.court ?? .half
        CoachBoardStore.clear()
        open(.empty(court: court))
    }

    private func announce(_ text: String) {
        withAnimation { note = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { withAnimation { if note == text { note = nil } } }
    }
}

struct BoardCommands {
    var clear: () -> Void
    var saveAsPlay: () -> Void
    var saveAsDrill: () -> Void
    var setCourt: (JournalCourtKind) -> Void
}

extension FocusedValues {
    @Entry var boardCommands: BoardCommands?
}

/// The board's drawing as a new personal drill: its name, what it is, its
/// length and players, a description; the drawing is its first visual.
struct SaveDrawingAsDrill: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let drawing: DrillDrawing
    var saved: (String) -> Void = { _ in }
    @State private var name = ""
    @State private var category: DrillCategory = .skills
    @State private var difficulty: DifficultyLevel = .beginner
    @State private var minutes = 10
    @State private var players = 4
    @State private var summary = ""

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("saveDrill.name")
                    Picker(tr("Kind", "类型"), selection: $category) {
                        ForEach(DrillCategory.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Picker(tr("Level", "难度"), selection: $difficulty) {
                        ForEach(DifficultyLevel.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Stepper(tr("\(minutes) min", "\(minutes) 分钟"), value: $minutes, in: 1...90)
                    Stepper(tr("\(players) players or more", "至少 \(players) 人"), value: $players, in: 1...20)
                    TextField(tr("Description", "说明"), text: $summary, axis: .vertical).lineLimit(2...6)
                } footer: {
                    Text(tr("The board's \(drawing.steps.count) steps become the drill's drawing. It is a personal drill; edit the rest from Drills.",
                            "战术板的 \(drawing.steps.count) 步成为这个训练的图。它是个人训练，其余内容可在训练库里编辑。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save Drill", "存为训练"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("saveDrill.save")
            }
            .padding(14)
        }
        .frame(width: 440, height: 420)
    }

    private func save() {
        let id = UUID()
        let clean = name.trimmingCharacters(in: .whitespaces)
        var media: [DrillMedia] = []
        if let saved = DrillDrawingMedia.save(drawing, drillId: id, existing: nil, sortOrder: 0) { media.append(saved) }
        let drill = DrillItem(id: id, name: clean, category: category, difficulty: difficulty, durationMinutes: minutes,
                              description: summary.trimmingCharacters(in: .whitespacesAndNewlines), minPlayers: players, media: media)
        data.addDrill(drill)
        dismiss()
        saved(clean)
    }
}
