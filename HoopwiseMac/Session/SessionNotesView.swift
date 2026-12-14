import SwiftUI

// NOTES (SPEC.md §4.3, from Journal; LEDGER NTS-*): a writing column beside
// this session's reminders (stacked when the window is narrow). The notes
// save themselves 2 s after typing stops, when the editor loses focus, when
// the tab or page goes and when the app leaves the front — setSessionNotes,
// the field-level writer the iPhone uses. Notes another device wrote replace
// what is shown only while nothing here is unsaved.

struct SessionNotesView: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent

    var body: some View {
        GeometryReader { geo in
            if geo.size.width >= 880 {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { NotesColumn(session: session).padding(24) }
                        .frame(maxWidth: .infinity)
                    Divider()
                    ScrollView {
                        SessionRemindersColumn(session: session)
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(width: min(400, geo.size.width * 0.4))
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        NotesColumn(session: session)
                        Divider()
                        SessionRemindersColumn(session: session)
                    }
                    .padding(24)
                }
            }
        }
    }
}

// MARK: - Notes column

private struct NotesColumn: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent

    @State private var notes = ""
    @State private var reflection = ""
    @State private var baseline: (notes: String, reflection: String)?
    @State private var saveTask: Task<Void, Never>?
    @State private var previousShown = false
    @FocusState private var editing: Bool

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var dirty: Bool { baseline.map { $0.notes != notes || $0.reflection != reflection } ?? false }

    private var program: Program? { session.programId.flatMap { id in data.programs.first { $0.id == id } } }

    private var previous: SessionEvent? {
        guard let programId = session.programId else { return nil }
        return data.sessionEvents
            .filter { $0.programId == programId && $0.id != session.id && $0.startTime < session.startTime }
            .max { $0.startTime < $1.startTime }
    }

    private var listed: [Student] {
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        return data.students.filter { ids.contains($0.id) }.sorted { $0.primaryDisplayName < $1.primaryDisplayName }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(tr("Notes", "笔记")).font(.mac(.title3).weight(.semibold))
                    Spacer()
                    Text(dirty ? tr("Editing…", "编辑中…") : tr("Saved", "已保存"))
                        .font(.mac(.caption)).foregroundStyle(.tertiary)
                }
                NotebookEditor(text: $notes, accent: program.map { Color(hex: $0.colorHex) } ?? .accentColor,
                               prompt: tr("What happened, what to keep, what to change…", "发生了什么，要保持什么，要改什么…"))
                    .focused($editing)
                    .frame(minHeight: 220)
            }

            if !reflection.isEmpty || !(baseline?.reflection.isEmpty ?? true) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Reflection", "反思")).font(.mac(.headline))
                    NotebookEditor(text: $reflection, accent: .secondary, prompt: "")
                        .focused($editing)
                        .frame(minHeight: 100)
                }
            }

            if let previous, let text = previousText(previous) {
                DisclosureGroup(isExpanded: $previousShown) {
                    Text(text)
                        .font(.mac(.body))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                } label: {
                    Text(tr("Previous session · \(previous.startTime.formatted(.dateTime.weekday(.wide).day().month()))",
                            "上节课 · \(previous.startTime.formatted(.dateTime.weekday(.wide).day().month()))"))
                        .font(.mac(.headline))
                }
            }

            HStack(alignment: .top, spacing: 32) {
                RatingStars(rating: session.rating ?? 0) { setRating($0) }
                if SessionRoster.playerChoices(listed, session: session).count > 1 {
                    PlayerOfTheSession(session: session, choices: SessionRoster.playerChoices(listed, session: session)) {
                        setPlayer($0)
                    }
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: session.notes) { _, _ in takeStoreNotesIfClean() }
        .onChange(of: session.coachNotes) { _, _ in takeStoreNotesIfClean() }
        .onChange(of: notes) { _, _ in scheduleSave() }
        .onChange(of: reflection) { _, _ in scheduleSave() }
        .onChange(of: editing) { _, focused in if !focused { save() } }
        .onDisappear { save() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in save() }
    }

    private func previousText(_ s: SessionEvent) -> String? {
        let text = [s.notes, s.coachNotes].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
        return text.isEmpty ? nil : text
    }

    private func load() {
        notes = session.notes ?? ""
        reflection = session.coachNotes ?? ""
        baseline = (notes, reflection)
    }

    private func takeStoreNotesIfClean() {
        guard !dirty else { return }
        load()
    }

    private func scheduleSave() {
        guard dirty else { return }
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        saveTask?.cancel(); saveTask = nil
        guard dirty else { return }
        data.setSessionNotes(sessionId: session.id,
                             notes: notes.isEmpty ? nil : notes,
                             coachNotes: reflection.isEmpty ? nil : reflection)
        baseline = (notes, reflection)
    }

    private func setRating(_ value: Int) {
        guard var copy = data.sessionEvents.first(where: { $0.id == session.id }) else { return }
        let before = copy.rating
        copy.rating = value == 0 ? nil : value
        data.updateSessionEvent(copy, keepLiveFields: true)
        undoManager?.registerUndo(withTarget: data) { dm in
            guard var now = dm.sessionEvents.first(where: { $0.id == session.id }) else { return }
            now.rating = before
            dm.updateSessionEvent(now, keepLiveFields: true)
        }
        undoManager?.setActionName(tr("Rating", "评分"))
    }

    private func setPlayer(_ id: UUID?) {
        guard var copy = data.sessionEvents.first(where: { $0.id == session.id }) else { return }
        let before = copy.manOfTheMatchId
        copy.manOfTheMatchId = id
        data.updateSessionEvent(copy, keepLiveFields: true)
        undoManager?.registerUndo(withTarget: data) { dm in
            guard var now = dm.sessionEvents.first(where: { $0.id == session.id }) else { return }
            now.manOfTheMatchId = before
            dm.updateSessionEvent(now, keepLiveFields: true)
        }
        undoManager?.setActionName(tr("Player of the Session", "本节课最佳球员"))
    }
}

/// A writing surface with a margin line in the class colour, the system's
/// text engine underneath (spelling, Writing Tools, dictation, undo).
private struct NotebookEditor: View {
    @Binding var text: String
    let accent: Color
    let prompt: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.mac(.body))
                .lineSpacing(5)
                .scrollContentBackground(.hidden)
                .padding(.leading, 18)
                .padding(.vertical, 10)
            if text.isEmpty && !prompt.isEmpty {
                Text(prompt)
                    .font(.mac(.body))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 23)
                    .padding(.top, 10)
                    .allowsHitTesting(false)
            }
            Rectangle().fill(accent.opacity(0.6)).frame(width: 2).padding(.vertical, 6).padding(.leading, 8)
        }
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }
}

/// HOW DID IT GO — 1 to 5; clicking the chosen star again clears it.
private struct RatingStars: View {
    let rating: Int
    let set: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("How did it go?", "这节课怎么样？")).font(.mac(.headline))
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { n in
                    Button { set(n == rating ? 0 : n) } label: {
                        Image(systemName: n <= rating ? "star.fill" : "star")
                            .font(.system(size: 18))
                            .foregroundStyle(n <= rating ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(n == rating ? tr("Clear the rating", "清除评分") : tr("\(n) of 5", "\(n) 星"))
                }
                Text(word).font(.mac(.callout)).foregroundStyle(.secondary).padding(.leading, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("How did it go", "这节课怎么样"))
        .accessibilityValue(rating == 0 ? tr("Not rated", "未评分") : word)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(min(5, rating + 1))
            case .decrement: set(max(0, rating - 1))
            @unknown default: break
            }
        }
    }

    private var word: String {
        switch rating {
        case 1: tr("Rough", "很差")
        case 2: tr("Below par", "不太好")
        case 3: tr("Solid", "不错")
        case 4: tr("Good", "很好")
        case 5: tr("Great", "非常好")
        default: tr("Not rated", "未评分")
        }
    }
}

private struct PlayerOfTheSession: View {
    let session: SessionEvent
    let choices: [Student]
    let set: (UUID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Player of the session", "本节课最佳球员")).font(.mac(.headline))
            Picker(tr("Player of the session", "本节课最佳球员"), selection: Binding(
                get: { session.manOfTheMatchId.flatMap { id in choices.contains { $0.id == id } ? id : nil } },
                set: { set($0) })) {
                Text(tr("No one yet", "暂无")).tag(UUID?.none)
                Divider()
                ForEach(choices) { s in Text(s.primaryDisplayName).tag(Optional(s.id)) }
            }
            .labelsHidden()
            .fixedSize()
        }
    }
}

// MARK: - Reminders

/// This session's reminders (NTS-007…012): one line to add (Return saves),
/// "@" tags an athlete, due / athletes / priority beside it; rows tick done,
/// open to edit, delete from their menu. Each change is one undo step.
struct SessionRemindersColumn: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent

    @State private var text = ""
    @State private var due: String = "next"
    @State private var customDue = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0,
                                                         of: Date().addingTimeInterval(86_400)) ?? Date()
    @State private var note = ""
    @State private var noteShown = false
    @State private var tagged: Set<UUID> = []
    @State private var priority: ReminderPriority = .medium
    @State private var editing: Reminder?
    @State private var doneShown = false
    @FocusState private var fieldFocused: Bool

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var listed: [Student] {
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        return data.students.filter { ids.contains($0.id) }.sorted { $0.primaryDisplayName < $1.primaryDisplayName }
    }

    private var mine: [Reminder] { data.reminders.filter { $0.sessionId == session.id } }

    var body: some View {
        let open = mine.filter { !$0.isCompleted }.sorted { $0.dueDate < $1.dueDate }
        let done = mine.filter(\.isCompleted).sorted { ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt) }
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Reminders", "提醒")).font(.mac(.title3).weight(.semibold))
            composer
            if open.isEmpty && done.isEmpty {
                Text(tr("Nothing to remember yet. Type above and press Return.", "还没有提醒。在上面输入，按回车保存。"))
                    .font(.mac(.callout)).foregroundStyle(.secondary)
            }
            ForEach(open) { row($0) }
            if !done.isEmpty {
                DisclosureGroup(isExpanded: $doneShown) {
                    ForEach(done) { row($0) }
                } label: {
                    Text(tr("Done · \(done.count)", "已完成 · \(done.count)")).font(.mac(.callout)).foregroundStyle(.secondary)
                }
            }
        }
        .sheet(item: $editing) { reminder in
            ReminderEditor(reminder: reminder, athletes: listed.isEmpty ? data.students : listed).environmentObject(data)
        }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(tr("Add a reminder", "添加提醒"), text: $text, prompt: Text(tr("Add a reminder — @ tags an athlete", "添加提醒 — 用 @ 标记学员")))
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(add)
            if let query = ReminderMentions.activeQuery(in: text) {
                let matches = ReminderMentions.matches(query, in: data.students, preferred: listed.map(\.id))
                if !matches.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { s in
                            Button {
                                text = ReminderMentions.inserting(s.primaryDisplayName, into: text)
                                tagged.insert(s.id)
                                fieldFocused = true
                            } label: {
                                HStack(spacing: 8) {
                                    AthleteAvatar(student: s, size: 20)
                                    Text(s.primaryDisplayName)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4).padding(.horizontal, 8)
                        }
                    }
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            HStack(spacing: 8) {
                Picker(tr("Due", "到期"), selection: $due) {
                    Text(dueLabel(.beforeNextClass)).tag("next")
                    Text(tr("Tomorrow", "明天")).tag("tomorrow")
                    Text(tr("In a week", "一周后")).tag("week")
                    Divider()
                    Text(tr("On a date…", "选择日期…")).tag("custom")
                }
                .labelsHidden()
                .fixedSize()
                if due == "custom" {
                    DatePicker(tr("Due", "到期"), selection: $customDue, in: Date()...)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }
            }
            .controlSize(.small)
            if noteShown {
                TextField(tr("Note", "备注"), text: $note, prompt: Text(tr("A note (optional)", "备注（可选）")), axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...3)
            }
            HStack(spacing: 10) {
                Menu {
                    ForEach(listed) { s in
                        Toggle(s.primaryDisplayName, isOn: Binding(
                            get: { tagged.contains(s.id) },
                            set: { on in if on { tagged.insert(s.id) } else { tagged.remove(s.id) } }))
                    }
                } label: {
                    Label(tagged.isEmpty ? tr("Athletes", "学员") : tr("\(tagged.count) tagged", "已标记 \(tagged.count)"),
                          systemImage: "person.crop.circle.badge.plus")
                }
                .fixedSize()
                .disabled(listed.isEmpty)
                Picker(tr("Priority", "优先级"), selection: $priority) {
                    ForEach([ReminderPriority.low, .medium, .high], id: \.self) { p in
                        Label(p.displayName, systemImage: p.icon).tag(p)
                    }
                }
                .labelsHidden()
                .fixedSize()
                Button { noteShown.toggle() } label: {
                    Label(tr("Note", "备注"), systemImage: noteShown ? "note.text.badge.plus" : "note.text")
                }
                .help(tr("Add a note to this reminder", "给这条提醒加备注"))
            }
            .controlSize(.small)
        }
    }

    private func dueLabel(_ choice: SessionReminderDue.Choice) -> String {
        if let next = SessionReminderDue.nextSession(after: session, in: data.sessionEvents) {
            let day = next.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            return tr("Before next session · \(day)", "下节课前 · \(day)")
        }
        return tr("Tomorrow", "明天")
    }

    private func add() {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let dueDate: Date = switch due {
        case "custom": customDue
        case "tomorrow": SessionReminderDue.date(.tomorrow, session: session, sessions: data.sessionEvents)
        case "week": SessionReminderDue.date(.nextWeek, session: session, sessions: data.sessionEvents)
        default: SessionReminderDue.date(.beforeNextClass, session: session, sessions: data.sessionEvents)
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let reminder = Reminder(title: title, note: trimmedNote.isEmpty ? nil : trimmedNote,
                                dueDate: dueDate,
                                priority: priority, sessionId: session.id, programId: session.programId,
                                taggedStudentIds: Array(tagged))
        data.addReminder(reminder)
        undoManager?.registerUndo(withTarget: data) { dm in dm.deleteReminder(reminder) }
        undoManager?.setActionName(tr("Add Reminder", "添加提醒"))
        text = ""; tagged = []; priority = .medium; note = ""; noteShown = false
        fieldFocused = true
    }

    // MARK: Rows

    private func row(_ r: Reminder) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { toggle(r) } label: {
                Image(systemName: r.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(r.isCompleted ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(r.isCompleted ? tr("Mark not done", "标为未完成") : tr("Mark done", "标为完成"))
            .accessibilityLabel(r.isCompleted ? tr("Done", "已完成") : tr("Not done", "未完成"))
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title)
                    .strikethrough(r.isCompleted)
                    .foregroundStyle(r.isCompleted ? .secondary : .primary)
                HStack(spacing: 6) {
                    let overdue = !r.isCompleted && r.dueDate < Date()
                    Text(r.dueDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                        .foregroundStyle(overdue ? Color.red : Color.secondary)
                    let names = data.students.filter { r.taggedStudentIds.contains($0.id) }.map(\.primaryDisplayName)
                    if !names.isEmpty { Text("· " + names.joined(separator: ", ")).foregroundStyle(.secondary) }
                    if r.priority == .high { Image(systemName: r.priority.icon).foregroundStyle(.orange) }
                }
                .font(.mac(.caption))
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { editing = r }
        .contextMenu {
            Button(tr("Edit…", "编辑…")) { editing = r }
            Button(r.isCompleted ? tr("Mark Not Done", "标为未完成") : tr("Mark Done", "标为完成")) { toggle(r) }
            Divider()
            Button(tr("Delete", "删除"), role: .destructive) { delete(r) }
        }
    }

    private func toggle(_ r: Reminder) {
        data.toggleReminderCompletion(r)
        undoManager?.registerUndo(withTarget: data) { dm in
            if let now = dm.reminders.first(where: { $0.id == r.id }) { dm.toggleReminderCompletion(now) }
        }
        undoManager?.setActionName(tr("Reminder Done", "完成提醒"))
    }

    private func delete(_ r: Reminder) {
        data.deleteReminder(r)
        undoManager?.registerUndo(withTarget: data) { dm in dm.addReminder(r) }
        undoManager?.setActionName(tr("Delete Reminder", "删除提醒"))
    }
}

/// A reminder in full: what, a note, when, priority, who it is about.
private struct ReminderEditor: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    @State var reminder: Reminder
    let athletes: [Student]
    private let original: Reminder

    init(reminder: Reminder, athletes: [Student]) {
        _reminder = State(initialValue: reminder)
        self.athletes = athletes
        original = reminder
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField(tr("Reminder", "提醒"), text: $reminder.title)
                TextField(tr("Note", "备注"), text: Binding(get: { reminder.note ?? "" },
                                                         set: { reminder.note = $0.isEmpty ? nil : $0 }), axis: .vertical)
                    .lineLimit(2...5)
                DatePicker(tr("Due", "到期"), selection: $reminder.dueDate)
                Picker(tr("Priority", "优先级"), selection: $reminder.priority) {
                    ForEach([ReminderPriority.low, .medium, .high], id: \.self) { p in Text(p.displayName).tag(p) }
                }
                Section(tr("About", "关于")) {
                    ForEach(athletes) { s in
                        Toggle(s.primaryDisplayName, isOn: Binding(
                            get: { reminder.taggedStudentIds.contains(s.id) },
                            set: { on in
                                reminder.taggedStudentIds.removeAll { $0 == s.id }
                                if on { reminder.taggedStudentIds.append(s.id) }
                            }))
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) {
                    var r = reminder
                    r.title = r.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    r.updatedAt = Date()
                    data.updateReminder(r)
                    let before = original
                    undoManager?.registerUndo(withTarget: data) { dm in dm.updateReminder(before) }
                    undoManager?.setActionName(tr("Edit Reminder", "编辑提醒"))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(reminder.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 440, height: 480)
    }
}
