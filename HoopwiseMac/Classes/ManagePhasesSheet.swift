import SwiftUI

// MANAGE PHASES (LEDGER PHS-005): the class's phases in order — drag to
// reorder (a phase with sessions already held stays where it is; only
// upcoming sessions move with their phase, by whole weeks — the shared
// reorderPhases / PhaseReorder), select several (⇧/⌘) and Delete (asks;
// sessions are kept), search, Add Phase. A reorder is one undo step.

struct ManagePhasesSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let program: Program
    var open: (MicroCycle) -> Void = { _ in }

    @State private var selection = Set<UUID>()
    @State private var query = ""
    @State private var confirmDelete = false
    @State private var adding = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var phases: [MicroCycle] {
        data.microCycles.filter { $0.programId == program.id }.sorted { $0.phaseNumber < $1.phaseNumber }
    }

    private var filtered: [MicroCycle] {
        guard !query.isEmpty else { return phases }
        return phases.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.focus.map(\.title).joined(separator: " ").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        let shown = filtered
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(tr("Training Phases", "训练阶段")).font(.headline)
                Text(program.name).foregroundStyle(.secondary)
                Spacer()
                TextField(tr("Search phases", "搜索阶段"), text: $query)
                    .textFieldStyle(.roundedBorder).frame(width: 200)
                    .accessibilityIdentifier("phases.search")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            if shown.isEmpty {
                if phases.isEmpty {
                    ContentUnavailableView {
                        Label(tr("No Phases", "暂无阶段"), systemImage: "square.stack.3d.up")
                    } description: {
                        Text(tr("Add a phase here, or plan a whole cycle from the class page.", "在这里添加一个阶段，或回到训练班页面规划整个周期。"))
                    } actions: {
                        Button(tr("Add Phase…", "添加阶段…")) { adding = true }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    ContentUnavailableView.search(text: query).frame(maxHeight: .infinity)
                }
            } else {
                List(selection: $selection) {
                    ForEach(shown) { phase in
                        row(phase)
                            .tag(phase.id)
                            .moveDisabled(!query.isEmpty || PhaseReorder.hasHeld(phase, sessions: data.sessionEvents, now: Date()))
                            .contextMenu {
                                Button(tr("Open Phase", "打开阶段")) { dismiss(); open(phase) }
                                Divider()
                                Button(tr("Delete…", "删除…"), role: .destructive) {
                                    if !selection.contains(phase.id) { selection = [phase.id] }
                                    confirmDelete = true
                                }
                            }
                    }
                    .onMove(perform: move)
                }
                .listStyle(.inset)
                .onDeleteCommand { if !selection.isEmpty { confirmDelete = true } }
                .accessibilityIdentifier("phases.list")
            }
            Divider()
            Text(tr("Drag to reorder. A phase with sessions already held stays where it is; only upcoming sessions move with their phase, by whole weeks. Deleting a phase never deletes its sessions.",
                    "拖动可调整顺序。已经上过课的阶段留在原位；只有还没上的课会跟着阶段移动，按整周移动。删除阶段不会删除它的课。"))
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 8)
            Divider()
            HStack {
                Button(tr("Add Phase…", "添加阶段…")) { adding = true }
                Button(tr("Delete…", "删除…"), role: .destructive) { confirmDelete = true }
                    .disabled(selection.isEmpty)
                    .accessibilityIdentifier("phases.delete")
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 560, height: 560)
        .accessibilityIdentifier("phases.sheet")
        .sheet(isPresented: $adding) { PhaseEditor(programId: program.id, phase: nil) }
        .alert(tr("Delete Phases", "删除阶段"), isPresented: $confirmDelete) {
            Button(tr("Cancel", "取消"), role: .cancel) {}
            Button(tr("Delete", "删除"), role: .destructive, action: deleteSelected)
        } message: {
            Text(tr("Are you sure you want to delete \(selection.count) phase(s)? Their sessions stay on the calendar. This action cannot be undone.",
                    "确定要删除 \(selection.count) 个阶段吗？它们的课程留在日历上。此操作无法撤销。"))
        }
    }

    private func row(_ phase: MicroCycle) -> some View {
        let held = PhaseReorder.hasHeld(phase, sessions: data.sessionEvents, now: Date())
        return HStack(spacing: 12) {
            Text("\(phase.phaseNumber)").font(.headline).monospacedDigit()
                .foregroundStyle(Color(hex: program.colorHex))
                .frame(width: 32, height: 32)
                .background(Color(hex: program.colorHex).opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(phase.title).font(.headline)
                HStack(spacing: 8) {
                    Text(dates(phase))
                    if !phase.focus.isEmpty { Text(phase.focus.prefix(2).map(\.title).joined(separator: ", ")) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if held {
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.tertiary)
                    .help(tr("Sessions already held — it stays where it is.", "已经上过课——留在原位。"))
            }
        }
        .padding(.vertical, 3)
        .accessibilityIdentifier("phases.row")
    }

    private func dates(_ p: MicroCycle) -> String {
        let weeks = tr("\(p.durationWeeks) wk", "\(p.durationWeeks) 周")
        guard let s = p.startDate, let e = p.endDate else { return weeks }
        return "\(s.formatted(.dateTime.month(.abbreviated).day())) – \(e.formatted(.dateTime.month(.abbreviated).day())) · \(weeks)"
    }

    private func move(from source: IndexSet, to destination: Int) {
        guard query.isEmpty else { return }
        let before = ClassSnapshot(data, programId: program.id)
        data.reorderPhases(in: program.id, oldIndices: source, newOffset: destination)
        before.registerUndo(undoManager, data: data, name: tr("Reorder Phases", "调整阶段顺序"))
    }

    private func deleteSelected() {
        for id in selection {
            if let phase = phases.first(where: { $0.id == id }) { data.deleteMicroCycle(phase) }
        }
        selection.removeAll()
        _ = data.normalizePhaseNumbers(programId: program.id)
    }
}
