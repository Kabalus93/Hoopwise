import SwiftUI

// MARK: - What a kind of session does on its Plan tab (4 Dec 2026, Luther:
// "most of them seem to be doing the same thing. make it mean something").
// GAME PREP: the game it prepares for. ASSESSMENT: the tests, then evaluate
// everyone. (Scrimmage and Recovery shape the plan itself — TypeShape in
// DrillPlanGenerator — and the tabs.)

// MARK: Game prep

struct GamePrepCard: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var session: SessionEvent
    let canEdit: Bool
    let onChange: () -> Void

    @State private var newKey = ""
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var prep: GamePrep { session.curriculum.prep ?? GamePrep() }

    /// Team games still to come, soonest first.
    private var comingGames: [SessionEvent] {
        dataManager.sessionEvents
            .filter { $0.sessionType == .game && $0.startTime > session.startTime.addingTimeInterval(-3600)
                && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }
            .prefix(12).map { $0 }
    }

    private var linkedGame: SessionEvent? {
        prep.gameId.flatMap { id in dataManager.sessionEvents.first { $0.id == id } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(zh ? "赛前准备" : "PREPARING FOR", systemImage: "clipboard")
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                if canEdit { gameMenu }
            }
            if let game = linkedGame {
                linked(game)
            } else if !prep.opponent.isEmpty || prep.gameId == nil && session.curriculum.prep != nil {
                typed
            } else {
                Text(zh ? "选一场即将到来的比赛（它的对手、要点和战术会显示在这里），或者直接写对手。"
                        : "Pick a coming game — its opponent, keys and plays show here — or type an opponent.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.gamePrep")
    }

    private var gameMenu: some View {
        Menu {
            ForEach(comingGames) { game in
                Button("\(game.title) · \(game.startTime.formatted(.dateTime.weekday(.abbreviated).month().day()))") {
                    set { $0.gameId = game.id }
                }
            }
            Button(zh ? "写一个对手" : "Type an opponent") {
                set { $0.gameId = nil; if $0.opponent.isEmpty { $0.opponent = " " } }
            }
            if session.curriculum.prep != nil {
                Button(zh ? "清除" : "Clear", role: .destructive) { session.curriculum.prep = nil; onChange() }
            }
        } label: {
            Text(prep.isEmpty ? (zh ? "选择比赛" : "Choose game") : (zh ? "更换" : "Change"))
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityIdentifier("gamePrep.choose")
    }

    private func set(_ change: (inout GamePrep) -> Void) {
        var p = prep
        change(&p)
        session.curriculum.prep = p
        onChange()
    }

    // A team's game on the calendar: what its plan says.
    @ViewBuilder private func linked(_ game: SessionEvent) -> some View {
        let plan = game.curriculum.gamePlan ?? GamePlan()
        VStack(alignment: .leading, spacing: 10) {
            Text(game.title).font(.title3.weight(.bold))
            Text(game.startTime.formatted(date: .complete, time: .shortened))
                .font(.subheadline).foregroundStyle(.secondary)
            if !plan.keys.isEmpty {
                section(zh ? "比赛要点" : "Keys to the game") {
                    ForEach(Array(plan.keys.enumerated()), id: \.offset) { i, key in
                        Text("\(i + 1). \(key)").font(.subheadline)
                    }
                }
            }
            if let d = plan.defense {
                section(zh ? "我们的防守" : "Our defense") {
                    Text(d.title(chinese: zh) + (plan.defenseNote.isEmpty ? "" : " — \(plan.defenseNote)")).font(.subheadline)
                }
            }
            if !plan.opponentNotes.isEmpty || !plan.threats.isEmpty {
                section(zh ? "对手" : "The opponent") {
                    if !plan.opponentNotes.isEmpty { Text(plan.opponentNotes).font(.subheadline) }
                    ForEach(plan.threats, id: \.self) { t in
                        Text("#\(t.number) \(t.note)").font(.subheadline)
                    }
                }
            }
            let missing = game.curriculum.plays.filter { p in !session.curriculum.plays.contains { $0.key == p.key } }
            if !game.curriculum.plays.isEmpty {
                HStack {
                    Text(zh ? "比赛要跑 \(game.curriculum.plays.count) 个战术" : "\(game.curriculum.plays.count) plays to run in the game")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if canEdit, !missing.isEmpty {
                        Button(zh ? "加进这节课" : "Add them to this plan") {
                            session.curriculum.plays.append(contentsOf: missing)
                            onChange()
                        }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("gamePrep.addPlays")
                    }
                }
            }
            if plan.keys.isEmpty && plan.opponentNotes.isEmpty && plan.threats.isEmpty && game.curriculum.plays.isEmpty {
                Text(zh ? "这场比赛的计划还是空的——在球队的比赛日里写要点和对手。" : "That game's plan is still empty — write its keys and opponent on the team's Game Day.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // An opponent typed in, with the coach's own keys and notes.
    private var typed: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(zh ? "对手" : "Opponent", text: Binding(
                get: { prep.opponent.trimmingCharacters(in: .whitespaces) },
                set: { v in set { $0.opponent = v } }))
                .font(.title3.weight(.bold))
                .disabled(!canEdit)
                .accessibilityIdentifier("gamePrep.opponent")
            section(zh ? "比赛要点" : "Keys to the game") {
                ForEach(Array(prep.keys.enumerated()), id: \.offset) { i, key in
                    HStack {
                        Text("\(i + 1). \(key)").font(.subheadline)
                        Spacer()
                        if canEdit {
                            Button { set { $0.keys.remove(at: i) } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                        }
                    }
                }
                if canEdit {
                    TextField(zh ? "加一个要点" : "Add a key", text: $newKey)
                        .font(.subheadline)
                        .onSubmit {
                            let k = newKey.trimmingCharacters(in: .whitespaces)
                            guard !k.isEmpty else { return }
                            set { $0.keys.append(k) }
                            newKey = ""
                        }
                }
            }
            section(zh ? "对手笔记" : "About them") {
                TextField(zh ? "他们怎么打" : "How they play", text: Binding(
                    get: { prep.notes }, set: { v in set { $0.notes = v } }), axis: .vertical)
                    .font(.subheadline).lineLimit(2...6).disabled(!canEdit)
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            content()
        }
    }
}

// MARK: Assessment

struct AssessmentCard: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var session: SessionEvent
    let canEdit: Bool
    let students: [Student]
    let onChange: () -> Void

    @State private var evaluating = false
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private struct Test: Identifiable { let id: UUID; let name: String; let group: String }

    /// Every test the app knows: the Guide's checks, the tracked shooting
    /// drills, the coach's own tracked drills.
    private var tests: [Test] {
        let name = { (id: UUID) in dataManager.drills.first { $0.id == id }?.localizedName }
        var out: [Test] = []
        for check in GuideCheck.allCases {
            if let n = name(check.drillId) { out.append(Test(id: check.drillId, name: n, group: zh ? "阶段测试" : "Phase checks")) }
        }
        for drill in ShootingDrill.allCases {
            if let n = name(drill.drillId) { out.append(Test(id: drill.drillId, name: n, group: zh ? "投篮测试" : "Shooting tests")) }
        }
        for drill in dataManager.drills where drill.tracking != nil && !drill.isHiddenFromLibrary {
            out.append(Test(id: drill.id, name: drill.localizedName, group: zh ? "你的追踪练习" : "Your tracked drills"))
        }
        return out
    }

    private var inPlan: Set<UUID> { Set(session.curriculum.skillDrillIds + session.curriculum.warmupDrillIds) }

    private var evaluatedToday: Int {
        let cal = Calendar.current
        return students.filter { s in
            dataManager.player(for: s.id)?.skills.history.contains { cal.isDate($0.date, inSameDayAs: session.startTime) || cal.isDateInToday($0.date) } ?? false
        }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(zh ? "测试" : "TESTS", systemImage: "checklist")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Text(zh ? "勾选今天要测的项目，它们会放进技能部分；结果在计划里的每个测试行记录。"
                    : "Tick what to test today — it goes into Skills, and each test's row records the results.")
                .font(.footnote).foregroundStyle(.secondary)
            let groups = Array(NSOrderedSet(array: tests.map(\.group))).compactMap { $0 as? String }
            ForEach(groups, id: \.self) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(tests.filter { $0.group == group }) { test in
                            let on = inPlan.contains(test.id)
                            Button { toggle(test.id) } label: {
                                Label(test.name, systemImage: on ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(on ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill)))
                                    .foregroundStyle(on ? Color.accentColor : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .disabled(!canEdit)
                            .accessibilityIdentifier("assessment.test")
                        }
                    }
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(zh ? "逐个评估" : "Evaluate everyone").font(.subheadline.weight(.semibold))
                    Text(zh ? "今天已评估 \(evaluatedToday) / \(students.count)" : "\(evaluatedToday) of \(students.count) evaluated today")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(zh ? "开始" : "Start") { evaluating = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(students.isEmpty || !canEdit)
                    .accessibilityIdentifier("assessment.evaluate")
            }
        }
        .padding(16)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.assessment")
        .sheet(isPresented: $evaluating) {
            EvaluateEveryoneSheet(students: students)
                .environmentObject(dataManager)
                .presentationSizing(.page)
        }
    }

    private func toggle(_ id: UUID) {
        if inPlan.contains(id) {
            session.curriculum.skillDrillIds.removeAll { $0 == id }
            session.curriculum.warmupDrillIds.removeAll { $0 == id }
        } else {
            session.curriculum.skillDrillIds.append(id)
        }
        onChange()
    }
}

/// The roster one athlete after another, each with the eight sliders out.
/// Each page saves on its own Save (one evaluation, its history kept).
struct EvaluateEveryoneSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let students: [Student]
    @State private var index = 0
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                if students.indices.contains(index) {
                    let student = students[index]
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            StudentAvatarView(student: student, size: 48)
                            VStack(alignment: .leading) {
                                Text(student.primaryDisplayName).font(.title3.weight(.bold))
                                Text(zh ? "第 \(index + 1) / \(students.count) 位" : "\(index + 1) of \(students.count)")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        AthleteSkillsEvaluationCard(student: student, startsEditing: true)
                            .id(student.id)
                    }
                    .padding(16)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(zh ? "逐个评估" : "Evaluate everyone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(zh ? "完成" : "Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { index -= 1 } label: { Label(zh ? "上一位" : "Previous", systemImage: "chevron.left") }
                        .disabled(index == 0)
                    Spacer()
                    Button { index += 1 } label: {
                        Label(zh ? "下一位" : "Next", systemImage: "chevron.right").labelStyle(.titleAndIcon)
                    }
                    .disabled(index >= students.count - 1)
                    .accessibilityIdentifier("evaluate.next")
                }
            }
        }
    }
}
