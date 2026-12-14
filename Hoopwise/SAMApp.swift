import SwiftUI
import SwiftData
import UserNotifications
import CoreSpotlight

@main
struct SAMApp: App {
    @StateObject private var dataManager = SwiftDataManager.shared
    @Environment(\.scenePhase) private var scenePhase

    @State private var isInitialized = false
    @State private var hasOnboarded = UserDefaults.standard.bool(forKey: "hasOnboarded") || SAMApp.isSampleDevice

    /// A simulator marked for the sample season skips onboarding (DEBUG).
    private static var isSampleDevice: Bool {
        #if DEBUG
        return MainActor.assumeIsolated { SampleSeason.isWanted }
        #else
        return false
        #endif
    }

    init() {
        // Spotlight draws a play's first step with the library's thumbnail,
        // which lives with the views (Shared/ hands the drawing in).
        SpotlightIndex.playPicture = { play in
            guard let step = play.conceptPart?.sortedSteps.first else { return nil }
            let view = JournalPlayThumbnail(diagram: step.diagram, court: play.court, width: 180, height: 180)
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            return renderer.uiImage?.jpegData(compressionQuality: 0.82)
        }
        // A drill drawing's saved picture: its first step on its court
        // (the court is drawn by the views; Shared/ hands the drawing in).
        DrillDrawingMedia.drawPicture = { drawing in
            guard let first = drawing.steps.first else { return nil }
            let width: CGFloat = 1200
            let height = width / JournalPlayCourt.aspectRatio(drawing.court)
            let view = JournalPlayDiagramView(diagram: first.diagram, court: drawing.court)
                .frame(width: width, height: height)
                .background(Color.white)
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1.5
            renderer.isOpaque = true
            return renderer.uiImage
        }
        // The Mac's window is frosted glass and every layer above it is
        // clear (MacGlass; nothing off the Mac).
        MacGlass.install()
        #if targetEnvironment(macCatalyst)
        // Every popup on the Mac: no slide-up, window-sized (MacPresentation).
        MacPopups.install()
        // Claude Desktop connector (ClaudeConnector/): local MCP on 127.0.0.1,
        // only once the coach has turned it on in Profile → Claude Desktop.
        var connectorWanted = ConnectorSetup.isEnabled
        #if DEBUG
        // Demo copies verified over HTTP pass a token and expect the server.
        if ProcessInfo.processInfo.environment["HOOPWISE_CONNECTOR_TOKEN"] != nil { connectorWanted = true }
        #endif
        if connectorWanted {
            ConnectorServer.shared.start(dataManager: SwiftDataManager.shared)
        }
        #endif
    }

    /// Non-nil only in a DEBUG build launched with HOOPWISE_SHOT — the
    /// creation-sheet screenshot harness. Release builds compile to `nil`.
    private var debugSheetShot: String? {
        #if DEBUG
        return SheetGalleryDebug.requestedShot
        #else
        return nil
        #endif
    }

    /// SheetGalleryDebug only exists in DEBUG; Release never reaches this
    /// (debugSheetShot is nil there) but must still compile it.
    @ViewBuilder
    private func debugSheetRoot(shot: String) -> some View {
        #if DEBUG
        SheetGalleryDebug.root(shot: shot, dataManager: dataManager)
        #else
        EmptyView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !isInitialized {
                    splashView
                } else if let shot = debugSheetShot {
                    debugSheetRoot(shot: shot)
                } else if !hasOnboarded {
                    OnboardingView {
                        hasOnboarded = true
                    }
                    .environmentObject(dataManager)
                    .modelContainer(dataManager.modelContainer)
                } else {
                    mainAppContent
                }
            }
            .task { await initializeApp() }
            // A Spotlight result tapped (its identifier is the route).
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                   let route = AppRoute(spotlightIdentifier: id) {
                    AppRouter.open(route)
                }
            }
            .onOpenURL { url in
                // hoopwise:// links (widgets, Spotlight, Shortcuts, Siri):
                // every page with an AppRoute.
                if url.scheme == AppRoute.scheme {
                    if let route = AppRoute(url: url) { AppRouter.open(route) }
                    return
                }
                // External `.hoopwise` files (AirDrop, Mail, Files, Messages, etc.)
                // arrive here. We post a notification that OrganizationView
                // observes and opens the import preview sheet.
                NotificationCenter.default.post(
                    name: .hoopwiseBundleOpenRequest,
                    object: nil,
                    userInfo: ["url": url]
                )
            }
        }
        #if targetEnvironment(macCatalyst)
        // Never a second MAIN window: ⌘N is New Session, and the one extra
        // window is the Coach board (below).
        .handlesExternalEvents(matching: ["*"])
        #endif
        #if os(iOS)
        // Requested by SessionLiveActivityManager for a class's end time: a
        // finished class's Live Activity is removed without opening the app.
        .backgroundTask(.appRefresh(SessionLiveActivityManager.cleanupTaskId)) {
            await MainActor.run { SessionLiveActivityManager.shared.endFinished() }
        }
        #endif
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                guard isInitialized else { return }
                Task { await dataManager.refreshAllCaches() }
            default:
                break
            }
        }
        #if targetEnvironment(macCatalyst)
        // The Mac's menu bar: View → the four tabs, ⌘1–⌘4.
        .commands {
            // HOOPWISE ▸ Settings…
            CommandGroup(replacing: .appSettings) {
                Button(zh ? "设置…" : "Settings…") { openSettingsWindow() }.keyboardShortcut(",")
            }
            // FILE ▸ what a coach makes, then Reload.
            CommandGroup(replacing: .newItem) {
                Button(zh ? "新建课程…" : "New Session…") {
                    NotificationCenter.default.post(name: .hoopwiseNewSessionCommand, object: nil)
                }.keyboardShortcut("n")
                Button(zh ? "新建学员…" : "New Athlete…") {
                    NotificationCenter.default.post(name: .hoopwiseNewAthlete, object: nil)
                }.keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button(zh ? "新建训练班…" : "New Class…") { menu(.newProgram) }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                Button(zh ? "新建训练…" : "New Drill…") { menu(.newDrill) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Button(zh ? "新建战术…" : "New Play…") { menu(.newPlay) }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button(zh ? "新建球队…" : "New Team…") { menu(.newTeam) }
                Divider()
                Button(zh ? "重新载入数据" : "Reload Data") {
                    Task { await dataManager.refreshAllCaches() }
                }.keyboardShortcut("r")
            }
            // EDIT ▸ finding things. REPLACES the system Find group, whose ⌘F
            // reached the text system instead of this command.
            CommandGroup(replacing: .textEditing) {
                Button(zh ? "搜索全部…" : "Search Everything…") { menu(.search) }.keyboardShortcut("k")
                Button(zh ? "查找学员" : "Find Athlete") {
                    macCommandTrace("find")
                    NotificationCenter.default.post(name: .hoopwiseFindAthlete, object: nil)
                }.keyboardShortcut("f")
            }
            // VIEW ▸ the second window (Enter Full Screen is the system's).
            CommandGroup(before: .toolbar) {
                Button(zh ? "战术板窗口" : "Coach Board Window") {
                    NotificationCenter.default.post(name: .hoopwiseOpenBoardWindow, object: nil)
                }.keyboardShortcut("b", modifiers: [.command, .shift])
                Divider()
            }
            // GO ▸ every place in the sidebar, today, and the next class.
            CommandMenu(zh ? "前往" : "Go") {
                Button(zh ? "今天" : "Today") { menu(.today) }.keyboardShortcut("t")
                Button(zh ? "下一节课" : "Next Session") { openNextClass() }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button(zh ? "首页" : "Home") { selectTab(0) }.keyboardShortcut("1")
                Button(zh ? "课程" : "Sessions") { selectTab(1) }.keyboardShortcut("2")
                Button(zh ? "学员" : "Athletes") { selectTab(2) }.keyboardShortcut("3")
                Button(zh ? "收入" : "Revenue") { selectTab(3) }.keyboardShortcut("4")
                Divider()
                Button(zh ? "战术" : "Plays") { selectTab(4) }.keyboardShortcut("5")
                Button(zh ? "训练" : "Drills") { selectTab(5) }.keyboardShortcut("6")
                Button(zh ? "术语词典" : "Glossary") { selectTab(6) }.keyboardShortcut("7")
                Button(zh ? "训练指南" : "Guide") { selectTab(9) }.keyboardShortcut("0")
                Button(zh ? "录像研究" : "Film Study") { selectTab(10) }
                Divider()
                Button(zh ? "球队" : "Teams") { selectTab(7) }.keyboardShortcut("8")
                Button(zh ? "教练与场馆" : "Staff & venues") { selectTab(8) }.keyboardShortcut("9")
            }
            // HELP ▸ where Claude is set up (the system Help had no book to open).
            CommandGroup(replacing: .help) {
                Button(zh ? "设置 Claude Desktop 与应用内 Claude…" : "Set Up Claude Desktop and Claude in the App…") {
                    openSettingsWindow()
                }
            }
        }
        #endif

        // The Coach board beside the plan (the Mac; also what the DEBUG
        // film-room flag opens on an iPad simulator).
        WindowGroup(id: FilmRoom.boardWindowId) {
            CoachBoardWindow()
                .environmentObject(dataManager)
                .modelContainer(dataManager.modelContainer)
        }
        // Wide enough that the board names its tools and keeps its
        // inspector open (10 Dec 2026).
        .defaultSize(width: 1500, height: 1000)

        // Settings: a window of its own on the Mac.
        WindowGroup(id: FilmRoom.settingsWindowId, for: String.self) { _ in
            MacSettingsWindow()
                .environmentObject(dataManager)
                .modelContainer(dataManager.modelContainer)
        }
        .defaultSize(width: MacSettingsWindow.size.width, height: MacSettingsWindow.size.height)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// A menu command: show the place that carries it out, then ask it.
    private func menu(_ action: MacMenuAction) {
        macCommandTrace(action.rawValue)
        selectTab(action.place)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NotificationCenter.default.post(name: .hoopwiseMenuAction, object: action.rawValue)
        }
    }

    private func openSettingsWindow() {
        macCommandTrace("settings")
        NotificationCenter.default.post(name: .hoopwiseOpenSettingsWindow, object: nil)
    }

    /// Go ▸ Next Class: the class on now, else the next one to start.
    private func openNextClass() {
        macCommandTrace("nextClass")
        let now = Date()
        guard let next = dataManager.sessionEvents
            .filter({ $0.endTime > now && !SessionLifecycle.didNotHappen($0) })
            .min(by: { $0.startTime < $1.startTime }) else { return }
        NotificationCenter.default.post(name: .hoopwiseOpenSessionRequest, object: next.id)
    }

    private func selectTab(_ tab: Int) {
        NotificationCenter.default.post(name: .hoopwiseSelectTab, object: tab)
    }

    private var splashView: some View {
        ZStack {
            Color(red: 30/255, green: 58/255, blue: 138/255).ignoresSafeArea()
            VStack(spacing: 16) {
                Image("HoopwiseLogoWhite")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 120, height: 120)
                ProgressView().tint(.white)
            }
        }
    }

    @ViewBuilder
    private var mainAppContent: some View {
        MainTabView()
            .environmentObject(dataManager)
            .modelContainer(dataManager.modelContainer)
    }

    private func initializeApp() async {
        guard !isInitialized else { return }

        #if DEBUG
        // Unit tests are hosted in this app. Booting the data load, the
        // status monitor and the debug hooks alongside them destabilised the
        // test process; the tests drive their own manager.
        if SwiftDataManager.isRunningUnitTests {
            isInitialized = true
            return
        }
        #endif

        await dataManager.loadAllData()

        await SessionStatusMonitor.shared.startMonitoring(dataManager: dataManager)

        isInitialized = true

        #if DEBUG
        #if os(iOS)
        ScreenshotStore.prune(dataManager: dataManager)
        SampleSeason.seedIfNeeded(dataManager: dataManager)
        liveActivityDemoIfRequested()
        notificationCardDemoIfRequested()
        CalendarSync.runLocalTestIfRequested(dataManager: dataManager)
        #endif
        if SheetGalleryDebug.requestedShot != nil {
            SheetGalleryDebug.seedIfEmpty(dataManager: dataManager)
        }
        exportStatementIfRequested()
        exportGuideIfRequested()
        ClassListDebug.previewIfRequested(dataManager: dataManager)
        AttentionDebugReport.runIfRequested(dataManager: dataManager)
        runOrphanCensusIfRequested()
        #if DEBUG
        OrganizationDemoDebug.runIfRequested(dataManager: dataManager)
        #endif
        SessionInspectorDebug.runIfRequested(dataManager: dataManager)
        SessionInspectorDebug.seriesReportIfRequested(dataManager: dataManager)
        SessionInspectorDebug.seedFridayProgramIfRequested(dataManager: dataManager)
        SessionInspectorDebug.programProfileIfRequested(dataManager: dataManager)
        SessionInspectorDebug.adoptFridaySeriesIfRequested(dataManager: dataManager)
        SessionInspectorDebug.createMicroGroupsIfRequested(dataManager: dataManager)
        SessionInspectorDebug.applyAllMergesIfRequested(dataManager: dataManager)
        SessionInspectorDebug.rewindowDryRunIfRequested(dataManager: dataManager)
        SessionInspectorDebug.extendPlanDryRunIfRequested(dataManager: dataManager)
        SessionInspectorDebug.applyPlanReshapeIfRequested(dataManager: dataManager)
        SessionInspectorDebug.applyDedupeIfRequested(dataManager: dataManager)
        SessionInspectorDebug.venueCensusIfRequested(dataManager: dataManager)
        SessionInspectorDebug.foldStraySessionIfRequested(dataManager: dataManager)
        SessionInspectorDebug.phaseLanguageReportIfRequested(dataManager: dataManager)
        SessionInspectorDebug.dedupeRuleComparisonIfRequested(dataManager: dataManager)
        SessionInspectorDebug.expiryFlipReportIfRequested(dataManager: dataManager)
        #endif
    }

    #if DEBUG
    /// HOOPWISE_ORPHAN_CENSUS=1 → writes the referential-integrity census for
    /// the live store to the App Group's Library/Caches, pullable via
    /// devicectl. Read-only: the census never repairs anything.
    @MainActor
    private func runOrphanCensusIfRequested() {
        guard ProcessInfo.processInfo.environment["HOOPWISE_ORPHAN_CENSUS"] != nil,
              let url = WidgetShared.containerURL?
                .appendingPathComponent("Library/Caches/orphan-census.txt") else { return }
        let census = SessionIntegrity.census(sessions: dataManager.sessionEvents,
                                             programs: dataManager.programs,
                                             phases: dataManager.microCycles)

        // The dedupe DRY RUN rides along: same read-only guarantee, and the
        // two reports are only meaningful together.
        let redeemed = SessionDedupe.redeemedSessionIds(in: dataManager.contracts)
        let plan = SessionDedupe.plan(
            groups: SessionIntegrity.duplicateSessionGroups(in: dataManager.sessionEvents),
            redeemedSessionIds: redeemed)

        // Phase 2.1 adoption plan rides along — same read-only guarantee.
        let adoption = SessionAdoption.plan(sessions: dataManager.sessionEvents,
                                            programs: dataManager.programs,
                                            contracts: dataManager.contracts,
                                            students: dataManager.students)

        let phasePlan = PhaseAssignment.plan(sessions: dataManager.sessionEvents,
                                             phases: dataManager.microCycles)

        // The organizations census rides along (ORGANIZATIONS.md) — read-only.
        let orgCensus = OrganizationIntegrity.census(
            scope: dataManager.organizationScope, students: dataManager.students, programs: dataManager.programs,
            sessions: dataManager.sessionEvents, contracts: dataManager.contracts, teams: dataManager.teams,
            locations: dataManager.locations, coaches: dataManager.staffCoaches)
        let orgNames = Dictionary(OrganizationStore.organizations.map { ($0.id, $0.identity.displayName(chinese: false)) },
                                  uniquingKeysWith: { a, _ in a })
        let text = SessionIntegrity.report(census) + "\n\n" + OrganizationIntegrity.report(orgCensus, names: orgNames)
            + "\n\n" + SessionDedupe.report(plan)
            + "\n\n" + SessionAdoption.report(adoption)
            + "\n\n" + PhaseAssignment.report(phasePlan)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: url, options: .atomic)
    }
    #endif

    #if DEBUG
    /// Headless statement export for device verification — same channel as
    /// the widget traces. HOOPWISE_EXPORT_STATEMENT="<studentName>:<contractNo>"
    /// (set via `devicectl device process launch -e`) writes the PDF to the
    /// App Group's Library/Caches, pullable without root. Debug only, no UI.
    @MainActor
    private func exportStatementIfRequested() {
        guard let spec = ProcessInfo.processInfo
            .environment["HOOPWISE_EXPORT_STATEMENT"] else { return }
        let parts = spec.split(separator: ":")
        guard let namePart = parts.first else { return }
        let name = String(namePart)
        let contractNo = parts.count > 1 ? Int(parts[1]) : nil
        guard let student = dataManager.students.first(where: {
            $0.name.caseInsensitiveCompare(name) == .orderedSame || $0.chineseName == name
        }) else { return }
        let contracts = dataManager.contracts.filter { $0.studentId == student.id }
        guard let contract = contractNo
            .flatMap({ number in contracts.first { $0.contractNumber == number } })
            ?? contracts.first else { return }
        guard let input = AttendanceStatementDocument.makeInput(
                studentId: student.id, contract: contract, dataManager: dataManager),
              let dir = WidgetShared.containerURL?
                .appendingPathComponent("Library/Caches", isDirectory: true)
        else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        _ = try? AttendanceStatementDocument.render(
            input, to: dir.appendingPathComponent("statement-debug.pdf"))
    }

    #if os(iOS)
    /// HOOPWISE_LIVE_ACTIVITY_DEMO=<seconds>: a scratch 5-minute class
    /// starting that many seconds from now (never saved — a DEBUG scratch
    /// record, the sanctioned exception to SessionCreation-only construction),
    /// put through the same reconcile as real classes. "1" means 60 s (inside
    /// the 10-minute lead: "starts in" at once); 660 shows the scheduled
    /// start appearing a minute later. Background the app at once.
    @MainActor
    private func liveActivityDemoIfRequested() {
        guard let raw = ProcessInfo.processInfo.environment["HOOPWISE_LIVE_ACTIVITY_DEMO"],
              let value = Double(raw) else { return }
        SessionStatusMonitor.debugKeepDemoActivity = true
        let start = Date().addingTimeInterval(value == 1 ? 60 : value)
        let scratch = SessionEvent(programId: nil, title: "Demo · U10", date: start,
                                   startTime: start, endTime: start.addingTimeInterval(300),
                                   status: .scheduled, attendeeIds: [])
        SessionLiveActivityManager.shared.reconcile(
            targets: [.init(session: scratch, programName: "Demo", accentColorHex: "#007AFF")])
    }

    /// HOOPWISE_NOTIFY_DEMO=<kind>: one notification of that card kind
    /// (upcoming, started, completed, reminder, nextCycle) five seconds from
    /// now, stamped like the real one, so the expanded card can be checked.
    /// Background the app at once.
    private func notificationCardDemoIfRequested() {
        guard let raw = ProcessInfo.processInfo.environment["HOOPWISE_NOTIFY_DEMO"],
              let kind = NotificationCard.Kind(rawValue: raw) else { return }
        let lines: [NotificationCard.Kind: (String, String)] = [
            .upcoming: ("Session in 30 minutes", "U12 Development · 19:00"),
            .started: ("Time to coach", "Private session · 17:00"),
            .completed: ("Session complete", "U8 Elite · Review attendance"),
            .reminder: ("Bring the training bibs", "Pack both colours before leaving"),
            .nextCycle: ("Plan the next cycle", "U8 Elite · Two weeks to go"),
        ]
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted, let line = lines[kind] else { return }
            let content = UNMutableNotificationContent()
            NotificationCard.stamp(content, kind: kind, headline: line.0, detail: line.1)
            center.add(UNNotificationRequest(
                identifier: "notify-demo-\(raw)", content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
        }
    }
    #endif

    /// Headless Parent Guide export, same channel as the statement.
    /// HOOPWISE_EXPORT_GUIDE="<programName>" (or "*" for the first program)
    /// renders the PDF and the long image in English and Chinese through the
    /// same makeInput/render calls the Parent Guide screen uses, into the App
    /// Group's Library/Caches as guide-debug-{en,zh}.{pdf,jpg}. Append
    /// ":stress" to fill every coach-written field with long text — passed
    /// straight to makeInput, never saved — to exercise pagination.
    @MainActor
    private func exportGuideIfRequested() {
        guard let spec = ProcessInfo.processInfo
            .environment["HOOPWISE_EXPORT_GUIDE"] else { return }
        let parts = spec.split(separator: ":", omittingEmptySubsequences: false)
        let name = parts.first.map(String.init) ?? "*"
        let stress = parts.dropFirst().contains("stress")
        guard let program = name == "*" ? dataManager.programs.first
                : dataManager.programs.first(where: { $0.name == name }),
              let dir = WidgetShared.containerURL?
                .appendingPathComponent("Library/Caches", isDirectory: true)
        else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var notes = ProgramGuideStore.notes(for: program.id)
        if stress {
            let zh = "孩子们会在每节课里反复练习运球、传球和投篮的基本动作，教练会根据每个孩子的情况调整难度，让每个人都能在挑战中进步，并且学会在团队里沟通、互相鼓励。"
            let en = "Every session repeats the fundamentals — dribbling, passing and shooting — and the coach adjusts the difficulty for each child so everyone is stretched without being lost, and learns to talk and encourage teammates on court."
            let long = (0..<4).map { _ in zh + " " + en }.joined(separator: "\n\n")
            notes.purpose = long
            notes.sessionNote = zh + en
            notes.reviewNote = long
            notes.coachNote = long
            notes.homeActivity = zh + "\n" + en
        }
        for chinese in [false, true] {
            let input = ProgramGuideDocument.makeInput(
                program: program, dataManager: dataManager, notes: notes,
                academyName: ProgramGuideStore.academyName, isChinese: chinese)
            let tag = chinese ? "zh" : "en"
            _ = try? ProgramGuideDocument.renderPDF(
                input, to: dir.appendingPathComponent("guide-debug-\(tag).pdf"))
            if let image = try? ProgramGuideDocument.renderLongImage(input) {
                let target = dir.appendingPathComponent("guide-debug-\(tag).jpg")
                try? FileManager.default.removeItem(at: target)
                try? FileManager.default.copyItem(at: image, to: target)
            }
        }
    }
    #endif
}
