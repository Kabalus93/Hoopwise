import SwiftUI

// TODAY (SPEC.md §4.1, Journal + Calendar's day; LEDGER HOM-*): one calm
// column, at most 760 pt, centred — NOW / NEXT (the live or next session, its
// countdown, the roll call's progress, Open ⏎), NEEDS YOU (the attention
// engine's rules with their one action; Snooze / Dismiss in the menu — the
// Mac always had them), REMINDERS (Things-style, quick add with @ tags),
// TODAY'S ATHLETES (the next session's roster) and pinned teams. The
// inspector (⌥⌘I) shows the selected athlete or session.

enum TodaySelection: Hashable {
    case session(UUID)
    case athlete(UUID)
}

struct TodayPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let model: WindowModel
    @State private var selection: TodaySelection?
    @State private var attention: [AttentionEngine.Item] = []
    @SceneStorage("today.inspector") private var inspectorShown = true

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// The session on now, else the next to start today or later.
    private var focus: SessionEvent? {
        let now = Date()
        let live = data.scoped.sessionEvents.filter { $0.startTime <= now && $0.endTime > now && !SessionLifecycle.didNotHappen($0) }
        if let current = live.min(by: { $0.startTime < $1.startTime }) { return current }
        return data.scoped.sessionEvents
            .filter { $0.startTime > now && !SessionLifecycle.didNotHappen($0) }
            .min { $0.startTime < $1.startTime }
    }

    private var todaysSessions: [SessionEvent] {
        let cal = Calendar.current
        return data.scoped.sessionEvents
            .filter { cal.isDateInToday($0.startTime) }
            .sorted { $0.startTime < $1.startTime }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if let focus { NowNextCard(session: focus, selection: $selection, open: open) }
                if todaysSessions.count > 1 || (todaysSessions.count == 1 && todaysSessions.first?.id != focus?.id) {
                    todaySchedule
                }
                NeedsYouSection(items: attention, selection: $selection, open: open, showAthlete: { model.showAthlete($0) },
                                refresh: reloadAttention)
                TodayRemindersSection(selection: $selection)
                if let focus { TodaysAthletesSection(session: focus, selection: $selection, showAthlete: { model.showAthlete($0) }) }
                TodayPlaySection(open: { model.show(.play($0)) })
                PinnedTeamsSection()
            }
            .padding(.horizontal, 24).padding(.vertical, 20)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .inspector(isPresented: $inspectorShown) {
            TodayInspector(selection: selection, open: open, showAthlete: { model.showAthlete($0) })
                .inspectorColumnWidth(min: 260, ideal: 300, max: 380)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { inspectorShown.toggle() } label: { Label(tr("Inspector", "检查器"), systemImage: "sidebar.trailing") }
                    .help(tr("Show / Hide Inspector", "显示 / 隐藏检查器") + "  ⌥⌘I")
            }
        }
        .task(id: attentionKey) { reloadAttention() }
        .onKeyPress(.return) {
            guard case .session(let id) = selection else { return .ignored }
            open(id)
            return .handled
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(greeting).font(.mac(.largeTitle))
            Text(Date().shown(.dateTime.weekday(.wide).day().month(.wide).year()))
                .foregroundStyle(.secondary)
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = data.coach.name.split(separator: " ").first.map(String.init) ?? ""
        let base: String = switch hour {
        case 5..<12: tr("Good morning", "早上好")
        case 12..<18: tr("Good afternoon", "下午好")
        default: tr("Good evening", "晚上好")
        }
        return name.isEmpty ? base : (zh ? "\(name)，\(base)" : "\(base), \(name)")
    }

    private var todaySchedule: some View {
        VStack(alignment: .leading, spacing: 8) {
            TodayHeading(tr("Today's Sessions", "今天的课程"))
            ForEach(todaysSessions) { s in
                Button { selection = .session(s.id) } label: {
                    HStack(spacing: 10) {
                        Text(s.startTime.shown(date: .omitted, time: .shortened)).monospacedDigit()
                            .foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
                        Text(s.title).strikethrough(SessionLifecycle.didNotHappen(s))
                        Spacer()
                        Text(s.status.title).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5).padding(.horizontal, 8)
                    .background(selection == .session(s.id) ? Color.accentColor.opacity(0.15) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture(count: 2).onEnded { open(s.id) })
                .contextMenu {
                    Button(tr("Open", "打开")) { open(s.id) }
                    Button(tr("Open in New Window", "在新窗口中打开")) { openWindow(value: MacRoute.session(s.id)) }
                }
            }
        }
    }

    private func open(_ id: UUID) { model.go(.route(.session(id))) }

    /// What the attention rules read changed (sessions, marks, reminders).
    private var attentionKey: String {
        let marks = data.sessionEvents.reduce(0) { $0 + $1.actualAttendeeIds.count + $1.excusedAbsences.count + $1.unexcusedAbsences.count }
        let latest = data.sessionEvents.map(\.updatedAt).max()?.timeIntervalSince1970 ?? 0
        return "\(data.sessionEvents.count)|\(marks)|\(latest)|\(data.reminders.count)|\(data.reminders.filter(\.isCompleted).count)|\(data.contracts.count)"
    }

    private func reloadAttention() { attention = AttentionEngine.items(dataManager: data) }
}

struct TodayHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Now / Next

private struct NowNextCard: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let session: SessionEvent
    @Binding var selection: TodaySelection?
    let open: (UUID) -> Void

    var body: some View {
        let expected = AttendanceMath.expectedIds(of: session, programs: data.programs)
        let marked = expected.filter { session.attendanceMark(for: $0) != .unmarked }.count
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let live = session.startTime <= now && session.endTime > now
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TodayHeading(live ? tr("Now", "进行中") : tr("Next", "下一节"))
                    Spacer()
                    Text(countdown(now: now, live: live)).font(.mac(.title2)).monospacedDigit()
                        .foregroundStyle(live ? Color.green : Color.secondary)
                        .accessibilityIdentifier("today.countdown")
                }
                Text(session.title).font(.mac(.title))
                HStack(spacing: 12) {
                    Label("\(session.startTime.shown(.dateTime.weekday(.abbreviated).hour().minute())) – \(session.endTime.shown(date: .omitted, time: .shortened))",
                          systemImage: "clock")
                    if let venue = session.location, !venue.isEmpty { Label(venue, systemImage: "mappin.and.ellipse") }
                }
                .foregroundStyle(.secondary)
                HStack {
                    if !expected.isEmpty {
                        ProgressView(value: Double(marked), total: Double(expected.count)).frame(minWidth: 40, maxWidth: 160)
                        Text(tr("\(marked) of \(expected.count) marked", "已记录 \(marked)/\(expected.count)"))
                            .monospacedDigit().foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    }
                    Spacer()
                    Button(tr("Open", "打开")) { open(session.id) }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("today.open")
                }
            }
        }
        .padding(16)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture { selection = .session(session.id) }
        .contextMenu {
            Button(tr("Open", "打开")) { open(session.id) }
            Button(tr("Open in New Window", "在新窗口中打开")) { openWindow(value: MacRoute.session(session.id)) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.now")
    }

    private func countdown(now: Date, live: Bool) -> String {
        let target = live ? session.endTime : session.startTime
        let seconds = max(0, Int(target.timeIntervalSince(now)))
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        let clock = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        if live { return tr("\(clock) left", "还剩 \(clock)") }
        if seconds > 12 * 3600 {
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            return AttentionEngine.readableDay(session.startTime, chinese: zh)
        }
        return tr("in \(clock)", "\(clock) 后开始")
    }
}

// MARK: - Needs you

private struct NeedsYouSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let items: [AttentionEngine.Item]
    @Binding var selection: TodaySelection?
    let open: (UUID) -> Void
    let showAthlete: (UUID) -> Void
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TodayHeading(tr("Needs You", "需要你处理"))
            if items.isEmpty {
                Label(tr("Nothing needs you right now.", "现在没有需要处理的事。"), systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("today.attention.empty")
            } else {
                ForEach(items) { item in row(item) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.attention")
    }

    private func row(_ item: AttentionEngine.Item) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(item.urgency >= 2 ? Color.red : Color.orange).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text(item.subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            action(item)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if let id = item.sessionId { selection = .session(id) } else if let id = item.studentId { selection = .athlete(id) }
        }
        .contextMenu {
            // Close-out (attendance not taken on a session that ended): through
            // the state machine, as the iPhone's swipe — each one undo step.
            if item.kind == .rollCallRecovery, let id = item.sessionId,
               let session = data.sessionEvents.first(where: { $0.id == id }) {
                if session.status == .scheduled || session.status == .inProgress {
                    Button(tr("Mark Completed", "标记为已完成")) {
                        guard data.completeSession(id: id) else { return }
                        undoManager?.registerUndo(withTarget: data) { dm in dm.reopenSession(id: id) }
                        undoManager?.setActionName(tr("Mark Completed", "标记为已完成"))
                        refresh()
                    }
                }
                if SessionLifecycle.isAllowed(.skip(.other), from: session.status) {
                    Button(tr("Didn't Happen — Skip", "没有上 — 跳过")) {
                        guard data.skipSession(id: id, reason: .other) else { return }
                        undoManager?.registerUndo(withTarget: data) { dm in dm.reopenSession(id: id) }
                        undoManager?.setActionName(tr("Skip Session", "跳过课程"))
                        refresh()
                    }
                }
                Divider()
            }
            Button(tr("Snooze Until Tomorrow", "推迟到明天")) {
                AttentionEngine.snooze(item.key, until: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date())
                refresh()
            }
            Button(tr("Snooze for a Week", "推迟一周")) {
                AttentionEngine.snooze(item.key, until: Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date())
                refresh()
            }
            Divider()
            Button(tr("Dismiss", "忽略")) { AttentionEngine.dismiss(item.key); refresh() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.attention.row")
    }

    /// The row's one action, where its place is built.
    @ViewBuilder
    private func action(_ item: AttentionEngine.Item) -> some View {
        switch item.kind {
        case .reminderDue:
            if let id = item.reminderId, let r = data.reminders.first(where: { $0.id == id }) {
                Button(tr("Done", "完成")) {
                    data.toggleReminderCompletion(r)
                    undoManager?.registerUndo(withTarget: data) { dm in
                        if let now = dm.reminders.first(where: { $0.id == id }) { dm.toggleReminderCompletion(now) }
                    }
                    refresh()
                }
                .controlSize(.small)
            }
        case .rollCallRecovery, .planNeeded:
            if let id = item.sessionId { Button(tr("Take Roll Call", "点名")) { open(id) }.controlSize(.small) }
        case .renewalWindow, .followUp, .reengage, .newStudent:
            if let id = item.studentId { Button(tr("Open Athlete", "打开学员")) { showAthlete(id) }.controlSize(.small) }
        case .nextCycle:
            EmptyView()
        }
    }
}

// MARK: - Reminders

private struct TodayRemindersSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Binding var selection: TodaySelection?
    @State private var text = ""
    @State private var tagged: Set<UUID> = []
    @State private var editing: Reminder?
    @FocusState private var fieldFocused: Bool

    private var open: [Reminder] {
        data.scoped.reminders.filter { !$0.isCompleted }.sorted { $0.dueDate < $1.dueDate }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TodayHeading(tr("Reminders", "提醒"))
            ForEach(open.prefix(20)) { row($0) }
            if open.isEmpty {
                Text(tr("No open reminders.", "没有待办提醒。")).foregroundStyle(.secondary)
            }
            TextField(tr("Add a reminder", "添加提醒"), text: $text,
                      prompt: Text(tr("New reminder — due tomorrow 9:00; @ tags an athlete", "新提醒——明天 9:00 到期；用 @ 标记学员")))
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(add)
                .accessibilityIdentifier("today.reminders.add")
            if let query = ReminderMentions.activeQuery(in: text) {
                let matches = ReminderMentions.matches(query, in: data.scoped.students)
                if !matches.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { s in
                            Button {
                                text = ReminderMentions.inserting(s.primaryDisplayName, into: text)
                                tagged.insert(s.id)
                                fieldFocused = true
                            } label: {
                                HStack(spacing: 8) {
                                    AthleteAvatar(student: s, size: 20)
                                    Text(s.primaryDisplayName)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4).padding(.horizontal, 8)
                        }
                    }
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .sheet(item: $editing) { r in ReminderEditor(reminder: r, athletes: data.scoped.students).environmentObject(data) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.reminders")
    }

    private func row(_ r: Reminder) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { toggle(r) } label: {
                Image(systemName: "circle").font(.system(size: 16)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Mark done", "标为完成"))
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title)
                HStack(spacing: 6) {
                    Text(AttentionEngine.readableDay(r.dueDate, chinese: LocalizationManager.shared.currentLanguage == .chinese))
                        .foregroundStyle(r.dueDate < Date() ? Color.red : Color.secondary)
                    let names = data.reminderAthleteNames(r)
                    if !names.isEmpty { Text("· " + names.joined(separator: ", ")).foregroundStyle(.secondary) }
                    if let source = data.reminderSource(r) { Text("· " + source).foregroundStyle(.tertiary) }
                }
                .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { if let id = r.taggedStudentIds.first { selection = .athlete(id) } }
        .onTapGesture(count: 2) { editing = r }
        .contextMenu {
            Button(tr("Edit…", "编辑…")) { editing = r }
            Button(tr("Mark Done", "标为完成")) { toggle(r) }
            Divider()
            Button(tr("Delete", "删除"), role: .destructive) {
                data.deleteReminder(r)
                undoManager?.registerUndo(withTarget: data) { dm in dm.addReminder(r) }
                undoManager?.setActionName(tr("Delete Reminder", "删除提醒"))
            }
        }
    }

    private func toggle(_ r: Reminder) {
        data.toggleReminderCompletion(r)
        undoManager?.registerUndo(withTarget: data) { dm in
            if let now = dm.reminders.first(where: { $0.id == r.id }) { dm.toggleReminderCompletion(now) }
        }
        undoManager?.setActionName(tr("Reminder Done", "完成提醒"))
    }

    private func add() {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        let due = cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        let reminder = Reminder(title: title, dueDate: due, taggedStudentIds: Array(tagged))
        data.addReminder(reminder)
        undoManager?.registerUndo(withTarget: data) { dm in dm.deleteReminder(reminder) }
        undoManager?.setActionName(tr("Add Reminder", "添加提醒"))
        text = ""; tagged = []
        fieldFocused = true
    }
}

// MARK: - Today's athletes

private struct TodaysAthletesSection: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    @Binding var selection: TodaySelection?
    let showAthlete: (UUID) -> Void

    var body: some View {
        let ids = AttendanceMath.expectedIds(of: session, programs: data.programs)
        let athletes = data.students.filter { ids.contains($0.id) }.sorted { $0.primaryDisplayName < $1.primaryDisplayName }
        if !athletes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // The session in the card above, which may be tomorrow's or later.
                let today = Calendar.current.isDateInToday(session.startTime)
                TodayHeading(today ? tr("Today's Athletes · \(athletes.count)", "今天的学员 · \(athletes.count)")
                                   : tr("Next Session's Athletes · \(athletes.count)", "下节课的学员 · \(athletes.count)"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], alignment: .leading, spacing: 10) {
                    ForEach(athletes) { s in
                        VStack(spacing: 4) {
                            AthleteAvatar(student: s, program: session.programId, size: 44)
                                .overlay(alignment: .topTrailing) {
                                    if data.medicalNote(for: s.id) != nil {
                                        Image(systemName: "cross.case.fill").font(.system(size: 9)).foregroundStyle(.red)
                                    }
                                }
                            Text(givenName(s)).font(.caption).lineLimit(1)
                            // LEDGER HOM-025: the iPhone's "Birthday 🎂" reason chip.
                            if hasBirthdayToday(s) {
                                Text(tr("Birthday 🎂", "今天生日 🎂")).font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.pink.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.pink)
                                    .accessibilityIdentifier("today.cluster.birthday")
                            }
                        }
                        .padding(4)
                        .background(selection == .athlete(s.id) ? Color.accentColor.opacity(0.18) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { showAthlete(s.id) }
                        .onTapGesture { selection = .athlete(s.id) }
                        .contextMenu { Button(tr("Open Athlete", "打开学员")) { showAthlete(s.id) } }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("today.cluster.athlete")
                    }
                }
            }
        }
    }
}

/// A birthday today (the iPhone's hero rule, LEDGER HOM-025). A birthdate of
/// 1 September on an athlete with a school grade is the grade's estimate
/// (Student.setSchoolGrade writes it), not a birthday, and is left out.
func hasBirthdayToday(_ s: Student, now: Date = Date(), calendar: Calendar = .current) -> Bool {
    guard let dob = s.birthdate else { return false }
    let month = calendar.component(.month, from: dob), day = calendar.component(.day, from: dob)
    if s.schoolGrade != nil, month == 9, day == 1 { return false }
    return month == calendar.component(.month, from: now) && day == calendar.component(.day, from: now)
}

/// The name a coach calls them by: the Chinese name in Chinese; the given
/// name otherwise (a pinyin name runs family name first).
private func givenName(_ s: Student) -> String {
    if LocalizationManager.shared.currentLanguage == .chinese { return s.primaryName(chinese: true) }
    let words = s.name.split(separator: " ").map(String.init)
    let hasChinese = !(s.chineseName ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    if hasChinese, words.count > 1 { return words.dropFirst().joined(separator: " ") }
    return words.first ?? s.name
}

// MARK: - Pinned teams

private struct PinnedTeamsSection: View {
    @EnvironmentObject private var data: DataManager
    @State private var pinned: [UUID] = HomePins.teamIds

    var body: some View {
        let teams = pinned.compactMap { id in data.scoped.teams.first { $0.id == id } }
        if !teams.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                TodayHeading(tr("Pinned Teams", "置顶球队"))
                ForEach(teams) { team in
                    HStack(spacing: 12) {
                        Circle().fill(Color(hex: team.colorHex)).frame(width: 14, height: 14)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(team.name).font(.headline)
                            Text(next(team)).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(tr("\(team.playerIds.count) players", "\(team.playerIds.count) 名球员")).foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(hex: team.colorHex).opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    .contextMenu {
                        Button(tr("Unpin from Today", "从今天移除")) { HomePins.toggle(team.id); pinned = HomePins.teamIds }
                    }
                }
            }
        }
    }

    private func next(_ team: Team) -> String {
        let now = Date()
        guard let s = data.sessionEvents
            .filter({ $0.curriculum.teamId == team.id && $0.startTime > now && !SessionLifecycle.didNotHappen($0) })
            .min(by: { $0.startTime < $1.startTime }) else { return tr("Nothing scheduled", "没有安排") }
        return "\(s.title) · \(s.startTime.shown(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))"
    }
}

// MARK: - Inspector

private struct TodayInspector: View {
    @EnvironmentObject private var data: DataManager
    let selection: TodaySelection?
    let open: (UUID) -> Void
    let showAthlete: (UUID) -> Void

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch selection {
                case .session(let id):
                    if let s = data.sessionEvents.first(where: { $0.id == id }) { session(s) }
                case .athlete(let id):
                    if let a = data.students.first(where: { $0.id == id }) { athlete(a) }
                case nil:
                    ContentUnavailableView(tr("Nothing Selected", "未选择"), systemImage: "sidebar.trailing",
                                           description: Text(tr("Select a session or an athlete to see it here.", "选择一节课或一名学员，在这里查看。")))
                        .padding(.top, 80)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("today.inspector")
    }

    private func session(_ s: SessionEvent) -> some View {
        let expected = AttendanceMath.expectedIds(of: s, programs: data.programs)
        let present = expected.filter { s.attendanceMark(for: $0) == .present }.count
        return VStack(alignment: .leading, spacing: 10) {
            Text(s.title).font(.mac(.title2))
            Text(s.startTime.shown(.dateTime.weekday(.wide).day().month().hour().minute()))
                .foregroundStyle(.secondary)
            if let venue = s.location, !venue.isEmpty { Label(venue, systemImage: "mappin.and.ellipse") }
            Label(s.status.title, systemImage: "circle.dashed")
            Label(tr("\(present) present of \(expected.count)", "到场 \(present)/\(expected.count)"), systemImage: "person.2")
            let plan = s.curriculum.warmupDrillIds.count + s.curriculum.skillDrillIds.count
            Label(plan == 0 ? tr("No plan yet", "还没有计划") : tr("\(plan) drills planned", "计划了 \(plan) 个练习"), systemImage: "list.bullet")
            Button(tr("Open Session", "打开课程")) { open(s.id) }
        }
    }

    private func athlete(_ a: Student) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AthleteAvatar(student: a, size: 64)
            Text(a.primaryDisplayName).font(.mac(.title2))
            if let second = a.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
            if let note = data.medicalNote(for: a.id) {
                Label(note, systemImage: "cross.case.fill").foregroundStyle(.red)
            }
            if let tier = data.skillTier(for: a.id) {
                HStack { Circle().fill(Color(hex: tier.hex)).frame(width: 8, height: 8); Text(tier.title(chinese: zh)) }
            }
            if let line = data.headlineLine(for: a.id) {
                Text(line.headline(chinese: zh)).foregroundStyle(line.needsRenewal ? Color.orange : Color.secondary)
            }
            let focus = data.athleteFocus(a.id)
            if !focus.isEmpty {
                Label(focus.map { $0.title(chinese: zh) }.joined(separator: ", "), systemImage: "scope").foregroundStyle(.orange)
            }
            Button(tr("Open Athlete", "打开学员")) { showAthlete(a.id) }
        }
    }
}
