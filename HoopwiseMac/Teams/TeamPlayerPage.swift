import SwiftUI
import SwiftData
import PDFKit
import UniformTypeIdentifiers

// A PLAYER ON A TEAM (LEDGER TEM-060…068): the team-colour header (photo,
// names, Roles · Plays · Drills · Minutes), Schedule a Workout (a never-billed
// team practice with only them: when, length, venue, which drills, the plays
// too) and Export Plays (every play they have a role in, as player sheets
// followed from that role, in one PDF), SKILLS NEEDED, ROLES (→ the
// breakdown), WORKOUT (numbered drills, the roles they serve; → the drill),
// POSITION WORKOUTS already scheduled (→ the session).

struct TeamPlayerPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var library: [JournalPlay]
    let teamId: UUID
    let playerId: UUID

    @State private var scheduling = false
    @State private var exporting = false
    @State private var breakdown: SessionPlayRef?
    @State private var drill: UUID?

    private var team: Team? { data.teams.first { $0.id == teamId } }
    private var person: Student? { data.gamePerson(playerId) }
    private var isAthlete: Bool { data.students.contains { $0.id == playerId } }

    var body: some View {
        VStack(spacing: 0) {
            if let team, let person {
                content(team, person)
            } else {
                ContentUnavailableView(tr("Not on the Team", "不在球队中"), systemImage: "person.crop.circle.badge.questionmark")
            }
            Divider()
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
        }
        .frame(width: 860, height: 720)
        .sheet(item: Binding(get: { breakdown.map(RefTarget.init) }, set: { breakdown = $0?.ref })) { t in
            PlayBreakdownPage(teamId: teamId, ref: t.ref)
        }
        .sheet(item: Binding(get: { drill.map(DrillTarget.init) }, set: { drill = $0?.id })) { t in
            VStack(spacing: 0) {
                DrillPage(drillId: t.id)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { drill = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 820, height: 720)
        }
        .sheet(isPresented: $scheduling) {
            if let team, let person { PositionWorkoutSheet(team: team, athlete: person) }
        }
        .sheet(isPresented: $exporting) {
            if let team, let person { PlayerPlaysExport(team: team, playerId: playerId, playerName: person.primaryDisplayName) }
        }
    }

    private func gamesPanel(_ team: Team) -> some View {
        let sessions = SquadStats.sessions(of: team.id, in: data.sessionEvents)
        let members = Set(team.playerIds)
        let group = SquadStats.Group(lines: GameLedger.lines(sessions: sessions, now: Date()).filter { members.contains($0.key) })
        return MemberGamesPanel(playerId: playerId, teamName: team.name, group: group,
                                chemistry: GameChemistry.player(playerId, sessions: sessions)) { id in
            data.gamePerson(id)?.primaryDisplayName ?? "—"
        }
    }

    private struct RefTarget: Identifiable { let ref: SessionPlayRef; var id: String { ref.key } }
    private struct DrillTarget: Identifiable { let id: UUID }

    private func content(_ team: Team, _ person: Student) -> some View {
        let book = team.playbook
        let roles = book.playerRoles(of: playerId)
        let workout = book.workout(for: playerId)
        let drills = workout.compactMap { w in data.drills.first { $0.id == w.drillId } }
        let minutes = drills.reduce(0) { $0 + $1.durationMinutes }
        let plays = Set(roles.map(\.key)).count
        let colour = Color(hex: team.colorHex)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    AthleteAvatar(student: person, size: 72)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(person.primaryDisplayName).font(.mac(.largeTitle))
                        if let second = person.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
                        Text(team.name).foregroundStyle(.secondary)
                    }
                    Spacer()
                    figure("\(roles.count)", tr("Roles", "号位"))
                    figure("\(plays)", tr("Plays", "战术"))
                    figure("\(drills.count)", tr("Drills", "练习"))
                    figure("\(minutes)", tr("Minutes", "分钟"))
                }
                .padding(16)
                .background(LinearGradient(colors: [colour.opacity(0.26), colour.opacity(0.05)], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("team.player.header")
                HStack {
                    if isAthlete {
                        Button(tr("Schedule a Workout…", "安排个人训练…")) { scheduling = true }
                            .disabled(drills.isEmpty)
                            .accessibilityIdentifier("team.player.schedule")
                    }
                    Button(tr("Export Plays…", "导出战术…")) { exporting = true }
                        .disabled(roles.isEmpty)
                        .accessibilityIdentifier("team.player.export")
                }
                // Their games with the team, in depth (16 Dec 2026).
                gamesPanel(team)
                let skills = book.skills(of: playerId)
                if !skills.isEmpty {
                    section(tr("Skills Needed", "需要的技术")) {
                        FlowChips(skills.map(\.skill), selected: [], toggle: { _ in }) { raw in
                            let n = skills.first { $0.skill == raw }?.count ?? 1
                            return (ActivityType(rawValue: raw)?.title ?? raw) + (n > 1 ? " ×\(n)" : "")
                        }
                    }
                }
                section(tr("Roles", "号位")) {
                    if roles.isEmpty {
                        Text(tr("No role yet. Give them one on a play's breakdown.", "还没有号位。在战术拆解里分配。")).foregroundStyle(.secondary)
                    }
                    ForEach(roles) { r in
                        Button { breakdown = r.ref } label: {
                            HStack(spacing: 12) {
                                Text("\(r.role.number)").font(.headline.weight(.heavy)).foregroundStyle(.white)
                                    .frame(width: 30, height: 30).background(Color.accentColor.gradient, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.playName).font(.headline)
                                    Text(r.role.standard.isEmpty ? tr("No standard yet", "还没有标准") : r.role.standard).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 4).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("team.player.role")
                    }
                }
                section(tr("Workout", "个人训练")) {
                    if workout.isEmpty {
                        Text(tr("The drills of their roles appear here.", "号位的练习会出现在这里。")).foregroundStyle(.secondary)
                    }
                    ForEach(Array(workout.enumerated()), id: \.element.id) { i, item in
                        let d = data.drills.first { $0.id == item.drillId }
                        Button { drill = item.drillId } label: {
                            HStack(spacing: 10) {
                                Text("\(i + 1)").monospacedDigit().foregroundStyle(.secondary).frame(width: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(d?.localizedName ?? tr("A drill since deleted", "已删除的训练"))
                                    Text(item.sources.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let d { Text(tr("\(d.durationMinutes) min", "\(d.durationMinutes) 分钟")).monospacedDigit().foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 3).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(d == nil)
                        .accessibilityIdentifier("team.player.drill")
                    }
                }
                let workouts = data.sessionEvents
                    .filter { $0.curriculum.teamId == teamId && $0.sessionType == .teamPractice && $0.attendeeIds == [playerId] }
                    .sorted { $0.startTime > $1.startTime }
                if !workouts.isEmpty {
                    section(tr("Position Workouts", "个人训练课")) {
                        ForEach(workouts) { s in
                            Button { openWindow(value: MacRoute.session(s.id)) } label: {
                                HStack {
                                    Text(s.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                                    Spacer()
                                    Text(s.status == .completed ? tr("Done", "已完成") : tr("Scheduled", "已安排")).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("team.player.session")
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.mac(.figure)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(minWidth: 64)
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.mac(.title3))
            content()
        }
    }
}

// MARK: - Schedule a position workout

struct PositionWorkoutSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let team: Team
    let athlete: Student
    @State private var start = PrivateSessionBooking.bookingStart()
    @State private var minutes = 60
    @State private var venue = ""
    @State private var chosen: Set<UUID> = []
    @State private var includePlays = true

    private var book: TeamPlaybook { team.playbook }
    private var drills: [DrillItem] {
        book.workout(for: athlete.id).compactMap { w in data.drills.first { $0.id == w.drillId } }
    }
    private var plays: [SessionPlayRef] {
        var seen = Set<String>()
        return book.playerRoles(of: athlete.id).map(\.ref).filter { seen.insert($0.key).inserted }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(tr("Position Workout · \(athlete.primaryDisplayName)", "个人训练 · \(athlete.primaryDisplayName)")) {
                    DatePicker(tr("Starts", "开始"), selection: $start).accessibilityIdentifier("workout.date")
                    Picker(tr("Length", "时长"), selection: $minutes) {
                        ForEach([30, 45, 60, 75, 90], id: \.self) { Text(tr("\($0) min", "\($0) 分钟")).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField(tr("Venue", "场馆"), text: $venue)
                }
                Section(tr("Drills", "练习")) {
                    ForEach(drills) { d in
                        Toggle(isOn: Binding(get: { chosen.contains(d.id) }, set: { on in if on { chosen.insert(d.id) } else { chosen.remove(d.id) } })) {
                            HStack { Text(d.localizedName); Spacer(); Text(tr("\(d.durationMinutes) min", "\(d.durationMinutes) 分钟")).foregroundStyle(.secondary) }
                        }
                        .toggleStyle(.checkbox)
                        .accessibilityIdentifier("workout.drill")
                    }
                }
                if !plays.isEmpty {
                    Section {
                        Toggle(tr("Include the plays (\(plays.count))", "包含战术（\(plays.count)）"), isOn: $includePlays)
                    } footer: {
                        Text(tr("A team practice with only this athlete — never billed.", "只有这名学员的球队训练——不计费。")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Schedule", "安排")) {
                    let ordered = drills.filter { chosen.contains($0.id) }
                    let result = data.schedulePositionWorkout(team: team, athlete: athlete, start: start, minutes: minutes, venue: venue,
                                                              drillIds: ordered.map(\.id), drillMinutes: ordered.reduce(0) { $0 + $1.durationMinutes },
                                                              plays: includePlays ? plays : nil,
                                                              chinese: LocalizationManager.shared.currentLanguage == .chinese)
                    undoManager?.registerUndo(withTarget: data) { dm in dm.undoSessionCreation(result) }
                    undoManager?.setActionName(tr("Schedule Workout", "安排个人训练"))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
                .accessibilityIdentifier("workout.save")
            }
            .padding(14)
        }
        .frame(width: 520, height: 600)
        .onAppear {
            chosen = Set(drills.map(\.id))
            venue = team.homeVenue ?? ""
        }
    }
}

// MARK: - Their plays as one PDF

struct PlayerPlaysExport: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\JournalPlay.order), SortDescriptor(\JournalPlay.createdAt)]) private var library: [JournalPlay]
    let team: Team
    let playerId: UUID
    let playerName: String
    @State private var faces = true
    @State private var defenders: Bool?
    @State private var preview: NSImage?
    @State private var pdf = Data()
    @State private var shareURL: URL?
    @State private var saving = false
    @State private var failed = false

    private var chinese: Bool { AreaLanguage.isChinese(.exports) }
    private var found: [(TeamPlaybook.PlayerRole, JournalPlay)] {
        team.playbook.playerRoles(of: playerId).compactMap { role in library.first { $0.isNamed(by: role.ref) }.map { (role, $0) } }
    }
    private var hasDefense: Bool { found.contains { $0.1.sortedParts.contains { $0.sortedSteps.contains { !$0.diagram.defense.isEmpty } } } }
    private var ready: Bool { !found.isEmpty && (!hasDefense || defenders != nil) }
    private var stem: String {
        "Plays_\(playerName)_\(team.name)".components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
    }

    var body: some View {
        HStack(spacing: 0) {
            Form {
                Section(tr("\(found.count) plays · \(playerName)", "\(found.count) 个战术 · \(playerName)")) {
                    Toggle(tr("Faces on the court", "场上显示头像"), isOn: $faces)
                    if hasDefense {
                        Picker(tr("Defenders", "防守人"), selection: $defenders) {
                            Text(tr("Show", "显示")).tag(Bool?.some(true))
                            Text(tr("Hide", "隐藏")).tag(Bool?.some(false))
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("playerPlays.defenders")
                        if defenders == nil {
                            Text(tr("Choose whether the defenders print.", "先选择是否印出防守人。")).font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
                Section {
                    Button(tr("Save PDF…", "存储 PDF…")) { saving = true }.accessibilityIdentifier("playerPlays.pdf")
                    Button(tr("Print…", "打印…")) { print() }
                    if ready, let shareURL { ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                }
                .disabled(!ready)
            }
            .formStyle(.grouped)
            .frame(width: 300)
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    if let preview {
                        Image(nsImage: preview).resizable().scaledToFit().padding(16).accessibilityIdentifier("playerPlays.preview")
                    } else {
                        Text(found.isEmpty ? tr("No plays with a role for them.", "没有为其分配号位的战术。") : tr("Choose the defenders to see the sheets.", "选择防守人后显示表单。"))
                            .foregroundStyle(.secondary).padding(40)
                    }
                }
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
            }
        }
        .frame(width: 940, height: 720)
        .onAppear { if !hasDefense { defenders = true } }
        .task(id: "\(faces)|\(defenders.map(String.init) ?? "-")|\(found.count)") {
            guard ready else { preview = nil; pdf = Data(); shareURL = nil; return }
            pdf = PlaySheetDocument.pdf(sheets())
            preview = PlaySheetDocument.preview(pdf: pdf, width: 900)
            shareURL = shareFile()
        }
        .fileExporter(isPresented: $saving, document: DataDocument(data: pdf),
                      contentType: .pdf, defaultFilename: stem + ".pdf") { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The sheets could not be saved", "无法存储这些表单"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func sheets() -> [PlaySheet] {
        let organization = data.organizationScope.of(team)
        return found.map { role, play in
            var cast = data.teamPlayCast(teamId: team.id, ref: play.planRef, chinese: chinese)
            // They are the one on their role on these sheets.
            cast?.lineup[role.role.number] = playerId
            let numbers = play.conceptPart?.sortedSteps.first?.diagram.offense.map(\.number).sorted() ?? []
            let all = Set(numbers + (cast?.seats.map(\.number) ?? [])).sorted()
            let seat = cast?.seats.first { $0.number == role.role.number }
            var sheet = PlaySheet(
                playName: play.name, category: play.category, court: play.court,
                situation: play.situation, idea: play.concept, parts: PlaySheet.parts(of: play),
                teamName: team.name, teamColor: PlatformColor(Color(hex: team.colorHex)),
                academy: ProgramGuideStore.academyName(for: organization),
                roles: all.map { PlaySheet.Role(number: $0, name: cast?.person(for: $0)?.name) },
                bubbles: faces ? (cast?.bubbles(photos: true) ?? [:]) : [:],
                showsDefense: defenders ?? true, chinese: chinese)
            sheet.focus = role.role.number
            sheet.organizationId = organization
            sheet.focusName = cast?.person(for: role.role.number)?.name ?? playerName
            sheet.focusStandard = seat?.standard ?? role.role.standard
            sheet.focusDrills = seat?.drillNames ?? []
            return sheet
        }
    }

    private func shareFile() -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PlaySheets", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(stem + ".pdf")
        return (try? pdf.write(to: url)) != nil ? url : nil
    }

    private func print() {
        guard let doc = PDFDocument(data: pdf),
              let op = doc.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: false) else { failed = true; return }
        op.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }
}
