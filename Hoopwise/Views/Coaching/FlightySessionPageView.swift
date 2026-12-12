import SwiftUI
import Combine
import MapKit
import os
#if os(iOS)
import UIKit
import AudioToolbox
#endif

// MARK: - Flighty-Styled Session Page View
/// A redesigned session detail page with Flighty's dark, confident aesthetic
/// Preserves all functionality from SessionPageView with updated styling
struct FlightySessionPageView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    
    @State var session: SessionEvent
    let accessMode: SessionAccessMode

    var embeddedInSplit: Bool = false
    
    @State private var selectedTab = 1  // Default to Attendance tab

    /// A team practice lands on Plan (the team's focus is there); every
    /// other session on Attendance.
    init(session: SessionEvent, accessMode: SessionAccessMode, embeddedInSplit: Bool = false, initialTab: Int? = nil) {
        _session = State(initialValue: session)
        self.accessMode = accessMode
        self.embeddedInSplit = embeddedInSplit
        _selectedTab = State(initialValue: initialTab ?? Self.openingTab(session.sessionType))
    }
    /// Measured roster row heights; sizes the non-scrolling attendance List.
    @State private var rosterRowHeights: [UUID: CGFloat] = [:]
    @Environment(\.horizontalSizeClass) private var pageSizeClass
    @Environment(\.displayScale) private var displayScale
    @State private var showingEditSheet = false
    @State private var showingDeleteConfirmation = false
    @State private var showingSessionVersions = false
    @State private var showingClassPhotos = false
    @State private var showingSkipSheet = false
    @State private var skipReason: SkipReason = .holiday
    /// The student whose profile photo the leading swipe is retaking.
    @State private var studentForPhoto: Student?
    /// Marks shown on screen but not written yet: a quick run of taps is
    /// saved as ONE write (`flushAttendanceMarks`), not one full save and
    /// reload per tap.
    @State private var pendingMarks: [UUID: AttendanceMark] = [:]
    /// The athlete being taken off this session (asked first).
    @State private var removingFromSession: Student?
    @State private var markFlush: Task<Void, Never>?
    @State private var confirmingAllPresent = false
    @Environment(\.scenePhase) private var scenePhase
    /// What the plan generator read and decided on its last run here.
    @State private var planRationale: DrillPlanGenerator.PlanRationale?
    /// Generate / Regenerate open the coach's choices first (19 Nov 2026).
    @State private var showingGenerateSheet = false
    @State private var selectedStudentForPeep: Student?
    @State private var showingStudentPicker = false
    @State private var isExportingCards = false
    /// Before printing: keep each athlete's level colour or pick one.
    @State private var choosingCardBackdrop = false
    @State private var exportedCardsURL: URL?
    @State private var showingCardShareSheet = false
    @State private var cardExportError: String?
    /// Set when the plan dashboard's "Find drills" opens the picker.
    @State private var selectedDrillForDetail: DrillItem?
    /// Open media viewer keyed to a (drillId, index) pair so the cover
    /// rebuilds correctly when the user taps different tiles.
    @State private var plannerMediaViewer: PlannerMediaViewerTarget?
    /// A drill drawing opened from the plan: a popup with its step player.
    @State private var plannerDrawing: DrillMedia?

    fileprivate struct PlannerMediaViewerTarget: Identifiable, Hashable {
        let drillId: UUID
        let index: Int
        var id: String { "\(drillId.uuidString)#\(index)" }
    }

    /// The library picker, WITH the block it adds to. It was a Bool plus a
    /// separate "which block" state set in the same tap: the sheet could be
    /// built with the block from the time before, so a drill added from
    /// Warm-up's + sometimes landed in Skills (25 Nov 2026, Luther).
    @State private var drillPickerRequest: DrillPickerRequest?
    @State private var planDragId: UUID?
    @State private var planDragOffset: CGFloat = 0
    @State private var planDragConsumed: CGFloat = 0
    @State private var planRowHeights: [UUID: CGFloat] = [:]
    @State private var showingManageStudents = false
    @State private var showingInlineDrillInputFor: CurriculumSection?
    @State private var showingSessionPhotoCapture = false
    /// Which wording the roll-call photo sheet uses: the completion prompt,
    /// or the coach adding a photo by hand.
    @State private var rollCallReason: RollCallPhotoSheet.Reason = .manual
    @State private var showingSessionPhotoFullScreen = false
    @State private var isExportingSessionPhoto = false
    @State private var sessionPhotoExportToast: SessionPhotoExportToast?
    @State private var inlineDrillTextBySection: [CurriculumSection: String] = [:]
    @FocusState private var focusedNotesEditor: NotesEditorTarget?
    /// NOTES SAVE THEMSELVES (23 Nov 2026): typed notes not yet in the store,
    /// and the pending write (2 s after the last keystroke; at once when the
    /// field is left, the tab or page closes, or the app leaves the front).
    /// The notes as this page last took them from (or wrote them to) the
    /// store. Text that differs from it was typed here and is not saved yet.
    @State private var notesBaseline: (notes: String?, coachNotes: String?)?
    /// The store's stamp for this session as last taken from it or written to
    /// it. A refresh takes the stored plan whenever the store's stamp DIFFERS
    /// from this — it used to ask "is the store newer than my copy", and every
    /// save here pushed this copy's own clock forward, so a change made on
    /// another device a minute earlier and synced late was ignored, then
    /// written back over by the next save (4 Dec 2026).
    @State private var storeStamp: Date?
    private var notesDirty: Bool {
        guard let base = notesBaseline else { return false }
        return base.notes != session.notes || base.coachNotes != session.coachNotes
    }
    @State private var notesSaveTask: Task<Void, Never>?
    /// Notes tab: this session's reminders (the default, on the left) or
    /// the notebook (14 Nov 2026 — Reminders replaced the Reflection tab).
    @State private var notesPane: NotesPane = .reminders
    @State private var attendanceCardsStacked = false
    /// The Notes tab's width: from 1100 pt (a Mac window, a 13" iPad in
    /// landscape) Reminders and Notes sit side by side, no switch.
    @State private var notesTabWidth: CGFloat = 0
    /// THE MAC WORKSPACE (25 Nov 2026, Luther: the page "still screams iPad"):
    /// in a wide Mac window the session is not a stack of tabs under a
    /// billboard — a compact header, the work (plan · games · notes) on the
    /// left and the roster always in sight on the right.
    @State private var workspaceWidth: CGFloat = 0
    /// AN OPEN iPHONE DUO (12 Dec 2026, Luther: "session first"): the same
    /// workspace as a two-page spread — the plan on the left page, the roster
    /// on the right one from the fold, under a low header in the class's
    /// colour (BookSpread). Folded, the page is the phone page again, in place.
    @State private var spreadWindow = BookSpread.Window()
    private var isBookSpread: Bool { spreadWindow.isSpread }
    private var isWorkspace: Bool { (FilmRoom.isOn && workspaceWidth >= 860) || isBookSpread }
    /// DEBUG HOOPWISE_NOTES_WIDE_AT=<pt> moves the threshold (checking the
    /// wide layout on an iPad simulator in portrait).
    private var notesWideAt: CGFloat {
        #if DEBUG
        if let v = ProcessInfo.processInfo.environment["HOOPWISE_NOTES_WIDE_AT"].flatMap(Double.init) { return CGFloat(v) }
        #endif
        return 1100
    }
    @State private var quickReminderText = ""
    @State private var quickReminderDue: QuickReminderDue = .beforeNextClass
    @State private var editingSessionReminder: Reminder?
    @State private var showDoneReminders = false
    @State private var quickReminderCustomDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    /// The custom due date's picker, opened from the due chip (6 Dec 2026,
    /// Luther: the inline date and time pills did not match the chips).
    @State private var showingDuePicker = false
    @State private var quickReminderPriority: ReminderPriority = .medium
    @State private var quickReminderStudents: Set<UUID> = []
    @State private var quickReminderNote = ""
    @State private var showQuickReminderNote = false
    @FocusState private var quickReminderFocused: Bool
    /// The quick-add's options show only while a reminder is being written
    /// (20 Nov 2026, Luther: the box was "kind of intimidating").
    @State private var reminderComposing = false
    /// The "@ tags an athlete" hint shows until the coach has used it once.
    @AppStorage("reminders.mentionTipSeen") private var mentionTipSeen = false
    
    // Plan tab drill management
    @State private var expandedDrillId: UUID?
    /// The tracked drill whose shooting station is open (23 Nov 2026).
    @State private var stationDrill: ShootingDrill?
    /// The station opens on a new round (the tracker's "Round N" button).
    @State private var stationNewRound = false
    /// The coach's own tracked drill whose station is open (23 Nov 2026).
    @State private var customStation: CustomStation?
    struct CustomStation: Identifiable { let id: UUID; let name: String }
    
    
    // Computed properties
    var parentProgram: Program? {
        guard let programId = session.programId else { return nil }
        return dataManager.programs.first { $0.id == programId }
    }

    private func addInlineTextDrill(section: CurriculumSection) {
        let text = (inlineDrillTextBySection[section] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        createAndAttachDrill(
            title: text,
            steps: [],
            details: "",
            duration: section == .warmup ? 8 : 12,
            difficulty: .beginner,
            section: section,
            visibility: .privateOnly,
            quickNote: true
        )

        inlineDrillTextBySection[section] = ""
        showingInlineDrillInputFor = nil
    }
    
    var parentPhase: MicroCycle? {
        guard let microCycleId = session.microCycleId else { return nil }
        return dataManager.microCycles.first { $0.id == microCycleId }
    }
    
    /// Who this session is for: `AttendanceMath.expectedIds` (the session's
    /// own roster, else its program's enrolment — the ONE roster definition),
    /// plus anyone already marked on it, so a marked athlete never vanishes
    /// from the page. It read the program's enrolment alone, so a session
    /// whose roster differed (a second private client added to one lesson)
    /// counted 2 expected and listed 1 (November 2026).
    /// Where a session opens (4 Dec 2026): a scrimmage on its games; a team
    /// practice, game, game prep or assessment on its plan; others on the
    /// roster.
    static func openingTab(_ type: SessionType) -> Int {
        switch type {
        case .scrimmage: return 2
        case .teamPractice, .game, .gamePrep, .assessment: return 0
        default: return 1
        }
    }

    /// A recovery session has no Games tab — unless it already holds a game.
    private var showsGamesTab: Bool { session.sessionType.hasGames || !session.games.isEmpty }

    var enrolledStudents: [Student] {
        var ids = Set(AttendanceMath.expectedIds(of: session, programs: dataManager.programs))
        ids.formUnion(session.actualAttendeeIds)
        ids.formUnion(session.excusedAbsences)
        ids.formUnion(session.unexcusedAbsences)
        return dataManager.students.filter { ids.contains($0.id) }
    }
    
    /// Who can be player of the session: those marked present once roll call
    /// started (it listed absent athletes too), else everyone expected.
    var playerChoices: [Student] {
        let present = Set(session.actualAttendeeIds)
        let marked = !present.isEmpty || !session.excusedAbsences.isEmpty || !session.unexcusedAbsences.isEmpty
        return marked ? enrolledStudents.filter { present.contains($0.id) } : enrolledStudents
    }

    /// The status bar / Dynamic Island inset of a pushed page (0 in a sheet).
    @State private var windowSafeTop: CGFloat = 0
    /// Back and ⋯ sit just under the status bar on a full page, 30 pt into
    /// the card in a sheet.
    private var floatingButtonsTop: CGFloat { windowSafeTop > 0 ? windowSafeTop + 4 : 30 }

    var programColor: Color {
        parentProgram.map { Color(hex: $0.colorHex) } ?? .blue
    }

    private var currentCoachId: UUID {
        dataManager.loggedInCoachId ?? dataManager.coach.id
    }
    
    var body: some View {
        page.environment(\.skillLevelProgram, session.programId)
            .onGeometryChange(for: CGFloat.self) { ($0.size.width / 20).rounded() * 20 } action: { workspaceWidth = $0 }
    }

    // MARK: - The Mac workspace

    private var macWorkspace: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        return VStack(spacing: 0) {
            if isBookSpread {
                bookHeader
            } else {
            // Compact header: the title and its facts on one band, room left
            // for the floating back and ⋯ buttons.
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(session.title)
                        .font(.title2.weight(.bold))
                        .strikethrough(session.status == .cancelled)
                        .lineLimit(1)
                    if let location = session.location, !location.isEmpty {
                        Label(location, systemImage: "mappin").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if let phase = parentPhase {
                        Text(phaseLine(phase, separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                FlowLayout(spacing: 8) {
                    heroStatusPill
                    FormatBadge(format: dataManager.sessionFormat(session), size: .compact)
                    if session.curriculum.bonus { BonusBadge() }
                    heroMetaPill(icon: "calendar",
                                 value: session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    heroMetaPill(icon: "clock",
                                 value: "\(session.startTime.formatted(date: .omitted, time: .shortened)) – \(session.endTime.formatted(date: .omitted, time: .shortened))")
                }
            }
            .padding(.leading, embeddedInSplit ? 20 : 72).padding(.trailing, 72)
            .padding(.top, floatingButtonsTop).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(Color.filmInk.opacity(0.08)).frame(height: 1)
            }

            HStack(alignment: .top, spacing: 0) {
                // The work.
                VStack(spacing: 0) {
                    macWorkSelector
                    // Each tab scrolls itself. Wrapped in a second scroll
                    // view, the inner one took the Mac's scroll wheel and had
                    // nothing to move — the page could not be scrolled
                    // (2 Dec 2026, Luther).
                    Group {
                        switch selectedTab {
                        case 2: gamesTab
                        case 3: notesTab
                        default: planTab
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                Rectangle().fill(Color.filmInk.opacity(0.08)).frame(width: 1)

                // The roster, always in sight.
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        HStack {
                            Text(isChinese ? "名单" : "ROSTER").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 2)
                        primarySessionCTA
                        attendanceStats
                        attendanceTab
                    }
                }
                .frame(width: rosterColumnWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("session.workspace.roster")
            }
            // On a Duo the right page is one surface to the screen's edge,
            // under iOS's column — so the column stops reading as a sidebar.
            .background(alignment: .trailing) {
                if isBookSpread {
                    // Under the column too: as wide as the page plus it,
                    // so it still starts on the fold.
                    Color.filmCard
                        .frame(width: rosterColumnWidth + spreadWindow.trailingInset)
                        .ignoresSafeArea(edges: [.trailing, .bottom])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isBookSpread ? "session.spread" : "session.workspace")
    }

    /// The roster column: on a Duo the right page, from the fold (the 1 pt
    /// rule before it sits on the fold); on the Mac a fixed column.
    private var rosterColumnWidth: CGFloat {
        if isBookSpread { return spreadWindow.rightPage }
        return workspaceWidth >= 1100 ? 400 : 340
    }

    /// The Duo spread's header (12 Dec 2026): the hero's class colour and
    /// court, a fifth of its height — the title and where on the left page,
    /// status, format, date and time on the right page; Back and ⋯ float
    /// at its corners as on the phone.
    private var bookHeader: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .opacity(session.status == .cancelled ? 0.6 : 1)
                    .strikethrough(session.status == .cancelled)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 10) {
                    if let location = session.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.circle.fill")
                            .lineLimit(1)
                    }
                    if let phase = parentPhase {
                        Text(phaseLine(phase, separator: " · "))
                            .lineLimit(1)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
            }
            .padding(.leading, embeddedInSplit ? 16 : 68)
            .padding(.trailing, 16)
            .frame(width: spreadWindow.fold, alignment: .leading)

            FlowLayout(spacing: 6) {
                heroStatusPill
                FormatBadge(format: dataManager.sessionFormat(session), size: .compact)
                if session.curriculum.bonus { BonusBadge() }
                heroMetaPill(icon: "calendar",
                             value: session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                heroMetaPill(icon: "clock",
                             value: "\(session.startTime.formatted(date: .omitted, time: .shortened)) – \(session.endTime.formatted(date: .omitted, time: .shortened))")
            }
            .padding(.leading, 16)
            .padding(.trailing, 68)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, floatingButtonsTop)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The class colour runs on under iOS's column at the right edge (the
        // status bar and tab bar live there, ~84 pt, reserved for as long as
        // the Duo is open on its side): only the colour, never the words.
        .background {
            ZStack {
                heroMapBackground
                LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.75)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea(edges: .trailing)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.spread.header")
    }

    /// Plan · Games · Notes — the roster has its own column.
    private var macWorkSelector: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let tabs: [(Int, String)] = [(0, isChinese ? "计划" : "Plan"), (2, isChinese ? "比赛" : "Games"), (3, isChinese ? "笔记" : "Notes")]
            .filter { $0.0 != 2 || showsGamesTab }
        let current = selectedTab == 1 ? 0 : selectedTab
        return HStack(spacing: 2) {
            ForEach(tabs, id: \.0) { index, title in
                Button { selectedTab = index } label: {
                    Text(title)
                        .font(.subheadline.weight(current == index ? .semibold : .regular))
                        .foregroundStyle(current == index ? Color.primary : Color.secondary)
                        .padding(.horizontal, 16).frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.filmInk.opacity(current == index ? 0.10 : 0)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("session.workspace.tab.\(index)")
                .accessibilityAddTraits(current == index ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    /// The page; its photos show skill levels in this group (SkillTier).
    @ViewBuilder
    private var page: some View {
        GeometryReader { _ in
            ZStack(alignment: .top) {
                #if os(iOS)
                Group {
                    if isWorkspace {
                        macWorkspace
                    } else if selectedTab == 1 {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                heroCard(safeAreaTop: windowSafeTop)
                                primarySessionCTA
                                tabSelector
                                    .frame(maxWidth: .infinity)
                                attendanceStats
                                attendanceTab
                            }
                        }
                    } else {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                heroCard(safeAreaTop: windowSafeTop)
                                primarySessionCTA
                                tabSelector
                                    .frame(maxWidth: .infinity)
                                tabContent
                            }
                        }
                    }
                }
                #else
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        heroCard(safeAreaTop: windowSafeTop)
                        primarySessionCTA
                        tabSelector
                            .frame(maxWidth: .infinity)
                        tabContent
                    }
                }
                #endif
                
                // Floating navigation buttons overlay (iOS 26 glass)
                HStack {
                    if !embeddedInSplit {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background {
                                    Circle().fill(.black.opacity(0.35))
                                }
                                .filmGlass(.regular.interactive(), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.impact(weight: .light), trigger: embeddedInSplit)
                    }

                    Spacer()

                    Menu {
                        if accessMode.canEdit {
                            Button(action: { showingEditSheet = true }) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "编辑详情" : "Edit Details", systemImage: "pencil")
                            }

                            Button(action: { showingManageStudents = true }) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "管理学员" : "Manage Students", systemImage: "person.2.badge.gearshape")
                            }
                            .accessibilityIdentifier("session.manageStudents")
                        }

                        allPresentMenuItem

                        // Not with nobody on the roster (4 Dec 2026).
                        if !enrolledStudents.isEmpty {
                            Button(action: { choosingCardBackdrop = true }) {
                                Label(
                                    LocalizationManager.shared.currentLanguage == .chinese ? "打印球员卡（A4）" : "Print Player Cards (A4)",
                                    systemImage: "rectangle.stack.badge.person.crop"
                                )
                            }
                            .disabled(isExportingCards)
                        }

                        if session.status == .scheduled {
                            // No "Start Session": sessions start on their own at
                            // the scheduled time (SessionStatusMonitor). A past
                            // session that never ran can be marked completed.
                            if session.endTime < Date() {
                                Button(action: completeSession) {
                                    Label(LocalizationManager.shared.currentLanguage == .chinese ? "标记已完成" : "Mark Completed", systemImage: "checkmark.circle.fill")
                                }
                            }

                        }
                        
                        if session.status == .inProgress {
                            Button(action: completeSession) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "完成课程" : "Complete Session", systemImage: "checkmark.circle.fill")
                            }
                        }

                        // ONE entry for "it did not happen" (4 Dec 2026):
                        // Skip and Cancel were two items with the same effect.
                        // A session marked completed (or auto-closed) that
                        // never took place can be put right here too — it
                        // could only be deleted before.
                        if accessMode.canEdit, SessionLifecycle.isAllowed(.skip(.other), from: session.status) {
                            Button(action: { showingSkipSheet = true }) {
                                Label(session.status == .completed
                                      ? (LocalizationManager.shared.currentLanguage == .chinese ? "其实没上（跳过）" : "Didn't Happen — Skip")
                                      : (LocalizationManager.shared.currentLanguage == .chinese ? "跳过课程" : "Skip Session"),
                                      systemImage: "forward.fill")
                            }
                            .accessibilityIdentifier("session.skip")
                        }

                        // Reset to scheduled — escape hatch for sessions that
                        // were marked complete/in-progress/skipped/cancelled by
                        // mistake (or by older auto-status logic). Only shown
                        // when the session isn't already scheduled.
                        // Not on a completed session that is over: it would be
                        // closed again by itself 12 hours after its end. On a
                        // past skipped session it says what it means.
                        if session.status != .scheduled && accessMode.canEdit && !reopenWouldBeUndone {
                            Divider()
                            Button(action: resetToScheduled) {
                                Label(
                                    SessionLifecycle.didNotHappen(session) && session.endTime < Date()
                                        ? (LocalizationManager.shared.currentLanguage == .chinese ? "其实上了（恢复）" : "It Did Happen — Reopen")
                                        : (LocalizationManager.shared.currentLanguage == .chinese ? "标记为已安排" : "Mark Scheduled"),
                                    systemImage: "calendar.badge.clock"
                                )
                            }
                        }

                        // The photos shot during this class, into the
                        // athletes' media vaults (26 Nov 2026).
                        Button(action: { showingClassPhotos = true }) {
                            Label(LocalizationManager.shared.currentLanguage == .chinese ? "把课堂照片加给学员" : "Add Session Photos to Athletes",
                                  systemImage: "photo.stack")
                        }
                        .accessibilityIdentifier("session.photos")

                        // Recovery: every attendance mark, game change and
                        // overwrite keeps a copy (SessionVersionsSheet).
                        Button(action: { showingSessionVersions = true }) {
                            Label(LocalizationManager.shared.currentLanguage == .chinese ? "恢复早前版本" : "Restore Earlier Version",
                                  systemImage: "clock.arrow.circlepath")
                        }

                        if accessMode.canDelete {
                            Divider()
                            Button(role: .destructive, action: { showingDeleteConfirmation = true }) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "删除课程" : "Delete Session", systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(FilmRoom.isOn ? Color.primary : Color.white)
                            .frame(width: 40, height: 40)
                            .background {
                                Circle().fill(.black.opacity(FilmRoom.isOn ? 0 : 0.35))
                            }
                            .filmGlass(.regular.interactive(), in: Circle())
                    }
                    .accessibilityIdentifier("session.more")
                }
                .padding(.horizontal, 16)
                .padding(.top, floatingButtonsTop)
            }
        }
        // No iOS 26 scroll-edge bar at the top: it drew a grey band beside
        // the Dynamic Island over the hero's blue on a pushed page.
        .scrollEdgeEffectHidden(true, for: .top)
        .ignoresSafeArea(edges: .top)
        .filmRoomPage()
        .background { allPresentConfirmation(Color.clear) }
        // The REAL top inset (status bar / Dynamic Island): the GeometryReader
        // above sits inside ignoresSafeArea and always reads 0, which put Back
        // and ⋯ in the status bar on a pushed page. A sheet reads 0 here.
        .background {
            GeometryReader { g in
                Color.clear
                    .onAppear { windowSafeTop = g.safeAreaInsets.top }
                    .onChange(of: g.safeAreaInsets.top) { _, top in windowSafeTop = top }
            }
        }
        // Folding and unfolding resize the window: the page turns between
        // the phone page and the Duo spread in place.
        #if os(iOS)
        .readingBookSpread($spreadWindow)
        #endif
        // `.navigationBarHidden(true)` (the legacy API) disables the
        // interactive edge-swipe back gesture. The modern equivalent hides
        // the bar visually while keeping the swipe-to-pop gesture alive.
        .toolbar(.hidden, for: .navigationBar)
        // Belt-and-braces: even with `.toolbar(.hidden, for: .navigationBar)`
        // SwiftUI sometimes leaves the pop gesture's delegate in a state
        // that blocks the edge swipe. This UIKit-side helper resets it.
        #if os(iOS)
        .background(EnableSwipeBackGesture().frame(width: 0, height: 0).allowsHitTesting(false))
        #endif
        .sheet(isPresented: $showingEditSheet) {
            EditSessionDetailsView(session: $session, onSave: saveSession)
        }
        .alert(LocalizationManager.shared.currentLanguage == .chinese ? "删除课程？" : "Delete Session?", isPresented: $showingDeleteConfirmation) {
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "取消" : "Cancel", role: .cancel) { }
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "删除" : "Delete", role: .destructive) { deleteSession() }
        } message: {
            Text(LocalizationManager.shared.currentLanguage == .chinese ? "此操作无法撤销。" : "This action cannot be undone.")
        }
        .makeUpOfferAlert()
        .sheet(isPresented: $showingSessionVersions) {
            SessionVersionsSheet(sessionId: session.id, students: dataManager.students)
        }
        .sheet(isPresented: $showingClassPhotos) {
            SessionPhotosSheet(session: session).environmentObject(dataManager)
        }
        .sheet(isPresented: $showingSkipSheet) {
            SkipSessionSheet(reason: $skipReason) {
                skipSession(reason: skipReason)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingStudentPicker) {
            SessionStudentPickerView(
                students: playerChoices,
                selectedStudentId: $session.manOfTheMatchId
            ) {
                saveSession()
            }
        }
        .alert(isChinese ? "从这节课移出？" : "Remove from this session?",
               isPresented: Binding(get: { removingFromSession != nil }, set: { if !$0 { removingFromSession = nil } })) {
            Button(isChinese ? "移出" : "Remove", role: .destructive) {
                if let student = removingFromSession { removeFromThisSession(student) }
                removingFromSession = nil
            }
            .accessibilityIdentifier("attendance.confirmRemove")
            Button(isChinese ? "取消" : "Cancel", role: .cancel) { removingFromSession = nil }
        } message: {
            Text(removalAlertMessage)
        }
        .sheet(isPresented: $showingManageStudents) {
            ManageSessionStudentsSheet(session: session) { roster in
                // Session level: this session's roster only; anyone taken
                // off has their mark here cleared and what it charged
                // returned; their games stay (SwiftDataManager+Roster).
                let before = Set(AttendanceMath.expectedIds(of: session, programs: dataManager.programs))
                settlePendingMarks(dropping: before.subtracting(roster))
                dataManager.setSessionRoster(sessionId: session.id, to: roster)
                takeRosterFromStore()
            }
            .environmentObject(dataManager)
        }
        #if os(iOS)
        .sheet(isPresented: $choosingCardBackdrop) {
            CardBackdropSheet(cards: { dataManager.athleteCards(forSession: session, month: $0) }) { exportPlayerCards(backdrop: $0, selection: $1) }
        }
        .sheet(isPresented: $showingCardShareSheet) {
            if let url = exportedCardsURL {
                ShareSheet(items: [url])
            }
        }
        .alert(
            LocalizationManager.shared.currentLanguage == .chinese ? "导出失败" : "Export Failed",
            isPresented: Binding(get: { cardExportError != nil }, set: { if !$0 { cardExportError = nil } })
        ) {
            Button("OK", role: .cancel) { cardExportError = nil }
        } message: {
            Text(cardExportError ?? "")
        }
        .overlay {
            if isExportingCards {
                ZStack {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                        Text(LocalizationManager.shared.currentLanguage == .chinese ? "正在生成球员卡…" : "Generating cards…")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(24)
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(14)
                }
            }
        }
        .overlay(alignment: .top) {
            if let toast = sessionPhotoExportToast {
                SessionPhotoExportToastView(toast: toast, isChinese: isChinese)
                    .padding(.top, 64)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: sessionPhotoExportToast)
        #endif
        // Keep `@State session` in sync with the canonical record. Without
        // this, opening the same session a second time from a different
        // entry point (calendar, dashboard tile, …) leaves the local
        // snapshot frozen at view-init time — that's the stale-snapshot
        // path that wiped games + the attendance photo for one coach.
        .task {
            if notesBaseline == nil { notesBaseline = (session.notes, session.coachNotes) }
            refreshSessionFromStore()
        }
        .onChange(of: dataManager.sessionEvents) { _, _ in
            refreshSessionFromStore()
        }
        .onDisappear { flushAttendanceMarks(); flushNotes() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { flushAttendanceMarks(); flushNotes() }
        }
        .onChange(of: session.notes) { _, _ in notesEdited() }
        .onChange(of: session.coachNotes) { _, _ in notesEdited() }
        .onChange(of: focusedNotesEditor) { _, target in
            if target == nil { flushNotes() }
        }
    }

    /// The notes on this page differ from the store's: write them soon.
    private func notesEdited() {
        guard notesDirty else { return }
        notesSaveTask?.cancel()
        notesSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            flushNotes()
        }
    }

    /// Writes the typed notes alone (field-level), so they reach iCloud
    /// without waiting for the tab to be left.
    private func flushNotes() {
        notesSaveTask?.cancel()
        notesSaveTask = nil
        guard notesDirty, accessMode.canAddNotes else { return }
        notesBaseline = (session.notes, session.coachNotes)
        dataManager.setSessionNotes(sessionId: session.id, notes: session.notes, coachNotes: session.coachNotes)
    }

    /// Pulls the latest `SessionEvent` out of the dataManager cache and
    /// merges its fields onto our local `@State session` *non-destructively*:
    ///   - structural fields (games, photo, attendance, curriculum, etc.)
    ///     are always overwritten when the store is newer.
    ///   - text fields (`notes`, `coachNotes`) are skipped while their
    ///     respective editor is focused, so the user's in-progress typing
    ///     isn't clobbered by a CloudKit sync arriving mid-sentence.
    private func refreshSessionFromStore() {
        guard let fresh = dataManager.sessionEvents.first(where: { $0.id == session.id }) else {
            return
        }
        // Marks tapped but not yet written must not be undone by a refresh
        // arriving in the meantime.
        defer { for (id, mark) in pendingMarks { applyMarkLocally(mark, to: id) } }
        // Live fields ALWAYS follow the store: every write to them is
        // immediate and field-level, so the store is never behind this copy.
        // (Gating them on updatedAt let this copy keep showing an empty game
        // list after the store had the games.)
        if session.games != fresh.games { session.games = fresh.games }
        if session.actualAttendeeIds != fresh.actualAttendeeIds { session.actualAttendeeIds = fresh.actualAttendeeIds }
        if session.excusedAbsences != fresh.excusedAbsences { session.excusedAbsences = fresh.excusedAbsences }
        if session.unexcusedAbsences != fresh.unexcusedAbsences { session.unexcusedAbsences = fresh.unexcusedAbsences }
        if session.attendancePhotoPath != fresh.attendancePhotoPath { session.attendancePhotoPath = fresh.attendancePhotoPath }
        if session.curriculum.shooting != fresh.curriculum.shooting { session.curriculum.shooting = fresh.curriculum.shooting }
        if session.curriculum.tracked != fresh.curriculum.tracked { session.curriculum.tracked = fresh.curriculum.tracked }
        if session.curriculum.guideRatings != fresh.curriculum.guideRatings { session.curriculum.guideRatings = fresh.curriculum.guideRatings }
        if session.curriculum.clips != fresh.curriculum.clips { session.curriculum.clips = fresh.curriculum.clips }
        if session.curriculum.refundedAthletes != fresh.curriculum.refundedAthletes { session.curriculum.refundedAthletes = fresh.curriculum.refundedAthletes }
        if session.curriculum.bonus != fresh.curriculum.bonus { session.curriculum.bonus = fresh.curriculum.bonus }

        // Bail early when nothing else has changed downstream.
        guard fresh.updatedAt != (storeStamp ?? session.updatedAt) else { return }
        storeStamp = fresh.updatedAt

        session.title = fresh.title
        session.date = fresh.date
        session.startTime = fresh.startTime
        session.endTime = fresh.endTime
        session.location = fresh.location
        session.status = fresh.status
        session.microCycleId = fresh.microCycleId
        session.programId = fresh.programId
        session.sessionType = fresh.sessionType
        session.curriculum = fresh.curriculum
        session.attendeeIds = fresh.attendeeIds
        session.actualAttendeeIds = fresh.actualAttendeeIds
        session.excusedAbsences = fresh.excusedAbsences
        session.attendancePhotoPath = fresh.attendancePhotoPath
        session.developmentFocus = fresh.developmentFocus
        session.manOfTheMatchId = fresh.manOfTheMatchId
        session.drillsCompleted = fresh.drillsCompleted
        session.rating = fresh.rating
        session.games = fresh.games
        session.headerImageURL = fresh.headerImageURL

        // Never over notes typed here and not yet written.
        if focusedNotesEditor != .session, notesBaseline?.notes == session.notes {
            session.notes = fresh.notes
            notesBaseline?.notes = fresh.notes
        }
        if focusedNotesEditor != .reflections, notesBaseline?.coachNotes == session.coachNotes {
            session.coachNotes = fresh.coachNotes
            notesBaseline?.coachNotes = fresh.coachNotes
        }
        session.updatedAt = fresh.updatedAt
    }

    /// The A4 print sheet of player cards (AthleteCardRenderer) for the
    /// session's roster — who it expects plus anyone marked; its stored roster
    /// is often empty, so it used to export nobody.
    @MainActor
    private func exportPlayerCards(backdrop: CardBackdrop, selection: CardPrint.Selection) {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        isExportingCards = true
        Task { @MainActor in
            defer { isExportingCards = false }
            let cards = selection.apply(to: dataManager.athleteCards(forSession: session, backdrop: backdrop, month: selection.month))
            guard !cards.isEmpty else {
                cardExportError = isChinese ? "没有可导出的球员" : "No players to export"
                return
            }
            guard let pdfData = AthleteCardRenderer.printSheet(cards) else {
                cardExportError = isChinese ? "生成 PDF 失败" : "Failed to generate PDF"
                return
            }
            let month = AthleteCardMonth.label(Date(), chinese: isChinese)
            let safeName = session.title.replacingOccurrences(of: "/", with: "-")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName) - Player cards \(month) - A4.pdf")
            do {
                try pdfData.write(to: url, options: .atomic)
                exportedCardsURL = url
                showingCardShareSheet = true
            } catch {
                cardExportError = error.localizedDescription
            }
        }
    }

    private var statusColor: Color {
        switch session.status {
        case .scheduled: return .blue
        case .inProgress: return .orange
        case .completed: return .green
        case .cancelled: return .red
        case .skipped: return .gray
        }
    }
    
    // MARK: - Hero Card (Extends under Dynamic Island)
    private func heroCard(safeAreaTop: CGFloat) -> some View {
        // The content starts BELOW the floating back / ⋯ buttons (40 pt at
        // safe area + 30) and the card grows to fit it, so nothing ever sits
        // under them (Luther, 12 Nov 2026: the status tag ran under Back).
        VStack(alignment: .leading, spacing: 8) {
            // Title
            Text(session.title)
                .font(.title2.bold())
                .foregroundStyle(.white)
                .opacity(session.status == .cancelled ? 0.6 : 1)
                .strikethrough(session.status == .cancelled)
                .lineLimit(2)

            // Location
            if let location = session.location, !location.isEmpty {
                Label {
                    Text(location)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                } icon: {
                    Image(systemName: "mappin.circle.fill")
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.9))
            }

            // Phase info
            if let phase = parentPhase {
                Text(phaseLine(phase, separator: ": "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }

            // Status, format, date, time — one row that wraps instead of
            // running off the edge on a phone.
            FlowLayout(spacing: 8) {
                heroStatusPill
                FormatBadge(format: dataManager.sessionFormat(session), size: .compact)
                if session.curriculum.bonus { BonusBadge() }
                heroMetaPill(
                    icon: "calendar",
                    value: session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
                )
                heroMetaPill(
                    icon: "clock",
                    value: "\(session.startTime.formatted(date: .omitted, time: .shortened)) – \(session.endTime.formatted(date: .omitted, time: .shortened))"
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .padding(.top, floatingButtonsTop + 52)
        .frame(maxWidth: .infinity, minHeight: 200 + safeAreaTop, alignment: .bottomLeading)
        .background {
            ZStack {
                heroMapBackground
                // Dark gradient overlay for text visibility
                Rectangle()
                    .fill(Color.black.opacity(0.18))
                    .blendMode(.multiply)
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.65),
                        Color.black.opacity(0.35),
                        Color.black.opacity(0.9)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .clipped()
    }

    /// The session's status as a pill in the meta row, in its colour.
    private var heroStatusPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
                .symbolEffect(.pulse, options: .repeating, isActive: session.status == .inProgress)
            Text(session.status.title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        // On the Mac the pill sits on the window's glass, not a coloured hero.
        .foregroundStyle(FilmRoom.isOn ? Color.primary : Color.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background {
            Capsule().fill(statusColor.opacity(FilmRoom.isOn ? 0.16 : 0.28))
        }
        .filmGlass(.regular, in: Capsule())
    }
    
    // MARK: - Hero Background
    /// The program's colour with court lines (CardCourtBackground). Session
    /// headers used to be random Unsplash photos — third-party content App
    /// Review rejected (4.1(a), October 2026); stored URLs are ignored.
    private var heroMapBackground: some View {
        CardCourtBackground(color: programColor, style: CourtArtStyle(session.sessionType))
    }
    
    private func heroMetaPill(icon: String, value: String) -> some View {
        Label {
            Text(value)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(FilmRoom.isOn ? Color.primary : Color.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        // Dark scrim under the glass so white text stays readable on
        // bright header images (sky, light hardwood, etc.). Mirrors the
        // pattern used by the floating nav buttons earlier in this file —
        // without it, `.filmGlass(.regular)` picks up the underlying
        // photo and the pill can render near-white-on-white.
        .background {
            Capsule().fill(.black.opacity(FilmRoom.isOn ? 0 : 0.35))
        }
        .filmGlass(.regular, in: Capsule())
    }
    
    // MARK: - Tab Content
    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case 0:
            planTab
        case 1:
            attendanceTab
        #if os(iOS)
        case 2:
            gamesTab
        case 3:
            notesTab
        #else
        case 2:
            notesTab
        #endif
        default:
            planTab
        }
    }
    
    // MARK: - Primary Session CTA (Apple Fitness "Start Workout" pattern)
    @ViewBuilder
    private var primarySessionCTA: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        // A scheduled session whose end time is already in the past can't be
        // "started" — the coach was filling in history. Offer Complete /
        // Cancel instead so the SessionEventStatus lands somewhere truthful.
        let isPast = session.endTime < Date()

        switch session.status {
        case .scheduled where isPast:
            if accessMode.canEdit {
                HStack(spacing: 12) {
                    Button(role: .destructive) {
                        showingSkipSheet = true
                    } label: {
                        Label(isChinese ? "没上（跳过）" : "Didn't Happen", systemImage: "forward.fill")
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .controlSize(.large)
                    .tint(.red)

                    Button {
                        completeSession()
                    } label: {
                        Label(isChinese ? "标记已完成" : "Mark Completed", systemImage: "checkmark.circle.fill")
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .controlSize(.large)
                    .tint(.green)
                    .sensoryFeedback(.success, trigger: session.status == .completed)
                }
                // One size for both (Luther, November 2026): "Mark Completed"
                // wrapped to two lines and stood taller than Cancel. One line
                // each, shrinking slightly before it would wrap.
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
        case .scheduled:
            // Upcoming: nothing to press. It starts by itself at its time.
            EmptyView()
        case .inProgress:
            if accessMode.canEdit {
                Button {
                    completeSession()
                } label: {
                    Label(isChinese ? "完成课程" : "Complete Session", systemImage: "checkmark.circle.fill")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 14))
                .controlSize(.large)
                .tint(.green)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .sensoryFeedback(.success, trigger: session.status == .completed)
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Tab Selector (native segmented)
    @ViewBuilder
    private var tabSelector: some View {
        #if targetEnvironment(macCatalyst)
        macTabSelector
        #else
        systemTabSelector
        #endif
    }

    #if targetEnvironment(macCatalyst)
    @Namespace private var macTabPill

    /// The Mac's tab bar (14 Nov 2026, Luther: "increase the height … mac
    /// only"): a segmented control cannot be made taller on Catalyst, so the
    /// same look is drawn — a capsule track, the selected tab a sliding pill —
    /// at 44 pt with larger labels.
    private var macTabSelector: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let tabs = [isChinese ? "计划" : "Plan", isChinese ? "出勤" : "Attend",
                    isChinese ? "比赛" : "Games", isChinese ? "笔记" : "Notes"]
        return HStack(spacing: 4) {
            ForEach(Array(tabs.enumerated()).filter { $0.offset != 2 || showsGamesTab }, id: \.offset) { i, title in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selectedTab = i }
                } label: {
                    Text(title)
                        .font(.body.weight(selectedTab == i ? .semibold : .medium))
                        .foregroundStyle(selectedTab == i ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if selectedTab == i {
                                Capsule()
                                    .fill(Color(.tertiarySystemFill))
                                    .overlay(Capsule().fill(.white.opacity(0.06)))
                                    .matchedGeometryEffect(id: "pill", in: macTabPill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedTab == i ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(height: 44)
        .background(Capsule().fill(Color(.secondarySystemFill)))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .sensoryFeedback(.selection, trigger: selectedTab)
    }
    #endif

    private var systemTabSelector: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        return Picker("Tab", selection: $selectedTab) {
            Text(isChinese ? "计划" : "Plan").tag(0)
            Text(isChinese ? "出勤" : "Attend").tag(1)
            #if os(iOS)
            if showsGamesTab { Text(isChinese ? "比赛" : "Games").tag(2) }
            Text(isChinese ? "笔记" : "Notes").tag(3)
            #else
            Text(isChinese ? "笔记" : "Notes").tag(2)
            #endif
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .sensoryFeedback(.selection, trigger: selectedTab)
    }
    
    // MARK: - Plan Tab
    /// A team practice's target: the skills its team's focus plays need.
    private var teamFocusSkills: [String] {
        guard let teamId = session.curriculum.teamId,
              let team = dataManager.teams.first(where: { $0.id == teamId }) else { return [] }
        let book = team.playbook
        return book.skills(in: book.focusPlays)
    }

    // MARK: - Tracked shooting add-ons (20 Nov 2026)

    /// The tracked shooting drills in this plan, in plan order, once each —
    /// and any drill that has RESULTS here even if it has left the plan
    /// (results are never hidden).
    private var trackedDrillsInPlan: [ShootingDrill] {
        var seen = Set<ShootingDrill>()
        let inPlan = (session.curriculum.warmupDrillIds + session.curriculum.skillDrillIds).compactMap { id in
            ShootingDrill.allCases.first(where: { $0.drillId == id })
        }
        let withResults = session.curriculum.shooting.filter { $0.hasResults }.map(\.setup.drill)
        return (inPlan + withResults).filter { seen.insert($0).inserted }
    }

    /// Who logs: those marked present once roll call has started, else
    /// everyone expected.
    private var shootingRoster: [Student] {
        let present = enrolledStudents.filter { session.actualAttendeeIds.contains($0.id) }
        let list = present.isEmpty ? enrolledStudents : present
        return list.sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    private func shootingRunBinding(_ drill: ShootingDrill) -> Binding<ShootingRun> {
        Binding(
            get: { session.curriculum.shooting.first { $0.setup.drill == drill }
                ?? ShootingRun(setup: .remembered(drill)) },
            set: { updated in
                if let i = session.curriculum.shooting.firstIndex(where: { $0.setup.drill == drill }) {
                    session.curriculum.shooting[i] = updated
                } else {
                    session.curriculum.shooting.append(updated)
                }
                // Field-level: only the results, never the whole session.
                dataManager.setSessionShooting(sessionId: session.id, runs: session.curriculum.shooting)
            })
    }

    /// Tracked drills with results here that have LEFT the plan: one small
    /// row each, so results are never hidden. Drills in the plan carry their
    /// tracker on their own row (`drillRow`).
    @ViewBuilder
    private var shootingAddOns: some View {
        let inPlan = Set(session.curriculum.warmupDrillIds + session.curriculum.skillDrillIds)
        let orphans = trackedDrillsInPlan.filter { !inPlan.contains($0.drillId) }
        let customOrphans = session.curriculum.tracked.filter { $0.hasResults && !inPlan.contains($0.drillId) }
        if !orphans.isEmpty || !customOrphans.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(LocalizationManager.shared.currentLanguage == .chinese ? "投篮记录（已不在计划中）" : "SHOOTING RESULTS")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                ForEach(orphans) { drill in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(drill.title(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                            .font(.subheadline.weight(.medium))
                        shootingTracker(drill)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
                }
                ForEach(customOrphans) { run in
                    let name = dataManager.drills.first { $0.id == run.drillId }?.localizedName ?? ""
                    VStack(alignment: .leading, spacing: 6) {
                        Text(name).font(.subheadline.weight(.medium))
                        customTracker(run.drillId, name: name)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
                }
            }
        }
    }

    // MARK: The coach's own tracked drills (23 Nov 2026)

    /// The run for a custom tracked drill: the stored one, else a fresh one
    /// with the drill's CURRENT definition.
    private func trackedRunBinding(_ drillId: UUID) -> Binding<TrackedRun> {
        Binding(
            get: {
                session.curriculum.tracked.first { $0.drillId == drillId }
                    ?? TrackedRun(drillId: drillId,
                                  definition: dataManager.drills.first { $0.id == drillId }?.tracking ?? TrackDefinition())
            },
            set: { updated in
                if let i = session.curriculum.tracked.firstIndex(where: { $0.drillId == drillId }) {
                    session.curriculum.tracked[i] = updated
                } else {
                    session.curriculum.tracked.append(updated)
                }
                session.curriculum.tracked.removeAll { !$0.hasResults }
                dataManager.setSessionTracking(sessionId: session.id, runs: session.curriculum.tracked)
            })
    }

    private func customTracker(_ drillId: UUID, name: String) -> some View {
        CustomTrackerLine(drillId: drillId, run: trackedRunBinding(drillId).wrappedValue, students: shootingRoster,
                          sessionDate: session.startTime, allSessions: dataManager.sessionEvents,
                          canEdit: accessMode.canEdit) { newRound in
            HapticFeedback.impact(.light)
            stationNewRound = newRound
            customStation = CustomStation(id: drillId, name: name)
        }
    }

    private func shootingTracker(_ drill: ShootingDrill) -> some View {
        ShootingTrackerLine(drill: drill, run: shootingRunBinding(drill).wrappedValue, students: shootingRoster,
                            sessionDate: session.startTime, allSessions: dataManager.sessionEvents,
                            canEdit: accessMode.canEdit) { newRound in
            HapticFeedback.impact(.light)
            stationNewRound = newRound
            stationDrill = drill
        }
    }

    /// A game's plays read as calls by situation, with the planned defense.
    private var gameCalls: SessionPlanPlaysSection.Calls? {
        guard session.sessionType == .game else { return nil }
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        let plan = session.curriculum.gamePlan ?? GamePlan()
        let note = plan.defenseNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = [plan.defense?.title(chinese: chinese), note.isEmpty ? nil : note].compactMap { $0 }
        return .init(playbook: session.curriculum.teamId.flatMap { id in dataManager.teams.first { $0.id == id } }?.playbook,
                     defense: parts.isEmpty ? nil : parts.joined(separator: " — "))
    }

    /// This session's place in the Guide, when its plan follows it.
    /// "Phase 6: …", or for one of the Guide's own phases its number IN THE
    /// GUIDE — the header read "Phase 6" over a Guide bar reading "Phase 3".
    private func phaseLine(_ phase: MicroCycle, separator: String) -> String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        if let n = parentProgram?.skillTargets?.guide?.guidePhaseIds.first(where: { $0.value == phase.id })?.key {
            return (zh ? "指南第 \(n) 阶段" : "Guide phase \(n)") + separator + phase.title
        }
        return (zh ? "阶段 \(phase.phaseNumber)" : "Phase \(phase.phaseNumber)") + separator + phase.title
    }

    private var guideContext: GuideSessionContext? {
        GuideSessionContext.make(session, programs: dataManager.programs)
    }

    private func guideNote(_ text: String) -> some View {
        Text(text)
            .font(.footnote).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, -4)
    }

    /// The Guide's ladder for one plan drill: "Ball handling and dribbling 3 ·
    /// step 1 of 12", and on the open row what moving the group on does.
    private func guideStep(for drill: DrillItem) -> (ctx: GuideSessionContext, activity: GuideFill.Activity)? {
        guard let ctx = guideContext, let a = ctx.byDrill[drill.id], a.role == "technical" else { return nil }
        return (ctx, a)
    }

    @ViewBuilder
    private func guideLadderBox(_ ctx: GuideSessionContext, _ a: GuideFill.Activity) -> some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let ladder = ctx.ladder(a)
        let level = a.seriesLevel ?? 1
        let skill = a.rung.map { Guide.shared.rungLabel($0, age: ctx.age, chinese: zh) } ?? ""
        VStack(alignment: .leading, spacing: 6) {
            Label(zh ? "训练指南的技能阶梯" : "The Guide's skill ladder", systemImage: "stairs")
                .font(.caption.weight(.bold)).foregroundStyle(Color.accentColor)
            if ladder.count > 1 {
                Text(zh ? "这是「\(skill)」阶梯 \(ladder.count) 步中的第 \(level) 步。全组大多数人做到了，就让全组进入下一步：之后还没上、也没改过的课会换成下一步的训练。已上的课不变。"
                        : "This is step \(level) of \(ladder.count) on the \(skill) ladder. When most of the group can do it, move the group on: the upcoming sessions you have not changed switch to the next step. Sessions already held stay as they were.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if level < ladder.count {
                    let next = ladder[level]
                    Text((zh ? "下一步：" : "Next step: ") + next.displayName)
                        .font(.caption.weight(.semibold))
                    if accessMode.canEdit, let programId = ctx.programId, let rung = a.rung {
                        Button {
                            dataManager.moveGuideSeries(programId: programId, rung: rung, by: 1, levels: ladder.count)
                            refreshSessionFromStore()
                        } label: {
                            Label(zh ? "全组已掌握 · 进入下一步" : "Group has it · next step", systemImage: "arrow.up.right.circle.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .accessibilityIdentifier("guide.ladder.next")
                    }
                } else {
                    Text(zh ? "这是阶梯的最后一步。" : "This is the ladder's last step.")
                        .font(.caption.weight(.semibold))
                }
            } else {
                Text(zh ? "「\(skill)」只有这一个训练。" : "\(skill) has this one drill.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide.ladder")
    }

    private var planTab: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                if session.sessionType == .game {
                    // A team's GAME: its plan (opponent, lineup, keys) on top.
                    SessionGamePlanCard(session: $session, canEdit: accessMode.canEdit)
                } else if let teamId = session.curriculum.teamId {
                    // A team practice plans from its TEAM (focus plays, their
                    // roles' drills), not from age · level · phase.
                    SessionTeamPlanCard(
                        teamId: teamId,
                        rosterIds: AttendanceMath.expectedIds(of: session, programs: dataManager.programs) + session.curriculum.coachIds,
                        durationMinutes: session.durationMinutes,
                        canEdit: accessMode.canEdit,
                        curriculum: $session.curriculum,
                        onChange: saveSession)
                } else if guideContext != nil {
                    // A class following the Guide plans from its pathway, not
                    // from Generate Plan (1 Dec 2026).
                    GuideSessionCard(session: session, canEdit: accessMode.canEdit,
                                     onChange: refreshSessionFromStore)
                } else if accessMode.canEdit {
                    generatePlanButton
                }

                // What the kind of session does (4 Dec 2026).
                if session.sessionType == .gamePrep {
                    GamePrepCard(session: $session, canEdit: accessMode.canEdit, onChange: saveSession)
                }
                if session.sessionType == .assessment {
                    AssessmentCard(session: $session, canEdit: accessMode.canEdit,
                                   students: enrolledStudents, onChange: saveSession)
                }

                // What the plan trains vs what it should (November 2026).
                // Not on a private lesson (20 Nov 2026, Luther: plan balance
                // and plays are not relevant there).
                // Nor on a GAME (24 Nov 2026, Luther: "plan balance, warmup
                // and skills is actually useless here") — a game keeps only a
                // short pre-game warm-up, without minutes.
                // Nor on a scrimmage or recovery (4 Dec 2026): no skills
                // block, nothing to balance.
                if !isPrivateSession, session.sessionType.hasSkillsBlock {
                SessionPlanDashboard(
                    curriculum: session.curriculum,
                    drills: dataManager.drills,
                    teams: dataManager.teams,
                    phaseFocus: guideContext != nil ? [] : (parentPhase?.focus ?? []),
                    skillTargets: parentProgram?.skillTargets,
                    teamSkills: teamFocusSkills,
                    groupRatings: DrillPlanGenerator.groupRatings(
                        students: AttendanceMath.expectedIds(of: session, programs: dataManager.programs)
                            .compactMap { id in dataManager.students.first { $0.id == id } },
                        players: dataManager.players),
                    canEdit: accessMode.canEdit,
                    onFind: { axis in
                        drillPickerRequest = DrillPickerRequest(section: .main, attribute: axis)
                    })
                }

                // Warmup (a game's short pre-game routine comes last, under
                // the calls).
                let guideCtx = guideContext
                if session.sessionType != .game {
                curriculumSection(
                    title: guideCtx != nil ? (isChinese ? "热身 · 第一部分" : "WARM-UP · BLOCK 1") : session.sessionType == .recovery ? (isChinese ? "轻松练习" : "LIGHT WORK") : (isChinese ? "热身" : "WARMUP"),
                    icon: "flame.fill",
                    color: Color.accentColor,
                    drillIds: session.curriculum.warmupDrillIds,
                    minutes: session.curriculum.warmupMinutes,
                    section: .warmup
                )
                if guideCtx != nil {
                    guideNote(isChinese ? "然后：教练自选一个小游戏。" : "Then a small game of your choice.")
                }
                }

                // Skills (not on a scrimmage or recovery unless it already
                // holds drills)
                if session.sessionType != .game,
                   session.sessionType.hasSkillsBlock || !session.curriculum.skillDrillIds.isEmpty {
                curriculumSection(
                    title: guideCtx != nil ? (isChinese ? "技能 · 第二部分" : "SKILLS · BLOCK 2") : (isChinese ? "技能" : "SKILLS"),
                    icon: "figure.basketball",
                    color: Color.accentColor,
                    drillIds: session.curriculum.skillDrillIds,
                    minutes: session.curriculum.skillsMinutes,
                    section: .main
                )
                }

                // Block 3, the game (2 Dec 2026, Luther: the Guide's game
                // belongs in the plan, not only in the Guide card).
                if let guideCtx, session.sessionType != .game {
                curriculumSection(
                    title: isChinese ? "比赛 · 第三部分" : "GAME · BLOCK 3",
                    icon: "sportscourt.fill",
                    color: Color.accentColor,
                    drillIds: session.curriculum.gameDrillIds,
                    minutes: session.curriculum.gameMinutes,
                    section: .cooldown
                )
                if !guideCtx.lookFor.isEmpty {
                    guideNote((isChinese ? "观察重点：" : "Look for: ")
                              + Array(NSOrderedSet(array: guideCtx.lookFor.map { Guide.shared.rungLabel($0, age: guideCtx.age, chinese: isChinese) })).compactMap { $0 as? String }.joined(separator: " · "))
                }
                }

                // Tracked drills with results that left the plan.
                shootingAddOns

                // Plays from the Hub's library this session runs.
                if !isPrivateSession {
                SessionPlanPlaysSection(
                    plays: $session.curriculum.plays,
                    canEdit: accessMode.canEdit,
                    color: Color.accentColor,
                    onChange: saveSession,
                    teamId: session.curriculum.teamId,
                    calls: gameCalls,
                    rules: gameCalls == nil ? $session.curriculum.rules : nil,
                    ruleAge: parentProgram.map { DrillPlanGenerator.libraryAge(for: $0.ageGroup) }
                )
                } else {
                    // A private session's clips: footage from Photos to plan
                    // with and to check while coaching.
                    ClipsCard(owner: .session(session.id), canEdit: accessMode.canEdit)
                }

                if session.sessionType == .game {
                curriculumSection(
                    title: isChinese ? "赛前热身" : "PRE-GAME WARM-UP",
                    icon: "flame.fill",
                    color: Color.accentColor,
                    drillIds: session.curriculum.warmupDrillIds,
                    minutes: session.curriculum.warmupMinutes,
                    section: .warmup
                )
                }

                Spacer(minLength: 100)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .sheet(item: $selectedDrillForDetail) { drill in
            NavigationStack {
                DrillDetailView(drill: drill)
                    .environmentObject(dataManager)
            }
        }
        .sheet(item: $customStation) { station in
            CustomTrackStationSheet(drillId: station.id, drillName: station.name, all: trackedRunBinding(station.id),
                                    students: shootingRoster, sessionDate: session.startTime,
                                    allSessions: dataManager.sessionEvents, canEdit: accessMode.canEdit,
                                    newRound: stationNewRound)
                .environmentObject(dataManager)
                .presentationSizing(.page)
        }
        .sheet(item: $stationDrill) { drill in
            ShootingStationSheet(drill: drill, run: shootingRunBinding(drill), students: shootingRoster,
                                 sessionDate: session.startTime, allSessions: dataManager.sessionEvents,
                                 canEdit: accessMode.canEdit, newRound: stationNewRound)
                .environmentObject(dataManager)
                .presentationSizing(.page)
        }
        .fullScreenCover(item: $plannerMediaViewer) { target in
            // Resolve the drill out of the latest dataManager state so the
            // viewer reflects any media edits made elsewhere while planning.
            if let drill = dataManager.drills.first(where: { $0.id == target.drillId }) {
                DrillMediaViewer(media: DrillDrawingMedia.viewerMedia(drill.media), initialIndex: target.index)
            } else {
                EmptyView()
            }
        }
        .sheet(item: $plannerDrawing) { media in
            if let drawing = DrillDrawingMedia.drawing(for: media) {
                DrillDrawingSheet(title: dataManager.drills.first { $0.id == media.drillId }?.localizedName ?? "",
                                  drawing: drawing)
            }
        }
        .sheet(item: $drillPickerRequest) { request in
            SmartDrillPickerSheet(
                session: $session,
                section: request.section,
                program: parentProgram,
                phase: parentPhase,
                students: enrolledStudents,
                allDrills: dataManager.drills,
                currentCoachId: currentCoachId,
                onSave: saveSession,
                attribute: request.attribute
            )
        }
    }
    
    // MARK: - Generate Plan Button (auto-fill / regenerate via DrillPlanGenerator)

    /// Pinned at the top of the Plan tab. When the curriculum is empty it
    /// reads "Generate Plan"; once populated it shifts to the discreet
    /// "Regenerate" so a fresh mix is one tap away. Runs synchronously — the
    /// generator scores deterministically against the in-memory drill cache,
    /// finishes in milliseconds.
    @ViewBuilder
    private var generatePlanButton: some View {
        generatePlanButtonContent
            .sheet(isPresented: $showingGenerateSheet) {
                PlanGenerateSheet(context: planContext, hasPlan: session.curriculum.totalDrillCount > 0) { options in
                    generatePlanFromLibrary(options: options)
                }
            }
    }

    @ViewBuilder
    private var generatePlanButtonContent: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let isEmpty = session.curriculum.totalDrillCount == 0

        if isEmpty {
            Button {
                showingGenerateSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                    Text(isChinese ? "自动生成计划" : "Generate Plan")
                    Spacer()
                    Text(isChinese ? "基于年龄/水平/阶段" : "Age · Level · Phase")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
                .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: session.curriculum.totalDrillCount)
        } else {
            HStack(alignment: .firstTextBaseline) {
                // What the engine read and decided — shown after it ran.
                if let rationale = planRationale {
                    Label(rationale.summary, systemImage: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("plan.rationale")
                }
                Spacer()
                Button {
                    showingGenerateSheet = true
                } label: {
                    Label(isChinese ? "重新生成" : "Regenerate",
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(Color.accentColor)
                .sensoryFeedback(.impact(weight: .light), trigger: session.curriculum.totalDrillCount)
            }
            .padding(.horizontal, 4)
        }
    }

    /// What the engine reads for this session.
    private var planContext: DrillPlanGenerator.Context {
        // Every earlier session of this program: the engine reads its plans
        // to decide what to review and what to introduce.
        let history: [SessionEvent] = {
            guard let pid = session.programId else { return [] }
            return dataManager.sessionEvents.filter { $0.programId == pid && $0.id != session.id }
        }()
        let players = enrolledStudents.compactMap { dataManager.player(for: $0.id) }
        return DrillPlanGenerator.Context(
            session: session,
            program: parentProgram,
            phase: parentPhase,
            enrolledStudents: enrolledStudents,
            players: players,
            allDrills: dataManager.drills,
            programHistory: history
        )
    }

    private func generatePlanFromLibrary(options: DrillPlanGenerator.Options = .init()) {
        let result = DrillPlanGenerator.generatePlan(in: planContext, options: options)
        // Preserve the coach's hand-typed notes and chosen plays.
        var merged = result.curriculum
        if let existingNotes = session.curriculum.notes, !existingNotes.isEmpty {
            merged.notes = existingNotes
        }
        merged.plays = session.curriculum.plays
        merged.rules = session.curriculum.rules
        // The coaches playing in a scrimmage, the team and the game plan are
        // not part of a generated plan: they stay (Generate dropped the
        // coaches from a scrimmage or game-prep session).
        merged.coachIds = session.curriculum.coachIds
        merged.teamId = session.curriculum.teamId
        merged.gamePlan = session.curriculum.gamePlan
        merged.prep = session.curriculum.prep
        merged.bonus = session.curriculum.bonus
        // Tracked shooting drills stay in the plan, and their results stay
        // (the old Regenerate dropped both).
        let tracked = Set(ShootingDrill.allCases.map(\.drillId))
            .union(dataManager.drills.filter { $0.tracking != nil }.map(\.id))
        for id in session.curriculum.warmupDrillIds where tracked.contains(id) && !merged.warmupDrillIds.contains(id) {
            merged.warmupDrillIds.append(id)
        }
        for id in session.curriculum.skillDrillIds where tracked.contains(id) && !merged.skillDrillIds.contains(id) {
            merged.skillDrillIds.append(id)
        }
        merged.shooting = session.curriculum.shooting
        merged.tracked = session.curriculum.tracked
        merged.guideRatings = session.curriculum.guideRatings
        merged.clips = session.curriculum.clips
        session.curriculum = merged
        planRationale = result.rationale
        saveSession()
        HapticFeedback.notification(.success)
    }

    private func curriculumSection(title: String, icon: String, color: Color, drillIds: [UUID], minutes: Int, section: CurriculumSection) -> some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let actualDuration = sectionDuration(for: section)
        
        return VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Label {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                } icon: {
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(color)
                }

                Spacer()

                // Duration chip (a game's pre-game warm-up has no minutes)
                if session.sessionType != .game {
                Text(isChinese ? "\(actualDuration) 分钟" : "\(actualDuration) min")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .filmGlass(.regular, in: Capsule())
                    .contentTransition(.numericText())
                }

                // + menu
                if accessMode.canEdit {
                    // + opens the library at once (23 Nov 2026, Luther: no
                    // "From Library / Quick Text" choice). Quick Text is a
                    // long press on the +.
                    Button {
                        drillPickerRequest = DrillPickerRequest(section: section, attribute: nil)
                    } label: {
                        Image(systemName: "plus")
                            .font(.footnote.weight(.bold))
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .tint(color)
                    .contextMenu {
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showingInlineDrillInputFor = showingInlineDrillInputFor == section ? nil : section
                            }
                        } label: {
                            Label(isChinese ? "快速文本" : "Quick Text", systemImage: "text.cursor")
                        }
                    }
                    .accessibilityLabel(isChinese ? "添加训练" : "Add drills")
                    .accessibilityIdentifier("plan.add.\(section == .warmup ? "warmup" : section == .main ? "skills" : "game")")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)
            
            // Inline text input
            if showingInlineDrillInputFor == section && accessMode.canEdit {
                HStack(spacing: 8) {
                    TextField(
                        isChinese ? "输入训练名称..." : "Enter drill name...",
                        text: Binding(
                            get: { inlineDrillTextBySection[section] ?? "" },
                            set: { inlineDrillTextBySection[section] = $0 }
                        )
                    )
                    .font(.footnote)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(.quaternary, in: .rect(cornerRadius: 10))
                    .onSubmit { addInlineTextDrill(section: section) }

                    Button {
                        addInlineTextDrill(section: section)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.footnote.weight(.bold))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .tint(color)

                    Button {
                        withAnimation { showingInlineDrillInputFor = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.bold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .tint(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Drills
            if drillIds.isEmpty {
                HStack {
                    Text(isChinese ? "点击 + 添加训练" : (FilmRoom.isOn ? "Click + to add drills" : "Tap + to add drills"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(drillIds.enumerated()), id: \.element) { index, drillId in
                        if let drill = dataManager.drills.first(where: { $0.id == drillId }) {
                            drillRow(drill: drill, color: color, section: section, index: index, totalCount: drillIds.count)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { planRowHeights[drillId] = $0 }
                                // The row being carried rides with the finger above the others.
                                .background(planDragId == drillId
                                            ? AnyShapeStyle(Color.filmCard.opacity(0.95)) : AnyShapeStyle(Color.clear),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .shadow(color: .black.opacity(planDragId == drillId ? 0.3 : 0), radius: 10, y: 4)
                                .offset(y: planDragId == drillId ? planDragOffset : 0)
                                .zIndex(planDragId == drillId ? 1 : 0)
                                .transaction { if planDragId == drillId { $0.animation = nil } }
                            if drillId != drillIds.last {
                                Divider().padding(.leading, 60)
                            }
                        }
                    }
                }
            }
        }
        .filmGlass(.regular, in: .rect(cornerRadius: 16))
    }

    private func drillRow(drill: DrillItem, color: Color, section: CurriculumSection, index: Int, totalCount: Int) -> some View {
        let isExpanded = expandedDrillId == drill.id
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        
        return VStack(spacing: 0) {
            // Main row
            HStack(spacing: 12) {
                if accessMode.canEdit {
                    // DRAG TO REORDER (25 Nov 2026, Luther): the grip was only
                    // a picture. Press it and carry the drill up or down its block.
                    Image(systemName: "line.3.horizontal")
                        .font(.caption2)
                        .foregroundStyle(planDragId == drill.id ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                        .frame(width: 16)
                        .padding(.horizontal, 10).padding(.vertical, 12)
                        .contentShape(Rectangle())
                        // High priority: the page's own scrolling must not take a quick pull on the grip.
                        .highPriorityGesture(planReorderGesture(drill.id, in: section))
                        .padding(.horizontal, -10).padding(.vertical, -12)
                        .accessibilityIdentifier("plan.drag")
                }

                // Lead with the first media thumbnail when present —
                // coaches said visuals make drills easier to recall while
                // planning. Falls back to the category icon tile.
                if let firstMedia = drill.media.min(by: { $0.sortOrder < $1.sortOrder }) {
                    DrillMediaThumb(media: firstMedia, size: 32, cornerRadius: 8)
                } else {
                    Image(systemName: drill.category.icon)
                        .font(.subheadline)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 32, height: 32)
                        .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 8))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(drill.localizedName)
                            .font(.subheadline.weight(.medium))
                        DrillPreferenceMark(preference: drill.preference)
                    }
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let step = guideStep(for: drill), let rung = step.activity.rung {
                        let zh = isChinese
                        let label = Guide.shared.rungLabel(rung, age: step.ctx.age, chinese: zh)
                        let levels = step.activity.seriesLevels ?? 1
                        Label(levels > 1
                              ? (zh ? "\(label) · 第 \(step.activity.seriesLevel ?? 1)/\(levels) 步" : "\(label) · step \(step.activity.seriesLevel ?? 1) of \(levels)")
                              : label, systemImage: "stairs")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .accessibilityIdentifier("guide.step")
                    }
                    HStack(spacing: 6) {
                        Text(isChinese ? "\(drill.durationMinutes) 分钟" : "\(drill.durationMinutes) min")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { i in
                                Circle()
                                    .fill(i < drill.difficulty.level ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(HierarchicalShapeStyle.quaternary))
                                    .frame(width: 5, height: 5)
                            }
                        }

                        if drill.media.count > 1 {
                            Label("\(drill.media.count)", systemImage: "photo.stack")
                                .labelStyle(.titleAndIcon)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                Spacer()

                if session.drillsCompleted.contains(drill.id) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: session.drillsCompleted.contains(drill.id))
                }

                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .padding(.horizontal, accessMode.canEdit ? 10 : 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandedDrillId = isExpanded ? nil : drill.id
                }
            }

            // A tracked shooting drill carries its tracker on its own row.
            if let tracked = ShootingDrill.allCases.first(where: { $0.drillId == drill.id }) {
                shootingTracker(tracked)
                    .padding(.leading, accessMode.canEdit ? 58 : 64)
                    .padding(.trailing, 12)
                    .padding(.bottom, 10)
            } else if drill.tracking != nil || session.curriculum.tracked.contains(where: { $0.drillId == drill.id }) {
                customTracker(drill.id, name: drill.localizedName)
                    .padding(.leading, accessMode.canEdit ? 58 : 64)
                    .padding(.trailing, 12)
                    .padding(.bottom, 10)
            }

            // A media drill's clips, one tap from the coaching player.
            if drill.isMediaDrill, !drill.clips.isEmpty {
                MediaClipsLine(drill: drill)
                    .padding(.leading, accessMode.canEdit ? 58 : 64)
                    .padding(.trailing, 12)
                    .padding(.bottom, 10)
            }
            
            // Expanded inline details
            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    if let step = guideStep(for: drill) {
                        guideLadderBox(step.ctx, step.activity)
                    }
                    // Visuals — compact 84pt carousel so it reads at a
                    // glance while planning without dominating the row.
                    if !drill.media.isEmpty {
                        DrillMediaCarousel(
                            media: drill.media,
                            tileSize: 84,
                            horizontalPadding: 0,
                            onTap: { item, _ in
                                HapticFeedback.impact(.light)
                                // A drawing plays in a popup; photos and
                                // videos open the full-screen viewer.
                                if DrillDrawingMedia.drawing(for: item) != nil {
                                    plannerDrawing = item
                                } else if let idx = DrillDrawingMedia.viewerMedia(drill.media)
                                            .firstIndex(where: { $0.id == item.id }) {
                                    plannerMediaViewer = PlannerMediaViewerTarget(
                                        drillId: drill.id, index: idx
                                    )
                                }
                            },
                            onAdd: nil
                        )
                    }

                    if !drill.description.isEmpty {
                        Text(drill.description)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                    
                    if !drill.instructions.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isChinese ? "步骤" : "Steps")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(Array(drill.instructions.prefix(3).enumerated()), id: \.offset) { idx, step in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(idx + 1).")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    Text(step)
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                }
                            }
                            if drill.instructions.count > 3 {
                                Text(isChinese ? "+\(drill.instructions.count - 3) 更多" : "+\(drill.instructions.count - 3) more")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    // Quick actions
                    HStack(spacing: 8) {
                        Button {
                            selectedDrillForDetail = drill
                        } label: {
                            Label(isChinese ? "详情" : "Details", systemImage: "info.circle")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.mini)
                        .tint(Color.accentColor)

                        Spacer()

                        if accessMode.canEdit {
                            if index > 0 {
                                Button {
                                    withAnimation { moveDrill(from: index, to: index - 1, in: section) }
                                } label: {
                                    Image(systemName: "arrow.up")
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.circle)
                                .controlSize(.mini)
                                .tint(.secondary)
                            }

                            if index < totalCount - 1 {
                                Button {
                                    withAnimation { moveDrill(from: index, to: index + 1, in: section) }
                                } label: {
                                    Image(systemName: "arrow.down")
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.circle)
                                .controlSize(.mini)
                                .tint(.secondary)
                            }

                            // How the engine should use it (19 Nov 2026, Luther).
                            Menu {
                                Picker(isChinese ? "在我的计划里" : "In my plans", selection: Binding(
                                    get: { drill.preference },
                                    set: { dataManager.setDrillPreference(drill.id, $0, reason: drill.preferenceReason) })) {
                                    ForEach(DrillPreference.allCases) { p in
                                        Label(p.title(chinese: isChinese), systemImage: p.icon).tag(p)
                                    }
                                }
                                Button(role: .destructive) {
                                    dataManager.setDrillPreference(drill.id, .never, reason: drill.preferenceReason)
                                    withAnimation {
                                        expandedDrillId = nil
                                        removeDrill(drill.id, from: section)
                                    }
                                } label: {
                                    Label(isChinese ? "不再使用，并从计划移除" : "Never use, and take it out",
                                          systemImage: "nosign")
                                }
                            } label: {
                                Label(isChinese ? "评价" : "Rate", systemImage: drill.preference == .normal ? "hand.thumbsup" : drill.preference.icon)
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.mini)
                            .accessibilityIdentifier("plan.rateDrill")

                            Button(role: .destructive) {
                                withAnimation {
                                    expandedDrillId = nil
                                    removeDrill(drill.id, from: section)
                                }
                            } label: {
                                Label(isChinese ? "移除" : "Remove", systemImage: "trash")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.mini)
                        }
                    }
                }
                .padding(.horizontal, accessMode.canEdit ? 58 : 64)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(isExpanded ? AnyShapeStyle(Color.accentColor.opacity(0.06)) : AnyShapeStyle(Color.clear))
    }

    private func createAndAttachDrill(
        title: String,
        steps: [String],
        details: String,
        duration: Int,
        difficulty: DifficultyLevel,
        section: CurriculumSection,
        visibility: DrillLibraryVisibility,
        quickNote: Bool
    ) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }

        let visibilityTag = visibility == .shared ? "visibility:shared" : "visibility:private"
        let ownerTag = "owner:\(currentCoachId.uuidString)"
        var tags = [visibilityTag, ownerTag]
        if quickNote { tags.append("quick-note") }

        let newDrill = DrillItem(
            name: cleanTitle,
            category: categoryForSection(section),
            difficulty: difficulty,
            durationMinutes: max(duration, 1),
            description: details,
            instructions: steps,
            tags: tags
        )

        dataManager.addDrill(newDrill)

        switch section {
        case .warmup:
            session.curriculum.warmupDrillIds.append(newDrill.id)
        case .main:
            session.curriculum.skillDrillIds.append(newDrill.id)
        case .cooldown:
            session.curriculum.gameDrillIds.append(newDrill.id)
        }

        saveSession()
    }

    private func categoryForSection(_ section: CurriculumSection) -> DrillCategory {
        switch section {
        case .warmup: return .warmup
        case .main: return .skills
        case .cooldown: return .cooldown
        }
    }
    
    private func removeDrill(_ drillId: UUID, from section: CurriculumSection) {
        switch section {
        case .warmup:
            session.curriculum.warmupDrillIds.removeAll { $0 == drillId }
        case .main:
            session.curriculum.skillDrillIds.removeAll { $0 == drillId }
        case .cooldown:
            session.curriculum.gameDrillIds.removeAll { $0 == drillId }
        }
        saveSession()
    }
    
    private func sectionDuration(for section: CurriculumSection) -> Int {
        let drillIds: [UUID]
        switch section {
        case .warmup: drillIds = session.curriculum.warmupDrillIds
        case .main: drillIds = session.curriculum.skillDrillIds
        case .cooldown: drillIds = session.curriculum.gameDrillIds
        }
        return drillIds.compactMap { id in
            dataManager.drills.first { $0.id == id }?.durationMinutes
        }.reduce(0, +)
    }
    
    // MARK: - Drill Reordering

    private func planIds(_ section: CurriculumSection) -> [UUID] {
        switch section {
        case .warmup: return session.curriculum.warmupDrillIds
        case .main: return session.curriculum.skillDrillIds
        case .cooldown: return session.curriculum.gameDrillIds
        }
    }

    private func setPlanIds(_ ids: [UUID], _ section: CurriculumSection) {
        switch section {
        case .warmup: session.curriculum.warmupDrillIds = ids
        case .main: session.curriculum.skillDrillIds = ids
        case .cooldown: session.curriculum.gameDrillIds = ids
        }
    }

    /// The carried row follows the finger; each time it passes the middle of
    /// a neighbour the two swap places (the others slide, a tick is felt).
    /// The order is written once, on letting go.
    private func planReorderGesture(_ id: UUID, in section: CurriculumSection) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                if planDragId != id {
                    planDragId = id
                    planDragConsumed = 0
                    HapticFeedback.impact(.light)
                }
                var ids = planIds(section)
                guard var index = ids.firstIndex(of: id) else { return }
                var offset = value.translation.height - planDragConsumed
                while index < ids.count - 1 {
                    let h = (planRowHeights[ids[index + 1]] ?? 60) + 1
                    guard offset > h * 0.55 else { break }
                    ids.swapAt(index, index + 1); index += 1
                    planDragConsumed += h; offset -= h
                }
                while index > 0 {
                    let h = (planRowHeights[ids[index - 1]] ?? 60) + 1
                    guard offset < -h * 0.55 else { break }
                    ids.swapAt(index, index - 1); index -= 1
                    planDragConsumed -= h; offset += h
                }
                if ids != planIds(section) {
                    HapticFeedback.impact(.selection)
                    withAnimation(.snappy(duration: 0.18)) { setPlanIds(ids, section) }
                }
                planDragOffset = offset
            }
            .onEnded { _ in
                planDragId = nil
                withAnimation(.snappy(duration: 0.2)) { planDragOffset = 0 }
                planDragConsumed = 0
                saveSession()
            }
    }

    private func moveDrill(from sourceIndex: Int, to destIndex: Int, in section: CurriculumSection) {
        switch section {
        case .warmup:
            guard sourceIndex < session.curriculum.warmupDrillIds.count else { return }
            let id = session.curriculum.warmupDrillIds.remove(at: sourceIndex)
            session.curriculum.warmupDrillIds.insert(id, at: min(destIndex, session.curriculum.warmupDrillIds.count))
        case .main:
            guard sourceIndex < session.curriculum.skillDrillIds.count else { return }
            let id = session.curriculum.skillDrillIds.remove(at: sourceIndex)
            session.curriculum.skillDrillIds.insert(id, at: min(destIndex, session.curriculum.skillDrillIds.count))
        case .cooldown:
            guard sourceIndex < session.curriculum.gameDrillIds.count else { return }
            let id = session.curriculum.gameDrillIds.remove(at: sourceIndex)
            session.curriculum.gameDrillIds.insert(id, at: min(destIndex, session.curriculum.gameDrillIds.count))
        }
        saveSession()
    }
    
    // State for adding athletes from attendance
    @State private var showingAddAthleteSheet = false
    /// Athletes picked in Add Athlete on a group session, waiting for "this
    /// session only" or "the class too" (4 Dec 2026, Luther).
    @State private var pendingAddIds: [UUID] = []
    @State private var addResultMessage: String?
    
    // MARK: - Attendance Tab

    #if os(iOS)
    /// The roster as a non-scrolling List sized to its rows. A List, because
    /// `.swipeActions` only fire on List rows: in the old LazyVStack the
    /// Excuse / Clear / Refund swipes were inert and the long-press menu was
    /// the only way to reach them. Only the roster is a List — the hero above
    /// stays in the page's ScrollView, where its glass and chips render as
    /// designed. Rows report their height so the List is exactly as tall as
    /// the stack it replaced.
    @ViewBuilder
    private var attendanceRoster: some View {
        // The Mac workspace's roster is a narrow column: the list, not the grid.
        if pageSizeClass == .regular && !isWorkspace {
            attendanceGrid
        } else {
            attendanceList
                // The Mac workspace's rows are panes already.
                .background(isWorkspace && FilmRoom.isOn ? Color.clear : Color.filmCard)
        }
    }

    /// iPad / Mac (14 Nov 2026, Luther: "instead of a list with barely
    /// visible names, a double row list with larger player names and
    /// pictures"): two columns of cards — 56 pt photo, the name large, the
    /// second name and the mark under it, the same three-position control.
    /// No swipes here, so Photo is in the card's menu.
    private var attendanceGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(enrolledStudents) { student in
                attendanceCard(student: student)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        // Two cards across: under ~420 pt each, the names and the control
        // do not fit on one line.
        .onGeometryChange(for: Bool.self) { ($0.size.width - 44) / 2 < 420 } action: { attendanceCardsStacked = $0 }
    }

    private func attendanceCard(student: Student) -> some View {
        let mark: AttendanceMark = session.effectiveAttendanceMark(for: student.id)
        let control = AttendanceMarkControl(mark: mark) { newMark in
            setAttendanceState(for: student.id, state: newMark)
        }
        .disabled(!accessMode.canTakeAttendance)
        let avatar = ZStack(alignment: .bottomTrailing) {
            StudentAvatarView(student: student, size: 56)
            Circle()
                .fill(mark.tint)
                .frame(width: 18, height: 18)
                .overlay(Image(systemName: mark.icon).font(.system(size: 9, weight: .bold)).foregroundColor(.white))
                .overlay(Circle().strokeBorder(Color.filmCard, lineWidth: 2))
                .offset(x: 2, y: 2)
        }
        let names = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(student.primaryDisplayName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                MedicalFlag(studentId: student.id)
            }
            if let second = student.secondaryNameLine {
                Text(second)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        let status = Text(mark.label(isChinese: isChinese))
            .font(.caption.weight(.semibold))
            .foregroundStyle(mark == .unmarked ? Color.secondary : mark.tint)
        return Group {
            if attendanceCardsStacked {
                // A narrow card (an iPad upright): the control beside the
                // names cut "Liú Chén Lín" to "Liú Chén…" (25 Nov 2026,
                // Luther). The names get the card's width; the status, the
                // focus and the control sit on the line under them.
                VStack(alignment: .leading, spacing: 10) {
                    Button { selectedStudentForPeep = student } label: {
                        HStack(spacing: 14) {
                            avatar
                            names
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            status
                            AthleteFocusLine(studentId: student.id, font: .caption)
                        }
                        Spacer(minLength: 8)
                        control
                    }
                }
            } else {
                HStack(spacing: 14) {
                    Button { selectedStudentForPeep = student } label: {
                        HStack(spacing: 14) {
                            avatar
                            VStack(alignment: .leading, spacing: 3) {
                                names
                                status
                                AthleteFocusLine(studentId: student.id, font: .caption)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 8)
                    control
                }
            }
        }
        .padding(14)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(mark == .present ? mark.tint.opacity(0.45) : Color.clear, lineWidth: 1.5)
        )
        .contextMenu {
            if accessMode.canTakeAttendance {
                AttendanceMarkMenu(mark: mark) { newMark in
                    setAttendanceState(for: student.id, state: newMark)
                }
            }
            #if os(iOS) && !targetEnvironment(macCatalyst)
            Button {
                studentForPhoto = student
            } label: {
                Label(isChinese ? "拍照" : "Photo", systemImage: "camera.fill")
            }
            #endif
            if accessMode.canTakeAttendance { removeFromSessionButton(student) }
        }
        .accessibilityIdentifier("attendance.card")
    }

    private var attendanceList: some View {
        let students = enrolledStudents
        // Each row rounded UP to whole points, because that is how tall the
        // List makes its cells. Summing the raw fractions left the frame a
        // sliver short: the last divider was clipped, and the List kept a
        // fraction of scroll range that it re-settled every layout pass (the
        // first row visibly jittered).
        let height = students.reduce(CGFloat(0)) { $0 + (rosterRowHeights[$1.id] ?? 66).rounded(.up) }
        return List {
            ForEach(students) { student in
                attendanceRow(student: student)
                    // The Divider used to be its own stacked element under each
                    // row; reserve its hairline so the roster is as tall as before.
                    .padding(.bottom, 1 / displayScale)
                    .background(alignment: .bottom) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Divider()
                        }
                        .padding(.leading, 66)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { newHeight in
                        rosterRowHeights[student.id] = newHeight
                    }
                    .attendancePageRow(background: Color.filmCard)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        .frame(height: height)
    }

    /// Below the roster: add athlete, session photo, bottom breathing room.
    private var attendanceFooter: some View {
        VStack(spacing: 8) {
            // A scrimmage / game prep with no program can still take coaches.
            if (parentProgram != nil || session.sessionType.takesCoachesAsPlayers) && accessMode.canEdit {
                addAthleteButton
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            sessionPhotoSection
                .padding(.horizontal, 16)
                .padding(.top, 8)

            Spacer(minLength: 100)
        }
    }
    #endif

    private var attendanceTab: some View {
        Group {
            #if os(iOS)
            VStack(spacing: 8) {
                attendanceRoster
                coachesOnRoster

                attendanceFooter
            }
            #else
            VStack(spacing: 0) {
                attendanceStats
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(enrolledStudents) { student in
                            attendanceRow(student: student)
                        }

                        if parentProgram != nil && accessMode.canEdit {
                            addAthleteButton
                        }

                        sessionPhotoSection

                        Spacer(minLength: 100)
                    }
                    .padding(20)
                }
            }
            #endif
        }
        #if os(iOS)
        // Leading swipe → the masked back camera, straight to the shutter
        // (no library, no edit step). The square photo replaces the
        // student's profile picture on capture; cancel changes nothing.
        .fullScreenCover(item: $studentForPhoto) { student in
            ProfilePhotoCamera(backdropHex: dataManager.photoBackdropHex(for: student.id, program: session.programId)) { image in
                if let image { saveProfilePhoto(image, for: student.id) }
                studentForPhoto = nil
            }
        }
        #endif
        .quickPeep(item: $selectedStudentForPeep) { student in
            StudentQuickPeepView(student: student, sessionId: session.id)
        }
        .sheet(isPresented: $showingAddAthleteSheet) {
            // Available pool = all students not already enrolled in this
            // program. Mirrors the legacy `AddAthleteFromAttendanceView`
            // behavior; we just route it through the shared picker now.
            // A private session offers anyone not already expected at it
            // (they join this session only); a group class, anyone not on
            // the program's roster.
            // Group classes too (18 Nov 2026, Luther: enrolled athletes missing
            // from a class could not be found here — the list left out the
            // whole program): anyone not EXPECTED at this class.
            let takenIds = Set(AttendanceMath.expectedIds(of: session, programs: dataManager.programs))
                .union(session.actualAttendeeIds)
            // Without a program there is no roster to join: coaches only.
            // Only the session's organization's athletes (ORGANIZATIONS.md).
            let orgScope = dataManager.organizationScope
            let sessionOrg = orgScope.of(session)
            let available = (parentProgram == nil && !isPrivateSession) ? []
                : dataManager.students.filter { !takenIds.contains($0.id) && orgScope.of($0) == sessionOrg }
            let banner = isPrivateSession
                ? AthletePickerSheet.Banner(
                    title: isChinese ? "仅加入本节课" : "This Session Only",
                    subtitle: isChinese
                        ? "学员会被标记为出席，并从他自己的私教课包扣一节课；不会加入这个训练班"
                        : "They're marked present and one session comes off their own private bundle. They don't join this class.",
                    tint: programColor)
                : AthletePickerSheet.Banner(
                    title: isChinese ? "这节课，或整个训练班" : "This Session, or the Class",
                    subtitle: isChinese
                        ? "选好后再决定：只加入这节课，还是也加入训练班（之后的每节课）"
                        : "Next you choose: this session only, or the class too — every session from now on",
                    tint: programColor
                )
            AthletePickerSheet(
                title: isChinese ? "添加学员" : "Add Athlete",
                students: available,
                accentColor: programColor,
                banner: banner,
                confirmLabel: isChinese ? "添加" : "Add",
                showSelectionCounter: false,
                coaches: coachesToOffer
            ) { ids in
                let coachIds = Set(dataManager.staffCoaches.map(\.id))
                addCoachesToSession(ids.filter { coachIds.contains($0) })
                enrollStudentsFromAttendance(studentIds: ids.filter { !coachIds.contains($0) })
            }
        }
        .confirmationDialog(addScopeTitle, isPresented: Binding(get: { !pendingAddIds.isEmpty },
                                                                set: { if !$0 { pendingAddIds = [] } }),
                            titleVisibility: .visible) {
            Button(isChinese ? "只加入这节课" : "This session only") {
                addPending(toClass: false)
            }
            .accessibilityIdentifier("addAthlete.sessionOnly")
            Button(isChinese ? "这节课，并加入训练班" : "This session and the class") {
                addPending(toClass: true)
            }
            .accessibilityIdentifier("addAthlete.class")
            Button(isChinese ? "取消" : "Cancel", role: .cancel) { pendingAddIds = [] }
        } message: {
            Text(addScopeMessage)
        }
        .sheet(isPresented: $showingSessionPhotoCapture, onDismiss: { rollCallReason = .manual }) {
            RollCallPhotoSheet(programColor: programColor, reason: rollCallReason) { image in
                #if os(iOS)
                if let path = PhotoCaptureManager.shared.saveAttendancePhoto(image, for: session.id) {
                    // Optimistic local update + field-level write. Avoids
                    // the whole-record `saveSession()` overwrite that
                    // previously wiped games/attendance when the local
                    // `@State session` had gone stale.
                    session.attendancePhotoPath = path
                    dataManager.setSessionAttendancePhoto(sessionId: session.id, path: path)
                }
                // Then into Photos, so every device sees it (RollCallPhotos).
                let sessionId = session.id
                Task { @MainActor in
                    guard let reference = await RollCallPhotos.save(image, for: sessionId) else { return }
                    if session.id == sessionId { session.attendancePhotoPath = reference }
                    dataManager.setAttendancePhotoReferences([sessionId: reference])
                }
                #endif
            }
        }
        .fullScreenCover(isPresented: $showingSessionPhotoFullScreen) {
            if let path = session.attendancePhotoPath {
                RollCallPhotoLoader(stored: path) { image in
                    SessionPhotoViewer(image: image) { showingSessionPhotoFullScreen = false }
                } placeholder: { failed in
                    ZStack {
                        Color.black.ignoresSafeArea()
                        if failed {
                            Button(isChinese ? "无法加载照片 · 关闭" : "Unable to load photo · Close") {
                                showingSessionPhotoFullScreen = false
                            }
                            .foregroundStyle(.white)
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                }
            } else {
                EmptyView()
            }
        }
    }
    
    #if os(iOS)
    /// Same writes as Edit Student's photo path: full image + widget/list
    /// thumbnail, through updateStudent. Reads the student fresh from the
    /// store so the swipe never saves a stale copy over newer edits.
    private func saveProfilePhoto(_ image: UIImage, for studentId: UUID) {
        // A cut-out keeps its transparency so its level colour shows behind.
        guard let data = image.profilePhotoData(),
              var student = dataManager.students.first(where: { $0.id == studentId }) else { return }
        student.profileImageData = data
        student.thumbnailImageData = makeProfileThumbnailData(from: data)
        student.updatedAt = Date()
        dataManager.updateStudent(student)
        HapticFeedback.notification(.success)
    }
    #endif

    private var addAthleteButton: some View {
        Button(action: { showingAddAthleteSheet = true }) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(programColor.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .frame(width: 48, height: 48)
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(programColor)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(isChinese ? "添加学员" : "Add Athlete")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(programColor)
                    Text(isPrivateSession
                         ? (isChinese ? "加入本节课（不加入训练班）" : "Add someone to this session only")
                         : (isChinese ? "加入这节课，或整个训练班" : "Add to this session, or to the class"))
                        .font(.system(size: 12))
                        // On the Mac the button's tint made this a dim blue on blue.
                        .foregroundStyle(FilmRoom.isOn ? AnyShapeStyle(Color.filmInk.opacity(0.55)) : AnyShapeStyle(.tertiary))
                        .multilineTextAlignment(.leading)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(programColor.opacity(0.05))
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(programColor.opacity(0.2), lineWidth: 1)
            )
        }
    }
    
    /// Private by the program's TYPE (SessionPrivacy, the one answer).
    private var isPrivateSession: Bool {
        SessionPrivacy.isPrivate(session, programs: dataManager.programs, contracts: dataManager.contracts)
    }

    /// Add Athlete on a PRIVATE session (November 2026, Luther): the athlete
    /// joins THIS session's roster and is marked present — never the program.
    /// Enrolling them there (the group-class behaviour) made a second client
    /// "expected" at every later lesson of the first client's private
    /// program, and inferred absent — charged — when not marked.
    private func addToThisSessionOnly(studentIds: [UUID]) {
        dataManager.addStudentsToSessionOnly(sessionId: session.id, studentIds: studentIds)
        refreshSessionFromStore()
        // The roster is not a live field, so a later save from this copy must
        // carry the new one rather than restore the old.
        if let fresh = dataManager.sessionEvents.first(where: { $0.id == session.id }) {
            session.attendeeIds = fresh.attendeeIds
        }
        HapticFeedback.notification(.success)
    }

    // MARK: Coaches on the floor (scrimmage / game prep)

    /// Organization coaches on this session, as display-only players.
    private var guestCoaches: [Student] {
        session.curriculum.coachIds.compactMap { id in
            dataManager.staffCoaches.first { $0.id == id }?.asGuestPlayer(dataManager: dataManager)
        }
    }

    /// Coaches the Add Athlete sheet offers: only on a scrimmage or game
    /// prep session, and only those not already on it.
    private var coachesToOffer: [Student] {
        guard session.sessionType.takesCoachesAsPlayers else { return [] }
        let taken = Set(session.curriculum.coachIds)
        return dataManager.staffCoaches
            .filter { $0.isActive && !taken.contains($0.id) }
            .map { $0.asGuestPlayer(dataManager: dataManager) }
    }

    private func addCoachesToSession(_ ids: [UUID]) {
        let new = ids.filter { !session.curriculum.coachIds.contains($0) }
        guard !new.isEmpty else { return }
        session.curriculum.coachIds.append(contentsOf: new)
        saveSession()
    }

    private func removeCoachFromSession(_ id: UUID) {
        session.curriculum.coachIds.removeAll { $0 == id }
        saveSession()
    }

    /// The coaches on this session, under the athletes: photo, name, a Coach
    /// tag and a menu to take them off. No attendance mark — a coach is
    /// never charged or counted.
    @ViewBuilder
    private var coachesOnRoster: some View {
        let coaches = guestCoaches
        if !coaches.isEmpty {
            VStack(spacing: 0) {
                ForEach(coaches) { coach in
                    HStack(spacing: 12) {
                        StudentAvatarView(student: coach, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coach.primaryDisplayName)
                                .font(.body.weight(.medium))
                                .lineLimit(1)
                            if let secondary = coach.secondaryNameLine {
                                Text(secondary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Text(isChinese ? "教练" : "Coach")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.indigo, in: .capsule)
                        Spacer(minLength: 6)
                        if accessMode.canEdit {
                            Menu {
                                Button(role: .destructive) { removeCoachFromSession(coach.id) } label: {
                                    Label(isChinese ? "移出本节课" : "Remove from session", systemImage: "minus.circle")
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 36, height: 36)
                            }
                            .accessibilityLabel(isChinese ? "更多" : "More")
                            .accessibilityIdentifier("session.coachRow.more")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("session.coachRow")
                    if coach.id != coaches.last?.id {
                        Divider().padding(.leading, 72)
                    }
                }
            }
            .background(Color.filmCard)
        }
    }

    /// Add Athlete (4 Dec 2026, Luther: "if I add a student at the session
    /// level it should only add them to that session; at the class level, to
    /// all sessions going forward"). A private session: this session only. A
    /// group session: the coach chooses — this session only, or the class too.
    /// It used to ENROL every athlete added here in the class, and mark them
    /// present even on a session days away (charged then, classmates "Absent").
    private func enrollStudentsFromAttendance(studentIds: [UUID]) {
        guard !studentIds.isEmpty else { return }
        if isPrivateSession {
            addToThisSessionOnly(studentIds: studentIds)
            return
        }
        guard parentProgram != nil else { return }
        pendingAddIds = studentIds
    }

    private var addScopeTitle: String {
        let n = pendingAddIds.count
        if n == 1, let s = dataManager.students.first(where: { $0.id == pendingAddIds[0] }) {
            return isChinese ? "把\(s.primaryDisplayName)加到哪里？" : "Add \(s.primaryDisplayName) to…"
        }
        return isChinese ? "把 \(n) 名学员加到哪里？" : "Add \(n) athletes to…"
    }

    private var addScopeMessage: String {
        let started = RosterImpact.hasStarted(session, now: Date())
        let upcoming = parentProgram.map { ProgramSessionSync.upcoming(of: $0.id, in: dataManager.sessionEvents, now: Date()).count } ?? 0
        let mark = started
            ? (isChinese ? "这节课已开始：标记为到场（有课时的话扣 1 节）。" : "This session has started: they're marked present (one session from their balance, if they have one).")
            : (isChinese ? "这节课还没开始：先列入名单，点名时再标记。" : "This session hasn't started: they're on the roster, marked at roll call.")
        let scope = isChinese
            ? "「只加入这节课」：训练班和其他课不变。「并加入训练班」：之后的 \(upcoming) 节课也都有他们。"
            : "This session only: the class and its other sessions are unchanged. With the class: they're also on its \(upcoming) upcoming sessions."
        let games = isChinese ? "他们在其他训练班的比赛数据都保留，照常计入。" : "Their game stats from other classes stay and still count."
        return [mark, scope, games].joined(separator: "\n\n")
    }

    private func addPending(toClass: Bool) {
        let ids = pendingAddIds
        pendingAddIds = []
        guard !ids.isEmpty, let program = parentProgram else { return }
        if toClass {
            dataManager.addStudentsToClassAndSession(sessionId: session.id, programId: program.id, studentIds: ids)
        } else {
            dataManager.addStudentsToSessionOnly(sessionId: session.id, studentIds: ids)
        }
        refreshSessionFromStore()
        // The roster is not a live field: carry the stored one so a later save
        // from this copy does not put the old one back.
        if let fresh = dataManager.sessionEvents.first(where: { $0.id == session.id }) {
            session.attendeeIds = fresh.attendeeIds
        }
        HapticFeedback.notification(.success)
    }

    private var attendanceStats: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let rate = enrolledStudents.isEmpty ? 0 : Double(session.actualAttendeeIds.count) / Double(enrolledStudents.count)

        return HStack(spacing: 0) {
            attendanceStat(
                value: "\(session.actualAttendeeIds.count)",
                label: isChinese ? "到场" : "Present",
                tint: AnyShapeStyle(Color.green)
            )

            Divider().frame(height: 40)

            attendanceStat(
                value: "\(enrolledStudents.count)",
                label: isChinese ? "预期" : "Expected",
                tint: AnyShapeStyle(HierarchicalShapeStyle.primary)
            )

            Divider().frame(height: 40)

            attendanceStat(
                value: "\(Int(rate * 100))%",
                label: isChinese ? "比率" : "Rate",
                tint: rate >= 0.8 ? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.accentColor)
            )
        }
        .padding(.vertical, 14)
        .background(FilmRoom.isOn || isBookSpread ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.filmMaterial))
    }

    private func attendanceStat(value: String, label: String, tint: AnyShapeStyle) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
    
    /// Always-visible "Session photo" block. Empty → CTA button; populated →
    /// thumbnail that opens full-screen, with a Replace button.
    @ViewBuilder
    private var sessionPhotoSection: some View {
        if let photoPath = session.attendancePhotoPath {
            VStack(alignment: .leading, spacing: 10) {
                // The thumbnail itself opens the full-screen viewer — that
                // replaces the old "View" action button and gives the row
                // below enough room so "Replace" / "Export" / "Remove"
                // labels stop wrapping with hyphenation on a phone-sized
                // screen.
                //
                // `.contentShape(.rect(cornerRadius: 14))` constrains the
                // hit-test region to the glassed card outline; without it
                // taps just above the card edge (where the "Add Athlete"
                // row sits) were being captured by this Button.
                Button {
                    showingSessionPhotoFullScreen = true
                } label: {
                    attendancePhotoPreview(photoPath: photoPath)
                }
                .buttonStyle(.plain)
                .contentShape(.rect(cornerRadius: 14))

                HStack(spacing: 8) {
                    Button {
                        showingSessionPhotoCapture = true
                    } label: {
                        Label(isChinese ? "替换" : "Replace", systemImage: "arrow.triangle.2.circlepath.camera")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    #if os(iOS)
                    Button {
                        exportSessionPhotoToLibrary()
                    } label: {
                        if isExportingSessionPhoto {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Label(isChinese ? "导出" : "Export", systemImage: "square.and.arrow.down")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isExportingSessionPhoto)
                    #endif

                    Spacer()

                    // Icon-only destructive button — saves ~70pt vs. a
                    // labeled button and keeps the row from over-packing
                    // once Export was added alongside Replace.
                    Button(role: .destructive) {
                        removeSessionPhoto()
                    } label: {
                        Image(systemName: "trash")
                            .accessibilityLabel(isChinese ? "删除" : "Remove")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.red)
                }
            }
        } else {
            Button {
                showingSessionPhotoCapture = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "camera.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isChinese ? "添加课程照片" : "Add session photo")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(isChinese ? "作为出勤证据" : "Proof of who was present")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
                .background(Color.filmCard, in: .rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
    }

    private func removeSessionPhoto() {
        if let path = session.attendancePhotoPath {
            // This device's copy only — a photo in Photos stays there.
            RollCallPhotos.removeLocalCopy(for: path)
        }
        // Field-level clear instead of `saveSession()` — same reason as the
        // set path above: don't risk a stale snapshot wiping siblings.
        session.attendancePhotoPath = nil
        dataManager.setSessionAttendancePhoto(sessionId: session.id, path: nil)
    }

    #if os(iOS)
    /// Composes the attendance photo with a watermark of coach name, when
    /// the photo was taken, location, present-count and the names of present
    /// students, then saves the result to the user's Photos library. The band
    /// is always Chinese — these photos go to Chinese-reading WeChat groups.
    private func exportSessionPhotoToLibrary() {
        guard !isExportingSessionPhoto, let path = session.attendancePhotoPath else { return }
        isExportingSessionPhoto = true
        HapticFeedback.impact(.light)
        Task { @MainActor in
            guard let basePhoto = await RollCallPhotos.exportImage(for: path) else {
                isExportingSessionPhoto = false
                return
            }
            exportSessionPhoto(basePhoto, path: path)
        }
    }

    private func exportSessionPhoto(_ basePhoto: UIImage, path: String) {

        let presentStudents = dataManager.students.filter { session.actualAttendeeIds.contains($0.id) }
        // ALWAYS CHINESE (19 Nov 2026, Luther: "everything should be in
        // Chinese including the name of the coach") — these photos go to
        // WeChat groups. Students by Chinese name (else their pinyin name).
        let names: [String] = presentStudents.compactMap { student in
            let name = student.primaryName(chinese: true).trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : name
        }
        let nameList = names.joined(separator: "、")

        // The coach's Chinese name: their profile's, else their own row in
        // the organization's, else (nothing in Chinese anywhere) their name.
        let coachName: String = {
            let coach = dataManager.coach
            func chinese(_ s: String?) -> String? {
                guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
                return t
            }
            if let zh = dataManager.myChineseName { return zh }
            // 6 Dec 2026 (Luther: the photo said "Luther mutombo 教练"): also
            // look at the class's own coach and a staff row whose name only
            // starts the same ("Luther" / "Luther Mutombo").
            func folded(_ s: String) -> String {
                s.trimmingCharacters(in: .whitespacesAndNewlines)
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            }
            let mine = folded(coach.name)
            let firstWord = mine.split(separator: " ").first.map(String.init) ?? mine
            let classCoachId = session.programId.flatMap { id in
                dataManager.programs.first { $0.id == id }?.coachId
            }
            let candidates: [StaffCoach?] = [
                dataManager.staffCoaches.first { $0.id == dataManager.loggedInCoachId },
                dataManager.staffCoaches.first { folded($0.name) == mine },
                dataManager.staffCoaches.first { $0.id == classCoachId },
                dataManager.staffCoaches.first {
                    let theirs = folded($0.name)
                    return !firstWord.isEmpty
                        && (theirs.split(separator: " ").first.map(String.init) ?? theirs) == firstWord
                }
            ]
            for candidate in candidates {
                if let zh = chinese(candidate?.chineseName) { return zh }
            }
            return coach.name.trimmingCharacters(in: .whitespacesAndNewlines)
        }()

        // WHEN THE PICTURE WAS TAKEN (19 Nov 2026, Luther: not the session's
        // time) — the photo file is written at the shutter; a photo whose
        // file date cannot be read falls back to now.
        let stamp = PhotoCaptureManager.shared.attendancePhotoTakenDate(from: path) ?? Date()
        let zhLocale = Locale(identifier: "zh_CN")
        let dateFormatter = DateFormatter()
        dateFormatter.locale = zhLocale
        dateFormatter.dateFormat = "yyyy年M月d日 HH:mm"
        let dateText = dateFormatter.string(from: stamp)
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = zhLocale
        weekdayFormatter.dateFormat = "EEEE"  // → "星期日"
        let weekdayText = weekdayFormatter.string(from: stamp)

        let composed = renderWatermarkedAttendancePhoto(
            photo: basePhoto,
            coachName: coachName,
            weekdayText: weekdayText,
            dateText: dateText,
            location: chineseVenueName(for: session.location),
            presentCount: presentStudents.count,
            nameList: nameList
        ) ?? basePhoto

        PhotoCaptureManager.shared.saveImageToPhotoLibrary(composed) { result in
            isExportingSessionPhoto = false
            switch result {
            case .success:
                HapticFeedback.notification(.success)
                showSessionPhotoExportToast(.success)
            case .failure(let error):
                HapticFeedback.notification(.error)
                showSessionPhotoExportToast(.failure(error.localizedDescription))
            }
        }
    }

    /// The venue in CHINESE on the roll-call photo (6 Dec 2026, Luther: the
    /// photo is the internal record behind an attendance claim). The first
    /// of: what the session says, the venue's name in Organization, its
    /// city, its address — that contains Chinese; else the session's own
    /// words (a venue named only in English stays English).
    private func chineseVenueName(for typed: String?) -> String? {
        let typed = typed?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        func hasHanzi(_ s: String?) -> Bool {
            (s ?? "").unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        }
        if hasHanzi(typed) { return typed }
        let folded = typed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let program = session.programId.flatMap { id in dataManager.programs.first { $0.id == id } }
        let programVenue = program?.locationName
        let venue = dataManager.locations.first {
            $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == folded
        } ?? dataManager.locations.first { $0.id == program?.locationId }
        for candidate in [venue?.name, programVenue, venue?.city, venue?.address] where hasHanzi(candidate) {
            return candidate?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return typed.isEmpty ? nil : typed
    }

    private func showSessionPhotoExportToast(_ toast: SessionPhotoExportToast) {
        sessionPhotoExportToast = toast
        let dismissAfter: TimeInterval = (toast == .success) ? 2.0 : 3.0
        DispatchQueue.main.asyncAfter(deadline: .now() + dismissAfter) {
            if sessionPhotoExportToast == toast {
                sessionPhotoExportToast = nil
            }
        }
    }

    /// Renders the watermarked photo via SwiftUI's `ImageRenderer`. Output is
    /// pinned to the source photo's point size via `proposedSize`, and the
    /// watermark band uses `.overlay(alignment: .bottom)` so its content can
    /// never spill past the photo's bottom edge (the truncation bug we hit
    /// when anchoring with a ZStack).
    @MainActor
    private func renderWatermarkedAttendancePhoto(
        photo: UIImage,
        coachName: String,
        weekdayText: String,
        dateText: String,
        location: String?,
        presentCount: Int,
        nameList: String
    ) -> UIImage? {
        let pointSize = photo.size
        guard pointSize.width > 0, pointSize.height > 0 else { return nil }

        let overlay = AttendanceWatermarkOverlay(
            photo: photo,
            coachName: coachName,
            weekdayText: weekdayText,
            dateText: dateText,
            location: location,
            presentCount: presentCount,
            nameList: nameList
        )

        let renderer = ImageRenderer(content: overlay)
        renderer.scale = max(photo.scale, 1)
        renderer.proposedSize = ProposedViewSize(width: pointSize.width, height: pointSize.height)
        renderer.isOpaque = true
        return renderer.uiImage
    }
    #endif

    private func attendancePhotoPreview(photoPath: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label {
                    Text(isChinese ? "考勤照片" : "Attendance Photo")
                        .font(.caption.weight(.semibold))
                } icon: {
                    Image(systemName: "camera.fill")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.green)
            }
            
            // Photo thumbnail - handle both URL and local path
            if photoPath.hasPrefix("http") {
                AsyncImage(url: URL(string: photoPath)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    case .failure:
                        photoErrorPlaceholder
                    @unknown default:
                        EmptyView()
                    }
                }
            } else {
                RollCallPhotoLoader(stored: photoPath) { localImage in
                    Image(uiImage: localImage)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 120)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } placeholder: { failed in
                    if failed {
                        photoErrorPlaceholder
                    } else {
                        ProgressView()
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(14)
        .filmGlass(.regular, in: .rect(cornerRadius: 14))
    }

    private var photoErrorPlaceholder: some View {
        ContentUnavailableView {
            Label(isChinese ? "无法加载照片" : "Unable to load photo", systemImage: "photo")
                .font(.caption)
        }
        .frame(height: 80)
    }
    
    private func attendanceRow(student: Student) -> some View {
        let isPresent = session.actualAttendeeIds.contains(student.id)
        
        // Four states from three stores. The default is UNMARKED — it used to
        // fall through to .absent, which now consumes a session.
        let attendanceState: AttendanceMark = session.effectiveAttendanceMark(for: student.id)
        return HStack(spacing: 10) {
            // Main tappable area - opens Quick Peep
            Button(action: {
                #if targetEnvironment(macCatalyst)
                macPopupTrace("tap quick peep")
                #endif
                selectedStudentForPeep = student
            }) {
                HStack(spacing: 10) {
                    // Avatar with presence indicator
                    ZStack(alignment: .bottomTrailing) {
                        StudentAvatarView(student: student, size: 40)
                        
                        // Status indicator dot
                        Circle()
                            .fill(attendanceState.tint)
                            .frame(width: 12, height: 12)
                            .overlay(
                                Image(systemName: attendanceState.icon)
                                    .font(.system(size: 6, weight: .bold))
                                    .foregroundColor(.white)
                            )
                            .offset(x: 2, y: 2)
                    }
                    
                    // Name info
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(student.primaryDisplayName)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            MedicalFlag(studentId: student.id)
                        }
                        
                        if let chinese = student.secondaryNameLine {
                            Text(chinese)
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }

                        // The switch is off for unmarked, excused AND absent,
                        // so the row says which one it is. Present needs no
                        // caption: the switch is on.
                        if attendanceState != .present {
                            Text(attendanceState.label(isChinese: isChinese))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(attendanceState.tint)
                        }
                        AthleteFocusLine(studentId: student.id)
                    }
                }
            }
            .buttonStyle(.plain)
            
            Spacer()

            // Three-position switch: excused · not marked · present. Left in
            // the middle once roll call starts = absent (AttendanceInference).
            // Same control as the Take Attendance sheet.
            AttendanceMarkControl(mark: attendanceState) { newMark in
                setAttendanceState(for: student.id, state: newMark)
            }
            .disabled(!accessMode.canTakeAttendance)
        }
        .contentShape(Rectangle())
        .contextMenu {
            if accessMode.canTakeAttendance {
                AttendanceMarkMenu(mark: attendanceState) { newMark in
                    setAttendanceState(for: student.id, state: newMark)
                }
                removeFromSessionButton(student)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        #if os(iOS)
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                studentForPhoto = student
            } label: {
                Label(isChinese ? "拍照" : "Photo", systemImage: "camera.fill")
            }
            .tint(Color.accentColor)
        }
        // Trailing: Remove from this session (4 Dec 2026, Luther: unticking
        // in Manage Students was the only way, and it "did not do a thing").
        // Clear and Refund stay off it (October 2026: redundant).
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if accessMode.canTakeAttendance {
                Button {
                    removingFromSession = student
                } label: {
                    Label(isChinese ? "移出" : "Remove", systemImage: "person.badge.minus")
                }
                .tint(.red)
                .accessibilityIdentifier("attendance.remove")
            }
        }
        #endif
    }
    
    // MARK: - Remove from this session

    private func removeFromSessionButton(_ student: Student) -> some View {
        Button(role: .destructive) {
            removingFromSession = student
        } label: {
            Label(isChinese ? "移出这节课" : "Remove from This Session", systemImage: "person.badge.minus")
        }
    }

    /// Takes one athlete off THIS session (the class is untouched): their
    /// mark here is cleared and refunded, their games stay.
    private func removeFromThisSession(_ student: Student) {
        settlePendingMarks(dropping: [student.id])
        dataManager.removeStudentsFromSessionOnly(sessionId: session.id, studentIds: [student.id])
        takeRosterFromStore()
    }

    /// Marks tapped and not yet written: those of athletes leaving the session
    /// are dropped (written after the removal they would mark — and charge —
    /// them again), the rest are written now.
    private func settlePendingMarks(dropping ids: Set<UUID>) {
        for id in ids { pendingMarks.removeValue(forKey: id) }
        flushAttendanceMarks()
    }

    /// The roster and marks as stored, after a roster write.
    private func takeRosterFromStore() {
        refreshSessionFromStore()
        guard let fresh = dataManager.sessionEvents.first(where: { $0.id == session.id }) else { return }
        session.attendeeIds = fresh.attendeeIds
        session.actualAttendeeIds = fresh.actualAttendeeIds
        session.excusedAbsences = fresh.excusedAbsences
        session.unexcusedAbsences = fresh.unexcusedAbsences
    }

    private var removalAlertMessage: String {
        guard let student = removingFromSession else { return "" }
        return RosterImpact.sessionRemovalMessage(names: [student.primaryDisplayName],
                                                  removal: RosterImpact.sessionRemoval([student.id], from: session),
                                                  chinese: isChinese)
    }

    // MARK: - Attendance State
    
    private func setAttendanceState(for studentId: UUID, state: AttendanceMark) {
        // Shown at once (the local copy), written shortly after with any
        // other marks made in the meantime — see `flushAttendanceMarks`.
        applyMarkLocally(state, to: studentId)
        pendingMarks[studentId] = state
        markFlush?.cancel()
        markFlush = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            flushAttendanceMarks()
        }
    }

    private func applyMarkLocally(_ state: AttendanceMark, to studentId: UUID) {
        session.actualAttendeeIds.removeAll { $0 == studentId }
        session.excusedAbsences.removeAll { $0 == studentId }
        session.unexcusedAbsences.removeAll { $0 == studentId }
        switch state {
        case .present:  session.actualAttendeeIds.append(studentId)
        case .excused:  session.excusedAbsences.append(studentId)
        case .absent:   session.unexcusedAbsences.append(studentId)
        case .unmarked: break
        }
    }

    /// Writes every pending mark in ONE field-level write (siblings — games,
    /// photo — survive even if this copy is stale). Redemption happens inside
    /// the writer via the single FIFO authority; do not redeem here — a second
    /// call site is how the two divergent redemption paths arose. Runs after
    /// a pause in tapping, and at once when the page goes away or the app
    /// goes to the background, so no mark is left unsaved.
    private func flushAttendanceMarks() {
        markFlush?.cancel()
        markFlush = nil
        guard !pendingMarks.isEmpty else { return }
        let states = pendingMarks.mapValues(\.triState)
        pendingMarks = [:]
        dataManager.setStudentAttendanceStates(sessionId: session.id, states: states)
    }

    /// Everyone expected who is not marked present or excused (unmarked, or
    /// absent by inference) — what "All present" marks.
    private var studentsToMarkPresent: [Student] {
        enrolledStudents.filter {
            let mark = session.effectiveAttendanceMark(for: $0.id)
            return mark != .present && mark != .excused
        }
    }

    /// "All present": one write for the whole roster. Excused students keep
    /// their excuse.
    private func markAllPresent() {
        for student in studentsToMarkPresent {
            applyMarkLocally(.present, to: student.id)
            pendingMarks[student.id] = .present
        }
        flushAttendanceMarks()
        HapticFeedback.notification(.success)
    }

    /// "All present" lives in the page's ⋯ menu (Luther, 17 Nov 2026 — it
    /// was a button above the roster). Shown when attendance can be taken.
    @ViewBuilder
    private var allPresentMenuItem: some View {
        if accessMode.canTakeAttendance, !enrolledStudents.isEmpty {
            Button {
                confirmingAllPresent = true
            } label: {
                Label(isChinese ? "全部到场" : "Mark All Present", systemImage: "checkmark.circle.fill")
            }
            .disabled(studentsToMarkPresent.isEmpty)
            .accessibilityIdentifier("attendance.allPresent")
        }
    }

    /// Its confirmation states the money consequence; attached to the page
    /// so it opens from any tab.
    private func allPresentConfirmation<V: View>(_ content: V) -> some View {
        let remaining = studentsToMarkPresent.count
        return content.confirmationDialog(
            isChinese ? "将 \(remaining) 名学员标记为到场？" : "Mark \(remaining) present?",
            isPresented: $confirmingAllPresent,
            titleVisibility: .visible
        ) {
            Button(isChinese ? "全部到场" : "Mark all present") { markAllPresent() }
        } message: {
            Text(dataManager.sessionIsBilled(session)
                 ? (isChinese
                    ? "每位到场学员扣除 1 课时（如有课时包）。请假的学员不变。"
                    : "Each present student uses 1 session from their balance, if they have one. Excused students stay excused.")
                 : (isChinese
                    ? "这节课不计费：只记录出勤。请假的学员不变。"
                    : "Nothing is charged for this session — attendance is a record only. Excused students stay excused."))
        }
    }

    // MARK: - Games Tab (iOS Only)
    #if os(iOS)
    private var gamesTab: some View {
        SessionGamesTabView(
            session: $session,
            enrolledStudents: enrolledStudents,
            programColor: programColor,
            onSave: saveSession,
            guestPlayers: guestCoaches
        )
    }
    #endif
    
    // MARK: - Notes Tab (iOS Notes Style)
    @State private var showPreviousNotes = false
    // The floating bar (Notes · Tag · Remind · +) and the "@" / "#" pickers
    // are gone (4 Dec 2026): its + appended nothing, Notes and Remind toggled
    // state nothing read, and the tags it typed were read by nothing. Tagging
    // an athlete works in Reminders ("@").
    
    private enum NotesEditorTarget: Hashable {
        case session
        case reflections
    }

    private enum NotesPane: Hashable { case notes, reminders }

    private enum QuickReminderDue: Hashable, CaseIterable {
        case beforeNextClass, tomorrow, nextWeek, custom
    }


    // THE NOTES TAB (14 November 2026, Luther: "the weakest point of the
    // session … have lines like a notebook. change the reflection tab for
    // reminders. redo this notes section to be more aligned with the app").
    // Notes = a ruled notebook card (the session's notes; an older coach
    // reflection keeps its own card when it has text), the previous class's
    // notes, then the rating and player of the session as cards. Reminders =
    // this session's follow-ups, added in one line ("before next class" by
    // default), due ones surface in Home's attention as before.
    private var notesTab: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                if notesTabWidth >= notesWideAt {
                    // Wide window (15 Nov 2026, Luther: the Mac "not taking
                    // advantage of the window size"): both panes at once,
                    // Reminders on the left as in the switch.
                    HStack(alignment: .top, spacing: 20) {
                        sessionRemindersPane
                            .frame(width: min(560, notesTabWidth * 0.4))
                        VStack(spacing: 14) { notebookColumn }
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 120)
                } else if notesTabWidth >= 600 {
                    // An iPad upright (25 Nov 2026, Luther's markup): no
                    // switch — the notes first, the reminders under them.
                    VStack(spacing: 20) {
                        notebookColumn
                        sessionRemindersPane
                        Spacer(minLength: 120)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .frame(maxWidth: 860)
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 14) {
                        notesTypeToggle
                        if notesPane == .notes {
                            notebookColumn
                        } else {
                            sessionRemindersPane
                        }
                        Spacer(minLength: 120)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .frame(maxWidth: 860)
                    .frame(maxWidth: .infinity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { notesTabWidth = $0 }
            .filmRoomPage()

        }
        .sheet(item: $editingSessionReminder) { reminder in
            AddReminderSheet(sessionId: session.id, programId: session.programId, existingReminder: reminder)
                .environmentObject(dataManager)
        }
        .onDisappear { flushNotes() }
    }

    /// The notebook, an older reflection, the previous class's notes, then
    /// the rating and player of the session.
    @ViewBuilder
    private var notebookColumn: some View {
        notebookCard(title: isChinese ? "课程笔记" : "SESSION NOTES",
                     icon: "note.text",
                     text: activeSessionNotesBinding,
                     target: .session,
                     placeholder: isChinese ? "笔记、观察、提示..." : "Notes, observations, cues...")
        if !(session.coachNotes ?? "").isEmpty {
            notebookCard(title: isChinese ? "教练复盘" : "REFLECTION",
                         icon: "text.quote",
                         text: Binding(get: { session.coachNotes ?? "" },
                                       set: { session.coachNotes = $0.isEmpty ? nil : $0 }),
                         target: .reflections,
                         placeholder: "")
        }
        previousNotesIndentSection
        afterClassCards
    }

    private var activeSessionNotesBinding: Binding<String> {
        Binding(get: { session.notes ?? "" }, set: { session.notes = $0.isEmpty ? nil : $0 })
    }

    // MARK: Notebook

    private func notebookCard(title: String, icon: String, text: Binding<String>,
                              target: NotesEditorTarget, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label {
                    Text(title).font(.caption2.weight(.bold)).monospaced()
                } icon: {
                    Image(systemName: icon).font(.caption).foregroundStyle(programColor)
                }
                .foregroundStyle(.secondary)
                Spacer()
                Text(session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            RuledNotebookEditor(text: text, placeholder: placeholder, marginColor: programColor)
                .focused($focusedNotesEditor, equals: target)
                .disabled(!accessMode.canAddNotes)
                .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityIdentifier(target == .session ? "notes.notebook" : "notes.reflection")
    }

    // MARK: Rating + player of the session

    @ViewBuilder
    private var afterClassCards: some View {
        let showRating = session.status == .completed
        // Not on a session with one athlete (a private lesson): there is no
        // one to choose between (4 Dec 2026).
        let showPlayer = (session.status == .completed || session.status == .inProgress) && playerChoices.count > 1
        if showRating || showPlayer {
            if pageSizeClass == .regular {
                HStack(alignment: .top, spacing: 14) {
                    if showRating { ratingSection }
                    if showPlayer { manOfTheMatchSection }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                if showRating { ratingSection }
                if showPlayer { manOfTheMatchSection }
            }
        }
    }

    // MARK: Reminders

    /// The program's next class after this one — and after now, so a
    /// reminder written on an old session is not born overdue.
    private var nextClassAfterSession: SessionEvent? {
        guard let programId = session.programId else { return nil }
        let after = max(session.endTime, Date().addingTimeInterval(3600))
        return dataManager.cachedSessionEvents
            .filter { $0.programId == programId && $0.startTime > after && !SessionLifecycle.didNotHappen($0) }
            .min { $0.startTime < $1.startTime }
    }

    private func dueDate(for choice: QuickReminderDue) -> Date {
        let cal = Calendar.current
        let tomorrowMorning = cal.date(bySettingHour: 9, minute: 0, second: 0,
                                       of: cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()) ?? Date()
        switch choice {
        case .beforeNextClass:
            return nextClassAfterSession.map { $0.startTime.addingTimeInterval(-3600) } ?? tomorrowMorning
        case .tomorrow:
            return tomorrowMorning
        case .nextWeek:
            return cal.date(byAdding: .day, value: 6, to: tomorrowMorning) ?? tomorrowMorning
        case .custom:
            return quickReminderCustomDate
        }
    }

    private func dueLabel(for choice: QuickReminderDue) -> String {
        switch choice {
        case .beforeNextClass:
            if let next = nextClassAfterSession {
                let day = next.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                return isChinese ? "下节课前 · \(day)" : "Before next session · \(day)"
            }
            return isChinese ? "明天" : "Tomorrow"
        case .tomorrow: return isChinese ? "明天" : "Tomorrow"
        case .nextWeek: return isChinese ? "一周后" : "In a week"
        case .custom: return isChinese ? "选择日期…" : "Choose a date…"
        }
    }

    private func addQuickReminder() {
        let title = quickReminderText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let note = quickReminderNote.trimmingCharacters(in: .whitespacesAndNewlines)
        dataManager.addReminder(Reminder(title: title, note: note.isEmpty ? nil : note,
                                         dueDate: dueDate(for: quickReminderDue),
                                         priority: quickReminderPriority,
                                         sessionId: session.id, programId: session.programId,
                                         taggedStudentIds: Array(quickReminderStudents)))
        quickReminderText = ""
        quickReminderNote = ""
        showQuickReminderNote = false
        quickReminderStudents = []
        quickReminderPriority = .medium
        mentionTipSeen = true
        // Saved: the options fold away with the keyboard.
        quickReminderFocused = false
        withAnimation(.snappy(duration: 0.2)) { reminderComposing = false }
    }

    /// The reminder's details as chips under the quick-add field (14 Nov
    /// 2026, Luther: the sliders button opened a separate sheet — the
    /// options belong next to the due date). Due · athletes · priority ·
    /// note. Coach tagging was removed (no other coaches use the app).
    private var quickReminderOptions: some View {
        let athletes = enrolledStudents
        return FlowLayout(spacing: 8) {
            Menu {
                ForEach(QuickReminderDue.allCases, id: \.self) { choice in
                    Button {
                        quickReminderDue = choice
                        if choice == .custom {
                            // After the menu has closed, or the popover is refused.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showingDuePicker = true }
                        }
                    } label: {
                        if quickReminderDue == choice { Label(dueLabel(for: choice), systemImage: "checkmark") }
                        else { Text(dueLabel(for: choice)) }
                    }
                }
            } label: {
                reminderChip(icon: "calendar",
                             text: quickReminderDue == .custom
                                ? quickReminderCustomDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                                : dueLabel(for: quickReminderDue),
                             active: true, tint: .accentColor)
            }
            .accessibilityIdentifier("reminders.due")
            // ONE CHIP for the due date: a chosen date and time read inside
            // it, and change in a popover (the system's compact picker drew
            // two large grey pills beside the chips).
            .popover(isPresented: $showingDuePicker, arrowEdge: .bottom) {
                VStack(spacing: 8) {
                    DatePicker("", selection: $quickReminderCustomDate, in: Date()...,
                               displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.graphical)
                    Button(isChinese ? "完成" : "Done") { showingDuePicker = false }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
            }

            if !athletes.isEmpty {
                Menu {
                    // With their photos (6 Dec 2026, Luther). A menu draws
                    // only text and images, so each photo is a small round
                    // picture made from the athlete's thumbnail.
                    ForEach(athletes) { student in
                        Toggle(isOn: Binding(
                            get: { quickReminderStudents.contains(student.id) },
                            set: { on in
                                if on { quickReminderStudents.insert(student.id) }
                                else { quickReminderStudents.remove(student.id) }
                            }
                        )) {
                            Label {
                                Text(student.primaryDisplayName)
                            } icon: {
                                if let face = MenuAvatar.image(for: student) { Image(uiImage: face) }
                                else { Image(systemName: "person.crop.circle") }
                            }
                        }
                    }
                } label: {
                    reminderChip(icon: "person.fill",
                                 text: quickReminderStudents.isEmpty ? nil
                                    : taggedLabel(athletes.filter { quickReminderStudents.contains($0.id) }.map(\.primaryDisplayName),
                                                  empty: ""),
                                 active: !quickReminderStudents.isEmpty, tint: .blue)
                    .accessibilityLabel(isChinese ? "学员" : "Athlete")
                }
                .menuActionDismissBehavior(.disabled)
            }

            Menu {
                ForEach(ReminderPriority.allCases, id: \.self) { p in
                    Button {
                        quickReminderPriority = p
                    } label: {
                        Label(p.displayName, systemImage: quickReminderPriority == p ? "checkmark" : p.icon)
                    }
                }
            } label: {
                reminderChip(icon: quickReminderPriority == .medium ? "flag" : quickReminderPriority.icon,
                             text: quickReminderPriority == .medium ? nil : quickReminderPriority.displayName,
                             active: quickReminderPriority != .medium, tint: quickReminderPriority.color)
                    .accessibilityLabel(isChinese ? "优先级" : "Priority")
            }

            Button {
                withAnimation(.snappy(duration: 0.2)) { showQuickReminderNote.toggle() }
            } label: {
                reminderChip(icon: "text.alignleft", text: nil,
                             active: showQuickReminderNote || !quickReminderNote.isEmpty, tint: .orange, menu: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChinese ? "备注" : "Note")
        }
    }

    /// "@" in the quick-add field: the session's athletes first, then
    /// everyone; a tap writes the name and tags them (the reminder then shows
    /// on their profile).
    @ViewBuilder
    private var mentionSuggestions: some View {
        if let query = ReminderMentions.activeQuery(in: quickReminderText) {
            let found = ReminderMentions.matches(query, in: dataManager.students,
                                                 preferred: enrolledStudents.map(\.id))
            if !found.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(found) { student in
                            Button {
                                quickReminderText = ReminderMentions.inserting(student.primaryDisplayName, into: quickReminderText)
                                quickReminderStudents.insert(student.id)
                                mentionTipSeen = true
                            } label: {
                                HStack(spacing: 6) {
                                    StudentAvatarView(student: student, size: 22)
                                    Text(student.primaryDisplayName).font(.subheadline.weight(.medium))
                                }
                                .padding(.leading, 4)
                                .padding(.trailing, 10)
                                .padding(.vertical, 4)
                                .background(Color.blue.opacity(0.14), in: Capsule())
                                .foregroundStyle(.blue)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("reminders.mention")
                        }
                    }
                }
                .padding(.leading, 34)
            }
        }
    }

    private func taggedLabel(_ names: [String], empty: String) -> String {
        switch names.count {
        case 0: return empty
        case 1: return names[0]
        default: return "\(names[0]) +\(names.count - 1)"
        }
    }

    /// A small chip; with no text it is the icon alone (an option not set).
    private func reminderChip(icon: String, text: String?, active: Bool, tint: Color, menu: Bool = true) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption)
            if let text { Text(text).lineLimit(1) }
            if menu {
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.6)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(active ? tint : Color.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(active ? tint.opacity(0.14) : Color.primary.opacity(0.06), in: Capsule())
    }

    private var sessionRemindersPane: some View {
        let all = dataManager.reminders.filter { $0.sessionId == session.id }
        let open = all.filter { !$0.isCompleted }.sorted { $0.dueDate < $1.dueDate }
        let done = all.filter(\.isCompleted).sorted { ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt) }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label {
                        Text(isChinese ? "这节课的提醒" : "REMINDERS FROM THIS SESSION").font(.caption2.weight(.bold)).monospaced()
                    } icon: {
                        Image(systemName: "bell").font(.caption).foregroundStyle(.orange)
                    }
                    .foregroundStyle(.secondary)
                    Spacer()
                    if !open.isEmpty {
                        Text("\(open.count)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.secondary)
                    }
                }

                if accessMode.canAddNotes {
                    // One quiet line, like a new row in Reminders; the options
                    // appear while a reminder is being written and fold away
                    // when it is saved (20 Nov 2026, Luther).
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.orange)
                            TextField(isChinese ? "添加提醒" : "Add a reminder", text: $quickReminderText)
                                .focused($quickReminderFocused)
                                .submitLabel(.done)
                                .onSubmit(addQuickReminder)
                                .accessibilityIdentifier("reminders.quickAdd")
                        }
                        if reminderComposing {
                            if !mentionTipSeen && quickReminderText.isEmpty {
                                Text(isChinese ? "输入 @ 可标记学员" : "Type @ to tag an athlete")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 34)
                            }
                            mentionSuggestions
                            quickReminderOptions
                                .padding(.leading, 34)
                            if showQuickReminderNote {
                                TextField(isChinese ? "备注（可选）" : "Note (optional)", text: $quickReminderNote, axis: .vertical)
                                    .font(.subheadline)
                                    .lineLimit(1...4)
                                    .padding(.leading, 34)
                                    .accessibilityIdentifier("reminders.quickNote")
                            }
                        }
                    }
                    .padding(reminderComposing ? 12 : 4)
                    .background(reminderComposing ? Color.primary.opacity(0.04) : .clear,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: quickReminderFocused) { _, focused in
                        if focused {
                            withAnimation(.snappy(duration: 0.2)) { reminderComposing = true }
                        } else {
                            // Leaving an empty reminder folds it; a chip's menu
                            // taking focus a moment does not.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                guard !quickReminderFocused, quickReminderText.isEmpty, quickReminderNote.isEmpty,
                                      quickReminderStudents.isEmpty else { return }
                                withAnimation(.snappy(duration: 0.2)) { reminderComposing = false }
                            }
                        }
                    }
                }

                if !open.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(open) { reminder in
                            sessionReminderRow(reminder)
                            if reminder.id != open.last?.id { Divider().padding(.leading, 36) }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { showDoneReminders.toggle() }
                    } label: {
                        HStack {
                            Label {
                                Text(isChinese ? "已完成 · \(done.count)" : "DONE · \(done.count)").font(.caption2.weight(.bold)).monospaced()
                            } icon: {
                                Image(systemName: "checkmark.circle").font(.caption)
                            }
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .rotationEffect(.degrees(showDoneReminders ? 180 : 0))
                        }
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showDoneReminders {
                        ForEach(done) { sessionReminderRow($0) }
                    }
                }
                .padding(16)
                .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        // A container: its identifier must not override the field's and rows'.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notes.reminders")
    }

    private func sessionReminderRow(_ reminder: Reminder) -> some View {
        let tagged = dataManager.students.filter { reminder.taggedStudentIds.contains($0.id) }
        return HStack(alignment: .top, spacing: 12) {
            Button {
                dataManager.toggleReminderCompletion(reminder)
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(reminder.isCompleted ? Color.green : reminder.statusColor)
            }
            .buttonStyle(.plain)
            .disabled(!accessMode.canAddNotes)
            .sensoryFeedback(.success, trigger: reminder.isCompleted)

            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title)
                    .font(.body)
                    .strikethrough(reminder.isCompleted)
                    .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                if let note = reminder.note, !note.isEmpty {
                    Text(note).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 8) {
                    // The due date quietly, red only when it has passed.
                    Text(reminder.relativeTimeString)
                        .foregroundStyle(!reminder.isCompleted && reminder.isOverdue ? Color.red : Color.secondary)
                    if !tagged.isEmpty {
                        HStack(spacing: -6) {
                            ForEach(tagged.prefix(4)) { StudentAvatarView(student: $0, size: 18) }
                        }
                        Text(tagged.prefix(2).map(\.primaryDisplayName).joined(separator: ", "))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { if accessMode.canAddNotes { editingSessionReminder = reminder } }
        .contextMenu {
            Button { editingSessionReminder = reminder } label: { Label(isChinese ? "编辑" : "Edit", systemImage: "pencil") }
            Button(role: .destructive) { dataManager.deleteReminder(reminder) } label: {
                Label(isChinese ? "删除" : "Delete", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("reminders.row")
    }

    /// Get the previous session in the same program (for notes carryover)
    private var previousSessionInProgram: SessionEvent? {
        guard let programId = session.programId else { return nil }
        
        // Get all sessions for this program, sorted by date descending
        let programSessions = dataManager.cachedSessionEvents
            .filter { $0.programId == programId && $0.id != session.id }
            .sorted { $0.startTime > $1.startTime }
        
        // Find the most recent session before the current one
        return programSessions.first { $0.startTime < session.startTime }
    }
    
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    
    // MARK: - iOS Notes Style Components
    
    private var notesTypeToggle: some View {
        Picker("Notes", selection: $notesPane) {
            Text(isChinese ? "提醒" : "Reminders").tag(NotesPane.reminders)
            Text(isChinese ? "笔记" : "Notes").tag(NotesPane.notes)
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: notesPane)
        .accessibilityIdentifier("notes.pane")
    }

    private var previousNotesIndentSection: some View {
        Group {
            if let prev = previousSessionInProgram, (prev.notes != nil || prev.coachNotes != nil) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showPreviousNotes.toggle() }
                    } label: {
                        HStack(spacing: 8) {
                            Label {
                                Text(isChinese ? "上次课程笔记" : "PREVIOUS SESSION NOTES")
                                    .font(.caption2.weight(.bold))
                                    .monospaced()
                            } icon: {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.caption)
                            }
                            .foregroundStyle(.secondary)

                            Text("· \(prev.startTime.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(showPreviousNotes ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .sensoryFeedback(.impact(weight: .light), trigger: showPreviousNotes)

                    if showPreviousNotes {
                        HStack(spacing: 0) {
                            Rectangle().fill(.tertiary).frame(width: 3)
                            VStack(alignment: .leading, spacing: 8) {
                                if let notes = prev.notes, !notes.isEmpty {
                                    Text(notes).font(.subheadline).foregroundStyle(.secondary).lineLimit(6)
                                }
                                if let coachNotes = prev.coachNotes, !coachNotes.isEmpty {
                                    Text(coachNotes).font(.subheadline.italic()).foregroundStyle(.tertiary).lineLimit(4)
                                }
                            }
                            .padding(.leading, 12)
                            .padding(.vertical, 8)
                            Spacer()
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 14)
                    }
                }
                .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }
    
    private func afterClassCard<Content: View>(_ title: String, icon: String, tint: Color,
                                               @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text(title).font(.caption2.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: icon).font(.caption).foregroundStyle(tint)
            }
            .foregroundStyle(.secondary)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var ratingSection: some View {
        afterClassCard(isChinese ? "课程评分" : "HOW DID IT GO", icon: "star.fill", tint: .yellow) {
            HStack(spacing: 10) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        session.rating = session.rating == star ? nil : star
                        saveSession()
                    } label: {
                        Image(systemName: star <= (session.rating ?? 0) ? "star.fill" : "star")
                            .font(.title2)
                            .foregroundStyle(star <= (session.rating ?? 0) ? Color.yellow : Color.secondary.opacity(0.5))
                            .symbolEffect(.bounce, value: session.rating)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!accessMode.canAddNotes)
                    .sensoryFeedback(.impact(weight: .light), trigger: session.rating)
                }
                Spacer(minLength: 0)
                if let r = session.rating {
                    Text(ratingWord(r))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("notes.rating")
    }

    private func ratingWord(_ r: Int) -> String {
        let en = ["Rough", "So-so", "Solid", "Good", "Great"], zh = ["较差", "一般", "不错", "很好", "非常好"]
        let i = max(1, min(5, r)) - 1
        return isChinese ? zh[i] : en[i]
    }

    private var manOfTheMatchSection: some View {
        afterClassCard(isChinese ? "本课最佳" : "PLAYER OF THE SESSION", icon: "crown.fill", tint: .orange) {
            if let momId = session.manOfTheMatchId,
               let student = dataManager.students.first(where: { $0.id == momId }) {
                HStack(spacing: 12) {
                    StudentAvatarView(student: student, size: 44)
                        .overlay(Circle().strokeBorder(Color.orange, lineWidth: 2).padding(-3))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(student.primaryDisplayName)
                            .font(.headline)
                            .lineLimit(1)
                        if let second = student.secondaryNameLine {
                            Text(second).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    if accessMode.canAddNotes {
                        Button(isChinese ? "更换" : "Change") { showingStudentPicker = true }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                    }
                }
            } else {
                Button {
                    showingStudentPicker = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                        Text(isChinese ? "选择本课最佳球员" : "Choose who stood out")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!accessMode.canAddNotes)
                .sensoryFeedback(.selection, trigger: showingStudentPicker)
            }
        }
        .accessibilityIdentifier("notes.player")
    }
    
    // MARK: - Actions
    private func skipSession(reason: SkipReason) {
        SessionLifecycle.apply(.skip(reason), to: &session)
        saveSession()
        HapticFeedback.notification(.warning)
    }

    /// A completed session that is already past its auto-close time: putting
    /// it back to scheduled would only be closed again by itself.
    private var reopenWouldBeUndone: Bool {
        session.status == .completed
            && session.endTime.addingTimeInterval(TimeInterval(AttentionRules.autoCloseGraceHours * 3600)) < Date()
    }

    /// Reset a session back to `.scheduled`. Used to undo a status set
    /// by mistake (or by the legacy auto-status monitor). Attendance is
    /// preserved — only the status field flips. If the user wants to also
    /// clear who was marked present, they can toggle each athlete off.
    private func resetToScheduled() {
        // If the session was running on the live engine, stop it; a
        // scheduled session shouldn't have a live activity in flight.
        #if os(iOS)
        if session.status == .inProgress {
            Task { @MainActor in
                SessionLiveActivityManager.shared.endActivity(showAttendanceReminder: false)
            }
            if LiveSessionEngine.shared.session?.id == session.id {
                LiveSessionEngine.shared.end()
            }
        }
        #endif

        SessionLifecycle.apply(.resetToScheduled, to: &session)
        saveSession()
        HapticFeedback.notification(.success)
    }
    
    /// Completes the session and opens the roll-call photo prompt
    /// (October 2026, Luther). A past session that never started (the app
    /// was not open during its window) is started first, so the lifecycle's
    /// scheduled → in progress → completed path is always the one taken —
    /// .complete alone is only legal from in progress, and "Mark Completed"
    /// on such a session used to save without changing anything.
    private func completeSession() {
        if session.status == .scheduled {
            SessionLifecycle.apply(.start, to: &session)
        }
        guard SessionLifecycle.apply(.complete, to: &session) else { return }
        saveSession()

        #if os(iOS)
        if LiveSessionEngine.shared.session?.id == session.id {
            LiveSessionEngine.shared.end()
        }
        Task { @MainActor in
            SessionLiveActivityManager.shared.endActivity(showAttendanceReminder: true)
        }
        // The roll-call photo: who was there, as a picture. Skipped if one
        // was already taken (e.g. from the 5-minute reminder).
        // Not on the Mac (2 Dec 2026, Luther: "no roll-call on mac").
        if session.attendancePhotoPath == nil && !FilmRoom.isOn {
            rollCallReason = .completed
            showingSessionPhotoCapture = true
        }
        #endif
    }
    
    private func saveSession() {
        debugLog("🎮 [DEBUG] saveSession called for: \(session.title)")
        debugLog("   - Games count: \(session.games.count)")
        if !session.games.isEmpty {
            for game in session.games {
                debugLog("   - Game \(game.gameNumber): status=\(game.status.rawValue), stats=\(game.playerStats.count)")
            }
        }
        // Notes this page did not change follow the STORE: a copy opened
        // before another device's notes arrived must not write its older
        // text back over them.
        if notesDirty {
            notesSaveTask?.cancel(); notesSaveTask = nil
        } else if notesBaseline != nil,
                  let stored = dataManager.sessionEvents.first(where: { $0.id == session.id }) {
            if session.notes != stored.notes { session.notes = stored.notes }
            if session.coachNotes != stored.coachNotes { session.coachNotes = stored.coachNotes }
        }
        if notesBaseline != nil { notesBaseline = (session.notes, session.coachNotes) }
        session.updatedAt = Date()
        // Details only: games, marks and the photo are written field by
        // field as they happen and keep the store's values here, so this
        // copy can never erase them however stale it is.
        dataManager.updateSessionEvent(session, keepLiveFields: true)
        storeStamp = dataManager.sessionEvents.first { $0.id == session.id }?.updatedAt ?? storeStamp
    }
    
    private func deleteSession() {
        dataManager.deleteSessionEvent(session)
        dismiss()
    }
}

private enum DrillLibraryVisibility: String, CaseIterable {
    case privateOnly
    case shared

    var title: String {
        switch self {
        case .privateOnly: return "Private"
        case .shared: return "Shared"
        }
    }

    var chineseTitle: String {
        switch self {
        case .privateOnly: return "仅自己"
        case .shared: return "共享给教练"
        }
    }
}

// MARK: - Skip Reason
// SkipReason moved to Models/SessionLifecycle.swift (shared with Mac).

// MARK: - Skip Session Sheet
struct SkipSessionSheet: View {
    @Environment(\.dismiss) var dismiss
    @Binding var reason: SkipReason
    let onConfirm: () -> Void
    
    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.orange)
                    Text(isChinese ? "跳过课程" : "Skip Session")
                        .font(.title2.bold())
                    Text(isChinese ? "跳过的课程不会计入合同消耗" : "Skipped sessions won't count toward contracts")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)
                
                // Reason picker
                VStack(alignment: .leading, spacing: 8) {
                    Text(isChinese ? "原因" : "Reason")
                        .font(.subheadline.bold())
                        .foregroundColor(.secondary)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(SkipReason.allCases) { r in
                            Button {
                                reason = r
                                HapticFeedback.impact(.light)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: r.icon)
                                        .font(.system(size: 14))
                                    Text(r.displayName)
                                        .font(.system(size: 13, weight: .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(reason == r ? Color.orange.opacity(0.15) : Color(.systemGray6))
                                .foregroundColor(reason == r ? .orange : .primary)
                                .cornerRadius(10)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(reason == r ? Color.orange : Color.clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
                
                Spacer()
                
                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    Text(isChinese ? "确认跳过" : "Confirm Skip")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 14))
                .controlSize(.large)
                .tint(Color.accentColor)
                .padding(.horizontal)
                .padding(.bottom)
                .sensoryFeedback(.warning, trigger: false)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        FlightySessionPageView(
            session: SessionEvent(
                microCycleId: nil,
                programId: nil,
                sessionType: .training,
                title: "U12 Training",
                date: Date(),
                startTime: Date(),
                endTime: Date().addingTimeInterval(3600),
                location: "Main Court"
            ),
            accessMode: .execution
        )
        .environmentObject(DataManager.shared)
    }
}

// MARK: - Live Attendance Row
/// Shared mapping between the stored arrays and the four-state control.
extension SessionEvent {
    func attendanceMark(for studentId: UUID) -> AttendanceMark {
        if actualAttendeeIds.contains(studentId) { return .present }
        if excusedAbsences.contains(studentId) { return .excused }
        if unexcusedAbsences.contains(studentId) { return .absent }
        return .unmarked
    }

    /// What the coach sees: the recorded mark, except that an unmarked
    /// student reads ABSENT once roll call has started (AttendanceInference).
    /// Display only — the absence is charged an hour after class.
    func effectiveAttendanceMark(for studentId: UUID) -> AttendanceMark {
        let recorded = attendanceMark(for: studentId)
        if recorded == .unmarked, AttendanceInference.isInferredAbsent(studentId, in: self) {
            return .absent
        }
        return recorded
    }
}

extension AttendanceMark {
    var triState: AttendanceTriState {
        switch self {
        case .unmarked: return .unmarked
        case .present:  return .present
        case .excused:  return .excused
        case .absent:   return .absent
        }
    }
}

// MARK: - Smart Drill Picker Sheet
/// Intelligent drill picker that suggests drills based on program, phase, student level, and section context
struct SmartDrillPickerSheet: View {
    @Environment(\.dismiss) var dismiss
    @Binding var session: SessionEvent
    let section: CurriculumSection
    let program: Program?
    let phase: MicroCycle?
    let students: [Student]
    let allDrills: [DrillItem]
    let currentCoachId: UUID
    let onSave: () -> Void
    /// From the plan dashboard's "Find drills": the drills strong on it
    /// come first.
    var attribute: DrillAttribute? = nil

    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese
    /// SEVERAL AT ONCE (23 Nov 2026, Luther: "adding one drill automatically
    /// closes the window"): an add stays in the library; Done closes. What
    /// was added in THIS visit can be taken back with a second tap.
    @State private var addedNow: [UUID] = []

    /// The drills library itself (Luther, November 2026: "reflect the drills
    /// library properly with the same search bar") — age, block, type,
    /// Personal, search across everything, Claude on Return on the Mac — with
    /// an add button per drill. The age starts at the program's; Warm-up
    /// opens on Routine, Skills on Compete.
    var body: some View {
        NavigationStack {
            DrillsLibraryView(pick: DrillsLibraryView.Pick(
                // Three blocks, three titles (the Game block's + opened
                // "Add to Skills" on the Compete drills).
                title: section == .warmup ? (isChinese ? "添加到热身" : "Add to Warm-up")
                     : section == .cooldown ? (isChinese ? "添加到比赛" : "Add to Game")
                                            : (isChinese ? "添加到技能" : "Add to Skills"),
                initialAge: program.map { DrillPlanGenerator.libraryAge(for: $0.ageGroup) },
                initialBlock: section == .warmup ? .routine : (section == .cooldown ? .game : .compete),
                attribute: attribute,
                isAdded: isDrillInSection,
                add: { drill in
                    HapticFeedback.impact(.light)
                    addDrillToSection(drill.id)
                    addedNow.append(drill.id)
                },
                canRemove: { addedNow.contains($0) },
                remove: { drill in
                    removeDrillFromSection(drill.id)
                    addedNow.removeAll { $0 == drill.id }
                }))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(addedNow.isEmpty ? (isChinese ? "完成" : "Done")
                                                : (isChinese ? "完成 · 已加 \(addedNow.count)" : "Done · \(addedNow.count) added")) { dismiss() }
                            .fontWeight(.semibold)
                            .accessibilityIdentifier("drillPicker.done")
                    }
                }
        }
    }

    private func removeDrillFromSection(_ drillId: UUID) {
        switch section {
        case .warmup: session.curriculum.warmupDrillIds.removeAll { $0 == drillId }
        case .main: session.curriculum.skillDrillIds.removeAll { $0 == drillId }
        case .cooldown: session.curriculum.gameDrillIds.removeAll { $0 == drillId }
        }
        onSave()
    }

    private func isDrillInSection(_ drillId: UUID) -> Bool {
        switch section {
        case .warmup: return session.curriculum.warmupDrillIds.contains(drillId)
        case .main: return session.curriculum.skillDrillIds.contains(drillId)
        case .cooldown: return session.curriculum.gameDrillIds.contains(drillId)
        }
    }
    
    private func addDrillToSection(_ drillId: UUID) {
        switch section {
        case .warmup: session.curriculum.warmupDrillIds.append(drillId)
        case .main: session.curriculum.skillDrillIds.append(drillId)
        case .cooldown: session.curriculum.gameDrillIds.append(drillId)
        }
        onSave()
    }
}

// MARK: - Manage Session Students Sheet
/// Who is expected at THIS session.
///
/// 4 Dec 2026 (the session audit): it edited the session's stored roster
/// live, so Cancel did not cancel; on a session whose stored roster is empty
/// (it reads the class's enrolment) it opened on "0 selected", and ticking
/// one athlete made that athlete the only one expected; and "Select All" put
/// EVERY athlete in the app on the roster — after the first mark each of them
/// was inferred absent and charged. Now it opens on who is expected, edits a
/// draft, and its one shortcut puts the class's own roster back.
struct ManageSessionStudentsSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    let session: SessionEvent
    /// The roster to keep (SESSION LEVEL — this session only).
    let onCommit: ([UUID]) -> Void
    @State private var confirmingRemoval: RosterImpact.SessionRemoval?
    @State private var removedNow: [UUID] = []
    
    @State private var searchText = ""
    @State private var draft: [UUID] = []
    @State private var loaded = false

    /// The class's own roster (nil for a session with no class).
    private var classRoster: [UUID]? {
        session.programId.flatMap { id in dataManager.programs.first { $0.id == id } }?.enrolledStudentIds
    }
    
    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese
    
    private var allStudents: [Student] {
        dataManager.students.sorted { $0.createdAt > $1.createdAt }
    }
    
    private var filteredStudents: [Student] {
        if searchText.isEmpty {
            return allStudents
        }
        return allStudents.filter { $0.matchesSearch(searchText) }
    }
    
    private var enrolledStudents: [Student] {
        allStudents.filter { session.attendeeIds.contains($0.id) }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Quick actions
                HStack(spacing: 12) {
                    if let classRoster {
                        Button {
                            draft = classRoster
                        } label: {
                            Text(isChinese ? "恢复为本班学员" : "Back to the class roster")
                                .font(.footnote.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .disabled(Set(draft) == Set(classRoster))
                        .accessibilityIdentifier("sessionRoster.reset")
                    }

                    Spacer()

                    Text("\(draft.count) \(isChinese ? "已选" : "selected")")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(draft.count)))
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

                // Student list
                List {
                    ForEach(filteredStudents) { student in
                        let isSelected = draft.contains(student.id)

                        Button {
                            if isSelected {
                                draft.removeAll { $0 == student.id }
                            } else {
                                draft.append(student.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                StudentAvatarView(student: student, size: 40)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(student.primaryDisplayName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    if let chinese = student.secondaryNameLine {
                                        Text(chinese)
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer()

                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
                                    .symbolEffect(.bounce, value: isSelected)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sessionRoster.row")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .sensoryFeedback(.selection, trigger: isSelected)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                }
                .listStyle(.insetGrouped)
        .filmRoomList()
                .scrollContentBackground(.hidden)
            }
            .filmRoomPage()
            .searchable(text: $searchText, prompt: isChinese ? "搜索学员" : "Search students")
            .navigationTitle(isChinese ? "管理学员" : "Manage Students")
            .navigationBarTitleDisplayModeCompat(.inline)
            .alert(isChinese ? "从这节课移出？" : "Remove from this session?",
                   isPresented: Binding(get: { confirmingRemoval != nil }, set: { if !$0 { confirmingRemoval = nil } })) {
                Button(isChinese ? "移出" : "Remove", role: .destructive) {
                    confirmingRemoval = nil
                    onCommit(draft)
                    dismiss()
                }
                .accessibilityIdentifier("sessionRoster.confirmRemove")
                Button(isChinese ? "取消" : "Cancel", role: .cancel) { confirmingRemoval = nil }
            } message: {
                Text(removalMessage)
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                // Who is expected now: the session's own roster, else the class's.
                draft = Array(AttendanceMath.expectedIds(of: session, programs: dataManager.programs))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { done() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("sessionRoster.done")
                    // An empty stored roster means "the class's roster": it
                    // would bring everyone back, not leave nobody.
                    .disabled(draft.isEmpty && classRoster?.isEmpty == false)
                }
            }
        }
    }

    /// Who leaves, compared with who is expected now.
    private var removedIds: [UUID] {
        AttendanceMath.expectedIds(of: session, programs: dataManager.programs).filter { !draft.contains($0) }
    }

    private func done() {
        let removed = removedIds
        guard !removed.isEmpty else { onCommit(draft); dismiss(); return }
        removedNow = removed
        confirmingRemoval = RosterImpact.sessionRemoval(removed, from: session)
    }

    /// Says what leaving this session does — and that no game data is deleted.
    private var removalMessage: String {
        let names = removedNow.compactMap { id in dataManager.students.first { $0.id == id }?.primaryDisplayName }
        return RosterImpact.sessionRemovalMessage(names: names, removal: confirmingRemoval ?? .init(), chinese: isChinese)
    }
}

// MARK: - Session Photo Viewer
/// Full-screen viewer for the session attendance photo. Pinch-to-zoom plus
/// a Done button. Uses the platform image type so it works on iOS and macOS.
struct SessionPhotoViewer: View {
    let image: PlatformImage
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            #if os(iOS)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in scale = max(1, min(lastScale * value.magnification, 5)) }
                        .onEnded { _ in lastScale = scale }
                )
            #elseif os(macOS)
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
            #endif

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(.filmUltraThinMaterial, in: Circle())
            }
            .padding(.top, 56)
            .padding(.trailing, 16)
        }
    }
}

// MARK: - Session Photo Export Toast
enum SessionPhotoExportToast: Equatable {
    case success
    case failure(String)
}

struct SessionPhotoExportToastView: View {
    let toast: SessionPhotoExportToast
    let isChinese: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.filmUltraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.15), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .padding(.horizontal, 24)
    }

    private var iconName: String {
        switch toast {
        case .success: return "checkmark.circle.fill"
        case .failure: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch toast {
        case .success: return .green
        case .failure: return .orange
        }
    }

    private var message: String {
        switch toast {
        case .success:
            return isChinese ? "已保存到相册" : "Saved to Photos"
        case .failure(let detail):
            let prefix = isChinese ? "保存失败" : "Save failed"
            return detail.isEmpty ? prefix : "\(prefix) · \(detail)"
        }
    }
}

// MARK: - Attendance Watermark Overlay
#if os(iOS)
/// The roll-call photo's band (October 2026 layout, Luther): one left edge,
/// three levels. The COUNT leads — who is present ("7 到场"; no total since
/// 19 Nov 2026) — then one line of WHEN THE PHOTO WAS TAKEN (weekday · date ·
/// time) and one of WHO/WHERE (coach · venue), always in Chinese, and the names of the
/// players present below a hairline. Attached with `.overlay(alignment:
/// .bottom)` so it can never overflow the photo's bottom edge — anchoring
/// with a ZStack clipped the last line of names on some aspect ratios.
struct AttendanceWatermarkOverlay: View {
    let photo: UIImage
    let coachName: String
    /// Day of week (e.g. "星期日").
    let weekdayText: String
    let dateText: String
    let location: String?
    /// Who is in the picture — the count stands alone (19 Nov 2026,
    /// Luther: no total); the band is always Chinese.
    let presentCount: Int
    let nameList: String

    /// Sizes are tuned for a 1024-wide photo (PhotoCaptureManager's max) and
    /// scale with it, clamped so WeChat thumbnails stay legible.
    private var s: CGFloat {
        max(0.6, photo.size.width / 1024.0)
    }

    var body: some View {
        Image(uiImage: photo)
            .resizable()
            .frame(width: photo.size.width, height: photo.size.height)
            .overlay(alignment: .bottom) {
                watermarkBand
            }
    }

    private var whenLine: String {
        [weekdayText, dateText].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var whoWhereLine: String {
        var parts: [String] = []
        if !coachName.isEmpty { parts.append("\(coachName)教练") }
        if let location, !location.isEmpty { parts.append(location) }
        return parts.joined(separator: " · ")
    }

    private var watermarkBand: some View {
        VStack(alignment: .leading, spacing: 18 * s) {
            HStack(alignment: .center, spacing: 28 * s) {
                countBlock
                Rectangle()
                    .fill(.white.opacity(0.35))
                    .frame(width: 2 * s)
                    .frame(maxHeight: 120 * s)
                VStack(alignment: .leading, spacing: 8 * s) {
                    if !whenLine.isEmpty {
                        Text(whenLine)
                            .font(.system(size: 40 * s, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    if !whoWhereLine.isEmpty {
                        Text(whoWhereLine)
                            .font(.system(size: 28 * s, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)

            if !nameList.isEmpty {
                Rectangle()
                    .fill(.white.opacity(0.25))
                    .frame(height: 1.5 * s)
                Text(nameList)
                    .font(.system(size: 28 * s, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(3)
                    .lineSpacing(6 * s)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 36 * s)
        .padding(.top, 60 * s)
        .padding(.bottom, 30 * s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                stops: [.init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0.78), location: 0.3),
                        .init(color: .black.opacity(0.92), location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    /// "7" large, "到场" under it.
    private var countBlock: some View {
        VStack(alignment: .leading, spacing: 2 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 2 * s) {
                Text("\(presentCount)")
                    .font(.system(size: 92 * s, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            Text("到场")
                .font(.system(size: 26 * s, weight: .bold))
                .foregroundStyle(Color(red: 0.62, green: 0.88, blue: 0.80))
        }
        .monospacedDigit()
        .fixedSize()
    }
}
#endif

// MARK: - Swipe-Back Gesture Enabler
/// SwiftUI hides the nav bar but on some screens the system silently disables
/// the interactive pop gesture (especially when `navigationBarBackButtonHidden`
/// is implied or a custom back button covers the chrome). Dropping into UIKit
/// to clear the gesture-recognizer delegate brings it back without affecting
/// any other navigation behavior.
#if os(iOS)
struct EnableSwipeBackGesture: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> EnableSwipeBackController {
        EnableSwipeBackController()
    }

    func updateUIViewController(_ uiViewController: EnableSwipeBackController, context: Context) {}

    final class EnableSwipeBackController: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            // Walk up the responder chain to the enclosing UINavigationController.
            guard let nav = navigationControllerInChain else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = true
            // Setting delegate to nil is the canonical workaround that
            // re-enables the edge swipe even when the nav bar is hidden or
            // the back button is custom.
            nav.interactivePopGestureRecognizer?.delegate = nil
        }

        private var navigationControllerInChain: UINavigationController? {
            var current: UIViewController? = self
            while current != nil {
                if let nav = current?.navigationController { return nav }
                current = current?.parent
            }
            return nil
        }
    }
}
#endif

#if os(iOS)
private extension View {
    /// A full-bleed List row that draws exactly what the old stacked layout
    /// drew: no insets, no system separator, no system background.
    func attendancePageRow(background: Color = .clear) -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(background)
    }
}
#endif

/// What the plan's library picker was opened for.
struct DrillPickerRequest: Identifiable {
    let id = UUID()
    let section: CurriculumSection
    let attribute: DrillAttribute?
}
