import SwiftUI

// `AddPhaseView` was the legacy two-field form. Superseded by
// `AddPhaseOnboardingView`. Removed during the FEB-aligned phase redesign.

// MARK: - Edit Program View
/// Full-surface program editor. Mirrors what `AddProgramOnboardingView`
/// captures during creation but in a single `Form` for revision. Edits are
/// staged on a local `draft` and only committed via Save, so Cancel reverts.
struct EditProgramView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var dataManager: DataManager
    @Binding var program: Program

    /// Local working copy. Bound directly to the form fields so partial edits
    /// don't leak back through the @Binding until the coach confirms Save.
    @State private var draft: Program

    /// Optional override field. When blank, the saved name falls through to
    /// the synthesised `Location · Age` form (see `Program.resolvedDisplayName`).
    @State private var customName: String = ""

    /// Mirrors the `hasEndDate` toggle from creation flow — `Program.endDate`
    /// is optional and we want a clean two-state UI.
    @State private var hasEndDate: Bool

    /// Pending schedule-delta surfaced after Save when the coach changed the
    /// recurring days. Drives the confirmation dialog that offers to backfill
    /// missing sessions on added days and/or cancel future sessions on
    /// removed days.
    @State private var pendingScheduleDelta: ScheduleDelta?
    /// Archiving a class with this many sessions still ahead: asked first.
    @State private var archivingWithUpcoming: Int?
    /// The class's dates moved: what that means for its sessions, asked
    /// after Save (after the weekday question when both changed).
    @State private var pendingDates: DateChange?
    @State private var dateChange: DateChange?
    @State private var awaitingDates = false
    /// A private client's class with no weekly slot shows "Add a regular
    /// slot" instead of seven weekday rows and a default time.
    @State private var showsSlot = false

    private struct DateChange: Identifiable {
        let id = UUID()
        /// Upcoming sessions now before the start or after the end.
        let outside: [SessionEvent]
        /// The end moved later and the class can add sessions up to it.
        let extendTo: Date?
    }

    private struct ScheduleDelta: Identifiable {
        let id = UUID()
        let added: [Weekday]
        let removed: [Weekday]
    }

    init(program: Binding<Program>) {
        self._program = program
        let snapshot = program.wrappedValue
        self._draft = State(initialValue: snapshot)
        self._customName = State(initialValue: snapshot.hasCoachAuthoredName ? snapshot.name : "")
        self._hasEndDate = State(initialValue: snapshot.endDate != nil)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// Synthesised name preview shown when the coach leaves the Name field
    /// blank — must match what the model would derive at display time.
    private var autoNamePreview: String {
        let parts = [draft.locationName, draft.ageGroup.rawValue]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? draft.ageGroup.rawValue : parts.joined(separator: " · ")
    }

    private var canSave: Bool {
        // Either valid name choice, plus end date sanity if active.
        if hasEndDate, let end = draft.endDate, let start = draft.startDate, end < start {
            return false
        }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                identitySection
                scheduleSection
                setupSection
                statusSection
            }
            .navigationTitle(isChinese ? "编辑训练班" : "Edit Class")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "保存" : "Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .confirmationDialog(
                scheduleDeltaTitle,
                isPresented: Binding(
                    get: { pendingScheduleDelta != nil },
                    set: { if !$0 { pendingScheduleDelta = nil; finish() } }
                ),
                titleVisibility: .visible,
                presenting: pendingScheduleDelta
            ) { delta in
                // A swap (Saturday → Sunday) moves the classes, plans and all.
                if !delta.added.isEmpty, delta.added.count == delta.removed.count {
                    Button(moveButtonLabel(for: delta)) {
                        dataManager.moveSessions(forProgramId: draft.id, from: delta.removed, to: delta.added)
                        dataManager.guideFollowsScheduleChange(programId: draft.id)
                        pendingScheduleDelta = nil
                        finish()
                    }
                }
                if !delta.added.isEmpty {
                    Button(generateButtonLabel(for: delta.added)) {
                        applySchedule(addedDays: delta.added, removedDays: [])
                    }
                }
                if !delta.removed.isEmpty {
                    Button(cancelButtonLabel(for: delta.removed), role: .destructive) {
                        applySchedule(addedDays: [], removedDays: delta.removed)
                    }
                }
                if !delta.added.isEmpty && !delta.removed.isEmpty {
                    Button(isChinese ? "全部应用" : "Do both") {
                        applySchedule(addedDays: delta.added, removedDays: delta.removed)
                    }
                }
                Button(isChinese ? "暂不调整" : "Skip", role: .cancel) {
                    pendingScheduleDelta = nil
                    finish()
                }
            } message: { delta in
                Text(scheduleDeltaMessage(for: delta))
            }
            .confirmationDialog(
                isChinese ? "归档这个训练班？" : "Archive this class?",
                isPresented: Binding(get: { archivingWithUpcoming != nil }, set: { if !$0 { archivingWithUpcoming = nil } }),
                titleVisibility: .visible
            ) {
                let n = archivingWithUpcoming ?? 0
                Button(isChinese ? "归档，并删除还没上的 \(n) 节课" : "Archive and remove its \(n) upcoming sessions", role: .destructive) {
                    archivingWithUpcoming = nil
                    commit(removingUpcoming: true)
                }
                Button(isChinese ? "归档，课留在日历上" : "Archive, keep them on the calendar") {
                    archivingWithUpcoming = nil
                    commit(removingUpcoming: false)
                }
                Button(isChinese ? "取消" : "Cancel", role: .cancel) { archivingWithUpcoming = nil }
            } message: {
                Text(isChinese ? "已经上过的课和它们的考勤、比赛、笔记都保留。"
                               : "Sessions already held stay, with their attendance, games and notes.")
            }
            .confirmationDialog(
                dateChange.map(dateChangeTitle) ?? "",
                isPresented: Binding(get: { dateChange != nil }, set: { if !$0 { dateChange = nil; dismiss() } }),
                titleVisibility: .visible,
                presenting: dateChange
            ) { c in
                if !c.outside.isEmpty {
                    Button(isChinese ? "删除日期之外的 \(c.outside.count) 节课" : "Remove the \(c.outside.count) outside the dates", role: .destructive) {
                        removeOutside(c); dateChange = nil; dismiss()
                    }
                }
                if let end = c.extendTo {
                    Button(isChinese ? "排课到 \(end.formatted(date: .abbreviated, time: .omitted))" : "Add sessions up to \(end.formatted(date: .abbreviated, time: .omitted))") {
                        extend(c); dateChange = nil; dismiss()
                    }
                }
                if !c.outside.isEmpty, c.extendTo != nil {
                    Button(isChinese ? "两样都做" : "Do both") {
                        removeOutside(c); extend(c); dateChange = nil; dismiss()
                    }
                }
                Button(isChinese ? "日历保持不变" : "Leave the calendar as it is", role: .cancel) {
                    dateChange = nil; dismiss()
                }
            } message: { c in
                Text(dateChangeMessage(c))
            }
        }
    }

    // MARK: - Sections

    private var identitySection: some View {
        Section {
            TextField(autoNamePreview, text: $customName)
                .textInputAutocapitalization(.words)
            TextField(
                isChinese ? "描述（可选）" : "Description (optional)",
                text: Binding(
                    get: { draft.description ?? "" },
                    set: { draft.description = $0.isEmpty ? nil : $0 }
                ),
                axis: .vertical
            )
            .lineLimit(2...6)
        } header: {
            Text(isChinese ? "名称" : "Name")
        } footer: {
            Text(isChinese
                 ? "留空则使用「\(autoNamePreview)」。"
                 : "Leave blank to use “\(autoNamePreview)”.")
        }
    }

    private var scheduleSection: some View {
        Section {
            if hidesSlot {
                Button {
                    withAnimation { showsSlot = true }
                } label: {
                    Label(isChinese ? "加一个每周固定时间" : "Add a regular weekly slot", systemImage: "calendar.badge.plus")
                }
                .accessibilityIdentifier("editClass.addSlot")
            } else {
            // Day-of-week multi-select. Native checkmark-style toggles
            // inside the Form so it matches Reminders / Calendar idioms.
            ForEach(Weekday.allCases, id: \.self) { day in
                let isOn = draft.recurringDays.contains(day)
                Button {
                    toggle(day)
                } label: {
                    HStack {
                        Text(localizedDay(day))
                            .foregroundStyle(.primary)
                        Spacer()
                        if isOn {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                                .fontWeight(.semibold)
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            DatePicker(
                isChinese ? "默认时间" : "Default time",
                selection: Binding(
                    get: { draft.defaultSessionTime ?? Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date() },
                    set: { draft.defaultSessionTime = $0 }
                ),
                displayedComponents: .hourAndMinute
            )
            }

            Stepper(
                value: $draft.defaultSessionDurationMinutes,
                in: 15...240,
                step: 15
            ) {
                HStack {
                    Text(isChinese ? "课时长度" : "Session length")
                    Spacer()
                    Text(isChinese
                         ? "\(draft.defaultSessionDurationMinutes) 分钟"
                         : "\(draft.defaultSessionDurationMinutes) min")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text(isChinese ? "时间安排" : "Schedule")
        } footer: {
            Text(hidesSlot
                 ? (isChinese ? "私教课一节一节约，不需要每周固定时间。" : "Private lessons are booked one at a time; a weekly slot is optional.")
                 : (isChinese
                    ? "时间、时长和场地的改动会同步到所有即将进行的课程；单独改过的课程保持不变。"
                    : "Time, length and venue changes apply to every upcoming session, except ones you changed on their own."))
        }
    }

    /// A private client's class with no weekdays: no weekday rows, no time.
    private var hidesSlot: Bool {
        draft.programType == .privateSessions && program.recurringDays.isEmpty && draft.recurringDays.isEmpty && !showsSlot
    }

    private var setupSection: some View {
        Section {
            Picker(isChinese ? "类型" : "Kind", selection: $draft.programType) {
                ForEach(kindChoices, id: \.self) { type in
                    Text(kindName(type)).tag(type)
                }
            }

            Picker(isChinese ? "年龄组" : "Age group", selection: $draft.ageGroup) {
                ForEach(AgeGroup.allCases, id: \.self) { age in
                    Text(age.rawValue).tag(age)
                }
            }
            // On the Guide the age is the pathway's: changing it here left
            // the class reading U12 while following the U10 programme.
            .disabled(followsGuide)

            Picker(isChinese ? "场地" : "Location", selection: locationBinding) {
                Text(isChinese ? "无" : "None").tag(UUID?.none)
                ForEach(dataManager.locations) { location in
                    Text(location.name).tag(UUID?.some(location.id))
                }
            }

            if draft.programType == .school {
                let activeSchools = dataManager.schools.filter { $0.isActive }
                if activeSchools.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "building.columns")
                            .foregroundStyle(.tertiary)
                        Text(isChinese
                             ? "请先在「机构 → 学校」中添加学校"
                             : "Add a school under Org → Schools first")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker(isChinese ? "学校" : "School", selection: $draft.schoolId) {
                        Text(isChinese ? "未指定" : "Unassigned").tag(UUID?.none)
                        ForEach(activeSchools) { school in
                            Text(school.displayName).tag(UUID?.some(school.id))
                        }
                    }
                }
            }

            let coaches = dataManager.activeStaffCoaches
            if !coaches.isEmpty {
                Picker(isChinese ? "主教练" : "Lead coach", selection: $draft.coachId) {
                    Text(isChinese ? "未指定" : "Unassigned").tag(UUID?.none)
                    ForEach(coaches) { coach in
                        Text(coach.displayName).tag(UUID?.some(coach.id))
                    }
                }
            }

            DatePicker(
                isChinese ? "开始日期" : "Start date",
                selection: Binding(
                    get: { draft.startDate ?? Date() },
                    set: { draft.startDate = $0 }
                ),
                displayedComponents: .date
            )

            Toggle(isChinese ? "设置结束日期" : "Has end date", isOn: $hasEndDate.animation())
            if hasEndDate {
                DatePicker(
                    isChinese ? "结束日期" : "End date",
                    selection: Binding(
                        get: { draft.endDate ?? draft.startDate ?? Date() },
                        set: { draft.endDate = $0 }
                    ),
                    in: (draft.startDate ?? Date.distantPast)...,
                    displayedComponents: .date
                )
            }
        } header: {
            Text(isChinese ? "设置" : "Setup")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if followsGuide {
                    Text(isChinese ? "这个班按训练指南上课：年龄组在训练班页面的指南卡片里更换（更换路径或阶段）。"
                                   : "This class follows the Guide: change its age group on the class page's Guide card (Change pathway or phase).")
                }
                if hasSessions {
                    Text(isChinese ? "已经有课的班不能在私教和团体之间互换：那会改变它的考勤从哪种课时里扣。"
                                   : "A class that has sessions cannot switch between private and group: that would change which balance its attendance is charged to.")
                }
            }
        }
    }

    private var followsGuide: Bool { program.skillTargets?.guide != nil }
    private var hasSessions: Bool { dataManager.sessionEvents.contains { $0.programId == program.id } }

    /// The kinds this class may become: with sessions, only those on its own
    /// side of private / group.
    private var kindChoices: [ProgramType] {
        guard hasSessions else { return ProgramType.allCases }
        let isPrivate = program.programType == .privateSessions
        return ProgramType.allCases.filter { ($0 == .privateSessions) == isPrivate }
    }

    private func kindName(_ type: ProgramType) -> String {
        switch type {
        case .group:           return isChinese ? "团体训练班" : "Group class"
        case .privateSessions: return isChinese ? "私教" : "Private lessons"
        case .school:          return isChinese ? "校园班" : "School class"
        case .clinic:          return isChinese ? "训练营" : "Camp or clinic"
        case .coachWorkshop:   return isChinese ? "教练研讨班" : "Coach workshop"
        case .team:            return isChinese ? "球队班" : "Team class"
        }
    }

    private var statusSection: some View {
        Section {
            // Active or Archived (Draft and Completed did nothing but drop the
            // class out of its reminders; a class already in one keeps it
            // until changed).
            Picker(isChinese ? "状态" : "Status", selection: $draft.status) {
                ForEach([ProgramStatus.active, .archived] + ([.active, .archived].contains(program.status) ? [] : [program.status]), id: \.self) { status in
                    Text(localizedStatus(status)).tag(status)
                }
            }
        } header: {
            Text(isChinese ? "状态" : "Status")
        } footer: {
            Text(isChinese
                 ? "归档的训练班离开主列表，不再有提醒；保存时会问你怎么处理它还没上的课。上过的课都保留。"
                 : "An archived class leaves the main list and its reminders stop; saving asks what to do with its upcoming sessions. Everything already held stays.")
        }
    }

    // Skill Targets is on the class page's ⋯ menu only. Its row here pushed
    // a sheet whose Save wrote this whole unsaved form at once — days, time,
    // kind, status — past Cancel and past the weekday question.

    // MARK: - Helpers

    private var locationBinding: Binding<UUID?> {
        Binding(
            get: { draft.locationId },
            set: { newId in
                draft.locationId = newId
                draft.locationName = newId.flatMap { id in
                    dataManager.locations.first(where: { $0.id == id })?.name
                }
            }
        )
    }

    private func toggle(_ day: Weekday) {
        if let i = draft.recurringDays.firstIndex(of: day) {
            draft.recurringDays.remove(at: i)
        } else {
            draft.recurringDays.append(day)
            draft.recurringDays.sort { $0.rawValue < $1.rawValue }
        }
    }

    private func localizedDay(_ day: Weekday) -> String {
        guard isChinese else { return day.displayName }
        switch day {
        case .sunday:    return "周日"
        case .monday:    return "周一"
        case .tuesday:   return "周二"
        case .wednesday: return "周三"
        case .thursday:  return "周四"
        case .friday:    return "周五"
        case .saturday:  return "周六"
        }
    }

    private func localizedStatus(_ status: ProgramStatus) -> String {
        guard isChinese else { return status.displayName }
        switch status {
        case .draft:     return "草稿"
        case .active:    return "进行中"
        case .completed: return "已完成"
        case .archived:  return "已归档"
        }
    }

    // MARK: - Save

    private func save() {
        // Archiving with sessions still ahead: ask first (they stayed on the
        // calendar, started by themselves and raised "attendance not taken").
        if draft.status == .archived, program.status != .archived {
            let ahead = dataManager.upcomingScheduledSessions(programId: program.id).count
            if ahead > 0 {
                archivingWithUpcoming = ahead
                return
            }
        }
        commit(removingUpcoming: false)
    }

    private func commit(removingUpcoming: Bool) {
        if removingUpcoming {
            for session in dataManager.upcomingScheduledSessions(programId: program.id) {
                dataManager.deleteSessionEvent(session)
            }
        }
        if draft.status == .archived { CyclePlanner.cancelReminder(programId: program.id) }
        // Resolve the name. Custom input wins; otherwise fall back to the
        // synthesised label so `hasCoachAuthoredName` correctly classifies it.
        let trimmed = customName.trimmingCharacters(in: .whitespaces)
        draft.name = trimmed.isEmpty ? autoNamePreview : trimmed

        // Honor the end-date toggle. Drop the date when toggled off so the
        // program reverts to open-ended.
        if !hasEndDate { draft.endDate = nil }

        // Compute the recurring-day delta before persisting so we can offer
        // to backfill new days / cancel removed-day futures.
        let originalDays = Set(program.recurringDays)
        let updatedDays = Set(draft.recurringDays)
        let added = Array(updatedDays.subtracting(originalDays)).sorted { $0.rawValue < $1.rawValue }
        let removed = Array(originalDays.subtracting(updatedDays)).sorted { $0.rawValue < $1.rawValue }

        let dates = dateChange(from: program, to: draft, removingUpcoming: removingUpcoming)

        draft.updatedAt = Date()
        dataManager.updateProgram(draft)
        program = draft
        pendingDates = dates

        if !added.isEmpty || !removed.isEmpty {
            pendingScheduleDelta = ScheduleDelta(added: added, removed: removed)
        } else {
            finish()
        }
    }

    /// What moving the class's start or end means for its sessions. The
    /// dates used to change alone: sessions stayed outside a shortened class
    /// and a longer class had no sessions to its new end.
    private func dateChange(from old: Program, to new: Program, removingUpcoming: Bool) -> DateChange? {
        guard !removingUpcoming, new.status != .archived else { return nil }
        let cal = Calendar.current
        func day(_ d: Date?) -> Date? { d.map { cal.startOfDay(for: $0) } }
        let startLater = day(new.startDate).map { n in day(old.startDate).map { n > $0 } ?? true } ?? false
        let endEarlier = day(new.endDate).map { n in day(old.endDate).map { n < $0 } ?? true } ?? false
        let outside = dataManager.upcomingSessions(programId: new.id,
                                                   outsideStart: startLater ? new.startDate : nil,
                                                   end: endEarlier ? new.endDate : nil)
        var extendTo: Date?
        if let n = day(new.endDate), let o = day(old.endDate), n > o, !new.recurringDays.isEmpty,
           new.skillTargets?.guide != nil || !dataManager.microCycles.contains(where: { $0.programId == new.id }) {
            let last = dataManager.sessionEvents.filter { $0.programId == new.id }.map(\.startTime).max()
            if last.map({ cal.startOfDay(for: $0) < n }) ?? true, n >= cal.startOfDay(for: Date()) { extendTo = n }
        }
        guard !outside.isEmpty || extendTo != nil else { return nil }
        return DateChange(outside: outside, extendTo: extendTo)
    }

    // MARK: - Schedule-delta dialog

    private var scheduleDeltaTitle: String {
        isChinese ? "排期已变" : "Schedule changed"
    }

    private func scheduleDeltaMessage(for delta: ScheduleDelta) -> String {
        var parts: [String] = []
        if !delta.added.isEmpty {
            let names = delta.added.map { dayName($0) }.joined(separator: ", ")
            parts.append(isChinese
                         ? "新增了 \(names)。要在日历上排出这些日子的课吗（只排还没到的日子）？"
                         : "Added \(names). Put sessions on those days on the calendar (upcoming dates only)?")
        }
        if !delta.removed.isEmpty {
            let names = delta.removed.map { dayName($0) }.joined(separator: ", ")
            parts.append(isChinese
                         ? "移除了 \(names)。要取消未来该日的训练吗？训练计划会顺延到保留的课程，过往训练会保留。"
                         : "Removed \(names). Cancel future sessions on those days? Their plans move to the sessions that remain; past sessions stay as history.")
        }
        return parts.joined(separator: "\n\n")
    }

    private func moveButtonLabel(for delta: ScheduleDelta) -> String {
        let from = delta.removed.map { dayName($0) }.joined(separator: ", ")
        let to = delta.added.map { dayName($0) }.joined(separator: ", ")
        return isChinese ? "把 \(from) 的训练移到 \(to)" : "Move \(from) sessions to \(to)"
    }

    private func generateButtonLabel(for days: [Weekday]) -> String {
        let names = days.map { dayName($0) }.joined(separator: ", ")
        return isChinese ? "生成 \(names) 训练" : "Generate \(names) sessions"
    }

    private func cancelButtonLabel(for days: [Weekday]) -> String {
        let names = days.map { dayName($0) }.joined(separator: ", ")
        return isChinese ? "取消 \(names) 训练" : "Cancel \(names) sessions"
    }

    private func dayName(_ day: Weekday) -> String {
        guard isChinese else { return day.displayName }
        switch day {
        case .sunday:    return "周日"
        case .monday:    return "周一"
        case .tuesday:   return "周二"
        case .wednesday: return "周三"
        case .thursday:  return "周四"
        case .friday:    return "周五"
        case .saturday:  return "周六"
        }
    }

    private func applySchedule(addedDays: [Weekday], removedDays: [Weekday]) {
        let mine = { dataManager.sessionEvents.filter { $0.programId == draft.id }.map(\.id) }
        let before = Set(mine())
        if !addedDays.isEmpty {
            dataManager.backfillSessions(forProgramId: draft.id, addedDays: Set(addedDays))
        }
        if !removedDays.isEmpty {
            // The sessions just made take plans but are not part of the plan
            // sequence ("Do both" handed every other plan to nobody).
            dataManager.cancelFutureSessions(forProgramId: draft.id, removedDays: Set(removedDays),
                                             fresh: Set(mine()).subtracting(before))
        }
        // A class on the Guide: phases matched and new sessions filled.
        dataManager.guideFollowsScheduleChange(programId: draft.id)
        pendingScheduleDelta = nil
        finish()
    }

    /// After Save and the weekday question: the dates question when the
    /// dates moved, else close. Presented a moment later — iOS refuses a
    /// dialog while another is still going away.
    private func finish() {
        if let change = pendingDates {
            pendingDates = nil
            awaitingDates = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dateChange = change }
        } else if !awaitingDates {
            dismiss()
        }
    }

    private func dateChangeTitle(_ c: DateChange) -> String {
        isChinese ? "训练班的日期变了" : "The class's dates changed"
    }

    private func dateChangeMessage(_ c: DateChange) -> String {
        var parts: [String] = []
        if !c.outside.isEmpty {
            parts.append(isChinese ? "有 \(c.outside.count) 节还没上的课现在在训练班日期之外。"
                                   : "\(c.outside.count) upcoming session\(c.outside.count == 1 ? " is" : "s are") now outside the class's dates.")
        }
        if let end = c.extendTo {
            let d = end.formatted(date: .abbreviated, time: .omitted)
            parts.append(isChinese ? "结束日期推后到了 \(d)，日历上的课还没排到那天。" : "The end moved to \(d); the calendar does not reach it yet.")
        }
        parts.append(isChinese ? "已经上过的课和它们的考勤、比赛、笔记都不动。" : "Sessions already held stay, with their attendance, games and notes.")
        return parts.joined(separator: " ")
    }

    private func removeOutside(_ c: DateChange) {
        for s in c.outside { dataManager.deleteSessionEvent(s) }
    }

    private func extend(_ c: DateChange) {
        if let end = c.extendTo { dataManager.extendSchedule(programId: draft.id, until: end) }
    }
}

// MARK: - MicroCycle Detail View
// MARK: - Flow Layout
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.width ?? 0, subviews: subviews, spacing: spacing)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                      y: bounds.minY + result.positions[index].y),
                         proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var rowHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                if x + size.width > maxWidth && x > 0 {
                    x = 0
                    y += rowHeight + spacing
                    rowHeight = 0
                }
                positions.append(CGPoint(x: x, y: y))
                rowHeight = max(rowHeight, size.height)
                x += size.width + spacing
                self.size.width = max(self.size.width, x)
            }
            self.size.height = y + rowHeight
        }
    }
}
