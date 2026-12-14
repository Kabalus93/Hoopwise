import SwiftUI

// EDIT CLASS in the inspector (LEDGER CLS-039–042): name, schedule (weekdays,
// time, length), venue, age group (locked on the Guide), lead coach, dates,
// status. Save asks what the iPhone asks — WEEKDAYS changed (move a swapped
// day's sessions, add the new days', cancel the removed days' — plans flow on;
// a Guide class re-matched), ARCHIVING with sessions ahead (remove or keep
// them), DATES moved (sessions now outside; add sessions up to a later end).
// The rules are shared (classDateChange, applyWeekdayChange, prepareClassSave).

struct ClassInspector: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let program: Program
    @State private var draft: Program
    @State private var hasEnd: Bool
    @State private var weekdayChange: (added: [Weekday], removed: [Weekday])?
    @State private var archiving: Int?
    @State private var dateChange: SwiftDataManager.ClassDateChange?
    @State private var saved = false

    init(program: Program) {
        self.program = program
        _draft = State(initialValue: program)
        _hasEnd = State(initialValue: program.endDate != nil)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var hasSessions: Bool { data.sessionEvents.contains { $0.programId == program.id } }
    private var onGuide: Bool { program.skillTargets?.guide != nil }
    private var changed: Bool { draft != program || hasEnd != (program.endDate != nil) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(tr("Class", "训练班")) {
                    TextField(tr("Name", "名称"), text: $draft.name).accessibilityIdentifier("editClass.name")
                    Picker(tr("Age group", "年龄组"), selection: $draft.ageGroup) {
                        ForEach(AgeGroup.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .disabled(onGuide)
                    if onGuide { Text(tr("A class on the Guide keeps its age.", "跟随训练指南的班级年龄不变。")).font(.caption).foregroundStyle(.secondary) }
                    Picker(tr("Kind", "类型"), selection: $draft.programType) {
                        ForEach(ProgramType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .disabled(hasSessions)
                    Picker(tr("Status", "状态"), selection: $draft.status) {
                        Text(tr("Active", "进行中")).tag(ProgramStatus.active)
                        Text(tr("Archived", "已归档")).tag(ProgramStatus.archived)
                    }
                }
                Section(tr("Schedule", "排课")) {
                    HStack(spacing: 4) {
                        ForEach(Weekday.allCases, id: \.self) { d in
                            let on = draft.recurringDays.contains(d)
                            Button {
                                if on { draft.recurringDays.removeAll { $0 == d } } else { draft.recurringDays.append(d) }
                            } label: {
                                Text(zh ? ClassText.dayZh(d) : String(d.displayName.prefix(2)))
                                    .frame(minWidth: 26)
                                    .padding(.vertical, 3)
                                    .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                    .foregroundStyle(on ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .accessibilityIdentifier("editClass.days")
                    DatePicker(tr("Time", "时间"), selection: Binding(
                        get: { draft.defaultSessionTime ?? Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date())! },
                        set: { draft.defaultSessionTime = $0 }), displayedComponents: .hourAndMinute)
                    Stepper(tr("Length \(draft.defaultSessionDurationMinutes) min", "时长 \(draft.defaultSessionDurationMinutes) 分钟"),
                            value: $draft.defaultSessionDurationMinutes, in: 15...240, step: 15)
                    Picker(tr("Venue", "场地"), selection: Binding(
                        get: { draft.locationId },
                        set: { id in draft.locationId = id; draft.locationName = data.locations.first { $0.id == id }?.name ?? draft.locationName })) {
                        Text(draft.locationName ?? tr("None", "无")).tag(draft.locationId)
                        ForEach(data.scoped.locations.filter { $0.id != draft.locationId }) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section(tr("People", "人员")) {
                    Picker(tr("Lead coach", "主教练"), selection: $draft.coachId) {
                        Text(tr("None", "无")).tag(UUID?.none)
                        ForEach(data.scoped.staffCoaches) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section(tr("Dates", "日期")) {
                    DatePicker(tr("Starts", "开始"), selection: Binding(get: { draft.startDate ?? Date() }, set: { draft.startDate = $0 }),
                               displayedComponents: .date)
                    Toggle(tr("Ends", "结束"), isOn: $hasEnd)
                    if hasEnd {
                        DatePicker(tr("End", "结束日期"), selection: Binding(get: { draft.endDate ?? Date().addingTimeInterval(86_400 * 84) },
                                                                          set: { draft.endDate = $0 }), displayedComponents: .date)
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if saved { Label(tr("Saved", "已保存"), systemImage: "checkmark").foregroundStyle(.green).font(.caption) }
                Spacer()
                Button(tr("Revert", "还原")) { draft = program; hasEnd = program.endDate != nil }.disabled(!changed)
                Button(tr("Save", "保存"), action: save).keyboardShortcut("s").disabled(!changed || draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("editClass.save")
            }
            .padding(12)
        }
        .confirmationDialog(tr("Archive this class?", "归档这个训练班？"), isPresented: Binding(
            get: { archiving != nil }, set: { if !$0 { archiving = nil } }), titleVisibility: .visible) {
            let n = archiving ?? 0
            Button(tr("Archive and remove its \(n) upcoming sessions", "归档，并删除还没上的 \(n) 节课"), role: .destructive) { archiving = nil; commit(removingUpcoming: true) }
            Button(tr("Archive, keep them on the calendar", "归档，课留在日历上")) { archiving = nil; commit(removingUpcoming: false) }
            Button(tr("Cancel", "取消"), role: .cancel) { archiving = nil }
        } message: {
            Text(tr("Sessions already held stay, with their attendance, games and notes.", "已经上过的课和它们的考勤、比赛、笔记都保留。"))
        }
        .confirmationDialog(tr("Schedule changed", "排期已变"), isPresented: Binding(
            get: { weekdayChange != nil }, set: { if !$0 { weekdayChange = nil; next() } }), titleVisibility: .visible) {
            if let d = weekdayChange {
                if !d.added.isEmpty, d.added.count == d.removed.count {
                    Button(tr("Move \(days(d.removed)) sessions to \(days(d.added))", "把 \(days(d.removed)) 的训练移到 \(days(d.added))")) {
                        data.moveSessions(forProgramId: program.id, from: d.removed, to: d.added)
                        data.guideFollowsScheduleChange(programId: program.id)
                        weekdayChange = nil; next()
                    }
                }
                if !d.added.isEmpty {
                    Button(tr("Generate \(days(d.added)) sessions", "生成 \(days(d.added)) 训练")) {
                        data.applyWeekdayChange(programId: program.id, added: d.added, removed: []); weekdayChange = nil; next()
                    }
                }
                if !d.removed.isEmpty {
                    Button(tr("Cancel \(days(d.removed)) sessions", "取消 \(days(d.removed)) 训练"), role: .destructive) {
                        data.applyWeekdayChange(programId: program.id, added: [], removed: d.removed); weekdayChange = nil; next()
                    }
                }
                if !d.added.isEmpty && !d.removed.isEmpty {
                    Button(tr("Do Both", "全部应用")) {
                        data.applyWeekdayChange(programId: program.id, added: d.added, removed: d.removed); weekdayChange = nil; next()
                    }
                }
            }
            Button(tr("Skip", "暂不调整"), role: .cancel) { weekdayChange = nil; next() }
        } message: {
            Text(tr("Added days get their upcoming sessions; removed days lose their future sessions, whose plans move to the sessions that remain. Past sessions stay as history.",
                    "新增的日子会排出之后的课；移除的日子会取消之后的课，训练计划顺延到保留的课。过往训练保留。"))
        }
        .confirmationDialog(tr("The class's dates changed", "训练班的日期变了"), isPresented: Binding(
            get: { dateChange != nil }, set: { if !$0 { dateChange = nil } }), titleVisibility: .visible, presenting: dateChange) { c in
            if !c.outside.isEmpty {
                Button(tr("Remove the \(c.outside.count) outside the dates", "删除日期之外的 \(c.outside.count) 节课"), role: .destructive) {
                    data.removeSessions(c.outside); dateChange = nil
                }
            }
            if let end = c.extendTo {
                Button(tr("Add sessions up to \(end.formatted(date: .abbreviated, time: .omitted))", "排课到 \(end.formatted(date: .abbreviated, time: .omitted))")) {
                    _ = data.extendSchedule(programId: program.id, until: end); dateChange = nil
                }
            }
            Button(tr("Leave the calendar as it is", "日历保持不变"), role: .cancel) { dateChange = nil }
        } message: { _ in
            Text(tr("Sessions already held stay, with their attendance, games and notes.", "已经上过的课和它们的考勤、比赛、笔记都不动。"))
        }
        .accessibilityIdentifier("editClass")
    }

    private func days(_ list: [Weekday]) -> String {
        list.sorted { $0.rawValue < $1.rawValue }.map { zh ? ClassText.dayZh($0) : $0.displayName }.joined(separator: ", ")
    }

    @State private var pendingDates: SwiftDataManager.ClassDateChange?

    private func save() {
        if draft.status == .archived, program.status != .archived {
            let ahead = data.upcomingScheduledSessions(programId: program.id).count
            if ahead > 0 { archiving = ahead; return }
        }
        commit(removingUpcoming: false)
    }

    private func commit(removingUpcoming: Bool) {
        data.prepareClassSave(programId: program.id, removingUpcoming: removingUpcoming, archiving: draft.status == .archived)
        var updated = draft
        updated.name = updated.name.trimmingCharacters(in: .whitespaces)
        if !hasEnd { updated.endDate = nil }
        updated.updatedAt = Date()
        let old = program
        let added = Set(updated.recurringDays).subtracting(old.recurringDays).sorted { $0.rawValue < $1.rawValue }
        let removed = Set(old.recurringDays).subtracting(updated.recurringDays).sorted { $0.rawValue < $1.rawValue }
        pendingDates = data.classDateChange(from: old, to: updated, removingUpcoming: removingUpcoming)
        data.updateProgram(updated)
        undoManager?.registerUndo(withTarget: data) { dm in dm.updateProgram(old) }
        undoManager?.setActionName(tr("Edit Class", "编辑训练班"))
        saved = true
        if !added.isEmpty || !removed.isEmpty { weekdayChange = (added, removed) } else { next() }
    }

    /// After the weekday question: the dates question when the dates moved.
    private func next() {
        guard let change = pendingDates else { return }
        pendingDates = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { dateChange = change }
    }
}
