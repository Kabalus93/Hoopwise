import SwiftUI

// One session (SPEC.md §4.3; LEDGER SPG-*), in the main window's detail or a
// window of its own. The header says what and when; the toolbar switches
// Plan · Roll Call · Notes (⌥⌘1…); every lifecycle action is in the toolbar's
// ⋯ menu AND the menu bar's Session menu (enabled by what the session allows).

enum SessionTab: String, CaseIterable, Identifiable {
    /// `media` replaced `notes` (18 Dec 2026): the notes and reminders are a
    /// card at the foot of the Plan.
    case plan, rollCall, games, media
    var id: String { rawValue }

    var title: String {
        switch self {
        case .plan: tr("Plan", "计划")
        case .rollCall: tr("Roll Call", "点名")
        case .games: tr("Games", "比赛")
        case .media: tr("Media", "媒体")
        }
    }

    var symbol: String {
        switch self {
        case .plan: "list.bullet.rectangle"
        case .rollCall: "checklist"
        case .games: "sportscourt"
        case .media: "photo.on.rectangle"
        }
    }

    /// The tabs built so far (step 4 lands a screen at a time; a tab appears
    /// once it does everything its ledger lines say).
    static let available: [SessionTab] = [.plan, .rollCall, .games, .media]

    /// The tab a session opens on, as on the iPhone: a team practice, game,
    /// game prep or assessment opens on its plan; everything else on roll call.
    static func opening(_ type: SessionType) -> SessionTab {
        let wanted: SessionTab = switch type {
        case .teamPractice, .game, .gamePrep, .assessment: .plan
        case .scrimmage: .games
        default: .rollCall
        }
        return available.contains(wanted) ? wanted : .rollCall
    }
}

struct SessionPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID

    @State private var tab: SessionTab?
    @State private var creatingGame = false
    @Environment(\.openWindow) private var openGameWindow
    @State private var marks = SessionMarks()
    @State private var skipping = false
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var confirmingAllPresent = false
    @State private var addingAthletes = false
    @State private var confirmingClassRoster = false
    @State private var printingCards = false
    @State private var addingPhotos = false
    @State private var showingVersions = false
    @SceneStorage("session.balanceShown") private var balanceShown = false

    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }

    var body: some View {
        if let stored = session {
            let shown = marks.applied(to: stored)
            let current = tab ?? SessionTab.opening(stored.sessionType)
            VStack(spacing: 0) {
                SessionHeader(session: shown)
                Divider()
                Group {
                    switch current {
                    case .rollCall:
                        RollCallView(session: shown, marks: marks, askAllPresent: { confirmingAllPresent = true },
                                     addAthletes: { addingAthletes = true })
                    case .plan:
                        PlanView(session: shown, inspectorShown: $balanceShown)
                    case .games:
                        GamesTab(session: shown, creating: $creatingGame)
                    case .media:
                        SessionMediaPane(session: shown, filePhotos: { addingPhotos = true })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(shown.title)
            .navigationSubtitle(shown.startTime.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .toolbar { toolbar(stored, current: current) }
            .focusedSceneValue(\.sessionCommands, commands(stored, current: current))
            .sheet(isPresented: $creatingGame) {
                CreateGameSheet(session: stored) { game in
                    tab = .games
                    openGameWindow(value: MacRoute.game(session: stored.id, game: game.id))
                }
            }
            .onAppear {
                marks.bind(sessionId: sessionId, data: data)
                #if DEBUG
                // HOOPWISE_MAC_SESSION_TAB=plan|rollCall|notes (screenshots).
                if tab == nil, let raw = ProcessInfo.processInfo.environment["HOOPWISE_MAC_SESSION_TAB"],
                   let wanted = SessionTab(rawValue: raw), SessionTab.available.contains(wanted) {
                    tab = wanted
                }
                if ProcessInfo.processInfo.environment["HOOPWISE_MAC_BALANCE"] == "1" { balanceShown = true }
                if ProcessInfo.processInfo.environment["HOOPWISE_MAC_SESSION_SHEET"] == "photos" { addingPhotos = true }
                if ProcessInfo.processInfo.environment["HOOPWISE_MAC_SESSION_SHEET"] == "newGame" { creatingGame = true }
                #endif
            }
            .onDisappear { marks.flush() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in marks.flush() }
            .sheet(isPresented: $skipping) { SkipSessionSheet { reason in skip(stored, reason) } }
            .sheet(isPresented: $editing) { EditSessionSheet(sessionId: stored.id).environmentObject(data) }
            .sheet(isPresented: $addingAthletes) { AddAthletesSheet(session: shown).environmentObject(data) }
            .sheet(isPresented: $showingVersions) { SessionVersionsSheet(sessionId: stored.id).environmentObject(data) }
            .sheet(isPresented: $printingCards) { ClassCardsSheet(programId: nil, sessionId: stored.id).environmentObject(data) }
            .sheet(isPresented: $addingPhotos) { SessionPhotosSheetMac(sessionId: stored.id).environmentObject(data) }
            .confirmationDialog(tr("Use the class roster?", "恢复为本班名单？"), isPresented: $confirmingClassRoster) {
                Button(tr("Use the Class Roster", "恢复为本班名单")) { useClassRoster(stored) }
            } message: {
                Text(classRosterMessage(stored))
            }
            .confirmationDialog(tr("Delete this session?", "删除这节课？"), isPresented: $confirmingDelete) {
                Button(tr("Delete Session", "删除课程"), role: .destructive) { data.deleteSessionEvent(stored) }
            } message: {
                Text(tr("Its attendance, games and notes go with it. Sessions it used are returned to their balances. This can't be undone.",
                        "它的考勤、比赛和笔记会一并删除，用掉的课时会退回。此操作无法撤销。"))
            }
            .confirmationDialog(tr("Mark everyone present?", "全部标记为到场？"), isPresented: $confirmingAllPresent) {
                Button(tr("Mark All Present", "全部到场")) { markAllPresent(stored) }
            } message: {
                Text(allPresentMessage(stored))
            }
        } else {
            ContentUnavailableView(tr("Session Not Found", "找不到这节课"), systemImage: "calendar.badge.exclamationmark",
                                   description: Text(tr("It may have been deleted on another device.", "它可能已在其他设备上删除。")))
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(_ session: SessionEvent, current: SessionTab) -> some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker(tr("View", "视图"), selection: Binding(get: { current }, set: { tab = $0 })) {
                ForEach(SessionTab.available) { t in
                    Label(t.title, systemImage: t.symbol).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .labelStyle(.titleOnly)
            .help(SessionTab.available.enumerated().map { "\($0.element.title) ⌥⌘\($0.offset + 1)" }.joined(separator: " · "))
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                actionsMenu(session)
            } label: {
                Label(tr("Session Actions", "课程操作"), systemImage: "ellipsis.circle")
            }
            .help(tr("Session actions", "课程操作"))
        }
    }

    @ViewBuilder
    private func actionsMenu(_ session: SessionEvent) -> some View {
        let c = commands(session, current: tab ?? .rollCall)
        Button(tr("Edit Details…", "编辑详情…")) { editing = true }
        if let add = c.addAthletes { Button(tr("Add Athletes…", "添加学员…"), action: add) }
        if let classRoster = c.useClassRoster { Button(tr("Use the Class Roster…", "恢复为本班名单…"), action: classRoster) }
        if let markAll = c.markAllPresent {
            Button(tr("Mark All Present…", "全部到场…"), action: markAll)
        }
        Divider()
        if let complete = c.complete { Button(c.completeTitle, action: complete) }
        if let skip = c.skip { Button(c.skipTitle, action: skip) }
        if let reopen = c.reopen { Button(c.reopenTitle, action: reopen) }
        Divider()
        if !rosterStudents(session).isEmpty {
            Button(tr("Print Player Cards…", "打印球员卡…")) { printingCards = true }
        }
        // LEDGER SPG-019: file the session's photos under the athletes in them.
        Button(tr("Add Session Photos to Athletes…", "把课堂照片加给学员…")) { addingPhotos = true }
            .accessibilityIdentifier("session.photos")
        Button(tr("Restore Earlier Version…", "恢复早前版本…")) { showingVersions = true }
        Divider()
        Button(tr("Delete Session…", "删除课程…"), role: .destructive) { confirmingDelete = true }
    }

    // MARK: Commands (toolbar menu and menu bar)

    private func commands(_ session: SessionEvent, current: SessionTab) -> SessionCommands {
        let status = session.status
        let past = session.startTime < Date()
        let listed = rosterStudents(session)
        var c = SessionCommands(sessionId: session.id,
                                select: { tab = $0 },
                                current: current,
                                editDetails: { editing = true },
                                versions: { showingVersions = true },
                                delete: { confirmingDelete = true })
        if !SessionLifecycle.didNotHappen(session) {
            c.addAthletes = { addingAthletes = true }
        }
        if let program = data.programs.first(where: { $0.id == session.programId }), !session.attendeeIds.isEmpty,
           Set(session.attendeeIds) != Set(program.enrolledStudentIds) {
            c.useClassRoster = { confirmingClassRoster = true }
        }
        if !listed.isEmpty, !SessionLifecycle.didNotHappen(session),
           !SessionRoster.toMarkPresent(listed, session: marks.applied(to: session)).isEmpty {
            c.markAllPresent = { confirmingAllPresent = true }
        }
        if status == .inProgress || (status == .scheduled && past) {
            c.complete = { complete(session) }
            c.completeTitle = status == .inProgress ? tr("Complete Session", "结束课程") : tr("Mark Completed", "标记为已完成")
        }
        if SessionLifecycle.isAllowed(.skip(.other), from: status) {
            c.skip = { skipping = true }
            c.skipTitle = status == .completed ? tr("Didn't Happen — Skip…", "没有上 — 跳过…") : tr("Skip Session…", "跳过课程…")
        }
        if SessionLifecycle.isAllowed(.resetToScheduled, from: status), !SwiftDataManager.reopenWouldBeUndone(session) {
            c.reopen = { reopen(session) }
            c.reopenTitle = SessionLifecycle.didNotHappen(session) ? tr("It Did Happen — Reopen", "其实上了 — 重新打开")
                                                                     : tr("Mark Scheduled", "标记为未开始")
        }
        return c
    }

    private func rosterStudents(_ session: SessionEvent) -> [Student] {
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        return data.students.filter { ids.contains($0.id) }
    }

    // MARK: Actions (each through the shared writers; each undoable where it can be)

    private func complete(_ session: SessionEvent) {
        marks.flush()
        guard data.completeSession(id: session.id) else { return }
        undoManager?.registerUndo(withTarget: data) { dm in dm.reopenSession(id: session.id) }
        undoManager?.setActionName(tr("Complete Session", "结束课程"))
    }

    private func skip(_ session: SessionEvent, _ reason: SkipReason) {
        marks.flush()
        guard data.skipSession(id: session.id, reason: reason) else { return }
        undoManager?.registerUndo(withTarget: data) { dm in dm.reopenSession(id: session.id) }
        undoManager?.setActionName(tr("Skip Session", "跳过课程"))
    }

    private func reopen(_ session: SessionEvent) {
        let wasCompleted = session.status == .completed
        guard data.reopenSession(id: session.id) else { return }
        if wasCompleted {
            undoManager?.registerUndo(withTarget: data) { dm in dm.completeSession(id: session.id) }
            undoManager?.setActionName(tr("Mark Scheduled", "标记为未开始"))
        }
    }

    private func markAllPresent(_ session: SessionEvent) {
        let shown = marks.applied(to: session)
        let targets = SessionRoster.toMarkPresent(rosterStudents(session), session: shown)
        marks.set(Dictionary(uniqueKeysWithValues: targets.map { ($0.id, .present) }), on: shown, undo: undoManager,
                  actionName: tr("Mark All Present", "全部到场"))
        marks.flush()
    }

    /// The session's own roster gives way to the class's: who leaves has their
    /// mark here cleared (and refunded); games stay.
    private func useClassRoster(_ session: SessionEvent) {
        guard let program = data.programs.first(where: { $0.id == session.programId }) else { return }
        let leaving = Set(AttendanceMath.expectedIds(of: session, programs: data.programs)).subtracting(program.enrolledStudentIds)
        marks.discard(leaving)
        marks.flush()
        data.setSessionRoster(sessionId: session.id, to: program.enrolledStudentIds)
    }

    private func classRosterMessage(_ session: SessionEvent) -> String {
        guard let program = data.programs.first(where: { $0.id == session.programId }) else { return "" }
        let leaving = AttendanceMath.expectedIds(of: session, programs: data.programs).filter { !program.enrolledStudentIds.contains($0) }
        let joining = program.enrolledStudentIds.filter { !session.attendeeIds.contains($0) }
        var parts = [tr("This session's roster becomes the class's: \(joining.count) join, \(leaving.count) leave.",
                        "这节课的名单改为本班名单：加入 \(joining.count) 人，离开 \(leaving.count) 人。")]
        if !leaving.isEmpty {
            let names = data.students.filter { leaving.contains($0.id) }.map(\.primaryDisplayName)
            parts.append(RosterImpact.sessionRemovalMessage(names: names, removal: RosterImpact.sessionRemoval(leaving, from: session),
                                                            chinese: LocalizationManager.shared.currentLanguage == .chinese))
        }
        return parts.joined(separator: "\n\n")
    }

    private func allPresentMessage(_ session: SessionEvent) -> String {
        let n = SessionRoster.toMarkPresent(rosterStudents(session), session: marks.applied(to: session)).count
        if data.sessionIsBilled(session) {
            return tr("\(n) \(n == 1 ? "athlete is" : "athletes are") marked present. Each uses a session from their balance. Excused athletes stay excused.",
                      "\(n) 名学员将标记为到场，每人扣一节课时。请假的学员保持请假。")
        }
        return tr("\(n) \(n == 1 ? "athlete is" : "athletes are") marked present. This session uses no balance. Excused athletes stay excused.",
                  "\(n) 名学员将标记为到场。这节课不扣课时。请假的学员保持请假。")
    }
}

// MARK: - Header

/// What and when: the class colour, the derived title, the phase line, status
/// and format, date, time and venue.
struct SessionHeader: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent

    private var program: Program? { session.programId.flatMap { id in data.programs.first { $0.id == id } } }
    private var phase: MicroCycle? { session.microCycleId.flatMap { id in data.microCycles.first { $0.id == id } } }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 3)
                .fill(program.map { Color(hex: $0.colorHex) } ?? Color.accentColor)
                .frame(width: 5)
                .frame(maxHeight: 64)
            VStack(alignment: .leading, spacing: 5) {
                Text(session.title)
                    .font(.mac(.title))
                    .strikethrough(SessionLifecycle.didNotHappen(session))
                    .textSelection(.enabled)
                if let phase {
                    Text(SessionPhaseLine.text(phase, program: program, chinese: zh))
                        .font(.mac(.callout))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    StatusPill(status: session.status)
                    let format = data.sessionFormat(session)
                    Label(format.shortLabel, systemImage: format.icon)
                        .font(.mac(.callout))
                        .foregroundStyle(format.tint)
                    if session.curriculum.bonus {
                        Label(tr("Bonus", "赠送"), systemImage: "gift")
                            .font(.mac(.callout))
                            .foregroundStyle(.pink)
                    }
                    Text(when).font(.mac(.callout)).foregroundStyle(.secondary)
                    if let place = session.location, !place.isEmpty {
                        Label(place, systemImage: "mappin").font(.mac(.callout)).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private var when: String {
        let day = session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let start = session.startTime.formatted(date: .omitted, time: .shortened)
        let end = session.endTime.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(start) – \(end)"
    }
}

struct StatusPill: View {
    let status: SessionEventStatus

    var body: some View {
        Text(status.title)
            .font(.mac(.caption).weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var color: Color {
        switch status {
        case .inProgress: .green
        case .completed: .secondary
        case .skipped, .cancelled: .red
        default: .accentColor
        }
    }
}
