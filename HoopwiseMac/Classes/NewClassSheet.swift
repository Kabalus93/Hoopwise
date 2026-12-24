import SwiftUI

// NEW CLASS (LEDGER NCL-*; File ▸ New ▸ Class ⌃⌘C): one sheet instead of the
// iPhone's steps — kind, age, dates, the weekly schedule (and how many
// sessions it puts on the calendar), venue, athletes, how it is planned (the
// Guide with its level, your own phases, session by session). Created
// through the shared ClassCreation rules — the same class the iPhone makes.

struct NewClassSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    var onCreated: (Program) -> Void = { _ in }

    @State private var draft = ClassCreation.Draft()
    @State private var pickingAthletes = false
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var guideAge: String? { ClassCreation.guideAge(for: draft.ageGroup) }
    private var levelSuggestion: (level: Int, rated: Int, average: Double)? {
        let students = data.students.filter { draft.studentIds.contains($0.id) }
        return DrillPlanGenerator.suggestedLevel(students: students, players: students.compactMap { data.player(for: $0.id) })
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(tr("Class", "训练班")) {
                    Picker(tr("Kind", "类型"), selection: $draft.type) {
                        ForEach([ProgramType.group, .school, .privateSessions, .clinic, .coachWorkshop], id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .accessibilityIdentifier("newClass.kind")
                    if draft.type != .coachWorkshop {
                        Picker(tr("Age group", "年龄组"), selection: $draft.ageGroup) {
                            ForEach(AgeGroup.allCases.filter { $0 != .adult }, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .accessibilityIdentifier("newClass.age")
                    }
                    TextField(tr("Name", "名称"), text: $draft.customName, prompt: Text(draft.autoName))
                        .accessibilityIdentifier("newClass.name")
                    MacOrganizationPicker(organization: $draft.organization)
                        .accessibilityIdentifier("newClass.organization")
                }
                if !draft.isPrivate {
                    Section(tr("Dates", "日期")) {
                        DatePicker(tr("Starts", "开始"), selection: $draft.startDate, displayedComponents: .date)
                        if !draft.isCamp { Toggle(tr("Ends on a date", "有结束日期"), isOn: $draft.hasEndDate) }
                        if draft.hasFixedEnd {
                            DatePicker(tr("Ends", "结束"), selection: $draft.endDate, in: draft.startDate..., displayedComponents: .date)
                        } else {
                            Text(tr("Open-ended: \(ClassCreation.openEndedHorizonWeeks) weeks go on the calendar now; add more from the class.",
                                    "不设结束：先排 \(ClassCreation.openEndedHorizonWeeks) 周，之后在训练班页面再加。"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section(draft.isPrivate ? tr("Regular slot (optional)", "固定时间（可选）") : tr("Weekly schedule", "每周安排")) {
                    HStack(spacing: 4) {
                        ForEach(Weekday.allCases, id: \.self) { d in
                            let on = draft.recurringDays.contains(d)
                            Button {
                                if on { draft.recurringDays.removeAll { $0 == d } } else { draft.recurringDays.append(d) }
                            } label: {
                                Text(zh ? ClassText.dayZh(d) : String(d.displayName.prefix(2)))
                                    .frame(minWidth: 26).padding(.vertical, 3)
                                    .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                    .foregroundStyle(on ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("newClass.day.\(d.rawValue)")
                        }
                    }
                    if !draft.recurringDays.isEmpty || draft.isCamp {
                        DatePicker(tr("Time", "时间"), selection: $draft.sessionTime, displayedComponents: .hourAndMinute)
                        Picker(tr("Length", "时长"), selection: $draft.sessionDurationMinutes) {
                            ForEach([45, 60, 75, 90, 120], id: \.self) { Text(tr("\($0) min", "\($0) 分钟")).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(countLine).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("newClass.count")
                }
                Section(tr("Where and who", "地点与学员")) {
                    Picker(tr("Venue", "场地"), selection: $draft.locationId) {
                        Text(tr("Choose…", "选择…")).tag(UUID?.none)
                        ForEach(data.scoped.locations) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .onChange(of: draft.locationId) { _, id in
                        draft.locationName = data.locations.first { $0.id == id }?.name
                        draft.placeName = draft.locationName
                    }
                    LabeledContent(tr("Athletes", "学员")) {
                        Button(draft.studentIds.isEmpty ? tr("Choose…", "选择…") : tr("\(draft.studentIds.count) chosen", "已选 \(draft.studentIds.count) 人")) {
                            pickingAthletes = true
                        }
                    }
                }
                if draft.asksPlan {
                    Section(tr("How will you plan it?", "课怎么安排？")) {
                        Picker("", selection: $draft.plan) {
                            if guideAge != nil { Text(tr("Follow the Hoopsidian Guide (recommended)", "跟随 Hoopsidian 训练指南（推荐）")).tag(ClassCreation.Plan.guide) }
                            Text(tr("Your own phases", "自己的阶段")).tag(ClassCreation.Plan.cycle)
                            Text(tr("Session by session", "逐节安排")).tag(ClassCreation.Plan.none)
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()
                        .accessibilityIdentifier("newClass.plan")
                        if draft.plan == .guide, let age = guideAge {
                            Picker(tr("Level", "级别"), selection: $draft.track) {
                                ForEach(["C", "B", "A"], id: \.self) { t in
                                    if let p = Guide.shared.pathway(age: age, track: t) {
                                        Text("\(t) · \(Guide.shared.trackTitle(t, chinese: zh))" + (p.isDraft ? tr(" (draft)", "（草稿）") : "")).tag(t)
                                    }
                                }
                            }
                            .accessibilityIdentifier("newClass.track")
                            if let s = levelSuggestion {
                                Text(tr("The chosen athletes' ratings point at \(ClassCreation.suggestedTrack(level: s.level)) (training level \(s.level), \(s.rated) rated).",
                                        "所选学员的评分指向 \(ClassCreation.suggestedTrack(level: s.level))（训练水平 \(s.level)，\(s.rated) 人有评分）。"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if draft.plan == .cycle {
                            Text(cyclePreview).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let reason = blocked { Text(reason).font(.caption).foregroundStyle(.orange) }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Create Class", "创建训练班")) {
                    let program = data.createClass(draft, level: levelSuggestion?.level ?? 3)
                    onCreated(program)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(blocked != nil)
                .accessibilityIdentifier("newClass.create")
            }
            .padding(14)
        }
        .frame(width: 560, height: 700)
        .sheet(isPresented: $pickingAthletes) {
            AthleteChooser(chosen: Binding(get: { Set(draft.studentIds) }, set: { draft.studentIds = Array($0) }))
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft.coachId = data.loggedInCoachId
            draft.organization = data.organizationForNewRecords
            draft.sessionTime = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
            draft.endDate = Calendar.current.date(byAdding: .weekOfYear, value: 8, to: Date()) ?? Date()
            draft.plan = guideAge != nil ? .guide : .none
        }
        .onChange(of: draft.ageGroup) { _, _ in
            if draft.plan == .guide && guideAge == nil { draft.plan = .none }
        }
    }

    private var countLine: String {
        if draft.createsNoSessions {
            return draft.isPrivate ? tr("No sessions are created: book each lesson from the calendar or the client's contract.", "不会排课：每节课在日历里或从学员的合同里单独约。")
                                   : tr("No days picked yet.", "还没选上课的日子。")
        }
        let n = draft.sessionDates.count
        return tr("\(n) sessions go on the calendar.", "会在日历上排 \(n) 节课。")
    }

    private var cyclePreview: String {
        let input = CyclePlanner.Input(program: draft.program(id: UUID()), start: draft.startDate, target: draft.effectiveEndDate,
                                       level: levelSuggestion?.level ?? 3, emphasis: [])
        let phases = CyclePlanner.plan(input)
        guard !phases.isEmpty else { return tr("No phase templates for this age — sessions are made one by one.", "这个年龄没有阶段模板——课程逐节安排。") }
        return phases.enumerated().map { i, p in
            "\(i + 1). " + p.template.instantiate(programId: input.program.id, phaseNumber: i + 1, startingOn: p.start).title + tr(" · \(p.weeks) wk", " · \(p.weeks) 周")
        }.joined(separator: "\n")
    }

    private var blocked: String? {
        if !MacOrganizationPicker.isChosen(draft.organization) { return tr("Choose the organization.", "请选择机构。") }
        if draft.type != .school, draft.locationId == nil { return tr("Choose a venue.", "请选择场地。") }
        if !draft.isPrivate, !draft.isCamp, draft.recurringDays.isEmpty { return tr("Pick the days it meets.", "请选上课的日子。") }
        return nil
    }
}

/// Every athlete of the organization shown, to tick.
struct AthleteChooser: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Binding var chosen: Set<UUID>
    @State private var query = ""

    var body: some View {
        let pool = data.scoped.students.filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        VStack(spacing: 0) {
            TextField(tr("Search", "搜索"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List(pool, selection: $chosen) { s in
                HStack { AthleteAvatar(student: s, size: 24); Text(s.primaryDisplayName) }.tag(s.id)
            }
            Divider()
            HStack {
                Text(tr("\(chosen.count) chosen", "已选 \(chosen.count) 人")).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 420, height: 520)
    }
}
