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
    private var badge: PlayerArchetype? { dataManager.badge(for: studentId) }
    private var picked: Bool { dataManager.badgeIsPicked(for: studentId) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    hero
                    VStack(alignment: .leading, spacing: 8) {
                        Text(zh ? "七个徽章 · 点一个来指定" : "THE SEVEN · TAP ONE TO PICK IT")
                            .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        ForEach(PlayerArchetype.allCases) { option in
                            Button { dataManager.setAthleteBadge(option, for: studentId) } label: { row(option) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("badge.pick.\(option.rawValue)")
                        }
                    }
                    if picked {
                        Button { dataManager.setAthleteBadge(nil, for: studentId) } label: {
                            Label(zh ? "恢复自动" : "Back to automatic", systemImage: "arrow.uturn.backward")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .accessibilityIdentifier("badge.automatic")
                    }
                    Text(zh ? "自动徽章 = 相对本人平均水平最突出的一项（评分加数据）。分队时，每队尽量各有一名控球手、射手和篮板手。"
                            : "The automatic badge is the trait furthest above the player's own average (ratings plus data). When teams are split, each team gets a point guard, a shooter and a rebounder where the group has enough.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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

    @ViewBuilder private var hero: some View {
        if let badge {
            HStack(alignment: .center, spacing: 16) {
                ArchetypeBadge(archetype: badge, size: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text(badge.animal(chinese: zh)).font(.title2.weight(.bold))
                    Text(badge.title(chinese: zh)).font(.headline).foregroundStyle(.secondary)
                    Text(badge.why(chinese: zh)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    Text(picked ? (zh ? "由你指定" : "Picked by you") : (zh ? "自动：" : "Automatic: ") + (picked ? "" : badge.basis(chinese: zh)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("badge.hero")
        } else {
            Text(zh ? "还没有徽章：先评至少四项技能，或直接在下面指定一个。" : "No badge yet: rate at least four skills, or pick one below.")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ option: PlayerArchetype) -> some View {
        HStack(spacing: 12) {
            ArchetypeBadge(archetype: option, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(option.animal(chinese: zh)) · \(option.title(chinese: zh))").font(.subheadline.weight(.semibold))
                Text(option.why(chinese: zh)).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if option == badge {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(AppTheme.cardBackground))
        .contentShape(Rectangle())
    }
}
