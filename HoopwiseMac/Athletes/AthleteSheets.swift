import SwiftUI

// What the card and the list open over the window: log a contact with the
// family (LEDGER ATH-023), the version history with Restore (ATH-025).

struct LogContactSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let studentId: UUID
    @State private var type: ParentalTouchpoint.TouchpointType = .message
    @State private var note = ""
    @State private var date = Date()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker(tr("Contact", "方式"), selection: $type) {
                    ForEach(ParentalTouchpoint.TouchpointType.allCases, id: \.self) { t in
                        Label(t.title(chinese: zh), systemImage: t.icon).tag(t)
                    }
                }
                .accessibilityIdentifier("contact.type")
                DatePicker(tr("When", "时间"), selection: $date, in: ...Date())
                TextField(tr("What was said", "说了什么"), text: $note, prompt: Text(tr("Optional", "可不填")), axis: .vertical)
                    .lineLimit(3...6)
                    .accessibilityIdentifier("contact.note")
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Log Contact", "记录")) {
                    let before = data.students.first { $0.id == studentId }
                    data.logParentContact(studentId: studentId, type: type, note: note, at: date)
                    if let before {
                        undoManager?.registerUndo(withTarget: data) { dm in dm.updateStudent(before) }
                        undoManager?.setActionName(tr("Log Contact", "记录联系"))
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("contact.save")
            }
            .padding(14)
        }
        .frame(width: 440, height: 320)
    }
}

/// The athlete's earlier versions (the last ten), newest first; Restore keeps
/// the current version first, so it can be restored again.
struct StudentVersionsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID
    @State private var versions: [EntityRevisionSummary] = []
    @State private var restoring: EntityRevisionSummary?

    var body: some View {
        VStack(spacing: 0) {
            Text(tr("Version History", "版本历史")).font(.headline).padding(14)
            Divider()
            if versions.isEmpty {
                ContentUnavailableView(tr("No Earlier Versions", "没有更早的版本"), systemImage: "clock.arrow.circlepath")
            } else {
                List(versions) { v in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(v.createdAt.formatted(date: .abbreviated, time: .shortened))
                            Text(reason(v)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(tr("Restore…", "恢复…")) { restoring = v }
                    }
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 460, height: 420)
        .onAppear { versions = data.studentRevisionSummaries(for: studentId) }
        .confirmationDialog(tr("Restore this version?", "恢复这个版本？"), isPresented: Binding(
            get: { restoring != nil }, set: { if !$0 { restoring = nil } }), presenting: restoring) { v in
            Button(tr("Restore", "恢复")) {
                data.restoreStudent(toRevisionId: v.id)
                versions = data.studentRevisionSummaries(for: studentId)
            }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        } message: { _ in
            Text(tr("The athlete's details go back to how they were then. The current version is kept in the history first.",
                    "学员资料会恢复到那时的样子。当前版本会先保存在历史中。"))
        }
    }

    private func reason(_ v: EntityRevisionSummary) -> String {
        let what: String = switch v.reason {
        case .manualEdit: tr("Before an edit", "编辑之前")
        case .beforeImport: tr("Before an import", "导入之前")
        case .beforeRestore: tr("Before a restore", "恢复之前")
        }
        return [what, v.actorLabel].compactMap { $0 }.joined(separator: " · ")
    }
}
