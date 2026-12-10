import SwiftUI

// MARK: - Add Session Onboarding
/// Splash-screen step flow for creating a session, matching the
/// `AddProgramOnboardingView` aesthetic. One question per screen.
struct AddSessionOnboardingView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    /// Optional initial date (used when launched from a calendar day).
    let initialDate: Date

    @State private var step: Step = .type

    // Step 1
    @State private var sessionType: SessionType?
    // Step 2
    @State private var sessionDate: Date
    @State private var sessionStartTime: Date
    // Step 3
    @State private var sessionDurationMinutes: Int = 90
    // Step 4
    @State private var locationId: UUID?
    @State private var newLocationName: String = ""
    // Step 5
    @State private var isRecurring: Bool = false
    @State private var recurringDays: Set<Weekday> = []
    @State private var recurringWeeks: Int = 12
    // Step 6
    @State private var programId: UUID?
    /// A ONE-OFF's organization (ORGANIZATIONS.md): the one shown, else
    /// asked on the class step when Both are shown. A class's session
    /// follows its class.
    @State private var organization: UUID?
    /// A team practice's team (Hub → Teams).
    @State private var teamId: UUID?

    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese

    init(initialDate: Date = Date()) {
        self.initialDate = initialDate
        let cal = Calendar.current
        let day = cal.startOfDay(for: initialDate)
        let defaultStart = cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
        _sessionDate = State(initialValue: day)
        _sessionStartTime = State(initialValue: defaultStart)
        // Pre-select the start date's weekday in case the coach toggles
        // recurring — saves a tap and matches user expectation.
        if let wd = Weekday(rawValue: cal.component(.weekday, from: day)) {
            _recurringDays = State(initialValue: [wd])
        }
    }

    enum Step: Int, CaseIterable {
        case type, program, when, length, location, recurring, review

        var title: String {
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            switch self {
            case .type:      return zh ? "什么样的课？" : "What kind of session?"
            case .when:      return zh ? "什么时候？" : "When?"
            case .length:    return zh ? "多长时间？" : "How long?"
            case .location:  return zh ? "在哪里？" : "Where?"
            case .recurring: return zh ? "每周重复吗？" : "Repeat weekly?"
            case .program:   return zh ? "哪个训练班？" : "Which class?"
            case .review:    return zh ? "可以创建了" : "Ready to create"
            }
        }

        var subtitle: String {
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            switch self {
            case .type:      return zh ? "选最接近的一种。" : "Pick the format that best fits."
            case .when:      return zh ? "日期和开始时间。" : "Date and start time."
            case .length:    return zh ? "多数教练选 60–90 分钟。" : "Most coaches choose 60–90 minutes."
            case .location:  return zh ? "选上课的地方。" : "Choose where it'll be held."
            case .recurring: return zh ? "每周同一时间排一节。" : "Generate the same session every week."
            case .program:   return zh ? "选了训练班，时间、时长和场地会按它填好，名单和计费也跟着它。" : "A class fills in its time, length and venue, and its roster and billing follow."
            case .review:    return zh ? "创建前再看一眼。" : "Quick check before creating."
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progressBar

                Group {
                    switch step {
                    case .type:      typeStep
                    case .program:   if sessionType == .teamPractice { teamStep } else { programStep }
                    case .when:      whenStep
                    case .length:    lengthStep
                    case .location:  locationStep
                    case .recurring: recurringStep
                    case .review:    reviewStep
                    }
                }
                .id(step)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
                // The list scrolled up under the progress bar (4 Dec 2026).
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                bottomBar
            }
            .filmRoomPage()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text("\(step.rawValue + 1) / \(Step.allCases.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Progress + Bottom Bar

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * progress)
                    .animation(.easeInOut(duration: 0.25), value: step)
            }
        }
        .frame(height: 4)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var progress: CGFloat {
        CGFloat(step.rawValue + 1) / CGFloat(Step.allCases.count)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if step != .type {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        if let prev = Step(rawValue: step.rawValue - 1) { step = prev }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 50, height: 50)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Button(action: advance) {
                Text(continueLabel)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canAdvance)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .padding(.top, 8)
        .background(.filmBar)
    }

    private var continueLabel: String {
        if step == .review {
            let n = plannedSessionCount
            if isRecurring && n > 1 {
                return isChinese ? "创建 \(n) 个课程" : "Create \(n) Sessions"
            }
            return isChinese ? "创建" : "Create"
        }
        return isChinese ? "继续" : "Continue"
    }

    private var canAdvance: Bool {
        switch step {
        case .type:      return sessionType != nil
        case .location:  return locationId != nil || inheritedVenue != nil
        case .recurring: return !isRecurring || !recurringDays.isEmpty
        case .program:   return (sessionType != .teamPractice || teamId != nil)
                                && (programId != nil || sessionType == .teamPractice || OrganizationPickerRow.isChosen(organization))
        default:         return true
        }
    }

    private func advance() {
        if step == .review {
            createSessions()
            return
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            if let next = Step(rawValue: step.rawValue + 1) { step = next }
        }
    }

    private func stepHeader(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(step.title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.primary)
            Text(step.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    // MARK: - Step 1: Type

    private var typeStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.type)
                VStack(spacing: 12) {
                    // A game is scheduled from its team's page (Game Day), not here.
                    ForEach(SessionType.allCases.filter { $0 != .game }, id: \.self) { type in
                        typeCard(type)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func typeCard(_ type: SessionType) -> some View {
        let selected = sessionType == type
        let detail = type.purpose
        return Button {
            sessionType = type
            // A recovery session is short; the others keep what was set.
            if type == .recovery, sessionDurationMinutes == 90 { sessionDurationMinutes = 45 }
            if type != .recovery, sessionDurationMinutes == 45, programId == nil { sessionDurationMinutes = 90 }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: type.icon)
                    .font(.title2)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.filmCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 2: When

    private var whenStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.when)
                VStack(spacing: 16) {
                    DatePicker(isChinese ? "日期" : "Date",
                               selection: $sessionDate, displayedComponents: .date)
                    DatePicker(isChinese ? "时间" : "Time",
                               selection: $sessionStartTime, displayedComponents: .hourAndMinute)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.filmCard)
                )
                .padding(.horizontal, 20)
                if isInPast { pastNote.padding(.horizontal, 24).padding(.top, 12) }
            }
        }
    }

    /// The first session starts before now: it is recorded as one that
    /// already took place (it starts and closes by itself; take attendance on
    /// it). Said, not refused — back-dating a session is legitimate.
    private var isInPast: Bool { firstStart < Date() }

    private var firstStart: Date {
        let cal = Calendar.current
        let t = cal.dateComponents([.hour, .minute], from: sessionStartTime)
        return cal.date(bySettingHour: t.hour ?? 18, minute: t.minute ?? 0, second: 0, of: sessionDate) ?? sessionDate
    }

    private var pastNote: some View {
        Label(isChinese ? "这个时间已经过去了：这节课会记作已经上过的课，可以补记考勤。"
                        : "This is in the past: the session is recorded as one that already took place — take attendance on it afterwards.",
              systemImage: "clock.arrow.circlepath")
            .font(.footnote)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("addSession.pastNote")
    }

    // MARK: - Step 3: Length

    private var lengthStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.length)
                let options = Array(Set([30, 45, 60, 75, 90, 105, 120, sessionDurationMinutes])).sorted()
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(options, id: \.self) { mins in
                        let on = sessionDurationMinutes == mins
                        Button {
                            sessionDurationMinutes = mins
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(mins)")
                                    .font(.title2.weight(.semibold))
                                    .monospacedDigit()
                                Text(isChinese ? "分钟" : "min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.filmCard)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2)
                            )
                            .foregroundStyle(on ? Color.accentColor : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Step 4: Location

    private var locationStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.location)
                if let venue = inheritedVenue {
                    Button { locationId = nil } label: {
                        HStack {
                            Image(systemName: "building.2").foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(venue).font(.body)
                                Text(sessionType == .teamPractice ? (isChinese ? "球队的主场" : "The team's home venue")
                                                                  : (isChinese ? "训练班的场地" : "The class's venue"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if locationId == nil {
                                Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.vertical, 12).padding(.horizontal, 16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(locationId == nil ? Color.accentColor : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                    .accessibilityIdentifier("addSession.classVenue")
                }
                if dataManager.locations.isEmpty && inheritedVenue == nil {
                    VStack(spacing: 12) {
                        Text(isChinese ? "还没有保存的场地。添加一个继续。" : "No saved locations yet. Add one to continue.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        TextField(isChinese ? "场地名称" : "Location name", text: $newLocationName)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            let trimmed = newLocationName.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            var loc = Location(name: trimmed)
                            // The class's organization, else the one chosen for this one-off.
                            let venueOrg = programId.map { dataManager.organizationScope.of(program: $0) }
                                ?? organization ?? dataManager.organizationForNewRecords
                            loc.organizationId = SwiftDataManager.storedOrganization(venueOrg)
                            dataManager.addLocation(loc)
                            locationId = loc.id
                            newLocationName = ""
                        } label: {
                            Label(isChinese ? "添加场地" : "Add Location", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(newLocationName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(20)
                } else {
                    VStack(spacing: 10) {
                        ForEach(dataManager.scoped.locations.filter { $0.name != inheritedVenue }) { loc in
                            let on = locationId == loc.id
                            Button {
                                locationId = loc.id
                            } label: {
                                HStack {
                                    Image(systemName: "mappin.and.ellipse")
                                        .foregroundStyle(.secondary)
                                    Text(loc.name)
                                        .font(.body)
                                    Spacer()
                                    if on {
                                        Image(systemName: "checkmark")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .padding(.vertical, 14)
                                .padding(.horizontal, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.filmCard)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    // MARK: - Step 5: Recurring

    private var recurringStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.recurring)
                VStack(spacing: 16) {
                    Toggle(isChinese ? "每周重复" : "Repeat every week", isOn: $isRecurring.animation())
                        .tint(.accentColor)

                    if isRecurring {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(isChinese ? "重复的星期" : "Days of the week")
                                .font(.subheadline.weight(.medium))

                            FlowLayout(spacing: 8) {
                                ForEach(Weekday.allCases, id: \.self) { day in
                                    let on = recurringDays.contains(day)
                                    Button {
                                        if on { recurringDays.remove(day) }
                                        else  { recurringDays.insert(day) }
                                    } label: {
                                        Text(day.shortName)
                                            .font(.subheadline.weight(.medium))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(
                                                Capsule().fill(on ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
                                            )
                                            .overlay(
                                                Capsule().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1)
                                            )
                                            .foregroundStyle(on ? Color.accentColor : Color.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Stepper(value: $recurringWeeks, in: 1...52) {
                                HStack {
                                    Text(isChinese ? "持续" : "For")
                                    Spacer()
                                    Text("^[\(recurringWeeks) week](inflect: true)")
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.filmCard)
                )
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Step 6: Program

    private var programStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.program)
                VStack(spacing: 10) {
                    programOptionRow(programId: nil, title: isChinese ? "不属于训练班（单独一节）" : "No class — a one-off session")
                    if programId == nil && OrganizationStore.hasSeveral {
                        HStack {
                            Label(isChinese ? "机构" : "Organization", systemImage: "building.2")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer()
                            OrganizationPickerRow(organization: $organization).labelsHidden()
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                        .accessibilityIdentifier("addSession.organization")
                        .onAppear { if organization == nil { organization = dataManager.organizationForNewRecords } }
                    }
                    ForEach(activePrograms) { program in
                        programOptionRow(programId: program.id, title: program.displayName)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var activePrograms: [Program] {
        dataManager.scoped.programs.filter { $0.status != .archived }  // the organization shown
            .sorted { $0.displayName < $1.displayName }
    }

    private func programOptionRow(programId: UUID?, title: String) -> some View {
        let on = self.programId == programId
        return Button {
            self.programId = programId
            if let programId, let program = dataManager.programs.first(where: { $0.id == programId }) {
                applyClassDefaults(program)
            }
        } label: {
            HStack {
                if let programId,
                   let program = dataManager.programs.first(where: { $0.id == programId }) {
                    AgeBadge(shortName: program.ageGroup.rawValue, tint: .accentColor, size: .xsmall)
                } else {
                    Image(systemName: "circle.dashed")
                        .foregroundStyle(.tertiary)
                }
                Text(title).font(.body)
                Spacer()
                if on {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.filmCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    /// A chosen class fills in what it already knows: its time, length,
    /// venue and weekdays, and the date moves to its next class day on or
    /// after the day the flow opened on. Everything stays changeable.
    private func applyClassDefaults(_ program: Program) {
        let cal = Calendar.current
        if program.defaultSessionDurationMinutes > 0 { sessionDurationMinutes = program.defaultSessionDurationMinutes }
        if let time = program.defaultSessionTime {
            let t = cal.dateComponents([.hour, .minute], from: time)
            sessionStartTime = cal.date(bySettingHour: t.hour ?? 18, minute: t.minute ?? 0, second: 0, of: sessionDate) ?? sessionStartTime
        }
        locationId = program.locationId.flatMap { id in dataManager.locations.contains { $0.id == id } ? id : nil }
        if !program.recurringDays.isEmpty {
            recurringDays = Set(program.recurringDays)
            let start = cal.startOfDay(for: initialDate)
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: start) else { continue }
                if program.recurringDays.contains(where: { $0.rawValue == cal.component(.weekday, from: day) }) {
                    sessionDate = day
                    break
                }
            }
        }
    }

    /// The venue a session takes from its class or team when none is picked.
    private var inheritedVenue: String? {
        if sessionType == .teamPractice { return team?.homeVenue.flatMap { $0.isEmpty ? nil : $0 } }
        guard let program = programId.flatMap({ id in dataManager.programs.first { $0.id == id } }) else { return nil }
        let name = program.locationName ?? program.locationId.flatMap { id in dataManager.locations.first { $0.id == id }?.name }
        return name?.isEmpty == false ? name : nil
    }

    // MARK: - Step 6 for a team practice: the team

    private var team: Team? { teamId.flatMap { id in dataManager.teams.first { $0.id == id } } }

    private var teamStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(isChinese ? "哪支球队？" : "Which team?")
                        .font(.largeTitle.weight(.bold))
                    Text(isChinese ? "队员会成为这节训练的名单，球队的重点会显示在计划里。不计费。"
                                   : "Its players become the roster and its focus shows in the plan. Never billed.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
                VStack(spacing: 10) {
                    if dataManager.teams.isEmpty {
                        Text(isChinese ? "还没有球队。先在 Hub → 球队 中新建一支。" : "No teams yet. Create one in Hub → Teams first.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(dataManager.scoped.teams.sorted { $0.name < $1.name }) { team in
                        let on = teamId == team.id
                        Button { teamId = team.id } label: {
                            HStack(spacing: 12) {
                                TeamBadge(team: team, size: 36)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(team.name).font(.body.weight(.medium))
                                    Text(isChinese ? "\(team.playerIds.count) 名队员" : "\(team.playerIds.count) players")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor) }
                            }
                            .padding(.vertical, 12).padding(.horizontal, 16)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.filmCard))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("addSession.team")
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Step 7: Review

    private var reviewStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                stepHeader(.review)
                VStack(spacing: 0) {
                    summaryRow(label: isChinese ? "类型" : "Type",
                               value: sessionType?.title ?? "—",
                               icon: sessionType?.icon ?? "questionmark") { step = .type }
                    summaryRow(label: isChinese ? "日期" : "Date",
                               value: dateFormatter.string(from: sessionDate),
                               icon: "calendar") { step = .when }
                    summaryRow(label: isChinese ? "时间" : "Time",
                               value: timeFormatter.string(from: sessionStartTime),
                               icon: "clock") { step = .when }
                    summaryRow(label: isChinese ? "时长" : "Length",
                               value: "\(sessionDurationMinutes) \(isChinese ? "分钟" : "min")",
                               icon: "timer") { step = .length }
                    summaryRow(label: isChinese ? "场地" : "Location",
                               value: locationName ?? inheritedVenue ?? "—",
                               icon: "mappin.and.ellipse") { step = .location }
                    summaryRow(label: isChinese ? "重复" : "Recurring",
                               value: recurringSummary,
                               icon: "arrow.triangle.2.circlepath") { step = .recurring }
                    summaryRow(label: sessionType == .teamPractice ? (isChinese ? "球队" : "Team") : (isChinese ? "训练班" : "Class"),
                               value: sessionType == .teamPractice ? (team?.name ?? "—") : (programName ?? (isChinese ? "无" : "None")),
                               icon: "rectangle.stack",
                               isLast: true) { step = .program }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.filmCard)
                )
                .padding(.horizontal, 20)

                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.checkmark")
                        .foregroundStyle(.secondary)
                    Text(isChinese
                         ? "将创建 \(plannedSessionCount) 个课程"
                         : "^[\(plannedSessionCount) session](inflect: true) will be created")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                if isInPast { pastNote.padding(.horizontal, 24).padding(.top, 8) }
            }
        }
    }

    private func summaryRow(label: String, value: String, icon: String, isLast: Bool = false, edit: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation { edit() }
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

    private var locationName: String? {
        locationId.flatMap { id in dataManager.locations.first(where: { $0.id == id })?.name }
    }

    private var programName: String? {
        programId.flatMap { id in dataManager.programs.first(where: { $0.id == id })?.displayName }
    }

    private var recurringSummary: String {
        guard isRecurring else { return isChinese ? "否" : "Off" }
        let days = recurringDays.sorted(by: { $0.rawValue < $1.rawValue }).map { $0.shortName }.joined(separator: ", ")
        return isChinese ? "\(days) · \(recurringWeeks) 周" : "\(days) · \(recurringWeeks) wks"
    }

    /// Number of session events that will be created.
    private var plannedSessionCount: Int {
        guard isRecurring, !recurringDays.isEmpty else { return 1 }
        return generatedDates().count
    }

    private func generatedDates() -> [Date] {
        let cal = Calendar.current
        let startDay = cal.startOfDay(for: sessionDate)
        guard let endDay = cal.date(byAdding: .weekOfYear, value: recurringWeeks, to: startDay) else {
            return [startDay]
        }
        var result: [Date] = []
        var d = startDay
        while d < endDay {
            let weekday = cal.component(.weekday, from: d)
            if recurringDays.contains(where: { $0.rawValue == weekday }) {
                result.append(d)
            }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400)
        }
        // Always include the explicit start date even if it doesn't match a
        // selected weekday (the coach picked it).
        if !result.contains(where: { cal.isDate($0, inSameDayAs: startDay) }) {
            result.insert(startDay, at: 0)
        }
        return result
    }

    private var timeFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }

    private var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateStyle = .full
        return f
    }

    // MARK: - Create

    private func createSessions() {
        guard let type = sessionType else { return }
        if type == .teamPractice {
            createTeamPractices()
            return
        }
        let cal = Calendar.current
        let timeComps = cal.dateComponents([.hour, .minute], from: sessionStartTime)
        let dates = isRecurring ? generatedDates() : [cal.startOfDay(for: sessionDate)]
        let location = dataManager.locations.first(where: { $0.id == locationId })

        // A repeating run with no class stays without one: one series (it
        // can be deleted together), no class made behind the coach's back —
        // a silently created group class put strangers' sessions in billing.
        let effectiveProgramId: UUID? = programId

        // Title: prefer the linked program's display name, else the session type.
        let title = (effectiveProgramId.flatMap { id in dataManager.programs.first(where: { $0.id == id })?.displayName })
            ?? type.title

        // A batch is one series (Phase 2.2), so siblings resolve by identity
        // rather than by the structural fingerprint a rename would break.
        let group: SessionCreation.Group = effectiveProgramId.map { .program($0) } ?? .unassigned
        let seriesId: UUID? = dates.count > 1 ? UUID() : nil

        // A repeating run never doubles a session the class already has at
        // that day and time (it made same-day same-time pairs).
        let taken: Set<Date> = Set(effectiveProgramId.map { id in
            dataManager.sessionEvents.filter { $0.programId == id && !SessionLifecycle.didNotHappen($0) }.map(\.startTime)
        } ?? [])
        for day in dates {
            let start = cal.date(bySettingHour: timeComps.hour ?? 18,
                                 minute: timeComps.minute ?? 0,
                                 second: 0, of: day) ?? day
            if dates.count > 1, taken.contains(start) { continue }
            dataManager.createSession(SessionCreation.Intent(
                group: group,
                sessionType: type,
                start: start,
                durationMinutes: sessionDurationMinutes,
                title: title,
                location: location?.name ?? inheritedVenue,
                seriesId: seriesId,
                createdByCoachId: dataManager.loggedInCoachId,
                organization: organization ?? dataManager.organizationForNewRecords))
        }
        // A class on the Guide: the new sessions are matched to its phases
        // and filled (they sat empty with a Generate Plan button).
        if let id = effectiveProgramId { dataManager.guideFollowsScheduleChange(programId: id) }
        dismiss()
    }

    /// A team practice belongs to no program (never billed, no enrolment):
    /// its roster is the team's athletes, its coaches the team's coaches, and
    /// the curriculum names the team so the plan shows the team's focus.
    private func createTeamPractices() {
        guard let team else { return }
        let cal = Calendar.current
        let timeComps = cal.dateComponents([.hour, .minute], from: sessionStartTime)
        let dates = isRecurring ? generatedDates() : [cal.startOfDay(for: sessionDate)]
        let location = dataManager.locations.first(where: { $0.id == locationId })?.name ?? team.homeVenue
        let athletes = team.playerIds.filter { id in dataManager.students.contains { $0.id == id } }
        let coaches = team.playerIds.filter { id in dataManager.staffCoaches.contains { $0.id == id } }
        let seriesId: UUID? = dates.count > 1 ? UUID() : nil
        for day in dates {
            let start = cal.date(bySettingHour: timeComps.hour ?? 18, minute: timeComps.minute ?? 0,
                                 second: 0, of: day) ?? day
            var curriculum = SessionCurriculum()
            curriculum.teamId = team.id
            curriculum.coachIds = coaches
            dataManager.createSession(SessionCreation.Intent(
                group: .unassigned,
                sessionType: .teamPractice,
                start: start,
                durationMinutes: sessionDurationMinutes,
                title: isChinese ? "\(team.name) 训练" : "\(team.name) Practice",
                location: location,
                roster: athletes,
                curriculum: curriculum,
                seriesId: seriesId,
                createdByCoachId: dataManager.loggedInCoachId))
        }
        dismiss()
    }
}
