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
        _selectedTab = State(initialValue: initialTab ?? (session.sessionType == .teamPractice || session.sessionType == .game ? 0 : 1))
    }
    /// Measured roster row heights; sizes the non-scrolling attendance List.
    @State private var rosterRowHeights: [UUID: CGFloat] = [:]
    @Environment(\.horizontalSizeClass) private var pageSizeClass
    @Environment(\.displayScale) private var displayScale
    @State private var showingEditSheet = false
    @State private var showingDeleteConfirmation = false
    @State private var showingCancelConfirmation = false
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
    @State private var markFlush: Task<Void, Never>?
    @State private var confirmingAllPresent = false
    @Environment(\.scenePhase) private var scenePhase
    /// What the plan generator read and decided on its last run here.
    @State private var planRationale: DrillPlanGenerator.PlanRationale?
    /// Generate / Regenerate open the coach's choices first (19 Nov 2026).
    @State private var showingGenerateSheet = false
    @State private var selectedStudentForPeep: Student?
    @State private var showingDrillPicker = false
    @State private var showingStudentPicker = false
    @State private var isExportingCards = false
    /// Before printing: keep each athlete's level colour or pick one.
    @State private var choosingCardBackdrop = false
    @State private var exportedCardsURL: URL?
    @State private var showingCardShareSheet = false
    @State private var cardExportError: String?
    @State private var drillPickerSection: CurriculumSection = .warmup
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
    @State private var notesEditorTarget: NotesEditorTarget = .session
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
    private var isWorkspace: Bool { FilmRoom.isOn && workspaceWidth >= 860 }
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
    @State private var showAddOptionsFor: CurriculumSection?
    @State private var draggingDrillId: UUID?
    @AppStorage("recentlyUsedDrillIds") private var recentlyUsedDrillIdsData: Data = Data()
    
    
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
    var enrolledStudents: [Student] {
        var ids = Set(AttendanceMath.expectedIds(of: session, programs: dataManager.programs))
        ids.formUnion(session.actualAttendeeIds)
        ids.formUnion(session.excusedAbsences)
        ids.formUnion(session.unexcusedAbsences)
        return dataManager.students.filter { ids.contains($0.id) }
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
                .frame(width: workspaceWidth >= 1100 ? 400 : 340)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("session.workspace.roster")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.workspace")
    }

    /// Plan · Games · Notes — the roster has its own column.
    private var macWorkSelector: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let tabs: [(Int, String)] = [(0, isChinese ? "计划" : "Plan"), (2, isChinese ? "比赛" : "Games"), (3, isChinese ? "笔记" : "Notes")]
        let current = selectedTab == 1 ? 0 : selectedTab
        return HStack(spacing: 2) {
            ForEach(tabs, id: \.0) { index, title in
                Button { selectedTab = index } label: {
                    Text(title)
                        .font(.subheadline.weight(current == index ? .semibold : .regular))
                        .foregroundStyle(current == index ? Color.primary : Color.secondary)
                        .padding(.horizontal, 16).frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(current == index ? 0.14 : 0)))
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
                        }

                        allPresentMenuItem

                        Button(action: { choosingCardBackdrop = true }) {
                            Label(
                                LocalizationManager.shared.currentLanguage == .chinese ? "打印球员卡（A4）" : "Print Player Cards (A4)",
                                systemImage: "rectangle.stack.badge.person.crop"
                            )
                        }
                        .disabled(isExportingCards)

                        if session.status == .scheduled {
                            // No "Start Session": sessions start on their own at
                            // the scheduled time (SessionStatusMonitor). A past
                            // session that never ran can be marked completed.
                            if session.endTime < Date() {
                                Button(action: completeSession) {
                                    Label(LocalizationManager.shared.currentLanguage == .chinese ? "标记已完成" : "Mark Completed", systemImage: "checkmark.circle.fill")
                                }
                            }

                            Button(action: { showingSkipSheet = true }) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "跳过课程" : "Skip Session", systemImage: "forward.fill")
                            }
                        }
                        
                        if session.status == .inProgress {
                            Button(action: completeSession) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "完成课程" : "Complete Session", systemImage: "checkmark.circle.fill")
                            }
                        }

                        // Reset to scheduled — escape hatch for sessions that
                        // were marked complete/in-progress/skipped/cancelled by
                        // mistake (or by older auto-status logic). Only shown
                        // when the session isn't already scheduled.
                        if session.status != .scheduled && accessMode.canEdit {
                            Divider()
                            Button(action: resetToScheduled) {
                                Label(
                                    LocalizationManager.shared.currentLanguage == .chinese ? "标记为已安排" : "Mark Scheduled",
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

                        // Cancel session - available for any status except already cancelled
                        // Only where the lifecycle allows it (scheduled or
                        // under way): on a completed or skipped session the
                        // question was asked and nothing happened.
                        if SessionLifecycle.isAllowed(.cancel, from: session.status) {
                            Divider()
                            Button(role: .destructive, action: { showingCancelConfirmation = true }) {
                                Label(LocalizationManager.shared.currentLanguage == .chinese ? "取消课程" : "Cancel Session", systemImage: "xmark.circle.fill")
                            }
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
        .alert(LocalizationManager.shared.currentLanguage == .chinese ? "取消课程？" : "Cancel Session?", isPresented: $showingCancelConfirmation) {
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "返回" : "Go Back", role: .cancel) { }
            Button(LocalizationManager.shared.currentLanguage == .chinese ? "取消课程" : "Cancel Session", role: .destructive) { cancelSession() }
        } message: {
            Text(LocalizationManager.shared.currentLanguage == .chinese ? "此课程将被标记为已取消。" : "This session will be marked as cancelled.")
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
        .sheet(isPresented: $showingDrillPicker) {
            DrillPickerView(selectedDrillIds: drillIdsBinding(for: drillPickerSection)) {
                saveSession()
            }
        }
        .sheet(isPresented: $showingStudentPicker) {
            SessionStudentPickerView(
                students: enrolledStudents,
                selectedStudentId: $session.manOfTheMatchId
            ) {
                saveSession()
            }
        }
        .sheet(isPresented: $showingManageStudents) {
            ManageSessionStudentsSheet(session: $session) {
                saveSession()
            }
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

    private func drillIdsBinding(for section: CurriculumSection) -> Binding<[UUID]> {
        switch section {
        case .warmup: return $session.curriculum.warmupDrillIds
        case .main: return $session.curriculum.skillDrillIds
        case .cooldown: return $session.curriculum.gameDrillIds
        }
    }
    
    private func scheduleItem(icon: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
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
            Text(session.status.displayName)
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
    
    
    // MARK: - Schedule Bar (Scrollable)
    private var scheduleBar: some View {
        HStack(spacing: 0) {
            scheduleItem(icon: "calendar", value: session.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            
            Rectangle()
                .fill(Color.gray.opacity(0.2))
                .frame(width: 1, height: 30)
            
            scheduleItem(icon: "clock", value: "\(session.startTime.formatted(date: .omitted, time: .shortened)) - \(session.endTime.formatted(date: .omitted, time: .shortened))")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.gray.opacity(0.05))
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
                        cancelSession()
                    } label: {
                        Label(isChinese ? "取消" : "Cancel", systemImage: "xmark.circle.fill")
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
            ForEach(Array(tabs.enumerated()), id: \.offset) { i, title in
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
            Text(isChinese ? "比赛" : "Games").tag(2)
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

                // What the plan trains vs what it should (November 2026).
                // Not on a private lesson (20 Nov 2026, Luther: plan balance
                // and plays are not relevant there).
                // Nor on a GAME (24 Nov 2026, Luther: "plan balance, warmup
                // and skills is actually useless here") — a game keeps only a
                // short pre-game warm-up, without minutes.
                if !isPrivateSession, session.sessionType != .game {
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
                    title: guideCtx != nil ? (isChinese ? "热身 · 第一部分" : "WARM-UP · BLOCK 1") : (isChinese ? "热身" : "WARMUP"),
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

                // Skills
                if session.sessionType != .game {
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

    // MARK: - Duration Intelligence Bar
    private var durationIntelligenceBar: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let status = durationStatus
        let progress = min(Double(totalPlannedMinutes) / Double(max(sessionDurationMinutes, 1)), 1.5)
        
        return HStack(spacing: 12) {
            Image(systemName: "clock.fill")
                .font(.system(size: 12))
                .foregroundColor(status.color)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(isChinese ? "\(totalPlannedMinutes) / \(sessionDurationMinutes) 分钟" : "\(totalPlannedMinutes) / \(sessionDurationMinutes) min")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                    
                    Text("•")
                        .foregroundStyle(.secondary)
                    
                    Text(status.message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(status.color)
                }
                
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.gray.opacity(0.15))
                            .frame(height: 4)
                        
                        RoundedRectangle(cornerRadius: 2)
                            .fill(status.color)
                            .frame(width: geo.size.width * min(progress, 1.0), height: 4)
                    }
                }
                .frame(height: 4)
            }
            
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(status.color.opacity(0.08))
        .cornerRadius(10)
    }
    
    // MARK: - Quick Picks Section
    private var quickPicksSection: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let drillsToShow = recentlyUsedDrills.isEmpty ? popularDrillsForAgeGroup : recentlyUsedDrills
        let title = recentlyUsedDrills.isEmpty 
            ? (isChinese ? "适合此年龄组" : "Popular for age group")
            : (isChinese ? "最近使用" : "Recently used")
        
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: recentlyUsedDrills.isEmpty ? "star.fill" : "clock.arrow.circlepath")
                    .font(.system(size: 11))
                    .foregroundColor(.purple)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.purple)
                Spacer()
            }
            .padding(.horizontal, 4)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(drillsToShow) { drill in
                        quickPickDrillChip(drill: drill)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.purple.opacity(0.06))
        .cornerRadius(12)
    }
    
    private func quickPickDrillChip(drill: DrillItem) -> some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        return Menu {
            Button {
                session.curriculum.warmupDrillIds.append(drill.id)
                trackDrillUsage(drill.id)
                saveSession()
            } label: {
                Label(isChinese ? "添加到热身" : "Add to Warmup", systemImage: "flame.fill")
            }
            Button {
                session.curriculum.skillDrillIds.append(drill.id)
                trackDrillUsage(drill.id)
                saveSession()
            } label: {
                Label(isChinese ? "添加到技能" : "Add to Skills", systemImage: "figure.basketball")
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: drill.category.icon)
                    .font(.system(size: 10))
                    .foregroundColor(Color.drillCategoryColor(drill.category))
                
                Text(drill.localizedName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                
                Text("\(drill.durationMinutes)m")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.purple.opacity(0.6))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.filmCard)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.purple.opacity(0.2), lineWidth: 1)
            )
        }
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
                        Text("\(drill.durationMinutes) min")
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
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if accessMode.canEdit {
                Button(role: .destructive) {
                    withAnimation { removeDrill(drill.id, from: section) }
                } label: {
                    Label(isChinese ? "删除" : "Delete", systemImage: "trash")
                }
            }
        }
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
    
    // MARK: - Recently Used Drills
    private var recentlyUsedDrillIds: [UUID] {
        (try? JSONDecoder().decode([UUID].self, from: recentlyUsedDrillIdsData)) ?? []
    }
    
    private func trackDrillUsage(_ drillId: UUID) {
        var ids = recentlyUsedDrillIds.filter { $0 != drillId }
        ids.insert(drillId, at: 0)
        let trimmed = Array(ids.prefix(10))
        if let encoded = try? JSONEncoder().encode(trimmed) {
            recentlyUsedDrillIdsData = encoded
        }
    }
    
    private var recentlyUsedDrills: [DrillItem] {
        recentlyUsedDrillIds.compactMap { id in
            dataManager.drills.first { $0.id == id }
        }.prefix(5).map { $0 }
    }
    
    private var popularDrillsForAgeGroup: [DrillItem] {
        guard let program = parentProgram else { return [] }
        let targetLevel: Int
        switch program.ageGroup {
        case .u6, .u8, .u10: targetLevel = 1
        case .u12, .u14: targetLevel = 2
        case .u16, .u18, .adult: targetLevel = 3
        }
        return dataManager.drills
            .filter { $0.difficulty.level == targetLevel || $0.isFavorite }
            .sorted { ($0.isFavorite ? 1 : 0) > ($1.isFavorite ? 1 : 0) }
            .prefix(5).map { $0 }
    }
    
    // MARK: - Duration Intelligence
    private var totalPlannedMinutes: Int {
        let warmupDrills = session.curriculum.warmupDrillIds.compactMap { id in
            dataManager.drills.first { $0.id == id }
        }
        let skillDrills = session.curriculum.skillDrillIds.compactMap { id in
            dataManager.drills.first { $0.id == id }
        }
        return warmupDrills.reduce(0) { $0 + $1.durationMinutes } + skillDrills.reduce(0) { $0 + $1.durationMinutes }
    }
    
    private var sessionDurationMinutes: Int {
        let diff = session.endTime.timeIntervalSince(session.startTime)
        return max(Int(diff / 60), 0)
    }
    
    private var durationStatus: (message: String, color: Color) {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let diff = sessionDurationMinutes - totalPlannedMinutes
        if diff > 15 {
            return (isChinese ? "还有 \(diff) 分钟可用" : "\(diff) min available", .green)
        } else if diff >= 0 {
            return (isChinese ? "计划紧凑" : "Well planned", .blue)
        } else {
            return (isChinese ? "超出 \(-diff) 分钟" : "\(-diff) min over", .orange)
        }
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
                .background(isWorkspace ? Color.clear : Color.filmCard)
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
            let available = (parentProgram == nil && !isPrivateSession) ? []
                : dataManager.students.filter { !takenIds.contains($0.id) }
            let banner = isPrivateSession
                ? AthletePickerSheet.Banner(
                    title: isChinese ? "仅加入本节课" : "This Session Only",
                    subtitle: isChinese
                        ? "学员会被标记为出席，并从他自己的私教课包扣一节课；不会加入这个训练班"
                        : "They're marked present and one session comes off their own private bundle. They don't join this class.",
                    tint: programColor)
                : AthletePickerSheet.Banner(
                    title: isChinese ? "从此课程开始计费" : "Sessions Count From Here",
                    subtitle: isChinese
                        ? "学员加入这个训练班以及本节和之后的课；合约课时从本节课开始计算"
                        : "They join this class, this session and the ones after it; their contract sessions count from this one",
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
                         : (isChinese ? "将新学员加入此训练班" : "Enroll a new student in this class"))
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

    private func enrollStudentsFromAttendance(studentIds: [UUID]) {
        guard !studentIds.isEmpty else { return }
        if isPrivateSession {
            addToThisSessionOnly(studentIds: studentIds)
            return
        }
        guard let program = parentProgram else { return }

        var didChangeSession = false

        for studentId in studentIds {
            // THE enrolment writer, so the athlete's own class pointer is set
            // too (this wrote the class's roster alone).
            if !program.enrolledStudentIds.contains(studentId) {
                dataManager.addStudentEnrollment(studentId: studentId, programId: program.id)
            }
            if !session.actualAttendeeIds.contains(studentId) {
                session.actualAttendeeIds.append(studentId)
                didChangeSession = true
            }
        }

        // Expected from now on: this class and the program's coming ones
        // (an athlete already enrolled may have been missing from them).
        dataManager.addToUpcomingRosters(studentIds: studentIds, programId: program.id, current: session.id)
        if !session.attendeeIds.isEmpty {
            for id in studentIds where !session.attendeeIds.contains(id) { session.attendeeIds.append(id) }
        }
        if didChangeSession {
            // Field-level attendance write — see `setAttendanceState`.
            dataManager.setSessionAttendance(
                sessionId: session.id,
                actualAttendeeIds: session.actualAttendeeIds,
                excusedAbsences: session.excusedAbsences
            )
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
        .background(FilmRoom.isOn ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.filmMaterial))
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
            guard let basePhoto = await RollCallPhotos.image(for: path) else {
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
            if let zh = chinese(coach.chineseName) { return zh }
            let me = dataManager.staffCoaches.first { $0.id == dataManager.loggedInCoachId }
                ?? dataManager.staffCoaches.first {
                    $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(
                        coach.name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                }
            if let zh = chinese(me?.chineseName) { return zh }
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
            location: session.location,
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
        // No trailing swipe (October 2026, Luther): Clear duplicated the
        // switch's middle position and the long-press menu, and Refund lives
        // on the contract sheet's "Sessions deducted" list.
        #endif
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
            Text(isChinese
                 ? "每位到场学员扣除 1 课时（如有课时包）。请假的学员不变。"
                 : "Each present student uses 1 session from their balance, if they have one. Excused students stay excused.")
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
    @State private var notesViewMode: NotesViewMode = .all
    @State private var notesSearchText = ""
    @State private var quickNoteTitle = ""
    @State private var quickNoteBody = ""
    @State private var showNotesStudio = false
    @State private var pinnedNoteIDs: Set<String> = []
    @State private var showNotesUtilities = false
    @State private var showMentionPanel = false
    @State private var showReminderPanel = false
    
    // iOS Notes style states
    @State private var showFloatingActionBar = false
    @State private var floatingBarAutoHideTask: Task<Void, Never>?
    @State private var showMentionPicker = false
    @State private var showTagPicker = false
    @State private var mentionSearchText = ""
    @State private var tagSearchText = ""
    
    private enum NotesEditorTarget: Hashable {
        case session
        case reflections
    }

    private enum NotesPane: Hashable { case notes, reminders }

    private enum QuickReminderDue: Hashable, CaseIterable {
        case beforeNextClass, tomorrow, nextWeek, custom
    }

    private enum NotesViewMode: Hashable {
        case all
        case sticky
        case templates
    }

    private struct SessionNoteCard: Identifiable, Hashable {
        let id: String
        let title: String
        let body: String
        let source: NotesEditorTarget
        let timeLabel: String?
    }

    private var activeCoachesForTagging: [StaffCoach] {
        Array(dataManager.staffCoaches.filter { $0.isActive }.prefix(8))
    }

    private var notesDelimiter: String { "\n\n---\n\n" }

    private var allNoteCards: [SessionNoteCard] {
        noteCards(from: session.notes ?? "", source: .session) +
        noteCards(from: session.coachNotes ?? "", source: .reflections)
    }

    private var filteredNoteCards: [SessionNoteCard] {
        let query = notesSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = allNoteCards
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.title.lowercased().contains(query) ||
            $0.body.lowercased().contains(query)
        }
    }

    private var stickyNoteCards: [SessionNoteCard] {
        let pinned = filteredNoteCards.filter { pinnedNoteIDs.contains($0.id) }
        if !pinned.isEmpty { return pinned }
        return Array(filteredNoteCards.prefix(6))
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

            if showMentionPicker { notesMentionPickerOverlay }
            if showTagPicker { notesTagPickerOverlay }
            if showFloatingActionBar && (notesPane == .notes || notesTabWidth >= 600) { notesFloatingActionBar }
        }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in if v.translation.height < -40 { showFloatingBar() } })
        .onChange(of: focusedNotesEditor) { _, target in
            if let target { notesEditorTarget = target }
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
                .onChange(of: text.wrappedValue) { _, newValue in
                    checkForMentionTrigger(in: newValue)
                }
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
        let showPlayer = session.status == .completed || session.status == .inProgress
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
                    } label: {
                        if quickReminderDue == choice { Label(dueLabel(for: choice), systemImage: "checkmark") }
                        else { Text(dueLabel(for: choice)) }
                    }
                }
            } label: {
                reminderChip(icon: "calendar",
                             text: quickReminderDue == .custom
                                ? quickReminderCustomDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                                : dueLabel(for: quickReminderDue),
                             active: true, tint: .accentColor)
            }
            .accessibilityIdentifier("reminders.due")
            if quickReminderDue == .custom {
                DatePicker("", selection: $quickReminderCustomDate, in: Date()...,
                           displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.compact)
            }

            if !athletes.isEmpty {
                Menu {
                    ForEach(athletes) { student in
                        Button {
                            if quickReminderStudents.contains(student.id) { quickReminderStudents.remove(student.id) }
                            else { quickReminderStudents.insert(student.id) }
                        } label: {
                            if quickReminderStudents.contains(student.id) { Label(student.primaryDisplayName, systemImage: "checkmark") }
                            else { Text(student.primaryDisplayName) }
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
    
    private var notesMentionPickerOverlay: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text(isChinese ? "提及" : "Mention")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(enrolledStudents.prefix(10)) { student in
                            Button {
                                insertMention("@\(student.name)")
                                showMentionPicker = false
                            } label: {
                                Text("@\(student.name.components(separatedBy: " ").first ?? student.name)")
                                    .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .tint(Color.accentColor)
                        }
                        ForEach(activeCoachesForTagging) { coach in
                            Button {
                                insertMention("@\(coach.name)")
                                showMentionPicker = false
                            } label: {
                                Text("@\(coach.name.components(separatedBy: " ").first ?? coach.name)")
                                    .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .tint(Color.accentColor)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
            .filmGlass(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, 12)
            .padding(.bottom, 80)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var notesTagPickerOverlay: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text(isChinese ? "标签" : "Tag")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["focus", "improve", "highlight", "followup", "urgent"], id: \.self) { tag in
                            Button {
                                insertMention("#\(tag)")
                                showTagPicker = false
                            } label: {
                                Text("#\(tag)")
                                    .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .tint(tag == "urgent" ? .red : .secondary)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
            .filmGlass(.regular, in: .rect(cornerRadius: 16))
            .padding(.horizontal, 12)
            .padding(.bottom, 80)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var notesFloatingActionBar: some View {
        HStack(spacing: 8) {
            Button {
                showNotesUtilities.toggle()
            } label: {
                Label(isChinese ? "笔记" : "Notes", systemImage: "square.grid.2x2")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.secondary)

            Button {
                withAnimation { showMentionPicker = true; showTagPicker = false }
            } label: {
                Label(isChinese ? "标签" : "Tag", systemImage: "at")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.secondary)

            Button {
                showReminderPanel.toggle()
            } label: {
                Label(isChinese ? "提醒" : "Remind", systemImage: "bell")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.secondary)

            Spacer()

            Button {
                appendQuickNote()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .tint(Color.accentColor)
            .sensoryFeedback(.success, trigger: activeNotesBinding.wrappedValue.count)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .filmGlass(.regular, in: Capsule())
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
    
    private func showFloatingBar() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { showFloatingActionBar = true }
        floatingBarAutoHideTask?.cancel()
        floatingBarAutoHideTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled {
                await MainActor.run { withAnimation { showFloatingActionBar = false } }
            }
        }
    }
    
    private func checkForMentionTrigger(in text: String) {
        let lastChar = text.last
        if lastChar == "@" { withAnimation { showMentionPicker = true; showTagPicker = false } }
        else if lastChar == "#" { withAnimation { showTagPicker = true; showMentionPicker = false } }
        else if lastChar == " " || lastChar == "\n" { withAnimation { showMentionPicker = false; showTagPicker = false } }
    }

    private var notesWorkspaceHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isChinese ? "课程笔记" : "Session Notes")
                .font(.system(size: 18, weight: .bold))

            Text(isChinese ? "一个干净编辑区，其他功能按需展开。" : "One clean editor block with utilities revealed only when needed.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                notesHintChip(icon: "note.text", label: isChinese ? "条目" : "Entries")
                notesHintChip(icon: "square.grid.2x2", label: isChinese ? "便签" : "Sticky")
                notesHintChip(icon: "bell", label: isChinese ? "提醒" : "Reminders")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.gray.opacity(0.14), lineWidth: 1)
        )
    }

    private func notesHintChip(icon: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }

    private var activeNotesTitle: String {
        notesEditorTarget == .session ? (isChinese ? "课程笔记" : "Session Notes") : (isChinese ? "教练复盘" : "Coach Reflections")
    }

    private var activeNotesPlaceholder: String {
        notesEditorTarget == .session
            ? (isChinese ? "记录课程流程、训练重点和观察…" : "Capture structure, coaching cues, and observations...")
            : (isChinese ? "课后复盘、下次改进与球员反馈…" : "Post-session review, adjustments, and feedback...")
    }

    private var activeNotesBinding: Binding<String> {
        if notesEditorTarget == .session {
            return Binding(
                get: { session.notes ?? "" },
                set: { session.notes = $0.isEmpty ? nil : $0 }
            )
        }

        return Binding(
            get: { session.coachNotes ?? "" },
            set: { session.coachNotes = $0.isEmpty ? nil : $0 }
        )
    }

    private var notesUtilityBar: some View {
        HStack(spacing: 8) {
            subtleUtilityButton(
                icon: "square.grid.2x2",
                title: isChinese ? "笔记" : "Notes",
                isActive: showNotesUtilities
            ) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showNotesUtilities.toggle()
                }
            }

            subtleUtilityButton(
                icon: "at",
                title: isChinese ? "标签" : "Tag",
                isActive: showMentionPanel
            ) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showMentionPanel.toggle()
                }
            }

            subtleUtilityButton(
                icon: "bell",
                title: isChinese ? "提醒" : "Remind",
                isActive: showReminderPanel
            ) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showReminderPanel.toggle()
                }
            }

            Spacer()

            Button {
                appendQuickNote()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(programColor)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!accessMode.canAddNotes)
        }
        .padding(10)
        .background(Color.filmCard)
        .cornerRadius(12)
    }

    private func subtleUtilityButton(icon: String, title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(isActive ? .white : AppTheme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(isActive ? programColor : Color.gray.opacity(0.12))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private var notesModeAndSearchBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                notesModeButton(.all, title: isChinese ? "全部" : "All")
                notesModeButton(.sticky, title: isChinese ? "便签" : "Sticky")
                notesModeButton(.templates, title: isChinese ? "模板" : "Templates")
                Spacer()
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                TextField(isChinese ? "搜索笔记" : "Search notes", text: $notesSearchText)
                    .font(.system(size: 13))

                if !notesSearchText.isEmpty {
                    Button {
                        notesSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(Color.gray.opacity(0.08))
            .cornerRadius(10)
        }
        .padding(12)
        .background(Color.filmCard)
        .cornerRadius(12)
    }

    private func notesModeButton(_ mode: NotesViewMode, title: String) -> some View {
        Button {
            notesViewMode = mode
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(notesViewMode == mode ? .white : AppTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(notesViewMode == mode ? programColor : Color.gray.opacity(0.12))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private var quickNoteComposer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isChinese ? "新建笔记" : "New Note")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    mentionTargetButton(title: isChinese ? "课程" : "Session", target: .session)
                    mentionTargetButton(title: isChinese ? "复盘" : "Reflection", target: .reflections)
                }
            }

            TextField(isChinese ? "标题" : "Title", text: $quickNoteTitle)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.08))
                .cornerRadius(8)

            TextField(isChinese ? "写下内容…" : "Write your note...", text: $quickNoteBody, axis: .vertical)
                .lineLimit(2...4)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.08))
                .cornerRadius(8)

            HStack {
                Text(isChinese ? "支持 @球员 / @教练 标签" : "Supports @player / @coach mentions")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    appendQuickNote()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text(isChinese ? "添加" : "Add")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(programColor)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .disabled(!accessMode.canAddNotes)
            }
        }
        .padding(12)
        .background(Color.filmCard)
        .cornerRadius(12)
    }

    private var notesCardsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if (notesViewMode == .sticky ? stickyNoteCards : filteredNoteCards).isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    Text(isChinese ? "还没有笔记，先创建一条。" : "No notes yet. Create your first one.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(Color.filmCard)
                .cornerRadius(12)
            } else if notesViewMode == .sticky {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(stickyNoteCards.indices, id: \.self) { index in
                        noteCardView(stickyNoteCards[index], index: index, compact: true)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(filteredNoteCards.indices, id: \.self) { index in
                        noteCardView(filteredNoteCards[index], index: index, compact: false)
                    }
                }
            }
        }
    }

    private func noteCardView(_ card: SessionNoteCard, index: Int, compact: Bool) -> some View {
        let pastelColors: [Color] = [
            Color.blue.opacity(0.14),
            Color.pink.opacity(0.16),
            Color.green.opacity(0.14),
            Color.yellow.opacity(0.16),
            Color.purple.opacity(0.14)
        ]
        let cardColor = pastelColors[index % pastelColors.count]

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(card.title)
                    .font(.system(size: compact ? 14 : 16, weight: .semibold))
                    .lineLimit(compact ? 2 : 1)
                Spacer(minLength: 6)
                if let timeLabel = card.timeLabel {
                    Text(timeLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if !card.body.isEmpty {
                Text(card.body)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(compact ? 3 : 2)
            }

            HStack {
                Text(card.source == .session ? (isChinese ? "课程" : "Session") : (isChinese ? "复盘" : "Reflection"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.7))
                    .cornerRadius(7)
                Spacer()
                Button {
                    if pinnedNoteIDs.contains(card.id) {
                        pinnedNoteIDs.remove(card.id)
                    } else {
                        pinnedNoteIDs.insert(card.id)
                    }
                } label: {
                    Image(systemName: pinnedNoteIDs.contains(card.id) ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardColor)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.12), lineWidth: 1)
        )
    }

    private var noteTemplatesSection: some View {
        let templates: [(String, String, NotesEditorTarget)] = [
            (
                isChinese ? "课程复盘" : "Session Review",
                isChinese ? "今天有效的训练点\n- \n\n下次调整\n- " : "What worked\n- \n\nAdjust next time\n- ",
                .reflections
            ),
            (
                isChinese ? "球员观察" : "Player Observation",
                isChinese ? "球员: @\n亮点:\n改进:\n下一步:" : "Player: @\nStrength:\nNeeds work:\nNext step:",
                .session
            ),
            (
                isChinese ? "训练计划笔记" : "Practice Plan Note",
                isChinese ? "目标\n- \n\n关键口令\n- \n\n结束回顾\n- " : "Objective\n- \n\nKey cues\n- \n\nDebrief\n- ",
                .session
            )
        ]

        return VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(templates.enumerated()), id: \.offset) { _, item in
                Button {
                    quickNoteTitle = item.0
                    quickNoteBody = item.1
                    notesEditorTarget = item.2
                    notesViewMode = .all
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.0)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(item.1.replacingOccurrences(of: "\n", with: " "))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.filmCard)
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var mentionsComposerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(isChinese ? "插入标签" : "Insert Mentions", systemImage: "at")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }

            HStack(spacing: 8) {
                mentionTargetButton(title: isChinese ? "课程笔记" : "Session", target: .session)
                mentionTargetButton(title: isChinese ? "教练复盘" : "Reflections", target: .reflections)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(enrolledStudents.prefix(12)) { student in
                        Button {
                            insertMention("@\(student.name)")
                        } label: {
                            Text("@\(student.name.components(separatedBy: " ").first ?? student.name)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.blue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.blue.opacity(0.1))
                                .cornerRadius(8)
                        }
                    }

                    ForEach(activeCoachesForTagging) { coach in
                        Button {
                            insertMention("@\(coach.name)")
                        } label: {
                            Text("@\(coach.name.components(separatedBy: " ").first ?? coach.name)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.purple)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.purple.opacity(0.1))
                                .cornerRadius(8)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.gray.opacity(0.14), lineWidth: 1)
        )
    }

    private func mentionTargetButton(title: String, target: NotesEditorTarget) -> some View {
        Button {
            notesEditorTarget = target
            focusedNotesEditor = target
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(notesEditorTarget == target ? .white : AppTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(notesEditorTarget == target ? programColor : Color.gray.opacity(0.12))
                .cornerRadius(8)
        }
    }

    private func notionEditorCard(
        title: String,
        icon: String,
        target: NotesEditorTarget,
        text: Binding<String>,
        placeholder: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                if notesEditorTarget == target {
                    Text(isChinese ? "编辑中" : "Editing")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(programColor)
                }
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: text)
                    .focused($focusedNotesEditor, equals: target)
                    .font(.system(size: 14))
                    .frame(minHeight: 160)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.gray.opacity(0.07))
                    .cornerRadius(10)
                    .disabled(!accessMode.canAddNotes)
                    .onTapGesture {
                        notesEditorTarget = target
                    }

                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.gray.opacity(0.14), lineWidth: 1)
        )
    }

    private func insertMention(_ mention: String) {
        guard accessMode.canAddNotes else { return }

        switch notesEditorTarget {
        case .session:
            let base = (session.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            session.notes = base.isEmpty ? "\(mention) " : "\(base) \(mention) "
            focusedNotesEditor = .session
        case .reflections:
            let base = (session.coachNotes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            session.coachNotes = base.isEmpty ? "\(mention) " : "\(base) \(mention) "
            focusedNotesEditor = .reflections
        }
    }

    private func appendQuickNote() {
        guard accessMode.canAddNotes else { return }

        let cleanBody = quickNoteBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBody.isEmpty else { return }

        let title = quickNoteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = title.isEmpty ? (isChinese ? "未命名笔记" : "Untitled Note") : title
        let timePrefix = isChinese ? "时间" : "Time"
        let entry = "\(resolvedTitle)\n\(cleanBody)\n\(timePrefix): \(Date().formatted(date: .omitted, time: .shortened))"

        switch notesEditorTarget {
        case .session:
            session.notes = appendEntry(entry, into: session.notes)
        case .reflections:
            session.coachNotes = appendEntry(entry, into: session.coachNotes)
        }

        quickNoteTitle = ""
        quickNoteBody = ""
        notesViewMode = .all
        saveSession()
    }

    private func appendEntry(_ entry: String, into existing: String?) -> String {
        let clean = (existing ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return entry }
        return clean + notesDelimiter + entry
    }

    private func noteCards(from text: String, source: NotesEditorTarget) -> [SessionNoteCard] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        return trimmed
            .components(separatedBy: notesDelimiter)
            .enumerated()
            .compactMap { index, raw in
                let cleanEntry = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanEntry.isEmpty else { return nil }

                let lines = cleanEntry.components(separatedBy: .newlines)
                let title = lines.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ?? (isChinese ? "未命名" : "Untitled")
                let timeLine = lines.first(where: {
                    $0.lowercased().hasPrefix("time:") || $0.hasPrefix("时间:") || $0.hasPrefix("时间：")
                })

                let body = lines
                    .dropFirst()
                    .filter {
                        let lowered = $0.lowercased()
                        return !lowered.hasPrefix("time:") && !$0.hasPrefix("时间:") && !$0.hasPrefix("时间：")
                    }
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let timeLabel = timeLine?
                    .replacingOccurrences(of: "Time:", with: "")
                    .replacingOccurrences(of: "time:", with: "")
                    .replacingOccurrences(of: "时间:", with: "")
                    .replacingOccurrences(of: "时间：", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                return SessionNoteCard(
                    id: "\(source == .session ? "s" : "r")-\(index)-\(title)",
                    title: title,
                    body: body,
                    source: source,
                    timeLabel: timeLabel
                )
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
    private func toggleAttendance(for studentId: UUID) {
        let willBePresent: Bool
        if session.actualAttendeeIds.contains(studentId) {
            session.actualAttendeeIds.removeAll { $0 == studentId }
            willBePresent = false
        } else {
            session.actualAttendeeIds.append(studentId)
            session.excusedAbsences.removeAll { $0 == studentId }
            willBePresent = true
        }
        // Field-level write — see `setAttendanceState` for rationale.
        dataManager.setStudentAttendanceState(
            sessionId: session.id,
            studentId: studentId,
            state: willBePresent ? .present : .absent
        )
    }
    
    private func skipSession(reason: SkipReason) {
        SessionLifecycle.apply(.skip(reason), to: &session)
        saveSession()
        HapticFeedback.notification(.warning)
    }

    private func cancelSession() {
        SessionLifecycle.apply(.cancel, to: &session)
        saveSession()
        HapticFeedback.notification(.warning)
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

private struct QuickCreateDrillInput {
    let title: String
    let steps: [String]
    let details: String
    let durationMinutes: Int
    let difficulty: DifficultyLevel
    let visibility: DrillLibraryVisibility
}

private struct QuickCreateDrillSheet: View {
    @Environment(\.dismiss) private var dismiss

    let section: CurriculumSection
    let onCreate: (QuickCreateDrillInput) -> Void

    @State private var title = ""
    @State private var details = ""
    @State private var stepsText = ""
    @State private var durationMinutes = 10
    @State private var difficulty: DifficultyLevel = .beginner
    @State private var visibility: DrillLibraryVisibility = .privateOnly

    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TextField(isChinese ? "训练标题" : "Drill title", text: $title)
                        .font(.system(size: 15, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(Color.filmCard)
                        .cornerRadius(10)

                    TextField(isChinese ? "训练描述（可选）" : "Description (optional)", text: $details, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.system(size: 14))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.filmCard)
                        .cornerRadius(10)

                    TextField(
                        isChinese ? "步骤（每行一个）" : "Steps (one per line)",
                        text: $stepsText,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.filmCard)
                    .cornerRadius(10)

                    HStack(spacing: 10) {
                        Picker(isChinese ? "时长" : "Duration", selection: $durationMinutes) {
                            ForEach([5, 8, 10, 12, 15, 20, 25, 30], id: \.self) { value in
                                Text(isChinese ? "\(value) 分钟" : "\(value) min").tag(value)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker(isChinese ? "难度" : "Difficulty", selection: $difficulty) {
                            ForEach(DifficultyLevel.allCases, id: \.self) { level in
                                Text(level.displayName).tag(level)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.filmCard)
                    .cornerRadius(10)

                    Picker(isChinese ? "可见性" : "Visibility", selection: $visibility) {
                        ForEach(DrillLibraryVisibility.allCases, id: \.self) { option in
                            Text(isChinese ? option.chineseTitle : option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.filmCard)
                    .cornerRadius(10)
                }
                .padding(16)
            }
            .filmRoomPage()
            .navigationTitle(isChinese ? "快速创建训练" : "Quick Create Drill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "添加" : "Add") {
                        let steps = stepsText
                            .split(separator: "\n")
                            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }

                        onCreate(
                            QuickCreateDrillInput(
                                title: title,
                                steps: steps,
                                details: details,
                                durationMinutes: durationMinutes,
                                difficulty: difficulty,
                                visibility: visibility
                            )
                        )
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                switch section {
                case .warmup: durationMinutes = 8
                case .main: durationMinutes = 12
                case .cooldown: durationMinutes = 10
                }
            }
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

// MARK: - DrillItem extension for intensity
extension DrillItem {
    var intensity: Int {
        switch difficulty {
        case .beginner: return 3
        case .intermediate: return 6
        case .advanced: return 9
        }
    }
}


// MARK: - Manage Session Students Sheet
struct ManageSessionStudentsSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    @Binding var session: SessionEvent
    let onSave: () -> Void
    
    @State private var searchText = ""
    
    private let isChinese = LocalizationManager.shared.currentLanguage == .chinese
    
    private var allStudents: [Student] {
        dataManager.students.sorted { $0.createdAt > $1.createdAt }
    }
    
    private var filteredStudents: [Student] {
        if searchText.isEmpty {
            return allStudents
        }
        let search = searchText.lowercased()
        return allStudents.filter { student in
            student.name.lowercased().contains(search) ||
            (student.chineseName?.lowercased().contains(search) ?? false)
        }
    }
    
    private var enrolledStudents: [Student] {
        allStudents.filter { session.attendeeIds.contains($0.id) }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Quick actions
                HStack(spacing: 12) {
                    Button {
                        session.attendeeIds = allStudents.map { $0.id }
                    } label: {
                        Text(isChinese ? "全选" : "Select All")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(Color.accentColor)

                    Button(role: .destructive) {
                        session.attendeeIds = []
                    } label: {
                        Text(isChinese ? "清除" : "Clear")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(.secondary)

                    Spacer()

                    Text("\(session.attendeeIds.count) \(isChinese ? "已选" : "selected")")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(session.attendeeIds.count)))
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

                // Student list
                List {
                    ForEach(filteredStudents) { student in
                        let isSelected = session.attendeeIds.contains(student.id)

                        Button {
                            if isSelected {
                                session.attendeeIds.removeAll { $0 == student.id }
                            } else {
                                session.attendeeIds.append(student.id)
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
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
