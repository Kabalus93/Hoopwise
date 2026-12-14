import Foundation

// Lifted from Hoopwise/Views/Hub/CoachProfileViews.swift (14 Dec 2026) so the
// Mac's coach card reads a coach's games and access level the same way.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

extension DataManager {
    /// The sessions a coach played in (scrimmage / game prep), newest last.
    func sessionsPlayed(byCoach id: UUID) -> [SessionEvent] {
        sessionEvents
            .filter { $0.curriculum.coachIds.contains(id) && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }
    }
}

extension AccessLevel {
    var localizedName: String {
        guard isChinese else { return rawValue }
        switch self {
        case .admin: return "管理员"
        case .coachingStaff: return "教练组"
        }
    }

    var localizedDescription: String {
        guard isChinese else { return description }
        switch self {
        case .admin: return "可查看和管理所有数据。"
        case .coachingStaff: return "只能查看和管理自己负责的学员、训练班、课程和合约。"
        }
    }
}
