import SwiftUI

// CALENDAR (SPEC.md §4.2, Calendar.app's model; LEDGER CAL-*): Day · Week ·
// Month in the toolbar with ‹ Today ›; a left pane with the mini-month and the
// classes as checkboxes; sessions drawn in their class colour (a strike when
// they did not happen). Click selects (the inspector shows it), ⌘-click adds,
// ⇧-click takes a range; click and hold on empty space then drag draws a
// marquee; double-click opens, drag moves a session in Day and Week, its
// lower edge changes the length; double-click an empty day or hour starts a
// new session there. Skip marks the selection as not happening; Delete
// removes it. Both ask first, as the session page does.

enum CalendarScale: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: tr("Day", "日")
        case .week: tr("Week", "周")
        case .month: tr("Month", "月")
        }
    }
}

struct CalendarPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.undoManager) private var undoManager
    let model: WindowModel

    @SceneStorage("calendar.scale") private var scaleRaw = CalendarScale.week.rawValue
    @SceneStorage("calendar.inspector") private var inspectorShown = false
    @AppStorage("mac.calendar.hiddenClasses") private var hiddenRaw = ""
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var selection = CalendarSessionSelection.State.empty
    @State private var newSessionAt: NewSessionRequest?
    @State private var deleting: [SessionEvent] = []
    @State private var deletingSeries: SessionEvent?
    @State private var skipping = false
    @State private var leftoverNotice: String?

    private var scale: CalendarScale { CalendarScale(rawValue: scaleRaw) ?? .week }
    private var hidden: Set<String> { Set(hiddenRaw.split(separator: ",").map(String.init)) }
    private let cal = Calendar.current

    /// Sessions of the organization shown, minus hidden classes / kinds.
    private var sessions: [SessionEvent] {
        data.scoped.sessionEvents.filter { !hidden.contains(filterKey(for: $0)) }
    }

    /// Sessions on the days the current scale shows, in start-time order —
    /// the order ⇧-click ranges and ⌘A follow.
    private var orderedIds: [UUID] {
        let visible: [SessionEvent]
        switch scale {
        case .day:
            visible = sessions.filter { cal.isDate($0.startTime, inSameDayAs: day) }
        case .week:
            visible = sessions.filter { s in weekDays.contains { cal.isDate(s.startTime, inSameDayAs: $0) } }
        case .month:
            let month = cal.dateInterval(of: .month, for: day)
            let first = month.flatMap { cal.dateInterval(of: .weekOfYear, for: $0.start)?.start } ?? day
            let last = cal.date(byAdding: .day, value: 42, to: first) ?? day
            visible = sessions.filter { $0.startTime >= first && $0.startTime < last }
        }
        return visible.sorted {
            $0.startTime < $1.startTime || ($0.startTime == $1.startTime && $0.title < $1.title)
        }.map(\.id)
    }

    private var selectedSessions: [SessionEvent] {
        selection.ids.compactMap { id in data.sessionEvents.first { $0.id == id } }
            .sorted { $0.startTime < $1.startTime || ($0.startTime == $1.startTime && $0.title < $1.title) }
    }

    private var skippableSelected: [SessionEvent] {
        selectedSessions.filter { CalendarBulkSessionActions.canSkip($0) }
    }

    var body: some View {
        HStack(spacing: 0) {
            CalendarSidebar(day: $day, hidden: Binding(get: { hidden }, set: { hiddenRaw = $0.sorted().joined(separator: ",") }))
                .frame(width: 210)
            Divider()
            Group {
                switch scale {
                case .month:
                    MonthGrid(day: $day, sessions: sessions, selected: selection.ids,
                              click: click, rightClick: adoptRightClick, clear: { selection = .empty },
                              marquee: applyMarquee,
                              open: open, newSession: { newSessionAt = NewSessionRequest(start: defaultStart(on: $0)) },
                              menu: { AnyView(eventMenu($0)) })
                case .week, .day:
                    TimeGrid(days: scale == .day ? [day] : weekDays, sessions: sessions, selected: selection.ids,
                             click: click, rightClick: adoptRightClick, clear: { selection = .empty },
                             marquee: applyMarquee,
                             open: open, move: move, resize: resize,
                             newSession: { newSessionAt = NewSessionRequest(start: $0) },
                             menu: { AnyView(eventMenu($0)) })
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .inspector(isPresented: $inspectorShown) {
            SessionInspector(sessions: selectedSessions, open: open,
                             skip: skippableSelected.isEmpty ? nil : { skipping = true },
                             delete: selectedSessions.isEmpty ? nil : { deleting = selectedSessions })
                .inspectorColumnWidth(min: 240, ideal: 280, max: 360)
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ControlGroup {
                    Button { step(-1) } label: { Label(tr("Previous", "上一页"), systemImage: "chevron.left").labelStyle(.iconOnly) }.help(tr("Previous (⌘←)", "上一页（⌘←）"))
                    Button(tr("Today", "今天")) { day = cal.startOfDay(for: Date()) }.help(tr("Go to today (⌥⌘T)", "回到今天（⌥⌘T）"))
                    Button { step(1) } label: { Label(tr("Next", "下一页"), systemImage: "chevron.right").labelStyle(.iconOnly) }.help(tr("Next (⌘→)", "下一页（⌘→）"))
                }
            }
            ToolbarItem(placement: .principal) {
                Picker(tr("View", "视图"), selection: $scaleRaw) {
                    ForEach(CalendarScale.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .help(tr("Day ⌥⌘1 · Week ⌥⌘2 · Month ⌥⌘3", "日 ⌥⌘1 · 周 ⌥⌘2 · 月 ⌥⌘3"))
            }
            ToolbarItem(placement: .primaryAction) {
                Button { inspectorShown.toggle() } label: { Label(tr("Inspector", "检查器"), systemImage: "sidebar.right") }
                    .help(tr("Show or hide the selected session's details (⌥⌘I)", "显示或隐藏所选课程的详情（⌥⌘I）"))
            }
            ToolbarItem(placement: .primaryAction) {
                Button { newSessionAt = NewSessionRequest(start: defaultStart(on: day)) } label: {
                    Label(tr("New Session", "新建课程"), systemImage: "plus")
                }
                .help(tr("New Session (⌘N)", "新建课程（⌘N）"))
            }
            if selection.ids.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Button { skipping = true } label: {
                        Label(tr("Skip Sessions…", "跳过课程…"), systemImage: "forward")
                    }
                    .disabled(skippableSelected.isEmpty)
                    .help(tr("Mark the selected sessions as not happening", "把所选课程标为没有上"))
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(role: .destructive) { deleting = selectedSessions } label: {
                        Label(tr("Delete Sessions…", "删除课程…"), systemImage: "trash")
                    }
                    .help(tr("Delete the selected sessions", "删除所选课程"))
                }
            }
        }
        .background {
            Button("") { selection = CalendarSessionSelection.selectAll(orderedIds) }
                .keyboardShortcut("a", modifiers: .command)
                .opacity(0).frame(width: 0, height: 0)
                .disabled(orderedIds.isEmpty)
            Button("") { if !selectedSessions.isEmpty { deleting = selectedSessions } }
                .keyboardShortcut(.delete, modifiers: .command)
                .opacity(0).frame(width: 0, height: 0)
                .disabled(selectedSessions.isEmpty)
        }
        .focusedSceneValue(\.calendarCommands, CalendarCommands(
            setScale: { scaleRaw = $0.rawValue },
            today: { day = cal.startOfDay(for: Date()) },
            step: step,
            newSession: { newSessionAt = NewSessionRequest(start: defaultStart(on: day)) }))
        .onAppear {
            takePendingNewSession()
            #if DEBUG
            if let raw = ProcessInfo.processInfo.environment["HOOPWISE_MAC_CAL_SCALE"], CalendarScale(rawValue: raw) != nil { scaleRaw = raw }
            #endif
        }
        .onChange(of: model.pendingNewSession) { _, _ in takePendingNewSession() }
        .sheet(item: $newSessionAt) { request in
            NewSessionSheet(start: request.start) { id in
                selection = CalendarSessionSelection.State(ids: [id], anchor: id)
            }.environmentObject(data)
        }
        .sheet(isPresented: $skipping) {
            SkipSessionSheet(count: max(1, skippableSelected.count)) { reason in
                applySkip(reason)
            }
        }
        .alert(tr("Some sessions were left out", "有些课程没有处理"),
               isPresented: Binding(get: { leftoverNotice != nil }, set: { if !$0 { leftoverNotice = nil } })) {
            Button(tr("OK", "好"), role: .cancel) { leftoverNotice = nil }
        } message: {
            Text(leftoverNotice ?? "")
        }
        .confirmationDialog(deleting.count > 1
                            ? tr("Delete these \(deleting.count) sessions?", "删除这 \(deleting.count) 节课？")
                            : tr("Delete this session?", "删除这节课？"),
                            isPresented: Binding(get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } }),
                            titleVisibility: .visible) {
            Button(deleting.count > 1 ? tr("Delete Sessions", "删除课程") : tr("Delete Session", "删除课程"),
                   role: .destructive) { applyDelete() }
        } message: {
            Text(deleting.count > 1
                 ? tr("Their attendance, games and notes go with them. Sessions they used are returned to their balances. This can't be undone.",
                      "它们的考勤、比赛和笔记会一并删除，用掉的课时会退回。此操作无法撤销。")
                 : tr("Its attendance, games and notes go with it. Sessions it used are returned to their balances. This can't be undone.",
                      "它的考勤、比赛和笔记会一并删除，用掉的课时会退回。此操作无法撤销。"))
        }
        .confirmationDialog(deletingSeries.map { s in
                                let n = data.upcomingInSeries(of: s).count
                                return tr("Delete the \(n) upcoming sessions of this series?", "删除这组里还没上的 \(n) 节课？")
                            } ?? "",
                            isPresented: Binding(get: { deletingSeries != nil }, set: { if !$0 { deletingSeries = nil } }),
                            titleVisibility: .visible, presenting: deletingSeries) { s in
            Button(tr("Delete", "删除"), role: .destructive) { data.deleteRecurringSeries(of: s) }
        } message: { _ in
            Text(tr("Sessions already held stay as they are. The upcoming ones go with their plans. This cannot be undone.",
                    "已经上过的课保留不动。还没上的课连同它们的计划一起删除，无法撤销。"))
        }
    }

    private func takePendingNewSession() {
        guard model.pendingNewSession else { return }
        model.pendingNewSession = false
        newSessionAt = NewSessionRequest(start: defaultStart(on: day))
    }

    // MARK: Days

    private var weekDays: [Date] {
        let start = cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var title: String {
        switch scale {
        case .day: day.shown(.dateTime.weekday(.wide).day().month(.wide).year())
        case .week: weekDays.first.map { $0.shown(.dateTime.month(.wide).year()) } ?? ""
        case .month: day.shown(.dateTime.month(.wide).year())
        }
    }

    private func step(_ n: Int) {
        let unit: Calendar.Component = scale == .day ? .day : scale == .week ? .weekOfYear : .month
        day = cal.date(byAdding: unit, value: n, to: day) ?? day
    }

    private func defaultStart(on day: Date) -> Date {
        cal.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
    }

    private func open(_ id: UUID, newWindow: Bool) {
        if newWindow { openWindow(value: MacRoute.session(id)) } else { model.go(.route(.session(id))) }
    }

    private func click(_ id: UUID) {
        let flags = NSEvent.modifierFlags
        selection = CalendarSessionSelection.click(id, state: selection, ordered: orderedIds,
                                                   command: flags.contains(.command),
                                                   shift: flags.contains(.shift))
    }

    private func adoptRightClick(_ id: UUID) {
        selection = CalendarSessionSelection.rightClick(id, state: selection)
    }

    /// Live marquee: `base` is the selection when the hold began. ⌘ or ⇧
    /// at that moment adds; otherwise the rectangle replaces the selection.
    private func applyMarquee(_ hit: Set<UUID>, base: CalendarSessionSelection.State, adding: Bool) {
        selection = CalendarSessionSelection.marquee(hit, state: base, adding: adding, ordered: orderedIds)
    }

    /// Skip is the action that marks a session as not happening. Those that
    /// already did not happen are named and left as they are.
    private func applySkip(_ reason: SkipReason) {
        let found = selectedSessions
        let missing = CalendarBulkSessionActions.missing(selected: selection.ids, found: found)
        guard !found.isEmpty || !missing.isEmpty else { return }
        let split = CalendarBulkSessionActions.partitionSkip(found)
        var skipped: [UUID] = []
        var failed: [SessionEvent] = []
        undoManager?.beginUndoGrouping()
        for id in split.apply {
            if data.skipSession(id: id, reason: reason) {
                skipped.append(id)
            } else if let session = found.first(where: { $0.id == id }) {
                failed.append(session)
            }
        }
        for id in skipped {
            undoManager?.registerUndo(withTarget: data) { dm in dm.reopenSession(id: id) }
        }
        undoManager?.endUndoGrouping()
        if !skipped.isEmpty {
            undoManager?.setActionName(skipped.count > 1 ? tr("Skip Sessions", "跳过课程") : tr("Skip Session", "跳过课程"))
        }
        leftoverNotice = leftoverText(
            action: tr("skipped", "跳过"),
            leftOut: split.leftOut.compactMap { id in found.first { $0.id == id } } + failed,
            missing: missing.count,
            reason: { session in
                SessionLifecycle.didNotHappen(session)
                    ? tr("already marked as not happening", "已经标为没有上")
                    : tr("could not be skipped", "无法跳过")
            })
        selection.ids.subtract(skipped)
        if selection.ids.isEmpty { selection.anchor = nil }
    }

    private func applyDelete() {
        let targets = deleting
        deleting = []
        let found = targets.compactMap { session in data.sessionEvents.first { $0.id == session.id } }
        let missing = CalendarBulkSessionActions.missing(selected: Set(targets.map(\.id)), found: found)
        var gone: [UUID] = []
        var failed: [SessionEvent] = []
        for session in found {
            data.deleteSessionEvent(session)
            if data.sessionEvents.contains(where: { $0.id == session.id }) {
                failed.append(session)
            } else {
                gone.append(session.id)
            }
        }
        leftoverNotice = leftoverText(
            action: tr("deleted", "删除"),
            leftOut: failed,
            missing: missing.count,
            reason: { _ in tr("could not be deleted", "无法删除") })
        selection.ids.subtract(gone)
        if selection.ids.isEmpty { selection.anchor = nil }
    }

    private func leftoverText(action: String, leftOut: [SessionEvent], missing: Int,
                              reason: (SessionEvent) -> String) -> String? {
        guard !leftOut.isEmpty || missing > 0 else { return nil }
        var lines: [String] = []
        if !leftOut.isEmpty {
            lines.append(tr("These sessions were not \(action):", "这些课程没有\(action)："))
            for session in leftOut {
                let when = session.startTime.shown(date: .abbreviated, time: .shortened)
                lines.append("· \(session.title) · \(when) — \(reason(session))")
            }
        }
        if missing > 0 {
            lines.append(tr("\(missing) selected session(s) were no longer on the calendar.",
                            "有 \(missing) 节所选课程已不在日历上。"))
        }
        return lines.joined(separator: "\n")
    }

    /// The checkbox a session falls under in the left pane.
    private func filterKey(for s: SessionEvent) -> String {
        if let p = s.programId { return p.uuidString }
        switch s.sessionType {
        case .teamPractice: return "team"
        case .game: return "game"
        default: return "oneoff"
        }
    }

    // MARK: Moving (Day / Week)

    /// Drag: the session moves to `start`, its length kept. One undo step.
    private func move(_ id: UUID, to start: Date) {
        guard var s = data.sessionEvents.first(where: { $0.id == id }), s.startTime != start else { return }
        let before = (s.startTime, s.endTime, s.date)
        let length = s.endTime.timeIntervalSince(s.startTime)
        s.startTime = start; s.date = start; s.endTime = start.addingTimeInterval(length)
        data.updateSessionEvent(s, keepLiveFields: true)
        registerTimesUndo(id, before, tr("Move Session", "移动课程"))
    }

    /// Lower edge: a new end (at least 15 minutes after the start).
    private func resize(_ id: UUID, to end: Date) {
        guard var s = data.sessionEvents.first(where: { $0.id == id }) else { return }
        let newEnd = max(end, s.startTime.addingTimeInterval(15 * 60))
        guard newEnd != s.endTime else { return }
        let before = (s.startTime, s.endTime, s.date)
        s.endTime = newEnd
        data.updateSessionEvent(s, keepLiveFields: true)
        registerTimesUndo(id, before, tr("Change Length", "修改时长"))
    }

    private func registerTimesUndo(_ id: UUID, _ before: (Date, Date, Date), _ name: String) {
        undoManager?.registerUndo(withTarget: data) { dm in
            guard var now = dm.sessionEvents.first(where: { $0.id == id }) else { return }
            now.startTime = before.0; now.endTime = before.1; now.date = before.2
            dm.updateSessionEvent(now, keepLiveFields: true)
        }
        undoManager?.setActionName(name)
    }

    @ViewBuilder
    private func eventMenu(_ s: SessionEvent) -> some View {
        let many = selection.ids.count > 1 && selection.ids.contains(s.id)
        if many {
            Button(tr("Skip \(selection.ids.count) Sessions…", "跳过 \(selection.ids.count) 节课…")) { skipping = true }
                .disabled(skippableSelected.isEmpty)
            Divider()
            Button(tr("Delete \(selection.ids.count) Sessions…", "删除 \(selection.ids.count) 节课…"), role: .destructive) {
                deleting = selectedSessions
            }
        } else {
            Button(tr("Open", "打开")) { open(s.id, newWindow: false) }
            Button(tr("Open in New Window", "在新窗口中打开")) { open(s.id, newWindow: true) }
            Divider()
            Button(tr("Copy Details", "拷贝详情")) {
                let text = "\(s.title)\n\(s.startTime.shown(date: .complete, time: .shortened)) – \(s.endTime.shown(date: .omitted, time: .shortened))"
                    + (s.location.map { "\n\($0)" } ?? "")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            Divider()
            if CalendarBulkSessionActions.canSkip(s) {
                Button(s.status == .completed ? tr("Didn't Happen — Skip…", "没有上 — 跳过…") : tr("Skip Session…", "跳过课程…")) {
                    skipping = true
                }
            }
            Button(tr("Delete Session…", "删除课程…"), role: .destructive) { deleting = [s] }
            // LEDGER CAL-014: what is still ahead of its series, never one already held.
            let ahead = data.upcomingInSeries(of: s).count
            if ahead > 1 {
                Button(tr("Delete Upcoming in Series (\(ahead))…", "删除这组里还没上的（\(ahead)）…"), role: .destructive) { deletingSeries = s }
                    .accessibilityIdentifier("calendar.deleteSeries")
            }
        }
    }
}

struct NewSessionRequest: Identifiable {
    let start: Date
    var id: Date { start }
}

/// Menu bar ▸ View for the calendar.
struct CalendarCommands {
    var setScale: (CalendarScale) -> Void
    var today: () -> Void
    var step: (Int) -> Void
    var newSession: () -> Void
}

extension FocusedValues {
    @Entry var calendarCommands: CalendarCommands?
}

// MARK: - Left pane

private struct CalendarSidebar: View {
    @EnvironmentObject private var data: DataManager
    @Binding var day: Date
    @Binding var hidden: Set<String>

    var body: some View {
        List {
            DatePicker(tr("Day", "日期"), selection: $day, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            Section(tr("Classes", "训练班")) {
                ForEach(data.scoped.programs.filter { $0.status != .archived }.sorted { $0.name < $1.name }) { p in
                    toggle(p.id.uuidString, p.name, Color(hex: p.colorHex))
                }
            }
            Section(tr("Other", "其他")) {
                toggle("team", tr("Team practices", "球队训练"), .teal)
                toggle("game", tr("Games", "比赛"), .orange)
                toggle("oneoff", tr("One-offs", "单次课程"), .gray)
            }
        }
        .listStyle(.sidebar)
    }

    private func toggle(_ key: String, _ title: String, _ color: Color) -> some View {
        Toggle(isOn: Binding(get: { !hidden.contains(key) }, set: { on in if on { hidden.remove(key) } else { hidden.insert(key) } })) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).lineLimit(1)
            }
        }
        .toggleStyle(.checkbox)
    }
}

// MARK: - Month

private struct MonthGrid: View {
    @EnvironmentObject private var data: DataManager
    @Binding var day: Date
    let sessions: [SessionEvent]
    let selected: Set<UUID>
    let click: (UUID) -> Void
    let rightClick: (UUID) -> Void
    let clear: () -> Void
    let marquee: (Set<UUID>, CalendarSessionSelection.State, Bool) -> Void
    let open: (UUID, Bool) -> Void
    let newSession: (Date) -> Void
    let menu: (SessionEvent) -> AnyView
    private let cal = Calendar.current
    @State private var frames: [UUID: CGRect] = [:]

    private var days: [Date] {
        let month = cal.dateInterval(of: .month, for: day)!
        let first = cal.dateInterval(of: .weekOfYear, for: month.start)!.start
        return (0..<42).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }

    var body: some View {
        let byDay = Dictionary(grouping: sessions) { cal.startOfDay(for: $0.startTime) }
        let weekdays = cal.shortWeekdaySymbols
        let offset = cal.firstWeekday - 1
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(weekdays[(i + offset) % 7]).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            Divider()
            GeometryReader { geo in
                let rowHeight = geo.size.height / 6
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { col in
                                let date = days[row * 7 + col]
                                dayCell(date, events: (byDay[date] ?? []).sorted { $0.startTime < $1.startTime }, height: rowHeight)
                            }
                        }
                        Divider()
                    }
                }
                .coordinateSpace(name: CalendarMarquee.space)
                .onPreferenceChange(CalendarSessionFrameKey.self) { frames = $0 }
                .calendarMarquee(frames: frames, selected: selected, apply: marquee)
            }
        }
    }

    private func dayCell(_ date: Date, events: [SessionEvent], height: CGFloat) -> some View {
        let inMonth = cal.isDate(date, equalTo: day, toGranularity: .month)
        let isToday = cal.isDateInToday(date)
        let fits = max(0, Int((height - 26) / 18))
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer()
                Text("\(cal.component(.day, from: date))")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.white : (inMonth ? Color.primary : Color.secondary))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(isToday ? Color.red : Color.clear, in: Capsule())
            }
            ForEach(events.prefix(fits)) { s in
                EventChip(session: s, selected: selected.contains(s.id), compact: true)
                    .calendarSessionFrame(s.id)
                    .onTapGesture(count: 2) { open(s.id, false) }
                    .onTapGesture { click(s.id) }
                    .contextMenu {
                        menu(s).onAppear { rightClick(s.id) }
                    }
            }
            if events.count > fits, fits >= 0 {
                Text(tr("\(events.count - fits) more", "还有 \(events.count - fits) 节")).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(day == date ? Color.accentColor.opacity(0.08) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { newSession(date) }
        .onTapGesture { day = date; clear() }
        .overlay(alignment: .trailing) { Divider() }
    }
}

// MARK: - Day / Week

private struct TimeGrid: View {
    let days: [Date]
    let sessions: [SessionEvent]
    let selected: Set<UUID>
    let click: (UUID) -> Void
    let rightClick: (UUID) -> Void
    let clear: () -> Void
    let marquee: (Set<UUID>, CalendarSessionSelection.State, Bool) -> Void
    let open: (UUID, Bool) -> Void
    let move: (UUID, Date) -> Void
    let resize: (UUID, Date) -> Void
    let newSession: (Date) -> Void
    let menu: (SessionEvent) -> AnyView

    private let cal = Calendar.current
    private let firstHour = 6, lastHour = 23
    private let hourHeight: CGFloat = 52
    @State private var drag: (id: UUID, offset: CGSize)?
    @State private var stretch: (id: UUID, dy: CGFloat)?
    @State private var frames: [UUID: CGRect] = [:]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 52, height: 1)
                ForEach(days, id: \.self) { d in
                    VStack(spacing: 0) {
                        Text(d.shown(.dateTime.weekday(.abbreviated))).font(.caption).foregroundStyle(.secondary)
                        Text("\(cal.component(.day, from: d))")
                            .font(.title3.weight(cal.isDateInToday(d) ? .bold : .regular))
                            .foregroundStyle(cal.isDateInToday(d) ? Color.red : Color.primary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            Divider()
            GeometryReader { outer in
                let width = outer.size.width
                let colWidth = (width - 52) / CGFloat(days.count)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        ZStack(alignment: .topLeading) {
                            hourLines(width: width)
                            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                                Rectangle().fill(Color.clear).contentShape(Rectangle())
                                    .frame(width: colWidth, height: CGFloat(lastHour - firstHour) * hourHeight)
                                    .offset(x: 52 + CGFloat(i) * colWidth)
                                    .onTapGesture { clear() }
                                    .gesture(SpatialTapGesture(count: 2).onEnded { tap in
                                        newSession(time(on: d, y: tap.location.y))
                                    })
                                ForEach(sessions.filter { cal.isDate($0.startTime, inSameDayAs: d) }) { s in
                                    event(s, column: i, colWidth: colWidth)
                                }
                            }
                            if days.contains(where: { cal.isDateInToday($0) }) { nowLine(width: width) }
                        }
                        .frame(width: width, height: CGFloat(lastHour - firstHour) * hourHeight, alignment: .topLeading)
                        .padding(.top, 10)
                        .coordinateSpace(name: CalendarMarquee.space)
                        .onPreferenceChange(CalendarSessionFrameKey.self) { frames = $0 }
                        .calendarMarquee(frames: frames, selected: selected, apply: marquee)
                        .id("grid")
                    }
                    .onAppear { proxy.scrollTo("grid", anchor: UnitPoint(x: 0, y: 0.45)) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func y(_ date: Date) -> CGFloat {
        let c = cal.dateComponents([.hour, .minute], from: date)
        return CGFloat((c.hour ?? 0) - firstHour) * hourHeight + CGFloat(c.minute ?? 0) / 60 * hourHeight
    }

    /// A time on `day` at height `y`, on the quarter hour.
    private func time(on day: Date, y: CGFloat) -> Date {
        let minutes = Int((y / hourHeight * 60 / 15).rounded()) * 15 + firstHour * 60
        return cal.date(byAdding: .minute, value: max(0, minutes), to: cal.startOfDay(for: day)) ?? day
    }

    private func hourLines(width: CGFloat) -> some View {
        ForEach(firstHour..<lastHour, id: \.self) { h in
            HStack(alignment: .top, spacing: 4) {
                Text(String(format: "%02d:00", h)).font(.caption2).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                Rectangle().fill(.separator).frame(height: 0.5)
            }
            .offset(y: CGFloat(h - firstHour) * hourHeight - 6)
        }
    }

    private func nowLine(width: CGFloat) -> some View {
        Rectangle().fill(Color.red).frame(width: width - 52, height: 1.5).offset(x: 52, y: y(Date()))
    }

    private func event(_ s: SessionEvent, column: Int, colWidth: CGFloat) -> some View {
        let top = y(s.startTime)
        let baseHeight = max(22, y(s.endTime) - top)
        let dragging = drag?.id == s.id ? drag?.offset ?? .zero : .zero
        let extra = stretch?.id == s.id ? stretch?.dy ?? 0 : 0
        return EventChip(session: s, selected: selected.contains(s.id), compact: false)
            .frame(width: colWidth - 6, height: max(22, baseHeight + extra), alignment: .topLeading)
            .calendarSessionFrame(s.id)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.clear).frame(height: 6).contentShape(Rectangle())
                    .onHover { inside in if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() } }
                    .gesture(DragGesture().onChanged { g in stretch = (s.id, g.translation.height) }
                        .onEnded { g in
                            stretch = nil
                            resize(s.id, time(on: s.startTime, y: y(s.endTime) + g.translation.height))
                        })
            }
            .offset(x: 52 + CGFloat(column) * colWidth + 3 + dragging.width, y: top + dragging.height)
            .onTapGesture(count: 2) { open(s.id, false) }
            .onTapGesture { click(s.id) }
            .gesture(DragGesture(minimumDistance: 6)
                .onChanged { g in drag = (s.id, g.translation) }
                .onEnded { g in
                    drag = nil
                    let shift = Int((g.translation.width / colWidth).rounded())
                    let newDay = cal.date(byAdding: .day, value: shift, to: s.startTime) ?? s.startTime
                    move(s.id, time(on: newDay, y: top + g.translation.height))
                })
            .contextMenu {
                menu(s).onAppear { rightClick(s.id) }
            }
            .help(tr("Drag to move · drag the lower edge to change the length · double-click to open",
                     "拖动可移动 · 拖动下边缘改时长 · 双击打开"))
    }
}

/// A session as an event: class colour, time, title; struck when it did not happen.
private struct EventChip: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    let selected: Bool
    let compact: Bool

    var body: some View {
        let color = session.programId.flatMap { id in data.programs.first { $0.id == id } }.map { Color(hex: $0.colorHex) } ?? Color.gray
        let gone = SessionLifecycle.didNotHappen(session)
        HStack(alignment: .top, spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3)
            VStack(alignment: .leading, spacing: 0) {
                Text(compact ? "\(session.startTime.shown(date: .omitted, time: .shortened)) \(session.title)" : session.title)
                    .font(.caption.weight(.medium)).lineLimit(compact ? 1 : 2)
                    .strikethrough(gone)
                if !compact {
                    HStack(spacing: 4) {
                        Text(session.startTime.shown(date: .omitted, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        MacOrganizationTag(organization: data.organizationScope.of(session))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3).padding(.vertical, 2)
        .fixedSize(horizontal: false, vertical: compact)
        .background(color.opacity(selected ? 0.35 : 0.16), in: RoundedRectangle(cornerRadius: 4))
        .opacity(gone ? 0.6 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

// MARK: - Inspector

private struct SessionInspector: View {
    @EnvironmentObject private var data: DataManager
    let sessions: [SessionEvent]
    let open: (UUID, Bool) -> Void
    var skip: (() -> Void)?
    var delete: (() -> Void)?

    var body: some View {
        if sessions.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("\(sessions.count) Sessions Selected", "已选 \(sessions.count) 节课")).font(.title3.weight(.semibold))
                Text(tr("Skip marks them as not happening and leaves them on the calendar. Delete removes them.",
                        "跳过会把它们标为没有上并留在日历上。删除会去掉它们。"))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(sessions.prefix(8)) { s in
                    Text("\(s.startTime.shown(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · \(s.startTime.shown(date: .omitted, time: .shortened))  \(s.title)")
                        .font(.callout)
                        .strikethrough(SessionLifecycle.didNotHappen(s))
                }
                if sessions.count > 8 {
                    Text(tr("and \(sessions.count - 8) more", "还有 \(sessions.count - 8) 节")).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    if let skip { Button(tr("Skip…", "跳过…"), action: skip) }
                    if let delete { Button(tr("Delete…", "删除…"), role: .destructive, action: delete) }
                }
                Spacer()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let s = sessions.first {
            let program = s.programId.flatMap { id in data.programs.first { $0.id == id } }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(s.title).font(.title3.weight(.semibold)).textSelection(.enabled)
                    StatusPill(status: s.status)
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        row(tr("When", "时间"), "\(s.startTime.shown(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · \(s.startTime.shown(date: .omitted, time: .shortened)) – \(s.endTime.shown(date: .omitted, time: .shortened))")
                        if let place = s.location, !place.isEmpty { row(tr("Where", "地点"), place) }
                        if let program { row(tr("Class", "训练班"), program.name) }
                        if let phase = s.microCycleId.flatMap({ id in data.microCycles.first { $0.id == id } }) {
                            row(tr("Phase", "阶段"), SessionPhaseLine.text(phase, program: program, chinese: LocalizationManager.shared.currentLanguage == .chinese))
                        }
                        row(tr("Kind", "类型"), s.sessionType.title)
                        row(tr("Roster", "名单"), "\(SessionRoster.ids(of: s, programs: data.programs).count)")
                        let drills = s.curriculum.warmupDrillIds.count + s.curriculum.skillDrillIds.count + s.curriculum.gameDrillIds.count
                        row(tr("Plan", "计划"), drills == 0 ? tr("No plan yet", "还没有计划") : tr("\(drills) drills", "\(drills) 个训练"))
                        if !s.games.isEmpty { row(tr("Games", "比赛"), "\(s.games.count)") }
                    }
                    if let notes = s.notes, !notes.isEmpty {
                        Text(notes).font(.callout).foregroundStyle(.secondary).lineLimit(6)
                    }
                    HStack {
                        Button(tr("Open", "打开")) { open(s.id, false) }.keyboardShortcut(.return, modifiers: [])
                        Button(tr("New Window", "新窗口")) { open(s.id, true) }
                    }
                    HStack {
                        if let skip { Button(tr("Skip…", "跳过…"), action: skip) }
                        if let delete { Button(tr("Delete…", "删除…"), role: .destructive, action: delete) }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ContentUnavailableView(tr("No Session Selected", "未选择课程"), systemImage: "calendar",
                                   description: Text(tr("Click a session to see it here.", "点按一节课在这里查看。")))
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
        .font(.callout)
    }
}

// MARK: - Marquee

private enum CalendarMarquee {
    static let space = "calendarGrid"
    static let hold: Double = 0.3
}

private struct CalendarSessionFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private extension View {
    func calendarSessionFrame(_ id: UUID) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: CalendarSessionFrameKey.self,
                                       value: [id: geo.frame(in: .named(CalendarMarquee.space))])
            }
        }
    }

    /// Click and hold on empty space, then drag: a rectangle that selects
    /// every session it touches. A hold that starts on a session is ignored
    /// so Day / Week can still drag that session to move it.
    func calendarMarquee(frames: [UUID: CGRect], selected: Set<UUID>,
                         apply: @escaping (Set<UUID>, CalendarSessionSelection.State, Bool) -> Void) -> some View {
        modifier(CalendarMarqueeModifier(frames: frames, selected: selected, apply: apply))
    }
}

private struct CalendarMarqueeModifier: ViewModifier {
    let frames: [UUID: CGRect]
    let selected: Set<UUID>
    let apply: (Set<UUID>, CalendarSessionSelection.State, Bool) -> Void

    @State private var box: CGRect?
    @State private var origin: CGPoint?
    @State private var base = CalendarSessionSelection.State.empty
    @State private var adding = false
    @State private var active = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                if let box {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.12))
                        .overlay(Rectangle().stroke(Color.accentColor.opacity(0.7), lineWidth: 1))
                        .frame(width: max(box.width, 1), height: max(box.height, 1))
                        .offset(x: box.minX, y: box.minY)
                        .allowsHitTesting(false)
                }
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: CalendarMarquee.hold)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(CalendarMarquee.space)))
                    .onChanged { value in
                        guard case .second(true, let drag) = value, let drag else { return }
                        if !active {
                            guard !CalendarSessionSelection.hitsSession(drag.startLocation, frames: frames) else { return }
                            active = true
                            origin = drag.startLocation
                            base = CalendarSessionSelection.State(ids: selected, anchor: selected.first)
                            let flags = NSEvent.modifierFlags
                            adding = flags.contains(.command) || flags.contains(.shift)
                        }
                        guard let origin else { return }
                        let rect = CalendarSessionSelection.rect(from: origin, to: drag.location)
                        box = rect
                        apply(CalendarSessionSelection.ids(touching: rect, frames: frames), base, adding)
                    }
                    .onEnded { _ in
                        box = nil
                        origin = nil
                        active = false
                    }
            )
    }
}
