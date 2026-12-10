import SwiftUI

// MARK: - New Class
/// The step flow that creates a class. One question a screen, large title,
/// one accent colour.
///
/// REWORKED 4 Dec 2026 (Luther: "review it and improve it … when the moment to
/// choose whether or not to use phases, suggest if Guide should be used").
/// What was wrong with the flow before:
///   · every question was asked of every kind of class — a private client was
///     asked for training phases, and leaving the weekdays empty quietly made a
///     session for EVERY day of the next twelve weeks;
///   · "Use phases" made N empty phases with no dates and NO sessions at all;
///   · days, time and length were three screens for one answer;
///   · the questions were in English only.
/// Now the steps follow the kind of class (`steps`), the weekly schedule is one
/// screen, and the last question is HOW THE CLASS IS PLANNED: the HoopWise
/// Guide (recommended when the age has a programme — level C · B · A, suggested
/// from the chosen athletes' evaluations), phases laid out by the cycle
/// planner with a first plan for every session, or session by session.
struct AddProgramOnboardingView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    /// Called after a class is created, so the parent can show it.
    var onCreated: ((Program) -> Void)? = nil

    @State private var step: Step = .type
    /// A row of the review was tapped: Continue goes straight back to it.
    @State private var editingFromReview = false

    @State private var programType: ProgramType?
    @State private var ageGroup: AgeGroup = .u12
    @State private var startDate: Date = Date()
    @State private var hasEndDate: Bool = false
    @State private var endDate: Date = Calendar.current.date(byAdding: .weekOfYear, value: 8, to: Date()) ?? Date()
    @State private var recurringDays: Set<Weekday> = []
    @State private var sessionTime: Date = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var sessionDurationMinutes: Int = 90
    @State private var locationId: UUID?
    @State private var newLocationName: String = ""
    @State private var schoolId: UUID?
    @State private var selectedStudentIds: Set<UUID> = []
    @State private var showingStudentPicker = false
    @State private var plan: PlanChoice = .none
    @State private var planTouched = false
    @State private var track = "C"
    @State private var trackTouched = false
    @State private var cyclePreview: [CyclePhasePreview] = []
    /// Left blank, the class is named `Location · Age`.
    @State private var customName: String = ""
    /// The new class's organization (ORGANIZATIONS.md): the one shown, else
    /// asked on the first step when Both are shown.
    @State private var organization: UUID?
    @State private var organizationSet = false

    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese

    enum Step: Int { case type, age, dates, schedule, location, athletes, plan, review }

    /// How the class's sessions get their plans.
    enum PlanChoice: String { case guide, cycle, none }

    struct CyclePhasePreview: Identifiable {
        let id = UUID()
        let title: String
        let weeks: Int
    }

    // MARK: - Which questions this kind of class is asked

    private var isPrivate: Bool { programType == .privateSessions }
    private var isCamp: Bool { programType == .clinic }

    /// The steps for the chosen kind, in order. A private client is not asked
    /// for dates or a plan; a camp or a coaches' workshop is not offered the
    /// Guide (a curriculum of 80 sessions).
    private var steps: [Step] {
        switch programType {
        case .privateSessions: return [.type, .athletes, .age, .schedule, .location, .review]
        case .coachWorkshop:   return [.type, .dates, .schedule, .location, .athletes, .review]
        case .clinic:          return [.type, .age, .dates, .schedule, .location, .athletes, .review]
        default:               return [.type, .age, .dates, .schedule, .location, .athletes, .plan, .review]
        }
    }

    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }

    private func title(_ step: Step) -> String {
        switch step {
        case .type:     return isChinese ? "开什么样的班？" : "What kind of class?"
        case .age:      return isChinese ? "哪个年龄组？" : "Which age group?"
        case .dates:    return isChinese ? "什么时候开始？" : "When does it run?"
        case .schedule: return isPrivate ? (isChinese ? "有固定时间吗？" : "Is there a regular slot?")
                                         : (isChinese ? "每周怎么上？" : "The weekly schedule")
        case .location: return isChinese ? "在哪里上课？" : "Where does it happen?"
        case .athletes: return isPrivate ? (isChinese ? "给谁上课？" : "Who is it for?")
                                         : (isChinese ? "谁在这个班？" : "Who is in it?")
        case .plan:     return isChinese ? "课怎么安排？" : "How will you plan it?"
        case .review:   return isChinese ? "可以创建了" : "Ready to create"
        }
    }

    private func subtitle(_ step: Step) -> String {
        switch step {
        case .type:
            return isChinese ? "选最接近的一种，后面的问题会跟着变。" : "Pick the closest one. The next questions follow from it."
        case .age:
            return isChinese ? "年龄组决定训练库、训练指南和分组比较用哪一档。"
                             : "The age group decides which drills, which Guide programme and which peers the class is read against."
        case .dates:
            return isCamp ? (isChinese ? "训练营有开始和结束两个日期。" : "A camp runs between two dates.")
                          : (isChinese ? "选开始日期。固定期限的班再设结束日期。" : "Set the start. Add an end date only if the class has a fixed length.")
        case .schedule:
            if isPrivate {
                return isChinese ? "可以不选：私教课通常一节一节约。" : "Optional. Most private lessons are booked one at a time."
            }
            return isCamp ? (isChinese ? "不选日子 = 期间每天都上。" : "No days picked means every day of the camp.")
                          : (isChinese ? "上课的日子、开始时间和每节多长。" : "The days it meets, when it starts and how long a session is.")
        case .location:
            return isChinese ? "每节课默认在这里。" : "Every session starts out here."
        case .athletes:
            return isChinese ? "现在选，或创建之后再加。" : "Choose them now, or add them after creating."
        case .plan:
            return isChinese ? "之后随时可以在训练班页面更改。" : "You can change this later on the class page."
        case .review:
            return isChinese ? "点任何一行可以回去修改。" : "Tap any row to change it."
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progressBar

                Group {
                    switch step {
                    case .type:     typeStep
                    case .age:      ageStep
                    case .dates:    datesStep
                    case .schedule: scheduleStep
                    case .location: locationStep
                    case .athletes: athletesStep
                    case .plan:     planStep
                    case .review:   reviewStep
                    }
                }
                .id(step)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                bottomBar
            }
            .filmRoomPage()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text("\(stepIndex + 1) / \(steps.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("newClass.step")
                }
            }
            .sheet(isPresented: $showingStudentPicker) {
                AthletePickerSheet(
                    title: isChinese ? "选择学员" : "Select Athletes",
                    students: organizationStudents,
                    initialSelection: selectedStudentIds,
                    accentColor: .accentColor
                ) { ids in
                    selectedStudentIds = Set(ids)
                }
            }
            .onAppear {
                if organization == nil { organization = dataManager.organizationForNewRecords }
            }
            #if DEBUG
            .onAppear(perform: debugJump)
            #endif
        }
    }

    #if DEBUG
    /// HOOPWISE_NEWCLASS_STEP=schedule|plan|review (+ HOOPWISE_NEWCLASS_AGE=U8)
    /// opens the flow on that step of a Wednesday + Thursday group class, to
    /// look at it without tapping through.
    private func debugJump() {
        let env = ProcessInfo.processInfo.environment
        guard let name = env["HOOPWISE_NEWCLASS_STEP"] else { return }
        programType = .group
        ageGroup = AgeGroup(rawValue: env["HOOPWISE_NEWCLASS_AGE"] ?? "U10") ?? .u10
        recurringDays = [.wednesday, .thursday]
        if dataManager.locations.isEmpty, ScreenshotStore.isActive { dataManager.addLocation(Location(name: "Demo Gym")) }
        locationId = dataManager.locations.first?.id
        selectedStudentIds = Set(dataManager.students.prefix(6).map(\.id))
        let target: Step = ["schedule": .schedule, "plan": .plan, "review": .review, "age": .age, "dates": .dates][name] ?? .type
        preparePlanStep()
        step = target
    }
    #endif

    // MARK: - Progress + Bottom Bar

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * CGFloat(stepIndex + 1) / CGFloat(max(steps.count, 1)))
                    .animation(.easeInOut(duration: 0.25), value: step)
            }
        }
        .frame(height: 4)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            if let reason = blockedReason {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("newClass.blocked")
            }
            HStack(spacing: 12) {
                if stepIndex > 0 {
                    Button {
                        go(to: steps[stepIndex - 1])
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .frame(width: 50, height: 50)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityLabel(isChinese ? "上一步" : "Back")
                    .accessibilityIdentifier("newClass.back")
                }

                Button(action: advance) {
                    Text(continueLabel)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(blockedReason != nil || !canAdvance)
                .accessibilityIdentifier("newClass.continue")
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .padding(.top, 8)
        .background(.filmBar)
    }

    private var continueLabel: String {
        if step == .review { return isChinese ? "创建训练班" : "Create Class" }
        if step == .athletes && selectedStudentIds.isEmpty { return isChinese ? "稍后再加" : "Skip for now" }
        if editingFromReview { return isChinese ? "好了" : "Done" }
        return isChinese ? "继续" : "Continue"
    }

    private var canAdvance: Bool {
        switch step {
        case .type: return programType != nil
        case .location:
            // A school class is held at its school: the school is the place.
            if programType == .school { return schoolId != nil }
            return locationId != nil
        default: return true
        }
    }

    /// Why Continue is off, said in words under the content.
    private var blockedReason: String? {
        switch step {
        case .type where !OrganizationPickerRow.isChosen(organization):
            return isChinese ? "先选择这个训练班属于哪个机构。" : "First choose which organization this class belongs to."
        case .dates where (hasEndDate || isCamp) && endDate < startDate:
            return isChinese ? "结束日期早于开始日期。" : "The end date is before the start."
        case .schedule where recurringDays.isEmpty && !isPrivate && !isCamp:
            return isChinese ? "至少选一个上课的日子。" : "Pick at least one day the class meets."
        case .schedule where plannedSessionCount == 0 && !recurringDays.isEmpty && hasFixedEnd:
            return isChinese ? "所选的日子不在日期范围内：一节课也不会有。" : "None of the picked days falls between the two dates: there would be no session."
        default:
            return nil
        }
    }

    private func advance() {
        if step == .review {
            createProgram()
            return
        }
        if editingFromReview, steps.contains(.review) {
            editingFromReview = false
            go(to: .review)
            return
        }
        if stepIndex + 1 < steps.count { go(to: steps[stepIndex + 1]) }
    }

    private func go(to next: Step) {
        if next == .plan { preparePlanStep() }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { step = next }
    }

    // MARK: - Step Header

    private func stepHeader(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title(step))
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle(step))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    /// One selectable card: an icon, a title, a line, a check when chosen.
    private func choiceCard<Extra: View>(icon: String, title: String, detail: String, selected: Bool,
                                         tint: Color = .accentColor, badge: String? = nil, identifier: String,
                                         action: @escaping () -> Void,
                                         @ViewBuilder extra: () -> Extra = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: action) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(selected ? tint : .secondary)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(title).font(.headline).foregroundStyle(.primary)
                            if let badge {
                                Text(badge)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(tint.opacity(0.16), in: Capsule())
                                    .foregroundStyle(tint)
                            }
                        }
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? tint : Color(.tertiaryLabel))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if selected { extra() }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? tint : .clear, lineWidth: 2))
    }

    // MARK: - Type

    private var typeStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.type)
                if OrganizationStore.hasSeveral {
                    HStack {
                        Label(isChinese ? "机构" : "Organization", systemImage: "building.2")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        OrganizationPickerRow(organization: $organization)
                            .labelsHidden()
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .accessibilityIdentifier("newClass.organization")
                }
                VStack(spacing: 12) {
                    typeCard(.group, title: isChinese ? "团体训练班" : "Group class",
                             detail: isChinese ? "每周固定时间上课的一组学员" : "A group that meets every week on the same days")
                    typeCard(.privateSessions, title: isChinese ? "私教" : "Private lessons",
                             detail: isChinese ? "1对1，或最多3人的小组" : "One client, or a small group of up to three")
                    typeCard(.school, title: isChinese ? "校园班" : "School class",
                             detail: isChinese ? "在合作学校上的课（公司与学校结算）" : "Held at a partner school, billed between the company and the school")
                    typeCard(.clinic, title: isChinese ? "训练营" : "Camp or clinic",
                             detail: isChinese ? "两个日期之间，每天或选定的日子" : "Between two dates, every day or on chosen days")
                    typeCard(.coachWorkshop, title: isChinese ? "教练研讨班" : "Coach workshop",
                             detail: isChinese ? "给其他教练上的培训" : "Training you lead for other coaches")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    private func kindTitle(_ type: ProgramType) -> String {
        switch type {
        case .group:           return isChinese ? "团体训练班" : "Group class"
        case .privateSessions: return isChinese ? "私教" : "Private lessons"
        case .school:          return isChinese ? "校园班" : "School class"
        case .clinic:          return isChinese ? "训练营" : "Camp or clinic"
        case .coachWorkshop:   return isChinese ? "教练研讨班" : "Coach workshop"
        default:               return type.displayName
        }
    }

    private func typeCard(_ type: ProgramType, title: String, detail: String) -> some View {
        choiceCard(icon: type.icon, title: title, detail: detail, selected: programType == type,
                   identifier: "newClass.type.\(type.rawValue)") {
            if programType != type {
                // Another kind of class is asked other questions.
                editingFromReview = false
                planTouched = false
            }
            programType = type
            if type == .clinic { hasEndDate = true }
        }
    }

    // MARK: - Age

    private var ageStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.age)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                    ForEach(AgeGroup.allCases, id: \.self) { group in
                        let on = ageGroup == group
                        Button {
                            ageGroup = group
                            trackTouched = false
                        } label: {
                            Text(group.rawValue)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2))
                                .foregroundStyle(on ? Color.accentColor : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("newClass.age.\(group.rawValue)")
                    }
                }
                .padding(.horizontal, 20)

                if !isPrivate, programType != .clinic {
                    Label(guideAge(for: ageGroup) != nil
                          ? (isChinese ? "训练指南有 \(ageGroup.rawValue) 的课程（C · B · A 三个级别）。" : "The HoopWise Guide has a programme for \(ageGroup.rawValue), at three levels (C · B · A).")
                          : (isChinese ? "训练指南还没有 \(ageGroup.rawValue) 的课程。" : "The HoopWise Guide has no programme for \(ageGroup.rawValue) yet."),
                          systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                }
            }
        }
    }

    // MARK: - Dates

    private var datesStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.dates)
                VStack(spacing: 16) {
                    DatePicker(isChinese ? "开始日期" : "Start date",
                               selection: $startDate, displayedComponents: .date)
                        .datePickerStyle(.compact)

                    if !isCamp {
                        Toggle(isChinese ? "设置结束日期" : "Set an end date", isOn: $hasEndDate.animation())
                            .tint(.accentColor)
                    }

                    if hasFixedEnd {
                        DatePicker(isChinese ? "结束日期" : "End date",
                                   selection: $endDate, in: startDate..., displayedComponents: .date)
                            .datePickerStyle(.compact)
                    } else {
                        Label(isChinese
                              ? "没有结束日期：先排接下来 \(Self.openEndedHorizonWeeks) 周的课，之后在训练班页面随时加几周。"
                              : "No end date: the next \(Self.openEndedHorizonWeeks) weeks go on the calendar now, and you add more weeks from the class page whenever you like.",
                              systemImage: "infinity")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Weekly schedule (days, time, length on one screen)

    private var scheduleStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.schedule)
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        fieldLabel(isChinese ? "上课的日子" : "Days")
                        HStack(spacing: 6) {
                            ForEach(Weekday.allCases, id: \.self) { day in
                                let on = recurringDays.contains(day)
                                Button {
                                    if on { recurringDays.remove(day) } else { recurringDays.insert(day) }
                                } label: {
                                    Text(day.shortName)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
                                        .foregroundStyle(on ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.displayName)
                                .accessibilityAddTraits(on ? .isSelected : [])
                                .accessibilityIdentifier("newClass.day.\(day.rawValue)")
                            }
                        }
                    }

                    if !(isPrivate && recurringDays.isEmpty) {
                        HStack {
                            fieldLabel(isChinese ? "开始时间" : "Starts at")
                            Spacer()
                            DatePicker("", selection: $sessionTime, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .accessibilityIdentifier("newClass.time")
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        fieldLabel(isChinese ? "每节课时长" : "A session lasts")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach([45, 60, 75, 90, 105, 120, 150, 180], id: \.self) { mins in
                                let on = sessionDurationMinutes == mins
                                Button { sessionDurationMinutes = mins } label: {
                                    Text(isChinese ? "\(mins) 分钟" : "\(mins) min")
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                        .background(on ? Color.accentColor.opacity(0.16) : Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
                                        .foregroundStyle(on ? Color.accentColor : Color.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("newClass.length.\(mins)")
                            }
                        }
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
                .padding(.horizontal, 20)

                // What this puts on the calendar, said before it is created.
                Label(sessionCountPreview, systemImage: plannedSessionCount == 0 ? "calendar" : "calendar.badge.checkmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .accessibilityIdentifier("newClass.count")
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
    }

    // MARK: - Location

    @ViewBuilder
    private var locationStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.location)
                if programType == .school {
                    schoolPickerSection.padding(.top, 4)
                } else {
                    VStack(spacing: 10) {
                        ForEach(organizationLocations) { loc in
                            let on = locationId == loc.id
                            Button { locationId = loc.id } label: {
                                HStack {
                                    Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                                    Text(loc.name).font(.body)
                                    Spacer()
                                    if on {
                                        Image(systemName: "checkmark")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .padding(.vertical, 14)
                                .padding(.horizontal, 16)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        // A venue that is not saved yet (it could only be added
                        // here while the list was empty).
                        HStack(spacing: 10) {
                            TextField(dataManager.locations.isEmpty
                                      ? (isChinese ? "场地名称" : "Venue name")
                                      : (isChinese ? "新场地名称" : "A new venue"), text: $newLocationName)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("newClass.newVenue")
                            Button(isChinese ? "添加" : "Add") {
                                let trimmed = newLocationName.trimmingCharacters(in: .whitespaces)
                                guard !trimmed.isEmpty else { return }
                                var loc = Location(name: trimmed)
                                loc.organizationId = SwiftDataManager.storedOrganization(chosenOrganization)
                                dataManager.addLocation(loc)
                                locationId = loc.id
                                newLocationName = ""
                            }
                            .buttonStyle(.bordered)
                            .disabled(newLocationName.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(.top, dataManager.locations.isEmpty ? 0 : 6)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    @ViewBuilder
    private var schoolPickerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "building.columns.fill")
                    .foregroundStyle(SessionFormat.school.tint)
                Text(isChinese ? "合作学校" : "Partner school")
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 20)

            let activeSchools = dataManager.schools.filter { $0.isActive }
            if activeSchools.isEmpty {
                Text(isChinese ? "请先在「机构 → 学校」中添加学校。" : "Add the school first, under Organization → Schools.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            } else {
                VStack(spacing: 10) {
                    ForEach(activeSchools) { school in
                        let on = schoolId == school.id
                        Button { schoolId = school.id } label: {
                            HStack {
                                Image(systemName: "building.columns.fill")
                                    .foregroundStyle(SessionFormat.school.tint)
                                Text(school.displayName).font(.body)
                                Spacer()
                                if on {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(SessionFormat.school.tint)
                                }
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? SessionFormat.school.tint : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Athletes

    private var selectedStudents: [Student] {
        dataManager.students.filter { selectedStudentIds.contains($0.id) }.sorted { $0.name < $1.name }
    }

    private var athletesStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.athletes)
                VStack(spacing: 16) {
                    Button { showingStudentPicker = true } label: {
                        HStack {
                            Image(systemName: "person.2.badge.plus")
                            Text(selectedStudentIds.isEmpty
                                 ? (isChinese ? "选择学员" : "Choose athletes")
                                 : (isChinese ? "已选 \(selectedStudentIds.count) 名 · 修改" : "\(selectedStudentIds.count) chosen · change"))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.subheadline)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("newClass.athletes.choose")

                    if !selectedStudents.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(selectedStudents) { s in
                                HStack(spacing: 8) {
                                    StudentAvatarView(student: s, size: 30)
                                    Text(s.primaryDisplayName).font(.subheadline).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - How the class is planned

    /// The Guide's age for this class's age group, when it has a programme.
    private func guideAge(for group: AgeGroup) -> String? {
        let id = group.rawValue.uppercased()
        return Guide.shared.pathways.contains { $0.age == id } ? id : nil
    }

    /// What the chosen athletes' evaluations point at (nil until at least half
    /// of them are rated).
    private var levelSuggestion: (level: Int, rated: Int, average: Double)? {
        DrillPlanGenerator.suggestedLevel(students: selectedStudents,
                                          players: selectedStudents.compactMap { dataManager.player(for: $0.id) })
    }

    /// The Guide level a training level (1…5) points at: 1–2 the beginners'
    /// programme, 3 the middle one, 4–5 the top one. A suggestion only.
    static func suggestedTrack(level: Int) -> String {
        level <= 2 ? "C" : (level == 3 ? "B" : "A")
    }

    /// On reaching the question: the Guide is preselected when the age has a
    /// programme, its level from the athletes' evaluations — until the coach
    /// chooses.
    private func preparePlanStep() {
        let age = guideAge(for: ageGroup)
        if !planTouched { plan = age != nil ? .guide : .none }
        if plan == .guide, age == nil { plan = .none }
        if !trackTouched, let s = levelSuggestion { track = Self.suggestedTrack(level: s.level) }
        if let age, Guide.shared.pathway(age: age, track: track) == nil {
            track = ["C", "B", "A"].first { Guide.shared.pathway(age: age, track: $0) != nil } ?? track
        }
        let input = cycleInput(for: draftProgram(id: UUID()))
        cyclePreview = CyclePlanner.plan(input).enumerated().map { i, p in
            CyclePhasePreview(title: p.template.instantiate(programId: input.program.id, phaseNumber: i + 1, startingOn: p.start).title,
                              weeks: p.weeks)
        }
        if plan == .cycle, cyclePreview.isEmpty { plan = age != nil ? .guide : .none }
    }

    private var planStep: some View {
        let age = guideAge(for: ageGroup)
        let perPhase = Guide.shared.ages.sessionsPerPhase
        return ScrollView {
            VStack(spacing: 0) {
                stepHeader(.plan)
                VStack(spacing: 12) {
                    if let age {
                        choiceCard(icon: "point.topleft.down.to.point.bottomright.curvepath",
                                   title: isChinese ? "按训练指南上课" : "Follow the HoopWise Guide",
                                   detail: isChinese
                                    ? "\(age) 的成文课程：四个阶段，每阶段 \(perPhase) 节课。每节课的热身、技能和比赛都已排好，全组做到了再往下走。"
                                    : "A written programme for \(age): four phases of \(perPhase) sessions. Every session comes planned — warm-up, skills, game — and moves on when the group is ready.",
                                   selected: plan == .guide,
                                   badge: isChinese ? "推荐" : "Recommended",
                                   identifier: "newClass.plan.guide") {
                            plan = .guide; planTouched = true
                        } extra: {
                            guideLevels(age: age)
                        }
                    }

                    if !cyclePreview.isEmpty {
                        choiceCard(icon: "square.stack.3d.up",
                                   title: isChinese ? "自己的阶段" : "Your own phases",
                                   detail: isChinese
                                    ? "按 \(ageGroup.rawValue) 的模板把阶段排进你的日期，并给每节课先写一份计划。之后都可以改。"
                                    : "Phases for \(ageGroup.rawValue) laid over your dates from the templates, with a first plan written for every session. All of it is yours to change.",
                                   selected: plan == .cycle,
                                   identifier: "newClass.plan.cycle") {
                            plan = .cycle; planTouched = true
                        } extra: {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(cyclePreview.enumerated()), id: \.element.id) { i, phase in
                                    HStack(spacing: 8) {
                                        Text("\(i + 1)")
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .frame(width: 22, height: 22)
                                            .background(Color.accentColor.opacity(0.14), in: Circle())
                                            .foregroundStyle(Color.accentColor)
                                        Text(phase.title).font(.subheadline).lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text(isChinese ? "\(phase.weeks) 周" : "\(phase.weeks) wk")
                                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.leading, 50)
                        }
                    }

                    choiceCard(icon: "calendar",
                               title: isChinese ? "一节一节来" : "Session by session",
                               detail: isChinese
                                ? "只把课排上日历。每节课自己安排，或在课上用「生成计划」。"
                                : "Only the calendar. Plan each session yourself, or with Generate Plan on the session.",
                               selected: plan == .none,
                               identifier: "newClass.plan.none") {
                        plan = .none; planTouched = true
                    }

                    if age == nil {
                        Text(isChinese ? "训练指南还没有 \(ageGroup.rawValue) 的课程，所以这里没有这个选项。"
                                       : "The Guide has no programme for \(ageGroup.rawValue) yet, so it is not offered here.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    /// The Guide's three levels for the age: which one fits the group.
    private func guideLevels(age: String) -> some View {
        let perPhase = Guide.shared.ages.sessionsPerPhase
        let count = plannedSessionCount
        return VStack(alignment: .leading, spacing: 8) {
            Text(isChinese ? "这组孩子在哪个级别？" : "Which level fits the group?")
                .font(.subheadline.weight(.semibold))
            ForEach(["C", "B", "A"], id: \.self) { t in
                if let pathway = Guide.shared.pathway(age: age, track: t) {
                    let on = track == t
                    Button { track = t; trackTouched = true } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: on ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(on ? Color.accentColor : Color(.tertiaryLabel))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(Guide.shared.trackTitle(t, chinese: isChinese)).font(.subheadline.weight(.semibold))
                                    Text(isChinese ? "第 \(pathway.entry)–\(pathway.target) 级" : "stages \(pathway.entry)–\(pathway.target)")
                                        .font(.caption).foregroundStyle(.secondary)
                                    if pathway.isDraft { GuideDraftBadge() }
                                }
                                Text(isChinese ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                                    .font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(on ? Color.accentColor.opacity(0.08) : Color.clear, in: .rect(cornerRadius: 10))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("newClass.track.\(t)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if let s = levelSuggestion {
                let t = Self.suggestedTrack(level: s.level)
                Label(isChinese
                      ? "所选学员的评估指向 \(t) 级（\(s.rated)/\(selectedStudents.count) 人已评，均分 \(String(format: "%.1f", s.average))）。"
                      : "The chosen athletes' evaluations point at \(t) (\(s.rated) of \(selectedStudents.count) rated, average \(String(format: "%.1f", s.average))).",
                      systemImage: "chart.bar")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("newClass.track.suggestion")
            }
            Text(isChinese
                 ? "日历上先有 \(count) 节课；一个阶段是 \(perPhase) 节实际上的课。课不够时，在训练班页面加几周。"
                 : "\(count) sessions go on the calendar now; a phase is \(perPhase) sessions held. When they run short, add weeks from the class page.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 50)
    }

    // MARK: - Review

    private var reviewStep: some View {
        ScrollView {
            VStack(spacing: 16) {
                stepHeader(.review)

                VStack(alignment: .leading, spacing: 6) {
                    Text(isChinese ? "名称（可选）" : "Name (optional)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    TextField(autoNamePreview, text: $customName)
                        .textFieldStyle(.plain)
                        .font(.body)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                        .accessibilityIdentifier("newClass.name")
                    Text(isChinese ? "留空则使用「\(autoNamePreview)」。" : "Leave blank to use “\(autoNamePreview)”.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)

                VStack(spacing: 0) {
                    let rows = steps.filter { $0 != .review }
                    ForEach(Array(rows.enumerated()), id: \.element) { i, s in
                        summaryRow(for: s, isLast: i == rows.count - 1)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.filmCard))
                .padding(.horizontal, 20)

                Label(sessionCountPreview, systemImage: plannedSessionCount == 0 ? "calendar" : "calendar.badge.checkmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }
        }
    }

    @ViewBuilder
    private func summaryRow(for s: Step, isLast: Bool) -> some View {
        switch s {
        case .type:
            summaryRow(label: isChinese ? "类型" : "Kind", value: programType.map(kindTitle) ?? "—",
                       icon: programType?.icon ?? "questionmark", isLast: isLast, step: s)
        case .age:
            summaryRow(label: isChinese ? "年龄组" : "Age", value: ageGroup.rawValue, icon: "person.3", isLast: isLast, step: s)
        case .dates:
            summaryRow(label: isChinese ? "日期" : "Dates",
                       value: Self.dayFormatter.string(from: startDate)
                        + (hasFixedEnd ? " → \(Self.dayFormatter.string(from: endDate))" : (isChinese ? " 起" : " on")),
                       icon: "calendar.badge.clock", isLast: isLast, step: s)
        case .schedule:
            summaryRow(label: isChinese ? "每周" : "Schedule", value: scheduleSummary, icon: "calendar", isLast: isLast, step: s)
        case .location:
            summaryRow(label: isChinese ? "场地" : "Venue", value: placeName ?? "—", icon: "mappin.and.ellipse", isLast: isLast, step: s)
        case .athletes:
            summaryRow(label: isChinese ? "学员" : "Athletes",
                       value: selectedStudentIds.isEmpty ? (isChinese ? "稍后再加" : "Add later") : "\(selectedStudentIds.count)",
                       icon: "person.2", isLast: isLast, step: s)
        case .plan:
            summaryRow(label: isChinese ? "安排" : "Planning", value: planSummary, icon: "rectangle.stack", isLast: isLast, step: s)
        case .review:
            EmptyView()
        }
    }

    private func summaryRow(label: String, value: String, icon: String, isLast: Bool, step target: Step) -> some View {
        VStack(spacing: 0) {
            Button {
                editingFromReview = true
                go(to: target)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .frame(width: 24)
                        .foregroundStyle(.secondary)
                    Text(label)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(value)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !isLast {
                Divider().padding(.leading, 52)
            }
        }
    }

    // MARK: - Derived

    /// The class has two dates (a camp always; others when the coach set one).
    private var hasFixedEnd: Bool { isCamp || (hasEndDate && !isPrivate) }

    /// Without an end date, this many weeks go on the calendar now; more are
    /// added from the class page (ClassScheduleCard).
    static let openEndedHorizonWeeks = 12

    private var effectiveEndDate: Date {
        if hasFixedEnd { return endDate }
        return Calendar.current.date(byAdding: .weekOfYear, value: Self.openEndedHorizonWeeks, to: startDate) ?? startDate
    }

    /// No weekday picked means every day ONLY for a camp. For a private client
    /// it means lessons are booked one by one; every other kind must pick days
    /// (it used to mean a session every day for twelve weeks).
    private var runsEveryDay: Bool { recurringDays.isEmpty && isCamp }
    private var createsNoSessions: Bool { recurringDays.isEmpty && !isCamp }

    private var sessionDates: [Date] {
        guard !createsNoSessions else { return [] }
        let cal = Calendar.current
        let first = cal.startOfDay(for: isPrivate ? Date() : startDate)
        let last = cal.startOfDay(for: isPrivate
            ? (cal.date(byAdding: .weekOfYear, value: Self.openEndedHorizonWeeks, to: first) ?? first)
            : effectiveEndDate)
        guard last >= first else { return [] }
        let wanted = Set(recurringDays.map(\.rawValue))
        var out: [Date] = []
        var d = first
        while d <= last {
            if runsEveryDay || wanted.contains(cal.component(.weekday, from: d)) { out.append(d) }
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    private var plannedSessionCount: Int { sessionDates.count }

    private var sessionCountPreview: String {
        let n = plannedSessionCount
        if createsNoSessions {
            return isPrivate
                ? (isChinese ? "不会排课：每节课在日历里或从学员的合同里单独约。" : "No sessions are created: book each lesson from the calendar or the client's contract.")
                : (isChinese ? "还没选上课的日子。" : "No days picked yet.")
        }
        if n == 0 {
            return isChinese ? "所选的日子不在日期范围内。" : "The picked days do not fall between the two dates."
        }
        let through = sessionDates.last.map { Self.dayFormatter.string(from: $0) } ?? ""
        if runsEveryDay {
            return isChinese ? "每天一节，共 \(n) 节，到 \(through)。" : "\(n) session\(n == 1 ? "" : "s"), one a day, through \(through)."
        }
        return isChinese ? "日历上会有 \(n) 节课，到 \(through)。" : "\(n) session\(n == 1 ? "" : "s") go on the calendar, through \(through)."
    }

    private var scheduleSummary: String {
        let length = isChinese ? "\(sessionDurationMinutes) 分钟" : "\(sessionDurationMinutes) min"
        if createsNoSessions { return (isChinese ? "单独约 · " : "Booked one by one · ") + length }
        let days = runsEveryDay
            ? (isChinese ? "每天" : "Every day")
            : recurringDays.sorted { $0.rawValue < $1.rawValue }.map(\.shortName).joined(separator: ", ")
        return "\(days) · \(sessionTime.formatted(date: .omitted, time: .shortened)) · \(length)"
    }

    private var planSummary: String {
        switch plan {
        case .guide:
            guard let age = guideAge(for: ageGroup) else { return isChinese ? "一节一节来" : "Session by session" }
            return (isChinese ? "训练指南 · " : "Guide · ") + "\(age) · \(Guide.shared.trackTitle(track, chinese: isChinese))"
        case .cycle:
            return isChinese ? "\(cyclePreview.count) 个阶段" : "\(cyclePreview.count) phases"
        case .none:
            return isChinese ? "一节一节来" : "Session by session"
        }
    }

    private var locationName: String? {
        guard let id = locationId else { return nil }
        return dataManager.locations.first(where: { $0.id == id })?.name
    }

    /// Where it happens, in words: the school for a school class.
    private var placeName: String? {
        programType == .school ? dataManager.school(for: schoolId)?.displayName : locationName
    }

    private var autoNamePreview: String {
        let parts = [placeName, programType == .coachWorkshop ? nil : ageGroup.rawValue]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? (programType?.displayName ?? ageGroup.rawValue) : parts.joined(separator: " · ")
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        return f
    }()

    // MARK: - Create

    /// The class as it will be saved.
    private func draftProgram(id: UUID) -> Program {
        let type = programType ?? .group
        let location = locationId.flatMap { id in dataManager.locations.first(where: { $0.id == id }) }
        let school = type == .school ? dataManager.school(for: schoolId) : nil
        let cal = Calendar.current
        let weeks = max(1, cal.dateComponents([.weekOfYear], from: startDate, to: effectiveEndDate).weekOfYear ?? 1)
        // A camp with no days picked meets on every weekday its dates hold.
        let days: [Weekday] = runsEveryDay
            ? Array(Set(sessionDates.compactMap { Weekday(rawValue: cal.component(.weekday, from: $0)) })).sorted { $0.rawValue < $1.rawValue }
            : recurringDays.sorted { $0.rawValue < $1.rawValue }
        let trimmed = customName.trimmingCharacters(in: .whitespaces)
        let age: AgeGroup = type == .coachWorkshop ? .adult : ageGroup
        return Program(
            id: id,
            name: trimmed.isEmpty ? autoNamePreview : trimmed,
            programType: type,
            ageGroup: age,
            durationWeeks: weeks,
            enrolledStudentIds: Array(selectedStudentIds),
            coachId: dataManager.loggedInCoachId,
            createdByCoachId: dataManager.loggedInCoachId,
            status: .active,
            mascot: .eagle,
            startDate: isPrivate ? cal.startOfDay(for: Date()) : startDate,
            endDate: hasFixedEnd ? endDate : nil,
            recurringDays: days,
            // A private class with no regular slot has no time of day either
            // (so nothing takes it for a weekly group class).
            defaultSessionTime: createsNoSessions ? nil : sessionTime,
            defaultSessionDurationMinutes: sessionDurationMinutes,
            locationId: type == .school ? nil : locationId,
            locationName: type == .school ? nil : location?.name,
            schoolId: type == .school ? school?.id : nil,
            usesPhases: steps.contains(.plan) && plan != .none
        )
    }

    /// The organization the class goes in.
    private var chosenOrganization: UUID? { organization ?? dataManager.organizationForNewRecords }

    /// Athletes and venues of that organization only.
    private var organizationStudents: [Student] {
        guard OrganizationStore.hasSeveral, let org = chosenOrganization else { return dataManager.students }
        let scope = dataManager.organizationScope  // built once
        return dataManager.students.filter { scope.of($0) == org }
    }

    private var organizationLocations: [Location] {
        guard OrganizationStore.hasSeveral, let org = chosenOrganization else { return dataManager.locations }
        let scope = dataManager.organizationScope
        return dataManager.locations.filter { scope.of($0) == org }
    }

    private func cycleInput(for program: Program) -> CyclePlanner.Input {
        CyclePlanner.Input(program: program, start: startDate, target: effectiveEndDate,
                           level: levelSuggestion?.level ?? 3, emphasis: [])
    }

    private func createProgram() {
        guard let type = programType else { return }
        if type != .school, locationId == nil { return }

        var program = draftProgram(id: UUID())
        program.organizationId = SwiftDataManager.storedOrganization(chosenOrganization)
        dataManager.addProgram(program)

        let chosen: PlanChoice = steps.contains(.plan) ? plan : .none
        switch chosen {
        case .cycle:
            // Phases over the dates, their sessions, and a first plan for each.
            let input = cycleInput(for: program)
            let planned = CyclePlanner.plan(input)
            if planned.isEmpty {
                createRecurringSessions(for: program)
            } else {
                CyclePlanner.apply(planned, input: input, dataManager: dataManager, includePast: true)
            }
        case .guide:
            createRecurringSessions(for: program)
            if let age = guideAge(for: ageGroup) {
                // The class's phases become the Guide's and its sessions fill.
                dataManager.followGuide(programId: program.id, age: age, track: track, phase: 1, replacePlanned: false)
            }
        case .none:
            createRecurringSessions(for: program)
        }

        onCreated?(dataManager.programs.first { $0.id == program.id } ?? program)
        dismiss()
    }

    /// One session per date, through the one creation service: one series, the
    /// class's venue and roster, the phase from the date.
    private func createRecurringSessions(for program: Program) {
        let cal = Calendar.current
        let time = cal.dateComponents([.hour, .minute], from: sessionTime)
        let seriesId = UUID()
        for date in sessionDates {
            let start = cal.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: date) ?? date
            dataManager.createSession(SessionCreation.Intent(
                group: .program(program.id),
                start: start,
                durationMinutes: sessionDurationMinutes,
                title: program.name,
                seriesId: seriesId,
                createdByCoachId: dataManager.loggedInCoachId))
        }
    }
}

#Preview {
    AddProgramOnboardingView()
        .environmentObject(DataManager.shared)
}
