import SwiftUI

// LOG / SCHEDULE A PRIVATE SESSION (iOS SchedulePrivateSessionSheet): the
// client and one line saying what it does to the bundle, Regular | Bonus
// shooting, when (start + length), where (the venues, or another place), a
// past booking marked attended, a note. Defaults from the client's last
// private session. Written by bookPrivateSession (SessionCreation + the one
// redemption authority); Edit ▸ Undo removes it again (refunding what it used).

struct LogSessionSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let student: Student
    let contract: Contract
    let logging: Bool

    @State private var start: Date
    @State private var duration = 60
    @State private var venue = ""
    @State private var otherVenue = ""
    @State private var notes = ""
    @State private var markAttended: Bool
    @State private var startEdited = false
    @State private var bonus = false
    @State private var prepared = false

    private static let other = "\u{1}other"

    init(student: Student, contract: Contract, logging: Bool) {
        self.student = student
        self.contract = contract
        self.logging = logging
        _start = State(initialValue: logging ? PrivateSessionBooking.endingNow(minutes: 60) : PrivateSessionBooking.bookingStart())
        _markAttended = State(initialValue: logging)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var stored: Contract { data.storedContract(contract) }
    private var isPast: Bool { start < Date() }
    private var charges: Bool {
        PrivateSessionBooking.charges(bonus: bonus, logging: logging, isPast: isPast, markAttended: markAttended)
    }
    private var end: Date { Calendar.current.date(byAdding: .minute, value: duration, to: start) ?? start }
    private var location: String? {
        let name = venue == Self.other ? otherVenue.trimmingCharacters(in: .whitespaces) : venue
        return name.isEmpty ? nil : name
    }
    private var venueNames: [String] {
        var names = data.locations.map(\.name)
        if !venue.isEmpty, venue != Self.other, !names.contains(venue) { names.insert(venue, at: 0) }
        return names
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 12) {
                        AthleteAvatar(student: student, size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(student.primaryDisplayName).font(.headline)
                            Text(PrivateSessionBooking.effectLine(contract: stored, bonus: bonus, charges: charges, chinese: zh))
                                .foregroundStyle(PrivateSessionBooking.lowAfter(contract: stored, charges: charges) ? Color.orange : .secondary)
                                .accessibilityIdentifier("logSession.effect")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Picker(tr("Kind", "类型"), selection: Binding(get: { bonus }, set: setBonus)) {
                        Text(tr("Regular session", "常规课")).tag(false)
                        Text(tr("Bonus shooting", "赠送投篮课")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("logSession.kind")
                } footer: {
                    if bonus {
                        Text(tr("Not deducted from the bundle. The plan comes with 3PT, 2PT and free throw tracked drills.",
                                "不扣课包。计划里已放好三分、两分和罚球的记录练习。")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section(tr("When", "时间")) {
                    DatePicker(logging ? tr("Started", "开始") : tr("Starts", "开始"),
                               selection: Binding(get: { start }, set: { start = $0; startEdited = true }))
                        .accessibilityIdentifier("logSession.start")
                    Picker(tr("Length", "时长"), selection: $duration) {
                        ForEach(PrivateSessionBooking.lengthChoices(bonus: bonus, current: duration), id: \.self) { m in
                            Text(tr("\(m) min", "\(m) 分钟")).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("logSession.length")
                    Text(start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) + " · "
                         + start.formatted(date: .omitted, time: .shortened) + " – " + end.formatted(date: .omitted, time: .shortened))
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                Section(tr("Where", "地点")) {
                    Picker(tr("Venue", "场馆"), selection: $venue) {
                        Text(tr("No venue", "不填场馆")).tag("")
                        ForEach(venueNames, id: \.self) { Text($0).tag($0) }
                        Divider()
                        Text(tr("Other place…", "其他地点…")).tag(Self.other)
                    }
                    .accessibilityIdentifier("logSession.venue")
                    if venue == Self.other {
                        TextField(tr("Place", "地点"), text: $otherVenue)
                    }
                }
                if !logging && isPast {
                    Section {
                        Toggle(tr("Attended", "已到场"), isOn: $markAttended)
                    } footer: {
                        Text(tr("A past session: marking it attended records it now.", "已过去的课程：到场会马上记入。"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    TextField(tr("Note (optional)", "备注（可选）"), text: $notes, axis: .vertical).lineLimit(1...4)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(logging ? tr("Log", "记录") : tr("Schedule", "安排")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(venue == Self.other && location == nil)
                    .accessibilityIdentifier("logSession.save")
            }
            .padding(14)
        }
        .frame(width: 520, height: 600)
        .navigationTitle(logging ? tr("Log Session", "记录课时") : tr("Schedule Session", "安排课程"))
        .onAppear(perform: prepare)
        .onChange(of: duration) { _, minutes in
            // Logging: the session still ends about now unless the coach moved the start.
            if logging && !startEdited { start = PrivateSessionBooking.endingNow(minutes: minutes) }
        }
        .onChange(of: isPast) { _, past in if past { markAttended = true } }
    }

    private func setBonus(_ on: Bool) {
        bonus = on
        if on, !PrivateSessionBooking.bonusLengths.contains(duration) { duration = duration > 75 ? 90 : 60 }
    }

    /// Defaults from the client's last private session: length, venue and
    /// (booking) its time of day.
    private func prepare() {
        guard !prepared else { return }
        prepared = true
        guard let last = data.lastPrivateSession(of: student.id) else {
            venue = data.locations.first?.name ?? ""
            return
        }
        let minutes = Int(last.endTime.timeIntervalSince(last.startTime) / 60)
        if (15...240).contains(minutes) { duration = minutes }
        venue = last.location ?? (data.locations.first?.name ?? "")
        if logging {
            start = PrivateSessionBooking.endingNow(minutes: duration)
        } else {
            let hm = Calendar.current.dateComponents([.hour, .minute], from: last.startTime)
            start = Calendar.current.date(bySettingHour: hm.hour ?? 18, minute: hm.minute ?? 30, second: 0, of: start) ?? start
        }
        startEdited = false
    }

    private func save() {
        let result = data.bookPrivateSession(studentId: student.id, start: start, minutes: duration,
                                             location: location, notes: notes, bonus: bonus,
                                             attended: logging || (isPast && markAttended))
        undoManager?.registerUndo(withTarget: data) { dm in dm.undoSessionCreation(result) }
        undoManager?.setActionName(logging ? tr("Log Session", "记录课时") : tr("Schedule Session", "安排课程"))
        dismiss()
    }
}
