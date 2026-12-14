import SwiftUI

// A TEAM'S SESSIONS ON THE MAC (LEDGER GDY-014…019, TEM-073…075): the plan of a
// Game Day opens on the game — opponent and score, the keys, the lineup and
// rotation (who starts, the bench, the planned subs, who is not here), our
// defense, the opponent and their players with who guards each — with Edit
// Game… (the team's Game Day editor), Game Sheet… and the team; a team
// practice opens on what the team is working on — its focus plays, the skills
// they need, who does what — and builds the plan from them (Rebuild asks).

extension EnvironmentValues {
    /// Opens a team's page in this window (nil where there is no window to go to).
    @Entry var openTeam: ((UUID) -> Void)? = nil
}

private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// A person on a team: an athlete, or a coach playing with them.
@MainActor
private func personName(_ id: UUID, _ data: DataManager) -> String {
    data.students.first { $0.id == id }?.primaryDisplayName
        ?? data.staffCoaches.first { $0.id == id }?.name
        ?? tr("Someone", "某人")
}

// MARK: - Game Day

struct GameDaySection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openTeam) private var openTeam
    let session: SessionEvent
    let canEdit: Bool
    @State private var editing = false
    @State private var sheet: ContractDocument?

    private var team: Team? { session.curriculum.teamId.flatMap { id in data.teams.first { $0.id == id } } }
    private var plan: GamePlan { session.curriculum.gamePlan ?? GamePlan() }
    private var rollCallStarted: Bool {
        !(session.actualAttendeeIds.isEmpty && session.excusedAbsences.isEmpty && session.unexcusedAbsences.isEmpty)
    }

    var body: some View {
        Section {
            if let team {
                header(team)
                if !plan.keys.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("KEYS", "要点")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        ForEach(Array(plan.keys.enumerated()), id: \.offset) { i, key in
                            Text("\(i + 1). \(key)").font(.mac(.title3))
                        }
                    }
                    .padding(.vertical, 4)
                }
                HStack(alignment: .top, spacing: 24) {
                    lineup(team).frame(maxWidth: .infinity, alignment: .leading)
                    opponent.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 4)
            } else {
                Text(tr("This game's team is no longer here.", "这场比赛的球队已不在。")).foregroundStyle(.secondary)
            }
        } header: {
            Label(tr("Game Day", "比赛日"), systemImage: "flag.checkered")
        }
        .sheet(isPresented: $editing) {
            if let team { GameDayEditor(team: team, editing: session) }
        }
        .sheet(item: $sheet) { ContractDocumentSheet(document: $0) }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_GAME_SHEET"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { openSheet() }
            }
        }
        #endif
        .accessibilityIdentifier("game.plan")
    }

    private func header(_ team: Team) -> some View {
        HStack(spacing: 12) {
            TeamBadge(team: team, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title(team: team.name, chinese: zh)).font(.mac(.title3))
                Text([GameDay.score(of: session)?.text(chinese: zh), plan.defense.map { tr("We play ", "我们打") + $0.title(chinese: zh) }]
                        .compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if !plan.defenseNote.isEmpty { Text(plan.defenseNote).font(.mac(.callout)).foregroundStyle(.secondary) }
            }
            Spacer()
            if canEdit {
                Button(tr("Edit Game…", "编辑比赛…")) { editing = true }.accessibilityIdentifier("game.edit")
            }
            Button(tr("Game Sheet…", "比赛单…")) { openSheet() }.accessibilityIdentifier("gameDay.sheet")
            if let openTeam {
                Button(tr("Team", "球队")) { openTeam(team.id) }.accessibilityIdentifier("session.openTeam")
            }
        }
    }

    private func lineup(_ team: Team) -> some View {
        let roster = team.playerIds
        let starters = plan.starters.filter { roster.contains($0) }
        let bench = roster.filter { !starters.contains($0) }
        let subs = plan.validSubs(roster: roster)
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("LINEUP AND ROTATION", "首发与轮换")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if starters.isEmpty {
                Text(tr("No starters chosen yet — Edit Game… to pick them.", "还没有选首发——在“编辑比赛…”中选择。")).foregroundStyle(.secondary)
            }
            ForEach(Array(starters.enumerated()), id: \.element) { i, id in
                HStack {
                    Text("\(i + 1)").font(.caption.weight(.bold).monospacedDigit()).frame(width: 18)
                    Text(personName(id, data))
                    if rollCallStarted && !session.actualAttendeeIds.contains(id) {
                        Text(tr("Not here", "未到")).font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            if !bench.isEmpty {
                Text(tr("Bench: ", "替补：") + bench.map { personName($0, data) }.joined(separator: ", "))
                    .font(.mac(.callout)).foregroundStyle(.secondary)
            }
            if !subs.isEmpty {
                Text(tr("PLANNED SUBS", "计划换人")).font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 4)
                ForEach(subs) { sub in
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left.arrow.right").foregroundStyle(.secondary)
                        Text(personName(sub.playerIn, data) + (sub.playerOut.map { tr(" for ", " 换 ") + personName($0, data) } ?? tr(" for whoever needs a rest", " 换下需要休息的人")))
                        if !sub.whenLine.isEmpty { Text("· " + sub.whenLine).foregroundStyle(.secondary) }
                    }
                    .accessibilityIdentifier("game.sub")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game.lineup")
    }

    private var opponent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("THE OPPONENT", "对手")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if plan.opponentNotes.isEmpty && plan.threats.isEmpty {
                Text(tr("Nothing written about them yet.", "还没有关于对手的记录。")).foregroundStyle(.secondary)
            }
            if !plan.opponentNotes.isEmpty { Text(plan.opponentNotes).fixedSize(horizontal: false, vertical: true) }
            ForEach(plan.threats) { threat in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(threat.label).fontWeight(.semibold)
                    if !threat.note.isEmpty { Text(threat.note).foregroundStyle(.secondary) }
                    if let g = threat.guardedBy { Text("· " + tr("guarded by ", "防守：") + personName(g, data)).foregroundStyle(.secondary) }
                }
                .accessibilityIdentifier("game.threat")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game.opponent")
    }

    private func openSheet() {
        let facts = GameSheetFacts.make(session: session, dataManager: data, chinese: AreaLanguage.isChinese(.exports))
        let stem = "Game sheet " + session.startTime.formatted(.iso8601.year().month().day())
        if let url = ExportFiles.write(GameSheetDocument.pdf(facts), name: stem + ".pdf") {
            sheet = ContractDocument(url: url, title: tr("Game Sheet", "比赛单"))
        }
    }
}

// MARK: - Team practice

struct TeamPracticeSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openTeam) private var openTeam
    let session: SessionEvent
    let canEdit: Bool
    let change: (String, (inout SessionCurriculum) -> Void) -> Void
    @State private var confirmingRebuild = false

    private var team: Team? { session.curriculum.teamId.flatMap { id in data.teams.first { $0.id == id } } }
    private var expected: [UUID] {
        var ids = AttendanceMath.expectedIds(of: session, programs: data.programs)
        for id in session.curriculum.coachIds where !ids.contains(id) { ids.append(id) }
        if ids.isEmpty, let team { ids = team.playerIds }
        return ids
    }

    var body: some View {
        Section {
            if let team {
                let book = team.playbook
                let plays = book.focusPlays
                HStack(spacing: 12) {
                    TeamBadge(team: team, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(team.name).font(.mac(.title3))
                        Text(plays.isEmpty ? tr("No focus plays yet", "还没有当前重点")
                                           : tr("Working on: ", "正在练：") + plays.map(\.name).joined(separator: " · "))
                            .foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    if canEdit && !plays.isEmpty {
                        Button(planIsEmpty ? tr("Build Plan from the Team", "按球队生成计划") : tr("Rebuild from the Team…", "按球队重新生成…")) {
                            if planIsEmpty { build(book, plays) } else { confirmingRebuild = true }
                        }
                        .accessibilityIdentifier("session.buildFromTeam")
                    }
                    if let openTeam {
                        Button(tr("Team", "球队")) { openTeam(team.id) }.accessibilityIdentifier("session.openTeam")
                    }
                }
                if plays.isEmpty {
                    Text(tr("Pick the plays practice works on in the team page and the plan builds from them.",
                            "在球队页面选出要练的战术，计划就能从中生成。")).foregroundStyle(.secondary)
                } else {
                    let skills = book.skills(in: plays).compactMap { ActivityType(rawValue: $0)?.title }
                    if !skills.isEmpty {
                        Text(tr("Skills: ", "技术：") + skills.joined(separator: " · ")).foregroundStyle(.secondary)
                    }
                    whoDoesWhat(book, plays)
                }
            }
        } header: {
            Label(tr("Team Practice", "球队训练"), systemImage: "tshirt")
        }
        .confirmationDialog(tr("Rebuild the plan?", "重新生成计划？"), isPresented: $confirmingRebuild, titleVisibility: .visible) {
            Button(tr("Rebuild", "重新生成")) { if let team { build(team.playbook, team.playbook.focusPlays) } }
        } message: {
            Text(tr("Warm-up and Skills are replaced with the focus plays' drills; plays already in the plan stay. Edit ▸ Undo takes it back.",
                    "热身和技能会换成球队重点的练习；已添加的战术保留。可以用“编辑 ▸ 撤销”恢复。"))
        }
        .accessibilityIdentifier("session.teamPlan")
    }

    private var planIsEmpty: Bool { session.curriculum.warmupDrillIds.isEmpty && session.curriculum.skillDrillIds.isEmpty }

    @ViewBuilder
    private func whoDoesWhat(_ book: TeamPlaybook, _ plays: [SessionPlayRef]) -> some View {
        let with = expected.filter { !book.parts(of: $0, in: plays).isEmpty }
        let without = expected.filter { book.parts(of: $0, in: plays).isEmpty }
        if !with.isEmpty {
            Text(tr("WHO DOES WHAT", "谁做什么")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(with, id: \.self) { id in
                    let parts = book.parts(of: id, in: plays)
                    HStack(spacing: 6) {
                        ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                            Text("\(part.role.number)").font(.caption.weight(.heavy).monospacedDigit()).foregroundStyle(.white)
                                .frame(width: 18, height: 18).background(Color.accentColor, in: Circle())
                        }
                        Text(personName(id, data)).fontWeight(.semibold).lineLimit(1)
                        Text(parts.map { line($0, single: plays.count == 1) }.joined(separator: " · ")).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("session.teamPart")
                }
            }
        }
        if !without.isEmpty {
            Text(tr("No role in these plays: ", "这些战术里没有号位：") + without.map { personName($0, data) }.joined(separator: ", "))
                .font(.mac(.caption)).foregroundStyle(.tertiary)
        }
    }

    private func line(_ part: TeamPlaybook.Part, single: Bool) -> String {
        let standard = part.role.standard
        if single { return standard.isEmpty ? tr("Role \(part.role.number)", "\(part.role.number) 号位") : standard }
        return standard.isEmpty ? part.playName : "\(part.playName) — \(standard)"
    }

    private func build(_ book: TeamPlaybook, _ plays: [SessionPlayRef]) {
        let minutes = max(30, Int(session.endTime.timeIntervalSince(session.startTime) / 60))
        let drills = data.drills
        change(tr("Build Plan from the Team", "按球队生成计划")) { c in
            c = book.practicePlan(plays: plays, drills: drills, durationMinutes: minutes, keeping: c)
        }
    }
}
