import SwiftData
import SwiftUI

/// The plays library, arranged by WHAT A PLAY DOES (29 Nov 2026, Luther:
/// "make play in the hub easier to navigate. arrange plays by what they do.
/// Transitions, defense, dead ball (inbounds), set series, triggers,
/// actions.. etc"). Two halves, OFFENSE and DEFENSE (30 Nov 2026, Luther),
/// each made of groups. ONE button at the top ("All plays 25 ⌄") opens a
/// dropdown: All plays · Offense: All offense, then its groups · Defense:
/// All defense, then its groups — each with how many plays it holds. All
/// lists both halves under their names, every group under its header (a tap
/// on a header shows that group alone). A group with several kinds
/// (Transition, Dead ball) is split by kind.
/// Search covers the whole library. From 680 pt the plays lay out in two
/// columns, three from 1080 pt. Hold a play (right-click on the Mac) → Move
/// to files it somewhere else.
///
/// HoopWise Journal's Plays tab, taken as is (Luther, November 2026); it
/// replaced League in the Hub. In the Journal it was a tab root with its own
/// NavigationStack; here it is pushed onto the Hub's stack, so it declares
/// destinations instead of owning a path, and a new play opens through
/// `created` (the play, then its first step to draw).
/// What the library shows: everything, one half, or one group.
enum PlaysFilter: Hashable {
    case all
    case side(JournalPlaySide)
    case group(JournalPlayGroup)

    var key: String {
        switch self {
        case .all: "all"
        case .side(let side): side.rawValue
        case .group(let group): group.rawValue
        }
    }

    /// The kind a new play starts as.
    var suggestedKind: JournalPlayCategory? {
        switch self {
        case .all, .side(.offense): nil
        case .side(.defense): .manDefense
        case .group(let group): group.kinds.first
        }
    }
}

struct JournalPlaysScreen: View {
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var plays: [JournalPlay]
    @Environment(\.modelContext) private var context
    @State private var created: Opened?

    /// A play pushed from here, and the part it opens on (a new play: its
    /// first step, to draw).
    private struct Opened: Hashable {
        let play: JournalPlay
        let route: JournalPlayStudyRoute?
    }
    @State private var search = ""
    @State private var creating = false
    @State private var deleting: JournalPlay?
    @State private var restored: Int?
    /// What is on screen.
    @State private var filter: PlaysFilter = .all
    @State private var width: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)
    private var undoCenter: JUndoCenter { .shared }

    private typealias Shelf = JournalPlayShelf<JournalPlay>

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var searching: Bool { !query.isEmpty }
    /// One column on a phone, two from 680 pt, three from 1080 pt.
    private var columns: Int { (FilmRoom.isOn && width >= 1500) ? 4 : width >= 1080 ? 3 : width >= 680 ? 2 : 1 }
    /// The Mac's window is glass with no scroll-edge blur, so a button held
    /// over the list would have the plays running through it: there it leads
    /// the page and scrolls with it.
    private var pinsBar: Bool { !FilmRoom.isOn }
    private var showsBar: Bool { !plays.isEmpty && !searching }

    private var found: [JournalPlay] {
        plays.filter { play in
            [play.name, play.situation, play.concept].contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        let shelves = Shelf.shelves(plays) { $0.category }
        return Group {
            ScrollView {
                VStack(alignment: .leading, spacing: JSpacing.l) {
                    if plays.isEmpty {
                        emptyLibrary
                    } else if searching {
                        results
                    } else {
                        if !pinsBar { filterButton(shelves) }
                        switch filter {
                        case .all:
                            ForEach(JournalPlaySide.allCases) { sideSection($0, shelves: shelves) }
                            ForEach(shelves.filter { $0.group.side == nil }) { shelfSection($0) }
                            placedByNameNote
                        case .side(let side):
                            sidePage(side, shelves: shelves)
                        case .group(let group):
                            groupPage(group, shelf: shelves.first { $0.group == group })
                        }
                    }
                }
                .padding(.horizontal, JSpacing.screen)
                .padding(.top, JSpacing.xs)
                .padding(.bottom, JSpacing.xxl)
            }
            .scrollPosition($position)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .safeAreaBar(edge: .top, spacing: 0) {
                if pinsBar && showsBar {
                    filterButton(shelves)
                        .padding(.horizontal, JSpacing.screen)
                        .padding(.vertical, JSpacing.xs)
                }
            }
            .background(JPalette.background)
            .navigationTitle(JText("Plays"))
            .navigationSubtitle(JText("\(plays.count) plays"))
            .toolbarTitleDisplayMode(.inlineLarge)
            .searchable(text: $search, prompt: JText("Search plays"))
            .navigationDestination(item: $created) { opened in
                JournalPlayScreen(play: opened.play, opening: opened.route)
                    .modifier(FilmRoomDestination())
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        PlayThemeMenu()
                        Divider()
                        Button(action: restoreStarters) {
                            Label { JText("Add the starter plays again") } icon: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                        }
                    } label: {
                        Label { JText("More") } icon: { Image(systemName: "ellipsis") }
                    }
                    Button { creating = true } label: {
                        Label { JText("New play") } icon: { Image(systemName: "plus") }
                    }
                    .accessibilityIdentifier("plays.new")
                }
            }
            .onMacMenu(.newPlay) { creating = true }
            .sheet(isPresented: $creating) {
                // A new play starts in the group on screen.
                JournalNewPlaySheet(suggested: filter.suggestedKind) { play in
                    created = Opened(play: play, route: play.conceptPart.map {
                        JournalPlayStudyRoute(part: $0, editing: true)
                    })
                }
            }
            .confirmationDialog(JText("Delete this play?"),
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { play in
                Button(role: .destructive) { delete(play) } label: { JText("Delete play") }
            } message: { _ in
                JText("Its parts and steps go with it. You can undo for a few seconds.")
            }
            .alert(restoredTitle, isPresented: Binding(get: { restored != nil }, set: { if !$0 { restored = nil } })) {
                Button { restored = nil } label: { JText("OK") }
            }
        }
        .journalUndoToast()
        .task {
            JournalPlayLibrary.seedIfNeeded(context)
            JournalPlayLibrary.removeDuplicateStarters(context)
            JournalPlayLibrary.repairHandoffs(context)
            #if DEBUG
            debugOpen()
            #endif
        }
    }

    // MARK: - The dropdown

    /// One button saying what is on screen; a tap opens every choice.
    private func filterButton(_ shelves: [Shelf]) -> some View {
        let counts = Dictionary(uniqueKeysWithValues: shelves.map { ($0.group, $0.count) })
        func count(_ side: JournalPlaySide) -> Int { side.groups.reduce(0) { $0 + (counts[$1] ?? 0) } }
        let current: (title: String, symbol: String, count: Int) = switch filter {
        case .all: (jp("All plays"), "square.stack", plays.count)
        case .side(let side): (jp(side.title), side.symbol, count(side))
        case .group(let group): (jp(group.title), group.symbol, counts[group] ?? 0)
        }
        return Menu {
            choice(.all, title: jp("All plays"), symbol: "square.stack", count: plays.count)
            ForEach(JournalPlaySide.allCases) { side in
                Section {
                    choice(.side(side), title: jp(side == .offense ? "All offense" : "All defense"),
                           symbol: side.symbol, count: count(side))
                    ForEach(side.groups) { group in
                        choice(.group(group), title: jp(group.title), symbol: group.symbol, count: counts[group] ?? 0)
                    }
                } header: {
                    JText(side.title)
                }
            }
            if let other = counts[.other] {
                Section {
                    choice(.group(.other), title: jp("Other"), symbol: JournalPlayGroup.other.symbol, count: other)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: current.symbol)
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: current.title)
                    .font(.headline)
                Text(verbatim: "\(current.count)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .contentShape(.capsule)
        }
        .menuOrder(.fixed)
        .tint(.primary)
        .filmGlass(.regular.interactive(), in: .capsule)
        .accessibilityLabel(Text(verbatim: jp("Show") + ": " + current.title + ", " + jp("\(current.count) plays")))
        .accessibilityIdentifier("plays.filter")
        .sensoryFeedback(.selection, trigger: filter)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choice(_ value: PlaysFilter, title: String, symbol: String, count: Int) -> some View {
        Button { show(value) } label: {
            Label {
                Text(verbatim: title)
                Text(verbatim: jp("\(count) plays"))
            } icon: {
                Image(systemName: value == filter ? "checkmark" : symbol)
            }
        }
        .accessibilityIdentifier("plays.filter.\(value.key)")
    }

    private func show(_ value: PlaysFilter) {
        withAnimation(JMotion.expand) { filter = value }
        position.scrollTo(edge: .top)
    }

    // MARK: - Groups and their plays

    /// Offense or defense among All: its name, then its groups.
    @ViewBuilder
    private func sideSection(_ side: JournalPlaySide, shelves: [Shelf]) -> some View {
        let mine = shelves.filter { $0.group.side == side }
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: JSpacing.l) {
                Button { show(.side(side)) } label: { sideHeader(side, count: mine.reduce(0) { $0 + $1.count }) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plays.side.header.\(side.rawValue)")
                ForEach(mine) { shelfSection($0) }
            }
        }
    }

    /// Offense or defense alone: every one of its groups, empty ones too.
    private func sidePage(_ side: JournalPlaySide, shelves: [Shelf]) -> some View {
        VStack(alignment: .leading, spacing: JSpacing.l) {
            sideHeader(side, count: shelves.filter { $0.group.side == side }.reduce(0) { $0 + $1.count })
            let mine = shelves.filter { $0.group.side == side }
            if mine.isEmpty {
                emptyGroup
            } else {
                ForEach(mine) { shelfSection($0) }
            }
        }
    }

    private func sideHeader(_ side: JournalPlaySide, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            JText(side.title)
                .font(.title.weight(.bold))
            Text(verbatim: "\(count)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.top, JSpacing.xs)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A group among the others (All): its header shows it alone.
    private func shelfSection(_ shelf: Shelf) -> some View {
        VStack(alignment: .leading, spacing: JSpacing.s) {
            Button { show(.group(shelf.group)) } label: {
                groupHeader(shelf.group, count: shelf.count, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plays.group.header.\(shelf.group.rawValue)")
            .accessibilityHint(Text(verbatim: jp("Show only this group")))
            kindsList(shelf)
        }
    }

    /// One group alone.
    @ViewBuilder
    private func groupPage(_ group: JournalPlayGroup, shelf: Shelf?) -> some View {
        VStack(alignment: .leading, spacing: JSpacing.s) {
            groupHeader(group, count: shelf?.count ?? 0, opens: false)
            if let shelf {
                kindsList(shelf)
            } else {
                emptyGroup
            }
        }
    }

    private func groupHeader(_ group: JournalPlayGroup, count: Int, opens: Bool) -> some View {
        HStack(spacing: JSpacing.s) {
            JIconTile(symbol: group.symbol, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    JText(group.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                    if count > 0 {
                        Text(verbatim: "\(count)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                JText(group.blurb)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if opens {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The group's plays. A group with several kinds: under each kind's name
    /// on a phone; in columns the plays stay in ONE grid and each card says
    /// its kind (a kind holding one play would leave half a row empty).
    @ViewBuilder
    private func kindsList(_ shelf: Shelf) -> some View {
        let split = shelf.group.kinds.count > 1
        if columns > 1 {
            playsBlock(shelf.items, namesKind: split)
        } else {
            ForEach(shelf.kinds, id: \.kind) { entry in
                VStack(alignment: .leading, spacing: JSpacing.xs) {
                    if split { JEyebrowLabel(title: entry.kind.label) }
                    playsBlock(entry.items)
                }
            }
        }
    }

    /// Plays as one card of rows on a phone, as a grid of cards when there
    /// is room for columns.
    @ViewBuilder
    private func playsBlock(_ plays: [JournalPlay], namesKind: Bool = false) -> some View {
        if columns > 1 {
            let grid = Array(repeating: GridItem(.flexible(), spacing: JSpacing.s, alignment: .top), count: columns)
            LazyVGrid(columns: grid, alignment: .leading, spacing: JSpacing.s) {
                ForEach(plays) { play in
                    // The glass goes on the link, never inside its label
                    // (inside, it swallows the tap).
                    link(play, inset: true, namesKind: namesKind)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .filmGlass(.regular, in: .rect(cornerRadius: JRadius.card))
                        .filmRoomHover(cornerRadius: JRadius.card)
                }
            }
        } else {
            JCard(verticalPadding: JSpacing.xxs) {
                VStack(spacing: 0) {
                    ForEach(Array(plays.enumerated()), id: \.element.id) { i, play in
                        if i > 0 { Divider() }
                        link(play, inset: false)
                    }
                }
            }
        }
    }

    private func link(_ play: JournalPlay, inset: Bool, namesKind: Bool = false) -> some View {
        // Destination links, not value links: this screen is pushed by
        // the Hub's NavigationLink(destination:), and value routes
        // declared here never resolved (rows did nothing).
        NavigationLink {
            JournalPlayScreen(play: play)
        } label: {
            JournalPlayRow(play: play, kind: namesKind ? play.category.label : nil)
                .padding(.horizontal, inset ? JSpacing.m : 0)
                .padding(.vertical, inset ? JSpacing.xxs : 0)
                .filmRoomDraggable(.play(play.planRef), title: play.name, symbol: "sportscourt")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plays.row.\(play.starterKey ?? play.name)")
        .contextMenu {
            moveMenu(play)
            Button(role: .destructive) { deleting = play } label: {
                Label { JText("Delete play") } icon: { Image(systemName: "trash") }
            }
        }
    }

    /// "Move to": every kind, under its group's name where a group has several.
    private func moveMenu(_ play: JournalPlay) -> some View {
        let current = play.category
        return Menu {
            ForEach(JournalPlayGroup.allCases) { group in
                if group.kinds.count > 1 {
                    Section {
                        ForEach(group.kinds) { moveButton(play, to: $0, current: current) }
                    } header: {
                        JText(group.title)
                    }
                } else if let kind = group.kinds.first {
                    moveButton(play, to: kind, current: current)
                }
            }
        } label: {
            Label { JText("Move to") } icon: { Image(systemName: "folder") }
        }
    }

    private func moveButton(_ play: JournalPlay, to kind: JournalPlayCategory, current: JournalPlayCategory) -> some View {
        Button { move(play, to: kind) } label: {
            Label { JText(kind.label) } icon: {
                Image(systemName: kind == current ? "checkmark" : kind.group.symbol)
            }
        }
    }

    private func move(_ play: JournalPlay, to kind: JournalPlayCategory) {
        let before = play.categoryRaw
        guard before != kind.rawValue else { return }
        let changes = play.category != kind
        withAnimation(JMotion.expand) { play.category = kind }
        try? context.save()
        // Choosing the kind it already reads as only files it for good.
        guard changes else { return }
        let context = context
        undoCenter.show("Moved to \(jp(kind.label))") {
            play.categoryRaw = before
            try? context.save()
        }
    }

    private var emptyGroup: some View {
        JCard {
            VStack(alignment: .leading, spacing: JSpacing.xs) {
                JText("No plays here yet")
                    .font(.body.weight(.semibold))
                JText("Add a play, or move one here: hold a play and choose Move to.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { creating = true } label: {
                    Label { JText("New play") } icon: { Image(systemName: "plus") }
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.top, JSpacing.xxs)
                .accessibilityIdentifier("plays.group.empty.new")
            }
        }
    }

    /// Plays filed before kinds sit where their name says. Say so, and how
    /// to put one right.
    @ViewBuilder
    private var placedByNameNote: some View {
        let count = plays.count(where: \.isPlacedByName)
        if count > 0 {
            JText("\(count) plays were placed by their name. Hold a play and choose Move to if one is in the wrong place.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("plays.placedByName")
        }
    }

    /// A search covers the whole library, whatever group was on screen.
    @ViewBuilder
    private var results: some View {
        let shelves = Shelf.shelves(found) { $0.category }
        if shelves.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            ForEach(shelves) { shelf in
                VStack(alignment: .leading, spacing: JSpacing.xs) {
                    JEyebrowLabel(title: shelf.group.title, systemImage: shelf.group.symbol)
                    playsBlock(shelf.items)
                }
            }
        }
    }

    private var emptyLibrary: some View {
        ContentUnavailableView {
            Label { JText("No plays yet") } icon: { Image(systemName: "sportscourt") }
        } description: {
            JText("The starter plays are the game plan's plays and the Horns family, drawn step by step.")
        } actions: {
            Button(action: restoreStarters) {
                JText("Add the starter plays")
            }
            .buttonStyle(.glassProminent)
            .tint(JPalette.ink)
            .foregroundStyle(JPalette.background)
        }
    }

    private var restoredTitle: Text {
        restored == 0 ? JText("The starter plays are all in your library") : JText("\(restored ?? 0) starter plays added")
    }

    private func restoreStarters() {
        restored = JournalPlayLibrary.restoreStarters(context)
    }

    private func delete(_ play: JournalPlay) {
        let snapshot = JournalPlaySnapshot(play)
        context.delete(play)
        try? context.save()
        let context = context
        undoCenter.show("Play deleted") {
            snapshot.restore(in: context)
            try? context.save()
        }
    }

    #if DEBUG
    /// HOOPWISE_PLAYS_OPEN (the Journal's `-open play|study|playback|legend|editor|details|newpart|newplay`,
    /// with `-play <starter key>`. HOOPWISE_PLAYS_GROUP=<group> shows one group.
    private func debugOpen() {
        let options = JournalPlaysLaunch.current
        JournalPlaysDemo.runOnce(in: context)
        if let group = options.group {
            if let side = JournalPlaySide(rawValue: group) { filter = .side(side) }
            if let group = JournalPlayGroup(rawValue: group) { filter = .group(group) }
        }
        if options.opens("newplay") { creating = true }
        guard created == nil, let open = options.open,
              ["play", "study", "playback", "legend", "editor", "details", "newpart"].contains(open),
              let play = plays.first(where: { $0.starterKey == (options.play ?? "zone-23") }) ?? plays.first
        else { return }
        // The play, and for the study screens its part.
        let parts = play.sortedParts
        let part = parts.indices.contains(options.part ?? 0) ? parts[options.part ?? 0] : parts.first
        let studies = ["study", "playback", "legend", "editor"].contains(open)
        created = Opened(play: play, route: studies ? part.map { JournalPlayStudyRoute(part: $0) } : nil)
    }
    #endif
}

#if DEBUG
/// HOOPWISE_DEMO_PLAYS=1 | clear (demo store only): a library of well-known
/// plays filed the OLD way (half court, transition, against man), to see
/// where their names place them. `clear` takes them out again.
@MainActor
enum JournalPlaysDemo {
    static let source = "Demo library"
    private static var done = false

    static let plays: [(name: String, raw: String, situation: String)] = [
        ("Floppy", "halfCourt", "Half court, to get your best shooter a catch-and-shoot look"),
        ("Hammer", "halfCourt", "Half court against man-to-man that helps hard on baseline drives"),
        ("Zipper", "halfCourt", "Half court, to get a wing the ball at the top against denial"),
        ("Spain pick-and-roll", "halfCourt", "Half court against a team that switches or drops on ball screens"),
        ("Elbow (Corner offense)", "halfCourt", "Half court with a big who can pass from the elbow"),
        ("Chicago", "halfCourt", "Half court out of 5-out, with the big holding the ball at the top"),
        ("Pistol (21)", "transition", "Early offense off a rebound or a make, before the defense is set"),
        ("Iverson", "halfCourt", "Half court entry to free a scorer on the wing"),
        ("UCLA cut", "halfCourt", "Half court entry against man-to-man"),
        ("Ram", "halfCourt", "Half court against teams that hedge, blitz or trap ball screens"),
        ("Stack", "halfCourt", "Half court, to free a shooter on the wing or a big on the block"),
        ("Delay", "halfCourt", "Half court out of 5-out, with a big who can pass from the top"),
        ("Flex", "halfCourt", "Half court continuity against man-to-man"),
        ("Shuffle", "halfCourt", "Half court continuity against man-to-man"),
        ("Swing", "halfCourt", "Half court continuity against man-to-man"),
        ("5-Out Motion", "versusMan", "When they switch to man-to-man"),
        ("Smash (vs 2-3)", "halfCourt", "Half court against a 2-3 zone"),
        ("3x3 Pass and Cut", "halfCourt", "3x3 half court, after a check ball"),
    ]

    static func runOnce(in context: ModelContext) {
        guard !done, ScreenshotStore.isActive,
              let mode = ProcessInfo.processInfo.environment["HOOPWISE_DEMO_PLAYS"] else { return }
        done = true
        for play in (try? context.fetch(FetchDescriptor<JournalPlay>())) ?? [] where play.source == source {
            context.delete(play)
        }
        if mode != "clear" {
            for entry in plays {
                let play = JournalPlay.create(name: entry.name, category: .setSeries, court: .half, in: context)
                play.categoryRaw = entry.raw
                play.situation = entry.situation
                play.source = source
            }
        }
        try? context.save()
    }
}
#endif

/// A play in the list: its first diagram, name, when it's run and what's in it.
struct JournalPlayRow: View {
    let play: JournalPlay
    /// Its kind over the name ("FAST BREAK"), where the list is not already
    /// split by kind.
    var kind: JPString? = nil

    var body: some View {
        HStack(spacing: JSpacing.s) {
            JournalPlayThumbnail(diagram: play.conceptPart?.sortedSteps.first?.diagram, court: play.court)
            VStack(alignment: .leading, spacing: 2) {
                if let kind {
                    JText(kind)
                        .font(.caption2.weight(.semibold))
                        .textCase(JournalPlayLanguage.isChinese ? nil : .uppercase)
                        .tracking(JournalPlayLanguage.isChinese ? 0 : 0.5)
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: play.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                if !play.situation.isEmpty {
                    Text(verbatim: play.situation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                JournalPlayContents(play: play)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, JSpacing.xs)
        .frame(minHeight: JTouchTarget.standard)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// "3 steps · 2 wrinkles · 2 variations".
struct JournalPlayContents: View {
    let play: JournalPlay

    var body: some View {
        let steps = play.conceptPart?.sortedSteps.count ?? 0
        let wrinkles = play.parts(.wrinkle).count
        let variations = play.parts(.variation).count
        // Game footage filed on the play (PlayFootage.swift).
        let clips = PlayFootageStore.shared.clips(for: play.planRef.key).count
        let parts: [Text] = [
            JText("\(steps) steps"),
            wrinkles > 0 ? JText("\(wrinkles) wrinkles") : nil,
            variations > 0 ? JText("\(variations) variations") : nil,
            clips > 0 ? Text(Image(systemName: "film")) + Text(verbatim: " \(clips)") : nil,
        ].compactMap { $0 }
        return parts.dropFirst().reduce(parts[0]) { line, part in line + Text(verbatim: " · ") + part }
    }
}

/// A diagram on its own white panel, like a figure in the game plan.
struct JournalPlayThumbnail: View {
    let diagram: JournalPlayDiagram?
    let court: JournalCourtKind
    var width: CGFloat = 84
    var height: CGFloat = 72

    var body: some View {
        JournalPlayDiagramView(diagram: diagram ?? JournalPlayDiagram(), court: court, compact: true)
            .padding(2)
            .frame(width: width, height: height)
            .background(JPalette.courtTile, in: .rect(cornerRadius: JRadius.tile - 4))
    }
}
