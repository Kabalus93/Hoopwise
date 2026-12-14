import SwiftUI

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

/// The four attendance states, as the coach sees them.
///
/// Two of these consume a prepaid session and two do not, so the control must
/// make the difference obvious at a glance — this gets used courtside, quickly,
/// and a mis-tap costs the price of a session.
enum AttendanceMark: String, CaseIterable, Identifiable {
    /// Attendance not taken yet. Consumes nothing.
    case unmarked
    /// Attended. Consumes a session.
    case present
    /// Notified in advance. Session preserved.
    case excused
    /// Unexcused absence — no-show, or notice too late. Consumes a session
    /// under clause 4 of the training agreement.
    case absent

    var id: String { rawValue }

    /// Whether choosing this state charges the client a prepaid session.
    var consumesSession: Bool {
        switch self {
        case .present, .absent:   return true
        case .unmarked, .excused: return false
        }
    }

    var icon: String {
        switch self {
        case .unmarked: return "circle.dashed"
        case .present:  return "checkmark"
        case .excused:  return "clock"
        case .absent:   return "xmark"
        }
    }

    var tint: Color {
        switch self {
        case .unmarked: return .secondary
        case .present:  return .green
        case .excused:  return .orange
        case .absent:   return .red
        }
    }

    func label(isChinese: Bool) -> String {
        switch self {
        case .unmarked: return isChinese ? "未记录" : "Not marked"
        case .present:  return isChinese ? "出席"   : "Present"
        case .excused:  return isChinese ? "请假"   : "Excused"
        case .absent:   return isChinese ? "缺席"   : "Absent"
        }
    }

    /// Shown under the control so the money consequence is never implicit.
    func consequence(isChinese: Bool) -> String {
        switch self {
        case .unmarked: return isChinese ? "不扣课时" : "No session deducted"
        case .present:  return isChinese ? "扣除 1 课时" : "Deducts 1 session"
        case .excused:  return isChinese ? "不扣课时" : "No session deducted"
        case .absent:   return isChinese ? "扣除 1 课时" : "Deducts 1 session"
        }
    }
}

/// Shared mapping between the stored arrays and the four-state control.
extension SessionEvent {
    func attendanceMark(for studentId: UUID) -> AttendanceMark {
        if actualAttendeeIds.contains(studentId) { return .present }
        if excusedAbsences.contains(studentId) { return .excused }
        if unexcusedAbsences.contains(studentId) { return .absent }
        return .unmarked
    }

    /// What the coach sees: the recorded mark, except that an unmarked
    /// student reads ABSENT once roll call has started (AttendanceInference).
    /// Display only — the absence is charged an hour after class.
    func effectiveAttendanceMark(for studentId: UUID) -> AttendanceMark {
        let recorded = attendanceMark(for: studentId)
        if recorded == .unmarked, AttendanceInference.isInferredAbsent(studentId, in: self) {
            return .absent
        }
        return recorded
    }
}

extension AttendanceMark {
    /// The writer's vocabulary (setStudentAttendanceStates).
    var triState: AttendanceTriState {
        switch self {
        case .unmarked: return .unmarked
        case .present:  return .present
        case .excused:  return .excused
        case .absent:   return .absent
        }
    }
}
