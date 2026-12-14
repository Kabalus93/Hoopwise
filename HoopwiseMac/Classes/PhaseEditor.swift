import SwiftUI

// EDIT PHASE / ADD PHASE (LEDGER PHS-002, PHS-006, PHS-010): name, what it is
// about, the drills in its upcoming sessions (PhaseDrills.swift — PHS-007/8/9,
// applied at once), focus areas (Generate Plan and the phase balance read
// them), objectives; a new phase also asks how many weeks. Edit writes onto the
// STORED phase (updateMicroCycle and its words guard); Add goes through the
// shared addPhase (after the latest phase, never before today, its sessions
// on the class's weekdays). A Guide phase is not edited here — the Guide
// rewrites it.

struct PhaseEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let programId: UUID
    /// nil = a new phase.
    let phase: MicroCycle?

    @State private var title = ""
    @State private var summary = ""
    @State private var focus: Set<TrainingFocus> = []
    @State private var objectives: [String] = []
    @State private var weeks = 4
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $title).accessibilityIdentifier("phase.edit.title")
                    TextField(tr("What it is about", "这个阶段做什么"), text: $summary, axis: .vertical).lineLimit(2...4)
                    if phase == nil {
                        Stepper(tr("\(weeks) weeks", "\(weeks) 周"), value: $weeks, in: 1...12)
                        Text(tr("It starts after the class's latest phase (never before today); its sessions go on the class's weekdays.",
                                "从最后一个阶段之后开始（不早于今天）；课程排在训练班的上课日。"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let phase { PhaseDrillsSection(phase: phase, programId: programId) }
                Section(tr("Focus", "重点")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(TrainingFocus.allCases, id: \.self) { f in
                            let on = focus.contains(f)
                            Button {
                                if on { focus.remove(f) } else { focus.insert(f) }
                            } label: {
                                Text(f.title).frame(maxWidth: .infinity).padding(.vertical, 4)
                                    .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                                    .foregroundStyle(on ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("phase.focus.\(f.rawValue)")
                        }
                    }
                }
                Section(tr("Objectives", "目标")) {
                    ForEach(objectives.indices, id: \.self) { i in
                        HStack {
                            Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary)
                            TextField("", text: $objectives[i])
                            Button { objectives.remove(at: i) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                        }
                    }
                    Button(tr("Add an Objective", "添加目标")) { objectives.append("") }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(phase == nil ? tr("Add Phase", "添加阶段") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("phase.edit.save")
            }
            .padding(14)
        }
        .frame(width: phase == nil ? 480 : 580, height: phase == nil ? 600 : 760)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let phase {
                title = phase.title
                summary = phase.description ?? ""
                focus = Set(phase.focus)
                objectives = phase.objectives
            }
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        let cleanObjectives = objectives.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let text = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let orderedFocus = TrainingFocus.allCases.filter(focus.contains)
        if let phase, let stored = data.microCycles.first(where: { $0.id == phase.id }) {
            var updated = stored
            updated.title = cleanTitle
            updated.description = text.isEmpty ? nil : text
            updated.focus = orderedFocus
            updated.objectives = cleanObjectives
            data.updateMicroCycle(updated)
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateMicroCycle(stored) }
            undoManager?.setActionName(tr("Edit Phase", "编辑阶段"))
        } else {
            data.addPhase(to: programId, title: cleanTitle, focus: orderedFocus, weeks: weeks,
                          note: text.isEmpty ? nil : text, objectives: cleanObjectives)
        }
        dismiss()
    }
}
