import Foundation

// Lifted from Hoopwise/Views/Components/AthleteSafetyViews.swift (14 Dec 2026)
// so the native Mac app reads the note and logs contacts the same way. Unchanged.

extension SwiftDataManager {
    /// The athlete's medical note, when there is one.
    func medicalNote(for studentId: UUID) -> String? {
        let note = players.first { $0.studentId == studentId }?.medicalNotes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return note.isEmpty ? nil : note
    }

    /// One contact with the family, onto the STORED athlete.
    func logParentContact(studentId: UUID, type: ParentalTouchpoint.TouchpointType, note: String, at date: Date = Date()) {
        guard var student = students.first(where: { $0.id == studentId }) else { return }
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        student.parentalTouchpoints.append(ParentalTouchpoint(date: date, type: type, notes: text.isEmpty ? nil : text))
        student.lastParentContact = date
        student.updatedAt = Date()
        updateStudent(student)
    }
}

extension ParentalTouchpoint.TouchpointType {
    /// The kind of contact in words (both apps).
    func title(chinese: Bool) -> String {
        switch self {
        case .call: return chinese ? "电话" : "Phone call"
        case .message: return chinese ? "消息 / 微信" : "Message / WeChat"
        case .inPerson: return chinese ? "当面" : "In person"
        case .email: return chinese ? "邮件" : "Email"
        case .reportCard: return chinese ? "发了报告" : "Report sent"
        case .meeting: return chinese ? "家长会" : "Parent meeting"
        }
    }
}
