import SwiftUI
import SwiftData

/// ⌘K (SPEC.md §4.17, from Linear): one field over the window. Actions, then
/// places, then everything that matches — sessions first. ↑ ↓ move, ⏎ opens,
/// ⌘⏎ opens in a new window, Esc closes. ">" shows actions only.
struct CommandPalette: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Query private var plays: [JournalPlay]
    let model: WindowModel
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var fieldFocused: Bool

    struct Item: Identifiable {
        enum Kind { case action, place, session, athlete, other }
        let id: String
        let kind: Kind
        let title: String
        let detail: String
        let symbol: String
        let shortcut: String?
        let route: MacRoute?
        let run: () -> Void
    }

    private var items: [Item] {
        let actionsOnly = query.hasPrefix(">")
        let text = actionsOnly ? String(query.dropFirst()).trimmingCharacters(in: .whitespaces) : query
        var out: [Item] = PaletteActions.all(model: model, openWindow: openWindow)
            .filter { text.isEmpty || SearchText.matches($0.title, text) }
        if actionsOnly { return out }
        out += MacPlace.built
            .filter { text.isEmpty || SearchText.matches($0.title, text) }
            .map { place in
                Item(id: "place.\(place.rawValue)", kind: .place, title: place.title,
                     detail: tr("Go to", "前往"), symbol: place.symbol,
                     shortcut: place.shortcut.map { "⌘\($0.character)" }, route: nil) {
                    model.go(.place(place))
                }
            }
        guard !text.isEmpty else { return out }
        let athletes = data.scoped.students.filter { $0.matchesSearch(text) }.prefix(8)
        out += athletes.map { s in
            Item(id: "athlete.\(s.id)", kind: .athlete, title: s.primaryDisplayName,
                 detail: s.secondaryNameLine ?? tr("Athlete", "学员"),
                 symbol: "person.crop.circle", shortcut: nil, route: .athlete(s.id)) {
                model.showAthlete(s.id)
            }
        }
        let sessions = data.scoped.sessionEvents
            .filter { SearchText.matches($0.title, text) || SearchText.matches($0.location ?? "", text) }
            .sorted { abs($0.startTime.timeIntervalSinceNow) < abs($1.startTime.timeIntervalSinceNow) }
            .prefix(8)
        out += sessions.map { session in
            Item(id: "session.\(session.id)", kind: .session, title: session.title,
                 detail: session.startTime.formatted(date: .abbreviated, time: .shortened),
                 symbol: "calendar", shortcut: nil, route: .session(session.id)) {
                model.go(.route(.session(session.id)))
            }
        }
        // Everything else a place shows (HOM-023): classes, teams, private
        // clients, coaches, plays, drills, glossary terms — five of each.
        func other(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ route: AppRoute) -> Item {
            Item(id: id, kind: .other, title: title, detail: detail, symbol: symbol, shortcut: nil, route: nil) { model.show(route) }
        }
        out += data.scoped.programs.filter { $0.status != .archived && SearchText.matches($0.displayName, text) }.prefix(5)
            .map { other("class.\($0.id)", $0.displayName, tr("Class", "训练班"), "rectangle.stack.person.crop", .program($0.id)) }
        out += data.scoped.teams.filter { SearchText.matches($0.name, text) }.prefix(5)
            .map { other("team.\($0.id)", $0.name, tr("Team", "球队"), "tshirt", .team($0.id)) }
        let clients = data.contracts.filter { $0.kind == .privateBundle || $0.kind == .privatePayPerSession }
            .compactMap { c in data.students.first { $0.id == c.studentId && $0.matchesSearch(text) }.map { (c, $0) } }
            .prefix(5)
        out += clients.map { pair in
            other("client.\(pair.0.id)", pair.1.primaryDisplayName, tr("Private client · contract", "私教学员 · 合约"), "person.text.rectangle", .privateClient(pair.0.id))
        }
        out += data.scoped.staffCoaches.filter { $0.matchesSearch(text) }.prefix(5)
            .map { other("coach.\($0.id)", $0.name, tr("Coach", "教练"), "person.badge.shield.checkmark", .coach($0.id)) }
        out += plays.filter { SearchText.matches($0.name, text) }.prefix(5)
            .map { other("play.\($0.planRef.key)", $0.name, tr("Play", "战术"), "sportscourt", .play($0.planRef.key)) }
        out += data.drills.filter { !$0.isSeries && !$0.isHiddenFromLibrary && SearchText.matches($0.localizedName, text) }.prefix(5)
            .map { other("drill.\($0.id)", $0.localizedName, tr("Drill", "训练"), "figure.run", .drill($0.id)) }
        out += Lexicon.shared.search(text).prefix(5)
            .map { other("lexicon.\(Lexicon.stableId($0))", $0.entry.term, tr("Glossary", "术语") + " · " + $0.section.title, "book", .lexicon(Lexicon.stableId($0))) }
        return out
    }

    var body: some View {
        let list = items
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(tr("Search or type a command", "搜索或输入命令"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($fieldFocused)
                    .onSubmit { open(list, inNewWindow: false) }
                    .onKeyPress(.downArrow) { highlighted = min(highlighted + 1, max(list.count - 1, 0)); return .handled }
                    .onKeyPress(.upArrow) { highlighted = max(highlighted - 1, 0); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
                    .onKeyPress(keys: [.return], phases: .down) { press in
                        guard press.modifiers.contains(.command) else { return .ignored }
                        open(list, inNewWindow: true)
                        return .handled
                    }
            }
            .padding(14)
            Divider()
            if list.isEmpty {
                Text(tr("Nothing matches", "没有匹配的结果"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                                row(item, highlighted: index == highlighted)
                                    .id(index)
                                    .onTapGesture { highlighted = index; open(list, inNewWindow: false) }
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: highlighted) { _, value in proxy.scrollTo(value) }
                }
                .frame(maxHeight: 360)
            }
        }
        .frame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
        .onAppear { fieldFocused = true }
        .onChange(of: query) { _, _ in highlighted = 0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Search Everything", "搜索全部"))
    }

    private func row(_ item: Item, highlighted: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.symbol)
                .frame(width: 20)
                .foregroundStyle(highlighted ? Color.white : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                Text(item.detail).font(.caption).foregroundStyle(highlighted ? Color.white.opacity(0.8) : Color.secondary)
            }
            Spacer()
            if let shortcut = item.shortcut {
                Text(shortcut).font(.caption).monospaced()
                    .foregroundStyle(highlighted ? Color.white.opacity(0.85) : Color.secondary)
            }
        }
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(highlighted ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }

    private func open(_ list: [Item], inNewWindow: Bool) {
        guard list.indices.contains(highlighted) else { return }
        let item = list[highlighted]
        close()
        if inNewWindow, let route = item.route {
            openWindow(value: route)
        } else {
            item.run()
        }
    }

    private func close() {
        query = ""
        model.paletteShown = false
    }
}

/// Every menu command is also a palette action (SPEC.md §4.17).
enum PaletteActions {
    @MainActor
    static func all(model: WindowModel, openWindow: OpenWindowAction) -> [CommandPalette.Item] {
        [
            .init(id: "action.newWindow", kind: .action, title: tr("New Window", "新建窗口"),
                  detail: tr("Window", "窗口"), symbol: "macwindow.badge.plus", shortcut: "⌥⌘N", route: nil) {
                openWindow(id: HoopwiseMacApp.mainWindowId)
            },
            .init(id: "action.reload", kind: .action, title: tr("Reload Data", "重新载入数据"),
                  detail: tr("Data", "数据"), symbol: "arrow.clockwise", shortcut: "⌘R", route: nil) {
                Task { await DataManager.shared.refreshAllCaches() }
            },
            .init(id: "action.settings", kind: .action, title: tr("Settings…", "设置…"),
                  detail: "HoopWise", symbol: "gearshape", shortcut: "⌘,", route: nil) {
                MacSettingsOpener.open()
            },
            .init(id: "action.phasePlan", kind: .action, title: tr("Phase Plan", "阶段计划"),
                  detail: tr("Window", "窗口"), symbol: "square.grid.3x3", shortcut: "⇧⌘P", route: nil) {
                GuidePhaseGridWindow.openPreferred(data: DataManager.shared)
            },
        ]
    }
}
