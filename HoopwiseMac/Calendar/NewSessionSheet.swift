import SwiftUI

/// New Session (⌘N; LEDGER CAL-010/011 and the Add Session lines): kind,
/// class (optional — a one-off belongs to none), day, start, length, venue,
/// repeat weekly. A class fills its time, length and venue. Created through
/// addSessions (SessionCreation: one series, no duplicate times, a Guide class
/// filled); ⌘Z takes the new sessions away again.
struct NewSessionSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let start: Date
    /// Opened from a class: that class, its time, length and venue.
    var presetClass: UUID? = nil
    var onCreated: (UUID) -> Void = { _ in }

    @State private var type: SessionType = .training
    @State private var programId: UUID?
    /// A team practice's team (LEDGER ASN-004).
    @State private var teamId: UUID?
    @State private var day = Date()
    @State private var time = Date()
    @State private var minutes = 60
    @State private var venue = ""
    @State private var weeks = 1
    @State private var loaded = false
    /// A one-off's organization (a class's or team's session follows its own).
    @State private var organization: UUID? = SwiftDataManager.shared.organizationForNewRecords

    private var classes: [Program] {
        data.scoped.programs.filter { $0.status != .archived }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker(tr("Kind", "类型"), selection: $type) {
                    ForEach(SessionType.ownTypes, id: \.self) { t in Label(t.title, systemImage: t.icon).tag(t) }
                    // LEDGER ASN-002: a team practice is made here; it belongs to its team.
                    if presetClass == nil {
                        Divider()
                        Label(SessionType.teamPractice.title, systemImage: SessionType.teamPractice.icon).tag(SessionType.teamPractice)
                    }
                }
                .accessibilityIdentifier("addSession.type")
                Text(type == .teamPractice
                     ? tr("Its players become the roster and its focus shows in the plan. Never billed.",
                          "队员会成为这节训练的名单，球队的重点会显示在计划里。不计费。")
                     : type.purpose)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if type == .teamPractice {
                    Picker(tr("Which team?", "哪支球队？"), selection: $teamId) {
                        Text(tr("Choose…", "选择…")).tag(UUID?.none)
                        Divider()
                        ForEach(teams) { t in Text(tr("\(t.name) · \(t.playerIds.count) players", "\(t.name) · \(t.playerIds.count) 名队员")).tag(Optional(t.id)) }
                    }
                    .onChange(of: teamId) { _, id in fillFromTeam(id) }
                    .accessibilityIdentifier("addSession.team")
                    if teams.isEmpty {
                        Text(tr("No teams yet. Create one in Teams first.", "还没有球队。先在“球队”中新建一支。"))
                            .font(.callout).foregroundStyle(.orange)
                    }
                } else {
                    Picker(tr("Class", "训练班"), selection: $programId) {
                        Text(tr("None (a one-off)", "无（单次课程）")).tag(UUID?.none)
                        Divider()
                        ForEach(classes) { p in Text(p.name).tag(Optional(p.id)) }
                    }
                    .onChange(of: programId) { _, id in fillFromClass(id) }
                    if programId == nil { MacOrganizationPicker(organization: $organization) }
                }
                DatePicker(tr("Day", "日期"), selection: $day, displayedComponents: .date)
                DatePicker(tr("Starts", "开始"), selection: $time, displayedComponents: .hourAndMinute)
                Picker(tr("Length", "时长"), selection: $minutes) {
                    ForEach([30, 45, 60, 75, 90, 120], id: \.self) { Text(tr("\($0) min", "\($0) 分钟")).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField(tr("Venue", "场地"), text: $venue, prompt: Text(tr("Where it happens", "上课地点")))
                Stepper(value: $weeks, in: 1...26) {
                    LabeledContent(tr("Weekly for", "每周重复"), value: weeks == 1 ? tr("This day only", "仅这一天") : tr("\(weeks) weeks", "\(weeks) 周"))
                }
                if day < Calendar.current.startOfDay(for: Date()) {
                    Text(tr("This day is in the past — the session is added there as it is.", "这一天已经过去——课程会按原样加在那一天。"))
                        .font(.callout).foregroundStyle(.orange)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(weeks > 1 ? tr("Add \(weeks) Sessions", "添加 \(weeks) 节课") : tr("Add Session", "添加课程")) { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled((type == .teamPractice && teamId == nil)
                              || (type != .teamPractice && programId == nil && !MacOrganizationPicker.isChosen(organization)))
            }
            .padding(14)
        }
        .frame(width: 480, height: 560)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            day = start
            time = start
            if let presetClass { programId = presetClass; fillFromClass(presetClass) }
        }
    }

    private var teams: [Team] { data.scoped.teams.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }

    private func fillFromTeam(_ id: UUID?) {
        guard let id, let t = data.teams.first(where: { $0.id == id }) else { return }
        if let home = t.homeVenue, !home.isEmpty { venue = home }
    }

    private func fillFromClass(_ id: UUID?) {
        guard let id, let p = data.programs.first(where: { $0.id == id }) else { return }
        if let t = p.defaultSessionTime {
            let c = Calendar.current.dateComponents([.hour, .minute], from: t)
            time = Calendar.current.date(bySettingHour: c.hour ?? 17, minute: c.minute ?? 0, second: 0, of: day) ?? time
        }
        if p.defaultSessionDurationMinutes > 0 { minutes = p.defaultSessionDurationMinutes }
        if let place = p.locationName, !place.isEmpty { venue = place }
    }

    private func create() {
        let cal = Calendar.current
        let days = (0..<weeks).compactMap { cal.date(byAdding: .weekOfYear, value: $0, to: cal.startOfDay(for: day)) }
        if type == .teamPractice {
            guard let team = teamId.flatMap({ id in data.teams.first { $0.id == id } }) else { return }
            let place = venue.trimmingCharacters(in: .whitespaces)
            let made = data.addTeamPractices(team: team, days: days, start: time, minutes: minutes,
                                             location: place.isEmpty ? nil : place,
                                             chinese: LocalizationManager.shared.currentLanguage == .chinese)
            if !made.isEmpty {
                undoManager?.registerUndo(withTarget: data) { dm in for r in made.reversed() { dm.undoSessionCreation(r) } }
                undoManager?.setActionName(tr("New Team Practice", "新建球队训练"))
            }
            if let first = made.first { onCreated(first.session.id) }
            dismiss()
            return
        }
        let title = programId.flatMap { id in data.programs.first { $0.id == id }?.name } ?? type.title
        let place = venue.trimmingCharacters(in: .whitespaces)
        let made = data.addSessions(programId: programId, type: type, days: days, start: time, minutes: minutes,
                                    title: title, location: place.isEmpty ? nil : place,
                                    organization: programId == nil ? (organization ?? data.organizationForNewRecords) : data.organizationForNewRecords)
        if !made.isEmpty {
            undoManager?.registerUndo(withTarget: data) { dm in for r in made.reversed() { dm.undoSessionCreation(r) } }
            undoManager?.setActionName(made.count == 1 ? tr("New Session", "新建课程") : tr("New Sessions", "新建课程"))
        }
        if let first = made.first { onCreated(first.session.id) }
        dismiss()
    }
}
