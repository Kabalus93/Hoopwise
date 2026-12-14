import SwiftData
import SwiftUI

// NEW PLAY, PLAY DETAILS, A PART (LEDGER PLY-020–022). New Play: the name
// (which fills "What it does" until the coach picks — "Spain pick-and-roll" is
// an action, "Horns" a set), the kind, the court; it starts five out with a
// first step to draw. Details edit the stored play in place (a court change
// turns every drawing to the new court). A part is a wrinkle or variation:
// its name and what it changes.

struct NewPlaySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    /// The kind on screen in the library, when one group is shown.
    var suggested: JournalPlayCategory?
    /// A play that starts from a drawing (the Coach board's Save as Play):
    /// its steps become the concept's, on the drawing's court.
    var drawing: DrillDrawing? = nil
    let created: (JournalPlay) -> Void

    @State private var name = ""
    @State private var category = JournalPlayCategory.setSeries
    @State private var chosen = false
    @State private var court = JournalCourtKind.half
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $name, prompt: Text(tr("Like “Horns” or “Box”", "例如“Horns”或“Box”")))
                        .focused($focused)
                        .accessibilityIdentifier("newPlay.name")
                    JournalPlayCategoryPicker(selection: Binding(get: { category }, set: { category = $0; chosen = true }))
                    if drawing == nil { JournalPlayCourtPicker(selection: $court) }
                } footer: {
                    Text(drawing.map { tr("It keeps the board's \($0.steps.count) steps.", "保留战术板的 \($0.steps.count) 步。") }
                         ?? tr("It starts five out, ready for you to draw the first step.", "从五外站位开始，可以直接画第一步。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Create Play", "创建战术")) {
                    let play = JournalPlay.create(name: trimmed, category: category, court: drawing?.court ?? court, in: context)
                    if let drawing, let concept = play.conceptPart { play.fill(concept, with: drawing, in: context) }
                    try? context.save()
                    dismiss()
                    created(play)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty)
                .accessibilityIdentifier("newPlay.create")
            }
            .padding(14)
        }
        .frame(width: 440, height: 300)
        .onAppear {
            focused = true
            if let suggested { category = suggested; chosen = true }
        }
        .onChange(of: name) {
            guard !chosen, let kind = JournalPlayPurpose.fromName(name) else { return }
            category = kind
        }
    }
}

struct PlayDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var play: JournalPlay

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $play.name)
                    JournalPlayCategoryPicker(selection: $play.category)
                    JournalPlayCourtPicker(selection: Binding(get: { play.court }, set: { play.changeCourt(to: $0) }))
                } footer: {
                    Text(tr("Changing the court turns every step's drawing to the new court.", "改变场地会把每一步的图转换到新场地。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section(tr("When", "使用时机")) {
                    TextField(tr("When you run it", "什么时候用"), text: $play.situation, axis: .vertical).lineLimit(1...4)
                }
                Section(tr("The idea", "思路")) {
                    TextField(tr("The idea, and each player's job", "思路，以及每个人的任务"), text: $play.concept, axis: .vertical).lineLimit(3...10)
                }
                Section(tr("Source", "来源")) {
                    TextField(tr("Where it comes from", "出处"), text: $play.source)
                    TextField(tr("Link", "链接"), text: Binding(get: { play.sourceURL ?? "" },
                                                            set: { play.sourceURL = $0.isEmpty ? nil : $0 }))
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Done", "完成")) { try? context.save(); dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 500, height: 560)
        .accessibilityIdentifier("playDetails")
    }
}

struct PlayPartSheet: View {
    enum Mode {
        case add(JournalPlay, JournalPlayPartKind)
        case edit(JournalPlayPart)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let mode: Mode
    var created: (JournalPlayPart) -> Void = { _ in }
    @State private var name = ""
    @State private var notes = ""

    private var title: String {
        switch mode {
        case .add(_, .variation): tr("New Variation", "新变化")
        case .add: tr("New Wrinkle", "新变招")
        case .edit: tr("Rename", "重命名")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(title) {
                    TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("playPart.name")
                    TextField(tr("What it changes", "改变了什么"), text: $notes)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 420, height: 230)
        .onAppear {
            if case .edit(let part) = mode { name = part.name; notes = part.notes }
        }
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        switch mode {
        case .add(let play, let kind):
            let part = play.addPart(kind, name: clean, in: context)
            part.notes = notes
            try? context.save()
            dismiss()
            created(part)
        case .edit(let part):
            part.name = clean
            part.notes = notes
            try? context.save()
            dismiss()
        }
    }
}

/// The legend of a play's marks, in a popover.
struct PlayLegendPopover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Legend", "图例")).font(.headline)
            JournalPlayLegend()
        }
        .padding(16)
        .frame(width: 420)
    }
}
