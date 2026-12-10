import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Flighty-Inspired Session Root View
/// A redesigned coaching hub with Flighty's "boringly obvious" aesthetic
struct FlightySessionRootView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedSegment = 1
    @State private var showingAddProgram = false
    @Namespace private var tabNamespace  // For matchedGeometryEffect on tab indicator

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Compact header with title, count, and picker
                compactHeader

                // Content - Programs OR Calendar, same as iPhone (no dual-pane)
                if selectedSegment == 0 {
                    FlightyProgramsListView()
                } else {
                    FlightySessionsCalendarView()
                }
            }
            .filmRoomPage()
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
            .onMacMenu(.newProgram) { showingAddProgram = true }
            .onMacMenu(.today) { selectedSegment = 1 }
            // ⌘N on the Mac: the calendar, then its Add Session sheet.
            .onReceive(NotificationCenter.default.publisher(for: .hoopwiseNewSession)) { _ in
                selectedSegment = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    NotificationCenter.default.post(name: .hoopwiseOpenAddSession, object: nil)
                }
            }
        }
    }
    
    // MARK: - Enhanced Header with Prominent Picker (Liquid Glass Style)
    @ViewBuilder private var compactHeader: some View {
        if FilmRoom.isOn { macHeader } else { phoneHeader }
    }

    /// The Mac's header: the page's name, a quiet two-part switch, and the
    /// one action of the part on screen as a labelled button at the right.
    private var macHeader: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let parts: [(Int, String, Int)] = [
            (1, isChinese ? "日历" : "Calendar", todaySessionsCount),
            (0, isChinese ? "训练班" : "Classes", dataManager.scoped.programs.filter { $0.status != .archived }.count)
        ]
        return HStack(spacing: 16) {
            Text(isChinese ? "课程" : "Sessions")
                .font(.system(size: 22, weight: .light))
            HStack(spacing: 2) {
                ForEach(parts, id: \.0) { part in
                    let on = selectedSegment == part.0
                    Button { selectedSegment = part.0 } label: {
                        HStack(spacing: 6) {
                            Text(part.1)
                            if part.2 > 0 {
                                Text("\(part.2)")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.system(size: 13, weight: on ? .medium : .regular))
                        .foregroundStyle(on ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(on ? FilmGlass.fillActive : Color.clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(part.0 == 0 ? "sessions.part.programs" : "sessions.part.calendar")
                }
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(FilmGlass.fill))
            OrganizationSwitcher()
            Spacer(minLength: 12)
            Button {
                if selectedSegment == 0 { showingAddProgram = true }
                else { NotificationCenter.default.post(name: .hoopwiseOpenAddSession, object: nil) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                    Text(selectedSegment == 0 ? (isChinese ? "新建训练班" : "New Class") : (isChinese ? "新建课程" : "New Session"))
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(FilmGlass.fill))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(FilmGlass.edge, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sessions.new")
        }
        .padding(.horizontal, 16)
        .padding(.top, 34)
        .padding(.bottom, 14)
        .sheet(isPresented: $showingAddProgram) {
            AddProgramOnboardingView { _ in selectedSegment = 0 }
        }
    }

    private var phoneHeader: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        return VStack(spacing: 0) {
            // Centered segment picker with a trailing "+" button overlay so the
            // primary action lives in the header rather than its own band.
            ZStack {
            HStack(spacing: 16) {
                // Programs tab
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selectedSegment = 0 }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 16))
                        Text(isChinese ? "训练班" : "Classes")
                            .font(.system(size: 15, weight: .regular))
                        
                        // Count badge - pure glass
                        Text("\(dataManager.scoped.programs.filter { $0.status != .archived }.count)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(selectedSegment == 0 ? .blue : Color.gray)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background {
                                Capsule()
                                    .fill(.filmUltraThinMaterial)
                                    .filmGlass()
                            }
                    }
                    .foregroundColor(selectedSegment == 0 ? .blue : Color.gray)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background {
                        if selectedSegment == 0 {
                            Capsule()
                                .fill(.filmUltraThinMaterial)
                                .filmGlass()
                                .matchedGeometryEffect(id: "tabIndicator", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                
                // Calendar tab
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selectedSegment = 1 }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.system(size: 16))
                        Text(isChinese ? "日历" : "Calendar")
                            .font(.system(size: 15, weight: .regular))
                        
                        // Today's sessions count - pure glass
                        if todaySessionsCount > 0 {
                            Text("\(todaySessionsCount)")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedSegment == 1 ? .blue : Color.gray)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background {
                                    Capsule()
                                        .fill(.filmUltraThinMaterial)
                                        .filmGlass()
                                }
                        }
                    }
                    .foregroundColor(selectedSegment == 1 ? .blue : Color.gray)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background {
                        if selectedSegment == 1 {
                            Capsule()
                                .fill(.filmUltraThinMaterial)
                                .filmGlass()
                                .matchedGeometryEffect(id: "tabIndicator", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)

            // Which organization this device shows — only with two
            // (11 Dec 2026, ORGANIZATIONS.md).
            if OrganizationStore.hasSeveral {
                HStack {
                    OrganizationSwitcher(compact: true)
                        .padding(.leading, 12)
                    Spacer()
                }
            }

            // Trailing "+" pill — only meaningful while viewing Programs.
            if selectedSegment == 0 {
                HStack {
                    Spacer()
                    Button {
                        showingAddProgram = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(AppTheme.accentColor)
                            )
                            .accessibilityLabel(isChinese ? "新建训练班" : "New Class")
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: showingAddProgram)
                    .padding(.trailing, 12)
                    .transition(.opacity.combined(with: .scale))
                }
            }
            }
            .padding(.vertical, 8)
            // On the Mac the header sits straight on the court, not on a grey band.
            .background(FilmRoom.isOn ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.filmMaterial))
            .sensoryFeedback(.selection, trigger: selectedSegment)

            Divider()
        }
        .sheet(isPresented: $showingAddProgram) {
            AddProgramOnboardingView { _ in
                // Land on the Programs tab so the coach immediately sees what they made.
                selectedSegment = 0
            }
        }
    }
    
    private var todaySessionsCount: Int {
        dataManager.scoped.sessionEvents.filter { Calendar.current.isDateInToday($0.date) }.count
    }
    
}

// MARK: - Flighty Programs List View (Minimalist Sidebar Design)
struct FlightyProgramsListView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingArchivedPrograms = false

    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese

    private var activePrograms: [Program] {
        dataManager.scoped.programs.filter { $0.status != .archived }
    }

    private var archivedProgramsCount: Int {
        dataManager.scoped.programs.filter { $0.status == .archived }.count
    }

    /// Number of unique students with at least one active private contract
    /// (bundle or pay-per-session). Drives the "Private clients" pseudo-tile.
    private var privateClientsCount: Int {
        let ids = dataManager.scoped.contracts
            .filter { ($0.kind == .privateBundle || $0.kind == .privatePayPerSession)
                       && $0.status == .active }
            .map(\.studentId)
        return Set(ids).count
    }
    
    private var programsByDay: [(group: ProgramListGroup, programs: [Program])] {
        let grouped = Dictionary(grouping: activePrograms, by: ProgramListGroup.of)
        let order: [ProgramListGroup] = Weekday.allCases.map { .day($0) } + [.privateLessons, .noFixedDay]
        return order.compactMap { group in
            guard let programs = grouped[group], !programs.isEmpty else { return nil }
            return (group: group, programs: programs.sorted(by: { $0.name < $1.name }))
        }
    }

    @State private var searchText: String = ""

    private var filteredProgramsByDay: [(group: ProgramListGroup, programs: [Program])] {
        guard !searchText.isEmpty else { return programsByDay }
        let query = searchText.lowercased()
        let roster = dataManager.programs
        return programsByDay.compactMap { group in
            // Match against both the resolved display name and the raw
            // location/name fields so coaches can find programs by
            // location even when their resolved title is a team-style name.
            let filtered = group.programs.filter { program in
                SearchText.matches(program.resolvedDisplayName(in: roster), query)
                    || SearchText.matches(program.name, query)
                    || SearchText.matches(program.locationName ?? "", query)
            }
            return filtered.isEmpty ? nil : (group: group.group, programs: filtered)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if activePrograms.isEmpty && archivedProgramsCount == 0 {
                emptyState
                Spacer()
            } else if activePrograms.isEmpty && archivedProgramsCount > 0 {
                allArchivedState
                Spacer()
            } else {
                programsList
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showingArchivedPrograms) {
            ArchivedProgramsView()
        }
    }

    // MARK: - Programs List (native inset-grouped)
    private var programsList: some View {
        List {
            // Pinned at the top so it stays one tap away even with many programs.
            if privateClientsCount > 0 {
                Section {
                    NavigationLink(destination: PrivateClientsListView()) {
                        Label {
                            Text(LocalizationManager.shared.currentLanguage == .chinese ? "私教学员 · \(privateClientsCount)" : "Private clients · \(privateClientsCount)")
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }

            ForEach(filteredProgramsByDay, id: \.group) { dayGroup in
                Section {
                    ForEach(dayGroup.programs) { program in
                        NavigationLink(destination: FlightyProgramDetailView(program: program)) {
                            minimalProgramRow(program: program, sectionDay: dayGroup.group)
                                .filmRoomHover()
                        }
                        .filmRoomListRow()
                    }
                } header: {
                    HStack(spacing: 6) {
                        Text(dayGroup.group.title(chinese: isChinese))
                            .textCase(nil)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text("^[\(dayGroup.programs.count) class](inflect: true)")
                            .textCase(nil)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if archivedProgramsCount > 0 {
                Section {
                    Button {
                        showingArchivedPrograms = true
                    } label: {
                        Label {
                            Text(LocalizationManager.shared.currentLanguage == .chinese ? "已归档 · \(archivedProgramsCount)" : "Archived · \(archivedProgramsCount)")
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "archivebox.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .filmRoomList()
        .scrollContentBackground(.hidden)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: isChinese ? "搜索训练班" : "Search classes")
    }

    // MARK: - Minimal Program Row (Two-line)
    private func minimalProgramRow(program: Program, sectionDay: ProgramListGroup) -> some View {
        let nextSession = dataManager.sessionEvents
            .filter { $0.programId == program.id && $0.startTime > Date() }
            .sorted { $0.startTime < $1.startTime }
            .first

        let categoryTint = dataManager.ageCategories
            .first(where: { $0.shortName.uppercased() == program.ageGroup.rawValue.uppercased() })?.color
            ?? .accentColor

        // Resolved name disambiguates against the coach's full roster, so two
        // U12s in the same location won't collapse to identical labels.
        let title = program.resolvedDisplayName(in: dataManager.programs)
        let subtitle = program.subtitleLine(localeIsChinese: isChinese)

        // Other recurring days (besides the section's day) — surfaced as a
        // chip so a program that runs Thu+Wed reads honestly even though
        // it's filed under whichever day comes first in `recurringDays`.
        let otherDays = program.recurringDays
            .filter { ProgramListGroup.day($0) != sectionDay }
            .sorted { $0.rawValue < $1.rawValue }

        return HStack(spacing: 10) {
            AgeBadge(shortName: program.ageGroup.rawValue, tint: categoryTint, size: .small, filled: true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    // Which organization — only with two, while Both show.
                    OrganizationRowTag(organization: dataManager.scoped.scope.of(program))

                    if !otherDays.isEmpty {
                        multiDayChip(otherDays: otherDays)
                    }
                }

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if let next = nextSession {
                Text(compactRelative(to: next.startTime))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    /// "+ Wed" / "+ Wed, Fri" — short-form chip surfaced next to the program
    /// title when the program runs on more than one weekday.
    private func multiDayChip(otherDays: [Weekday]) -> some View {
        let label = otherDays.map { shortWeekday($0) }.joined(separator: ", ")
        return Text("+ \(label)")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.12), in: .capsule)
            .accessibilityLabel("Also on \(label)")
    }

    private func shortWeekday(_ day: Weekday) -> String {
        if isChinese {
            // 一二三四五六日
            switch day {
            case .sunday:    return "日"
            case .monday:    return "一"
            case .tuesday:   return "二"
            case .wednesday: return "三"
            case .thursday:  return "四"
            case .friday:    return "五"
            case .saturday:  return "六"
            }
        }
        // 3-letter form: Mon, Tue, Wed, …
        return String(day.displayName.prefix(3))
    }

    /// Compact relative label: "Today", "Tomorrow", "in 3d", "in 2w", "in 1mo"
    private func compactRelative(to date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return isChinese ? "今天" : "Today" }
        if calendar.isDateInTomorrow(date) { return isChinese ? "明天" : "Tomorrow" }

        let days = calendar.dateComponents([.day], from: Date(), to: date).day ?? 0
        if days < 7 { return "\(days)d" }
        if days < 30 { return "\(days / 7)w" }
        if days < 365 { return "\(days / 30)mo" }
        return "\(days / 365)y"
    }
    
    // MARK: - All Archived State
    private var allArchivedState: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 72, height: 72)
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.orange)
            }
            
            VStack(spacing: 6) {
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "训练班都已归档" : "All Classes Archived")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.primary)
                
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "有 \(archivedProgramsCount) 个已归档的训练班" : "You have \(archivedProgramsCount) archived class\(archivedProgramsCount == 1 ? "" : "es")")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
            
            Button(action: { showingArchivedPrograms = true }) {
                HStack(spacing: 6) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 12, weight: .semibold))
                    Text(LocalizationManager.shared.currentLanguage == .chinese ? "查看已归档" : "View Archived")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.orange)
                .cornerRadius(20)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .padding(.horizontal, 20)
        .background(AppTheme.cardBackground)
        .cornerRadius(AppTheme.cornerRadius)
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    private var emptyState: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(AppTheme.accentColor.opacity(0.15))
                    .frame(width: 72, height: 72)
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 32))
                    .foregroundColor(AppTheme.accentColor)
            }
            
            VStack(spacing: 6) {
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "还没有训练班" : "No Classes Yet")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.primary)
                
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "点上方的 + 新建一个" : "Tap + in the header to create one")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .padding(.horizontal, 20)
        .background(AppTheme.cardBackground)
        .cornerRadius(AppTheme.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
}

// MARK: - Corner Radius Extension
#if os(iOS)
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners
    
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}
#endif

struct PendingSessionDelete {
    let session: SessionEvent
    let series: Bool
}

// MARK: - Flighty Sessions Calendar View (Redesigned)
struct FlightySessionsCalendarView: View {
    /// The delete waiting for its confirmation.
    @State private var pendingDelete: PendingSessionDelete?
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedDate = Date()
    @State private var currentWeekStart = Date()
    @State private var showingCreateSession = false
    @State private var isCalendarExpanded = false
    @State private var calendarWidth: CGFloat = 0

    private let calendar = Calendar.current
    
    /// How many weeks the strip scrolls either side of this one (ten years).
    static let weekSpan = 520
    @State private var scrolledWeek: Int?
    /// The week the strip counts from.
    @State private var anchorWeek: Date = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()

    private func weekStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    }
    /// Weeks from the anchor week to the week holding `date`.
    private func weekIndex(of date: Date) -> Int {
        let days = calendar.dateComponents([.day], from: anchorWeek, to: weekStart(date)).day ?? 0
        return Int((Double(days) / 7).rounded())
    }
    private func days(ofWeek i: Int) -> [Date] {
        guard let start = calendar.date(byAdding: .weekOfYear, value: i, to: anchorWeek) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var sessionsForSelectedDate: [SessionEvent] {
        dataManager.scoped.sessionEvents
            .filter { calendar.isDate($0.date, inSameDayAs: selectedDate) }
            .sorted { $0.startTime < $1.startTime }
    }

    func sessionsForDate(_ date: Date) -> [SessionEvent] {
        dataManager.scoped.sessionEvents.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }
    
    var body: some View {
        calendarMaster
            .onAppear {
                currentWeekStart = selectedDate
            }
            .onMacMenu(.today) {
                selectedDate = Date()
                currentWeekStart = Date()
            }
    }

    private var calendarMaster: some View {
        Group {
            if FilmRoom.isOn, calendarWidth >= 820 {
                // The Mac: the month always open on the left, the day's
                // classes beside it — a calendar, not a phone's week strip
                // over a list (25 Nov 2026, Luther: the pages "still scream
                // iPad").
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        calendarHeader
                        weekdayHeaderRow
                        monthlyCalendarGrid
                            .padding(.horizontal, 8)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 340)
                    Rectangle().fill(Color.filmInk.opacity(0.08)).frame(width: 1)
                    sessionsListView
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("calendar.macLayout")
            } else {
        VStack(spacing: 0) {
            calendarHeader
            weekStrip
            Divider()
                .padding(.top, 4)
            sessionsListView
        }
            }
        }
        .onGeometryChange(for: CGFloat.self) { ($0.size.width / 20).rounded() * 20 } action: { calendarWidth = $0 }
        .filmRoomPage()
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenAddSession)) { _ in
            showingCreateSession = true      // ⌘N on the Mac
        }
        .sheet(isPresented: $showingCreateSession) {
            AddSessionOnboardingView(initialDate: selectedDate)
        }
    }

    // MARK: - Header (Apple Calendar style: bold month title + nav + Today)

    private var calendarHeader: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let locale = isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
        let monthLabel = selectedDate.formatted(.dateTime.month(.wide).year().locale(locale))

        return HStack(alignment: .firstTextBaseline) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    isCalendarExpanded.toggle()
                }
                HapticFeedback.impact(.light)
            } label: {
                HStack(spacing: 6) {
                    Text(monthLabel)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.primary)
                    Image(systemName: isCalendarExpanded ? "chevron.down" : "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .rotationEffect(.degrees(isCalendarExpanded ? 0 : 0))
                        .animation(.easeInOut(duration: 0.2), value: isCalendarExpanded)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            // Shown whenever another day is selected (27 Nov 2026, Luther: it
            // hid for the whole current month, so a day earlier in the month
            // had no way back).
            if !calendar.isDateInToday(selectedDate) {
                Button {
                    goToToday()
                } label: {
                    Text(isChinese ? "今天" : "Today")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 18) {
                Button { navigateWeek(by: -1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Button { navigateWeek(by: 1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.leading, 12)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Sessions list (native List so .swipeActions actually work)

    @ViewBuilder
    private var sessionsListView: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let locale = isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
        let dayLabel = selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(locale))

        List {
            Section {
                if sessionsForSelectedDate.isEmpty {
                    // iOS 26's `.borderedProminent` Button inside a List row
                    // stretched to fill the row vertically (giant blue pill),
                    // even with `.fixedSize()`. Solution: keep the empty state
                    // visual-only (no inline CTA), and rely on the always-
                    // visible "+ Add Session" row below.
                    ContentUnavailableView {
                        Label(isChinese ? "无课程" : "No Sessions", systemImage: "calendar.badge.clock")
                    } description: {
                        Text(calendar.isDateInToday(selectedDate)
                             ? (isChinese ? "今天没有课程" : "Nothing scheduled today")
                             : (isChinese ? "这一天没有安排" : "Nothing scheduled for this day"))
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(sessionsForSelectedDate) { session in
                        sessionListRow(for: session)
                    }
                }
            } header: {
                HStack {
                    Text(dayLabel)
                        .textCase(nil)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    if calendar.isDateInToday(selectedDate) {
                        Text(isChinese ? "· 今天" : "· Today")
                            .textCase(nil)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !sessionsForSelectedDate.isEmpty {
                        Text("^[\(sessionsForSelectedDate.count) session](inflect: true)")
                            .textCase(nil)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // "+ Add Session" — always visible, both for empty days and days
            // with existing sessions. Keeps the affordance discoverable while
            // dodging the iOS 26 stretched-button bug seen with
            // `.borderedProminent` inside an `actions:` slot.
            // The Mac has New Session in the page header.
            if !FilmRoom.isOn {
            Section {
                Button {
                    showingCreateSession = true
                } label: {
                    Label(isChinese ? "添加课程" : "Add Session",
                          systemImage: "plus.circle.fill")
                        .font(.body.weight(.semibold))
                }
                .sensoryFeedback(.selection, trigger: showingCreateSession)
                .filmRoomHover()
                .filmRoomListRow()
            }
            }
        }
        .listStyle(.insetGrouped)
        .filmRoomList()
        .scrollContentBackground(.hidden)
    }

    private func sessionListRow(for session: SessionEvent) -> some View {
        let isCN = LocalizationManager.shared.currentLanguage == .chinese
        // What "the series" may delete: its sessions still ahead, never one
        // already held (it deleted the whole run — attendance, games and
        // notes with it — at one tap, with no question).
        let ahead = dataManager.upcomingInSeries(of: session)
        let offersSeries = ahead.count > 1

        return NavigationLink(destination: FlightySessionPageView(session: session, accessMode: .execution)) {
            CompactSessionRow(session: session, program: dataManager.programs.first { $0.id == session.programId })
                .filmRoomHover()
        }
        .sessionMacMenu(session)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = PendingSessionDelete(session: session, series: false)
            } label: {
                Label(isCN ? "删除" : "Delete", systemImage: "trash")
            }
            if offersSeries {
                Button {
                    pendingDelete = PendingSessionDelete(session: session, series: true)
                } label: {
                    Label(isCN ? "删除之后的" : "Delete Upcoming", systemImage: "trash.slash")
                }
                .tint(.orange)
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                pendingDelete = PendingSessionDelete(session: session, series: false)
            } label: {
                Label(isCN ? "删除课程" : "Delete Session", systemImage: "trash")
            }
            if offersSeries {
                Button(role: .destructive) {
                    pendingDelete = PendingSessionDelete(session: session, series: true)
                } label: {
                    Label(
                        isCN ? "删除这组里还没上的（\(ahead.count)）" : "Delete Upcoming in Series (\(ahead.count))",
                        systemImage: "trash.slash"
                    )
                }
            }
        }
        .confirmationDialog(
            deleteTitle(isCN: isCN),
            isPresented: Binding(get: { pendingDelete?.session.id == session.id },
                                 set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(isCN ? "删除" : "Delete", role: .destructive) {
                guard let pending = pendingDelete else { return }
                if pending.series { dataManager.deleteRecurringSeries(of: pending.session) }
                else { dataManager.deleteSessionEvent(pending.session) }
                pendingDelete = nil
            }
            Button(isCN ? "取消" : "Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text(deleteMessage(isCN: isCN))
        }
    }

    private func deleteTitle(isCN: Bool) -> String {
        guard let pending = pendingDelete else { return "" }
        if pending.series {
            let n = dataManager.upcomingInSeries(of: pending.session).count
            return isCN ? "删除这组里还没上的 \(n) 节课？" : "Delete the \(n) upcoming sessions of this series?"
        }
        return isCN ? "删除这节课？" : "Delete this session?"
    }

    private func deleteMessage(isCN: Bool) -> String {
        guard let pending = pendingDelete else { return "" }
        if pending.series {
            return isCN ? "已经上过的课保留不动。还没上的课连同它们的计划一起删除，无法撤销。"
                        : "Sessions already held stay as they are. The upcoming ones go with their plans. This cannot be undone."
        }
        let s = pending.session
        let hasRecord = !s.actualAttendeeIds.isEmpty || !s.excusedAbsences.isEmpty || !s.unexcusedAbsences.isEmpty || !s.games.isEmpty
        return hasRecord
            ? (isCN ? "它的考勤、比赛和笔记会一起删除，已扣的课时会退回。无法撤销。"
                    : "Its attendance, games and notes go with it, and any session it charged is returned. This cannot be undone.")
            : (isCN ? "它的计划会一起删除。无法撤销。" : "Its plan goes with it. This cannot be undone.")
    }

    // MARK: - Week Strip / Month Grid (Apple Calendar style)
    private var weekStrip: some View {
        VStack(spacing: 6) {
            // Weekday header letters — always visible, gray, narrow.
            weekdayHeaderRow

            if isCalendarExpanded {
                monthlyCalendarGrid
            } else {
                // Weeks SCROLL sideways, page by page, the strip looking as
                // before (27 Nov 2026, Luther: "make it scrollable, horizontal
                // scroll without changing its appearance"). It was a drag that
                // nudged the row half a finger and jumped.
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(-Self.weekSpan...Self.weekSpan, id: \.self) { i in
                            HStack(spacing: 0) {
                                ForEach(days(ofWeek: i), id: \.self) { date in
                                    appleDayCell(date: date, dimWhenOutOfMonth: false)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $scrolledWeek)
                .frame(height: 50)
                .accessibilityIdentifier("calendar.weekScroll")
                .onAppear { scrolledWeek = weekIndex(of: currentWeekStart) }
                .onChange(of: currentWeekStart) { _, start in
                    let i = weekIndex(of: start)
                    if scrolledWeek != i { scrolledWeek = i }
                }
                .onChange(of: scrolledWeek) { _, new in
                    guard let new else { return }
                    let delta = new - weekIndex(of: currentWeekStart)
                    guard delta != 0,
                          let start = calendar.date(byAdding: .weekOfYear, value: delta, to: currentWeekStart),
                          let day = calendar.date(byAdding: .weekOfYear, value: delta, to: selectedDate) else { return }
                    currentWeekStart = start
                    selectedDate = day
                    HapticFeedback.impact(.light)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var weekdayHeaderRow: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let sundayFirst = isChinese ? ["日", "一", "二", "三", "四", "五", "六"] : ["S", "M", "T", "W", "T", "F", "S"]
        // Rotate the labels so column 0 matches calendar.firstWeekday.
        // calendar.firstWeekday is 1-based with Sunday=1, so subtracting 1
        // yields the index of the first column in the Sunday-first array.
        let offset = (calendar.firstWeekday - 1 + 7) % 7
        let symbols = Array(sundayFirst[offset...]) + Array(sundayFirst[..<offset])
        return HStack(spacing: 0) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// Apple-style day cell: plain number, today is filled accent circle,
    /// selection (when not today) is an accent ring. Below the number sits a
    /// row of small format-tinted dots to indicate session activity.
    private func appleDayCell(date: Date, dimWhenOutOfMonth: Bool) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let isInSelectedMonth = calendar.isDate(date, equalTo: selectedDate, toGranularity: .month)
        let sessions = sessionsForDate(date).sorted { $0.startTime < $1.startTime }
        let formats = sessions.map { dataManager.sessionFormat($0) }

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedDate = date
                currentWeekStart = date
                if isCalendarExpanded { isCalendarExpanded = false }
            }
            HapticFeedback.impact(.light)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    if isToday {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 32, height: 32)
                    } else if isSelected {
                        Circle()
                            .strokeBorder(Color.accentColor, lineWidth: 1.5)
                            .frame(width: 32, height: 32)
                    }

                    Text("\(calendar.component(.day, from: date))")
                        .font(.system(size: 17, weight: isToday || isSelected ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(dayNumberStyle(isToday: isToday,
                                                        isSelected: isSelected,
                                                        isOutOfMonth: dimWhenOutOfMonth && !isInSelectedMonth))
                }

                HStack(spacing: 3) {
                    if formats.isEmpty {
                        Color.clear.frame(width: 4, height: 4)
                    } else {
                        ForEach(0..<min(formats.count, 3), id: \.self) { i in
                            Circle()
                                .fill(formats[i].tint)
                                .frame(width: 4, height: 4)
                        }
                        if formats.count > 3 {
                            Text("+")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func dayNumberStyle(isToday: Bool, isSelected: Bool, isOutOfMonth: Bool) -> AnyShapeStyle {
        if isToday { return AnyShapeStyle(Color.white) }
        if isSelected { return AnyShapeStyle(Color.accentColor) }
        if isOutOfMonth { return AnyShapeStyle(HierarchicalShapeStyle.quaternary) }
        return AnyShapeStyle(HierarchicalShapeStyle.primary)
    }
    
    // MARK: - Monthly Calendar Grid (Apple-style)
    private var monthlyCalendarGrid: some View {
        let daysInMonth = calendarDaysForFullGrid()
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(Array(daysInMonth.enumerated()), id: \.offset) { _, date in
                if let date = date {
                    appleDayCell(date: date, dimWhenOutOfMonth: true)
                } else {
                    Color.clear.frame(height: 50)
                }
            }
        }
    }

    /// Generate days for a full 6-week (42-cell) grid so the layout doesn't
    /// jump as months change. Out-of-month dates are returned and dimmed in
    /// the cell — matches Apple's Calendar behavior.
    private func calendarDaysForFullGrid() -> [Date?] {
        let comps = calendar.dateComponents([.year, .month], from: selectedDate)
        guard let firstOfMonth = calendar.date(from: comps) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let leadingOffset = firstWeekday - calendar.firstWeekday
        let normalizedLeading = (leadingOffset % 7 + 7) % 7

        var days: [Date?] = []
        for i in 0..<42 {
            let dayOffset = i - normalizedLeading
            days.append(calendar.date(byAdding: .day, value: dayOffset, to: firstOfMonth))
        }
        return days
    }
    
    // MARK: - Navigation
    private func navigateWeek(by value: Int) {
        // The Mac's month layout steps by month.
        if FilmRoom.isOn, calendarWidth >= 820,
           let next = calendar.date(byAdding: .month, value: value, to: selectedDate) {
            selectedDate = next
            currentWeekStart = next
            return
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if let newDate = calendar.date(byAdding: .weekOfYear, value: value, to: currentWeekStart) {
                currentWeekStart = newDate
                // Also move selected date
                if let newSelected = calendar.date(byAdding: .weekOfYear, value: value, to: selectedDate) {
                    selectedDate = newSelected
                }
            }
        }
        HapticFeedback.impact(.light)
    }
    
    private func goToToday() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            selectedDate = Date()
            currentWeekStart = Date()
        }
        HapticFeedback.impact(.medium)
    }
    
}

// MARK: - Compact Session Row (for List View)
struct CompactSessionRow: View {
    @EnvironmentObject var dataManager: DataManager
    let session: SessionEvent
    let program: Program?

    // Visual treatment is driven by `session.status` — the same field the
    // session detail screen mutates via Start / Complete. Wall-clock comparisons
    // (`endTime < Date()`) used to determine "past" here, which silently
    // disagreed with the field once a future session's status was set
    // explicitly. Now both views speak the same language.
    private var programColor: Color { program.map { Color(hex: $0.colorHex) } ?? AppTheme.accentColor }
    private var isCancelled: Bool { session.status == .cancelled }
    private var isCompleted: Bool { session.status == .completed }
    private var isSkipped: Bool { session.status == .skipped }
    private var isInProgress: Bool { session.status == .inProgress }
    private var isNow: Bool {
        // In progress AND inside its hours (November 2026, Luther: five classes
        // at different times all read "NOW"). Sessions start themselves and
        // stay in progress until completed (or auto-closed 12 h after the
        // end), so status alone kept every class of the day "live" all evening.
        let now = Date()
        return isInProgress && session.startTime <= now && now < session.endTime
    }
    /// In progress past its end: it ran, nobody pressed Complete yet.
    private var isEndedOpen: Bool { isInProgress && Date() >= session.endTime }
    private var format: SessionFormat {
        program?.format ?? dataManager.sessionFormat(session)
    }

    var body: some View {
        // Apple Calendar day-list row: a colored leading bar (the program /
        // format color), the title + secondary line, and times stacked on the
        // trailing edge. No nested bubble — relies on the enclosing List
        // section to provide the card chrome.
        HStack(spacing: 12) {
            // Leading color bar
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(barColor)
                .frame(width: 4)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: format.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(barColor)
                        .symbolEffect(.pulse, options: .repeating, isActive: isNow)
                    Text(session.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isCancelled || isCompleted || isSkipped ? AnyShapeStyle(HierarchicalShapeStyle.tertiary) : AnyShapeStyle(HierarchicalShapeStyle.primary))
                        .strikethrough(isCancelled)
                        .lineLimit(1)
                    OrganizationRowTag(organization: dataManager.scoped.scope.of(session))
                    if isNow {
                        Text(LocalizationManager.shared.currentLanguage == .chinese ? "进行中" : "NOW")
                            .font(.system(size: 9, weight: .bold))
                            .monospaced()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.green, in: .rect(cornerRadius: 4))
                    } else if isEndedOpen {
                        Text(LocalizationManager.shared.currentLanguage == .chinese ? "已结束" : "ENDED")
                            .font(.system(size: 9, weight: .bold))
                            .monospaced()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange, in: .rect(cornerRadius: 4))
                    } else if isCompleted {
                        // Mirrors the green dot in the phase view — "you marked
                        // this done."
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.green)
                    } else if isSkipped {
                        Text(LocalizationManager.shared.currentLanguage == .chinese ? "已跳过" : "SKIPPED")
                            .font(.system(size: 9, weight: .bold))
                            .monospaced()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.gray, in: .rect(cornerRadius: 4))
                    } else if isCancelled {
                        Text(LocalizationManager.shared.currentLanguage == .chinese ? "已取消" : "CANCELLED")
                            .font(.system(size: 9, weight: .bold))
                            .monospaced()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.red, in: .rect(cornerRadius: 4))
                    }
                    // The class has notes the coach wrote (27 Nov 2026, Luther).
                    if session.hasCoachNotes {
                        Image(systemName: "note.text")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(LocalizationManager.shared.currentLanguage == .chinese ? "有笔记" : "Has notes")
                            .accessibilityIdentifier("calendar.row.notes")
                    }
                }

                HStack(spacing: 6) {
                    Text(format.shortLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(format.tint)
                    // The title is usually the class's name already; the
                    // class is named again only when the session has its own.
                    if let program = program,
                       !session.title.localizedCaseInsensitiveContains(program.name),
                       !session.title.localizedCaseInsensitiveContains(program.displayName) {
                        Text("·").foregroundStyle(.tertiary)
                        Text(program.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    // Shared roster definition: a session with an empty
                    // attendeeIds still has the program's enrolment, and this
                    // row used to show nothing at all for those.
                    let rosterCount = AttendanceMath.expectedIds(
                        of: session, programs: dataManager.programs).count
                    if rosterCount > 0 {
                        Text("·").foregroundStyle(.tertiary)
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                        Text("\(rosterCount)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 1) {
                Text(session.startTime.formatted(date: .omitted, time: .shortened))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isCancelled || isCompleted || isSkipped ? AnyShapeStyle(HierarchicalShapeStyle.tertiary) : (isNow ? AnyShapeStyle(Color.green) : AnyShapeStyle(HierarchicalShapeStyle.primary)))
                Text(session.endTime.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
    }

    /// Bar color mirrors `FlightyPhaseSessionRow.statusColor` so calendar
    /// and phase views never disagree:
    ///   • cancelled → red
    ///   • in progress → green (matches the "NOW" badge); orange once its end
    ///     has passed without Complete (matches "ENDED")
    ///   • completed → green
    ///   • skipped → gray
    ///   • scheduled → program color (or accent for program-less sessions)
    /// No wall-clock fallback — `session.status` is the only source of truth.
    private var barColor: Color {
        switch session.status {
        case .cancelled: return .red
        case .inProgress: return isEndedOpen ? .orange : .green
        case .completed: return .green
        case .skipped: return Color.gray.opacity(0.4)
        // A game has no program: its own colour, not the accent a
        // program-less class takes (which read as a group class).
        case .scheduled: return format == .game ? format.tint : programColor
        }
    }
}

// MARK: - Archived Programs View
struct ArchivedProgramsView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    private var archivedPrograms: [Program] {
        dataManager.programs.filter { $0.status == .archived }
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if archivedPrograms.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(archivedPrograms) { program in
                                ArchivedProgramRow(
                                    program: program,
                                    onRestore: { restoreProgram(program) },
                                    onDelete: { permanentlyDeleteProgram(program) }
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
        .modifier(FilmRoomDestination())
            .navigationTitle(LocalizationManager.shared.currentLanguage == .chinese ? "已归档的训练班" : "Archived Classes")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(LocalizationManager.shared.currentLanguage == .chinese ? "完成" : "Done") { dismiss() }
                }
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 72, height: 72)
                Image(systemName: "archivebox")
                    .font(.system(size: 32))
                    .foregroundColor(.orange)
            }
            
            VStack(spacing: 6) {
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "没有已归档的训练班" : "No Archived Classes")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.primary)
                
                Text("Classes you archive will appear here")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private func restoreProgram(_ program: Program) {
        var updatedProgram = program
        updatedProgram.status = .active  // Active again (it came back as Draft, which no reminder reads)
        updatedProgram.updatedAt = Date()
        dataManager.updateProgram(updatedProgram)
        HapticFeedback.notification(.success)
    }
    
    private func permanentlyDeleteProgram(_ program: Program) {
        dataManager.deleteProgram(program)
    }
}

// MARK: - Archived Program Row
struct ArchivedProgramRow: View {
    let program: Program
    let onRestore: () -> Void
    let onDelete: () -> Void
    
    @State private var showingDeleteConfirmation = false
    
    private var programColor: Color { Color(hex: program.colorHex) }
    
    var body: some View {
        HStack(spacing: 12) {
            // Program icon
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(programColor.opacity(0.2))
                    .frame(width: 44, height: 44)
                Image(systemName: program.mascot.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(programColor)
            }
            
            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(program.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                
                HStack(spacing: 6) {
                    Text(program.ageGroup.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(programColor.opacity(0.8))
                    
                    Text("•")
                        .foregroundStyle(.tertiary)
                    
                    Text(LocalizationManager.shared.currentLanguage == .chinese ? "\(program.enrolledStudentIds.count) 名学员" : "\(program.enrolledStudentIds.count) athletes")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }
            
            Spacer()
            
            // Action buttons
            HStack(spacing: 8) {
                // Restore button
                Button(action: {
                    withAnimation {
                        onRestore()
                    }
                }) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.green)
                }
                
                // Delete button
                Button(action: { showingDeleteConfirmation = true }) {
                    Image(systemName: "trash.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.red.opacity(0.8))
                }
            }
        }
        .padding(12)
        .background(AppTheme.cardBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .alert(LocalizationManager.shared.currentLanguage == .chinese ? "永久删除？" : "Permanently Delete?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "永久删除" : "Delete Forever", role: .destructive) {
                withAnimation {
                    onDelete()
                }
            }
        } message: {
            Text(LocalizationManager.shared.currentLanguage == .chinese ? "将永久删除「\(program.name)」及其所有阶段和课程，无法撤销。" : "This will permanently delete \"\(program.name)\" and all its phases and sessions. This cannot be undone.")
        }
    }
}

// MARK: - Preview
#Preview {
    FlightySessionRootView()
        .environmentObject(DataManager.shared)
}

/// Where a program is listed: under its first weekday, or — with no
/// weekday — under Private lessons or No fixed day. A program without a
/// day used to be filed under SATURDAY, so every private client's program
/// read as a Saturday class (23 Nov 2026, Luther).
nonisolated enum ProgramListGroup: Hashable {
    case day(Weekday), privateLessons, noFixedDay

    func title(chinese: Bool) -> String {
        switch self {
        case .day(let d): chinese ? ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.rawValue - 1] : d.displayName
        case .privateLessons: chinese ? "私教课" : "Private lessons"
        case .noFixedDay: chinese ? "没有固定上课日" : "No fixed day"
        }
    }

    static func of(_ program: Program) -> ProgramListGroup {
        if let day = program.recurringDays.first { return .day(day) }
        return SessionPrivacy.isPrivate(program) ? .privateLessons : .noFixedDay
    }
}


extension SessionEvent {
    /// The coach wrote something in this class's notes — not only the app's own
    /// markers (skipped, auto-closed, plan moved, make-up).
    var hasCoachNotes: Bool {
        if !(coachNotes ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        let markers = ["Skipped:", SessionLifecycle.autoCloseMarkerPrefix.trimmingCharacters(in: .whitespaces),
                       SessionPlanShift.movedMarker, SessionPlanShift.makeUpPrefix.trimmingCharacters(in: .whitespaces)]
        return (notes ?? "").split(whereSeparator: \.isNewline).contains { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            return !line.isEmpty && !markers.contains { line.hasPrefix($0) }
        }
    }
}
