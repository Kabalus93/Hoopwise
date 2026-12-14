import SwiftUI

// What a session's kind adds to its plan (LEDGER PLN-013…016): a game prep
// prepares for a coming team game (or a typed opponent); an assessment picks
// its tests and evaluates everyone. Edits go through the plan's own change
// (the stored session, one undo step).

/// GAME PREP: pick a coming game — its keys, defense, opponent and plays show
/// here — or type an opponent with keys and notes.
struct GamePrepSection: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    let canEdit: Bool
    let change: (String, (inout SessionCurriculum) -> Void) -> Void
    @State private var newKey = ""

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var prep: GamePrep { session.curriculum.prep ?? GamePrep() }
    private var comingGames: [SessionEvent] {
        data.sessionEvents
            .filter { $0.sessionType == .game && $0.startTime > session.startTime.addingTimeInterval(-3600) && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }
            .prefix(12).map { $0 }
    }
    private var linked: SessionEvent? { prep.gameId.flatMap { id in data.sessionEvents.first { $0.id == id } } }

    var body: some View {
        Section {
            if let game = linked {
                linkedGame(game)
            } else if session.curriculum.prep != nil {
                typed
            } else {
                Text(tr("Pick a coming game — its opponent, keys and plays show here — or type an opponent.",
                        "选一场即将到来的比赛（它的对手、要点和战术会显示在这里），或者直接写对手。"))
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Label(tr("Preparing For", "赛前准备"), systemImage: "clipboard")
                Spacer()
                if canEdit {
                    Menu(prep.isEmpty ? tr("Choose Game", "选择比赛") : tr("Change", "更换")) {
                        ForEach(comingGames) { game in
                            Button("\(game.title) · \(game.startTime.formatted(.dateTime.weekday(.abbreviated).month().day()))") {
                                set { $0.gameId = game.id }
                            }
                        }
                        if !comingGames.isEmpty { Divider() }
                        Button(tr("Type an Opponent", "写一个对手")) { set { $0.gameId = nil } }
                        if session.curriculum.prep != nil {
                            Divider()
                            Button(tr("Clear", "清除"), role: .destructive) { change(tr("Clear Game Prep", "清除赛前准备")) { $0.prep = nil } }
                        }
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
        }
    }

    private func set(_ edit: (inout GamePrep) -> Void) {
        change(tr("Game Prep", "赛前准备")) { c in
            var p = c.prep ?? GamePrep()
            edit(&p)
            c.prep = p
        }
    }

    @ViewBuilder
    private func linkedGame(_ game: SessionEvent) -> some View {
        let plan = game.curriculum.gamePlan ?? GamePlan()
        VStack(alignment: .leading, spacing: 8) {
            Text(game.title).font(.mac(.title3).weight(.semibold))
            Text(game.startTime.formatted(date: .complete, time: .shortened)).foregroundStyle(.secondary)
            if !plan.keys.isEmpty {
                Text(tr("Keys to the game", "比赛要点")).font(.mac(.headline)).padding(.top, 4)
                ForEach(Array(plan.keys.enumerated()), id: \.offset) { i, key in Text("\(i + 1). \(key)") }
            }
            if let d = plan.defense {
                Text(tr("Our defense: ", "我们的防守：") + d.title(chinese: zh) + (plan.defenseNote.isEmpty ? "" : " — \(plan.defenseNote)"))
            }
            if !plan.opponentNotes.isEmpty || !plan.threats.isEmpty {
                Text(tr("The opponent", "对手")).font(.mac(.headline)).padding(.top, 4)
                if !plan.opponentNotes.isEmpty { Text(plan.opponentNotes) }
                ForEach(plan.threats, id: \.self) { t in Text("#\(t.number) \(t.note)") }
            }
            let missing = game.curriculum.plays.filter { p in !session.curriculum.plays.contains { $0.key == p.key } }
            if !game.curriculum.plays.isEmpty {
                HStack {
                    Text(tr("\(game.curriculum.plays.count) plays to run in the game", "比赛要跑 \(game.curriculum.plays.count) 个战术"))
                        .foregroundStyle(.secondary)
                    if canEdit, !missing.isEmpty {
                        Button(tr("Add Them to This Plan", "加进这节课")) {
                            change(tr("Add Plays", "添加战术")) { $0.plays.append(contentsOf: missing) }
                        }
                    }
                }
            }
            if plan.keys.isEmpty && plan.opponentNotes.isEmpty && plan.threats.isEmpty && game.curriculum.plays.isEmpty {
                Text(tr("That game's plan is still empty — write its keys and opponent on the team's Game Day.",
                        "这场比赛的计划还是空的——在球队的比赛日里写要点和对手。"))
                    .font(.mac(.callout)).foregroundStyle(.secondary)
            }
        }
        .textSelection(.enabled)
    }

    private var typed: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(tr("Opponent", "对手"), text: Binding(get: { prep.opponent }, set: { v in set { $0.opponent = v } }))
                .textFieldStyle(.roundedBorder)
                .disabled(!canEdit)
            Text(tr("Keys", "要点")).font(.mac(.headline))
            ForEach(Array(prep.keys.enumerated()), id: \.offset) { i, key in
                HStack {
                    Text("\(i + 1). \(key)")
                    Spacer()
                    if canEdit {
                        Button { set { $0.keys.remove(at: i) } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(tr("Remove \(key)", "移除\(key)"))
                    }
                }
            }
            if canEdit {
                TextField(tr("Add a key", "添加要点"), text: $newKey)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        let k = newKey.trimmingCharacters(in: .whitespaces)
                        guard !k.isEmpty else { return }
                        set { $0.keys.append(k) }
                        newKey = ""
                    }
            }
            TextField(tr("Notes", "备注"), text: Binding(get: { prep.notes }, set: { v in set { $0.notes = v } }), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...6)
                .disabled(!canEdit)
        }
    }
}

/// ASSESSMENT: tick what to test (the Guide's checks, the tracked shooting
/// drills, the coach's own tracked drills) — ticked tests go into Skills, where
/// each records results — and evaluate everyone, one athlete after another.
struct AssessmentSection: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    let canEdit: Bool
    let change: (String, (inout SessionCurriculum) -> Void) -> Void
    @State private var evaluating = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private struct Test: Identifiable { let id: UUID; let name: String; let group: String }

    private var tests: [Test] {
        let name = { (id: UUID) in data.drills.first { $0.id == id }?.localizedName }
        var out: [Test] = []
        for check in GuideCheck.allCases {
            if let n = name(check.drillId) { out.append(Test(id: check.drillId, name: n, group: tr("Phase checks", "阶段测试"))) }
        }
        for drill in ShootingDrill.allCases {
            if let n = name(drill.drillId) { out.append(Test(id: drill.drillId, name: n, group: tr("Shooting tests", "投篮测试"))) }
        }
        for drill in data.drills where drill.tracking != nil && !drill.isHiddenFromLibrary {
            out.append(Test(id: drill.id, name: drill.localizedName, group: tr("Your tracked drills", "你的追踪练习")))
        }
        return out
    }

    private var inPlan: Set<UUID> { Set(session.curriculum.skillDrillIds + session.curriculum.warmupDrillIds) }

    private var students: [Student] {
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        return data.students.filter { ids.contains($0.id) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    private var evaluatedToday: Int {
        let cal = Calendar.current
        return students.filter { s in
            data.player(for: s.id)?.skills.history.contains { cal.isDate($0.date, inSameDayAs: session.startTime) || cal.isDateInToday($0.date) } ?? false
        }.count
    }

    var body: some View {
        Section {
            let groups = tests.reduce(into: [String]()) { if !$0.contains($1.group) { $0.append($1.group) } }
            ForEach(groups, id: \.self) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group).font(.mac(.caption).weight(.semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), alignment: .leading)], alignment: .leading, spacing: 4) {
                        ForEach(tests.filter { $0.group == group }) { test in
                            Toggle(test.name, isOn: Binding(get: { inPlan.contains(test.id) }, set: { on in toggle(test.id, on: on) }))
                                .toggleStyle(.checkbox)
                                .disabled(!canEdit)
                        }
                    }
                }
            }
            HStack {
                Text(tr("\(evaluatedToday) of \(students.count) evaluated today", "今天已评估 \(evaluatedToday)/\(students.count)"))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Evaluate Everyone…", "逐个评估…")) { evaluating = true }
                    .disabled(students.isEmpty || !canEdit)
            }
        } header: {
            Label(tr("Tests", "测试"), systemImage: "checklist")
        }
        .sheet(isPresented: $evaluating) { EvaluateEveryoneSheet(students: students).environmentObject(data) }
    }

    private func toggle(_ id: UUID, on: Bool) {
        change(on ? tr("Add Test", "添加测试") : tr("Remove Test", "移除测试")) { c in
            if on {
                if !c.skillDrillIds.contains(id) { c.skillDrillIds.append(id) }
            } else {
                c.skillDrillIds.removeAll { $0 == id }
                c.warmupDrillIds.removeAll { $0 == id }
            }
        }
    }
}

/// One athlete after another with the eight ratings out (1–10, a rating not
/// touched stays unrated); Save and Next writes through saveEvaluation.
struct EvaluateEveryoneSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let students: [Student]
    @State private var index = 0
    @State private var draft = SkillsEvaluation()
    @State private var touched = Set<DrillAttribute>()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let student = students.indices.contains(index) ? students[index] : nil
        VStack(alignment: .leading, spacing: 0) {
            if let student {
                HStack(spacing: 12) {
                    AthleteAvatar(student: student, size: 44)
                    VStack(alignment: .leading) {
                        Text(student.primaryDisplayName).font(.title3.weight(.semibold))
                        Text(tr("\(index + 1) of \(students.count)", "第 \(index + 1)/\(students.count) 名")).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                Divider()
                Form {
                    ForEach(DrillAttribute.allCases) { axis in
                        LabeledContent(axis.title(chinese: zh)) {
                            HStack {
                                Slider(value: Binding(
                                    get: { Double(draft.rating(axis) ?? 5) },
                                    set: { draft.setRating(Int($0.rounded()), for: axis); touched.insert(axis) }),
                                       in: 1...10, step: 1)
                                    .frame(width: 220)
                                    .opacity(draft.rating(axis) == nil ? 0.45 : 1)
                                Text(draft.rating(axis).map(String.init) ?? "—").monospacedDigit().frame(width: 24)
                            }
                        }
                    }
                }
                .formStyle(.grouped)
            }
            Divider()
            HStack {
                Button(tr("Previous", "上一位")) { save(); load(index - 1) }.disabled(index == 0)
                Spacer()
                Button(tr("Done", "完成")) { save(); dismiss() }.keyboardShortcut(.cancelAction)
                Button(index + 1 < students.count ? tr("Save and Next", "保存并下一位") : tr("Save", "保存")) {
                    save()
                    if index + 1 < students.count { load(index + 1) } else { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 520, height: 600)
        .onAppear { load(0) }
    }

    private func load(_ i: Int) {
        guard students.indices.contains(i) else { return }
        index = i
        draft = data.player(for: students[i].id)?.skills ?? SkillsEvaluation()
        touched = []
    }

    private func save() {
        guard !touched.isEmpty, students.indices.contains(index) else { return }
        data.saveEvaluation(draft, for: students[index].id)
        touched = []
    }
}
