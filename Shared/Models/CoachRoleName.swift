import Foundation

// Lifted from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

extension CoachRole {
    var localizedName: String {
        guard LocalizationManager.shared.currentLanguage == .chinese else { return rawValue }
        switch self {
        case .head: return "主教练"
        case .assistant: return "助理教练"
        case .volunteer: return "志愿者"
        case .trainee: return "实习教练"
        }
    }
}
