import SwiftUI
import SwiftData

// A PLAY FOR A TEAM (LEDGER TEM-045…057): the play's step player with the
// team on the court (Numbers | Players, follow one role: their lines orange,
// the rest grey), Edit Play (the editor window on the step on screen), Open
// Play, Export Sheet (the team's, or the followed player's); then the
// NUMBERED ROLES — Break it down (the numbers of the play's first step, else
// 1–5), each role's standard, skills, drills and who plays it (RoleEditor).

struct PlayBreakdownPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var library: [JournalPlay]
    let teamId: UUID
    let ref: SessionPlayRef

    @State private var index = 0
    @State private var playing = false
    @State private var cast: TeamPlayCast?
    @State private var showsPeople = false
    @State private var focus: Int?
    @State private var editingRole: Int?
    @State private var exporting = false

    private var team: Team? { data.teams.first { $0.id == teamId } }
    private var play: JournalPlay? { library.first { $0.isNamed(by: ref) } }
    private var breakdown: PlayBreakdown? { team?.playbook.breakdowns[ref.key] }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                stage.frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                roles.frame(width: 360)
            }
            Divider()
            HStack {
                if let team { TeamBadge(team: team, size: 22); Text(team.name).foregroundStyle(.secondary) }
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 1080, height: 760)
        .onAppear(perform: loadCast)
        .onChange(of: breakdown) { _, _ in loadCast() }
        .sheet(item: Binding(get: { editingRole.map(RoleTarget.init) }, set: { editingRole = $0?.number })) { t in
            RoleEditor(teamId: teamId, ref: ref, number: t.number)
        }
        .sheet(isPresented: $exporting) {
            if let play { PlaySheetExport(play: play, teamId: teamId, initialFocus: focus) }
        }
    }

    private struct RoleTarget: Identifiable { let number: Int; var id: Int { number } }

    private func loadCast() {
        cast = data.teamPlayCast(teamId: teamId, ref: ref)
        showsPeople = (cast?.hasPeople ?? false) && TeamPlayCast.showsPeople(team: teamId)
        if let f = focus, cast?.seats.contains(where: { $0.number == f }) != true { focus = nil }
    }

    // MARK: - The play

    @ViewBuilder
    private var stage: some View {
        if let play, let part = play.conceptPart, !part.sortedSteps.isEmpty {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Text(play.name).font(.mac(.title2))
                    Spacer()
                    if cast?.hasPeople == true {
                        Picker("", selection: Binding(get: { showsPeople }, set: { showsPeople = $0; TeamPlayCast.setShowsPeople($0, team: teamId) })) {
                            Text(tr("Numbers", "号码")).tag(false)
                            Text(tr("Players", "队员")).tag(true)
                        }
                        .pickerStyle(.segmented).fixedSize()
                        .accessibilityIdentifier("team.play.people")
                    }
                    Menu {
                        Button(tr("Nobody", "不跟随")) { focus = nil }
                        Divider()
                        ForEach(cast?.seats ?? []) { seat in
                            Button("\(seat.number)" + (cast?.person(for: seat.number).map { " · " + $0.name } ?? "")) { focus = seat.number }
                        }
                        // Several on one role: who is on the court for it.
                        let shared = (cast?.seats ?? []).filter { $0.people.count > 1 }
                        if !shared.isEmpty {
                            Divider()
                            ForEach(shared) { seat in
                                Picker(tr("Who's on at \(seat.number)", "\(seat.number) 号位谁上场"), selection: Binding(
                                    get: { cast?.person(for: seat.number)?.id },
                                    set: { id in
                                        guard var c = cast, let id else { return }
                                        c.lineup[seat.number] = id
                                        TeamPlayCast.storeLineup(c.lineup, team: c.teamId, play: c.playKey)
                                        cast = c
                                    })) {
                                    ForEach(seat.people) { Text($0.name).tag(Optional($0.id)) }
                                }
                                .accessibilityIdentifier("teamPlay.follow.\(seat.number)")
                            }
                        }
                    } label: {
                        Label(focus.map { tr("Following \($0)", "跟随 \($0)") } ?? tr("Follow a Role", "跟随号位"), systemImage: "scope")
                    }
                    .fixedSize()
                    .accessibilityIdentifier("team.play.follow")
                }
                PlayPlayer(steps: part.sortedSteps.map(PlayPlayer.Step.init), court: play.court, index: $index,
                           autoplay: false, playing: $playing)
                    .environment(\.playBubbles, showsPeople ? (cast?.bubbles() ?? [:]) : [:])
                    .environment(\.playFocus, focus)
                HStack {
                    Button(tr("Edit Play", "编辑战术")) {
                        openWindow(id: PlayEditorWindow.id, value: PlayEditorTarget(play: play.planRef.key, part: 0, step: index))
                    }
                    .accessibilityIdentifier("team.play.edit")
                    Button(tr("Export Sheet…", "导出战术单…")) { exporting = true }
                        .accessibilityIdentifier("team.play.export")
                    Spacer()
                }
            }
            .padding(18)
        } else {
            ContentUnavailableView(tr("Not in the Library", "不在战术库中"), systemImage: "sportscourt",
                                   description: Text(tr("This play is no longer in the library.", "这个战术已不在战术库中。")))
        }
    }

    // MARK: - Roles

    private var roles: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let breakdown, !breakdown.roles.isEmpty {
                    Text(tr("Roles", "号位")).font(.mac(.title3))
                    Text(tr("What each role needs — skills, drills, a standard — and who plays it.",
                            "每个号位需要的技术、练习和标准，以及谁来打。")).font(.caption).foregroundStyle(.secondary)
                    ForEach(breakdown.roles) { role in
                        Button { editingRole = role.number } label: { roleCard(role) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("breakdown.role.\(role.number)")
                    }
                } else {
                    Text(tr("Break This Play Down", "拆解这个战术")).font(.mac(.title3))
                    Text(tr("For each numbered role, choose the skills it needs, the drills that build them and a standard — then say who plays it. Each player's workout builds itself.",
                            "为战术里的每个号位写下需要的技术、对应的练习和标准，再分配给队员。每个人的个人训练会自动生成。"))
                        .foregroundStyle(.secondary)
                    Button(tr("Break It Down", "开始拆解"), action: start)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("breakdown.start")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func roleCard(_ role: PlayBreakdown.Role) -> some View {
        let players = role.playerIds.compactMap { data.gamePerson($0) }
        let drills = role.drillIds.compactMap { id in data.drills.first { $0.id == id }?.localizedName }
        return HStack(alignment: .top, spacing: 12) {
            Text("\(role.number)").font(.title2.weight(.heavy)).monospacedDigit().foregroundStyle(.white)
                .frame(width: 40, height: 40).background(Color.accentColor.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(role.standard.isEmpty ? tr("No standard yet", "还没有标准") : role.standard)
                    .font(.headline).foregroundStyle(role.standard.isEmpty ? .secondary : .primary)
                if !role.skills.isEmpty {
                    Text(role.skills.compactMap { ActivityType(rawValue: $0)?.title }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
                if !drills.isEmpty {
                    Text(tr("Drills: ", "练习：") + drills.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 4) {
                    if players.isEmpty {
                        Text(tr("Nobody yet", "还没有人")).font(.caption).foregroundStyle(.orange)
                    }
                    ForEach(players) { p in AthleteAvatar(student: p, size: 22).help(p.primaryDisplayName) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(focus == role.number ? PlayFocusStyle.color.opacity(0.12) : Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }

    private func start() {
        guard let before = team else { return }
        TeamStore.update(teamId, in: data) { $0.playbook.breakdowns[ref.key] = PlayBreakdown.starting(play: play, ref: ref) }
        undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
        undoManager?.setActionName(tr("Break It Down", "开始拆解"))
    }
}

// MARK: - A role

struct RoleEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let teamId: UUID
    let ref: SessionPlayRef
    let number: Int
    @State private var role: PlayBreakdown.Role
    @State private var picking = false

    init(teamId: UUID, ref: SessionPlayRef, number: Int) {
        self.teamId = teamId
        self.ref = ref
        self.number = number
        _role = State(initialValue: PlayBreakdown.Role(number: number))
    }

    private var team: Team? { data.teams.first { $0.id == teamId } }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(tr("Role \(number) · \(ref.name)", "\(number) 号位 · \(ref.name)")) {
                    TextField(tr("The standard, in one line", "一句话写下标准"), text: $role.standard, axis: .vertical)
                        .lineLimit(1...3)
                        .accessibilityIdentifier("role.standard")
                }
                Section(tr("Skills It Needs", "需要的技术")) {
                    FlowChips(ActivityType.skills.map(\.rawValue), selected: Set(role.skills)) { raw in
                        if let i = role.skills.firstIndex(of: raw) { role.skills.remove(at: i) } else { role.skills.append(raw) }
                    } label: { raw in ActivityType(rawValue: raw)?.title ?? raw }
                }
                Section {
                    ForEach(role.drillIds, id: \.self) { id in
                        HStack {
                            Text(data.drills.first { $0.id == id }?.localizedName ?? tr("A drill since deleted", "已删除的训练"))
                            Spacer()
                            Button { role.drillIds.removeAll { $0 == id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                        }
                    }
                    Button(tr("Add Drills…", "添加练习…")) { picking = true }.accessibilityIdentifier("role.addDrills")
                } header: {
                    Text(tr("Drills", "练习"))
                }
                Section(tr("Who Plays It", "谁来打")) {
                    if let team {
                        ForEach(TeamRoster(team: team, dataManager: data).everyone(data)) { p in
                            Toggle(isOn: Binding(get: { role.playerIds.contains(p.id) }, set: { on in
                                if on { role.playerIds.append(p.id) } else { role.playerIds.removeAll { $0 == p.id } }
                            })) {
                                HStack { AthleteAvatar(student: p, size: 20); Text(p.primaryDisplayName) }
                            }
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("role.player")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存"), action: save).keyboardShortcut(.defaultAction).accessibilityIdentifier("role.save")
            }
            .padding(14)
        }
        .frame(width: 560, height: 680)
        .onAppear {
            if let stored = team?.playbook.breakdowns[ref.key]?.roles.first(where: { $0.number == number }) { role = stored }
        }
        .sheet(isPresented: $picking) {
            SkillDrillPicker(skills: role.skills, selected: role.drillIds) { role.drillIds = $0 }
        }
    }

    private func save() {
        guard let before = team else { return }
        let role = role
        TeamStore.update(teamId, in: data) { t in
            var book = t.playbook
            book.breakdowns[ref.key] = (book.breakdowns[ref.key] ?? PlayBreakdown(playName: ref.name)).setting(role)
            t.playbook = book
        }
        undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
        undoManager?.setActionName(tr("Edit Role", "编辑号位"))
        dismiss()
    }
}

/// Library drills of the chosen skills (every age) and the coach's own;
/// search across all; tick several.
struct SkillDrillPicker: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let skills: [String]
    let onDone: ([UUID]) -> Void
    @State private var chosen: [UUID]
    @State private var query = ""

    init(skills: [String], selected: [UUID], onDone: @escaping ([UUID]) -> Void) {
        self.skills = skills
        self.onDone = onDone
        _chosen = State(initialValue: selected)
    }

    private var shown: [DrillItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return data.drills.filter { d in
            guard !d.isHiddenFromLibrary else { return false }
            if !q.isEmpty { return DrillFinder.typedMatch(q, in: [d.name, d.localizedName, d.description] + d.instructions) }
            if !d.isLibraryDrill { return true }
            return skills.isEmpty || skills.contains { d.tags.contains("type:\($0)") }
        }
        .sorted { ($0.isLibraryDrill ? 1 : 0, $0.localizedName) < ($1.isLibraryDrill ? 1 : 0, $1.localizedName) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField(tr("Search all drills", "搜索全部训练"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List(shown.prefix(300)) { d in
                Toggle(isOn: Binding(get: { chosen.contains(d.id) }, set: { on in
                    if on { chosen.append(d.id) } else { chosen.removeAll { $0 == d.id } }
                })) { DrillRow(drill: d) }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("drillPick.row")
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Text(tr("\(chosen.count) chosen", "已选 \(chosen.count) 个")).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Done", "完成")) { onDone(chosen); dismiss() }.keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("drillPick.done")
            }
            .padding(14)
        }
        .frame(width: 520, height: 600)
    }
}

/// Toggle chips that wrap.
struct FlowChips: View {
    let items: [String]
    let selected: Set<String>
    let toggle: (String) -> Void
    let label: (String) -> String

    init(_ items: [String], selected: Set<String>, toggle: @escaping (String) -> Void, label: @escaping (String) -> String) {
        self.items = items
        self.selected = selected
        self.toggle = toggle
        self.label = label
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                Button { toggle(item) } label: {
                    Text(label(item)).lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(selected.contains(item) ? Color.accentColor : Color.secondary.opacity(0.12), in: Capsule())
                        .foregroundStyle(selected.contains(item) ? Color.white : .primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
