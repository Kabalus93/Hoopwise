import SwiftUI

// TEAMS (SPEC.md §4.7; LEDGER TEM-001…016): a shelf of team tiles — badge,
// colour, the roster as faces, the next game or practice, the focus plays and
// the playbook's sections — then the team: hero, Focus now, Playbook shelves,
// Standards, the Roster table, Game Day, Practices, Media (TeamDetail). File ▸
// New Team; the team's ⋯ has Pin to Home, Edit Team, Delete Team.

struct TeamsPage: View {
    @EnvironmentObject private var data: DataManager
    let model: WindowModel
    @SceneStorage("teams.selected") private var selectedRaw = ""
    @State private var creating = false
    @State private var query = ""

    private var selected: UUID? { UUID(uuidString: selectedRaw).flatMap { id in data.teams.contains { $0.id == id } ? id : nil } }
    private var teams: [Team] {
        data.scoped.teams
            .filter { query.isEmpty || SearchText.matches($0.name, query) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Group {
            if let id = selected {
                TeamDetail(teamId: id, model: model, onDeleted: { selectedRaw = "" }).id(id)
            } else if data.scoped.teams.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Teams", "还没有球队"), systemImage: "person.3.sequence")
                } description: {
                    Text(tr("A team holds its roster, its playbook broken down into roles, its practices and its games.",
                            "球队包含队员、拆解到号位的战术本、球队训练和比赛。"))
                } actions: {
                    Button(tr("New Team", "新建球队")) { creating = true }.accessibilityIdentifier("teams.new.empty")
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 360), spacing: 18)], spacing: 18) {
                        ForEach(teams) { team in
                            Button { selectedRaw = team.id.uuidString } label: { TeamTile(team: team) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("teams.row")
                        }
                    }
                    .padding(22)
                }
                .accessibilityIdentifier("teams.grid")
            }
        }
        .navigationTitle(selected.flatMap { id in data.teams.first { $0.id == id }?.name } ?? tr("Teams", "球队"))
        .navigationSubtitle(selected == nil ? tr(plural(data.scoped.teams.count, "team"), "\(data.scoped.teams.count) 支球队") : "")
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search teams", "搜索球队")))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if selected != nil {
                    Button { selectedRaw = "" } label: { Label(tr("All Teams", "全部球队"), systemImage: "square.grid.2x2").labelStyle(.titleAndIcon) }
                        .help(tr("Back to the teams", "回到球队"))
                        .accessibilityIdentifier("teams.back")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label(tr("New Team", "新建球队"), systemImage: "plus") }
                    .help(tr("New Team", "新建球队"))
                    .accessibilityIdentifier("teams.new")
            }
        }
        .sheet(isPresented: $creating) {
            TeamEditor(team: nil) { made in selectedRaw = made.uuidString }
        }
        .onChange(of: model.pendingNewTeam) { _, wanted in if wanted { model.pendingNewTeam = false; creating = true } }
        .onChange(of: model.pendingTeam) { _, _ in takePendingTeam() }
        .onAppear {
            takePendingTeam()
            if model.pendingNewTeam { model.pendingNewTeam = false; creating = true }
            #if DEBUG && HOOPWISE_MACDEV
            MacTeamDemo.apply(data: data)
            #endif
            #if DEBUG
            // HOOPWISE_MAC_TEAM=first opens the first team.
            if selected == nil, ProcessInfo.processInfo.environment["HOOPWISE_MAC_TEAM"] != nil, let first = teams.first {
                selectedRaw = first.id.uuidString
            }
            #endif
        }
    }
}

/// A team on the shelf: its colour as a wash, badge, name, faces, then what
/// is next, the focus plays and the playbook's sections.
struct TeamTile: View {
    @EnvironmentObject private var data: DataManager
    let team: Team
    @State private var hovering = false

    var body: some View {
        let roster = TeamRoster(team: team, dataManager: data)
        let people = roster.everyone(data)
        let book = team.playbook
        let colour = Color(hex: team.colorHex)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                TeamBadge(team: team, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(team.name).font(.mac(.title2)).lineLimit(1)
                        MacOrganizationTag(organization: data.organizationScope.of(team))
                    }
                    Text(tr(plural(roster.count, "player"), "\(roster.count) 名队员") + (team.coachName.map { " · " + $0 } ?? ""))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if HomePins.isPinned(team.id) {
                    Image(systemName: "pin.fill").foregroundStyle(.secondary).help(tr("Pinned to Home", "已固定到首页"))
                }
            }
            HStack(spacing: -8) {
                ForEach(people.prefix(9)) { p in
                    AthleteAvatar(student: p, size: 30).overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                }
                if people.count > 9 {
                    Text("+\(people.count - 9)").font(.caption.weight(.semibold)).padding(.leading, 14).foregroundStyle(.secondary)
                }
            }
            .frame(height: 30)
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                fact("calendar", nextLine)
                fact("scope", book.focusPlays.isEmpty ? tr("No focus plays yet", "还没有当前重点")
                                                       : book.focusPlays.map(\.name).joined(separator: " · "))
                let sections = TeamPlaybook.Kind.allCases.filter { !book[$0].isEmpty }
                fact("sportscourt", sections.isEmpty ? tr("Empty playbook", "战术本是空的")
                                                     : sections.map(\.title).joined(separator: " · "))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [colour.opacity(0.22), colour.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(hovering ? colour.opacity(0.7) : Color.secondary.opacity(0.18)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        Label { Text(text).lineLimit(1) } icon: { Image(systemName: icon).foregroundStyle(.secondary) }
            .font(.callout)
    }

    private var nextLine: String {
        let now = Date()
        let next = data.sessionEvents
            .filter { $0.curriculum.teamId == team.id && $0.startTime > now && !SessionLifecycle.didNotHappen($0) }
            .min { $0.startTime < $1.startTime }
        guard let next else { return tr("Nothing scheduled", "没有安排") }
        let what = next.sessionType == .game
            ? (next.curriculum.gamePlan.map { ($0.isHome ? tr("vs ", "对 ") : "@ ") + $0.opponent } ?? tr("Game", "比赛"))
            : tr("Practice", "训练")
        return what + " · " + next.startTime.shown(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}

/// The team's colour and short name.
struct TeamBadge: View {
    let team: Team
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Color(hex: team.colorHex).gradient)
            Text(team.shortName.isEmpty ? String(team.name.prefix(2)).uppercased() : team.shortName)
                .font(.system(size: size * 0.32, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5).padding(4)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - New / Edit Team

struct TeamEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let team: Team?
    var created: (UUID) -> Void = { _ in }
    @State private var name: String
    @State private var shortName: String
    @State private var colorHex: String
    @State private var venue: String
    @State private var coachId: UUID?
    @State private var organization: UUID?

    static let colors = ["#E94560", "#FF7A00", "#F2C200", "#2DB55D", "#0FA3B1", "#007AFF",
                         "#5856D6", "#AF52DE", "#1C1C1E", "#8E8E93"]

    init(team: Team?, created: @escaping (UUID) -> Void = { _ in }) {
        self.team = team
        self.created = created
        _name = State(initialValue: team?.name ?? "")
        _shortName = State(initialValue: team?.shortName ?? "")
        _colorHex = State(initialValue: team?.colorHex ?? "#007AFF")
        _venue = State(initialValue: team?.homeVenue ?? "")
        _coachId = State(initialValue: team?.coachId)
        _organization = State(initialValue: SwiftDataManager.shared.organizationForNewRecords)
    }

    private var preview: Team {
        Team(name: name.isEmpty ? tr("Team", "球队") : name,
             shortName: shortName.isEmpty ? String(name.prefix(3)).uppercased() : shortName.uppercased(), colorHex: colorHex)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack {
                        TeamBadge(team: preview, size: 64)
                        VStack(alignment: .leading) {
                            TextField(tr("Team name", "队名"), text: $name).font(.title3).accessibilityIdentifier("team.form.name")
                            TextField(tr("Short name (up to 3 letters)", "简称（最多 3 个字母）"), text: $shortName)
                                .onChange(of: shortName) { _, v in if v.count > 3 { shortName = String(v.prefix(3)) } }
                        }
                    }
                }
                Section(tr("Colour", "颜色")) {
                    HStack(spacing: 10) {
                        ForEach(Self.colors, id: \.self) { hex in
                            Button { colorHex = hex } label: {
                                Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(colorHex == hex ? 0.8 : 0), lineWidth: 2).padding(-3))
                            }
                            .buttonStyle(.plain)
                            .help(hex)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    TextField(tr("Home venue", "主场"), text: $venue)
                    Picker(tr("Head coach", "主教练"), selection: $coachId) {
                        Text(tr("None", "无")).tag(UUID?.none)
                        ForEach(data.staffCoaches) { c in Text(c.name).tag(UUID?.some(c.id)) }
                    }
                    if team == nil { MacOrganizationPicker(organization: $organization) }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(team == nil ? tr("Create", "创建") : tr("Save", "保存")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (team == nil && !MacOrganizationPicker.isChosen(organization)))
                    .accessibilityIdentifier("team.form.save")
            }
            .padding(14)
        }
        .frame(width: 520, height: 440)
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        let short = String((shortName.isEmpty ? clean : shortName).uppercased().prefix(3))
        let coachName = coachId.flatMap { id in data.staffCoaches.first { $0.id == id }?.name }
        if var existing = team.map({ t in data.teams.first { $0.id == t.id } ?? t }) {
            let before = existing
            existing.name = clean
            existing.shortName = short
            existing.colorHex = colorHex
            existing.homeVenue = venue.isEmpty ? nil : venue
            existing.coachId = coachId
            existing.coachName = coachName
            existing.updatedAt = Date()
            data.updateTeam(existing)
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateTeam(before) }
            undoManager?.setActionName(tr("Edit Team", "编辑球队"))
        } else {
            var made = Team(name: clean, shortName: short, colorHex: colorHex, coachId: coachId, coachName: coachName,
                            homeVenue: venue.isEmpty ? nil : venue, createdByCoachId: data.loggedInCoachId)
            made.organizationId = SwiftDataManager.storedOrganization(organization ?? data.organizationForNewRecords)
            data.addTeam(made)
            let id = made.id
            undoManager?.registerUndo(withTarget: data) { dm in
                if let t = dm.teams.first(where: { $0.id == id }) { dm.deleteTeam(t) }
            }
            undoManager?.setActionName(tr("New Team", "新建球队"))
            created(made.id)
        }
        dismiss()
    }
}

extension TeamsPage {
    /// A team another page asked for (a session's Team button).
    fileprivate func takePendingTeam() {
        guard let id = model.pendingTeam else { return }
        model.pendingTeam = nil
        selectedRaw = id.uuidString
    }
}
