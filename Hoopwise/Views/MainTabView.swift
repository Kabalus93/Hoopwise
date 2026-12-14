import SwiftUI
import Foundation
import Combine

// MARK: - Navigation Notification Names
extension Notification.Name {
    /// Open the live-session screen from anywhere in the app. The persistent
    /// pill and the dashboard's live card both post this.
    static let openLiveSession = Notification.Name("openLiveSession")
}

struct MainTabView: View {
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var themeManager = ThemeManager.shared
    @ObservedObject private var localizationManager = LocalizationManager.shared
    @ObservedObject private var sessionMonitor = SessionStatusMonitor.shared
    /// NOT observed (audit, per-draw recomputes): the engine publishes every
    /// second during a class, which redrew the whole tab view each second.
    /// The two things read here are mirrored when they change.
    private var liveEngine: LiveSessionEngine { LiveSessionEngine.shared }
    @State private var engineActive = LiveSessionEngine.shared.isActive
    @SceneStorage("selectedTab") private var selectedTab: Int = 0
    @State private var showingRollCallFromBanner = false
    @State private var widgetDeepLink: WidgetDeepLink?

    /// Where a link, a Spotlight result or Siri lands (AppRoute). One item
    /// drives one sheet so a second tap arriving while a page is up just
    /// swaps the content.
    enum WidgetDeepLink: Identifiable {
        case session(SessionEvent)
        case athlete(Student)
        case privateClient(Contract)
        case program(Program)
        case team(UUID)
        case coach(StaffCoach)
        case play(JournalPlay)
        case drill(DrillItem)
        case lexicon(Lexicon.Located)
        case studyPlayer(UUID)
        case film(UUID)
        case reel(UUID)

        var id: String {
            switch self {
            case .session(let session): return "s" + session.id.uuidString
            case .athlete(let student): return "a" + student.id.uuidString
            case .privateClient(let contract): return "c" + contract.id.uuidString
            case .program(let program): return "p" + program.id.uuidString
            case .team(let id): return "t" + id.uuidString
            case .coach(let coach): return "k" + coach.id.uuidString
            case .play(let play): return "y" + play.planRef.key
            case .drill(let drill): return "d" + drill.id.uuidString
            case .lexicon(let item): return "l" + item.id
            case .studyPlayer(let id): return "u" + id.uuidString
            case .film(let id): return "f" + id.uuidString
            case .reel(let id): return "r" + id.uuidString
            }
        }
    }

    private var isChinese: Bool { localizationManager.currentLanguage == .chinese }

    /// The window's real width class, handed back to each tab's content
    /// (the TabView itself is forced compact for a bottom tab bar).
    @Environment(\.horizontalSizeClass) private var contentSizeClass

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                Tab(isChinese ? "首页" : "Home", systemImage: "house.fill", value: 0) {
                    FlightyActionableDashboard()
                        .environment(\.horizontalSizeClass, contentSizeClass)
                }

                Tab(isChinese ? "课程" : "Sessions", systemImage: "calendar", value: 1) {
                    FlightySessionRootView()
                        .environment(\.horizontalSizeClass, contentSizeClass)
                }

                Tab(isChinese ? "学员" : "Athletes", systemImage: "person.2.fill", value: 2) {
                    // The page owns its navigation: a stack on the phone, two
                    // panes on the iPad (a stack here merged both panes' bars).
                    StudentIntelligenceListView()
                        .environment(\.horizontalSizeClass, contentSizeClass)
                }

                Tab(isChinese ? "中心" : "Hub", systemImage: "square.grid.2x2.fill", value: 3) {
                    FlightyHubView()
                        .environment(\.horizontalSizeClass, contentSizeClass)
                }
            }
            // The tab bar sits at the BOTTOM on iPad too (Luther, November
            // 2026). iPadOS draws a top bar for a regular-width TabView, so
            // the TabView is told it is compact (the bottom bar) and every
            // tab's content gets the real size class back — the iPad split
            // views still see .regular.
            .environment(\.horizontalSizeClass, .compact)

            // No in-app live pill (October 2026, Luther): it floated over
            // the app's own screens. The live session lives where iOS puts
            // it — the Lock Screen and the Dynamic Island, shown whenever
            // the app is not in front (iOS never shows an app's own activity
            // while that app is open).
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: engineActive)
        .onReceive(LiveSessionEngine.shared.$session.map { $0 != nil }.removeDuplicates()) { engineActive = $0 }
        .tint(Color.accentColor)
        .preferredColorScheme(themeManager.isDarkMode ? .dark : .light)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onReceive(LiveSessionEngine.shared.$rollCallPromptPending.removeDuplicates().dropFirst()) { pending in
            // The engine's 5-minute reminder: a global sheet so it is seen
            // whichever tab is open.
            if pending { showingRollCallFromBanner = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLiveSession)) { _ in
            if let live = liveEngine.session { openWidgetSession(live.id) }
        }
        // Audit #9: a store that could not open, or a save that failed, is
        // said — both used to be set and read by nothing.
        .alert(isChinese ? "数据问题" : "Data problem",
               isPresented: Binding(get: { dataManager.errorMessage != nil },
                                    set: { if !$0 { dataManager.errorMessage = nil } })) {
            Button("OK", role: .cancel) { dataManager.errorMessage = nil }
        } message: {
            Text(dataManager.errorMessage ?? "")
        }
        // Widget deep links (the one sanctioned freeze exception). onReceive
        // handles warm taps; onAppear drains a route queued during cold start,
        // when the URL arrived before this view existed.
        .onAppear { handleAppear() }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenSessionRequest)) { note in
            if let id = note.object as? UUID { openWidgetSession(id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenAthleteRequest)) { note in
            if let id = note.object as? UUID { openWidgetAthlete(id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenRoute)) { note in
            AppRouter.pending = nil
            if let route = note.object as? AppRoute { open(route) }
        }
        .makeUpOfferAlert()
        .sheet(item: $widgetDeepLink) { link in deepLinkPage(link) }
        .sheet(isPresented: $showingRollCallFromBanner, onDismiss: {
            liveEngine.dismissRollCallPrompt()
        }) {
            RollCallPhotoSheet(programColor: Color(hex: liveEngine.programColorHex), reason: .endingSoon) { image in
                #if os(iOS)
                if let s = liveEngine.session,
                   let path = PhotoCaptureManager.shared.saveAttendancePhoto(image, for: s.id) {
                    // The photo ALONE (14 Nov 2026): the engine's copy dates
                    // from the start of class, and saving it whole erased
                    // every game and mark recorded since.
                    dataManager.setSessionAttendancePhoto(sessionId: s.id, path: path)
                    var updated = s
                    updated.attendancePhotoPath = path
                    liveEngine.session = updated
                    // Then into Photos, so every device sees it.
                    Task { @MainActor in
                        guard let reference = await RollCallPhotos.save(image, for: s.id) else { return }
                        dataManager.setAttendancePhotoReferences([s.id: reference])
                    }
                }
                #endif
                liveEngine.dismissRollCallPrompt()
            }
        }
    }

    // MARK: - Widget deep-link routing

    /// Widget / Spotlight / Siri routes queued during a cold start, and the
    /// one-time launch work (kept out of `body`: the Mac compiler ran out of
    /// type-checking time on the inline closure).
    private func handleAppear() {
        if let route = AppRouter.takePending() { open(route) }
        // Roll-call photos still kept only on this device go into Photos
        // (never asks for permission; never from a demo store, which
        // shares the real Photos library).
        #if DEBUG
        let demoStore = ScreenshotStore.isActive
        #else
        let demoStore = false
        #endif
        if !demoStore {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(8))
                await RollCallPhotos.upgradeStoredPhotos(dataManager)
            }
        }
        // Coaches' photos without their background (13 Dec 2026), once per photo.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            await CoachPhotoCutout.run(dataManager)
        }
        #if DEBUG
        ProfileBackgroundDebugShot.importDemoCutouts(dataManager: dataManager)
        ProfileBackgroundBatch.debugRunIfAsked(dataManager: dataManager)
        #endif
    }

    /// The page a route opens, in the route sheet.
    @ViewBuilder
    private func deepLinkPage(_ link: WidgetDeepLink) -> some View {
        switch link {
        case .session(let session):
            NavigationStack {
                FlightySessionPageView(session: session, accessMode: .execution)
            }
        case .athlete(let student):
            NavigationStack {
                StudentDetailView(student: student)
            }
        case .privateClient(let contract):
            ContractPage(contract: contract)
        case .coach(let coach):
            CoachProfileDetailView(coach: coach)
        case .program(let program):
            routedPage { FlightyProgramDetailView(program: program) }
        case .team(let id):
            routedPage { TeamDetailView(teamId: id) }
        case .play(let play):
            routedPage { JournalPlayScreen(play: play) }
        case .drill(let drill):
            routedPage { DrillDetailView(drill: drill) }
        case .lexicon(let item):
            routedPage { LexiconEntryView(item: item) }
        case .studyPlayer(let id):
            routedPage { StudyPlayerPage(playerId: id) }
        case .film(let id):
            routedPage { FilmCutScreen(filmId: id) }
        case .reel(let id):
            routedPage { ReelScreen(reelId: id) }
        }
    }

    /// A routed page in a sheet of its own, with a Done to close it.
    private func routedPage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(isChinese ? "完成" : "Done") { widgetDeepLink = nil }
                    }
                }
        }
    }

    /// Opens a route's page. A record that no longer exists is dropped.
    private func open(_ route: AppRoute) {
        WidgetSnapshotWriter.traceDeepLink("route \(route.spotlightIdentifier)")
        switch route {
        case .session(let id): openWidgetSession(id)
        case .athlete(let id): openWidgetAthlete(id)
        case .privateClient(let id):
            if let contract = dataManager.contracts.first(where: { $0.id == id }) { widgetDeepLink = .privateClient(contract) }
        case .program(let id):
            if let program = dataManager.programs.first(where: { $0.id == id }) { widgetDeepLink = .program(program) }
        case .team(let id):
            if dataManager.teams.contains(where: { $0.id == id }) { widgetDeepLink = .team(id) }
        case .coach(let id):
            if let coach = dataManager.staffCoaches.first(where: { $0.id == id }) { widgetDeepLink = .coach(coach) }
        case .play(let key):
            if let play = SpotlightIndex.play(key: key, in: dataManager) { widgetDeepLink = .play(play) }
        case .drill(let id):
            if let drill = dataManager.drills.first(where: { $0.id == id }) { widgetDeepLink = .drill(drill) }
        case .lexicon(let key):
            if let item = Lexicon.shared.located(stableId: key) { widgetDeepLink = .lexicon(item) }
        case .studyPlayer(let id):
            if PlayerStudyStore.shared.player(id) != nil { widgetDeepLink = .studyPlayer(id) }
        case .film(let id):
            if FilmStudyStore.shared.film(id) != nil { widgetDeepLink = .film(id) }
        case .reel(let id):
            if ReelStore.shared.reel(id) != nil { widgetDeepLink = .reel(id) }
        }
    }

    private func openWidgetSession(_ id: UUID) {
        let session = dataManager.sessionEvents.first(where: { $0.id == id })
        WidgetSnapshotWriter.traceDeepLink("session \(id) found=\(session != nil)")
        guard let session else { return }
        widgetDeepLink = .session(session)
    }

    private func openWidgetAthlete(_ id: UUID) {
        let student = dataManager.students.first(where: { $0.id == id })
        WidgetSnapshotWriter.traceDeepLink("athlete \(id) found=\(student != nil)")
        guard let student else { return }
        widgetDeepLink = .athlete(student)
    }
}

// MARK: - Scroll Offset Preference Key
struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

#Preview {
    MainTabView()
        .environmentObject(DataManager.shared)
}
