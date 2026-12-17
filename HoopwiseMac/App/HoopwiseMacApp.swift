import SwiftUI
import CoreSpotlight
import SwiftData

/// The native macOS app. Interface only: every rule, writer and document lives
/// in Shared/, which the iPhone and iPad app compiles too (AUDIT.md §2).
@main
struct HoopwiseMacApp: App {
    static let mainWindowId = "main"

    @NSApplicationDelegateAdaptor private var appDelegate: MacAppDelegate
    @StateObject private var data = DataManager.shared
    @StateObject private var language = LocalizationManager.shared
    @State private var launch = MacLaunch()

    var body: some Scene {
        WindowGroup(id: Self.mainWindowId) {
            Group {
                if launch.ready {
                    MainWindow()
                } else {
                    LaunchView(failure: launch.failure)
                }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .task { await launch.start(data: data) }
            .onOpenURL { url in MacOpenURL.handle(url) }
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                   let route = AppRoute(spotlightIdentifier: id) {
                    MacOpenURL.open(route)
                }
            }
            .background(SettingsOpenerInstaller())
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            HoopwiseCommands(data: data, language: language)
            SessionMenu()
            AthleteMenu()
            PlayMenu()
            DrillMenu()
            ClientMenu()
        }

        // Any item in a window of its own (double-click, ⌥⏎, Open in New Window).
        WindowGroup(for: MacRoute.self) { $route in
            Group {
                if let route { RouteView(route: route) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .frame(minWidth: 760, minHeight: 560)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1040, height: 760)

        // A play's steps drawn in a window of their own (SPEC.md §2).
        WindowGroup(id: PlayEditorWindow.id, for: PlayEditorTarget.self) { $target in
            Group {
                if let target { PlayEditorWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1360, height: 860)

        // A drill's drawing in a window of its own (SPEC.md §4.11).
        WindowGroup(id: DrillDrawingWindow.id, for: DrillDrawingTarget.self) { $target in
            Group {
                if let target { DrillDrawingWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1360, height: 860)

        // A film being cut, and a reel being edited, each in its own window (SPEC.md §4.12).
        WindowGroup(id: FilmCutWindow.id, for: FilmCutTarget.self) { $target in
            Group {
                if let target { FilmCutWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1320, height: 860)
        // The film desk: Film Study as one window (Direction B, 17 Dec 2026 —
        // step 1 of 7; HoopwiseMac/Film/FilmWindow.swift).
        WindowGroup(id: FilmWindow.id, for: FilmWindowTarget.self) { $target in
            Group {
                if let target { FilmWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        // A session's game film, every angle together (17 Dec 2026 — multicam).
        WindowGroup(id: GameFilmWindow.id, for: GameFilmTarget.self) { $target in
            Group {
                if let target { GameFilmWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1480, height: 900)
        WindowGroup(id: ReelEditorWindow.id, for: ReelTarget.self) { $target in
            Group {
                if let target { ReelEditorWindow(target: target) } else { EmptyView() }
            }
            .environmentObject(data)
            .environmentObject(language)
            .modelContainer(data.modelContainer)
            .id(language.currentLanguage)
        }
        .defaultSize(width: 1400, height: 900)

        // The Coach board: one window, kept as it is left (SPEC.md §4.15).
        Window(tr("Keyboard Shortcuts", "键盘快捷键"), id: ShortcutsWindow.id) {
            ShortcutsWindow()
        }
        .defaultSize(width: 520, height: 680)
        Window(tr("Coach Board", "战术板"), id: CoachBoardWindow.id) {
            CoachBoardWindow()
                .environmentObject(data)
                .environmentObject(language)
                .modelContainer(data.modelContainer)
                .id(language.currentLanguage)
        }
        .defaultSize(width: 1400, height: 900)

        Settings {
            MacSettings()
                .environmentObject(data)
                .environmentObject(language)
                .modelContainer(data.modelContainer)
                .id(language.currentLanguage)
        }
    }
}

/// AppKit-level settings the SwiftUI scene can't express.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Windows can be tabbed (File ▸ New Tab, Window ▸ Merge All Windows).
        NSWindow.allowsAutomaticWindowTabbing = true
        #if DEBUG
        // HOOPWISE_MAC_APPEARANCE=light|dark — evidence screenshots in both.
        switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_APPEARANCE"] {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        #endif
    }
}

/// While the store opens and the first load runs.
struct LaunchView: View {
    let failure: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            if let failure {
                Text(failure)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 420)
            } else {
                ProgressView()
                    .controlSize(.small)
                Text(tr("Opening your data…", "正在打开你的数据…"))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 900, minHeight: 600)
    }
}
