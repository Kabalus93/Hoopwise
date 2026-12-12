import SwiftUI
import SwiftData
import Combine
import Charts
import Photos

// MARK: - Flighty-Inspired Hub View
/// A command center for managing all coaching resources with Flighty's calm, confident aesthetic
struct FlightyHubView: View {
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var themeManager = ThemeManager.shared
    @State private var currentTime = Date()
    @State private var showingRevenueHistory = false
    /// The Coach board opens straight into the editor, full screen.
    @State private var boardOpen = false
    @State private var presentedClient: Contract?
    @State private var loggingClient: Contract?
    @State private var confirmingNewBoard = false
    /// The board as it was left (nil = blank), and the play the Plays card
    /// draws — read on appear, never through a @Query.
    @State private var boardDrawing: DrillDrawing?
    @State private var previewPlay: JournalPlay?
    @State private var playCount = 0
    /// The drill the Drills card draws: the coach's most recently drawn
    /// drill, else a library drill with a bundled diagram.
    @State private var previewDrill: DrillDrawing?
    // Search (the same search as Home's pull-down) and where it leads.
    @State private var showingSearch = false
    @State private var searchSession: SessionEvent?
    @State private var searchProgram: Program?
    @State private var searchTeamId: UUID?
    @State private var searchPlay: JournalPlay?
    @State private var searchDrillId: UUID?
    @State private var searchLexicon: Lexicon.Located?
    @State private var searchStudent: Student?
    @State private var searchCoach: StaffCoach?
    @Environment(\.modelContext) private var modelContext
    
    let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    
    // MARK: - Computed Properties
    
    /// Currency setting from app settings
    private var currency: CurrencyType {
        dataManager.appSettings.currency
    }
    
    /// This month's coach revenue. Source of truth: `coachRevenue(in:)` —
    /// the same accessor the revenue history view uses.
    private var monthlyEarnings: Double {
        dataManager.currentMonthCoachRevenue
    }

    /// Number of revenue events recorded this month (bundle purchases +
    /// PAYG attendances). Matches the count surfaced in the revenue view.
    private var newContractsThisMonth: Int {
        dataManager.currentMonthRevenueEvents.count
    }
    
    private var activeContracts: Int {
        dataManager.scoped.contracts.filter { $0.status == .active }.count
    }
    
    
    private var upcomingSessions: Int {
        dataManager.scoped.sessionEvents.filter { $0.isUpcoming }.count
    }
    
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // Full page everywhere (15 Nov 2026, Luther: on the iPad "let the hub
        // landing page be the full page rather than a side bar"); its rows
        // push their pages.
        NavigationStack { hubColumn }
            .fullScreenCover(isPresented: $boardOpen) {
                CoachBoardScreen()
                    .environmentObject(dataManager)
            }
    }

    // THE HUB, FROM LUTHER'S MOCKUP (11 Dec 2026; replaces the quiet list of
    // 8 Dec). A plain large title with search, then: the COACH BOARD as the
    // page's one hero (the drawing as it was left, Resume / New board);
    // STUDY — Film Study, Plays and Drills as three cards, each with a
    // picture of what is inside (the newest film with its cuts on a bar, the
    // last play touched, a drill's diagram); CLIENTS — each running bundle
    // as a ring round the photo, two across when wide, Statement and Log
    // session; REFERENCE —
    // Glossary, Guide, Teams, Staff & venues as a quiet grid.
    private var hubColumn: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: wide ? 32 : 26) {
                header
                boardHero
                studySection
                clientsSection
                referenceSection
                Spacer(minLength: 100)
            }
            .padding(.horizontal, wide ? 28 : 16)
            .padding(.top, 12)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .filmRoomPage()
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(timer) { _ in currentTime = Date() }
        .onAppear(perform: reloadPreviews)
        .onReceive(NotificationCenter.default.publisher(for: .hoopwisePlayActivity)) { _ in reloadPreviews() }
        .onChange(of: boardOpen) { _, open in if !open { reloadPreviews() } }
        // Revenue is a full page (15 Nov 2026, Luther: it opened in a popup).
        .navigationDestination(isPresented: $showingRevenueHistory) {
            MonthlyRevenueHistoryView(pushed: true)
                .modifier(FilmRoomDestination())
        }
        // A client opens their private contract card: history, sessions, Schedule.
        .sheet(item: $presentedClient) { contract in
            PrivateClientDetailSheet(contract: contract)
                .environmentObject(dataManager)
        }
        .sheet(item: $loggingClient) { contract in
            if let student = dataManager.students.first(where: { $0.id == contract.studentId }) {
                SchedulePrivateSessionSheet(student: student, contract: contract, logging: true)
                    .environmentObject(dataManager)
            }
        }
        .confirmationDialog(isChinese ? "开始新的战术板？" : "Start a new board?",
                            isPresented: $confirmingNewBoard, titleVisibility: .visible) {
            Button(isChinese ? "清空并开始" : "Clear and start", role: .destructive) {
                CoachBoardStore.clear()
                boardDrawing = nil
                boardOpen = true
            }
        } message: {
            Text(isChinese ? "画板上现有的内容会被清除。" : "The drawing on the board now will be cleared.")
        }
        // Search everything — the same search as Home's pull-down.
        .overlay {
            if showingSearch {
                HomeSearchView(live: true, reveal: 1, onClose: { showingSearch = false }, onOpen: openSearchResult)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.25), value: showingSearch)
        .navigationDestination(item: $searchSession) { session in
            FlightySessionPageView(session: session, accessMode: .architect)
                .modifier(FilmRoomDestination())
        }
        .navigationDestination(item: $searchProgram) { program in
            FlightyProgramDetailView(program: program)
                .modifier(FilmRoomDestination())
        }
        .navigationDestination(item: $searchTeamId) { id in
            TeamDetailView(teamId: id)
                .modifier(FilmRoomDestination())
        }
        .navigationDestination(item: $searchPlay) { play in
            JournalPlayScreen(play: play)
                .modifier(FilmRoomDestination())
        }
        .navigationDestination(item: $searchDrillId) { id in
            if let drill = dataManager.drills.first(where: { $0.id == id }) {
                DrillDetailView(drill: drill)
                    .modifier(FilmRoomDestination())
            }
        }
        .navigationDestination(item: $searchLexicon) { item in
            LexiconEntryView(item: item)
                .modifier(FilmRoomDestination())
        }
        .sheet(item: $searchStudent) { picked in
            NavigationStack {
                StudentDetailView(student: dataManager.students.first { $0.id == picked.id } ?? picked)
            }
            .environmentObject(dataManager)
        }
        .sheet(item: $searchCoach) { coach in
            CoachProfileDetailView(coach: coach)
                .environmentObject(dataManager)
        }
    }

    private func openSearchResult(_ target: HomeSearchTarget) {
        showingSearch = false
        switch target {
        case .athlete(let student): searchStudent = student
        case .privateClient(let contract): presentedClient = contract
        case .session(let session): searchSession = session
        case .program(let program): searchProgram = program
        case .team(let id): searchTeamId = id
        case .coach(let coach): searchCoach = coach
        case .play(let play): searchPlay = play
        case .drill(let drill): searchDrillId = drill.id
        case .lexicon(let item): searchLexicon = item
        }
    }

    /// The board's drawing and the play the Plays card draws, read on demand
    /// (a @Query here would redraw the page on every save — the Home trap).
    private func reloadPreviews() {
        boardDrawing = CoachBoardStore.load().flatMap { CoachBoardStore.isBlank($0) ? nil : $0 }
        let plays = (try? modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        playCount = plays.count
        let keys = [PlayActivity.pinned?.key, PlayActivity.lastEdited?.key, PlayActivity.lastOpened?.key].compactMap { $0 }
        let recent = keys.lazy.compactMap { key in plays.first { $0.planRef.key == key } }.first
        previewPlay = recent ?? plays.first { $0.conceptPart?.sortedSteps.first != nil }
        previewDrill = HubDrillPreview.drawing(drills: dataManager.drills)
    }

    private var wide: Bool { horizontalSizeClass == .regular }
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(isChinese ? "中心" : "Hub")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            OrganizationSwitcher(compact: true)
            themeButton
            Button { showingSearch = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k", modifiers: .command)
            .accessibilityLabel(isChinese ? "搜索" : "Search")
            .accessibilityIdentifier("hub.search")
        }
    }

    private var themeButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.3)) { themeManager.toggle() }
        } label: {
            Image(systemName: themeManager.isDarkMode ? "moon.fill" : "sun.max.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: themeManager.isDarkMode)
        .accessibilityLabel(isChinese ? "切换外观" : "Switch appearance")
        // The Mac's room follows the app's focus: no switch there.
        .opacity(FilmRoom.isOn ? 0 : 1)
        .allowsHitTesting(!FilmRoom.isOn)
        .accessibilityHidden(FilmRoom.isOn)
    }

    // MARK: - Coach board

    private var boardHero: some View {
        let waiting = boardDrawing != nil
        let preview = VStack(spacing: 0) {
            if let drawing = boardDrawing, let step = drawing.steps.last {
                JournalPlayDiagramView(diagram: step.diagram, court: drawing.court, compact: true)
                    .padding(wide ? 10 : 6)
            } else {
                JournalPlayDiagramView(diagram: JournalPlayDiagram(), court: .half, compact: true)
                    .padding(wide ? 10 : 6)
                    .opacity(0.7)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: wide ? 230 : 190)
        .background(JPalette.courtTile, in: .rect(cornerRadius: 14))
        .contentShape(.rect(cornerRadius: 14))
        .onTapGesture { boardOpen = true }

        let words = VStack(alignment: .leading, spacing: 8) {
            Text(waiting ? (isChinese ? "继续 · 战术板" : "CONTINUE · COACH BOARD")
                         : (isChinese ? "战术板" : "COACH BOARD"))
                .font(.footnote.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(Color.accentColor)
            Text(waiting ? (isChinese ? "画板进行中" : "Drawing in progress")
                         : (isChinese ? "空白球场" : "A blank court"))
                .font(wide ? .title.weight(.bold) : .title2.weight(.bold))
                .foregroundStyle(.primary)
            Text(waiting ? (isChinese ? "画板停在你离开的地方。" : "Your board is saved exactly where you stopped.")
                         : (isChinese ? "画下的内容会一直保留，直到你清空。" : "Whatever you draw stays until you clear it."))
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: wide ? 12 : 4)
            HStack(spacing: 12) {
                Button { boardOpen = true } label: {
                    Text(waiting ? (isChinese ? "继续" : "Resume") : (isChinese ? "打开战术板" : "Open board"))
                        .heroButton(primary: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hub.board")
                if waiting {
                    Button { confirmingNewBoard = true } label: {
                        Text(isChinese ? "新画板" : "New board").heroButton(primary: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hub.board.new")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        return Group {
            if wide {
                HStack(alignment: .top, spacing: 26) {
                    preview.frame(maxWidth: .infinity)
                    words.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.vertical, 6)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 16) { preview; words }
            }
        }
        .padding(wide ? 18 : 14)
        .filmGlass(.regular, in: .rect(cornerRadius: 28))
    }

    // MARK: - Study

    private var studySection: some View {
        let films = dataManager.studyFilms
        let clips = films.reduce(0) { $0 + $1.cuts.count }
        let filmLine = isChinese ? "\(films.count) 段录像 · \(clips) 个片段"
            : "\(films.count) \(films.count == 1 ? "film" : "films") · \(clips) \(clips == 1 ? "clip" : "clips")"
        let drills = dataManager.drills.count
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle(isChinese ? "研究" : "Study")
            HStack(spacing: wide ? 18 : 10) {
                NavigationLink(destination: FilmStudyScreen()) {
                    studyCard(title: isChinese ? "录像研究" : "Film Study", detail: filmLine) {
                        FilmPreview(film: films.sorted { $0.createdAt > $1.createdAt }.first)
                    }
                }
                .studyCardStyle()
                .accessibilityIdentifier("hub.study")
                NavigationLink(destination: JournalPlaysScreen()) {
                    studyCard(title: jp("Plays"),
                              detail: isChinese ? "\(playCount) 个战术" : "\(playCount) \(playCount == 1 ? "play" : "plays")") {
                        JournalPlayDiagramView(diagram: previewPlay?.conceptPart?.sortedSteps.first?.diagram ?? JournalPlayDiagram(),
                                               court: previewPlay?.court ?? .half, compact: true)
                            .padding(4)
                            .background(JPalette.courtTile)
                    }
                }
                .studyCardStyle()
                .accessibilityIdentifier("hub.plays")
                NavigationLink(destination: DrillsLibraryView()) {
                    studyCard(title: isChinese ? "训练" : "Drills",
                              detail: isChinese ? "\(drills) 个训练" : "\(drills) drills") {
                        JournalPlayDiagramView(diagram: previewDrill?.steps.first?.diagram ?? JournalPlayDiagram(),
                                               court: previewDrill?.court ?? .half, compact: true)
                            .padding(4)
                            .background(JPalette.courtTile)
                    }
                }
                .studyCardStyle()
                .accessibilityIdentifier("hub.drills")
            }
        }
    }

    private func studyCard<Preview: View>(title: String, detail: String,
                                          @ViewBuilder preview: () -> Preview) -> some View {
        VStack(alignment: .leading, spacing: wide ? 12 : 8) {
            preview()
                .frame(maxWidth: .infinity)
                .frame(height: wide ? 190 : 92)
                .clipShape(.rect(cornerRadius: wide ? 16 : 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(wide ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(wide ? .subheadline : .caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
        }
        .padding(wide ? 12 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect(cornerRadius: 22))
        .filmRoomHover(cornerRadius: 22)
    }

    // MARK: - Clients (private lessons)

    private var privateBundles: [Contract] {
        dataManager.scoped.contracts.filter { $0.kind == .privateBundle && ($0.bundleRedemptionsRemaining ?? 0) > 0 }
    }

    /// Who is listed under Clients: every client with a bundle running,
    /// nearest to renewal first, then bundles used up in the last 30 days
    /// (the Revenue page's "Private clients", same rules).
    private enum ClientLine: Identifiable {
        case running(Contract)
        case usedUp(Contract, last: Date)
        var contract: Contract {
            switch self { case .running(let c), .usedUp(let c, _): c }
        }
        var id: UUID { contract.id }
    }

    private static let shownClients = 5

    private var clientsSection: some View {
        let bundles = privateBundles.sorted { ($0.bundleRedemptionsRemaining ?? 0) < ($1.bundleRedemptionsRemaining ?? 0) }
        let lines = bundles.map(ClientLine.running)
            + dataManager.recentlyUsedUpPrivateBundles().map { ClientLine.usedUp($0.contract, last: $0.last) }
        let shown = Array(lines.prefix(Self.shownClients))
        let summary = isChinese ? "\(bundles.count) 个进行中的课包"
            : "\(bundles.count) active \(bundles.count == 1 ? "bundle" : "bundles")"
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle(isChinese ? "私教客户" : "Clients")
                Spacer()
                // The money behind the bundles: the Revenue page.
                Button { showingRevenueHistory = true } label: {
                    HStack(spacing: 4) {
                        Text(summary)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hub.revenue")
            }
            VStack(spacing: 0) {
                if shown.isEmpty {
                    HStack {
                        Text(isChinese ? "没有进行中的私教课包。" : "No private bundles running.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: 64)
                }
                if wide {
                    // Two across, like the Reference grid (12 Dec 2026, Luther).
                    let pairs = stride(from: 0, to: shown.count, by: 2).map { Array(shown[$0..<min($0 + 2, shown.count)]) }
                    ForEach(Array(pairs.enumerated()), id: \.offset) { index, pair in
                        if index > 0 { Divider() }
                        HStack(spacing: 0) {
                            clientRow(pair[0]).frame(maxWidth: .infinity)
                            Divider()
                            if pair.count > 1 {
                                clientRow(pair[1]).frame(maxWidth: .infinity)
                            } else {
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    ForEach(shown) { line in
                        if line.id != shown.first?.id { Divider().padding(.leading, 76) }
                        clientRow(line)
                    }
                }
                if lines.count > shown.count {
                    Divider().padding(.leading, wide ? 0 : 76)
                    Button { showingRevenueHistory = true } label: {
                        HStack {
                            Text(isChinese ? "查看全部 \(lines.count) 位客户" : "Show all \(lines.count) clients")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                        }
                        .padding(.leading, wide ? 22 : 76)
                        .padding(.trailing, 16)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .filmGlass(.regular, in: .rect(cornerRadius: 24))
        }
    }

    @ViewBuilder
    private func clientRow(_ line: ClientLine) -> some View {
        let contract = line.contract
        let student = dataManager.students.first { $0.id == contract.studentId }
        let left = contract.bundleRedemptionsRemaining ?? 0
        let usedUp: Bool = { if case .usedUp = line { return true } else { return false } }()
        let detail: String = {
            switch line {
            case .running:
                return isChinese ? "剩余 \(left) 节" : "\(left) \(left == 1 ? "session" : "sessions") left"
            case .usedUp(_, let last):
                let day = last.formatted(.dateTime.month(.abbreviated).day())
                return isChinese ? "课包已用完 · 最后一节 \(day)" : "Used up · last \(day)"
            }
        }()
        let low = !usedUp && left <= 2
        // The bundle as a RING round the photo (12 Dec 2026, Luther: it was a
        // strip of dashes beside the name): a segment a session, the ones
        // left in colour, orange at two or fewer.
        let photo: CGFloat = wide ? 58 : 44
        let ringed = ZStack {
            BundleRing(left: usedUp ? 0 : left, total: max(1, contract.bundleSize),
                       tint: low ? .orange : .accentColor,
                       lineWidth: wide ? 4 : 3.5)
            Group {
                if let student {
                    StudentAvatarView(student: student, size: photo)
                } else {
                    Circle().fill(Color.primary.opacity(0.1)).frame(width: photo, height: photo)
                }
            }
            .opacity(usedUp ? 0.55 : 1)
        }
        .frame(width: photo + (wide ? 16 : 14), height: photo + (wide ? 16 : 14))
        let name = Text(student?.primaryDisplayName ?? "—")
            .font(wide ? .title3.weight(.semibold) : .headline)
            .foregroundStyle(usedUp ? .secondary : .primary)
            .lineLimit(1)
        let detailText = Text(detail)
            .font(wide ? .subheadline : .footnote)
            .foregroundStyle(low ? Color.orange : .secondary)
            .lineLimit(1)
        // The row opens the client's PROFILE, as the Athletes list does; the
        // contract is its own button (12 Dec 2026, Luther).
        let identity = Button {
            if let student { searchStudent = student } else { presentedClient = contract }
        } label: {
            HStack(spacing: wide ? 14 : 12) {
                ringed
                // "N sessions left" beside the name, under it when the
                // column is too narrow for both.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { name; detailText }
                    VStack(alignment: .leading, spacing: 3) { name; detailText }
                }
                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hub.client")

        let actions = HStack(spacing: 10) {
            Button { presentedClient = contract } label: {
                Text(isChinese ? "合同" : "Contract").clientButton(primary: false, stretch: wide)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hub.client.contract")
            if !usedUp {
                Button { loggingClient = contract } label: {
                    Text(isChinese ? "记录课时" : "Log session").clientButton(primary: true, stretch: wide)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("hub.client.log")
            } else {
                Text(isChinese ? "续费？" : "Renew?")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: wide ? .infinity : nil)
            }
        }

        // Wide: a cell of the two-column grid — photo and name, the two
        // buttons sharing the cell's width under them. Phone: one column.
        VStack(alignment: .leading, spacing: wide ? 16 : 12) {
            identity
            if wide { actions } else { actions.padding(.leading, 70) }
        }
        .padding(.horizontal, wide ? 22 : 14)
        .padding(.vertical, wide ? 18 : 14)
    }

    // MARK: - Reference

    private var referenceSection: some View {
        let entries = Lexicon.shared.entryCount
        let ages = dataManager.ageCategories.count
        let pathways = Guide.shared.pathways.count
        let teams = dataManager.scoped.teams.count
        let coaches = dataManager.scoped.staffCoaches.count
        let glossary = NavigationLink(destination: LexiconScreen()) {
            referenceRow(isChinese ? "术语词典" : "Glossary", isChinese ? "\(entries) 个术语" : "\(entries) terms")
        }
        .buttonStyle(.plain).accessibilityIdentifier("hub.lexicon")
        let guide = NavigationLink(destination: AgeCategoriesScreen()) {
            referenceRow(isChinese ? "训练指南" : "Guide",
                         isChinese ? "\(ages) 个年龄组 · \(pathways) 条路径" : "\(ages) age groups · \(pathways) pathways")
        }
        .buttonStyle(.plain).accessibilityIdentifier("hub.ages")
        let teamsRow = NavigationLink(destination: TeamsScreen()) {
            referenceRow(isChinese ? "球队" : "Teams", isChinese ? "\(teams) 支球队" : "\(teams) \(teams == 1 ? "team" : "teams")")
        }
        .buttonStyle(.plain).accessibilityIdentifier("hub.teams")
        let staff = NavigationLink(destination: OrganizationView()) {
            referenceRow(isChinese ? "教练与场馆" : "Staff & venues",
                         isChinese ? "\(coaches) 名教练" : "\(coaches) \(coaches == 1 ? "coach" : "coaches")")
        }
        .buttonStyle(.plain).accessibilityIdentifier("hub.organization")

        return VStack(alignment: .leading, spacing: 12) {
            Text(isChinese ? "参考" : "REFERENCE")
                .font(.footnote.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            Group {
                if wide {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) { glossary; Divider(); guide }
                            .fixedSize(horizontal: false, vertical: true)
                        Divider()
                        HStack(spacing: 0) { teamsRow; Divider(); staff }
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    VStack(spacing: 0) {
                        glossary; Divider().padding(.leading, 20)
                        guide; Divider().padding(.leading, 20)
                        teamsRow; Divider().padding(.leading, 20)
                        staff
                    }
                }
            }
            .filmGlass(.regular, in: .rect(cornerRadius: 24))
        }
    }

    private func referenceRow(_ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(wide ? .title3 : .body)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(detail)
                .font(wide ? .body : .subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, wide ? 26 : 20)
        .frame(maxWidth: .infinity, minHeight: wide ? 72 : 56)
        .contentShape(Rectangle())
        .filmRoomHover(cornerRadius: 0)
    }

    // MARK: - Building blocks

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.title2.weight(.bold))
            .foregroundStyle(.primary)
            .padding(.leading, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Hub pieces

/// A private bundle as a ring round the client's photo: one segment a
/// session from the top, clockwise — the sessions left in colour, the ones
/// used faint. A large bundle is one continuous arc (segments would turn
/// to dust).
private struct BundleRing: View {
    let left: Int
    let total: Int
    let tint: Color
    let lineWidth: CGFloat

    var body: some View {
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        let share = CGFloat(min(left, total)) / CGFloat(max(1, total))
        ZStack {
            if total <= 24 {
                // A gap between segments the size of the round caps plus air.
                let gap = min(0.02, 0.3 / CGFloat(total))
                ForEach(0..<total, id: \.self) { i in
                    Circle()
                        .trim(from: CGFloat(i) / CGFloat(total) + gap,
                              to: CGFloat(i + 1) / CGFloat(total) - gap)
                        .stroke(i < left ? tint : Color.primary.opacity(0.12), style: style)
                }
            } else {
                Circle().stroke(Color.primary.opacity(0.12), style: style)
                Circle().trim(from: 0, to: share).stroke(tint, style: style)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// The Film Study card's picture: the newest film's frame, dimmed, a play
/// button, and its cut clips as blue stretches on its timeline.
private struct FilmPreview: View {
    let film: StudyFilm?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            // The frame fills the card's picture without setting its size.
            Color(white: 0.1)
                .overlay {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .overlay(Color.black.opacity(image == nil ? 0 : 0.45))
                .clipped()
            Image(systemName: "play.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Color.white.opacity(0.18), in: Circle())
            VStack {
                Spacer()
                timeline.padding(.horizontal, 14).padding(.bottom, 12)
            }
        }
        .task(id: film?.id) {
            guard let film, let asset = PhotoVault.assets(for: [film.media]).first?.asset else { image = nil; return }
            image = await PhotoVault.image(asset, side: 400)
        }
    }

    private var timeline: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                if let film, film.duration > 0 {
                    ForEach(film.cuts, id: \.id) { cut in
                        let a = max(0, min(1, cut.start / film.duration))
                        let b = max(a, min(1, cut.end / film.duration))
                        Capsule().fill(Color.accentColor)
                            .frame(width: max(4, geo.size.width * (b - a)))
                            .offset(x: geo.size.width * a)
                    }
                }
            }
        }
        .frame(height: 4)
    }
}

/// The Drills card's picture (12 Dec 2026, Luther: the drawn cone drill was
/// "ugly"): a real drill diagram on the framed court, like the Plays card —
/// the drill the coach drew most recently, else a library drill whose
/// source shows its set-up. Read on appear, never through a @Query.
enum HubDrillPreview {
    @MainActor
    static func drawing(drills: [DrillItem]) -> DrillDrawing? {
        var newest: (date: Date, drawing: DrillDrawing)?
        for drill in drills {
            for media in drill.media where media.kind == .courtDiagram {
                guard newest == nil || media.updatedAt > newest!.date,
                      let drawing = DrillDrawingMedia.drawing(for: media),
                      drawing.steps.first.map({ !$0.diagram.offense.isEmpty }) == true else { continue }
                newest = (media.updatedAt, drawing)
            }
        }
        return newest?.drawing ?? library
    }

    /// The first library drill on a half court that reads at card size:
    /// four to six players and three to six lines in its first step.
    static let library: DrillDrawing? = {
        let diagrams = ActivityLibrary.shared.plannable.compactMap(\.diagram)
        let readable = diagrams.first { drawing in
            guard drawing.court == .half, let step = drawing.steps.first?.diagram else { return false }
            return (4...6).contains(step.offense.count) && (3...6).contains(step.actions.count)
        }
        return readable ?? diagrams.first
    }()
}

private extension View {
    /// The glass goes on the LINK, never inside its label: a glassEffect in a
    /// NavigationLink's label swallowed every tap on iOS 26.
    func studyCardStyle() -> some View {
        buttonStyle(.plain)
            .filmGlass(.regular.interactive(), in: .rect(cornerRadius: 22))
    }
}

private extension Text {
    func heroButton(primary: Bool) -> some View {
        font(.headline)
            .foregroundStyle(primary ? Color.white : Color.accentColor)
            .padding(.horizontal, 26)
            .frame(minHeight: 50)
            .background(primary ? Color.accentColor : Color.accentColor.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
    }

    func clientButton(primary: Bool, stretch: Bool = false) -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(primary ? Color.white : Color.accentColor)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 18)
            .frame(maxWidth: stretch ? .infinity : nil, minHeight: 40)
            .background(primary ? Color.accentColor : Color.accentColor.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
    }
}

extension DataManager {
    /// Private bundles used up whose last session was within `days` days,
    /// most recent first — the Hub's client list and the Revenue page agree.
    func recentlyUsedUpPrivateBundles(days: Int = 30) -> [(contract: Contract, last: Date)] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        return scoped.contracts  // the organization shown (ORGANIZATIONS.md)
            .filter { $0.kind == .privateBundle && $0.bundleSize > 0 && ($0.bundleRedemptionsRemaining ?? 0) == 0 }
            .compactMap { contract -> (contract: Contract, last: Date)? in
                let ids = Set(contract.bundleSessionIds)
                guard let last = cachedSessionEvents.filter({ ids.contains($0.id) }).map(\.startTime).max(),
                      last >= cutoff else { return nil }
                return (contract, last)
            }
            .sorted { $0.last > $1.last }
    }
}

// MARK: - Monthly Revenue History View
/// Coach-pocket revenue. Pinpoints a single month at a time with prev/next
/// navigation so the coach can scrub back through history. Each row is a
/// discrete event (bundle purchase or PAYG attendance); group contracts are
/// excluded by design.
struct MonthlyRevenueHistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedStudentId: UUID?
    @State private var presentedContract: Contract?
    @State private var showingReclassify = false
    @State private var focusedMonth: Date = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())
    ) ?? Date()

    private var currency: CurrencyType { dataManager.appSettings.currency }
    private var currencyCode: String { currency.currencyCode }

    private var thisMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    }

    private var isFocusedOnCurrentMonth: Bool {
        Calendar.current.isDate(focusedMonth, equalTo: thisMonth, toGranularity: .month)
    }

    private var focusedEvents: [SwiftDataManager.RevenueEvent] {
        dataManager.revenueEvents(in: focusedMonth, organization: shownOrganization)
    }

    /// The organization shown (nil = all) — Revenue is each organization's
    /// own, and the total of both in Both (ORGANIZATIONS.md).
    private var shownOrganization: UUID? { dataManager.organizationSelection.organization }

    private var focusedTotal: Double {
        dataManager.coachRevenue(in: focusedMonth, organization: shownOrganization)
    }

    // MARK: - Financial breakdown / forecast

    private struct MonthBreakdown {
        let bundleTotal: Double
        let bundleCount: Int
        let paygTotal: Double
        let paygCount: Int
        var total: Double { bundleTotal + paygTotal }
    }

    private var breakdown: MonthBreakdown {
        let events = focusedEvents
        let bundles = events.filter { $0.kind == .bundlePurchase }
        let paygs = events.filter { $0.kind == .paygAttendance }
        return MonthBreakdown(
            bundleTotal: bundles.reduce(0) { $0 + $1.amount },
            bundleCount: bundles.count,
            paygTotal: paygs.reduce(0) { $0 + $1.amount },
            paygCount: paygs.count
        )
    }

    private var previousMonthDate: Date { previousMonth(focusedMonth) }
    private var previousMonthTotal: Double { dataManager.coachRevenue(in: previousMonthDate, organization: shownOrganization) }
    private var monthOverMonthDelta: Double { focusedTotal - previousMonthTotal }
    /// Returns nil when prior month is zero (percent change is undefined).
    private var monthOverMonthPercent: Double? {
        previousMonthTotal > 0
            ? (focusedTotal - previousMonthTotal) / previousMonthTotal * 100
            : nil
    }

    /// Linear month-end projection from MTD pace. Only meaningful while the
    /// month is in progress, so we return nil for past months.
    private var projectedMonthTotal: Double? {
        guard isFocusedOnCurrentMonth else { return nil }
        let cal = Calendar.current
        let now = Date()
        let dayOfMonth = cal.component(.day, from: now)
        guard dayOfMonth > 0,
              let range = cal.range(of: .day, in: .month, for: now) else { return nil }
        let projection = focusedTotal * Double(range.count) / Double(dayOfMonth)
        // Don't project below what's already booked.
        return max(projection, focusedTotal)
    }

    /// 6 months oldest-first for left-to-right charting.
    private var trendHistory: [(month: Date, amount: Double)] {
        Array(dataManager.coachRevenueHistory(months: 6, organization: shownOrganization).reversed())
    }

    private var trendAverage: Double {
        let totals = trendHistory.map(\.amount)
        guard !totals.isEmpty else { return 0 }
        return totals.reduce(0, +) / Double(totals.count)
    }

    private struct StudentRevenueSlice: Identifiable {
        let id: UUID
        let student: Student?
        let amount: Double
        let bundleCount: Int
        let paygCount: Int
    }

    /// Bundles with sessions still on the clock, surfaced regardless of which
    /// month is in focus — coaches need to see redemption progress at a glance.
    /// Sorted by remaining sessions ascending so near-empty bundles bubble up.
    private var activeBundles: [Contract] {
        dataManager.scoped.contracts
            .filter { $0.kind == .privateBundle }
            .filter { ($0.bundleRedemptionsRemaining ?? 0) > 0 }
            .sorted { ($0.bundleRedemptionsRemaining ?? 0) < ($1.bundleRedemptionsRemaining ?? 0) }
    }

    private var studentSlices: [StudentRevenueSlice] {
        let grouped = Dictionary(grouping: focusedEvents, by: { $0.studentId })
        return grouped.map { (sid, events) -> StudentRevenueSlice in
            StudentRevenueSlice(
                id: sid,
                student: dataManager.students.first(where: { $0.id == sid }),
                amount: events.reduce(0) { $0 + $1.amount },
                bundleCount: events.filter { $0.kind == .bundlePurchase }.count,
                paygCount: events.filter { $0.kind == .paygAttendance }.count
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    /// Pushed from the Hub as a full page (15 Nov 2026): no stack of its own
    /// and no Done — the page's Back returns.
    var pushed = false
    @State private var revenueWidth: CGFloat = 0

    var body: some View {
        if pushed {
            content
        } else {
            NavigationStack { content }
        }
    }

    private var content: some View {
        Group {
            if FilmRoom.isOn && revenueWidth >= 1100 {
                // THE MAC (2 Dec 2026, audit round two): the month's money on
                // the left (total, breakdown, trend, top athletes), the
                // people and the classes behind it on the right.
                HStack(alignment: .top, spacing: 0) {
                    List {
                        summarySection
                        if breakdown.total > 0 { breakdownSection }
                        trendSection
                        if !studentSlices.isEmpty { topStudentsSection }
                    }
                    .listStyle(.insetGrouped)
                    .filmRoomList()
                    List {
                        if !activeBundles.isEmpty || !payPerSessionClients.isEmpty || !recentlyUsedUp.isEmpty {
                            privateClientsSection
                        }
                        if focusedEvents.isEmpty { emptyMonthSection } else { eventsSection }
                    }
                    .listStyle(.insetGrouped)
                    .filmRoomList()
                }
                .frame(maxWidth: 1500, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                List {
                    summarySection
                    if breakdown.total > 0 {
                        breakdownSection
                    }
                    if !activeBundles.isEmpty || !payPerSessionClients.isEmpty || !recentlyUsedUp.isEmpty {
                        privateClientsSection
                    }
                    trendSection
                    if !studentSlices.isEmpty {
                        topStudentsSection
                    }
                    if focusedEvents.isEmpty {
                        emptyMonthSection
                    } else {
                        eventsSection
                    }
                }
                .listStyle(.insetGrouped)
                .filmRoomList()
            }
        }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { revenueWidth = $0 }
            .navigationTitle("Revenue")
            // A large title on the Mac, like Plays and Drills beside it in the sidebar.
            .navigationBarTitleDisplayModeCompat(FilmRoom.isOn ? .large : .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    monthMenu
                }
                if !pushed {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }.fontWeight(.semibold)
                    }
                }
            }
            .sheet(item: studentSheetBinding) { box in
                NavigationStack {
                    if let s = dataManager.students.first(where: { $0.id == box.id }) {
                        StudentDetailView(student: s)
                    }
                }
            }
            .sheet(item: $presentedContract) { contract in
                PrivateClientDetailSheet(contract: contract)
            }
            .sheet(isPresented: $showingReclassify) {
                ReclassifyContractsSheet()
            }
    }

    // MARK: - Header summary with prev/next month nav

    private var summarySection: some View {
        Section {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.regular)

                    VStack(spacing: 2) {
                        Text(monthLabel(focusedMonth))
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .contentTransition(.opacity)
                        Text(isFocusedOnCurrentMonth ? "This month"
                             : Calendar.current.isDate(focusedMonth,
                                                       equalTo: previousMonth(thisMonth),
                                                       toGranularity: .month)
                                ? "Last month"
                                : focusedMonth.formatted(.dateTime.year()))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.regular)
                    .disabled(isFocusedOnCurrentMonth)
                }

                VStack(spacing: 6) {
                    Text(focusedTotal, format: .currency(code: currencyCode))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    let count = focusedEvents.count
                    Text(count == 0
                         ? "No revenue this month"
                         : "^[\(count) revenue event](inflect: true)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                comparisonChip

                if let projected = projectedMonthTotal, projected > focusedTotal {
                    projectionLine(projected: projected)
                }
            }
            .padding(.vertical, 4)
        }
    }

    /// Δ vs the previous calendar month. Color-coded; gracefully degrades when
    /// the prior month was zero (no percent, just absolute) or both were zero.
    @ViewBuilder
    private var comparisonChip: some View {
        let delta = monthOverMonthDelta
        let prevLabel = monthShort(previousMonthDate)

        if focusedTotal == 0 && previousMonthTotal == 0 {
            HStack(spacing: 6) {
                Image(systemName: "minus")
                    .font(.caption2.weight(.bold))
                Text("No activity vs \(prevLabel)")
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.15), in: Capsule())
            .foregroundStyle(.secondary)
        } else {
            let positive = delta >= 0
            let tint: Color = positive ? .green : .red
            HStack(spacing: 6) {
                Image(systemName: positive ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption2.weight(.bold))
                if let pct = monthOverMonthPercent {
                    Text("\(positive ? "+" : "")\(Int(pct.rounded()))%")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                Text(abs(delta), format: .currency(code: currencyCode))
                    .font(.caption.monospacedDigit())
                Text("vs \(prevLabel)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.15), in: Capsule())
            .foregroundStyle(tint)
        }
    }

    private func projectionLine(projected: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tint)
            Text("Projected")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(projected, format: .currency(code: currencyCode))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
            Text("by month-end")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Bundle vs PAYG breakdown

    private var breakdownSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                // Stacked share bar
                GeometryReader { geo in
                    let total = max(breakdown.total, 1)
                    let bundleW = geo.size.width * (breakdown.bundleTotal / total)
                    let paygW = geo.size.width * (breakdown.paygTotal / total)
                    HStack(spacing: 2) {
                        if breakdown.bundleTotal > 0 {
                            Capsule().fill(Color.accentColor).frame(width: max(bundleW, 4))
                        }
                        if breakdown.paygTotal > 0 {
                            Capsule().fill(Color.green).frame(width: max(paygW, 4))
                        }
                    }
                }
                .frame(height: 10)

                breakdownRow(
                    color: .accentColor,
                    icon: "shippingbox.fill",
                    title: "Bundles",
                    count: breakdown.bundleCount,
                    amount: breakdown.bundleTotal
                )
                breakdownRow(
                    color: .green,
                    icon: "person.fill.checkmark",
                    title: "Pay per session",
                    count: breakdown.paygCount,
                    amount: breakdown.paygTotal
                )
            }
            .padding(.vertical, 4)
        } header: {
            Text("Breakdown")
        } footer: {
            Text("Bundles are recognized in full when purchased; pay-per-session revenue lands each time a student attends a private session.")
                .font(.caption2)
        }
    }

    private func breakdownRow(color: Color, icon: String, title: String, count: Int, amount: Double) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(count == 0
                     ? "No events"
                     : "^[\(count) event](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(amount, format: .currency(code: currencyCode))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                if breakdown.total > 0 {
                    Text("\(Int((amount / breakdown.total * 100).rounded()))% of total")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    // MARK: - Private clients (15 Nov 2026)
    //
    // ONE section (Luther: "Active bundles" and "Active private contracts"
    // repeated the same clients — the second was an empty-month stand-in
    // listing every private contract, used-up ones included, despite its
    // title). Bundles with sessions left (nearest to running out first),
    // pay-per-session clients with their rate and this month's sessions, and
    // bundles used up in the last 30 days, dimmed, so a renewal does not slip.
    // Every row opens the contract card.

    private var payPerSessionClients: [Contract] {
        dataManager.scoped.contracts.filter { $0.kind == .privatePayPerSession && $0.status == .active }
    }

    /// Bundles with nothing left whose last session was within 30 days.
    private var recentlyUsedUp: [(contract: Contract, last: Date)] {
        dataManager.recentlyUsedUpPrivateBundles()
    }

    private var privateClientsSection: some View {
        let count = activeBundles.count + payPerSessionClients.count + recentlyUsedUp.count
        return Section {
            ForEach(activeBundles) { contract in
                activeBundleRow(contract)
            }
            ForEach(payPerSessionClients) { contract in
                payPerSessionRow(contract)
            }
            ForEach(recentlyUsedUp, id: \.contract.id) { item in
                usedUpRow(item.contract, last: item.last)
            }
        } header: {
            HStack {
                Text("Private clients")
                Spacer()
                Text("^[\(count) client](inflect: true)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            }
        } footer: {
            Text("A bundle is paid up front and counts in the month it is bought; its sessions tick down as the student attends. Pay-per-session adds the price each time the student attends.")
                .font(.caption2)
        }
    }

    private func payPerSessionRow(_ contract: Contract) -> some View {
        let student = dataManager.students.first { $0.id == contract.studentId }
        let thisMonth = dataManager.revenueEvents(in: Date())
            .filter { $0.contractId == contract.id && $0.kind == .paygAttendance }.count
        return Button {
            presentedContract = contract
        } label: {
            HStack(spacing: 12) {
                if let s = student { StudentAvatarView(student: s, size: 36) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(student?.primaryDisplayName ?? "—")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("Pay per session · \(contract.pricePerSession.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) each")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(thisMonth)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text("this month")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    private func usedUpRow(_ contract: Contract, last: Date) -> some View {
        let student = dataManager.students.first { $0.id == contract.studentId }
        return Button {
            presentedContract = contract
        } label: {
            HStack(spacing: 12) {
                if let s = student { StudentAvatarView(student: s, size: 36).opacity(0.6) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(student?.primaryDisplayName ?? "—")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("\(contract.bundleSize)-pack used up · last session \(last.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Text("Renew?")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    private func activeBundleRow(_ contract: Contract) -> some View {
        let student = dataManager.students.first { $0.id == contract.studentId }
        let used = contract.bundleSessionIds.count
        let total = max(contract.bundleSize, 1)
        let remaining = max(0, contract.bundleSize - used)
        let progress = Double(used) / Double(total)
        let lowStock = remaining <= 2
        let barColor: Color = lowStock ? .orange : .accentColor

        return Button {
            presentedContract = contract
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    if let s = student {
                        StudentAvatarView(student: s, size: 36)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(student?.primaryDisplayName ?? "—")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("\(contract.bundleSize)-pack · purchased \(contract.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(used) / \(contract.bundleSize)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                        Text("\(remaining) left")
                            .font(.caption2)
                            .foregroundStyle(lowStock ? AnyShapeStyle(Color.orange) : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
                            .fontWeight(lowStock ? .semibold : .regular)
                    }
                }

                ProgressView(value: progress)
                    .tint(barColor)
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 6-month trend

    private var trendSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    Text("6-month trend")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("Avg")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(trendAverage, format: .currency(code: currencyCode))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }

                Chart {
                    ForEach(trendHistory, id: \.month) { item in
                        BarMark(
                            x: .value("Month", item.month, unit: .month),
                            y: .value("Revenue", item.amount)
                        )
                        .foregroundStyle(
                            Calendar.current.isDate(item.month, equalTo: focusedMonth, toGranularity: .month)
                                ? Color.accentColor
                                : Color.accentColor.opacity(0.3)
                        )
                        .cornerRadius(4)
                    }
                    if trendAverage > 0 {
                        RuleMark(y: .value("Avg", trendAverage))
                            .foregroundStyle(Color.secondary.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.narrow))
                    }
                }
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .frame(height: 140)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Top students this month

    private var topStudentsSection: some View {
        Section {
            ForEach(studentSlices.prefix(5)) { slice in
                topStudentRow(slice)
            }
        } header: {
            Text("Top students this month")
        }
    }

    private func topStudentRow(_ slice: StudentRevenueSlice) -> some View {
        Button {
            selectedStudentId = slice.id
        } label: {
            HStack(spacing: 12) {
                if let s = slice.student {
                    StudentAvatarView(student: s, size: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(slice.student?.name ?? "—")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(studentBreakdownLine(slice))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(slice.amount, format: .currency(code: currencyCode))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
            }
        }
        .buttonStyle(.plain)
    }

    private func studentBreakdownLine(_ slice: StudentRevenueSlice) -> String {
        // Note: Foundation's inflect macro only resolves inside a
        // LocalizedStringKey context. Building the string by interpolation
        // and joining loses it, so we hand-pluralize here.
        var parts: [String] = []
        if slice.bundleCount > 0 {
            parts.append("\(slice.bundleCount) bundle\(slice.bundleCount == 1 ? "" : "s")")
        }
        if slice.paygCount > 0 {
            parts.append("\(slice.paygCount) attendance\(slice.paygCount == 1 ? "" : "s")")
        }
        return parts.joined(separator: " · ")
    }

    private func monthShort(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated))
    }

    /// Quick-jump menu in the top-leading slot. Lists the last 12 months with
    /// each month's total inline so the coach can scan and pick.
    private var monthMenu: some View {
        Menu {
            Section("Jump to month") {
                ForEach(dataManager.recentMonths(12), id: \.self) { month in
                    Button {
                        withAnimation { focusedMonth = month }
                    } label: {
                        HStack {
                            Text(monthLabel(month))
                            Spacer()
                            Text(dataManager.coachRevenue(in: month),
                                 format: .currency(code: currencyCode))
                                .monospacedDigit()
                        }
                    }
                }
            }
            Divider()
            Button {
                showingReclassify = true
            } label: {
                Label("Reclassify contracts…", systemImage: "arrow.triangle.2.circlepath")
            }
        } label: {
            Label("Pick month", systemImage: "calendar")
                .labelStyle(.iconOnly)
        }
    }

    // MARK: - Body sections

    /// A past month with nothing billed says so; the current month's summary
    /// already reads "No revenue this month" and the clients are listed
    /// above, so it adds nothing.
    @ViewBuilder
    private var emptyMonthSection: some View {
        if !isFocusedOnCurrentMonth {
            Section {
                ContentUnavailableView(
                    "No revenue",
                    systemImage: "yensign.circle",
                    description: Text("Nothing was billed in \(monthLabel(focusedMonth)).")
                )
                .listRowBackground(Color.clear)
            }
        }
    }

    private var eventsSection: some View {
        Section {
            ForEach(focusedEvents) { event in
                revenueRow(event)
            }
        } header: {
            HStack {
                Text(monthLabel(focusedMonth))
                Spacer()
                Text(focusedTotal, format: .currency(code: currencyCode))
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
            }
        }
    }

    private func revenueRow(_ event: SwiftDataManager.RevenueEvent) -> some View {
        let student = dataManager.students.first { $0.id == event.studentId }
        let contract = dataManager.contracts.first { $0.id == event.contractId }
        return Button {
            // For bundle/PAYG events, prefer the focused per-contract sheet so
            // the coach can review past sessions and schedule new ones.
            if let c = contract,
               c.kind == .privateBundle || c.kind == .privatePayPerSession {
                presentedContract = c
            } else {
                selectedStudentId = event.studentId
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: event.kind == .bundlePurchase ? "shippingbox.fill" : "person.fill.checkmark")
                    .font(.title3)
                    .foregroundStyle(event.kind == .bundlePurchase ? Color.accentColor : Color.green)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(student?.primaryDisplayName ?? "—")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(secondaryLine(for: event, contract: contract))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(event.amount, format: .currency(code: currencyCode))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                    Text(event.date, format: .dateTime.month(.abbreviated).day())
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func secondaryLine(for event: SwiftDataManager.RevenueEvent, contract: Contract?) -> String {
        switch event.kind {
        case .bundlePurchase:
            let size = contract?.bundleSize ?? 0
            let used = contract?.bundleSessionIds.count ?? 0
            let remaining = max(0, size - used)
            return "Bundle · \(used)/\(size) used · \(remaining) left"
        case .paygAttendance:
            return "Pay per session · attended"
        }
    }

    // MARK: - Helpers

    private func monthLabel(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }

    private func previousMonth(_ date: Date) -> Date {
        Calendar.current.date(byAdding: .month, value: -1, to: date) ?? date
    }

    /// Don't allow scrubbing into the future.
    private func shiftMonth(by delta: Int) {
        guard let candidate = Calendar.current.date(byAdding: .month, value: delta, to: focusedMonth) else { return }
        if candidate > thisMonth { return }
        withAnimation { focusedMonth = candidate }
    }

    // MARK: - Sheet plumbing

    private struct StudentBox: Identifiable { let id: UUID }
    private var studentSheetBinding: Binding<StudentBox?> {
        Binding(
            get: { selectedStudentId.map(StudentBox.init) },
            set: { selectedStudentId = $0?.id }
        )
    }
}

// MARK: - Private Client Detail Sheet
/// Focused view for a single private contract — bundle progress (or PAYG
/// status), the list of sessions this student has attended on the contract,
/// and an inline scheduler that creates a real SessionEvent on save.
struct PrivateClientDetailSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    // A PRIVATE CONTRACT, SIMPLE AND CLEAR (12 Dec 2026, Luther: "too busy
    // with unnecessary stuff"). A bundle: its balance, sessions whose
    // attendance is not marked, the attendance history, Schedule, Share
    // statement. Pay as you go: the same without a balance. No price,
    // purchase date or kind label here — those are on the profile's
    // contract editor.
    let contract: Contract
    @State private var showingScheduler = false
    @State private var statementURL: URL?
    @State private var openedSession: SessionEvent?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// The stored contract, so a mark made here shows in the balance at once.
    private var live: Contract {
        dataManager.contracts.first { $0.id == contract.id } ?? contract
    }

    private var isBundle: Bool { live.kind == .privateBundle }

    private var student: Student? {
        dataManager.students.first { $0.id == live.studentId }
    }

    /// The attendance history. A bundle: the sessions it was charged for (the
    /// rows the statement prints). Pay as you go: the private sessions they
    /// came to. Newest first.
    private var history: [SessionEvent] {
        let paid = isBundle
            ? live.bundleSessionIds.compactMap { id in dataManager.sessionEvents.first { $0.id == id } }
            : AttendanceStatementDocument.paygSessions(studentId: live.studentId, dataManager: dataManager)
        // Bonus shooting sessions they came to, tagged — never charged.
        let bonus = dataManager.sessionEvents.filter { event in
            event.curriculum.bonus
                && event.actualAttendeeIds.contains(live.studentId)
                && !SessionLifecycle.didNotHappen(event)
                && dataManager.eventIsPrivate(event)
        }
        let paidIds = Set(paid.map(\.id))
        return (paid + bonus.filter { !paidIds.contains($0.id) }).sorted { $0.startTime > $1.startTime }
    }

    /// Private sessions that have ended, that the client was expected at, and
    /// where they have no mark at all — nothing charged, nothing recorded yet.
    private var unmarked: [SessionEvent] {
        let now = Date()
        let charged = Set(history.map(\.id))
        let id = live.studentId
        return dataManager.sessionEvents
            .filter { event in
                event.endTime < now
                    && !charged.contains(event.id)
                    && !SessionLifecycle.didNotHappen(event)
                    && !event.actualAttendeeIds.contains(id)
                    && !event.excusedAbsences.contains(id)
                    && !event.unexcusedAbsences.contains(id)
                    && dataManager.eventIsPrivate(event)
                    && AttendanceMath.expectedIds(of: event, programs: dataManager.programs).contains(id)
            }
            .sorted { $0.startTime > $1.startTime }
    }

    /// The next private session on the calendar, shown under Schedule.
    private var nextSession: SessionEvent? {
        let now = Date()
        let id = live.studentId
        return dataManager.sessionEvents
            .filter { event in
                event.startTime > now
                    && !SessionLifecycle.didNotHappen(event)
                    && dataManager.eventIsPrivate(event)
                    && AttendanceMath.expectedIds(of: event, programs: dataManager.programs).contains(id)
            }
            .min { $0.startTime < $1.startTime }
    }

    var body: some View {
        NavigationStack {
            List {
                if isBundle { balanceSection }
                actionsSection
                if !unmarked.isEmpty { unmarkedSection }
                historySection
            }
            .listStyle(.insetGrouped)
            .filmRoomList()
            .navigationTitle(student?.primaryDisplayName ?? (isChinese ? "客户" : "Client"))
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .navigationDestination(item: $openedSession) { event in
                FlightySessionPageView(session: event, accessMode: .architect)
            }
            .sheet(isPresented: $showingScheduler) {
                if let s = student {
                    SchedulePrivateSessionSheet(student: s, contract: live)
                        .environmentObject(dataManager)
                }
            }
            .sheet(item: $statementURL) { url in
                DocumentShareSheet(url: url)
            }
        }
    }

    // MARK: - Balance (bundle)

    private var balanceSection: some View {
        let total = max(1, live.bundleSize)
        let left = live.bundleRedemptionsRemaining ?? 0
        let used = min(total, live.bundleSessionIds.count)
        let low = left <= 2
        return Section {
            HStack(spacing: 18) {
                ZStack {
                    BundleRing(left: left, total: total,
                               tint: low ? .orange : .accentColor, lineWidth: 6)
                    Text("\(left)")
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(low ? Color.orange : .primary)
                }
                .frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isChinese ? "剩余 \(left) 节" : "\(left) \(left == 1 ? "session" : "sessions") left")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(low ? Color.orange : .primary)
                    Text(isChinese ? "共 \(live.bundleSize) 节 · 已用 \(used) 节"
                                   : "\(used) of \(live.bundleSize) used")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("contract.balance")
        }
    }

    // MARK: - Schedule · Share statement

    private var actionsSection: some View {
        Section {
            Button { showingScheduler = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isChinese ? "安排课程" : "Schedule a session")
                            .foregroundStyle(Color.accentColor)
                        if let next = nextSession {
                            Text((isChinese ? "下一节 " : "Next: ") + Self.dayTime(next.startTime))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .accessibilityIdentifier("contract.schedule")
            Button(action: shareStatement) {
                HStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .frame(width: 28)
                    Text(isChinese ? "分享对账单" : "Share statement")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .accessibilityIdentifier("contract.statement")
        }
    }

    private func shareStatement() {
        guard let input = AttendanceStatementDocument.makeInput(
            studentId: live.studentId, contract: live, dataManager: dataManager) else { return }
        do { statementURL = try AttendanceStatementDocument.render(input) }
        catch { debugLog("❌ statement export failed: \(error)") }
    }

    // MARK: - Attendance not marked

    private var unmarkedSection: some View {
        Section {
            ForEach(unmarked) { event in
                HStack(spacing: 12) {
                    Button { openedSession = event } label: {
                        sessionRow(event)
                    }
                    .buttonStyle(.plain)
                    Menu {
                        Button {
                            mark(event, .present)
                        } label: {
                            Label(isChinese ? "到场" : "Present", systemImage: "checkmark.circle")
                        }
                        Button {
                            mark(event, .excused)
                        } label: {
                            Label(isChinese ? "请假" : "Excused", systemImage: "clock")
                        }
                        Divider()
                        Button { openedSession = event } label: {
                            Label(isChinese ? "打开课程" : "Open session", systemImage: "arrow.up.right")
                        }
                    } label: {
                        Text(isChinese ? "标记" : "Mark")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .accessibilityIdentifier("contract.mark")
                }
                .accessibilityIdentifier("contract.unmarked")
            }
        } header: {
            Text(isChinese ? "未记考勤" : "Attendance not marked")
        } footer: {
            Text(isBundle
                 ? (isChinese ? "到场会扣除课包中的一节课（赠送课除外）；请假不扣。" : "Present uses a session from the bundle (not a bonus one). Excused does not.")
                 : (isChinese ? "到场计为一节付费课；请假不计。" : "Present counts as a paid session. Excused does not."))
        }
    }

    private func mark(_ event: SessionEvent, _ state: AttendanceTriState) {
        dataManager.setStudentAttendanceState(sessionId: event.id, studentId: live.studentId, state: state)
        HapticFeedback.notification(.success)
    }

    // MARK: - Attendance history

    private var historySection: some View {
        Section {
            if history.isEmpty {
                Text(isChinese ? "还没有上过课。" : "No sessions yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(history) { event in
                    Button { openedSession = event } label: {
                        HStack(spacing: 12) {
                            sessionRow(event)
                            if event.unexcusedAbsences.contains(live.studentId) {
                                Text(isChinese ? "缺席" : "Absent")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("contract.history")
                }
            }
        } header: {
            Text(isChinese ? "上课记录 · \(history.count)" : "Attendance history · \(history.count)")
        } footer: {
            if history.contains(where: { $0.curriculum.bonus }) {
                Text(isChinese ? "赠送课不扣课包。" : "Bonus sessions are not deducted.")
            }
        }
    }

    private func sessionRow(_ event: SessionEvent) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(event.startTime.formatted(.dateTime.month(.abbreviated)))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("\(Calendar.current.component(.day, from: event.startTime))")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(event.startTime.formatted(.dateTime.weekday(.wide)))
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    if event.curriculum.bonus { BonusBadge() }
                }
                HStack(spacing: 6) {
                    Text(event.startTime.formatted(date: .omitted, time: .shortened))
                    if let location = event.location, !location.isEmpty {
                        Text("·").foregroundStyle(.tertiary)
                        Text(location).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .contentShape(Rectangle())
    }

    private static func dayTime(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}

// MARK: - Schedule / Log Private Session Sheet
/// Books a private session, or logs one that just happened (the Hub's "Log
/// session"). LESS TEDIOUS (12 Dec 2026, Luther): no title to type (the name
/// is derived), one date-and-time row, the length as a segmented choice, the
/// venue as a menu — each starting from this client's LAST private session —
/// and one line saying what it does to the bundle. Logging marks the client
/// present; its start follows the length so the session ends about now.
struct SchedulePrivateSessionSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    let student: Student
    let contract: Contract
    /// Opened from the Hub's "Log session": a session that just happened.
    let logging: Bool

    @State private var start: Date
    @State private var duration: Int
    @State private var venue = ""
    @State private var customVenue = ""
    @State private var notes = ""
    @State private var markAttended: Bool
    @State private var startEdited = false
    @State private var prepared = false
    /// A BONUS SHOOTING SESSION (12 Dec 2026, Luther): an hour or an hour and
    /// a half, never deducted, planned with Threes, Twos and Free Throws.
    @State private var bonus = false

    private static let otherVenue = "\u{1}other"
    private static let lengths = [30, 45, 60, 75, 90, 120]
    private static let bonusLengths = [60, 90]

    init(student: Student, contract: Contract, logging: Bool = false) {
        self.student = student
        self.contract = contract
        self.logging = logging
        let cal = Calendar.current
        if logging {
            _start = State(initialValue: Self.endingNow(minutes: 60))
        } else {
            let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
            _start = State(initialValue: cal.date(bySettingHour: 18, minute: 30, second: 0, of: tomorrow) ?? tomorrow)
        }
        _duration = State(initialValue: 60)
        _markAttended = State(initialValue: logging)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// A start that puts the session's end at about now, on the quarter hour.
    private static func endingNow(minutes: Int) -> Date {
        let cal = Calendar.current
        let begin = cal.date(byAdding: .minute, value: -minutes, to: Date()) ?? Date()
        let minute = cal.component(.minute, from: begin)
        let rounded = cal.date(byAdding: .minute, value: -(minute % 15), to: begin) ?? begin
        // Whole minutes (date(bySetting: .second) jumps to the NEXT minute).
        return cal.date(from: cal.dateComponents([.year, .month, .day, .hour, .minute], from: rounded)) ?? rounded
    }

    /// This client's most recent private session — where the defaults come from.
    private var lastSession: SessionEvent? {
        dataManager.sessionEvents
            .filter { event in
                event.startTime < Date()
                    && !SessionLifecycle.didNotHappen(event)
                    && dataManager.eventIsPrivate(event)
                    && (event.actualAttendeeIds.contains(student.id)
                        || AttendanceMath.expectedIds(of: event, programs: dataManager.programs).contains(student.id))
            }
            .max { $0.startTime < $1.startTime }
    }

    private var lengthChoices: [Int] {
        if bonus { return Self.bonusLengths }
        return Self.lengths.contains(duration) ? Self.lengths : (Self.lengths + [duration]).sorted()
    }

    private var venueNames: [String] {
        var names = dataManager.locations.map(\.name)
        if !venue.isEmpty, venue != Self.otherVenue, !names.contains(venue) { names.insert(venue, at: 0) }
        return names
    }

    private var resolvedLocation: String? {
        let name = venue == Self.otherVenue ? customVenue.trimmingCharacters(in: .whitespaces) : venue
        return name.isEmpty ? nil : name
    }

    private var end: Date { Calendar.current.date(byAdding: .minute, value: duration, to: start) ?? start }
    private var isPast: Bool { start < Date() }
    private var charges: Bool { !bonus && (logging || (isPast && markAttended)) }

    var body: some View {
        NavigationStack {
            Form {
                clientSection
                kindSection
                whenSection
                whereSection
                if !logging && isPast {
                    Section {
                        Toggle(isChinese ? "已到场" : "Attended", isOn: $markAttended)
                    } footer: {
                        Text(isChinese ? "已过去的课程：到场会马上记入。" : "A past session: marking it attended records it now.")
                    }
                }
                Section {
                    TextField(isChinese ? "备注（可选）" : "Note (optional)", text: $notes, axis: .vertical)
                        .lineLimit(1...4)
                }
            }
            .navigationTitle(logging ? (isChinese ? "记录课时" : "Log Session")
                                     : (isChinese ? "安排课程" : "Schedule Session"))
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(logging ? (isChinese ? "记录" : "Log") : (isChinese ? "安排" : "Schedule")) {
                        createSession()
                    }
                    .fontWeight(.semibold)
                    .disabled(venue == Self.otherVenue && resolvedLocation == nil)
                    .accessibilityIdentifier("logSession.save")
                }
            }
            .onAppear(perform: prepare)
            .onChange(of: duration) { _, minutes in
                // Logging: the session still ends about now unless the coach
                // moved the start themself.
                if logging && !startEdited { start = Self.endingNow(minutes: minutes) }
            }
            .onChange(of: isPast) { _, past in if past { markAttended = true } }
        }
    }

    /// Defaults from the client's last private session: its length, venue
    /// and (when booking) its time of day.
    private func prepare() {
        guard !prepared else { return }
        prepared = true
        guard let last = lastSession else {
            venue = dataManager.locations.first?.name ?? ""
            return
        }
        let minutes = Int(last.endTime.timeIntervalSince(last.startTime) / 60)
        if (15...240).contains(minutes) { duration = minutes }
        venue = last.location ?? (dataManager.locations.first?.name ?? "")
        let cal = Calendar.current
        if logging {
            start = Self.endingNow(minutes: duration)
        } else {
            let hm = cal.dateComponents([.hour, .minute], from: last.startTime)
            start = cal.date(bySettingHour: hm.hour ?? 18, minute: hm.minute ?? 30, second: 0, of: start) ?? start
        }
    }

    // MARK: Sections

    private var clientSection: some View {
        Section {
            HStack(spacing: 14) {
                StudentAvatarView(student: student, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(student.primaryDisplayName)
                        .font(.headline)
                    Text(effectLine)
                        .font(.subheadline)
                        .foregroundStyle(lowAfter ? Color.orange : .secondary)
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("logSession.client")
        }
    }

    private var kindSection: some View {
        Section {
            Picker(isChinese ? "类型" : "Kind", selection: Binding(get: { bonus }, set: { setBonus($0) })) {
                Text(isChinese ? "常规课" : "Regular session").tag(false)
                Text(isChinese ? "赠送投篮课" : "Bonus shooting").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("logSession.kind")
        } footer: {
            if bonus {
                Text(isChinese ? "不扣课包。计划里已放好三分、两分和罚球的记录练习。"
                               : "Not deducted from the bundle. The plan comes with 3PT, 2PT and free throw tracked drills.")
            }
        }
    }

    /// A bonus session is an hour or an hour and a half.
    private func setBonus(_ on: Bool) {
        bonus = on
        if on, !Self.bonusLengths.contains(duration) { duration = duration > 75 ? 90 : 60 }
    }

    private var lowAfter: Bool {
        guard charges, let left = contract.bundleRedemptionsRemaining else { return false }
        return left - 1 <= 2
    }

    /// What creating this does, in one line.
    private var effectLine: String {
        let left = contract.bundleRedemptionsRemaining
        if bonus {
            if let left, contract.kind == .privateBundle {
                return isChinese ? "赠送 · 不扣课 · 剩余 \(left) 节" : "Bonus · not deducted · \(left) left"
            }
            return isChinese ? "赠送 · 不计费" : "Bonus · not charged"
        }
        if contract.kind == .privatePayPerSession {
            return charges ? (isChinese ? "记为一节付费课" : "Counts as a paid session")
                           : (isChinese ? "上课后再记考勤" : "Mark attendance after the session")
        }
        guard let left else { return "" }
        if charges {
            if left == 0 { return isChinese ? "课包已用完" : "The bundle is used up" }
            return isChinese ? "扣 1 节 · 剩余 \(left) → \(left - 1)" : "Uses 1 session · \(left) left → \(left - 1)"
        }
        return isChinese ? "剩余 \(left) 节 · 上课后才扣" : "\(left) left · charged once attended"
    }

    private var whenSection: some View {
        Section {
            DatePicker(logging ? (isChinese ? "开始" : "Started") : (isChinese ? "开始" : "Starts"),
                       selection: Binding(get: { start }, set: { start = $0; startEdited = true }))
                .accessibilityIdentifier("logSession.start")
            Picker(isChinese ? "时长" : "Length", selection: $duration) {
                ForEach(lengthChoices, id: \.self) { minutes in
                    Text("\(minutes)").tag(minutes)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("logSession.length")
        } header: {
            Text(isChinese ? "时间" : "When")
        } footer: {
            Text(start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                 + " · " + start.formatted(date: .omitted, time: .shortened)
                 + " – " + end.formatted(date: .omitted, time: .shortened)
                 + (isChinese ? " · \(duration) 分钟" : " · \(duration) min"))
        }
    }

    private var whereSection: some View {
        Section {
            Picker(isChinese ? "场地" : "Venue", selection: $venue) {
                Text(isChinese ? "无" : "None").tag("")
                ForEach(venueNames, id: \.self) { Text($0).tag($0) }
                Text(isChinese ? "其他地点…" : "Other place…").tag(Self.otherVenue)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("logSession.venue")
            if venue == Self.otherVenue {
                TextField(isChinese ? "地点名称" : "Place name", text: $customVenue)
            }
        } header: {
            Text(isChinese ? "地点" : "Where")
        }
    }

    private func createSession() {
        // A 1:1 belongs to the client's private micro-group (SessionCreation).
        let attended = logging || (isPast && markAttended)
        let result = dataManager.createSession(SessionCreation.Intent(
            group: .privateClient(student.id),
            start: start,
            durationMinutes: duration,
            location: resolvedLocation,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes,
            curriculum: bonus ? .bonusShooting(minutes: duration) : SessionCurriculum(),
            actualAttendeeIds: attended ? [student.id] : [],
            createdByCoachId: dataManager.loggedInCoachId))
        // Marked attended: the one redemption authority charges it now (a
        // bonus session it never charges — sessionIsBilled).
        if attended {
            dataManager.redeemPrivateAttendance(sessionId: result.session.id, studentId: student.id)
        }
        HapticFeedback.notification(.success)
        dismiss()
    }
}

// MARK: - Private Clients List
/// Drilldown from the Programs view's "Private clients" tile. Lists every
/// active private contract (bundle or PAYG); rows present the same per-client
/// detail sheet used elsewhere so history and scheduling stay in one place.
struct PrivateClientsListView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var presentedContract: Contract?

    private var currency: CurrencyType { dataManager.appSettings.currency }
    private var currencyCode: String { currency.currencyCode }

    private var activeContracts: [Contract] {
        dataManager.scoped.contracts
            .filter { ($0.kind == .privateBundle || $0.kind == .privatePayPerSession)
                       && $0.status == .active }
            .sorted { lhs, rhs in
                let lname = dataManager.students.first(where: { $0.id == lhs.studentId })?.name ?? ""
                let rname = dataManager.students.first(where: { $0.id == rhs.studentId })?.name ?? ""
                if lname != rname { return lname < rname }
                // Bundles before PAYG for the same student
                return lhs.kind == .privateBundle && rhs.kind != .privateBundle
            }
    }

    var body: some View {
        List {
            if activeContracts.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No private clients",
                        systemImage: "person.crop.circle.badge.questionmark",
                        description: Text("Create a private bundle or pay-per-session contract on a student to see them here.")
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(activeContracts) { contract in
                        Button {
                            presentedContract = contract
                        } label: {
                            row(for: contract)
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("Sessions scheduled from a client's detail page belong to no class. They count toward bundle redemption and pay-per-session revenue automatically.")
                        .font(.caption2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .filmRoomList()
        .navigationTitle("Private clients")
        .navigationBarTitleDisplayModeCompat(.inline)
        .sheet(item: $presentedContract) { contract in
            PrivateClientDetailSheet(contract: contract)
        }
    }

    @ViewBuilder
    private func row(for contract: Contract) -> some View {
        let student = dataManager.students.first { $0.id == contract.studentId }
        HStack(spacing: 12) {
            if let s = student {
                StudentAvatarView(student: s, size: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(student?.primaryDisplayName ?? "—")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(secondaryLine(for: contract))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing(for: contract)
        }
        .padding(.vertical, 2)
    }

    private func secondaryLine(for contract: Contract) -> String {
        switch contract.kind {
        case .privateBundle:
            let used = contract.bundleSessionIds.count
            let total = contract.bundleSize
            let remaining = max(0, total - used)
            return "Bundle · \(used)/\(total) used · \(remaining) left"
        case .privatePayPerSession:
            let attended = contract.bundleSessionIds.count  // legacy field also tracks PAYG attendances elsewhere; safe fallback
            _ = attended
            return "Pay per session"
        case .group:
            return ""
        }
    }

    @ViewBuilder
    private func trailing(for contract: Contract) -> some View {
        switch contract.kind {
        case .privateBundle:
            let remaining = contract.bundleRedemptionsRemaining ?? 0
            let lowStock = remaining <= 2
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(contract.bundleSessionIds.count)/\(contract.bundleSize)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                Text("\(remaining) left")
                    .font(.caption2)
                    .foregroundStyle(lowStock ? AnyShapeStyle(Color.orange) : AnyShapeStyle(HierarchicalShapeStyle.tertiary))
                    .fontWeight(lowStock ? .semibold : .regular)
            }
        case .privatePayPerSession:
            VStack(alignment: .trailing, spacing: 1) {
                Text(contract.pricePerSession, format: .currency(code: currencyCode))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                Text("/session")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        case .group:
            EmptyView()
        }
    }
}

// MARK: - Reclassify Contracts Sheet
/// One-shot maintenance tool for fixing students who were mistakenly given a
/// private bundle / pay-per-session contract. The coach picks the actual
/// private clients to keep; everyone else's private contract is flipped to
/// `.group` (and bundle fields wiped, since group contracts don't use them).
struct ReclassifyContractsSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    @State private var keeperIds: Set<UUID> = []
    @State private var showingPicker = false
    @State private var showingConfirmation = false

    /// Students who currently have at least one private-kind contract.
    /// They're the only candidates that could be mis-classified.
    private var privateClientCandidates: [Student] {
        let ids = Set(dataManager.contracts
            .filter { $0.kind == .privateBundle || $0.kind == .privatePayPerSession }
            .map(\.studentId))
        return dataManager.students
            .filter { ids.contains($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Contracts that will be flipped to `.group` once Apply is tapped.
    private var contractsToFlip: [Contract] {
        dataManager.contracts.filter { contract in
            (contract.kind == .privateBundle || contract.kind == .privatePayPerSession)
                && !keeperIds.contains(contract.studentId)
        }
        .sorted { lhs, rhs in
            let lname = dataManager.students.first(where: { $0.id == lhs.studentId })?.name ?? ""
            let rname = dataManager.students.first(where: { $0.id == rhs.studentId })?.name ?? ""
            return lname.localizedStandardCompare(rname) == .orderedAscending
        }
    }

    private var affectedStudentCount: Int {
        Set(contractsToFlip.map(\.studentId)).count
    }

    private var keeperStudents: [Student] {
        privateClientCandidates.filter { keeperIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                summarySection
                keepersSection
                if !contractsToFlip.isEmpty {
                    flipSection
                }
            }
            .listStyle(.insetGrouped)
        .filmRoomList()
            .navigationTitle("Reclassify Contracts")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { showingConfirmation = true }
                        .fontWeight(.semibold)
                        .disabled(contractsToFlip.isEmpty)
                }
            }
            .sheet(isPresented: $showingPicker) {
                ReclassifyKeeperPicker(
                    candidates: privateClientCandidates,
                    selectedIds: $keeperIds
                )
            }
            .alert("Reclassify \(contractsToFlip.count) contracts?",
                   isPresented: $showingConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Apply", role: .destructive) { applyChanges() }
            } message: {
                Text("\(affectedStudentCount) students will be moved to group billing. Bundle counts and per-session prices on those contracts will be cleared. This isn't reversible from inside the app.")
            }
        }
    }

    // MARK: - Sections

    private var summarySection: some View {
        Section {
            HStack(spacing: 16) {
                summaryStat(value: "\(privateClientCandidates.count)",
                            label: "Currently private")
                Divider().frame(height: 32)
                summaryStat(value: "\(keeperIds.count)",
                            label: "Keeping",
                            color: .green)
                Divider().frame(height: 32)
                summaryStat(value: "\(contractsToFlip.count)",
                            label: "Will flip",
                            color: contractsToFlip.isEmpty ? .secondary : .orange)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        } footer: {
            Text("Pick the students who actually are private clients. Every other private/bundle contract becomes a group contract when you tap Apply.")
                .font(.caption2)
        }
    }

    private func summaryStat(value: String, label: String, color: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var keepersSection: some View {
        Section {
            if keeperStudents.isEmpty {
                Button {
                    showingPicker = true
                } label: {
                    Label("Pick private clients to keep", systemImage: "person.crop.circle.badge.plus")
                }
            } else {
                ForEach(keeperStudents) { student in
                    HStack(spacing: 12) {
                        StudentAvatarView(student: student, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(student.primaryDisplayName)
                                .foregroundStyle(.primary)
                            if let cn = student.secondaryNameLine {
                                Text(cn)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            keeperIds.remove(student.id)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button {
                    showingPicker = true
                } label: {
                    Label("Edit selection", systemImage: "pencil")
                }
            }
        } header: {
            Text("Keep as private")
        }
    }

    private var flipSection: some View {
        Section {
            ForEach(contractsToFlip) { contract in
                contractFlipRow(contract)
            }
        } header: {
            HStack {
                Text("Will become group")
                Spacer()
                Text("\(contractsToFlip.count) contract\(contractsToFlip.count == 1 ? "" : "s") · \(affectedStudentCount) student\(affectedStudentCount == 1 ? "" : "s")")
                    .textCase(nil)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("`bundleSize`, `bundleSessionIds`, and `pricePerSession` on these contracts will be cleared.")
                .font(.caption2)
        }
    }

    private func contractFlipRow(_ contract: Contract) -> some View {
        let student = dataManager.students.first { $0.id == contract.studentId }
        return HStack(spacing: 12) {
            if let s = student {
                StudentAvatarView(student: s, size: 30)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(student?.primaryDisplayName ?? "—")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(currentKindLabel(contract))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Text("Group")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func currentKindLabel(_ contract: Contract) -> String {
        switch contract.kind {
        case .privateBundle:
            return "Bundle · \(contract.bundleSessionIds.count)/\(contract.bundleSize)"
        case .privatePayPerSession:
            return "Pay per session"
        case .group:
            return "Group"
        }
    }

    // MARK: - Apply

    private func applyChanges() {
        for contract in contractsToFlip {
            var updated = contract
            updated.kind = .group
            updated.bundleSize = 0
            updated.bundleSessionIds = []
            updated.pricePerSession = 0
            updated.bundlePurchaseDate = nil
            updated.updatedAt = Date()
            dataManager.updateContract(updated)
        }
        HapticFeedback.notification(.success)
        dismiss()
    }
}

// MARK: - Reclassify Keeper Picker
/// Multi-select searchable list — used by ReclassifyContractsSheet to choose
/// the students who should remain private. Searches both English and Chinese
/// names so romanization variations don't trip the coach up.
struct ReclassifyKeeperPicker: View {
    let candidates: [Student]
    @Binding var selectedIds: Set<UUID>
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var filtered: [Student] {
        guard !search.isEmpty else { return candidates }
        return candidates.filter { $0.matchesSearch(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { student in
                    Button {
                        if selectedIds.contains(student.id) {
                            selectedIds.remove(student.id)
                        } else {
                            selectedIds.insert(student.id)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            StudentAvatarView(student: student, size: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(student.primaryDisplayName)
                                    .foregroundStyle(.primary)
                                if let cn = student.secondaryNameLine {
                                    Text(cn)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if selectedIds.contains(student.id) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                                    .fontWeight(.semibold)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.insetGrouped)
        .filmRoomList()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search clients")
            .navigationTitle(selectedIds.isEmpty
                             ? "Select clients"
                             : "\(selectedIds.count) selected")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Contract Detail Sheet
struct ContractDetailSheet: View {
    let contract: Contract
    let currency: CurrencyType
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    
    private var student: Student? {
        dataManager.students.first { $0.id == contract.studentId }
    }
    
    private var enrollingCoach: Coach? {
        if contract.createdByCoachId == dataManager.coach.id {
            return dataManager.coach
        }
        return nil
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Student Info
                    studentInfoCard
                    
                    // Contract Details
                    contractDetailsCard
                    
                    // Enrolling Coach Info
                    enrollingCoachCard
                }
                .padding(16)
            }
            .background(AppTheme.background)
        .modifier(FilmRoomDestination())
            .navigationTitle("Contract Details")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundColor(AppTheme.accentColor)
                }
            }
        }
    }
    
    // MARK: - Student Info Card
    private var studentInfoCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                Circle()
                    .fill(Color(student?.avatarColor.color ?? .blue).opacity(0.2))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Text(student?.initials ?? "?")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Color(student?.avatarColor.color ?? .blue))
                    )
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(student?.primaryDisplayName ?? "Unknown Student")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.primary)
                    
                    if let chineseName = student?.secondaryNameLine {
                        Text(chineseName)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
            }
        }
        .padding(16)
        .background(.filmMaterial)
        .cornerRadius(16)
    }
    
    // MARK: - Contract Details Card
    private var contractDetailsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Contract Information")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 12) {
                detailRow(label: "Contract #", value: contract.contractLabel)
                detailRow(label: "Signed Date", value: contract.createdAt.formatted(.dateTime.month(.abbreviated).day().year()))
                detailRow(label: "Total Sessions", value: "\(contract.totalSessions)")
                detailRow(label: "Price per Session", value: contract.pricePerSession.formatted(.currency(code: currency.currencyCode)))
                
                Divider()
                
                HStack {
                    Text("Amount Paid")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(contract.amountPaid, format: .currency(code: currency.currencyCode))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(AppTheme.successColor)
                }
            }
        }
        .padding(16)
        .background(.filmMaterial)
        .cornerRadius(16)
    }
    
    // MARK: - Enrolling Coach Card
    private var enrollingCoachCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enrolled By")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            
            HStack(spacing: 12) {
                Circle()
                    .fill(AppTheme.accentColor.opacity(0.2))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Text(enrollingCoach?.initials ?? "?")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AppTheme.accentColor)
                    )
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(enrollingCoach?.name ?? "Unknown Coach")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("Coach")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                
                Spacer()
            }
        }
        .padding(16)
        .background(.filmMaterial)
        .cornerRadius(16)
    }
    
    private func detailRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
        }
    }
}

// MARK: - Preview
#Preview {
    FlightyHubView()
        .environmentObject(DataManager.shared)
}
