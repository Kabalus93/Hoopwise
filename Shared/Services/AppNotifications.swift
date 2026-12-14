import Foundation

// Lifted from the iOS app so both apps share it (Mac native rebuild, 14 Dec 2026).

extension Notification.Name {
    /// Fired by SAMApp's `.onOpenURL` when the user taps a `.hoopwise`
    /// file outside the app. OrganizationView observes this and opens
    /// the import preview sheet.
    static let hoopwiseBundleOpenRequest = Notification.Name("hoopwiseBundleOpenRequest")
    /// Widget deep links (hoopwise://session/<id>, hoopwise://athlete/<id>).
    /// MainTabView observes these (the one sanctioned freeze exception).
    static let hoopwiseOpenSessionRequest = Notification.Name("hoopwiseOpenSessionRequest")
    static let hoopwiseOpenAthleteRequest = Notification.Name("hoopwiseOpenAthleteRequest")
    /// An athlete was deleted (object: the UUID) — pages showing them close.
    static let hoopwiseStudentDeleted = Notification.Name("hoopwiseStudentDeleted")
}
