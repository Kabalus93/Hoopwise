import Foundation

extension DrillItem {
    /// A quick-text drill typed straight into a plan block (both apps): the
    /// coach's own, private, tagged "quick-note" — 8 minutes in a warm-up,
    /// 12 elsewhere.
    static func quickNote(_ title: String, category: DrillCategory, minutes: Int, ownerId: UUID) -> DrillItem {
        DrillItem(name: title.trimmingCharacters(in: .whitespacesAndNewlines),
                  category: category,
                  difficulty: .beginner,
                  durationMinutes: max(minutes, 1),
                  description: "",
                  instructions: [],
                  tags: ["visibility:private", "owner:\(ownerId.uuidString)", "quick-note"])
    }
}
