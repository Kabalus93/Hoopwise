import SwiftUI

// DRILLS IN THIS PHASE (LEDGER PHS-007, PHS-008, PHS-009), in Edit Phase:
// every drill in the phase's UPCOMING sessions with a dot per session —
// filled where it is planned — and "n/m"; Remove… takes it out of all or some
// of them; Add a Recurring Drill… picks from the library, then which sessions
// and which block; Add a Series… lays a drill series over the sessions,
// easiest first (SeriesSpread). Only upcoming, scheduled sessions change
// (PhaseDrillEditing.editableSessions); held, live and skipped sessions keep
// their plans as the record. Each change applies at once and is one undo step.

struct PhaseDrillsSection: View {
    @EnvironmentObject private var data: DataManager
    let phase: MicroCycle
    let programId: UUID

    @State private var choosing: PhaseDrillChooserSheet.Mode?
    @State private var picking = false
    @State private var pickingSeries = false
    @State private var spreading: DrillSeries?
    @State private var note: String?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var upcoming: [SessionEvent] { PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id) }
    private func drill(_ id: UUID) -> DrillItem? { data.drills.first { $0.id == id } }

    var body: some View {
        let sessions = upcoming
        let usage = PhaseDrillEditing.usage(in: sessions)
        Section {
            if sessions.isEmpty {
                Text(tr("No upcoming sessions in this phase.", "这个阶段没有待上的课程。")).foregroundStyle(.secondary)
            } else {
                HStack {
                    Button(tr("Add a Recurring Drill…", "添加固定训练…")) { picking = true }
                        .accessibilityIdentifier("phase.drill.add")
                    if DrillSeries.all(in: data.drills).contains(where: { !$0.levels.isEmpty }) {
                        Button(tr("Add a Series…", "排入一个系列…")) { pickingSeries = true }
                            .accessibilityIdentifier("phase.series.add")
                    }
                }
                ForEach(usage) { use in
                    row(use, sessions: sessions)
                }
            }
        } header: {
            HStack {
                Text(tr("Drills in This Phase", "这个阶段的训练"))
                Spacer()
                if !sessions.isEmpty { Text(tr("\(sessions.count) upcoming", "\(sessions.count) 节待上")).font(.caption) }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let note { Label(note, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                Text(tr("Only upcoming sessions change, at once — Edit ▸ Undo takes a change back.",
                        "只改动待上的课程，改动立即生效——编辑 ▸ 撤销可以撤回。"))
            }
        }
        .sheet(isPresented: $picking) {
            DrillPickerSheet(blockTitle: tr("Every Session of the Phase", "阶段的每节课")) { ids in
                let drills = ids.compactMap(drill)
                guard !drills.isEmpty else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { choosing = .add(drills) }
            }
            .environmentObject(data)
        }
        .sheet(item: $choosing) { mode in
            PhaseDrillChooserSheet(mode: mode, sessions: upcoming, programId: programId) { note = $0 }
        }
        .sheet(isPresented: $pickingSeries) {
            SeriesChoiceSheet(sessions: upcoming.count) { series in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { spreading = series }
            }
        }
        .sheet(item: $spreading) { series in
            SeriesSpreadSheet(series: series, sessions: upcoming, programId: programId) { note = $0 }
        }
    }

    private func row(_ use: PhaseDrillEditing.Usage, sessions: [SessionEvent]) -> some View {
        let warmup = sessions.contains { $0.curriculum.warmupDrillIds.contains(use.drillId) }
        let item = drill(use.drillId)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item?.localizedName ?? tr("Deleted drill", "已删除的训练")).lineLimit(1)
                    Text(warmup ? tr("Warm-up", "热身") : tr("Skills", "技能"))
                        .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
                HStack(spacing: 3) {
                    ForEach(sessions) { s in
                        Circle().fill(use.sessionIds.contains(s.id) ? Color.accentColor : Color.primary.opacity(0.14))
                            .frame(width: 7, height: 7)
                            .help(s.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    }
                    Text("\(use.sessionIds.count)/\(sessions.count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("In \(use.sessionIds.count) of \(sessions.count) upcoming sessions",
                                       "在 \(use.sessionIds.count)/\(sessions.count) 节待上课程中"))
            }
            Spacer()
            if let item {
                Button(tr("Remove…", "移除…")) { choosing = .remove([item]) }
                    .controlSize(.small)
                    .accessibilityIdentifier("phase.drill.remove")
            }
        }
        .contextMenu {
            if let item {
                Button(tr("Add to More Sessions…", "加到更多课程…")) { choosing = .add([item]) }
                Button(tr("Remove from Sessions…", "从课程中移除…"), role: .destructive) { choosing = .remove([item]) }
            }
        }
        .accessibilityIdentifier("phase.drill")
    }
}

/// Which of the phase's upcoming sessions the drills go into (Add) or come
/// out of (Remove): every one ticked, a click to leave one out.
struct PhaseDrillChooserSheet: View {
    enum Mode: Identifiable {
        case add([DrillItem])
        case remove([DrillItem])
        var drills: [DrillItem] {
            switch self { case .add(let d), .remove(let d): d }
        }
        var isAdd: Bool { if case .add = self { true } else { false } }
        var id: String { (isAdd ? "add-" : "remove-") + drills.map(\.id.uuidString).joined(separator: ",") }
    }

    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let mode: Mode
    let sessions: [SessionEvent]
    let programId: UUID
    let done: (String) -> Void

    @State private var chosen = Set<UUID>()
    @State private var block: PhaseDrillEditing.Block = .warmup
    @State private var started = false

    private var ids: Set<UUID> { Set(mode.drills.map(\.id)) }
    private var names: String { mode.drills.map(\.localizedName).joined(separator: ", ") }

    private func holdsAll(_ s: SessionEvent) -> Bool {
        let c = s.curriculum
        return ids.allSatisfy { c.warmupDrillIds.contains($0) || c.skillDrillIds.contains($0) }
    }
    private func holdsAny(_ s: SessionEvent) -> Bool {
        let c = s.curriculum
        return ids.contains { c.warmupDrillIds.contains($0) || c.skillDrillIds.contains($0) }
    }

    /// Add: the sessions missing one of the drills; Remove: those holding one.
    private var candidates: [SessionEvent] { sessions.filter { mode.isAdd ? !holdsAll($0) : holdsAny($0) } }

    var body: some View {
        let candidates = candidates
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text((mode.isAdd ? tr("Add: ", "添加：") : tr("Remove: ", "移除：")) + names).font(.headline).lineLimit(2)
                if mode.isAdd {
                    Picker(tr("Put it in", "放在"), selection: $block) {
                        Text(tr("Warm-up", "热身")).tag(PhaseDrillEditing.Block.warmup)
                        Text(tr("Skills", "技能")).tag(PhaseDrillEditing.Block.skills)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("phase.chooser.block")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            Divider()
            if candidates.isEmpty {
                ContentUnavailableView(mode.isAdd ? tr("Every upcoming session already has it.", "每节待上的课都已有这个训练。")
                                                  : tr("No upcoming session has it.", "没有待上的课程包含这个训练。"),
                                       systemImage: "checkmark.circle")
                    .frame(maxHeight: .infinity)
            } else {
                List {
                    Section {
                        ForEach(candidates) { s in
                            Toggle(isOn: Binding(get: { chosen.contains(s.id) },
                                                 set: { if $0 { chosen.insert(s.id) } else { chosen.remove(s.id) } })) {
                                HStack {
                                    Text(s.startTime.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                                    Spacer()
                                    Text(s.startTime.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("phase.chooser.session")
                        }
                    } header: {
                        HStack {
                            Text(tr("Sessions", "课程"))
                            Spacer()
                            Button(chosen.count == candidates.count ? tr("None", "全不选") : tr("All", "全选")) {
                                chosen = chosen.count == candidates.count ? [] : Set(candidates.map(\.id))
                            }
                            .buttonStyle(.link)
                        }
                    }
                }
                .listStyle(.inset)
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(mode.isAdd ? tr("Add to \(chosen.count)", "加到 \(chosen.count) 节") : tr("Remove from \(chosen.count)", "从 \(chosen.count) 节移除"),
                       role: mode.isAdd ? nil : .destructive, action: apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("phase.chooser.apply")
            }
            .padding(14)
        }
        .frame(width: 440, height: 520)
        .onAppear {
            guard !started else { return }
            started = true
            chosen = Set(candidates.map(\.id))
        }
    }

    private func apply() {
        let n = PhaseDrillWrites.apply(mode.isAdd ? .add(Array(mode.drills.map(\.id)), block) : .remove(Array(mode.drills.map(\.id))),
                                       to: Array(chosen), programId: programId, data: data, undoManager: undoManager)
        done(mode.isAdd ? tr("Added “\(names)” to \(n) session\(n == 1 ? "" : "s")", "已把「\(names)」加入 \(n) 节课")
                        : tr("Removed “\(names)” from \(n) session\(n == 1 ? "" : "s")", "已从 \(n) 节课移除「\(names)」"))
        dismiss()
    }
}

/// The writes behind the chooser, on the STORED sessions (nothing a page holds
/// is written back), through updateSessionEvent(keepLiveFields:) — one undo
/// step. Also what the self-test calls.
@MainActor
enum PhaseDrillWrites {
    enum Change {
        case add([UUID], PhaseDrillEditing.Block)
        case remove([UUID])
    }

    @discardableResult
    static func apply(_ change: Change, to sessionIds: [UUID], programId: UUID, data: DataManager, undoManager: UndoManager?) -> Int {
        let before = ClassSnapshot(data, programId: programId)
        var changed = 0
        for id in sessionIds {
            guard var session = data.sessionEvents.first(where: { $0.id == id }) else { continue }
            let old = session.curriculum
            switch change {
            case .add(let drills, let block):
                for d in drills { session.curriculum = PhaseDrillEditing.adding(d, to: session.curriculum, block: block) }
            case .remove(let drills):
                for d in drills { session.curriculum = PhaseDrillEditing.removing(d, from: session.curriculum) }
            }
            guard session.curriculum != old else { continue }
            data.updateSessionEvent(session, keepLiveFields: true)
            changed += 1
        }
        if changed > 0 {
            let name: String = { if case .add = change { return tr("Add a Recurring Drill", "添加固定训练") }; return tr("Remove a Drill", "移除训练") }()
            before.registerUndo(undoManager, data: data, name: name)
        }
        return changed
    }

    /// A series laid over the sessions, in order (SeriesSpread.applying —
    /// re-spreading never doubles).
    @discardableResult
    static func spread(_ series: DrillSeries, block: PhaseDrillEditing.Block, overflow: SeriesSpread.Overflow,
                       over sessions: [SessionEvent], programId: UUID, data: DataManager, undoManager: UndoManager?) -> Int {
        let before = ClassSnapshot(data, programId: programId)
        var laid = series
        laid.block = block
        let plan = SeriesSpread.plan(levels: series.levels, sessions: sessions.count, overflow: overflow)
        var changed = 0
        for (session, slot) in zip(sessions, plan) {
            guard var stored = data.sessionEvents.first(where: { $0.id == session.id }) else { continue }
            let old = stored.curriculum
            stored.curriculum = SeriesSpread.applying(slot, series: laid, to: old)
            guard stored.curriculum != old else { continue }
            data.updateSessionEvent(stored, keepLiveFields: true)
            changed += 1
        }
        if changed > 0 { before.registerUndo(undoManager, data: data, name: tr("Add a Series", "排入系列")) }
        return changed
    }
}

/// Which series to spread over the phase.
struct SeriesChoiceSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let sessions: Int
    let pick: (DrillSeries) -> Void
    @State private var selection: UUID?

    var body: some View {
        let all = DrillSeries.all(in: data.drills).filter { !$0.levels.isEmpty }
        VStack(spacing: 0) {
            Text(tr("Add a Series", "排入一个系列")).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(16)
            Divider()
            List(all, selection: $selection) { series in
                HStack(spacing: 10) {
                    Image(systemName: "stairs").foregroundStyle(Color.accentColor).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(series.displayName)
                        Text(tr("\(series.levels.count) levels · over \(sessions) upcoming sessions", "\(series.levels.count) 级 · \(sessions) 节待上"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tag(series.id)
                .accessibilityIdentifier("phase.series.choice")
            }
            .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
                if let id = ids.first, let s = all.first(where: { $0.id == id }) { dismiss(); pick(s) }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Continue", "继续")) {
                    if let s = all.first(where: { $0.id == selection }) { dismiss(); pick(s) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
            .padding(14)
        }
        .frame(width: 420, height: 460)
    }
}

/// A series laid over the phase's upcoming sessions, easiest first: the
/// preview says which level each session teaches (and reviews), then Apply.
struct SeriesSpreadSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let series: DrillSeries
    let sessions: [SessionEvent]
    let programId: UUID
    let done: (String) -> Void

    @State private var block: PhaseDrillEditing.Block = .warmup
    @State private var overflow: SeriesSpread.Overflow = .stop
    @State private var started = false

    private var plan: [SeriesSpread.Slot] { SeriesSpread.plan(levels: series.levels, sessions: sessions.count, overflow: overflow) }
    private func name(_ id: UUID) -> String { data.drills.first { $0.id == id }?.localizedName ?? tr("Deleted drill", "已删除的训练") }
    private func level(_ id: UUID) -> Int { series.level(of: id) ?? 0 }

    var body: some View {
        let plan = plan
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(series.displayName).font(.headline)
                HStack(spacing: 14) {
                    Picker(tr("Put it in", "排进"), selection: $block) {
                        Text(tr("Warm-up", "热身")).tag(PhaseDrillEditing.Block.warmup)
                        Text(tr("Skills", "技能")).tag(PhaseDrillEditing.Block.skills)
                    }
                    .pickerStyle(.segmented).fixedSize()
                    if series.levels.count > sessions.count {
                        Picker(tr("More levels than sessions", "级数多于课程"), selection: $overflow) {
                            Text(tr("Stop where the phase ends", "到能到的那一级为止")).tag(SeriesSpread.Overflow.stop)
                            Text(tr("Two levels in some sessions", "有的课教两级")).tag(SeriesSpread.Overflow.doubleUp)
                        }
                        .fixedSize()
                        .accessibilityIdentifier("series.overflow")
                    }
                }
                let reached = SeriesSpread.reached(plan, levels: series.levels)
                Text(tr("\(sessions.count) sessions, up to level \(reached) of \(series.levels.count). The first session of each level opens with the one before as a short review.",
                        "\(sessions.count) 节课，到第 \(reached)/\(series.levels.count) 级。每级的第一节课先用上一级热身复习。"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            Divider()
            List {
                ForEach(Array(zip(sessions, plan).enumerated()), id: \.offset) { _, pair in
                    let (session, slot) = pair
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            Text(session.startTime.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 100, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            if let review = slot.review {
                                Label(tr("Review \(level(review)) · \(name(review))", "复习 \(level(review)) · \(name(review))"),
                                      systemImage: "arrow.counterclockwise").font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(slot.teach, id: \.self) { id in
                                HStack(spacing: 6) {
                                    Text("\(level(id))").font(.caption.weight(.bold)).monospacedDigit()
                                        .frame(width: 20, height: 20)
                                        .background(Color.accentColor.opacity(0.16), in: Circle())
                                    Text(name(id))
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Apply", "排入")) {
                    let n = PhaseDrillWrites.spread(series, block: block, overflow: overflow, over: sessions,
                                                    programId: programId, data: data, undoManager: undoManager)
                    done(tr("Spread “\(series.displayName)” over \(n) session\(n == 1 ? "" : "s")", "「\(series.displayName)」已排入 \(n) 节课"))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(sessions.isEmpty)
                .accessibilityIdentifier("series.apply")
            }
            .padding(14)
        }
        .frame(width: 560, height: 600)
        .onAppear {
            guard !started else { return }
            started = true
            block = series.block
        }
    }
}
