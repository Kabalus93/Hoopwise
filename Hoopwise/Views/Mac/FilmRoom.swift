import SwiftUI

// THE MAC IS A FILM ROOM (25 Nov 2026, Luther: "HoopWise on the Mac (not
// iPad, not iOS) should feel like a quiet, well-lit film room rather than a
// dashboard. You open it and the court is already there, a deep blue wash
// with faint lines running behind everything, and the controls float over it
// on thin panes of frosted glass … The sidebar sits on the left like a
// clipboard you never put down … Nothing shouts: colour appears only where a
// team, a status or a decision needs it … rows that light up under the
// cursor … a second window when you want the board beside the plan.")
//
// Mac Catalyst only. iPhone and iPad keep the tab bar and their pages exactly
// as they are; `FilmRoom.isOn` is the one switch (DEBUG: HOOPWISE_FILM_ROOM=1
// shows the Mac shell on an iPad simulator, which is how it is looked at —
// the Mac itself cannot be screenshotted from here).

enum FilmRoom {
    static let isOn: Bool = {
        #if targetEnvironment(macCatalyst)
        return true
        #elseif DEBUG
        return ProcessInfo.processInfo.environment["HOOPWISE_FILM_ROOM"] == "1"
        #else
        return false
        #endif
    }()

    #if DEBUG
    static let debugOpen = ProcessInfo.processInfo.environment["HOOPWISE_FILM_OPEN"]
    #endif
    static let sidebarWidth: CGFloat = 236
    /// THE pane: every card on the Mac is this one material — the quiet navy
    /// the system's glass renders as over the window (cards drawn with
    /// `.glassEffect` and cards filled with a colour looked like two apps).
    static let pane = FilmGlass.fill
    static let boardWindowId = "coachBoard"
    /// Settings is a window of its own on the Mac (⌘,), not a page over the app.
    static let settingsWindowId = "settings"
}

extension Notification.Name {
    /// The Mac: open this class (object: its id) in the work area.
    static let hoopwiseFilmRoomOpenSession = Notification.Name("hoopwiseFilmRoomOpenSession")
    /// ⇧⌘B on the Mac: the Coach board in its own window (the shell opens it).
    static let hoopwiseOpenBoardWindow = Notification.Name("hoopwiseOpenBoardWindow")
    static let hoopwiseOpenSettingsWindow = Notification.Name("hoopwiseOpenSettingsWindow")
}

private struct FilmRoomWindowKey: EnvironmentKey { static let defaultValue: CGSize = .zero }
extension EnvironmentValues {
    /// The Mac window's size, so every page draws the court in the same place.
    var filmRoomWindow: CGSize {
        get { self[FilmRoomWindowKey.self] }
        set { self[FilmRoomWindowKey.self] = newValue }
    }
}

// MARK: - The court behind everything

/// What sits between the window's glass and the app. On the Mac: a faint
/// cool tint, nothing else (the court artwork is gone — Luther: "how about
/// nothing? just a frosted glass?"). On the iPad simulator's DEBUG preview
/// there is no window glass, so a plain deep blue stands in.
struct FilmRoomBackdrop: View {
    var body: some View {
        #if targetEnvironment(macCatalyst)
        // Dark and neutral: the desktop behind only whispers through (a red
        // wallpaper turned the whole app red at a lighter tint).
        // In front the room is light (MacFocus): a pale veil over light frost.
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 0.04, green: 0.05, blue: 0.075, alpha: 0.62)
            : UIColor(red: 0.95, green: 0.953, blue: 0.962, alpha: 0.55) })
        #else
        // A stand-in for the frosted window: a blurred desktop, roughly.
        LinearGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.24), Color(red: 0.09, green: 0.10, blue: 0.14)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
        #endif
    }
}

/// A PAGE's background. Off the Mac: the system's grouped background, as
/// before. On the Mac: nothing — the window's glass is the background of
/// every page.
struct FilmRoomPageBackground: View {
    var body: some View {
        if FilmRoom.isOn {
            Color.clear
        } else {
            Color(.systemGroupedBackground)
        }
    }
}

extension Color {
    /// A CARD's fill. Off the Mac: the system's secondary grouped background,
    /// as before. On the Mac: a thin pane of glass over the window's.
    static var filmCard: Color {
        FilmRoom.isOn ? FilmRoom.pane : Color(.secondarySystemGroupedBackground)
    }
}

// MARK: - Rows that answer the pointer

private struct FilmRoomHover: ViewModifier {
    let radius: CGFloat
    @State private var over = false
    func body(content: Content) -> some View {
        if FilmRoom.isOn {
            content
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.filmInk.opacity(over ? 0.075 : 0))
                    .padding(-4))
                .onHover { over = $0 }
                .animation(.easeOut(duration: 0.12), value: over)
        } else {
            content
        }
    }
}

extension View {
    /// A List row: on the Mac a thin pane over the court; elsewhere the
    /// system's own row background (nil leaves it alone).
    func filmRoomListRow() -> some View {
        listRowBackground(FilmRoom.isOn ? Color.filmCard : nil)
    }

    /// A grouped List: on the Mac it has no slab of its own — it sits on the
    /// window's glass.
    func filmRoomList() -> some View {
        scrollContentBackground(FilmRoom.isOn ? .hidden : .automatic)
    }

    /// On the Mac the row lights up under the pointer; nothing elsewhere.
    func filmRoomHover(cornerRadius: CGFloat = 12) -> some View { modifier(FilmRoomHover(radius: cornerRadius)) }
}

// MARK: - The shell: sidebar + the work

/// Where the sidebar takes you. The raw values are the tab numbers the app
/// already uses (⌘1–⌘4), carried on for the pages that were inside the Hub.
enum FilmRoomPlace: Int, CaseIterable, Identifiable {
    case home = 0, sessions, athletes, hub, plays, drills, lexicon, teams, organization, ageCategories
    /// Player Study (9 Dec 2026): on the Mac the Hub page is not shown — its
    /// rows ARE the sidebar — so the Hub's row needs a place of its own here.
    case study
    var id: Int { rawValue }

    func title(chinese: Bool) -> String {
        switch self {
        case .home: chinese ? "首页" : "Home"
        case .sessions: chinese ? "课程" : "Sessions"
        case .athletes: chinese ? "学员" : "Athletes"
        // The Hub's tiles are the sidebar on the Mac; what is left of it is
        // the money: revenue and the private clients.
        case .hub: chinese ? "收入" : "Revenue"
        case .plays: chinese ? "战术" : "Plays"
        case .drills: chinese ? "训练" : "Drills"
        case .lexicon: chinese ? "术语词典" : "Glossary"
        case .teams: chinese ? "球队" : "Teams"
        case .organization: chinese ? "教练与场馆" : "Staff & venues"
        case .ageCategories: chinese ? "训练指南" : "Guide"
        case .study: chinese ? "录像研究" : "Film Study"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .sessions: "calendar"
        case .athletes: "person.2"
        case .hub: "chart.bar"
        case .plays: "sportscourt"
        case .drills: "cone"
        case .lexicon: "book"
        case .teams: "tshirt"
        case .organization: "building.2"
        case .ageCategories: "figure.and.child.holdinghands"
        case .study: "film.stack"
        }
    }

    static let work: [FilmRoomPlace] = [.home, .sessions, .athletes, .hub]
    static let library: [FilmRoomPlace] = [.plays, .drills, .lexicon, .ageCategories, .study]
    static let people: [FilmRoomPlace] = [.teams, .organization]
}

struct FilmRoomShell<Main: View>: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.openWindow) private var openWindow
    @Binding var selection: Int
    /// The four pages the tab bar holds on the iPhone and iPad.
    @ViewBuilder let main: (FilmRoomPlace) -> Main

    /// Pages opened so far stay alive behind the one on screen, so coming
    /// back finds them where they were left.
    @State private var visited: Set<FilmRoomPlace> = []
    /// A class opened from the clipboard (or a link): it takes the work area
    /// — on a Mac a class is a place, not a popup.
    @State private var openSessionId: UUID?

    private var place: FilmRoomPlace { FilmRoomPlace(rawValue: selection) ?? .home }

    var body: some View {
        GeometryReader { window in
            ZStack(alignment: .topLeading) {
                FilmRoomBackdrop().ignoresSafeArea()
                // The work: right of the sidebar, clipped to its own area (a
                // split view inside a page otherwise takes the sidebar's clicks).
                ZStack {
                    ForEach(FilmRoomPlace.allCases) { p in
                        if visited.contains(p) || p == place {
                            page(p)
                                .opacity(p == place ? 1 : 0)
                                // Only the page coming in fades; the one
                                // leaving goes at once (two see-through
                                // pages crossing showed through each other).
                                .animation(p == place ? .easeOut(duration: 0.18) : nil, value: selection)
                                .allowsHitTesting(p == place)
                                .disabled(p != place)
                                .accessibilityHidden(p != place)
                        }
                    }
                }
                .opacity(openSession == nil && !debugCovers ? 1 : 0)
                .allowsHitTesting(openSession == nil)

                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .contentShape(Rectangle())
                .padding(.leading, FilmRoom.sidebarWidth + 22)

                #if DEBUG
                if debugPushes {
                    NavigationStack {
                        Color.clear
                            .navigationDestination(isPresented: .constant(true)) {
                                debugPushedPage.modifier(FilmRoomDestination())
                            }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .padding(.leading, FilmRoom.sidebarWidth + 22)
                }
                #endif

                if let session = openSession {
                    NavigationStack {
                        FlightySessionPageView(session: session, accessMode: .execution, embeddedInSplit: true)
                            .filmRoomPage()
                            .toolbar(.hidden, for: .navigationBar)
                    }
                    .id(session.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .padding(.leading, FilmRoom.sidebarWidth + 22)
                }

                // The clipboard, above everything.
                FilmRoomSidebar(selection: Binding(get: { openSessionId == nil ? selection : -1 },
                                                   set: { openSessionId = nil; selection = $0 }),
                                openSessionId: $openSessionId) { openWindow(id: FilmRoom.boardWindowId) }
                    .frame(width: FilmRoom.sidebarWidth)
                    // The pane starts BELOW the window's close / minimise / zoom
                    // buttons, its left edge under theirs (the red button used
                    // to straddle the pane's rounded corner).
                    .padding(.leading, 10).padding(.top, 34).padding(.bottom, 10)
                    .zIndex(2)
            }
            .environment(\.filmRoomWindow, window.size)
        }
        .ignoresSafeArea()
        .filmWindowExpression()
        .onAppear {
            #if DEBUG
            // HOOPWISE_FILM_PLACE=<0–10> opens on that sidebar place (for looking at pages).
            if let raw = ProcessInfo.processInfo.environment["HOOPWISE_FILM_PLACE"], let n = Int(raw),
               FilmRoomPlace(rawValue: n) != nil { selection = n }
            #endif
            visited.insert(place)
            #if DEBUG
            if Self.debugOpen == "session" {
                openSessionId = dataManager.sessionEvents.filter { $0.endTime > Date() && !SessionLifecycle.didNotHappen($0) }
                    .min { $0.startTime < $1.startTime }?.id ?? dataManager.sessionEvents.first?.id
            }
            if Self.debugOpen == "board" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { openWindow(id: FilmRoom.boardWindowId) } }
            #endif
        }
        .onChange(of: selection) { _, _ in visited.insert(place) }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseFilmRoomOpenSession)) { note in
            openSessionId = note.object as? UUID
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseSelectTab)) { _ in openSessionId = nil }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenSettingsWindow)) { _ in
            // One Settings window: the value makes a second ⌘, bring it forward.
            openWindow(id: FilmRoom.settingsWindowId, value: "settings")
        }
        .onReceive(NotificationCenter.default.publisher(for: .hoopwiseOpenBoardWindow)) { _ in
            openWindow(id: FilmRoom.boardWindowId)
        }
    }

    #if DEBUG
    /// HOOPWISE_FILM_OPEN=drill|play|team|program|coach|lexicon — pushes that
    /// page in the work area at launch, so the deeper pages can be looked at
    /// on the real Mac window without a click (clicks do not land while the
    /// screen is locked). `session` opens the next class as a workspace,
    /// `board` the Coach board window.
    private static var debugOpen: String? { FilmRoom.debugOpen }

    @ViewBuilder
    private var debugPushedPage: some View {
        switch Self.debugOpen {
        case "drill":
            if let d = dataManager.drills.first(where: { $0.isLibraryDrill && !$0.isSeries }) { DrillDetailView(drill: d) }
        case "team":
            if let t = dataManager.teams.first { TeamDetailView(teamId: t.id) }
        case "program":
            if let p = dataManager.programs.first(where: { !SessionPrivacy.isPrivate($0) }) ?? dataManager.programs.first {
                FlightyProgramDetailView(program: p)
            }
        case "coach":
            if let c = dataManager.staffCoaches.first { CoachProfileDetailView(coach: c) }
        case "lexicon":
            LexiconSectionDebug()
        default: EmptyView()
        }
    }

    private var debugPushes: Bool { ["drill", "team", "program", "coach", "lexicon"].contains(Self.debugOpen ?? "") }
    #endif

    private var debugCovers: Bool {
        #if DEBUG
        return debugPushes
        #else
        return false
        #endif
    }

    private var openSession: SessionEvent? {
        openSessionId.flatMap { id in dataManager.sessionEvents.first { $0.id == id } }
    }

    @ViewBuilder
    private func page(_ p: FilmRoomPlace) -> some View {
        switch p {
        case .home, .sessions, .athletes: main(p)
        case .hub: NavigationStack { MonthlyRevenueHistoryView(pushed: true).filmRoomPage() }
        case .plays: NavigationStack { JournalPlaysScreen() }
        case .drills: MacDrillsBrowser()
        case .lexicon: NavigationStack { LexiconScreen() }
        case .teams: NavigationStack { TeamsScreen() }
        case .organization: NavigationStack { OrganizationView() }
        case .ageCategories: NavigationStack { AgeCategoriesScreen() }
        case .study: NavigationStack { FilmStudyScreen() }
        }
    }
}

/// The clipboard: where you are, what is on today, the board.
struct FilmRoomSidebar: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var localization = LocalizationManager.shared
    @Binding var selection: Int
    @Binding var openSessionId: UUID?
    let openBoard: () -> Void

    private var zh: Bool { localization.currentLanguage == .chinese }

    /// The next classes — today's first — that can still be planned.
    private var upcoming: [SessionEvent] {
        let now = Date()
        return dataManager.sessionEvents
            .filter { !SessionLifecycle.didNotHappen($0) && $0.status != .completed && $0.endTime > now }
            .sorted { $0.startTime < $1.startTime }
            .prefix(6).map { $0 }
    }

    /// The class a drop just landed on, and what it did (shown for a moment).
    @State private var dropNote: (session: UUID, outcome: FilmRoomDrag.Outcome)?
    @State private var dropTarget: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text("HOOPWISE").font(.system(size: 10, weight: .heavy)).kerning(2).foregroundStyle(Color.filmInk.opacity(0.45))
                // The organization shown, else home (ORGANIZATIONS.md).
                let shownOrg = SwiftDataManager.shared.organizationSelection.organization
                let academy = ProgramGuideStore.academyName(for: shownOrg)
                if !academy.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(academy).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.filmInk.opacity(0.92))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .withAcademyLogo(26, spacing: 8)
                        .environment(\.academyOrganization, shownOrg)
                }
                OrganizationSwitcher(compact: true).padding(.top, 6)
            }
            .padding(.horizontal, 14).padding(.bottom, 14)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(FilmRoomPlace.work) { row($0) }
                    header(zh ? "资料库" : "LIBRARY")
                    ForEach(FilmRoomPlace.library) { row($0) }
                    header(zh ? "人员" : "PEOPLE")
                    ForEach(FilmRoomPlace.people) { row($0) }
                    header(zh ? "工具" : "TOOLS")
                    SidebarButton(symbol: "rectangle.on.rectangle", title: zh ? "战术板（新窗口）" : "Coach board",
                                  hint: "⇧⌘B", selected: false, action: openBoard)
                        .accessibilityIdentifier("filmRoom.board")

                    if !upcoming.isEmpty {
                        header(zh ? "接下来的课" : "UP NEXT")
                        ForEach(upcoming) { session in todayRow(session) }
                        Text(zh ? "把训练或战术拖到课上" : "Drag a drill or a play onto a session")
                            .font(.system(size: 10.5)).foregroundStyle(Color.filmInk.opacity(0.32))
                            .padding(.horizontal, 10).padding(.top, 4)
                    }
                }
                .padding(.horizontal, 8)
            }
            Spacer(minLength: 0)
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)
                .locale(Locale(identifier: zh ? "zh_CN" : "en_US"))))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.filmInk.opacity(0.42))
                .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .filmGlass(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.28) : UIColor.black.withAlphaComponent(0.08) }), radius: 18, x: 0, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("filmRoom.sidebar")
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .bold)).kerning(1.2).foregroundStyle(Color.filmInk.opacity(0.38))
            .padding(.horizontal, 10).padding(.top, 16).padding(.bottom, 5)
    }

    private func row(_ place: FilmRoomPlace) -> some View {
        SidebarButton(symbol: place.symbol, title: place.title(chinese: zh), hint: place.rawValue < 9 ? "⌘\(place.rawValue + 1)" : (place == .ageCategories ? "⌘0" : ""),
                      selected: selection == place.rawValue) {
            selection = place.rawValue
        }
        .accessibilityIdentifier("filmRoom.place.\(place.rawValue)")
    }

    /// One of the next classes: when, its name, a dot only when it is live.
    /// A drill or a play dropped here joins its plan.
    private func todayRow(_ session: SessionEvent) -> some View {
        let live = session.status == .inProgress
        let isToday = Calendar.current.isDateInToday(session.startTime)
        let time = session.startTime.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute()
            .locale(Locale(identifier: "en_GB")))
        let day = session.startTime.formatted(.dateTime.weekday(.abbreviated)
            .locale(Locale(identifier: zh ? "zh_CN" : "en_US")))
        let note = dropNote?.session == session.id ? dropNote?.outcome : nil
        let targeted = dropTarget == session.id
        let open = openSessionId == session.id
        return Button {
            openSessionId = session.id
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    if !isToday { Text(day).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.filmInk.opacity(0.4)) }
                    Text(time).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Color.filmInk.opacity(0.55))
                }
                .frame(width: 46, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Text(session.title).font(.system(size: 12.5)).foregroundStyle(Color.filmInk.opacity(0.88)).lineLimit(1)
                    if let note {
                        Text(note.text(chinese: zh)).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(note.added ? Color.green : Color.orange)
                            .accessibilityIdentifier("filmRoom.dropNote")
                    }
                }
                Spacer(minLength: 0)
                if live { Circle().fill(Color.green).frame(width: 6, height: 6) }
            }
            .padding(.horizontal, 10).frame(minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.filmInk.opacity(targeted ? 0.18 : (open ? 0.16 : 0)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.filmInk.opacity(targeted ? 0.5 : 0), lineWidth: 1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .filmRoomHover(cornerRadius: 9)
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.compactMap(FilmRoomDrag.parse).first else { return false }
            let outcome = dataManager.drop(item, onSession: session.id)
            withAnimation(.snappy) { dropNote = (session.id, outcome) }
            let id = session.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if dropNote?.session == id { withAnimation(.easeOut) { dropNote = nil } }
            }
            return outcome.added
        } isTargeted: { over in
            dropTarget = over ? session.id : (dropTarget == session.id ? nil : dropTarget)
        }
        .accessibilityIdentifier("filmRoom.today")
    }
}

private struct SidebarButton: View {
    let symbol: String
    let title: String
    let hint: String
    let selected: Bool
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                    .symbolVariant(selected ? .fill : .none)
                    .frame(width: 22)
                Text(title).font(.system(size: 13.5, weight: selected ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                // The key, only while the pointer is here.
                Text(hint).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.filmInk.opacity(0.4))
                    .opacity(over ? 1 : 0)
            }
            .foregroundStyle(Color.filmInk.opacity(selected ? 1 : 0.72))
            .padding(.horizontal, 10).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.filmInk.opacity(selected ? 0.16 : (over ? 0.07 : 0))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.12), value: over)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The Coach board in a window of its own (beside the plan).
struct CoachBoardWindow: View {
    @EnvironmentObject private var dataManager: DataManager
    var body: some View {
        ZStack {
            // The same quiet tint over the window's glass as the main window.
            if FilmRoom.isOn { FilmRoomBackdrop().ignoresSafeArea() }
            CoachBoardScreen()
                .environmentObject(dataManager)
        }
            .filmWindowExpression()
                .onAppear {
                #if targetEnvironment(macCatalyst)
                MacWindow.configure()
                #endif
            }
    }
}

#if DEBUG
/// The lexicon's first section, for the Mac's deep-page check.
private struct LexiconSectionDebug: View {
    var body: some View { LexiconScreen() }
}
#endif


/// SETTINGS AS A MAC WINDOW (25 Nov 2026, Luther, on the first Mac Settings:
/// "why is it just a port of iPad?"). A small fixed window like System
/// Settings — categories on the left, compact rows on the right, closed with
/// the window's own close button (no Done), titled in the title bar.
struct MacSettingsWindow: View {
    @EnvironmentObject private var dataManager: DataManager
    /// In app points; the Mac draws the app at 77 %, so about 740 × 540 on screen.
    static let size = CGSize(width: 960, height: 700)

    var body: some View {
        ZStack {
            if FilmRoom.isOn { FilmRoomBackdrop().ignoresSafeArea() }
            FlightyCoachProfileView(asWindow: true)
                .environmentObject(dataManager)
        }
        .filmWindowExpression()
        .background(SceneReader { scene in
            scene.title = LocalizationManager.shared.currentLanguage == .chinese ? "设置" : "Settings"
            scene.sizeRestrictions?.minimumSize = Self.size
            scene.sizeRestrictions?.maximumSize = Self.size
            #if targetEnvironment(macCatalyst)
            scene.titlebar?.titleVisibility = .visible
            scene.titlebar?.toolbar = nil
            #endif
        })
    }
}

/// Hands the view's own window scene to `configure` once it is in a window.
private struct SceneReader: UIViewRepresentable {
    let configure: (UIWindowScene) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async { [weak view] in
            if let scene = view?.window?.windowScene { configure(scene) }
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if let scene = view.window?.windowScene { configure(scene) }
    }
}
