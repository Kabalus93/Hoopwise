import SwiftUI

// A CLASS (LEDGER CLS-*): everything the iPhone's class page shows, laid out
// for the Mac — the plan on the left (Schedule, Phases, Phase balance,
// Insights) and the people on the right (Roster, Group fit) from 1000 pt, one
// column narrower. Shared readers throughout (ClassSchedule, phaseBalance,
// ClassInsights, groupFit, RosterImpact).

struct ClassDetail: View {
    @Environment(\.openWindow) private var filmWindow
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
    @State private var ending: SwiftDataManager.ClassEnding?
    @State private var note: String?
    @State private var editingTargets = false
    @State private var parentGuide = false
    @State private var movingOrganization = false
    @State private var confirmDedupe = false
    @State private var dedupeResult: String?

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
            .sheet(isPresented: $editingTargets) { SkillTargetsSheet(programId: p.id) }
            .sheet(isPresented: $parentGuide) { ParentGuideSheet(program: p) }
            .sheet(isPresented: $movingOrganization) {
                MacOrganizationMoveSheet(title: p.name, current: data.organizationScope.of(p),
                                         plan: { data.organizationMovePlan(forProgram: p, to: $0) })
                    .environmentObject(data)
            }
            .alert(tr("Clean up duplicate sessions?", "清理重复课程？"), isPresented: $confirmDedupe) {
                Button(tr("Cancel", "取消"), role: .cancel) {}
                Button(tr("Clean Up", "清理"), role: .destructive) {
                    let removed = data.dedupeProgramSessions(forProgramId: p.id)
                    dedupeResult = removed == 0 ? tr("No duplicates found.", "未发现重复课程。")
                        : tr("Removed \(removed) duplicate session\(removed == 1 ? "" : "s").", "已删除 \(removed) 条重复课程。")
                }
            } message: {
                let n = duplicateCount(p)
                Text(tr("Will remove \(n) duplicate session\(n == 1 ? "" : "s"), keeping the most populated one per day and time (by drills, notes, attendance); what the others recorded is merged into it. This can't be undone.",
                        "将删除 \(n) 条重复课程，保留同一天同一时间内容最丰富的那条（按已排课、笔记、出勤判断），其余记录合并进去。此操作无法撤销。"))
            }
            .alert(tr("Cleanup complete", "清理完成"), isPresented: Binding(get: { dedupeResult != nil }, set: { if !$0 { dedupeResult = nil } })) {
                Button(tr("OK", "好")) { dedupeResult = nil }
            } message: {
                Text(dedupeResult ?? "")
            }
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
            .confirmationDialog(tr("End \(p.name)?", "结束\(p.name)？"),
                                isPresented: Binding(get: { ending != nil }, set: { if !$0 { ending = nil } }),
                                titleVisibility: .visible) {
                Button(tr("End Class", "结束训练班")) {
                    ending = nil
                    let removed = data.endClass(programId: p.id)
                    show(removed == 0 ? tr("Class ended and archived", "训练班已结束并归档")
                         : tr("Class ended · \(removed) upcoming session\(removed == 1 ? "" : "s") removed",
                              "训练班已结束 · 删除了 \(removed) 节还没上的课"))
                }
                Button(tr("Cancel", "取消"), role: .cancel) { ending = nil }
            } message: {
                Text(endMessage(ending))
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
                switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_CLASS_SHEET"] {
                case "cards": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { printingCards = true }
                case "targets": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { editingTargets = true }
                case "parents", "wording": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { parentGuide = true }
                case "phase", "editphase":
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        phaseShown = data.microCycles.filter { $0.programId == p.id }.sorted { $0.phaseNumber < $1.phaseNumber }.first
                    }
                default: break
                }
                #endif
            }
        }
    }

    // MARK: Columns

    @ViewBuilder
    private func plan(_ p: Program) -> some View {
        ScheduleBlock(program: p, open: openSession, addSession: { addingSession = true }, show: show)
        ClassFilmArchive(programID: p.id, openFilm: { film in
            filmWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id))
        }, openReel: { FilmDeskRouting.openReel($0, data: data, openWindow: filmWindow) })
        if !SessionPrivacy.isPrivate(p) { ClassGuideBlock(program: p) }
        if p.skillTargets?.guide == nil && !SessionPrivacy.isPrivate(p) { TrainingLevelBlock(program: p) }
        PhasesBlock(program: p, open: { phaseShown = $0 }, show: show)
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
                Divider()
                Button(tr("Skill Targets…", "技能目标…")) { editingTargets = true }
                    .accessibilityIdentifier("program.targets")
                Button(tr("Share with Parents…", "分享给家长…")) { parentGuide = true }
                    .accessibilityIdentifier("program.parentGuide")
                if !p.enrolledStudentIds.isEmpty {
                    Button(tr("Print Player Cards…", "打印球员卡…")) { printingCards = true }
                }
                let duplicates = duplicateCount(p)
                if duplicates > 0 {
                    Button(tr("Clean Up Duplicates (\(duplicates))…", "清理重复课程（\(duplicates)）…")) { confirmDedupe = true }
                        .accessibilityIdentifier("program.dedupe")
                }
                if OrganizationStore.hasSeveral {
                    Button(tr("Move to Another Organization…", "移到另一个机构…")) { movingOrganization = true }
                        .accessibilityIdentifier("program.moveOrganization")
                }
                Divider()
                if p.status != .archived {
                    Button(tr("End Class…", "结束训练班…")) { ending = data.classEnding(programId: p.id) }
                        .accessibilityIdentifier("program.endClass")
                }
                Button(tr("Delete Class…", "删除训练班…"), role: .destructive) { confirmDelete = true }
            } label: {
                Label(tr("More", "更多"), systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("program.more")
        }
    }

    private func openSession(_ id: UUID) { model.go(.route(.session(id))) }

    /// Sessions the cleanup would remove: program + day + START TIME.
    private func duplicateCount(_ p: Program) -> Int {
        data.duplicateSessionGroups(forProgramId: p.id).reduce(0) { $0 + max(0, $1.count - 1) }
    }

    /// What End Class does, in words, before it is done.
    private func endMessage(_ e: SwiftDataManager.ClassEnding?) -> String {
        guard let e else { return "" }
        let ahead = e.ahead == 0
            ? tr("There are no sessions ahead on the calendar.", "日历上没有还没上的课。")
            : tr("Its \(e.ahead) upcoming session\(e.ahead == 1 ? "" : "s") leave\(e.ahead == 1 ? "s" : "") the calendar.",
                 "还没上的 \(e.ahead) 节课会从日历上移除。")
        return ahead + " " + tr("The \(e.held) session\(e.held == 1 ? "" : "s") already held — attendance, games, athletes — stay. The class moves to Archived, where you can restore it.",
                                "上过的 \(e.held) 节课、出勤、比赛和学员都保留。训练班移到“已归档”，可以随时恢复。")
    }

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
            Text([ClassText.type(program.programType), ClassText.scheduleLine(program),
                  program.coachId.flatMap { id in data.staffCoaches.first { $0.id == id }?.name }].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: 0) {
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
                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
            Text(value).font(.mac(.figure)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 4)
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
                            Text(next.startTime.shown(.dateTime.weekday(.wide).day().month().hour().minute())).font(.headline)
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
            let needed = program.skillTargets?.guide != nil && canAddWeeks ? data.guideSessionsNeeded(programId: program.id) : 0
            if needed > 0 {
                let weeks = Int((Double(needed) / Double(max(1, program.recurringDays.count))).rounded(.up))
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("The Guide's remaining phases need \(needed) more sessions (about \(weeks) weeks).",
                            "训练指南剩下的阶段还需要 \(needed) 节课（约 \(weeks) 周）。"))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(tr("Add the \(needed)", "添加这 \(needed) 节")) {
                        let n = data.extendSchedule(programId: program.id, sessions: needed)
                        show(n == 0 ? tr("Nothing to add", "没有可添加的日期") : tr("\(n) sessions added", "添加了 \(n) 节课"))
                    }
                    .controlSize(.small)
                    .accessibilityIdentifier("program.schedule.addGuide")
                }
            }
            if let last = summary.last {
                let soon = (Calendar.current.dateComponents([.day], from: Date(), to: last).day ?? 99) <= 21
                Text(tr("\(summary.upcoming) ahead · scheduled through \(last.shown(date: .abbreviated, time: .omitted))",
                        "还有 \(summary.upcoming) 节 · 排到 \(last.shown(date: .abbreviated, time: .omitted))"))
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
    let show: (String) -> Void
    @State private var adding = false
    @State private var managing = false
    @State private var planning = false
    @State private var cycleNote: String?

    private var followsGuide: Bool { program.skillTargets?.guide != nil }
    private var isPrivate: Bool { SessionPrivacy.isPrivate(program) }

    var body: some View {
        let phases = ClassSchedule.chronological(data.microCycles.filter { $0.programId == program.id },
                                                 sessions: data.sessionEvents.filter { $0.programId == program.id })
        let guideIds = Set(program.skillTargets?.guide?.guidePhaseIds.values.map { $0 } ?? [])
        if !phases.isEmpty || !SessionPrivacy.isPrivate(program) {
            CardSection(title: tr("Phases", "阶段"), id: "program.phases") {
                // With no phases the empty state below offers both ways.
                if !followsGuide && !phases.isEmpty {
                    HStack(spacing: 6) {
                        Button(tr("Manage…", "管理…")) { managing = true }
                            .accessibilityIdentifier("program.managePhases")
                        Button(tr("Add Phase…", "添加阶段…")) { adding = true }
                            .accessibilityIdentifier("program.phases.add")
                    }
                    .controlSize(.small)
                }
            } content: {
                if let cycleNote {
                    Label(cycleNote, systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(.green)
                        .accessibilityIdentifier("cycle.result")
                }
                if phases.isEmpty {
                    if followsGuide {
                        Text(tr("The Guide's phases appear once sessions are on the calendar.", "日历上有课后会出现训练指南的阶段。"))
                            .foregroundStyle(.secondary)
                    } else {
                        emptyState
                    }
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
                // The next cycle starts the day after the last phase. Not on a
                // Guide class (its phases are the Guide's) nor a private one.
                if !phases.isEmpty && !followsGuide && !isPrivate {
                    Button(tr("Plan the Next Cycle…", "规划下一周期…")) { planning = true }
                        .accessibilityIdentifier("cycle.planNext")
                }
            }
            .sheet(isPresented: $adding) { PhaseEditor(programId: program.id, phase: nil) }
            .sheet(isPresented: $managing) { ManagePhasesSheet(program: program, open: open) }
            .sheet(isPresented: $planning) {
                CyclePlannerSheet(program: program) { r in
                    cycleNote = tr("\(r.phases) phases · \(r.sessionsCreated) new sessions · \(r.sessionsPlanned) plans",
                                   "已创建 \(r.phases) 个阶段 · 新增 \(r.sessionsCreated) 节课 · 生成 \(r.sessionsPlanned) 份计划")
                    show(cycleNote ?? "")
                }
            }
            #if DEBUG
            .onAppear {
                switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_CLASS_SHEET"] {
                case "cycle": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { planning = true }
                case "phases": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { managing = true }
                default: break
                }
            }
            #endif
        }
    }

    /// No phases yet: plan a whole cycle (when the age has template phases) or add one.
    private var emptyState: some View {
        let templates = PhaseTemplateStore.shared.defaultPhases(for: program.ageGroup).count
        return HStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up").font(.title2).foregroundStyle(Color(hex: program.colorHex))
                .frame(width: 40, height: 40)
                .background(Color(hex: program.colorHex).opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("No phases yet", "暂无阶段")).font(.headline)
                Text(tr("Phases, sessions and plans for \(program.ageGroup.rawValue) from a target date, level and the library — or add one by hand.",
                        "按目标日期、水平和训练库为 \(program.ageGroup.rawValue) 规划阶段、课程与计划，或手动添加。"))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if templates > 0 && !isPrivate {
                Button(tr("Plan a Cycle…", "规划周期…")) { planning = true }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("cycle.plan")
            }
            Button(tr("Add Phase…", "添加阶段…")) { adding = true }
        }
        .accessibilityIdentifier("program.phases.empty")
    }

    private func dates(_ p: MicroCycle) -> String {
        guard let s = p.startDate, let e = p.endDate else { return tr("Not scheduled", "未安排") }
        return "\(s.shown(date: .abbreviated, time: .omitted)) – \(e.shown(date: .abbreviated, time: .omitted)) · " + tr("\(p.durationWeeks) wk", "\(p.durationWeeks) 周")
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
    @State private var addingSession = false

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
                    Text(s.startTime.shown(.dateTime.weekday(.abbreviated).day().month().hour().minute())).monospacedDigit()
                    MediaIndicator(session: s)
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
                Button(tr("Add a Session…", "添加一节课…")) { addingSession = true }
                    .accessibilityIdentifier("phase.addSession")
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 560, height: 620)
        .accessibilityIdentifier("phase.page")
        .sheet(isPresented: $editing) { PhaseEditor(programId: program.id, phase: phase) }
        .sheet(isPresented: $addingSession) {
            NewSessionSheet(start: ClassSessionDay.next(for: program, inside: phase, data: data), presetClass: program.id)
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_CLASS_SHEET"] == "editphase" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { editing = true }
            }
        }
        #endif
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
    @State private var advanced = false
    @State private var skillShown: DrillAttribute?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var key: String { "\(program.id)|\(data.sessionEvents.count)|\(data.players.map(\.skills.axes.count).reduce(0, +))" }

    var body: some View {
        CardSection(title: tr("Insights", "洞察"), id: "program.insights") {
            HStack(spacing: 10) {
                Text(tr("\(report.rated) of \(report.members) rated · \(SkillBlend.Preset.current.title(chinese: zh))",
                        "\(report.members) 人中 \(report.rated) 人有评分 · \(SkillBlend.Preset.current.title(chinese: zh))"))
                    .font(.caption).foregroundStyle(.secondary)
                // LEDGER CLS-020: the class's advanced stats (HoopwiseMac/Athletes/AthleteEvidence.swift).
                Button { advanced = true } label: { Label(tr("Advanced Stats…", "进阶数据…"), systemImage: "tablecells") }
                    .controlSize(.small)
                    .accessibilityIdentifier("insights.advanced")
            }
        } content: {
            HStack {
                Text(tr("GROUP FOCUS", "全组重点")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                // LEDGER CLS-021: one skill across the class.
                Menu(tr("One Skill Across the Class", "看一项技能")) {
                    ForEach(DrillAttribute.allCases, id: \.self) { a in
                        Button(a.title(chinese: zh)) { skillShown = a }
                    }
                }
                .menuStyle(.borderlessButton).fixedSize().controlSize(.small)
                .accessibilityIdentifier("insights.skill.menu")
            }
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
                            Button(row.axis.title(chinese: zh)) { skillShown = row.axis }
                                .buttonStyle(.link)
                                .help(tr("The class on this skill", "全班在这项技能上的情况"))
                                .accessibilityIdentifier("insights.focus.skill")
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
        .sheet(isPresented: $advanced) { ClassAdvancedStatsSheet(program: program) }
        .sheet(item: $skillShown) { axis in ClassSkillSheet(program: program, axis: axis, report: report) }
    }

    private func name(_ id: UUID) -> String { data.students.first { $0.id == id }?.primaryDisplayName ?? "—" }
}

// MARK: - Insights in a sheet (LEDGER CLS-022, GMS-016)

/// The class's insights on their own — a session's Games tab opens them.
struct ClassInsightsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let program: Program
    var showAthlete: (UUID) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(program.name).font(.headline)
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            ScrollView {
                if program.enrolledStudentIds.count >= SkillLevel.minimumGroup && !SessionPrivacy.isPrivate(program) {
                    InsightsBlock(program: program, showAthlete: { id in dismiss(); showAthlete(id) })
                        .padding(22)
                } else {
                    ContentUnavailableView(tr("No insights yet", "还没有洞察"), systemImage: "chart.bar.doc.horizontal",
                                           description: Text(tr("A group class of three athletes or more has insights.", "三名学员以上的集体班才有洞察。")))
                        .padding(40)
                }
            }
        }
        .frame(width: 760, height: 680)
        .accessibilityIdentifier("insights.sheet")
    }
}

/// A class's next free session day from `phase`'s start (else today), at the
/// class's time — where Add a Session opens.
@MainActor
enum ClassSessionDay {
    static func next(for program: Program, inside phase: MicroCycle?, data: DataManager, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let t = program.defaultSessionTime.map { cal.dateComponents([.hour, .minute], from: $0) }
        let hour = t?.hour ?? 18, minute = t?.minute ?? 30
        let from = max(cal.startOfDay(for: phase?.startDate ?? now), cal.startOfDay(for: now))
        let mine = data.sessionEvents.filter { $0.programId == program.id }
        let next = ClassSchedule.newStarts(weekdays: program.recurringDays, hour: hour, minute: minute, count: 1, from: from,
                                           taken: Set(mine.map { cal.startOfDay(for: $0.startTime) }), now: now, calendar: cal).first
        return next ?? cal.date(bySettingHour: hour, minute: minute, second: 0, of: from) ?? from
    }
}
