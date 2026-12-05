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

    /// Widget tap-through target. One item drives one sheet so a session tap
    /// arriving while an athlete sheet is up just swaps the content.
    enum WidgetDeepLink: Identifiable {
        case session(SessionEvent)
        case athlete(Student)

        var id: UUID {
            switch self {
            case .session(let session): return session.id
            case .athlete(let student): return student.id
            }
        }
    }

    private var isChinese: Bool { localizationManager.currentLanguage == .chinese }

    /// A Mac command that belongs to one tab: show the tab, then tell it
    /// (after it has appeared) what to do.
    private func switchThenPost(tab: Int, _ name: Notification.Name) {
        selectedTab = tab
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            NotificationCenter.default.post(name: name, object: nil)
        }
    }

    /// The window's real width class, handed back to each tab's content
    /// (the TabView itself is forced compact for a bottom tab bar).
    @Environment(\.horizontalSizeClass) private var contentSizeClass

    var body: some View {
        ZStack(alignment: .top) {
            // THE MAC: a sidebar over the court instead of the tab bar
            // (25 Nov 2026 — Views/Mac/FilmRoom.swift). Mac Catalyst only.
            if FilmRoom.isOn {
                FilmRoomShell(selection: $selectedTab) { place in
                    switch place {
                    case .sessions: FlightySessionRootView()
                    case .athletes: StudentIntelligenceListView()
                    case .hub: FlightyHubView()
                    default: FlightyActionableDashboard()
                    }
                }
            } else {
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
            }

            // No in-app live pill (October 2026, Luther): it floated over
            // the app's own screens. The live session lives where iOS puts
            // it — the Lock Screen and the Dynamic Island, shown whenever
            // the app is not in front (iOS never shows an app's own activity
            // while that app is open).
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: engineActive)
        .onReceive(LiveSessionEngine.shared.$session.map { $0 != nil }.removeDuplicates()) { engineActive = $0 }
        .tint(Color.accentColor)
        // The Mac does not follow the theme switch: its room is light while
        // the app is in front and dark glass behind (MacFocus).
        .preferredColorScheme(themeManager.isDarkMode ? .dark : .light)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onReceive(LiveSessionEngine.shared.$rollCallPromptPending.removeDuplicates().dropFirst()) { pending in
            // The engine's 5-minute reminder: a global sheet so it is seen
            // whichever tab is open.
            // Not on the Mac (2 Dec 2026, Luther: "no roll-call on mac").
            if pending && !FilmRoom.isOn { showingRollCallFromBanner = true }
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
        .onAppear {
            consumePendingWidgetRoute()
            if FilmRoom.isOn { MacFocus.set(active: MacFocus.isActive) }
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
            #if DEBUG
            ProfileBackgroundDebugShot.importDemoCutouts(dataManager: dataManager)
            ProfileBackgroundBatch.debugRunIfAsked(dataManager: dataManager)
            #endif
            #if targetEnvironment(macCatalyst)
            MacWindow.configure()
            #if DEBUG
            // Agent check of the Mac commands without a keyboard:
            // HOOPWISE_MAC_COMMAND=newSession|newAthlete|find.
            // Also any MacMenuAction (settings, search, newProgram, newDrill,
            // newPlay, newTeam, today): its place, then the action.
            if let command = ProcessInfo.processInfo.environment["HOOPWISE_MAC_COMMAND"] {
                if let action = MacMenuAction(rawValue: command) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        NotificationCenter.default.post(name: .hoopwiseSelectTab, object: action.place)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            NotificationCenter.default.post(name: .hoopwiseMenuAction, object: action.rawValue)
                        }
                    }
                } else {
                    let name: Notification.Name = command == "newSession" ? .hoopwiseNewSessionCommand
                        : command == "newAthlete" ? .hoopwiseNewAthlete : .hoopwiseFindAthlete
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        NotificationCenter.default.post(name: name, object: nil)
                    }
                }
            }
            #endif
            #endif
        }
        // ⌘1–⌘4 (the Mac's View menu).
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseSelectTab)) { note in
            if let tab = note.object as? Int { selectedTab = tab }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseFindAthlete)) { _ in
            switchThenPost(tab: 2, .hoopwiseFocusAthleteSearch)
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseNewAthlete)) { _ in
            switchThenPost(tab: 2, .hoopwiseOpenAddAthlete)
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseNewSessionCommand)) { _ in
            switchThenPost(tab: 1, .hoopwiseNewSession)
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenSessionRequest)) { note in
            PendingWidgetRoute.pending = nil
            if let id = note.object as? UUID { openWidgetSession(id) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenAthleteRequest)) { note in
            PendingWidgetRoute.pending = nil
            if let id = note.object as? UUID { openWidgetAthlete(id) }
        }
        .makeUpOfferAlert()
        .sheet(item: $widgetDeepLink) { link in
            switch link {
            case .session(let session):
                NavigationStack {
                    FlightySessionPageView(session: session, accessMode: .execution)
                }
            case .athlete(let student):
                NavigationStack {
                    StudentDetailView(student: student)
                }
            }
        }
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

    private func consumePendingWidgetRoute() {
        guard let route = PendingWidgetRoute.pending else { return }
        PendingWidgetRoute.pending = nil
        WidgetSnapshotWriter.traceDeepLink("cold-start pending route consumed")
        switch route {
        case .session(let id): openWidgetSession(id)
        case .athlete(let id): openWidgetAthlete(id)
        }
    }

    private func openWidgetSession(_ id: UUID) {
        let session = dataManager.sessionEvents.first(where: { $0.id == id })
        WidgetSnapshotWriter.traceDeepLink("session \(id) found=\(session != nil)")
        guard let session else { return }
        // The Mac: a class opens in the work area, not in a popup.
        if FilmRoom.isOn {
            NotificationCenter.default.post(name: .hoopwiseFilmRoomOpenSession, object: session.id)
            return
        }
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
