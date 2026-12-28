import SwiftUI

// Moved out of Shared/ (Mac native rebuild, 14 Dec 2026): iOS screens.

/// The athlete's badge as a pill beside the level mark: the animal, its
/// name and the role. A tap says why, and lets the coach pick another.
struct PlayerBadgeMark: View {
    @EnvironmentObject private var dataManager: DataManager
    let studentId: UUID
    @State private var showing = false

    var body: some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let badge = dataManager.badge(for: studentId)
        Button { showing = true } label: {
            HStack(spacing: 7) {
                if let badge {
                    ArchetypeBadge(archetype: badge, size: 22)
                    Text("\(badge.animal(chinese: zh)) · \(badge.title(chinese: zh))").lineLimit(1)
                } else {
                    Image(systemName: "pawprint").font(.caption)
                    Text(zh ? "暂无徽章" : "No badge yet").lineLimit(1)
                }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(badge == nil ? .secondary : .primary)
            .padding(.leading, badge == nil ? 12 : 6).padding(.trailing, 12).padding(.vertical, badge == nil ? 7 : 4)
            .filmGlass(.regular, in: Capsule())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((zh ? "徽章：" : "Badge: ") + (badge.map { "\($0.animal(chinese: zh)), \($0.title(chinese: zh))" } ?? (zh ? "暂无" : "none yet")))
        .accessibilityIdentifier("athlete.badge")
        .sheet(isPresented: $showing) {
            PlayerBadgeSheet(studentId: studentId).environmentObject(dataManager)
        }
    }
}

/// Coach route. The rack under the athlete card is always read-only.
struct PlayerBadgeSheet: View {
    let studentId: UUID
    var body: some View {
        AthleteBadgeRack(studentId: studentId, coaching: true)
            .accessibilityIdentifier("badge.sheet")
    }
}
