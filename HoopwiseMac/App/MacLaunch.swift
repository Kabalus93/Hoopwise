import SwiftUI

/// What the Mac does once at launch — the same sequence as the iPhone and iPad
/// (SAMApp.initializeApp): load everything, start the session monitor, then
/// the services only the Mac runs (the Claude Desktop connector).
@MainActor @Observable
final class MacLaunch {
    private(set) var ready = false
    private(set) var failure: String?
    private var started = false
    private static var lastRefresh = Date()

    /// At most once a minute when the app comes forward (APP-008).
    static func refreshIfStale(_ data: DataManager) async {
        guard Date().timeIntervalSince(lastRefresh) > 60 else { return }
        lastRefresh = Date()
        await data.refreshAllCaches()
    }

    func start(data: DataManager) async {
        guard !started else { return }
        started = true
        MacPictures.install()
        if let problem = SwiftDataManager.startupFailure {
            // The store opened local-only; say so, then carry on.
            failure = problem
        }
        await data.loadAllData()
        await SessionStatusMonitor.shared.startMonitoring(dataManager: data)
        #if HOOPWISE_MACDEV
        if MacDevStore.isDemo {
            SampleSeason.seedIfNeeded(dataManager: data)
            TeamStatsDemo.run(data)
            await data.refreshAllCaches()
        }
        #endif
        ConnectorLauncher.startIfWanted(data: data)
        ready = true
        // As on the iPhone and iPad (MainTabView), a little after launch: a
        // coach's photo still showing its background is cut out once.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            await CoachPhotoCutout.run(data)
        }
        // Roll-call photos still kept only as a file on this Mac go into Photos
        // (never asks permission; never from the development copy, which
        // shares the coach's real Photos library).
        #if !HOOPWISE_MACDEV
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            await RollCallPhotos.upgradeStoredPhotos(data)
        }
        #endif
        // Coming back to the app reloads what other devices changed.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await MacLaunch.refreshIfStale(data) }
        }
        #if DEBUG
        MacDebugOpen.run(data: data)
        #endif
    }
}

#if DEBUG
/// HOOPWISE_MAC_OPEN=settings:<tab> | session (the next session, else the
/// latest) | session:past (the latest with roll call taken) | team[:<name>] — opens a screen at launch so it can be captured by window id
/// without clicking (the coach's own HoopWise may be open beside it).
enum MacDebugOpen {
    @MainActor static func run(data: DataManager) {
        guard let value = ProcessInfo.processInfo.environment["HOOPWISE_MAC_OPEN"] else { return }
        let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            // HOOPWISE_MAC_WINDOW=1100x720 — the main window's content size.
            if let size = ProcessInfo.processInfo.environment["HOOPWISE_MAC_WINDOW"]?.split(separator: "x"),
               size.count == 2, let w = Double(size[0]), let h = Double(size[1]),
               let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.hasPrefix(HoopwiseMacApp.mainWindowId) == true })
                ?? NSApp.windows.first(where: { $0.isVisible }) {
                window.setContentSize(NSSize(width: w, height: h))
                window.center()
            }
            // HOOPWISE_MAC_SNAPSHOT=<name>[:seconds] — the app draws each of its
            // windows into ~/HoopwiseEvidence/<name>-<n>.png (dev build only;
            // no screen capture needed, so it works with HoopWise in the background).
            #if HOOPWISE_MACDEV
            if let spec = ProcessInfo.processInfo.environment["HOOPWISE_MAC_SNAPSHOT"] {
                let bits = spec.split(separator: ":").map(String.init)
                let wait = bits.count > 1 ? Double(bits[1]) ?? 6 : 6
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(wait))
                    MacSnapshot.write(name: bits[0])
                }
            }
            #endif
            switch parts.first {
            case "settings":
                MacSettingsTab.requested = parts.count > 1 ? MacSettingsTab(rawValue: parts[1]) : nil
                MacSettingsOpener.open()
            case "session":
                let sessions = data.scoped.sessionEvents.sorted { $0.startTime < $1.startTime }
                let which = parts.count > 1 ? parts[1] : ""
                let pick: SessionEvent? = switch which {
                case "past": sessions.last { $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty }
                case "filmed": sessions.last { !data.gameAngles(ofSession: $0.id).isEmpty }
                case "gameday": sessions.first { $0.sessionType == .game && $0.startTime > Date() }
                case "team": sessions.first { $0.sessionType == .teamPractice && $0.startTime > Date() } ?? sessions.last { $0.sessionType == .teamPractice }
                default: sessions.first { $0.startTime > Date() } ?? sessions.last
                }
                if let pick { NotificationCenter.default.post(name: .macOpenRoute, object: MacRoute.session(pick.id)) }
            case "game":
                // The newest session with a played game: its last game in a window.
                if let s = data.scoped.sessionEvents.filter({ !$0.games.isEmpty }).max(by: { $0.startTime < $1.startTime }),
                   let g = s.games.max(by: { $0.gameNumber < $1.gameNumber }) {
                    NotificationCenter.default.post(name: .macOpenGameWindow, object: MacRoute.game(session: s.id, game: g.id))
                }
            case "filmscore":
                // Scoring from film (18 Dec 2026): with HOOPWISE_MAC_DEMO_GAMEFILM=1
                // and HOOPWISE_MAC_PLACE=film (where the demo film is made),
                // a new game of the filmed session (the first game's teams)
                // opened on the demo film, once the film is in.
                Task { @MainActor in
                    for _ in 0..<40 {
                        if data.studyFilms.contains(where: { $0.game != nil }) { break }
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                    guard let film = data.studyFilms.first(where: { $0.game != nil }), let sid = film.game?.sessionId,
                          let session = data.sessionEvents.first(where: { $0.id == sid }),
                          let source = session.games.first(where: { $0.teams.count >= 2 }) else { return }
                    var g = session.games.first(where: { $0.film?.filmId == film.id }) ?? {
                        var made = SessionGame(sessionId: sid, gameNumber: (session.games.map(\.gameNumber).max() ?? 0) + 1,
                                               gameType: .twoTeam, teams: source.teams, activeTeamIds: source.activeTeamIds, status: .ready)
                        for i in made.teams.indices { made.teams[i].wins = 0; made.teams[i].losses = 0 }
                        data.appendSessionGame(toSessionId: sid, game: made)
                        return made
                    }()
                    if g.film == nil {
                        g = FilmScoring.begin(g, filmId: film.id, start: film.game?.effectiveStart ?? session.startTime)
                        data.updateSessionGame(inSessionId: sid, game: g)
                    }
                    NotificationCenter.default.post(name: .macOpenGameWindow, object: MacRoute.filmScore(session: sid, game: g.id, film: film.id))
                }
            case "board":
                NotificationCenter.default.post(name: .macOpenCoachBoard, object: nil)
            case "phaseplan":
                GuidePhaseGridWindow.openPreferred(data: data)
            case "team":
                // HOOPWISE_MAC_OPEN=team[:<name>] (+ HOOPWISE_MAC_TEAM_TAB=players|games|playbook).
                if let tab = ProcessInfo.processInfo.environment["HOOPWISE_MAC_TEAM_TAB"] {
                    UserDefaults.standard.set(tab, forKey: "team.page.tab")
                }
                let teams = data.scoped.teams
                let pick = parts.count > 1 ? teams.first { $0.name.localizedCaseInsensitiveContains(parts[1]) } : teams.first
                if let pick { NotificationCenter.default.post(name: .macOpenAppRoute, object: AppRoute.team(pick.id)) }
            case "coach":
                // HOOPWISE_MAC_OPEN=coach[:<name>] — the coach's card under Staff & Venues.
                let coaches = data.staffCoaches
                let pick = parts.count > 1 ? coaches.first { $0.name.localizedCaseInsensitiveContains(parts[1]) } : coaches.first
                if let pick { NotificationCenter.default.post(name: .macOpenAppRoute, object: AppRoute.coach(pick.id)) }
            case "selftest":
                #if HOOPWISE_MACDEV
                if MacDevStore.isDemo { MacSelfTest.run(parts.count > 1 ? parts[1] : "", data: data) }
                #endif
            default: break
            }
        }
    }
}
#endif

/// hoopwise:// links, Spotlight results and .hoopwise files.
enum MacOpenURL {
    static func handle(_ url: URL) {
        if url.scheme == AppRoute.scheme {
            if let route = AppRoute(url: url) { open(route) }
            return
        }
        // A .hoopwise bundle opened from Finder, Mail or AirDrop.
        NotificationCenter.default.post(name: .hoopwiseBundleOpenRequest, object: nil, userInfo: ["url": url])
    }

    /// Shows a route in the key main window, else in a window of its own.
    static func open(_ route: AppRoute) {
        if let mac = MacRoute(route) {
            NotificationCenter.default.post(name: .macOpenRoute, object: mac)
        } else {
            NotificationCenter.default.post(name: .macOpenAppRoute, object: route)
        }
    }
}

extension Notification.Name {
    /// Object: a MacRoute. The key main window shows it.
    static let macOpenRoute = Notification.Name("macOpenRoute")
    /// Object: an AppRoute a place shows (a class, a play, a coach…).
    static let macOpenAppRoute = Notification.Name("macOpenAppRoute")
    /// Object: a MacRoute opened in a window of its own (DEBUG hooks).
    static let macOpenGameWindow = Notification.Name("macOpenGameWindow")
    static let macOpenCoachBoard = Notification.Name("macOpenCoachBoard")
    /// Object: a GuidePhaseGridTarget, or nil for the last / preferred phase.
    static let macOpenPhasePlan = Notification.Name("macOpenPhasePlan")
}

/// Settings ▸ opened from places that are not views (the palette, Help).
enum MacSettingsOpener {
    @MainActor static var action: OpenSettingsAction?
    @MainActor static func open() { action?() }
}

struct SettingsOpenerInstaller: View {
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        Color.clear.onAppear { MacSettingsOpener.action = openSettings }
    }
}

/// The pictures Shared/ asks the app to draw (the court lives with the views):
/// a drill drawing's saved picture, and a play's first step for Spotlight.
@MainActor
enum MacPictures {
    static func install() {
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
            return renderer.nsImage
        }
        SpotlightIndex.playPicture = { play in
            guard let step = play.conceptPart?.sortedSteps.first else { return nil }
            let view = JournalPlayThumbnail(diagram: step.diagram, court: play.court, width: 180, height: 180)
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            return renderer.nsImage?.jpegData(compressionQuality: 0.82)
        }
    }
}
