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

/// What the badge is, why this athlete has it, and the seven to pick from.
struct PlayerBadgeSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    let shelf = dataManager.badgeShelves[studentId] ?? BadgeShelf()
                    Text(zh ? "已获得 \(shelf.earned.count) / 7" : "\(shelf.earned.count) of 7 earned").font(.title2.bold())
                    Text(zh ? "达到目标，或达到目标的 75% 且在至少三人中独占第一。比赛数据至少需三场已结束比赛。已获得的徽章永久保留。" :
                            "Reach the target or hit 75% and lead at least two classmates outright. Game averages require three completed games. Earned badges stay unlocked.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(PlayerArchetype.allCases) { role in
                        let unlocked = shelf.earned.contains(role)
                        HStack(spacing: 12) {
                            ArchetypeBadge(archetype: role, size: 46).saturation(unlocked ? 1 : 0).opacity(unlocked ? 1 : 0.4)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(role.animal(chinese: zh) + " · " + role.title(chinese: zh)).font(.headline)
                                Text(role.basis(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                                ProgressView(value: unlocked ? 1 : min(1, shelf.progress[role] ?? 0))
                                    .tint(role == .allRounder ? .orange : .accentColor)
                            }
                            Image(systemName: unlocked ? "checkmark.seal.fill" : "lock")
                                .foregroundStyle(unlocked ? Color.green : Color.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Divider()
                    Text(zh ? "分队角色" : "Team split role").font(.headline)
                    Picker(zh ? "角色" : "Role", selection: Binding(
                        get: { dataManager.player(for: studentId)?.skills.badge ?? "" },
                        set: { dataManager.setAthleteBadge(PlayerArchetype(rawValue: $0), for: studentId) })) {
                        Text(zh ? "自动" : "Automatic").tag("")
                        ForEach(PlayerArchetype.allCases) { role in Text(role.title(chinese: zh)).tag(role.rawValue) }
                    }
                    Text(zh ? "只影响分队，不授予徽章。" : "This changes team balancing only.").font(.caption)
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle(zh ? "徽章" : "Badge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
        }
        .accessibilityIdentifier("badge.sheet")
    }
}
