import SwiftUI

/// "Didn't happen" (LEDGER SPG-022): pick a reason; the note gets
/// "Skipped: <reason>", whatever it used is returned, its plan moves on.
struct SkipSessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    var count: Int = 1
    let onSkip: (SkipReason) -> Void
    @State private var reason: SkipReason = .holiday

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(count > 1 ? tr("Skip \(count) Sessions", "跳过 \(count) 节课") : tr("Skip This Session", "跳过这节课")).font(.headline)
            Text(count > 1
                 ? tr("They stay on the calendar marked as skipped. Sessions they used go back to their balances, and each plan moves to the next session.",
                      "它们会以「已跳过」留在日历上。用掉的课时会退回，计划顺延到下一节课。")
                 : tr("It stays on the calendar marked as skipped. Sessions it used go back to their balances, and its plan moves to the next session.",
                      "它会以「已跳过」留在日历上。用掉的课时会退回，它的计划顺延到下一节课。"))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Picker(tr("Reason", "原因"), selection: $reason) {
                ForEach(SkipReason.allCases) { r in
                    Label(r.displayName, systemImage: r.icon).tag(r)
                }
            }
            .pickerStyle(.radioGroup)
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(count > 1 ? tr("Skip Sessions", "跳过课程") : tr("Skip Session", "跳过课程")) { onSkip(reason); dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// Edit Details (LEDGER SPG-030): name (a one-off only — a class's session is
/// named by its class), day, start, end, venue, kind. Writes the STORED
/// session with keepLiveFields; one undo step puts it back.
struct EditSessionSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID

    @State private var title = ""
    @State private var day = Date()
    @State private var start = Date()
    @State private var end = Date()
    @State private var venue = ""
    @State private var type: SessionType = .training
    @State private var loaded = false

    private var stored: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }
    private var newStart: Date { SessionTimes.moved(start, to: day) }
    private var newEnd: Date { SessionTimes.moved(end, to: day) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if stored?.programId == nil {
                    TextField(tr("Name", "名称"), text: $title)
                }
                DatePicker(tr("Date", "日期"), selection: $day, displayedComponents: .date)
                DatePicker(tr("Starts", "开始"), selection: $start, displayedComponents: .hourAndMinute)
                DatePicker(tr("Ends", "结束"), selection: $end, displayedComponents: .hourAndMinute)
                if newEnd <= newStart {
                    Text(tr("The end must be after the start.", "结束时间要晚于开始时间。"))
                        .font(.callout).foregroundStyle(.orange)
                }
                TextField(tr("Venue", "场地"), text: $venue, prompt: Text(tr("Where it happens", "上课地点")))
                if let stored, SessionType.ownTypes.contains(stored.sessionType) {
                    Picker(tr("Kind", "类型"), selection: $type) {
                        ForEach(SessionType.ownTypes, id: \.self) { t in
                            Label(t.title, systemImage: t.icon).tag(t)
                        }
                    }
                    Text(type.purpose).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newEnd <= newStart || stored == nil)
            }
            .padding(14)
        }
        .frame(width: 440, height: 430)
        .onAppear {
            guard !loaded, let stored else { return }
            loaded = true
            title = stored.title
            day = stored.startTime
            start = stored.startTime
            end = stored.endTime
            venue = stored.location ?? ""
            type = stored.sessionType
        }
    }

    private func save() {
        guard let before = stored else { return }
        var session = before
        if session.programId == nil { session.title = title }
        if SessionType.ownTypes.contains(session.sessionType) { session.sessionType = type }
        session.startTime = newStart
        session.date = newStart
        session.endTime = newEnd
        let place = venue.trimmingCharacters(in: .whitespaces)
        session.location = place.isEmpty ? nil : place
        data.updateSessionEvent(session, keepLiveFields: true)
        undoManager?.registerUndo(withTarget: data) { dm in
            // Back to the details as they were; marks, games and notes made
            // since are the store's and stay.
            guard var now = dm.sessionEvents.first(where: { $0.id == before.id }) else { return }
            now.title = before.title
            now.sessionType = before.sessionType
            now.startTime = before.startTime
            now.date = before.date
            now.endTime = before.endTime
            now.location = before.location
            dm.updateSessionEvent(now, keepLiveFields: true)
        }
        undoManager?.setActionName(tr("Edit Details", "编辑详情"))
        dismiss()
    }
}
