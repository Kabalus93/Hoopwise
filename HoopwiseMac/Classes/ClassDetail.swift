import SwiftUI

// A CLASS (LEDGER CLS-*): everything the iPhone's class page shows, laid out
// for the Mac — the plan on the left (Schedule, Phases, Phase balance,
// Insights) and the people on the right (Roster, Group fit) from 1000 pt, one
// column narrower. Shared readers throughout (ClassSchedule, phaseBalance,
// ClassInsights, groupFit, RosterImpact).

struct ClassDetail: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let programId: UUID
    let model: WindowModel
    @State private var phaseShown: MicroCycle?
    @State private var addingSession = false
    @State private var printingCards = false
    @State private var addingAthletes = false
    @State private var removing: (ids: [UUID], change: RosterImpact.ClassChange)?
    @State private var confirmDelete = false
    @State private var note: String?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { data.programs.first { $0.id == programId } }

    var body: some View {
        if let p = program {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        ClassHeader(program: p)
                        if geo.size.width >= 1000 {
                            HStack(alignment: .top, spacing: 28) {
                                VStack(alignment: .leading, spacing: 24) { plan(p) }.frame(maxWidth: .infinity)
                                VStack(alignment: .leading, spacing: 24) { people(p) }.frame(width: 380)
                            }
                        } else {
                            plan(p)
                            people(p)
                        }
                    }
                    .padding(24)
                }
            }
            .toolbar { toolbar(p) }
            .sheet(item: $phaseShown) { phase in PhaseSheet(program: p, phase: phase, open: openSession) }
            .sheet(isPresented: $printingCards) { ClassCardsSheet(programId: p.id, sessionId: nil) }
            .sheet(isPresented: $addingSession) {
                NewSessionSheet(start: nextFreeStart(p), presetClass: p.id) { openSession($0) }
            }
            .sheet(isPresented: $addingAthletes) {
                ClassRosterPicker(program: p) { ids in change(p, to: p.enrolledStudentIds + ids) }
            }
            .alert(removalTitle, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button(tr("Remove from the Class", "移出训练班"), role: .destructive) {
                    if let r = removing { apply(p, to: p.enrolledStudentIds.filter { !r.ids.contains($0) }) }
                    removing = nil
                }
                Button(tr("Cancel", "取消"), role: .cancel) { removing = nil }
            } message: {
                Text(removing.map { RosterImpact.classRemovalMessage($0.change, chinese: zh) } ?? "")
            }
            .confirmationDialog(tr("Delete \(p.name)?", "删除\(p.name)？"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Delete Class", "删除训练班"), role: .destructive) { data.deleteProgram(p) }
            } message: {
                Text(tr("Its phases and sessions are deleted too; anything charged for those sessions is returned to the balances.",
                        "它的阶段和课程也会删除；这些课扣过的课时会退回。"))
            }
            .overlay(alignment: .bottom) {
                if let note {
                    Text(note).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule()).padding(.bottom, 16)
                }
            }
            .onAppear {
                if p.skillTargets?.guide != nil { _ = data.normalizePhaseNumbers(programId: p.id) }
                #if DEBUG
                if ProcessInfo.processInfo.environment["HOOPWISE_MAC_CLASS_SHEET"] == "cards" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { printingCards = true }
                }
                #endif
            }
        }
    }

    // MARK: Columns

    @ViewBuilder
    private func plan(_ p: Program) -> some View {
        ScheduleBlock(program: p, open: openSession, addSession: { addingSession = true }, show: show)
        if !SessionPrivacy.isPrivate(p) { ClassGuideBlock(program: p) }
        PhasesBlock(program: p, open: { phaseShown = $0 })
        if !SessionPrivacy.isPrivate(p) { PhaseBalanceBlock(program: p) }
        if !SessionPrivacy.isPrivate(p) && p.enrolledStudentIds.count >= 3 { InsightsBlock(program: p, showAthlete: model.showAthlete) }
        if !p.objectives.isEmpty {
            CardSection(title: tr("Objectives", "目标")) {
                ForEach(Array(p.objectives.enumerated()), id: \.offset) { i, o in
                    Text("\(i + 1). \(o)").fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func people(_ p: Program) -> some View {
        RosterBlock(program: p, add: { addingAthletes = true }, remove: { ids in ask(p, removing: ids) }, showAthlete: model.showAthlete)
        let fit = data.groupFit(of: p)
        if !fit.isEmpty {
            CardSection(title: tr("Group Fit", "分组是否合适"), id: "program.groupFit") {
                ForEach(fit) { s in
                    HStack {
                        if let student = data.students.first(where: { $0.id == s.studentId }) {
                            AthleteAvatar(student: student, program: p.id, size: 24)
                            Text(student.primaryDisplayName)
                        }
                        Spacer()
                        Text(s.reasons.map(reason).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.showAthlete(s.studentId) }
                    .accessibilityIdentifier("program.groupFit.row")
                }
                Text(tr("For you only — never shown to an athlete or parent.", "只给教练看——不会给学员或家长看到。")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func reason(_ r: GroupFit.Reason) -> String {
        switch r {
        case .older(let band): tr("Older than the group (\(band.rawValue))", "比本组年龄大（\(band.rawValue)）")
        case .top: tr("Could move up", "可以升组")
        case .bottom: tr("Bottom of the group", "组里最弱")
        }
    }

    // MARK: Actions

    @ToolbarContentBuilder
    private func toolbar(_ p: Program) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button(tr("Add a Session…", "添加一节课…")) { addingSession = true }
                Button(tr("Add Athletes…", "添加学员…")) { addingAthletes = true }
                if !p.enrolledStudentIds.isEmpty {
                    Button(tr("Print Player Cards…", "打印球员卡…")) { printingCards = true }
                }
                Divider()
                Button(tr("Delete Class…", "删除训练班…"), role: .destructive) { confirmDelete = true }
            } label: {
                Label(tr("More", "更多"), systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("program.more")
        }
    }

    private func openSession(_ id: UUID) { model.go(.route(.session(id))) }

    private func show(_ text: String) {
        note = text
        Task { try? await Task.sleep(for: .seconds(2.5)); if note == text { note = nil } }
    }

    private func nextFreeStart(_ p: Program) -> Date {
        let cal = Calendar.current
        let last = data.sessionEvents.filter { $0.programId == p.id }.map(\.startTime).max() ?? Date()
        var day = cal.startOfDay(for: max(last, Date()))
        for _ in 0..<14 {
            day = cal.date(byAdding: .day, value: 1, to: day) ?? day
            let weekday = Weekday(rawValue: cal.component(.weekday, from: day))
            if p.recurringDays.isEmpty || weekday.map(p.recurringDays.contains) == true { break }
        }
        if let t = p.defaultSessionTime {
            let c = cal.dateComponents([.hour, .minute], from: t)
            return cal.date(bySettingHour: c.hour ?? 17, minute: c.minute ?? 0, second: 0, of: day) ?? day
        }
        return cal.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
    }

    private var removalTitle: String {
        guard let r = removing else { return "" }
        let names = r.change.removed.compactMap { id in data.students.first { $0.id == id }?.primaryDisplayName }
        if names.count == 1 { return tr("Remove \(names[0]) from the class?", "把\(names[0])移出训练班？") }
        return tr("Remove \(names.count) athletes from the class?", "把 \(names.count) 人移出训练班？")
    }

    private func ask(_ p: Program, removing ids: [UUID]) {
        let after = p.enrolledStudentIds.filter { !ids.contains($0) }
        let change = RosterImpact.classChange(programId: p.id, before: p.enrolledStudentIds, after: after,
                                              programs: data.programs, sessions: data.sessionEvents)
        removing = (ids, change)
    }

    private func change(_ p: Program, to ids: [UUID]) {
        var seen = Set<UUID>()
        apply(p, to: ids.filter { seen.insert($0).inserted })
    }

    /// Through the enrolment writers: the class's upcoming sessions follow;
    /// held sessions keep who was there. One undo step.
    private func apply(_ p: Program, to ids: [UUID]) {
        let before = p.enrolledStudentIds
        data.setClassRoster(programId: p.id, to: ids)
        undoManager?.registerUndo(withTarget: data) { dm in dm.setClassRoster(programId: p.id, to: before) }
        undoManager?.setActionName(tr("Change Roster", "修改名单"))
        let joined = ids.filter { !before.contains($0) }.count, left = before.filter { !ids.contains($0) }.count
        show(joined > 0 ? tr("\(joined) joined the class and its upcoming sessions", "\(joined) 人加入训练班及之后的课")
                        : tr("\(left) left the class", "\(left) 人离开训练班"))
    }
}

// MARK: - Header

private struct ClassHeader: View {
    @EnvironmentObject private var data: DataManager
    let program: Program

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let sessions = data.sessionEvents.filter { $0.programId == program.id }
        let held = sessions.filter { $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) }.count
        let phases = data.microCycles.filter { $0.programId == program.id }.count
        let ratings = program.enrolledStudentIds.compactMap { data.player(for: $0)?.skills.ratedAverage }
        let rated = sessions.filter { $0.rating ?? 0 > 0 }.sorted { $0.startTime > $1.startTime }.prefix(8)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                RoundedRectangle(cornerRadius: 3).fill(Color(hex: program.colorHex)).frame(width: 6, height: 28)
                Text(program.name).font(.mac(.largeTitle)).lineLimit(2)
                Text(program.ageGroup.rawValue).font(.headline).padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color(hex: program.colorHex).opacity(0.18), in: Capsule())
                if program.status == .archived { Text(tr("Archived", "已归档")).foregroundStyle(.secondary) }
            }
            Text([program.programType.displayName, ClassText.scheduleLine(program),
                  program.coachId.flatMap { id in data.staffCoaches.first { $0.id == id }?.name }].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary)
            HStack(spacing: 0) {
                figure(tr("Athletes", "学员"), "\(program.enrolledStudentIds.count)")
                figure(tr("Phases", "阶段"), "\(phases)")
                figure(tr("Sessions", "课程"), "\(held)/\(sessions.count)")
                figure(tr("Avg Rating", "平均评分"), ratings.isEmpty ? "–" : String(format: "%.1f", ratings.reduce(0, +) / Double(ratings.count)))
                if rated.count >= 3 {
                    figure(tr("Recent Sessions", "最近课程"), String(format: "%.1f★", Double(rated.compactMap(\.rating).reduce(0, +)) / Double(rated.count)))
                }
            }
            .padding(.vertical, 10)
            .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.mac(.figure)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Schedule

private struct ScheduleBlock: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    let open: (UUID) -> Void
    let addSession: () -> Void
    let show: (String) -> Void

    private var canAddWeeks: Bool {
        !program.recurringDays.isEmpty && !SessionPrivacy.isPrivate(program)
            && (program.skillTargets?.guide != nil || !data.microCycles.contains { $0.programId == program.id })
    }

    var body: some View {
        let summary = ClassSchedule.summary(programId: program.id, sessions: data.sessionEvents)
        CardSection(title: tr("Schedule", "排课"), id: "program.schedule") {
            HStack(spacing: 6) {
                if canAddWeeks {
                    Menu(tr("Add Weeks", "加几周")) {
                        ForEach([4, 8, 12], id: \.self) { w in
                            Button(tr("\(w) weeks", "\(w) 周")) {
                                let n = data.extendSchedule(programId: program.id, weeks: w)
                                show(tr("\(n) sessions added", "添加了 \(n) 节课"))
                            }
                        }
                    }
                    .fixedSize()
                    .accessibilityIdentifier("program.schedule.addWeeks")
                }
                Button(tr("One Session…", "一节课…"), action: addSession)
            }
            .controlSize(.small)
        } content: {
            if let next = summary.next {
                Button { open(next.id) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("NEXT", "下一节")).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                            Text(next.startTime.formatted(.dateTime.weekday(.wide).day().month().hour().minute())).font(.headline)
                            Text(next.curriculum.totalDrillCount > 0 ? tr("Planned", "已有计划") : tr("No plan yet", "还没有计划"))
                                .font(.caption).foregroundStyle(next.curriculum.totalDrillCount > 0 ? Color.secondary : Color.orange)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("program.schedule.next")
            } else {
                Text(SessionPrivacy.isPrivate(program) ? tr("Lessons are booked one at a time.", "私教课逐次预约。")
                                                        : tr("Nothing on the calendar.", "日历上没有课。")).foregroundStyle(.secondary)
            }
            if let last = summary.last {
                let soon = (Calendar.current.dateComponents([.day], from: Date(), to: last).day ?? 99) <= 21
                Text(tr("\(summary.upcoming) ahead · scheduled through \(last.formatted(date: .abbreviated, time: .omitted))",
                        "还有 \(summary.upcoming) 节 · 排到 \(last.formatted(date: .abbreviated, time: .omitted))"))
                    .foregroundStyle(soon ? Color.orange : Color.secondary)
                    .accessibilityIdentifier("program.schedule.through")
            }
        }
    }
}

// MARK: - Phases

private struct PhasesBlock: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    let open: (MicroCycle) -> Void
    @State private var adding = false

    var body: some View {
        let phases = ClassSchedule.chronological(data.microCycles.filter { $0.programId == program.id },
                                                 sessions: data.sessionEvents.filter { $0.programId == program.id })
        let guideIds = Set(program.skillTargets?.guide?.guidePhaseIds.values.map { $0 } ?? [])
        if !phases.isEmpty || !SessionPrivacy.isPrivate(program) {
            CardSection(title: tr("Phases", "阶段"), id: "program.phases") {
                if program.skillTargets?.guide == nil {
                    Button(tr("Add Phase…", "添加阶段…")) { adding = true }
                        .controlSize(.small)
                        .accessibilityIdentifier("program.phases.add")
                }
            } content: {
                if phases.isEmpty {
                    Text(program.skillTargets?.guide != nil ? tr("The Guide's phases appear once sessions are on the calendar.", "日历上有课后会出现训练指南的阶段。")
                                                            : tr("No phases — sessions are planned one by one.", "没有阶段——课程逐节计划。"))
                        .foregroundStyle(.secondary)
                }
                ForEach(phases) { phase in
                    let now = Date()
                    let current = (phase.startDate ?? .distantFuture) <= now && (phase.endDate ?? .distantPast) >= now
                    Button { open(phase) } label: {
                        HStack(spacing: 10) {
                            Text("\(phase.phaseNumber)").font(.headline).monospacedDigit().frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(phase.title).lineLimit(1)
                                    if current { Text(tr("NOW", "进行中")).font(.caption2.weight(.bold)).foregroundStyle(.green) }
                                    if guideIds.contains(phase.id) { Text(tr("Guide", "指南")).font(.caption2.weight(.bold)).foregroundStyle(.blue) }
                                }
                                Text(dates(phase)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(current ? "program.phase.now" : "program.phase")
                }
            }
            .sheet(isPresented: $adding) { PhaseEditor(programId: program.id, phase: nil) }
        }
    }

    private func dates(_ p: MicroCycle) -> String {
        guard let s = p.startDate, let e = p.endDate else { return tr("Not scheduled", "未安排") }
        return "\(s.formatted(date: .abbreviated, time: .omitted)) – \(e.formatted(date: .abbreviated, time: .omitted)) · " + tr("\(p.durationWeeks) wk", "\(p.durationWeeks) 周")
    }
}

/// A phase: its figures, its sessions (open one), focus and objectives.
private struct PhaseSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let phase: MicroCycle
    let open: (UUID) -> Void
    @State private var editing = false
    @State private var confirmDelete = false

    private var fromGuide: Bool { program.skillTargets?.guide?.guidePhaseIds.values.contains(phase.id) ?? false }

    var body: some View {
        let phase = data.microCycles.first { $0.id == self.phase.id } ?? self.phase
        let sessions = data.sessionEvents.filter { $0.microCycleId == phase.id }.sorted { $0.startTime < $1.startTime }
        let held = sessions.filter { $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) }.count
        let planned = sessions.filter { $0.curriculum.totalDrillCount > 0 }.count
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("PHASE \(phase.phaseNumber)", "第 \(phase.phaseNumber) 阶段")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Text(phase.title).font(.mac(.title))
                if let d = phase.description, !d.isEmpty { Text(d).foregroundStyle(.secondary) }
                Text(tr("\(phase.durationWeeks) weeks · \(sessions.count) sessions · \(held) held · \(planned) planned",
                        "\(phase.durationWeeks) 周 · \(sessions.count) 节课 · 已上 \(held) · 已计划 \(planned)"))
                    .monospacedDigit()
                if !phase.focus.isEmpty {
                    Text(tr("Focus: ", "重点：") + phase.focus.map(\.title).joined(separator: ", ")).foregroundStyle(.secondary)
                }
                ForEach(Array(phase.objectives.enumerated()), id: \.offset) { i, o in Text("\(i + 1). \(o)").font(.callout) }
            }
            .padding(20)
            Divider()
            List(sessions) { s in
                HStack {
                    Text(s.startTime.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute())).monospacedDigit()
                    Spacer()
                    Text(s.status.title).foregroundStyle(.secondary)
                    Text(s.curriculum.totalDrillCount > 0 ? tr("Planned", "已有计划") : "—").foregroundStyle(.secondary).frame(width: 70)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { dismiss(); open(s.id) }
                .contextMenu { Button(tr("Open Session", "打开课程")) { dismiss(); open(s.id) } }
            }
            Divider()
            HStack {
                if fromGuide {
                    Text(tr("A Guide phase — the Guide sets it.", "训练指南的阶段——由指南安排。")).font(.caption).foregroundStyle(.secondary)
                } else {
                    Button(tr("Edit Phase…", "编辑阶段…")) { editing = true }.accessibilityIdentifier("phase.edit")
                    Button(tr("Delete Phase…", "删除阶段…"), role: .destructive) { confirmDelete = true }
                }
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 560, height: 620)
        .accessibilityIdentifier("phase.page")
        .sheet(isPresented: $editing) { PhaseEditor(programId: program.id, phase: phase) }
        .confirmationDialog(tr("Delete this phase?", "删除这个阶段？"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete Phase", "删除阶段"), role: .destructive) {
                data.deleteMicroCycle(phase)
                _ = data.normalizePhaseNumbers(programId: program.id)
                dismiss()
            }
        } message: {
            Text(tr("Its sessions stay on the calendar, with their plans, attendance and games — they just no longer belong to a phase.",
                    "它的课程留在日历上，计划、考勤和比赛都保留——只是不再属于某个阶段。"))
        }
    }
}

// MARK: - Phase balance

private struct PhaseBalanceBlock: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    @State private var phaseId: UUID?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let phases = data.microCycles.filter { $0.programId == program.id }.sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
        let now = Date()
        let fallback = phases.first { ($0.startDate ?? .distantFuture) <= now && ($0.endDate ?? .distantPast) >= now }
            ?? phases.first { ($0.startDate ?? .distantPast) > now } ?? phases.last
        if let phase = phases.first(where: { $0.id == phaseId }) ?? fallback {
            let b = data.phaseBalance(program: program, phase: phase)
            let neglected = PlanCoverage.neglected(plan: b.minutes, target: b.target)
            let leans = PlanCoverage.emphasis(b.minutes).prefix(3)
            CardSection(title: tr("Phase Balance", "阶段训练平衡"), id: "program.coverage") {
                if phases.count > 1 {
                    Picker("", selection: Binding(get: { phase.id }, set: { phaseId = $0 })) {
                        ForEach(phases) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden().fixedSize()
                }
            } content: {
                HStack(alignment: .top, spacing: 20) {
                    OctagonChart(values: PlanCoverage.normalized(b.minutes), target: b.target, chinese: zh)
                        .frame(width: 240, height: 190)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("\(b.planned.count) of \(b.sessions.count) sessions planned", "\(b.planned.count) / \(b.sessions.count) 节课已有计划"))
                            .foregroundStyle(.secondary)
                        if !leans.isEmpty { Text(tr("Leans on: ", "侧重：") + leans.map(\.title).joined(separator: ", ")) }
                        if b.planned.isEmpty {
                            Text(tr("No session of this phase has a plan yet.", "这个阶段的课还没有计划。")).foregroundStyle(.secondary)
                        } else if !neglected.isEmpty {
                            Text(tr("Neglected: ", "被忽略：") + neglected.map(\.title).joined(separator: ", ")).foregroundStyle(.orange)
                        } else if b.target != nil {
                            Label(tr("Covers the phase focus", "覆盖了阶段重点"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Roster

private struct RosterBlock: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    let add: () -> Void
    let remove: ([UUID]) -> Void
    let showAthlete: (UUID) -> Void
    @State private var selection = Set<UUID>()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    struct Row: Identifiable {
        let id: UUID
        let name: String
        let grade: String
        let attendance: Int
        let balance: String
        let level: SkillTier?
    }

    var body: some View {
        let rows = program.enrolledStudentIds.compactMap { id -> Row? in
            guard let s = data.students.first(where: { $0.id == id }) else { return nil }
            let entries = AthleteAttendance.entries(for: id, sessions: data.sessionEvents.filter { $0.programId == program.id }, programs: data.programs)
            return Row(id: id, name: s.primaryDisplayName, grade: s.currentSchoolGrade()?.shortName(chinese: zh) ?? "",
                       attendance: AthleteAttendance.totals(entries).rate ?? -1,
                       balance: data.headlineLine(for: id)?.headline(chinese: zh) ?? "—",
                       level: data.skillTier(for: id, program: program.id))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        CardSection(title: tr("Athletes · \(rows.count)", "学员 · \(rows.count)"), id: "program.roster") {
            Button(tr("Add…", "添加…"), action: add).controlSize(.small).accessibilityIdentifier("program.roster.add")
        } content: {
            Table(rows, selection: $selection) {
                TableColumn(tr("Name", "姓名")) { r in
                    HStack(spacing: 6) {
                        if let level = r.level { Circle().fill(Color(hex: level.hex)).frame(width: 7, height: 7) }
                        Text(r.name)
                    }
                }
                TableColumn(tr("Grade", "年级")) { r in Text(r.grade).foregroundStyle(.secondary) }.width(50)
                TableColumn(tr("Attend.", "出勤")) { r in Text(r.attendance < 0 ? "—" : "\(r.attendance)%").monospacedDigit() }.width(54)
                TableColumn(tr("Balance", "课时")) { r in Text(r.balance).foregroundStyle(.secondary).lineLimit(1) }
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                if ids.count == 1, let id = ids.first { Button(tr("Open Athlete", "打开学员")) { showAthlete(id) } }
                Button(tr("Remove from the Class…", "移出训练班…"), role: .destructive) { remove(Array(ids)) }
            } primaryAction: { ids in
                if let id = ids.first { showAthlete(id) }
            }
            .frame(minHeight: CGFloat(min(rows.count, 12)) * 26 + 34)
            .onDeleteCommand { if !selection.isEmpty { remove(Array(selection)) } }
        }
    }
}

/// Athletes not on the class, to add (multi-select).
private struct ClassRosterPicker: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let add: ([UUID]) -> Void
    @State private var picked = Set<UUID>()
    @State private var query = ""

    var body: some View {
        let pool = data.scoped.students.filter { !program.enrolledStudentIds.contains($0.id) && (query.isEmpty || $0.matchesSearch(query)) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        VStack(spacing: 0) {
            TextField(tr("Search", "搜索"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List(pool, selection: $picked) { s in
                HStack { AthleteAvatar(student: s, size: 24); Text(s.primaryDisplayName) }.tag(s.id)
            }
            Divider()
            HStack {
                Text(tr("They join the class and its upcoming sessions.", "他们会加入训练班及之后的课。")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Add \(picked.count)", "添加 \(picked.count) 人")) { add(Array(picked)); dismiss() }
                    .keyboardShortcut(.defaultAction).disabled(picked.isEmpty)
            }
            .padding(12)
        }
        .frame(width: 440, height: 520)
    }
}

// MARK: - Insights

private struct InsightsBlock: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    let showAthlete: (UUID) -> Void
    @State private var report = ClassInsights.Report()
    @State private var rerating: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var key: String { "\(program.id)|\(data.sessionEvents.count)|\(data.players.map(\.skills.axes.count).reduce(0, +))" }

    var body: some View {
        CardSection(title: tr("Insights", "洞察"), id: "program.insights") {
            Text(tr("\(report.rated) of \(report.members) rated · \(SkillBlend.Preset.current.title(chinese: zh))",
                    "\(report.members) 人中 \(report.rated) 人有评分 · \(SkillBlend.Preset.current.title(chinese: zh))"))
                .font(.caption).foregroundStyle(.secondary)
        } content: {
            Text(tr("GROUP FOCUS", "全组重点")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if report.focus.contains(where: \.isFocus) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                    GridRow {
                        Text(tr("Skill", "技能")); Text(tr("Rated", "评分")).gridColumnAlignment(.trailing)
                        Text(tr("Data", "数据")).gridColumnAlignment(.trailing); Text(tr("Trained", "训练占比")).gridColumnAlignment(.trailing)
                        Text(tr("Sample", "样本"))
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(report.focus.filter(\.isFocus)) { row in
                        GridRow {
                            Text(row.axis.title(chinese: zh)).foregroundStyle(Color.accentColor)
                            Text(InsightText.one(row.rated)); Text(InsightText.one(row.data))
                            Text(InsightText.percent(row.trained))
                            Text(row.sample.text(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                }
            } else {
                Text(tr("The class is level — no skill stands out as the focus.", "全组水平均衡——没有特别需要加强的技能。")).foregroundStyle(.secondary)
            }
            if !report.candidates.isEmpty {
                Text(tr("PRIVATE SESSION CANDIDATES", "私教课人选")).font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 6)
                ForEach(report.candidates) { c in
                    HStack {
                        Text(name(c.studentId))
                        Text(c.focus.map { $0.title(chinese: zh) }.joined(separator: ", ")).foregroundStyle(.orange)
                        Spacer()
                        Text(tr("\(InsightText.one(abs(c.gap))) behind", "落后 \(InsightText.one(abs(c.gap)))")).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { showAthlete(c.studentId) }
                    .accessibilityIdentifier("insights.candidate")
                }
            }
            if !report.disagreements.isEmpty {
                Text(tr("YOUR RATING AGAINST THE DATA", "你的评分与数据")).font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 6)
                ForEach(report.disagreements) { d in
                    HStack {
                        Text(name(d.studentId))
                        Text(d.axis.title(chinese: zh)).foregroundStyle(.secondary)
                        Spacer()
                        Text(tr("you \(d.rating) · data \(InsightText.one(d.data))", "评分 \(d.rating) · 数据 \(InsightText.one(d.data))")).monospacedDigit()
                        Button(tr("Re-rate…", "重新评分…")) { rerating = data.students.first { $0.id == d.studentId } }
                            .controlSize(.small)
                            .accessibilityIdentifier("insights.rerate")
                    }
                    .accessibilityIdentifier("insights.disagreement")
                }
            }
        }
        .task(id: key) {
            let evaluations = Dictionary(data.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
            report = ClassInsights.make(program: program, evaluations: evaluations, sessions: data.sessionEvents, drills: data.drills)
        }
        .sheet(item: $rerating) { s in EvaluateEveryoneSheet(students: [s]) }
    }

    private func name(_ id: UUID) -> String { data.students.first { $0.id == id }?.primaryDisplayName ?? "—" }
}
