import SwiftUI
import SwiftData

// PLAN (SPEC.md §4.3, from Things + Pixelmator; LEDGER PLN-*): the session's
// blocks as sections of one list. Rows reorder by dragging within a block, move
// between blocks from their menu, leave with ⌫, show their drill with Space.
// "Add Drills…" opens the library with multi-select. Generate Plan asks first
// (the iPhone's options) and keeps everything a generated plan is not. The
// inspector holds the plan balance. Every change writes the STORED session
// (keepLiveFields) and is one undo step.

enum PlanBlock: String, CaseIterable, Identifiable {
    case warmup, skills, game
    var id: String { rawValue }

    var keyPath: WritableKeyPath<SessionCurriculum, [UUID]> {
        switch self {
        case .warmup: \.warmupDrillIds
        case .skills: \.skillDrillIds
        case .game: \.gameDrillIds
        }
    }

    /// The block's title for this session's kind (and the Guide's words).
    func title(for session: SessionEvent, guide: Bool) -> String {
        switch self {
        case .warmup:
            if guide { return tr("Warm-up · Block 1", "热身 · 第一部分") }
            if session.sessionType == .recovery { return tr("Light Work", "轻松练习") }
            if session.sessionType == .game { return tr("Pre-game Warm-up", "赛前热身") }
            return tr("Warm-up", "热身")
        case .skills: return guide ? tr("Skills · Block 2", "技术 · 第二部分") : tr("Skills", "技术")
        case .game: return tr("Game · Block 3", "比赛 · 第三部分")
        }
    }

    var symbol: String {
        switch self {
        case .warmup: "flame"
        case .skills: "figure.basketball"
        case .game: "sportscourt"
        }
    }
}

/// One row of the plan list: a drill in a block.
struct PlanItem: Identifiable, Hashable {
    let block: PlanBlock
    let index: Int
    let drillId: UUID
    var id: String { "\(block.rawValue).\(index).\(drillId)" }
}

/// "Add drills to this block", optionally opened on one skill (Find Drills).
struct AddRequest: Identifiable {
    let block: PlanBlock
    var skill: DrillAttribute? = nil
    var id: String { block.rawValue + (skill?.rawValue ?? "") }
}

struct PlanView: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent
    @Binding var inspectorShown: Bool

    @State private var selection = Set<PlanItem>()
    /// The notes and reminders, opened from the row at the foot of the plan.
    @State private var notesShown = false
    @State private var adding: AddRequest?
    @State private var generating = false
    @State private var rationale: DrillPlanGenerator.PlanRationale?
    @State private var lookingAt: DrillItem?
    @State private var addingPlays = false
    @State private var addingRule = false
    @State private var quickText: [PlanBlock: String] = [:]
    @State private var station: ShootingDrill?
    @State private var trackedStation: DrillItem?
    @State private var playShown: SessionPlayRef?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var guide: GuideSessionContext? { GuideSessionContext.make(session, programs: data.programs) }
    private var drillsById: [UUID: DrillItem] { Dictionary(data.drills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }

    private var blocks: [PlanBlock] {
        var out: [PlanBlock] = [.warmup]
        if session.sessionType.hasSkillsBlock || !session.curriculum.skillDrillIds.isEmpty { out.append(.skills) }
        if guide != nil || !session.curriculum.gameDrillIds.isEmpty { out.append(.game) }
        return out
    }

    private var isGame: Bool { session.sessionType == .game }

    /// A play in the plan: double-click opens its page.
    private func playRow(_ ref: SessionPlayRef, index: Int, count: Int) -> some View {
        Label(ref.name, systemImage: "sportscourt")
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { playShown = ref }
            .accessibilityIdentifier("plan.play")
            .contextMenu {
                Button(tr("Open Play", "打开战术")) { playShown = ref }
                if canEdit {
                    Divider()
                    if !isGame {
                        Button(tr("Move Up", "上移")) { change(tr("Reorder Plays", "调整战术顺序")) { $0.plays.move(fromOffsets: IndexSet(integer: index), toOffset: index - 1) } }
                            .disabled(index == 0)
                        Button(tr("Move Down", "下移")) { change(tr("Reorder Plays", "调整战术顺序")) { $0.plays.move(fromOffsets: IndexSet(integer: index), toOffset: index + 2) } }
                            .disabled(index >= count - 1)
                        Divider()
                    }
                    Button(tr("Remove from Plan", "从计划移除"), role: .destructive) {
                        change(tr("Remove Play", "移除战术")) { $0.plays.remove(at: index) }
                    }
                }
            }
    }

    private var showsPlays: Bool { data.sessionFormat(session) != .privateClient }

    private var isEmpty: Bool {
        session.sessionType != .gamePrep && session.sessionType != .assessment && showsPlays
            && !(session.curriculum.teamId != nil && (session.sessionType == .game || session.sessionType == .teamPractice))
            && blocks.allSatisfy { session.curriculum[keyPath: $0.keyPath].isEmpty }
            && session.curriculum.plays.isEmpty && session.curriculum.rules.isEmpty
    }
    private var canEdit: Bool { !SessionLifecycle.didNotHappen(session) }

    var body: some View {
        let byId = drillsById
        Group {
            if isEmpty {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(byId)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The bar rides the list's top edge, so the scroll edge passes under it.
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) { planBar; Divider() }.background(.bar)
        }
        .inspector(isPresented: $inspectorShown) {
            PlanBalanceInspector(session: session, onFind: canEdit ? { axis in adding = AddRequest(block: blocks.contains(.skills) ? .skills : .warmup, skill: axis) } : nil)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 380)
        }
        .sheet(item: $adding) { request in
            DrillPickerSheet(session: session, block: request.block,
                             blockTitle: request.block.title(for: session, guide: guide != nil),
                             startSkill: request.skill) { ids in
                add(ids, to: request.block)
            }
            .environmentObject(data)
        }
        .sheet(isPresented: $generating) {
            GeneratePlanSheet(session: session, hasPlan: !isEmpty) { options in generate(options) }
                .environmentObject(data)
        }
        .sheet(item: $lookingAt) { drill in DrillQuickLook(drill: drill) }
        .sheet(item: Binding(get: { playShown.map(PlanPlayBox.init) }, set: { playShown = $0?.ref })) { box in
            PlaySheetHost(ref: box.ref) { playShown = nil }
        }
        .sheet(item: $station) { drill in ShootingStation(sessionId: session.id, drill: drill).environmentObject(data) }
        .sheet(item: $trackedStation) { drill in TrackedStation(sessionId: session.id, drill: drill).environmentObject(data) }
        #if DEBUG
        // HOOPWISE_MAC_STATION=<drill raw value> — open that station (screenshots).
        .onAppear {
            if let raw = ProcessInfo.processInfo.environment["HOOPWISE_MAC_STATION"] { station = ShootingDrill(rawValue: raw) }
        }
        #endif
        .sheet(isPresented: $addingPlays) {
            AddPlaysSheet(existing: session.curriculum.plays) { refs in
                change(tr("Add Plays", "添加战术")) { c in c.plays += refs }
            }
            .modelContainer(data.modelContainer)
        }
        .sheet(isPresented: $addingRule) {
            AddRuleSheet(age: session.programId.flatMap { id in data.programs.first { $0.id == id } }
                            .map { DrillPlanGenerator.libraryAge(for: $0.ageGroup) },
                         existing: session.curriculum.rules) { rule in
                change(tr("Add Rule", "添加规则")) { c in c.rules.append(rule) }
            }
        }
        .focusedSceneValue(\.planCommands, PlanCommands(
            addDrills: canEdit ? { adding = AddRequest(block: blocks.contains(.skills) ? .skills : .warmup) } : nil,
            generate: canEdit && guide == nil ? { generating = true } : nil,
            toggleBalance: { inspectorShown.toggle() }))
    }

    // MARK: Bar

    private var planBar: some View {
        HStack(spacing: 12) {
            if let guide {
                GuideBar(session: session, context: guide, canEdit: canEdit)
            } else if let rationale {
                Text(rationale.summary).font(.mac(.callout)).foregroundStyle(.secondary).lineLimit(2)
                    .help(rationale.notes.compactMap { DrillPlanGenerator.PlanRationale.readable($0, zh: zh) }.joined(separator: "\n"))
            } else {
                Text(minutesLine).font(.mac(.callout)).foregroundStyle(.secondary)
            }
            Spacer()
            if canEdit {
                Menu {
                    if showsPlays {
                        Button(tr("Add Plays…", "添加战术…")) { addingPlays = true }
                        Button(tr("Add a Rule…", "添加规则…")) { addingRule = true }
                        Divider()
                    }
                    ForEach(blocks) { block in
                        Button(tr("Add to \(block.title(for: session, guide: guide != nil))…",
                                  "添加到「\(block.title(for: session, guide: guide != nil))」…")) { adding = AddRequest(block: block) }
                    }
                } label: {
                    Label(tr("Add Drills", "添加训练"), systemImage: "plus")
                } primaryAction: {
                    adding = AddRequest(block: blocks.contains(.skills) ? .skills : .warmup)
                }
                .fixedSize()
                .help(tr("Add drills from the library (⇧⌘A)", "从训练库添加（⇧⌘A）"))
                if guide == nil {
                    Button(isEmpty ? tr("Generate Plan…", "生成计划…") : tr("Regenerate…", "重新生成…")) { generating = true }
                        .help(tr("Build the plan from the library (⌥⌘G)", "从训练库生成计划（⌥⌘G）"))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var minutesLine: String {
        let total = blocks.reduce(0) { $0 + minutes(of: $1) }
        let drills = blocks.reduce(0) { $0 + session.curriculum[keyPath: $1.keyPath].count }
        return tr("\(drills) \(drills == 1 ? "drill" : "drills") · \(total) min", "\(drills) 个训练 · \(total) 分钟")
    }

    private func minutes(of block: PlanBlock) -> Int {
        let byId = drillsById
        return session.curriculum[keyPath: block.keyPath].reduce(0) { $0 + (byId[$1]?.durationMinutes ?? 0) }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(tr("No Plan Yet", "还没有计划"), systemImage: "list.bullet.rectangle")
        } description: {
            Text(guide != nil ? tr("This session follows the Guide; its drills are filled in on the class page.",
                                   "这节课按训练指南上课，训练在训练班页面填入。")
                              : tr("Generate one from the library, or add drills yourself.", "从训练库生成，或自己添加训练。"))
        } actions: {
            if canEdit {
                if guide == nil { Button(tr("Generate Plan…", "生成计划…")) { generating = true }.buttonStyle(.borderedProminent) }
                Button(tr("Add Drills…", "添加训练…")) { adding = AddRequest(block: blocks.contains(.skills) ? .skills : .warmup) }
            }
        }
    }

    // MARK: List

    private func list(_ byId: [UUID: DrillItem]) -> some View {
        List(selection: $selection) {
            if session.sessionType == .game, session.curriculum.teamId != nil {
                GameDaySection(session: session, canEdit: canEdit)
            }
            if session.sessionType == .teamPractice, session.curriculum.teamId != nil {
                TeamPracticeSection(session: session, canEdit: canEdit, change: change)
            }
            if session.sessionType == .gamePrep {
                GamePrepSection(session: session, canEdit: canEdit, change: change)
            }
            if session.sessionType == .assessment {
                AssessmentSection(session: session, canEdit: canEdit, change: change)
            }
            ForEach(blocks) { block in
                let ids = session.curriculum[keyPath: block.keyPath]
                Section {
                    ForEach(Array(ids.enumerated()), id: \.offset) { index, id in
                        let item = PlanItem(block: block, index: index, drillId: id)
                        PlanRow(drill: byId[id], guideStep: guide?.stepLabel(for: id, chinese: zh),
                                tracker: byId[id].flatMap { d in d.trackedShooting.map { trackerLine($0) } ?? (d.tracking != nil ? customLine(d) : nil) })
                            .tag(item)
                            .contextMenu { rowMenu(item, byId[id], count: ids.count) }
                    }
                    .onMove { from, to in move(in: block, from: from, to: to) }
                    .onDelete { offsets in remove(offsets.map { PlanItem(block: block, index: $0, drillId: ids[$0]) }) }
                    if canEdit {
                        TextField(tr("Quick text", "快速文本"), text: Binding(get: { quickText[block] ?? "" }, set: { quickText[block] = $0 }),
                                  prompt: Text(tr("Type a drill and press Return", "输入训练名称，按回车")))
                            .textFieldStyle(.plain)
                            .font(.mac(.callout))
                            .foregroundStyle(.secondary)
                            .onSubmit { addQuickText(to: block) }
                            .help(tr("Adds a private quick-note drill to this block", "在这一部分添加一条私人快速训练"))
                    } else if ids.isEmpty {
                        Text(tr("Nothing here yet", "暂无"))
                            .font(.mac(.callout)).foregroundStyle(.tertiary)
                    }
                } header: {
                    HStack {
                        Label(block.title(for: session, guide: guide != nil), systemImage: block.symbol)
                        if block == .game, let guide, !guide.lookFor.isEmpty {
                            Text(tr("Look for: ", "观察：") + guide.lookFor.map { Guide.shared.rungLabel($0, age: guide.age, chinese: zh) }.joined(separator: ", "))
                                .font(.mac(.caption)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        if session.sessionType != .game {
                            Text(tr("\(minutes(of: block)) min", "\(minutes(of: block)) 分钟")).monospacedDigit()
                        }
                        if canEdit {
                            Button { adding = AddRequest(block: block) } label: { Image(systemName: "plus") }
                                .buttonStyle(.borderless)
                                .help(tr("Add drills to \(block.title(for: session, guide: guide != nil))", "添加训练到「\(block.title(for: session, guide: guide != nil))」"))
                                .accessibilityLabel(tr("Add drills", "添加训练"))
                        }
                    }
                }
            }
            orphanResults
            if showsPlays { playsSection } else if !session.curriculum.clips.isEmpty {
                // A private session's clips, to check while coaching — added
                // and managed on Media (18 Dec 2026).
                Section {
                    ClipsList(owner: .session(session.id), canEdit: false)
                } header: {
                    Label(tr("Clips", "片段"), systemImage: "film")
                }
            }
            // The notes and reminders, folded to one row (18 Dec 2026, Luther:
            // "move it to the bottom of the Plan page making it a small card").
            Section {
                notesRow
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: false))
        .sheet(isPresented: $notesShown) {
            VStack(spacing: 0) {
                HStack {
                    Text(tr("Notes & Reminders", "笔记和提醒")).font(.headline)
                    Spacer()
                    Button(tr("Done", "完成")) { notesShown = false }.keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                Divider()
                SessionNotesView(session: session)
            }
            .frame(width: 920, height: 640)
            .environmentObject(data)
        }
        .onDeleteCommand { if canEdit { remove(Array(selection)) } }
        .onKeyPress(.space) {
            guard selection.count == 1, let item = selection.first, let drill = byId[item.drillId] else { return .ignored }
            lookingAt = drill
            return .handled
        }
        .contextMenu(forSelectionType: PlanItem.self) { items in
            if items.count > 1, canEdit {
                Button(tr("Remove \(items.count) Drills", "移除 \(items.count) 个训练")) { remove(Array(items)) }
            }
        } primaryAction: { items in
            if items.count == 1, let item = items.first, let drill = byId[item.drillId] {
                if let tracked = drill.trackedShooting { station = tracked }
                else if drill.tracking != nil { trackedStation = drill }
                else { lookingAt = drill }
            }
        }
    }

    /// One row: the notes' first line and the open reminders; a click
    /// opens the notes and reminders.
    private var notesRow: some View {
        let open = data.reminders.filter { $0.sessionId == session.id && !$0.isCompleted }.sorted { $0.dueDate < $1.dueDate }
        let first = session.coachNoteLines.first
        return Button { notesShown = true } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "note.text").foregroundStyle(Color.accentColor).frame(width: 20)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Notes & reminders", "笔记和提醒")).font(.headline)
                    Text(first ?? tr("No notes yet", "还没有笔记"))
                        .foregroundStyle(first == nil ? .tertiary : .secondary).lineLimit(2)
                    if let next = open.first {
                        Label(open.count == 1 ? next.title : tr("\(open.count) reminders · \(next.title)", "\(open.count) 个提醒 · \(next.title)"),
                              systemImage: "bell")
                            .foregroundStyle(.orange).lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plan.notes")
    }

    /// "Round 2 · 5 of 12 logged · Group 46%" for a tracked shooting drill.
    private func trackerLine(_ drill: ShootingDrill) -> String {
        guard let run = session.curriculum.shooting.first(where: { $0.setup.drill == drill }) else {
            return ShootingSetup.remembered(drill).summary(chinese: zh) + tr(" · double-click to log", " · 双击记录")
        }
        let current = run.round(run.roundCount - 1)
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        let logged = ids.filter { current.result(for: $0) != nil }.count
        let values = ids.compactMap { current.result(for: $0)?.value }
        var parts: [String] = []
        if run.roundCount > 1 { parts.append(tr("Round \(run.roundCount)", "第 \(run.roundCount) 轮")) }
        parts.append(tr("\(logged) of \(ids.count) logged", "已记录 \(logged)/\(ids.count)"))
        if !values.isEmpty {
            let avg = values.reduce(0, +) / Double(values.count)
            parts.append(tr("Group ", "全组 ") + ShootingResult.text(avg, mode: run.setup.mode, chinese: zh))
        }
        return parts.joined(separator: " · ")
    }

    /// "5 of 12 logged · Group 14.2 s" for the coach's own tracked drill.
    private func customLine(_ drill: DrillItem) -> String {
        guard let run = session.curriculum.tracked.first(where: { $0.drillId == drill.id }) else {
            return (drill.tracking?.summary(chinese: zh) ?? "") + tr(" · double-click to log", " · 双击记录")
        }
        let current = run.round(run.roundCount - 1)
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        let values = ids.compactMap { current.result(for: $0) }
        var parts = [tr("\(values.count) of \(ids.count) logged", "已记录 \(values.count)/\(ids.count)")]
        if !values.isEmpty { parts.append(tr("Group ", "全组 ") + run.definition.text(values.reduce(0, +) / Double(values.count), chinese: zh)) }
        return parts.joined(separator: " · ")
    }

    /// Tracked drills with results here that have left the plan.
    @ViewBuilder
    private var orphanResults: some View {
        let inPlan = Set(session.curriculum.warmupDrillIds + session.curriculum.skillDrillIds + session.curriculum.gameDrillIds)
        let orphans = session.curriculum.shooting.filter { $0.hasResults && !inPlan.contains($0.setup.drill.drillId) }
        let customOrphans = session.curriculum.tracked.filter { $0.hasResults && !inPlan.contains($0.drillId) }
            .compactMap { run in data.drills.first { $0.id == run.drillId } }
        if !orphans.isEmpty || !customOrphans.isEmpty {
            Section(tr("Shooting Results", "投篮记录")) {
                ForEach(orphans) { run in
                    Button { station = run.setup.drill } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(run.setup.drill.title(chinese: zh))
                            Text(trackerLine(run.setup.drill)).font(.mac(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                ForEach(customOrphans) { drill in
                    Button { trackedStation = drill } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(drill.localizedName)
                            Text(customLine(drill)).font(.mac(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var playsSection: some View {
        let plays = session.curriculum.plays
        let rules = session.curriculum.rules
        return Section {
            if isGame {
                // CALLS (LEDGER PLY-105): the defense, then the plays by the
                // team playbook's situations, the rest under Other plays.
                if let defense = session.curriculum.gamePlan?.defense {
                    Label(tr("Defense: ", "防守：") + defense.title(chinese: zh), systemImage: "shield")
                        .accessibilityIdentifier("game.calls.defense")
                }
                let team = session.curriculum.teamId.flatMap { id in data.teams.first { $0.id == id } }
                ForEach(GameCalls.groups(plays: plays, playbook: team?.playbook)) { group in
                    Text(group.title(chinese: zh).uppercased()).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    ForEach(group.plays, id: \.key) { ref in
                        if let index = plays.firstIndex(where: { $0.key == ref.key }) { playRow(ref, index: index, count: plays.count) }
                    }
                }
            } else {
                ForEach(Array(plays.enumerated()), id: \.offset) { index, ref in playRow(ref, index: index, count: plays.count) }
                    .onMove { from, to in if canEdit { change(tr("Reorder Plays", "调整战术顺序")) { $0.plays.move(fromOffsets: from, toOffset: to) } } }
            }
            ForEach(rules) { rule in
                VStack(alignment: .leading, spacing: 1) {
                    Label(rule.title, systemImage: "list.bullet.clipboard")
                    if let detail = rule.detail, !detail.isEmpty {
                        Text(detail).font(.mac(.caption)).foregroundStyle(.secondary).lineLimit(2).padding(.leading, 24)
                    }
                }
                .contextMenu {
                    if canEdit {
                        Button(tr("Remove Rule", "移除规则"), role: .destructive) {
                            change(tr("Remove Rule", "移除规则")) { c in c.rules.removeAll { $0.id == rule.id } }
                        }
                    }
                }
            }
            if plays.isEmpty && rules.isEmpty {
                Text(tr("No plays or rules yet", "暂无战术或规则")).font(.mac(.callout)).foregroundStyle(.tertiary)
            }
        } header: {
            HStack {
                Label(isGame ? tr("Calls", "战术") : tr("Plays & Rules", "战术与规则"), systemImage: "sportscourt")
                Spacer()
                if canEdit {
                    Menu {
                        Button(tr("Add Plays…", "添加战术…")) { addingPlays = true }
                        Button(tr("Add a Rule…", "添加规则…")) { addingRule = true }
                    } label: { Image(systemName: "plus") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help(tr("Add plays or a rule", "添加战术或规则"))
                }
            }
        }
    }

    @ViewBuilder
    private func rowMenu(_ item: PlanItem, _ drill: DrillItem?, count: Int) -> some View {
        if let drill {
            if let tracked = drill.trackedShooting {
                Button(tr("Open Shooting Station…", "打开投篮记录…")) { station = tracked }
            } else if drill.tracking != nil {
                Button(tr("Log Results…", "记录成绩…")) { trackedStation = drill }
            }
            Button(tr("Show Drill", "查看训练")) { lookingAt = drill }
        }
        if canEdit {
            Divider()
            Button(tr("Move Up", "上移")) { move(in: item.block, from: IndexSet(integer: item.index), to: item.index - 1) }
                .disabled(item.index == 0)
            Button(tr("Move Down", "下移")) { move(in: item.block, from: IndexSet(integer: item.index), to: item.index + 2) }
                .disabled(item.index >= count - 1)
            ForEach(blocks.filter { $0 != item.block }) { other in
                Button(tr("Move to \(other.title(for: session, guide: guide != nil))", "移到「\(other.title(for: session, guide: guide != nil))」")) {
                    moveAcross(item, to: other)
                }
            }
            if let drill {
                Divider()
                Menu(tr("In My Plans", "在我的计划中")) {
                    ForEach(DrillPreference.allCases) { pref in
                        Button {
                            data.setDrillPreference(drill.id, pref, reason: nil)
                        } label: {
                            if drill.preference == pref { Label(pref.title(chinese: zh), systemImage: "checkmark") }
                            else { Text(pref.title(chinese: zh)) }
                        }
                    }
                    Divider()
                    Button(tr("Never Use, and Take It Out", "不再使用，并移出")) {
                        data.setDrillPreference(drill.id, .never, reason: nil)
                        remove([item])
                    }
                }
            }
            Divider()
            Button(tr("Remove from Plan", "从计划移除"), role: .destructive) { remove([item]) }
        }
    }

    // MARK: Writes

    /// Changes the stored plan; the old plan comes back with ⌘Z.
    private func change(_ action: String, _ body: (inout SessionCurriculum) -> Void) {
        guard var stored = data.sessionEvents.first(where: { $0.id == session.id }) else { return }
        let before = stored.curriculum
        body(&stored.curriculum)
        guard stored.curriculum != before else { return }
        data.updateSessionEvent(stored, keepLiveFields: true)
        let sessionId = session.id
        undoManager?.registerUndo(withTarget: data) { dm in
            guard var now = dm.sessionEvents.first(where: { $0.id == sessionId }) else { return }
            let redo = now.curriculum
            // The plan's blocks as they were; results, notes, plays made since stay.
            now.curriculum.warmupDrillIds = before.warmupDrillIds
            now.curriculum.skillDrillIds = before.skillDrillIds
            now.curriculum.gameDrillIds = before.gameDrillIds
            now.curriculum.plays = before.plays
            now.curriculum.rules = before.rules
            now.curriculum.prep = before.prep
            dm.updateSessionEvent(now, keepLiveFields: true)
            _ = redo
        }
        undoManager?.setActionName(action)
    }

    private func move(in block: PlanBlock, from: IndexSet, to: Int) {
        change(tr("Reorder Drills", "调整训练顺序")) { c in c[keyPath: block.keyPath].move(fromOffsets: from, toOffset: to) }
        selection = []
    }

    private func moveAcross(_ item: PlanItem, to other: PlanBlock) {
        change(tr("Move Drill", "移动训练")) { c in
            guard c[keyPath: item.block.keyPath].indices.contains(item.index) else { return }
            c[keyPath: item.block.keyPath].remove(at: item.index)
            if !c[keyPath: other.keyPath].contains(item.drillId) { c[keyPath: other.keyPath].append(item.drillId) }
        }
        selection = []
    }

    private func remove(_ items: [PlanItem]) {
        guard !items.isEmpty else { return }
        change(items.count == 1 ? tr("Remove Drill", "移除训练") : tr("Remove Drills", "移除训练")) { c in
            for block in PlanBlock.allCases {
                let gone = Set(items.filter { $0.block == block }.map(\.index))
                c[keyPath: block.keyPath] = c[keyPath: block.keyPath].enumerated().filter { !gone.contains($0.offset) }.map(\.element)
            }
        }
        selection = []
    }

    private func add(_ ids: [UUID], to block: PlanBlock) {
        change(tr("Add Drills", "添加训练")) { c in
            for id in ids where !PlanBlock.allCases.contains(where: { c[keyPath: $0.keyPath].contains(id) }) {
                c[keyPath: block.keyPath].append(id)
            }
        }
    }

    private func addQuickText(to block: PlanBlock) {
        let text = (quickText[block] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let category: DrillCategory = switch block {
        case .warmup: .warmup
        case .skills: .skills
        case .game: .cooldown
        }
        let drill = DrillItem.quickNote(text, category: category, minutes: block == .warmup ? 8 : 12,
                                        ownerId: data.loggedInCoachId ?? data.coach.id)
        data.addDrill(drill)
        change(tr("Add Quick Text", "添加快速文本")) { c in c[keyPath: block.keyPath].append(drill.id) }
        quickText[block] = ""
    }

    private func generate(_ options: DrillPlanGenerator.Options) {
        guard let before = data.sessionEvents.first(where: { $0.id == session.id })?.curriculum else { return }
        rationale = data.generatePlan(sessionId: session.id, options: options)
        let sessionId = session.id
        undoManager?.registerUndo(withTarget: data) { dm in
            guard var now = dm.sessionEvents.first(where: { $0.id == sessionId }) else { return }
            now.curriculum.warmupDrillIds = before.warmupDrillIds
            now.curriculum.skillDrillIds = before.skillDrillIds
            now.curriculum.gameDrillIds = before.gameDrillIds
            now.curriculum.warmupMinutes = before.warmupMinutes
            now.curriculum.skillsMinutes = before.skillsMinutes
            now.curriculum.gameMinutes = before.gameMinutes
            dm.updateSessionEvent(now, keepLiveFields: true)
        }
        undoManager?.setActionName(tr("Generate Plan", "生成计划"))
    }
}

/// A drill in the plan: name, its kind, minutes, a mark when the coach rated
/// it, the Guide step when the session follows the Guide.
private struct PlanRow: View {
    let drill: DrillItem?
    let guideStep: String?
    var tracker: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: drill?.isMediaDrill == true ? "film" : (drill?.tracking != nil || drill?.trackedShooting != nil ? "chart.bar" : "circle.fill"))
                .font(.system(size: drill?.isMediaDrill == true || drill?.tracking != nil || drill?.trackedShooting != nil ? 11 : 5))
                .foregroundStyle(.secondary)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(drill?.localizedName ?? tr("A drill no longer in the library", "已不在训练库中的训练"))
                    .font(.mac(.body))
                    .foregroundStyle(drill == nil ? .secondary : .primary)
                if let detail { Text(detail).font(.mac(.caption)).foregroundStyle(.secondary) }
                if let tracker { Text(tracker).font(.mac(.caption)).foregroundStyle(Color.accentColor) }
                if let drill, drill.isMediaDrill, !drill.clips.isEmpty {
                    Text(tr(plural(drill.clips.count, "clip") + " · Space to watch", "\(drill.clips.count) 个片段 · 按空格观看"))
                        .font(.mac(.caption)).foregroundStyle(Color.accentColor)
                        .accessibilityIdentifier("plan.media")
                }
            }
            Spacer()
            if let drill, drill.preference != .normal {
                Image(systemName: drill.preference.icon).foregroundStyle(.secondary)
                    .help(drill.preference.title(chinese: LocalizationManager.shared.currentLanguage == .chinese))
            }
            if let drill {
                Text(tr("\(drill.durationMinutes) min", "\(drill.durationMinutes) 分钟"))
                    .font(.mac(.callout)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var detail: String? {
        if let guideStep { return guideStep }
        guard let entry = drill?.libraryEntry else { return nil }
        return "\(entry.age.rawValue) · \(entry.block.title) · \(entry.type.title)"
    }
}

/// The menu bar's Plan commands (Session menu) for the key window.
struct PlanCommands {
    var addDrills: (() -> Void)?
    var generate: (() -> Void)?
    var toggleBalance: () -> Void
}

extension FocusedValues {
    @Entry var planCommands: PlanCommands?
}

private struct PlanPlayBox: Identifiable { let ref: SessionPlayRef; var id: String { ref.key } }
