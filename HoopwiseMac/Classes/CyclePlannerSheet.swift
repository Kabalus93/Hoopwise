import SwiftUI

// PLAN A CYCLE (LEDGER PHS-011, CLS-025, CLS-027): dates, level and emphasis
// in; phases with sessions and session plans out (the shared CyclePlanner —
// the iPhone's engine). The preview on the right re-plans with every change,
// so the coach sees the phases before anything is written. Create is one
// undo step: Edit ▸ Undo takes the new phases and sessions away again and
// puts back the plans and the level it changed.

struct CyclePlannerSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let program: Program
    var onDone: (CyclePlanner.Result) -> Void = { _ in }

    @State private var start = Date()
    @State private var target = Date()
    @State private var level: Double = 3
    @State private var emphasis: [ActivityType] = []
    @State private var suggested: [ActivityType] = []
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var enrolled: [Student] { data.students.filter { program.enrolledStudentIds.contains($0.id) } }
    private var players: [Player] { enrolled.compactMap { data.player(for: $0.id) } }

    private var input: CyclePlanner.Input {
        .init(program: data.programs.first { $0.id == program.id } ?? program, start: start, target: target,
              level: Int(level.rounded()), emphasis: emphasis)
    }
    private var weeks: Int {
        max(1, Int((Double((Calendar.current.dateComponents([.day], from: start, to: target).day ?? 0) + 1) / 7).rounded()))
    }

    var body: some View {
        let planned = CyclePlanner.plan(input)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Form {
                    dates
                    levelSection
                    emphasisSection
                }
                .formStyle(.grouped)
                .frame(width: 400)
                Divider()
                preview(planned)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text(program.endDate == nil
                     ? tr("This class has no end date, but every cycle needs a date to deliver by. You'll be reminded to plan the next cycle two weeks before it.",
                          "训练班没有结束日期，但每个周期都需要一个目标日期来衡量球员成长。结束前两周会提醒你规划下一周期。")
                     : tr("You'll be reminded to plan the next cycle two weeks before the target.", "结束前两周会提醒你规划下一周期。"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Create", "创建")) { create(planned) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(planned.isEmpty)
                    .accessibilityIdentifier("cycle.create")
            }
            .padding(14)
        }
        .frame(width: 860, height: 620)
        .accessibilityIdentifier("cycle.sheet")
        .onAppear(perform: load)
    }

    // MARK: Left

    private var dates: some View {
        Section(tr("Dates", "日期")) {
            DatePicker(tr("Starts", "开始"), selection: $start, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                .accessibilityIdentifier("cycle.start")
            DatePicker(tr("Deliver by", "目标日期"), selection: $target, in: start.addingTimeInterval(7 * 86_400)..., displayedComponents: .date)
                .accessibilityIdentifier("cycle.target")
            HStack(spacing: 6) {
                ForEach([8, 12, 16], id: \.self) { w in
                    Button(tr("\(w) wks", "\(w) 周")) {
                        target = Calendar.current.date(byAdding: .day, value: w * 7 - 1, to: start) ?? target
                    }
                }
                if let end = program.endDate, end > start {
                    Button(tr("Class end", "到训练班结束")) { target = end }
                }
            }
            .controlSize(.small)
            if let phase = overlappedPhase {
                VStack(alignment: .leading, spacing: 6) {
                    Label(tr("This date is inside “\(phase.title)”: the phases would overlap, and its sessions from then on would go to the new cycle.",
                             "这个日期在「\(phase.title)」里面：两个阶段会重叠，那段时间的课会归到新的阶段。"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    if let after = dayAfterLastPhase {
                        Button(tr("Start after the last phase", "从最后一个阶段之后开始")) {
                            start = after
                            if target < start.addingTimeInterval(7 * 86_400) {
                                target = Calendar.current.date(byAdding: .day, value: 12 * 7 - 1, to: start) ?? target
                            }
                        }
                        .controlSize(.small)
                        .accessibilityIdentifier("cycle.startAfter")
                    }
                }
                .accessibilityIdentifier("cycle.overlap")
            }
        }
    }

    private var overlappedPhase: MicroCycle? {
        let cal = Calendar.current
        let day = cal.startOfDay(for: start)
        return data.microCycles.first { phase in
            guard phase.programId == program.id, let s = phase.startDate, let e = phase.endDate else { return false }
            return cal.startOfDay(for: s) <= day && day <= cal.startOfDay(for: e)
        }
    }

    private var dayAfterLastPhase: Date? {
        let cal = Calendar.current
        guard let last = data.microCycles.filter({ $0.programId == program.id }).compactMap(\.endDate).max(),
              let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: last)) else { return nil }
        return max(next, cal.startOfDay(for: Date()))
    }

    private var levelSection: some View {
        let l = Int(level.rounded())
        return Section {
            LabeledContent(tr("Training level", "训练水平")) {
                Text("\(l) · \(TrainingLevel.name(l, chinese: zh))").foregroundStyle(Color.accentColor).fontWeight(.semibold)
            }
            Slider(value: $level, in: 1...5, step: 1) { Text(tr("Training level", "训练水平")) } minimumValueLabel: { Text("1") } maximumValueLabel: { Text("5") }
                .labelsHidden()
                .accessibilityIdentifier("cycle.level")
            Text(TrainingLevel.cycleFootnote(l, ageGroup: program.ageGroup, chinese: zh)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var emphasisSection: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(CyclePlanner.emphasisChoices) { t in
                    let on = emphasis.contains(t)
                    Button {
                        if on { emphasis.removeAll { $0 == t } } else { emphasis.append(t) }
                    } label: {
                        Text(t.title).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                            .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(on ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("cycle.emphasis")
                }
            }
        } header: {
            Text(tr("Emphasis", "重点"))
        } footer: {
            Text(suggested.isEmpty
                 ? tr("Not enough evaluations or game stats to suggest an emphasis yet — pick your own. Added to every phase's focus.",
                      "球员评估与比赛数据还不足以建议重点，可自行选择。加入每个阶段的重点。")
                 : tr("Preselected from player evaluations and game stats; change freely. Added to every phase's focus.",
                      "已按球员评估与比赛数据预选，可修改。加入每个阶段的重点。"))
        }
    }

    // MARK: Right

    private func preview(_ phases: [CyclePlanner.PlannedPhase]) -> some View {
        let total = phases.reduce(0) { $0 + $1.sessionCount }
        return VStack(alignment: .leading, spacing: 0) {
            Text(tr("Preview · \(weeks) weeks · \(total) sessions", "预览 · \(weeks) 周 · \(total) 节课"))
                .font(.headline).padding(16)
                .accessibilityIdentifier("cycle.total")
            Divider()
            if phases.isEmpty {
                ContentUnavailableView(tr("No cycle yet", "还没有周期"), systemImage: "calendar.badge.exclamationmark",
                                       description: Text(tr("The target must be at least a week after the start", "目标日期需晚于开始日期至少一周")))
            } else {
                List {
                    ForEach(Array(phases.enumerated()), id: \.offset) { i, p in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.headline).monospacedDigit()
                                .frame(width: 26, height: 26)
                                .background(Color.accentColor.opacity(0.14), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.template.title.resolve()).font(.headline)
                                Text("\(p.start.formatted(.dateTime.month().day())) – \(p.end.formatted(.dateTime.month().day()))")
                                    .font(.callout).foregroundStyle(.secondary)
                                if !p.focus.isEmpty {
                                    Text(p.focus.prefix(4).map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(tr("\(p.weeks) wk · \(p.sessionCount) sessions", "\(p.weeks) 周 · \(p.sessionCount) 节"))
                                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .accessibilityIdentifier("cycle.phase")
                    }
                }
                .listStyle(.inset)
            }
            Divider()
            Text(tr("Sessions are created on the class's days and every session gets a plan, in date order so review and new material build up. Sessions already on those dates join their phase; plans you've written are left alone.",
                    "将在训练班上课日创建课程，并为每节课生成计划（按日期顺序，复习与新内容逐步推进）。已有的课程会归入对应阶段，你写好的计划不会改动。"))
                .font(.caption).foregroundStyle(.secondary).padding(12)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Load / create

    private func load() {
        guard !loaded else { return }
        loaded = true
        let cal = Calendar.current
        let defaultStart = CyclePlanner.nextCycleStart(programId: program.id, phases: data.microCycles) ?? program.startDate ?? Date()
        start = max(cal.startOfDay(for: defaultStart), cal.startOfDay(for: Date()))
        if let end = program.endDate, end > start.addingTimeInterval(7 * 86_400) {
            target = end
        } else {
            target = cal.date(byAdding: .day, value: 12 * 7 - 1, to: start) ?? start
        }
        let (resolved, _) = DrillPlanGenerator.resolveLevel(program: program, students: enrolled, players: players)
        level = Double(resolved)
        let games = data.sessionEvents.filter { $0.programId == program.id }.flatMap(\.games)
        suggested = CyclePlanner.suggestedEmphasis(students: enrolled, players: players, games: games)
        emphasis = suggested
    }

    private func create(_ planned: [CyclePlanner.PlannedPhase]) {
        let before = ClassSnapshot(data, programId: program.id)
        let result = CyclePlanner.apply(planned, input: input, dataManager: data)
        // Undone, the cycle's "plan the next cycle" reminder goes too (same undo group).
        let id = program.id
        undoManager?.registerUndo(withTarget: data) { _ in CyclePlanner.cancelReminder(programId: id) }
        before.registerUndo(undoManager, data: data, name: tr("Plan a Cycle", "规划训练周期"))
        onDone(result)
        dismiss()
    }
}
