import SwiftUI

/// A list view for browsing and managing phases (micro cycles) with multi-selection support
struct PhasesListView: View {
    @EnvironmentObject var dataManager: DataManager
    let program: Program

    @State private var selectedPhases: Set<UUID> = []
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif
    @State private var showingDeleteConfirmation = false
    @State private var showingAddPhase = false
    @State private var searchText = ""
    
    var microCycles: [MicroCycle] {
        dataManager.microCycles.filter { $0.programId == program.id }
            .sorted { $0.phaseNumber < $1.phaseNumber }
    }
    
    var filteredPhases: [MicroCycle] {
        if searchText.isEmpty {
            return microCycles
        }
        return microCycles.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.focus.map { $0.rawValue }.joined(separator: " ").localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        Group {
            if filteredPhases.isEmpty {
                emptyStateView
            } else {
                phasesList
            }
        }
        .navigationTitle(isChinese ? "训练阶段" : "Training Phases")
        .searchable(text: $searchText, prompt: isChinese ? "搜索阶段" : "Search phases")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { showingAddPhase = true }) {
                    Label(isChinese ? "添加阶段" : "Add Phase", systemImage: "plus")
                }
            }

            #if os(iOS)
            ToolbarItem(placement: .navigationBarLeading) {
                EditButton()
            }

            if editMode.isEditing && !selectedPhases.isEmpty {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive, action: { showingDeleteConfirmation = true }) {
                        Label(isChinese ? "删除" : "Delete", systemImage: "trash")
                    }
                }
            }
            #endif
        }
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        .sheet(isPresented: $showingAddPhase) {
            AddPhaseOnboardingView(program: program, nextPhaseNumber: microCycles.count + 1)
                .environmentObject(dataManager)
        }
        .alert(isChinese ? "删除阶段" : "Delete Phases", isPresented: $showingDeleteConfirmation) {
            Button(isChinese ? "取消" : "Cancel", role: .cancel) { }
            Button(isChinese ? "删除" : "Delete", role: .destructive) {
                deleteSelectedPhases()
            }
        } message: {
            Text(isChinese ? "确定要删除 \(selectedPhases.count) 个阶段吗？此操作无法撤销。" : "Are you sure you want to delete \(selectedPhases.count) phase(s)? This action cannot be undone.")
        }
    }

    /// No phases at all → add one (the class page plans a whole cycle). A
    /// search with no match says so — it used to show "No Phases · Generate N
    /// phases", which stamped the whole template chain over the existing ones.
    @ViewBuilder
    private var emptyStateView: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        if !microCycles.isEmpty {
            ContentUnavailableView.search(text: searchText)
        } else {
            ContentUnavailableView {
                Label(isChinese ? "暂无阶段" : "No Phases", systemImage: "square.stack.3d.up")
            } description: {
                Text(isChinese ? "在这里添加一个阶段，或回到训练班页面规划整个周期。"
                               : "Add a phase here, or plan a whole cycle from the class page.")
            } actions: {
                Button(isChinese ? "添加阶段" : "Add Phase") { showingAddPhase = true }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var phasesList: some View {
        // The list uses native `.onMove` so dragging swaps positions; the
        // reorder handler walks the new order through DataManager which
        // re-anchors phase startDate/endDate and shifts all sessions inside
        // each phase by Δ. Calendar order can't drift out of sync with the
        // visual list — they're recomputed from the same source.
        List(selection: $selectedPhases) {
            ForEach(filteredPhases) { phase in
                // The program page's own phase page (with Edit Phase) — it opened a
                // read-only stub (18 Nov 2026).
                NavigationLink(destination: FlightyMicroCycleDetailView(microCycle: phase, program: program)) {
                    PhaseRowView(phase: phase, accentColor: Color(hex: program.colorHex))
                }
                .tag(phase.id)
                // A phase with sessions already held stays where it is.
                .moveDisabled(PhaseReorder.hasHeld(phase, sessions: dataManager.sessionEvents, now: Date()))
            }
            .onMove(perform: reorderPhases)
            .onDelete(perform: deletePhases)

            Section {
            } footer: {
                Text(LocalizationManager.shared.currentLanguage == .chinese
                     ? "拖动可调整顺序。已经上过课的阶段留在原位；只有还没上的课会跟着阶段移动，按整周移动。删除阶段不会删除它的课。"
                     : "Drag to reorder. A phase with sessions already held stays where it is; only upcoming sessions move with their phase, by whole weeks. Deleting a phase never deletes its sessions.")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .filmRoomList()
        #else
        .listStyle(.sidebar)
        #endif
    }

    private func reorderPhases(from source: IndexSet, to destination: Int) {
        // Reorder is only meaningful when no search filter is active —
        // otherwise the indices we're handed don't map cleanly back to the
        // canonical phase chain, and we'd silently shift the wrong phases.
        guard searchText.isEmpty else { return }
        dataManager.reorderPhases(in: program.id, oldIndices: source, newOffset: destination)
    }
    
    private func deletePhases(at offsets: IndexSet) {
        for index in offsets {
            let phase = filteredPhases[index]
            dataManager.deleteMicroCycle(phase)
        }
        dataManager.normalizePhaseNumbers(programId: program.id)
    }
    
    private func deleteSelectedPhases() {
        for phaseId in selectedPhases {
            if let phase = microCycles.first(where: { $0.id == phaseId }) {
                dataManager.deleteMicroCycle(phase)
            }
        }
        selectedPhases.removeAll()
        dataManager.normalizePhaseNumbers(programId: program.id)
        #if os(iOS)
        editMode = .inactive
        #endif
    }
}

struct PhaseRowView: View {
    let phase: MicroCycle
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(accentColor.opacity(0.2))
                .frame(width: 44, height: 44)
                .overlay(
                    Text("\(phase.phaseNumber)")
                        .font(.headline)
                        .foregroundColor(accentColor)
                )
            
            VStack(alignment: .leading, spacing: 4) {
                Text(phase.title)
                    .font(.headline)
                
                HStack(spacing: 8) {
                    Label(LocalizationManager.shared.currentLanguage == .chinese ? "\(phase.durationWeeks)周" : "\(phase.durationWeeks)w", systemImage: "calendar")
                    
                    if !phase.focus.isEmpty {
                        Text(phase.focus.prefix(2).map { $0.title }.joined(separator: ", "))
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.vertical, 4)
    }
}
