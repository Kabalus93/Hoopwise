import SwiftUI

// GAME DAY (LEDGER GDY-001…012): schedule or plan a game — opponent, home or
// away, tip-off, length, venue, quarters (one game · by time · by points),
// the lineup (click players to start, in click order), the rotation (planned
// subs: in, out or whoever needs a rest, when, the period and minute the live
// screen calls it), our defense, the plays to run from the playbook, keys to
// the game, the opponent and their players with who guards them; Delete this
// game. Written by GameDayDraft / saveGameDay (a `.game` session, never
// billed); Edit ▸ Undo takes it back.

struct GameDayEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let team: Team
    let editing: SessionEvent?
    @State private var draft: GameDayDraft
    @State private var confirmingDelete = false

    init(team: Team, editing: SessionEvent?) {
        self.team = team
        self.editing = editing
        _draft = State(initialValue: GameDayDraft(team: team, editing: editing))
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var coachIds: [UUID] { data.teamCoachIds(team) }
    private var people: [Student] {
        team.playerIds.compactMap { id in data.students.first { $0.id == id } } + coachIds.compactMap { data.gamePerson($0) }
    }
    private func person(_ id: UUID?) -> Student? { id.flatMap { id in people.first { $0.id == id } } }
    private var bench: [Student] { people.filter { !draft.starters.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Form { game; lineup; rotation }.formStyle(.grouped)
                Divider()
                Form { defense; plays; keys; opponent }.formStyle(.grouped)
            }
            Divider()
            HStack {
                if editing != nil {
                    Button(tr("Delete This Game…", "删除这场比赛…"), role: .destructive) { confirmingDelete = true }
                        .accessibilityIdentifier("gameDay.delete")
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(editing == nil ? tr("Schedule", "安排") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("gameDay.save")
            }
            .padding(14)
        }
        .frame(width: 1000, height: 720)
        .confirmationDialog(tr("Delete this game?", "删除这场比赛？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Game", "删除比赛"), role: .destructive) {
                if let editing, let stored = data.sessionEvents.first(where: { $0.id == editing.id }) { data.deleteSessionEvent(stored) }
                dismiss()
            }
        } message: {
            Text(tr("Its plan, games and attendance go with it. This cannot be undone.", "它的计划、比分和考勤会一起删除。无法撤销。"))
        }
    }

    // MARK: - Sections

    private var game: some View {
        Section(tr("Game", "比赛")) {
            TextField(tr("Opponent", "对手"), text: $draft.opponent).accessibilityIdentifier("gameDay.opponent")
            Picker(tr("Where", "主客场"), selection: $draft.isHome) {
                Text(tr("Home", "主场")).tag(true)
                Text(tr("Away", "客场")).tag(false)
            }
            .pickerStyle(.segmented)
            DatePicker(tr("Tip-off", "开赛"), selection: $draft.start).accessibilityIdentifier("gameDay.date")
            Picker(tr("Length", "时长"), selection: $draft.minutes) {
                ForEach(Array(Set([45, 60, 75, 90, 120, draft.minutes])).sorted(), id: \.self) { Text(tr("\($0) min", "\($0) 分钟")).tag($0) }
            }
            TextField(tr("Venue", "场馆"), text: $draft.venue)
            Picker(tr("Quarters", "节"), selection: $draft.periodsMode) {
                Text(tr("One game", "一场")).tag("")
                Text(tr("4 quarters · time", "4 节 · 计时")).tag(GamePeriods.Mode.time.rawValue)
                Text(tr("4 quarters · points", "4 节 · 计分")).tag(GamePeriods.Mode.points.rawValue)
            }
            .accessibilityIdentifier("gameDay.quarters")
            if draft.periodsMode == GamePeriods.Mode.time.rawValue {
                Stepper(tr("\(draft.quarterMinutes) min a quarter", "每节 \(draft.quarterMinutes) 分钟"), value: $draft.quarterMinutes, in: 2...20)
            } else if draft.periodsMode == GamePeriods.Mode.points.rawValue {
                Picker(tr("Each quarter to", "每节到"), selection: $draft.quarterPoints) {
                    ForEach([10, 15, 20, 25, 30, 40, 50], id: \.self) { Text(tr("\($0) points", "\($0) 分")).tag($0) }
                }
            }
        }
    }

    private var lineup: some View {
        Section {
            if people.isEmpty {
                Text(tr("Add players to the team first.", "先给球队添加队员。")).foregroundStyle(.secondary)
            }
            ForEach(people) { p in
                let order = draft.starters.firstIndex(of: p.id)
                Button {
                    if let order { draft.starters.remove(at: order) } else { draft.starters.append(p.id) }
                } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(order != nil ? Color.accentColor : Color.secondary.opacity(0.15)).frame(width: 22, height: 22)
                            if let order { Text("\(order + 1)").font(.caption.weight(.bold)).foregroundStyle(.white) }
                        }
                        AthleteAvatar(student: p, size: 22)
                        Text(p.primaryDisplayName)
                        if coachIds.contains(p.id) { Text(tr("Coach", "教练")).font(.caption2).foregroundStyle(.secondary) }
                        Spacer()
                        Text(order != nil ? tr("Starts", "首发") : tr("Bench", "替补")).font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("gameDay.player")
            }
        } header: {
            Text(tr("Lineup — click to start, in order", "阵容——按顺序点选首发"))
        }
    }

    private var rotation: some View {
        Section(tr("Rotation", "轮换")) {
            ForEach($draft.subs) { $sub in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Picker(tr("In", "上"), selection: $sub.playerIn) {
                            ForEach(bench) { p in Text(p.primaryDisplayName).tag(p.id) }
                        }
                        Picker(tr("Out", "下"), selection: $sub.playerOut) {
                            Text(tr("Whoever needs a rest", "需要休息的人")).tag(UUID?.none)
                            ForEach(draft.starters, id: \.self) { id in Text(person(id)?.primaryDisplayName ?? "—").tag(UUID?.some(id)) }
                        }
                        Button { draft.subs.removeAll { $0.id == sub.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                    HStack {
                        TextField(tr("When", "时机"), text: $sub.when)
                        Menu(tr("Presets", "常用")) {
                            ForEach(GameDayDraft.whenPresets, id: \.en) { p in Button(zh ? p.zh : p.en) { sub.when = zh ? p.zh : p.en } }
                        }
                        .fixedSize()
                        Picker(tr("Prompt", "提示"), selection: $sub.period) {
                            Text(tr("Any period", "任一节")).tag(Int?.none)
                            ForEach(1...4, id: \.self) { Text("Q\($0)").tag(Int?.some($0)) }
                        }
                        .fixedSize()
                        Picker("", selection: $sub.minute) {
                            Text(tr("No minute", "不定时")).tag(Int?.none)
                            ForEach(1...12, id: \.self) { Text(tr("min \($0)", "第 \($0) 分钟")).tag(Int?.some($0)) }
                        }
                        .labelsHidden().fixedSize()
                    }
                }
                .padding(.vertical, 3)
                .accessibilityIdentifier("gameDay.sub")
            }
            Button(tr("Add a Sub", "添加换人")) {
                if let first = bench.first { draft.subs.append(PlannedSub(playerIn: first.id)) }
            }
            .disabled(bench.isEmpty)
            .accessibilityIdentifier("gameDay.addSub")
        }
    }

    private var defense: some View {
        Section(tr("Our Defense", "我们的防守")) {
            Picker(tr("Defense", "防守"), selection: $draft.defense) {
                Text(tr("Not set", "未设定")).tag(GameDefense?.none)
                ForEach(GameDefense.allCases) { d in Text(d.title(chinese: zh)).tag(GameDefense?.some(d)) }
            }
            .accessibilityIdentifier("gameDay.defense")
            TextField("", text: $draft.defenseNote, prompt: Text(tr("How we play it", "怎么防")), axis: .vertical).labelsHidden().lineLimit(1...3)
                .accessibilityIdentifier("gameDay.defenseNote")
        }
    }

    private var plays: some View {
        Section(tr("Plays to Run", "要打的战术")) {
            let book = team.playbook
            let sections = TeamPlaybook.Kind.allCases.filter { !book[$0].plays.isEmpty }
            if sections.isEmpty {
                Text(tr("The team's playbook is empty.", "球队的战术本是空的。")).foregroundStyle(.secondary)
            }
            ForEach(sections) { kind in
                Text(kind.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(book[kind].plays, id: \.key) { ref in
                    Toggle(ref.name, isOn: Binding(get: { draft.plays.contains { $0.key == ref.key } }, set: { on in
                        if on { if !draft.plays.contains(where: { $0.key == ref.key }) { draft.plays.append(ref) } }
                        else { draft.plays.removeAll { $0.key == ref.key } }
                    }))
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("gameDay.play")
                }
            }
        }
    }

    private var keys: some View {
        Section(tr("Keys to the Game", "比赛要点")) {
            ForEach(draft.keys.indices, id: \.self) { i in
                HStack {
                    Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary)
                    TextField("", text: Binding(get: { draft.keys.indices.contains(i) ? draft.keys[i] : "" },
                                                                 set: { if draft.keys.indices.contains(i) { draft.keys[i] = $0 } }),
                              prompt: Text(tr("A key", "一个要点")))
                        .labelsHidden()
                        .onSubmit { draft.keys.append("") }
                        .accessibilityIdentifier("gameDay.key")
                    if draft.keys.count > 1 {
                        Button { draft.keys.remove(at: i) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                    }
                }
            }
            Button(tr("Add a Key", "添加要点")) { draft.keys.append("") }.accessibilityIdentifier("gameDay.addKey")
        }
    }

    private var opponent: some View {
        Section(tr("The Opponent", "对手")) {
            TextField("", text: $draft.opponentNotes, prompt: Text(tr("What we know about them", "对手情况")), axis: .vertical).labelsHidden().lineLimit(2...5)
                .accessibilityIdentifier("gameDay.opponentNotes")
            ForEach($draft.threats) { $t in
                HStack {
                    TextField("", text: $t.number, prompt: Text("#")).labelsHidden().frame(width: 44).accessibilityIdentifier("gameDay.threat.number")
                    TextField("", text: $t.note, prompt: Text(tr("Note", "备注"))).labelsHidden().accessibilityIdentifier("gameDay.threat.note")
                    Picker("", selection: $t.guardedBy) {
                        Text(tr("Guarded by…", "由谁防")).tag(UUID?.none)
                        ForEach(people) { p in Text(p.primaryDisplayName).tag(UUID?.some(p.id)) }
                    }
                    .labelsHidden().frame(width: 140)
                    Button { draft.threats.removeAll { $0.id == t.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                }
            }
            Button(tr("Add One of Their Players", "添加对方球员")) { draft.threats.append(OpponentPlayer()) }
                .accessibilityIdentifier("gameDay.addThreat")
        }
    }

    // MARK: - Save

    private func save() {
        let before = editing.flatMap { e in data.sessionEvents.first { $0.id == e.id } }
        let saved = data.saveGameDay(draft, team: team, editing: editing, people: people.map(\.id), coachIds: coachIds, chinese: zh)
        if let before {
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateSessionEvent(before) }
            undoManager?.setActionName(tr("Edit Game Plan", "编辑比赛计划"))
        } else {
            let id = saved.id
            undoManager?.registerUndo(withTarget: data) { dm in
                if let s = dm.sessionEvents.first(where: { $0.id == id }) { dm.deleteSessionEvent(s) }
            }
            undoManager?.setActionName(tr("Schedule Game", "安排比赛"))
        }
        dismiss()
    }
}
