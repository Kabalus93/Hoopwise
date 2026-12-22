import SwiftUI

/// The menu bar (SPEC.md §5). A command is here only once what it does is
/// built; each one is enabled only when it applies to the key window. The
/// shortcut table in SPEC.md §6 is the source of truth for every key.
struct HoopwiseCommands: Commands {
    @ObservedObject var data: DataManager
    @ObservedObject var language: LocalizationManager
    @FocusedValue(\.windowModel) private var window
    @FocusedValue(\.calendarCommands) private var calendar
    @FocusedValue(\.athleteCommands) private var athlete
    @FocusedValue(\.playLibraryCommands) private var playLibrary
    @FocusedValue(\.boardCommands) private var board
    @FocusedValue(\.drillLibraryCommands) private var drillLibrary
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        SidebarCommands()
        ToolbarCommands()
        InspectorCommands()

        // FILE
        CommandGroup(replacing: .newItem) {
            Button(tr("New Session…", "新建课程…")) {
                if let calendar { calendar.newSession() } else { window?.go(.place(.calendar)); window?.pendingNewSession = true }
            }
            .keyboardShortcut("n")
            .disabled(window == nil && calendar == nil)
            Button(tr("New Athlete…", "新建学员…")) {
                if let athlete { athlete.new() } else { window?.go(.place(.athletes)); window?.pendingNewAthlete = true }
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(window == nil && athlete == nil)
            Button(tr("New Class…", "新建训练班…")) { window?.go(.place(.classes)); window?.pendingNewClass = true }
                .keyboardShortcut("c", modifiers: [.command, .control])
                .disabled(window == nil)
            Button(tr("New Play…", "新建战术…")) {
                if let playLibrary { playLibrary.new() } else { window?.go(.place(.plays)); window?.pendingNewPlay = true }
            }
            .keyboardShortcut("p", modifiers: [.command, .control])
            .disabled(window == nil && playLibrary == nil)
            Button(tr("New Drill…", "新建训练…")) {
                if let drillLibrary { drillLibrary.new() } else { window?.go(.place(.drills)); window?.pendingNewDrill = true }
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .disabled(window == nil && drillLibrary == nil)
            Button(tr("New Team…", "新建球队…")) { window?.go(.place(.teams)); window?.pendingNewTeam = true }
                .disabled(window == nil)
            Divider()
            Button(tr("Save Board as Play…", "把战术板存为战术…")) { board?.saveAsPlay() }.disabled(board == nil)
            Button(tr("Save Board as Drill…", "把战术板存为训练…")) { board?.saveAsDrill() }.disabled(board == nil)
            Divider()
            Button(tr("New Window", "新建窗口")) { openWindow(id: HoopwiseMacApp.mainWindowId) }
                .keyboardShortcut("n", modifiers: [.command, .option])
            Button(tr("New Tab", "新建标签页")) { MacTabs.newTab(openWindow: openWindow) }
                .keyboardShortcut("t")
            Divider()
            Button(tr("Reload Data", "重新载入数据")) { Task { await data.refreshAllCaches() } }
                .keyboardShortcut("r")
        }

        // EDIT ▸ Search Everything (Linear's ⌘K).
        CommandGroup(after: .textEditing) {
            Button(tr("Search Everything…", "搜索全部…")) { window?.paletteShown = true }
                .keyboardShortcut("k")
                .disabled(window == nil)
            Button(tr("Find Athlete…", "查找学员…")) {
                window?.pendingFind = true
                window?.go(.place(.athletes))
            }
            .keyboardShortcut("f", modifiers: [.command, .option])
            .disabled(window == nil)
        }

        // VIEW ▸ the calendar's scale (enabled with the calendar in front).
        CommandGroup(after: .toolbar) {
            Divider()
            Button(tr("Phase Plan", "阶段计划")) { GuidePhaseGridWindow.openPreferred(data: data) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button(tr("Coach Board", "战术板")) { openWindow(id: CoachBoardWindow.id) }
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Divider()
            ForEach(Array(CalendarScale.allCases.enumerated()), id: \.element) { i, scale in
                Button(scale.title) { calendar?.setScale(scale) }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .option])
                    .disabled(calendar == nil)
            }
            Button(tr("Previous", "上一页")) { calendar?.step(-1) }
                .keyboardShortcut(.leftArrow, modifiers: .command).disabled(calendar == nil)
            Button(tr("Next", "下一页")) { calendar?.step(1) }
                .keyboardShortcut(.rightArrow, modifiers: .command).disabled(calendar == nil)
        }

        // GO
        CommandMenu(tr("Go", "前往")) {
            Button(tr("Today", "今天")) {
                if let calendar { calendar.today() } else { window?.go(.place(.calendar)) }
            }
            .keyboardShortcut("t", modifiers: [.command, .option])
            .disabled(window == nil && calendar == nil)
            Button(tr("Back", "后退")) { window?.goBack() }
                .keyboardShortcut("[")
                .disabled(!(window?.canGoBack ?? false))
            Button(tr("Forward", "前进")) { window?.goForward() }
                .keyboardShortcut("]")
                .disabled(!(window?.canGoForward ?? false))
            Divider()
            ForEach(MacPlace.built) { place in
                if let key = place.shortcut {
                    Button(place.title) { window?.go(.place(place)) }
                        .keyboardShortcut(key)
                        .disabled(window == nil)
                } else {
                    Button(place.title) { window?.go(.place(place)) }
                        .disabled(window == nil)
                }
            }
            if !MacPlace.built.isEmpty { Divider() }
            Button(tr("Next Session", "下一节课")) { openNextSession() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(window == nil || nextSession == nil)
        }

        // HELP
        CommandGroup(replacing: .help) {
            Button(tr("Keyboard Shortcuts", "键盘快捷键")) { openWindow(id: ShortcutsWindow.id) }
                .keyboardShortcut("/")
            Button(tr("Set Up Claude Desktop…", "设置 Claude Desktop…")) {
                MacSettingsTab.requested = .claude
                MacSettingsOpener.open()
            }
        }
    }

    /// The session on now, else the next to start (never one that did not happen).
    private var nextSession: SessionEvent? {
        let now = Date()
        return data.scoped.sessionEvents
            .filter { $0.endTime > now && !SessionLifecycle.didNotHappen($0) }
            .min { $0.startTime < $1.startTime }
    }

    private func openNextSession() {
        guard let next = nextSession else { return }
        window?.go(.route(.session(next.id)))
    }
}

/// File ▸ New Tab: a new main window, put in the key window's tab group.
enum MacTabs {
    @MainActor
    static func newTab(openWindow: OpenWindowAction) {
        let host = NSApp.keyWindow
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        openWindow(id: HoopwiseMacApp.mainWindowId)
        DispatchQueue.main.async {
            guard let host,
                  let added = NSApp.windows.first(where: { !before.contains(ObjectIdentifier($0)) }),
                  added !== host else { return }
            host.addTabbedWindow(added, ordered: .above)
            added.makeKeyAndOrderFront(nil)
        }
    }
}

/// The Claude Desktop connector starts at launch only when the coach turned it
/// on (Settings ▸ Claude), as on Catalyst.
enum ConnectorLauncher {
    @MainActor
    static func startIfWanted(data: DataManager) {
        var wanted = ConnectorSetup.isEnabled
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOOPWISE_CONNECTOR_TOKEN"] != nil { wanted = true }
        #endif
        if wanted { ConnectorServer.shared.start(dataManager: data) }
    }
}
