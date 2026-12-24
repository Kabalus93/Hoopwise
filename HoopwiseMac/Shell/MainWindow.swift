import SwiftUI

/// The main window (SPEC.md §2–3): sidebar | the place or item, a unified
/// toolbar, the inspector, the ⌘K palette. Each window or tab has its own
/// WindowModel and restores where it was.
struct MainWindow: View {
    @EnvironmentObject private var data: DataManager
    @EnvironmentObject private var language: LocalizationManager
    @State private var model = WindowModel()
    @SceneStorage("main.destination") private var storedDestination = ""
    @State private var columns: NavigationSplitViewVisibility = .all
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.openWindow) private var openWindow

    @State private var bundleToOpen: BundleURL?
    @State private var startupProblemShown = false
    @State private var welcoming = false
    static var startupProblemSeen = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(model: model)
        } detail: {
            DetailRouter(destination: model.destination, model: model)
                .environment(\.openTeam) { model.showTeam($0) }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { model.goBack() } label: { Label(tr("Back", "后退"), systemImage: "chevron.backward") }
                    .disabled(!model.canGoBack)
                    .help(tr("Back", "后退") + "  ⌘[")
                Button { model.goForward() } label: { Label(tr("Forward", "前进"), systemImage: "chevron.forward") }
                    .disabled(!model.canGoForward)
                    .help(tr("Forward", "前进") + "  ⌘]")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.paletteShown = true } label: {
                    Label(tr("Search Everything", "搜索全部"), systemImage: "magnifyingglass")
                }
                .help(tr("Search Everything", "搜索全部") + "  ⌘K")
            }
        }
        .navigationTitle(title)
        .overlay(alignment: .top) {
            if model.paletteShown {
                CommandPalette(model: model)
                    .padding(.top, 60)
                    .transition(.opacity)
            }
        }
        .focusedSceneValue(\.windowModel, model)
        // A link, Spotlight result or Siri asked for something: the main
        // window that was key last shows it.
        .onReceive(NotificationCenter.default.publisher(for: .macOpenRoute)) { note in
            guard MainWindowRegistry.lastActive === model, let route = note.object as? MacRoute else { return }
            if case .athlete(let id) = route { model.showAthlete(id) } else { model.go(.route(route)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .macOpenAppRoute)) { note in
            guard MainWindowRegistry.lastActive === model, let route = note.object as? AppRoute else { return }
            model.show(route)
        }
        .modifier(OpensLinks(model: model))
        // A .hoopwise file opened from Finder, Mail or AirDrop: what it would
        // change, before anything is merged.
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseBundleOpenRequest)) { note in
            guard MainWindowRegistry.lastActive === model, let url = note.userInfo?["url"] as? URL else { return }
            bundleToOpen = BundleURL(url: url)
        }
        .sheet(item: $bundleToOpen) { BundleImportSheet(url: $0.url) }
        // A save or load that failed says so until it is read (APP-033), and
        // a store that opened on this Mac only says so once (SVC-003).
        .alert(tr("Data Problem", "数据问题"), isPresented: Binding(get: { data.errorMessage != nil && MainWindowRegistry.lastActive === model },
                                                                set: { if !$0 { data.errorMessage = nil } })) {
            Button(tr("OK", "好")) { data.errorMessage = nil }
        } message: { Text(data.errorMessage ?? "") }
        .alert(tr("Your data opened on this Mac only", "数据只在这台 Mac 上打开"), isPresented: $startupProblemShown) {
            Button(tr("OK", "好")) {}
        } message: { Text(SwiftDataManager.startupFailure ?? "") }
        .task {
            if SwiftDataManager.startupFailure != nil, !MainWindow.startupProblemSeen {
                MainWindow.startupProblemSeen = true
                startupProblemShown = true
            }
        }
        .task {
            // After the store has loaded (a coach already named there is never asked).
            try? await Task.sleep(for: .seconds(1.5))
            if MacWelcome.needed(data) { welcoming = true }
        }
        .sheet(isPresented: $welcoming) { WelcomeSheet().environmentObject(data) }
        .onReceive(NotificationCenter.default.publisher(for: .macOpenCoachBoard)) { _ in openWindow(id: CoachBoardWindow.id) }
        .onReceive(NotificationCenter.default.publisher(for: .macOpenPhasePlan)) { note in
            guard MainWindowRegistry.lastActive == nil || MainWindowRegistry.lastActive === model else { return }
            let target = (note.object as? GuidePhaseGridTarget) ?? GuidePhaseGridWindow.preferred(data: data)
            openWindow(id: GuidePhaseGridWindow.id, value: target)
        }
        .onReceive(NotificationCenter.default.publisher(for: .macOpenGameWindow)) { note in
            guard MainWindowRegistry.lastActive === model, let route = note.object as? MacRoute else { return }
            openWindow(value: route)
        }
        .onChange(of: controlActiveState) { _, state in
            if state == .key { MainWindowRegistry.lastActive = model }
        }
        // After a skip, the class's plans moved on: offer the make-up
        // session (one window asks — the one that was key last).
        .alert(tr("Add a make-up session?", "要补一节课吗？"), isPresented: Binding(
            get: { data.makeUpOffer != nil && MainWindowRegistry.lastActive === model },
            set: { if !$0 { data.declineMakeUp() } }), presenting: data.makeUpOffer) { offer in
            Button(tr("Add Make-up Session", "添加补课")) { data.acceptMakeUp(offer) }
            Button(tr("No, Drop the Last Plan", "不用，去掉最后一个计划"), role: .cancel) { data.declineMakeUp() }
        } message: { offer in
            Text(MakeUpOfferWords.message(offer, chinese: LocalizationManager.shared.currentLanguage == .chinese))
        }
        .onAppear {
            model.storedDestination = storedDestination
            #if DEBUG
            // HOOPWISE_MAC_PLACE=<place> opens a sidebar place (screenshots).
            if let raw = ProcessInfo.processInfo.environment["HOOPWISE_MAC_PLACE"], let place = MacPlace(rawValue: raw) {
                model.go(.place(place))
            }
            #endif
            if MainWindowRegistry.lastActive == nil || controlActiveState == .key { MainWindowRegistry.lastActive = model }
            // A widget, link, Spotlight result or Siri launched the app: the
            // route waited for this window. After the restored destination,
            // which would otherwise replace it.
            OpensLinks.takeWaiting(model)
        }
        .onChange(of: model.destination) { _, _ in storedDestination = model.storedDestination }
        .frame(minWidth: 900, minHeight: 600)
        .macLocale()
        // The language switch rebuilds the window in the new language.
        .id(language.currentLanguage)
    }

    private var title: String {
        switch model.destination {
        case .place(let place): place.title
        case .route(.session(let id)): data.sessionEvents.first { $0.id == id }?.title ?? tr("Session", "课程")
        case .route(.athlete(let id)): data.students.first { $0.id == id }?.primaryDisplayName ?? tr("Athlete", "学员")
        case .route(.game), .route(.filmScore): tr("Game", "比赛")
        case nil: "Hoopsidian"
        }
    }
}

/// Widgets, links, Spotlight, Siri and Shortcuts (Shared/Services/
/// HoopwiseAppIntents.swift): what they ask for waits in AppRouter (a page)
/// or MacOpenURL (a sidebar place) until the main window takes it.
private struct OpensLinks: ViewModifier {
    let model: WindowModel

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenRoute)) { _ in take() }
            .onReceive(NotificationCenter.default.publisher(for: .macOpenPlace)) { _ in take() }
    }

    private func take() {
        guard MainWindowRegistry.lastActive === model else { return }
        Self.takeWaiting(model)
    }

    static func takeWaiting(_ model: WindowModel) {
        if let route = AppRouter.takePending() { model.show(route) }
        if let place = MacOpenURL.pendingPlace {
            MacOpenURL.pendingPlace = nil
            model.go(.place(place))
        }
    }
}

/// What a destination shows. Item kinds are added here as their screens
/// are built (MacRoute grows with them).
struct DetailRouter: View {
    let destination: MacDestination?
    let model: WindowModel

    var body: some View {
        switch destination {
        case .route(let route):
            RouteView(route: route)
        case .place(let place):
            PlaceView(place: place, model: model)
        case nil:
            // A new window opens on Today.
            TodayPage(model: model)
        }
    }
}

/// An item, in the main window's detail or a window of its own.
struct RouteView: View {
    let route: MacRoute

    var body: some View {
        switch route {
        case .session(let id):
            SessionPage(sessionId: id)
        case .athlete(let id):
            AthleteWindow(studentId: id)
        case .game(let session, let game):
            GameWindow(sessionId: session, gameId: game)
        case .filmScore(let session, let game, let film):
            GameWindow(sessionId: session, gameId: game, filmId: film)
        }
    }
}

/// A place's page. Places are added as their screens are built.
struct PlaceView: View {
    let place: MacPlace
    let model: WindowModel

    var body: some View {
        switch place {
        case .today: TodayPage(model: model)
        case .calendar: CalendarPage(model: model)
        case .athletes: AthletesPage(model: model)
        case .classes: ClassesPage(model: model)
        case .plays: PlaysPage(model: model)
        case .drills: DrillsPage(model: model)
        case .revenue: RevenuePage(model: model)
        case .teams: TeamsPage(model: model)
        case .film: FilmPage(model: model)
        case .guide: GuideLandingScreen()
        case .glossary: GlossaryPage(model: model)
        case .staff: StaffPage(model: model)
        default: WelcomeView(model: model)
        }
    }
}

/// Nothing chosen yet: what to do, and the shortcut to do it.
struct WelcomeView: View {
    let model: WindowModel

    var body: some View {
        ContentUnavailableView {
            Label("Hoopsidian", systemImage: "basketball")
        } description: {
            Text(tr("Choose a session under Up Next, or search for anything.",
                    "在“接下来”中选择一节课，或搜索任何内容。"))
        } actions: {
            Button(tr("Search Everything", "搜索全部")) { model.paletteShown = true }
        }
    }
}

private struct BundleURL: Identifiable { let url: URL; var id: URL { url } }
