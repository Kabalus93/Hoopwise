import SwiftUI

// ROLL CALL (SPEC.md §4.3; LEDGER ATT-*, SPG-014/026/028), keyboard first:
// ↑ ↓ move, P present, E excused, ⌫ clears the mark, ⌘A selects everyone and
// then P / E / ⌫ apply to the whole selection. The mark control is the
// iPhone's three positions (Excused · — · Present): absent is what the middle
// MEANS once roll call has started, shown in its caption. Marks batch through
// SessionMarks (one write, one redemption authority).

struct RollCallView: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent
    let marks: SessionMarks
    let askAllPresent: () -> Void
    let addAthletes: () -> Void

    @State private var selection = Set<Student.ID>()
    @State private var sortOrder = [KeyPathComparator(\RollCallRow.name)]
    @State private var removing: Set<UUID> = []
    @State private var peeking: Student?
    @FocusState private var tableFocused: Bool

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var canMark: Bool { !SessionLifecycle.didNotHappen(session) }

    private var rows: [RollCallRow] {
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        return data.students.filter { ids.contains($0.id) }
            .map { RollCallRow(student: $0, session: session, data: data, chinese: zh) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            summaryBar(rows)
            Divider()
            if rows.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Athletes Expected", "这节课没有学员"), systemImage: "person.2.slash")
                } description: {
                    Text(tr("Athletes come from the class roster, or are added to this session alone.",
                            "学员来自训练班名单，或单独加入这节课。"))
                } actions: {
                    if canMark { Button(tr("Add Athletes…", "添加学员…"), action: addAthletes) }
                }
            } else {
                table(rows)
            }
            if canMark || session.attendancePhotoPath != nil {
                Divider()
                RollCallPhotoStrip(session: session)
            }
            coachesLine
        }
        .confirmationDialog(tr("Remove from this session?", "从这节课移除？"),
                            isPresented: Binding(get: { !removing.isEmpty }, set: { if !$0 { removing = [] } })) {
            Button(tr("Remove", "移除"), role: .destructive) { remove(removing) }
        } message: {
            Text(removalMessage(removing))
        }
    }

    // MARK: Summary

    private func summaryBar(_ rows: [RollCallRow]) -> some View {
        let count = { (m: AttendanceMark) in rows.filter { $0.mark == m }.count }
        let expected = AttendanceMath.expectedIds(of: session, programs: data.programs).count
        let figures = HStack(spacing: 16) {
            figure(count(.present), tr("present", "到场"), .green)
            figure(count(.excused), tr("excused", "请假"), .orange)
            figure(count(.absent), tr("absent", "缺席"), .red)
            figure(count(.unmarked), tr("not marked", "未点名"), .secondary)
            Divider().frame(height: 18)
            Text(tr("\(expected) expected", "应到 \(expected) 人") + (expected > 0
                 ? " · " + "\(Int((Double(count(.present)) / Double(expected) * 100).rounded()))%" : ""))
                .font(.mac(.callout)).foregroundStyle(.secondary).monospacedDigit()
        }
        .lineLimit(1).fixedSize()
        // One line when it fits, else the buttons under the count.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { figures; Spacer(minLength: 8); summaryActions(rows) }
            VStack(alignment: .leading, spacing: 8) { figures; HStack(spacing: 12) { summaryActions(rows) } }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func summaryActions(_ rows: [RollCallRow]) -> some View {
        if !canMark {
            Text(tr("This session didn't happen — attendance is closed.", "这节课没有上 — 不能点名。"))
                .font(.mac(.callout)).foregroundStyle(.secondary)
        } else {
            Button(tr("Add Athletes…", "添加学员…"), action: addAthletes).fixedSize()
            Button(tr("Mark All Present…", "全部到场…"), action: askAllPresent)
                .disabled(SessionRoster.toMarkPresent(rows.map(\.student), session: session).isEmpty)
                .help(tr("Mark everyone present (⌥⌘P)", "全部标记为到场（⌥⌘P）"))
                .fixedSize()
        }
    }

    private func figure(_ n: Int, _ label: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(n)").font(.mac(.title3).weight(.semibold)).monospacedDigit().foregroundStyle(color)
            Text(label).font(.mac(.callout)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Table

    private func table(_ rows: [RollCallRow]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn(tr("Athlete", "学员"), value: \.name) { row in
                HStack(spacing: 10) {
                    AthleteAvatar(student: row.student, program: session.programId, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(row.name).font(.mac(.body).weight(.medium))
                            MediaIndicator(student: row.student)
                            if let medical = row.medical {
                                Image(systemName: "cross.case.fill").foregroundStyle(.red)
                                    .help(medical)
                                    .accessibilityLabel(tr("Health note: \(medical)", "健康备注：\(medical)"))
                            }
                        }
                        if let second = row.secondName {
                            Text(second).font(.mac(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 3)
            }
            .width(min: 180, ideal: 240)

            TableColumn(tr("Attendance", "考勤"), value: \.markOrder) { row in
                MarkControl(mark: row.mark, enabled: canMark) { new in
                    apply(new, to: [row.student.id])
                }
            }
            .width(min: 190, ideal: 210)

            TableColumn(tr("Balance", "课时"), value: \.contractOrder) { row in
                if let contract = row.contract {
                    Text(contract)
                        .font(.mac(.callout))
                        .foregroundStyle(row.contractLow ? Color.orange : Color.secondary)
                        .monospacedDigit()
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .width(min: 90, ideal: 120)

            TableColumn(tr("Focus", "练习重点"), value: \.focus) { row in
                Text(row.focus.isEmpty ? "—" : row.focus)
                    .font(.mac(.callout))
                    .foregroundStyle(row.focus.isEmpty ? .tertiary : .secondary)
            }
            .width(min: 100, ideal: 180)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .help(tr("P present · E excused · ⌫ clear · Space Quick Peep · ⌘A everyone", "P 到场 · E 请假 · ⌫ 清除 · 空格快速查看 · ⌘A 全选"))
        .focused($tableFocused)
        .onAppear {
            tableFocused = true
            #if DEBUG
            // HOOPWISE_MAC_PEEP=1 — the first athlete's Quick Peep (screenshots).
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_PEEP"] == "1" { peeking = rows.first?.student }
            #endif
        }
        .onKeyPress(.space) {
            guard selection.count == 1, let row = rows.first(where: { $0.id == selection.first }) else { return .ignored }
            peeking = row.student
            return .handled
        }
        .sheet(item: $peeking) { QuickPeepPanel(student: $0, program: session.programId).environmentObject(data) }
        .contextMenu(forSelectionType: Student.ID.self) { ids in
            if canMark, !ids.isEmpty {
                Button(tr("Present", "到场")) { apply(.present, to: ids) }
                Button(tr("Excused", "请假")) { apply(.excused, to: ids) }
                Button(tr("Clear Mark", "清除考勤")) { apply(.unmarked, to: ids) }
                Divider()
            }
            if ids.count == 1, let row = rows.first(where: { $0.id == ids.first }) {
                Button(tr("Quick Peep", "快速查看")) { peeking = row.student }
                Divider()
            }
            if !ids.isEmpty {
                Button(ids.count == 1 ? tr("Remove from This Session…", "从这节课移除…")
                                      : tr("Remove \(ids.count) from This Session…", "从这节课移除 \(ids.count) 人…")) {
                    removing = ids
                }
            }
        } primaryAction: { ids in
            if ids.count == 1, let row = rows.first(where: { $0.id == ids.first }) { peeking = row.student }
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "pPeE"), phases: .down) { press in
            guard canMark, !selection.isEmpty, press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
            apply(press.characters.lowercased() == "p" ? .present : .excused, to: selection)
            return .handled
        }
        .onDeleteCommand {
            guard canMark, !selection.isEmpty else { return }
            apply(.unmarked, to: selection)
        }
    }

    // MARK: Coaches playing

    @ViewBuilder
    private var coachesLine: some View {
        let playing = session.curriculum.coachIds.compactMap { id in data.staffCoaches.first { $0.id == id } }
        if !playing.isEmpty {
            Divider()
            HStack(spacing: 10) {
                Text(tr("Coaches playing:", "上场教练：")).foregroundStyle(.secondary)
                ForEach(playing) { coach in
                    HStack(spacing: 4) {
                        Text(coach.name)
                        Button {
                            data.setSessionCoaches(sessionId: session.id) { $0.removeAll { $0 == coach.id } }
                            let id = session.id
                            undoManager?.registerUndo(withTarget: data) { dm in dm.setSessionCoaches(sessionId: id) { $0.append(coach.id) } }
                            undoManager?.setActionName(tr("Remove Coach", "移除教练"))
                        } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                            .help(tr("Take \(coach.name) off this session", "把\(coach.name)移出这节课"))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
                }
                Spacer()
                Text(tr("No attendance mark — never charged or counted", "不点名 — 不扣课时，不计出勤"))
                    .font(.mac(.caption)).foregroundStyle(.tertiary)
            }
            .font(.mac(.callout))
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
    }

    // MARK: Writes

    private func apply(_ mark: AttendanceMark, to ids: Set<UUID>) {
        let name: String = switch mark {
        case .present: tr("Mark Present", "标记到场")
        case .excused: tr("Mark Excused", "标记请假")
        default: tr("Clear Mark", "清除考勤")
        }
        marks.set(Dictionary(uniqueKeysWithValues: ids.map { ($0, mark) }), on: session, undo: undoManager, actionName: name)
    }

    private func removalMessage(_ ids: Set<UUID>) -> String {
        let names = data.students.filter { ids.contains($0.id) }.map(\.primaryDisplayName)
        return RosterImpact.sessionRemovalMessage(names: names, removal: RosterImpact.sessionRemoval(Array(ids), from: session),
                                                  chinese: zh)
    }

    private func remove(_ ids: Set<UUID>) {
        marks.discard(ids)
        data.removeStudentsFromSessionOnly(sessionId: session.id, studentIds: Array(ids))
        selection.subtract(ids)
        removing = []
    }
}

/// One athlete's line, worked out once per draw (sortable columns).
struct RollCallRow: Identifiable {
    let student: Student
    let name: String
    let secondName: String?
    let mark: AttendanceMark
    let markOrder: Int
    let contract: String?
    let contractLow: Bool
    let contractOrder: Int
    let focus: String
    let medical: String?
    var id: UUID { student.id }

    @MainActor
    init(student: Student, session: SessionEvent, data: DataManager, chinese: Bool) {
        self.student = student
        name = student.primaryDisplayName
        secondName = student.secondaryNameLine
        mark = session.effectiveAttendanceMark(for: student.id)
        markOrder = [.present: 0, .excused: 1, .absent: 2, .unmarked: 3][mark] ?? 3
        let line = data.headlineLine(for: student.id)
        contract = line?.headline(chinese: chinese)
        contractLow = line?.needsRenewal ?? false
        contractOrder = line?.left ?? Int.max
        focus = data.athleteFocus(student.id).map { $0.short(chinese: chinese) }.joined(separator: ", ")
        let note = data.player(for: student.id)?.medicalNotes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        medical = note.isEmpty ? nil : note
    }
}

/// Excused · — · Present, as on the iPhone; the caption under the middle says
/// "Absent" when roll call has started and the athlete is not marked.
struct MarkControl: View {
    let mark: AttendanceMark
    let enabled: Bool
    let set: (AttendanceMark) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Picker(tr("Attendance", "考勤"), selection: Binding(
                get: { mark == .absent ? .unmarked : mark },
                set: { set($0) })) {
                Image(systemName: "clock").tag(AttendanceMark.excused)
                    .help(tr("Excused (E)", "请假（E）"))
                Image(systemName: "minus").tag(AttendanceMark.unmarked)
                    .help(tr("Not marked (⌫)", "未点名（⌫）"))
                Image(systemName: "checkmark").tag(AttendanceMark.present)
                    .help(tr("Present (P)", "到场（P）"))
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 132)
            .disabled(!enabled)
            if mark == .absent {
                // Roll call has started and they are not marked: absent.
                Text(caption).font(.mac(.caption).weight(.medium)).foregroundStyle(.red)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(caption)
    }

    private var caption: String {
        switch mark {
        case .present: tr("Present", "到场")
        case .excused: tr("Excused", "请假")
        case .absent: tr("Absent", "缺席")
        case .unmarked: tr("Not marked", "未点名")
        }
    }
}
