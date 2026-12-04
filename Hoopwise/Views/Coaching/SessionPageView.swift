import SwiftUI

// MARK: - Edit Session Details View
/// Day, start, end and venue of one session.
///
/// REWRITTEN 4 Dec 2026 (the session audit). It bound each picker straight to
/// the session: "Date" changed `date` alone while Start and End kept their old
/// DAY, so a session moved from Monday to Wednesday showed on Wednesday and
/// still started, closed and charged absences on Monday; Cancel did not cancel
/// (the binding had already changed); the title field was stored and shown
/// nowhere for a session that belongs to a class; notes were a second editor
/// beside the Notes tab. Now: a draft, one day for all three, Save commits.
struct EditSessionDetailsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var dataManager: DataManager
    @Binding var session: SessionEvent
    var onSave: (() -> Void)? = nil

    @State private var title = ""
    @State private var day = Date()
    @State private var start = Date()
    @State private var end = Date()
    @State private var location = ""
    @State private var type: SessionType = .training
    @State private var loaded = false

    /// The kinds a session can switch between here. A team practice and a
    /// game belong to a team (their roster, plan and billing come from it),
    /// so they are neither offered nor changed.
    private var typeChoices: [SessionType] { SessionType.ownTypes }
    private var typeIsChangeable: Bool { typeChoices.contains(session.sessionType) }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// A session of a class is named by its class and phase; only a session
    /// that belongs to none carries a title of its own.
    private var hasOwnTitle: Bool { session.programId == nil }

    /// `time`'s hour and minute on `day`.
    static func moved(_ time: Date, to day: Date, calendar cal: Calendar = .current) -> Date {
        let t = cal.dateComponents([.hour, .minute], from: time)
        return cal.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: day) ?? time
    }

    private var newStart: Date { Self.moved(start, to: day) }
    private var newEnd: Date { Self.moved(end, to: day) }

    var body: some View {
        NavigationStack {
            Form {
                if hasOwnTitle {
                    Section(zh ? "名称" : "Name") {
                        TextField(zh ? "名称" : "Name", text: $title)
                    }
                }
                Section {
                    DatePicker(zh ? "日期" : "Date", selection: $day, displayedComponents: .date)
                    DatePicker(zh ? "开始" : "Starts", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker(zh ? "结束" : "Ends", selection: $end, displayedComponents: .hourAndMinute)
                } header: {
                    Text(zh ? "时间" : "When")
                } footer: {
                    if newEnd <= newStart {
                        Text(zh ? "结束时间要晚于开始时间。" : "The end must be after the start.")
                            .foregroundStyle(.orange)
                    }
                }
                Section(zh ? "场地" : "Venue") {
                    TextField(zh ? "场地" : "Venue", text: $location)
                }
                if typeIsChangeable {
                    Section {
                        Picker(zh ? "类型" : "Type", selection: $type) {
                            ForEach(typeChoices, id: \.self) { t in
                                Label(t.title, systemImage: t.icon).tag(t)
                            }
                        }
                        .accessibilityIdentifier("editSession.type")
                    } footer: {
                        Text(type.purpose)
                    }
                }
            }
            .navigationTitle(zh ? "编辑课程" : "Edit Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(zh ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "保存" : "Save") { save() }
                        .disabled(newEnd <= newStart)
                        .accessibilityIdentifier("editSession.save")
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                title = session.title
                day = session.startTime
                start = session.startTime
                end = session.endTime
                location = session.location ?? ""
                type = session.sessionType
            }
        }
    }

    private func save() {
        if hasOwnTitle { session.title = title }
        if typeIsChangeable { session.sessionType = type }
        session.startTime = newStart
        session.date = newStart
        session.endTime = newEnd
        let venue = location.trimmingCharacters(in: .whitespaces)
        session.location = venue.isEmpty ? nil : venue
        if let onSave { onSave() } else { dataManager.updateSessionEvent(session) }
        dismiss()
    }
}

// MARK: - Session Student Picker View
struct SessionStudentPickerView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var dataManager: DataManager
    let students: [Student]
    @Binding var selectedStudentId: UUID?
    var onSave: (() -> Void)? = nil
    
    init(students: [Student], selectedStudentId: Binding<UUID?>, onSave: (() -> Void)? = nil) {
        self.students = students
        self._selectedStudentId = selectedStudentId
        self.onSave = onSave
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(students) { student in
                    HStack {
                        Text(student.primaryDisplayName)
                        Spacer()
                        if selectedStudentId == student.id {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if selectedStudentId == student.id {
                            selectedStudentId = nil
                        } else {
                            selectedStudentId = student.id
                        }
                    }
                }
            }
            .navigationTitle(LocalizationManager.shared.currentLanguage == .chinese ? "本节最佳球员" : "Player of the Session")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(LocalizationManager.shared.currentLanguage == .chinese ? "完成" : "Done") {
                        onSave?()
                        dismiss()
                    }
                }
            }
        }
    }
}
