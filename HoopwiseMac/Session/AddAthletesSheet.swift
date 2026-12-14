import SwiftUI

/// Add athletes to a session (LEDGER ATT-010…012): search (tones and spaces
/// never matter), select several, Add. On a class session it then asks
/// "This session only" or "This session and the class", saying what each does
/// (RosterImpact's words); a private or one-off session adds to the session
/// alone, each charged from their own balance. A session-only add is one undo
/// step.
struct AddAthletesSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent

    @State private var query = ""
    @State private var selection = Set<UUID>()
    @State private var askingScope = false
    @State private var coaches = Set<UUID>()

    /// Coaches offered on a session where coaches play, not already on it.
    private var coachesToOffer: [StaffCoach] {
        guard session.sessionType.takesCoachesAsPlayers else { return [] }
        return data.staffCoaches.filter { $0.isActive && !session.curriculum.coachIds.contains($0.id) }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { session.programId.flatMap { id in data.programs.first { $0.id == id } } }
    private var isPrivate: Bool { data.sessionFormat(session) == .privateClient }

    /// Anyone not already listed on this session, in the session's organization.
    private var candidates: [Student] {
        let listed = SessionRoster.ids(of: session, programs: data.programs)
        let scope = data.organizationScope
        let org = scope.of(session)
        return data.students
            .filter { !listed.contains($0.id) }
            .filter { !OrganizationStore.hasSeveral || scope.of($0) == org }
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    var body: some View {
        let rows = candidates
        VStack(spacing: 0) {
            HStack {
                Text(isPrivate || program == nil ? tr("Add to This Session", "加入这节课") : tr("Add Athletes", "添加学员"))
                    .font(.headline)
                Spacer()
                TextField(tr("Search athletes", "搜索学员"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
            }
            .padding(14)
            if !coachesToOffer.isEmpty {
                HStack(spacing: 8) {
                    Text(tr("Coaches:", "教练：")).foregroundStyle(.secondary)
                    ForEach(coachesToOffer) { coach in
                        Toggle(coach.name, isOn: Binding(get: { coaches.contains(coach.id) },
                                                         set: { on in if on { coaches.insert(coach.id) } else { coaches.remove(coach.id) } }))
                            .toggleStyle(.button)
                    }
                    Spacer()
                }
                .controlSize(.small)
                .padding(.horizontal, 14).padding(.bottom, 10)
                .help(tr("Coaches play and are scored like anyone; they are never charged or counted.",
                         "教练和学员一样上场记录数据，但从不扣课时也不计入出勤。"))
            }
            Divider()
            if rows.isEmpty {
                ContentUnavailableView(query.isEmpty ? tr("Everyone Is Here", "所有学员都已在名单上") : tr("No Matches", "没有匹配的学员"),
                                       systemImage: "person.2")
                    .frame(maxHeight: .infinity)
            } else {
                Table(rows, selection: $selection) {
                    TableColumn(tr("Athlete", "学员")) { s in
                        HStack(spacing: 8) {
                            AthleteAvatar(student: s, size: 24)
                            Text(s.primaryDisplayName)
                            if let second = s.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
                        }
                    }
                    TableColumn(tr("Class", "训练班")) { s in
                        Text(s.programId.flatMap { id in data.programs.first { $0.id == id }?.name } ?? "—")
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 120, ideal: 180)
                }
                .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
                    selection = ids
                    add()
                }
            }
            Divider()
            HStack {
                Text(isPrivate ? tr("Each is charged from their own private bundle.", "每人从自己的私教课时中扣除。")
                               : tr("Double-click adds one athlete.", "双击即可添加一名学员。"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selection.count + coaches.count == 0 ? tr("Add", "添加")
                       : tr("Add \(selection.count + coaches.count)", "添加 \(selection.count + coaches.count) 人")) { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection.isEmpty && coaches.isEmpty)
            }
            .padding(14)
        }
        .frame(minWidth: 560, minHeight: 480)
        .confirmationDialog(scopeTitle, isPresented: $askingScope, titleVisibility: .visible) {
            Button(tr("This Session Only", "只加入这节课")) { commit(toClass: false) }
            Button(tr("This Session and the Class", "这节课，并加入训练班")) { commit(toClass: true) }
        } message: {
            Text(RosterImpact.sessionAddMessage(
                started: RosterImpact.hasStarted(session, now: Date()),
                upcoming: program.map { ProgramSessionSync.upcoming(of: $0.id, in: data.sessionEvents, now: Date()).count } ?? 0,
                chinese: zh))
        }
    }

    private var scopeTitle: String {
        if selection.count == 1, let s = data.students.first(where: { $0.id == selection.first }) {
            return tr("Add \(s.primaryDisplayName) to…", "把\(s.primaryDisplayName)加到哪里？")
        }
        return tr("Add \(selection.count) athletes to…", "把 \(selection.count) 名学员加到哪里？")
    }

    private func add() {
        if !coaches.isEmpty {
            let new = Array(coaches)
            data.setSessionCoaches(sessionId: session.id) { ids in ids += new.filter { !ids.contains($0) } }
            let id = session.id
            undoManager?.registerUndo(withTarget: data) { dm in dm.setSessionCoaches(sessionId: id) { ids in ids.removeAll { new.contains($0) } } }
            coaches = []
        }
        guard !selection.isEmpty else { dismiss(); return }
        if program != nil, !isPrivate { askingScope = true } else { commit(toClass: false) }
    }

    private func commit(toClass: Bool) {
        let ids = Array(selection)
        if toClass, let program {
            data.addStudentsToClassAndSession(sessionId: session.id, programId: program.id, studentIds: ids)
        } else {
            data.addStudentsToSessionOnly(sessionId: session.id, studentIds: ids)
            let sessionId = session.id
            undoManager?.registerUndo(withTarget: data) { dm in dm.removeStudentsFromSessionOnly(sessionId: sessionId, studentIds: ids) }
            undoManager?.setActionName(tr("Add Athletes", "添加学员"))
        }
        dismiss()
    }
}
