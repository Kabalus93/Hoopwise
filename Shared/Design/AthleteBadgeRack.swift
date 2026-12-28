import SwiftUI

extension RackBadge {
    var metal: Color {
        if self == .allRounder || group == .signature { return Color(red: 1, green: 0.78, blue: 0.3) }
        switch group {
        case .rare: return Color(red: 0.8, green: 0.73, blue: 1)
        case .uncommon: return Color(red: 0.58, green: 0.86, blue: 0.86)
        default: return .white
        }
    }
}

struct BadgeGlyph: View {
    let badge: RackBadge

    var body: some View {
        Group {
            if let asset = badge.artName {
                Image(asset).renderingMode(.template).resizable().scaledToFit()
            } else {
                Image(systemName: badge.symbol).resizable().scaledToFit()
                    .padding(3)
            }
        }
        .foregroundStyle(Color(white: 0.08))
        .accessibilityHidden(true)
    }
}

/// The flat version is also used on the printable and shared cards.
struct RackDisc: View {
    let badge: RackBadge
    let size: CGFloat
    var body: some View {
        BadgeGlyph(badge: badge)
            .padding(size * (badge.artName == nil ? 0.19 : 0.12))
            .frame(width: size, height: size)
            .background(badge.metal, in: Circle())
            .overlay(Circle().strokeBorder(Color.black.opacity(0.2), lineWidth: 0.6))
    }
}

/// Athlete route, including an empty rack so the first targets are discoverable.
struct EarnedBadgeRow: View {
    @EnvironmentObject private var data: DataManager
    let studentId: UUID
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private struct Presentation: Identifiable {
        let id = UUID()
        var selection: RackBadge?
    }
    @State private var presented: Presentation?

    var body: some View {
        let collection = data.badgeShelves[studentId]?.collection ?? []
        VStack(spacing: 6) {
            Button { presented = Presentation() } label: {
                HStack {
                    Label(zh ? "徽章墙" : "Badge rack", systemImage: "medal.fill")
                        .font(.headline)
                    Spacer()
                    Text("\(collection.count) / \(RackBadge.allCases.count)")
                        .monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("athlete.badgeRack")
            .padding(.horizontal, 16)
            if !collection.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(collection) { badge in
                            Button { presented = Presentation(selection: badge) } label: {
                                VStack(spacing: 5) {
                                    RackDisc(badge: badge, size: 52)
                                    Text(badge.title(zh)).font(.caption.weight(.semibold))
                                }
                            }
                            .accessibilityLabel(badge.title(zh))
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .accessibilityIdentifier("athlete.earnedBadges")
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
        .sheet(item: $presented) { item in
            AthleteBadgeRack(studentId: studentId, selection: item.selection)
                .environmentObject(data)
        }
    }
}

struct AthleteBadgeRack: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID
    let coaching: Bool
    @State private var path: [RackBadge]
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var shelf: BadgeShelf { data.badgeShelves[studentId] ?? BadgeShelf() }

    init(studentId: UUID, selection: RackBadge? = nil, coaching: Bool = false) {
        self.studentId = studentId
        self.coaching = coaching
        _path = State(initialValue: selection.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    let count = shelf.collection.count
                    let total = RackBadge.allCases.count
                    VStack(alignment: .leading, spacing: 10) {
                        Text(data.students.first { $0.id == studentId }?.displayName ?? "")
                            .font(.title.bold())
                        Text(zh ? "已获得 \(count) / \(total) 枚" : "\(count) of \(total) earned")
                            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        ProgressView(value: Double(count), total: Double(total))
                            .tint(RackBadge.allRounder.metal)
                    }
                    ForEach(BadgeGroup.allCases) { group in
                        BadgeSection(group: group, shelf: shelf, zh: zh)
                    }
                    if coaching { teamPicker }
                }
                .padding(20)
                .frame(maxWidth: 610)
                .frame(maxWidth: .infinity)
            }
            .background(Color(white: 0.115))
            .navigationTitle(zh ? "徽章墙" : "Badge rack")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { done }
            .navigationDestination(for: RackBadge.self) { badge in
                let stamp = shelf.stamps[badge.rawValue]
                BadgeDetail(badge: badge, unlocked: shelf.has(badge), stamp: stamp,
                            partner: stamp?.partnerID.flatMap { id in data.students.first { $0.id == id }?.displayName },
                            progress: badge.role.flatMap { shelf.progress[$0] }, zh: zh)
                    .toolbar { done }
            }
        }
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 570, minHeight: 470, idealHeight: 715)
        #endif
    }

    private var done: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(zh ? "完成" : "Done") { dismiss() }
        }
    }

    private var teamPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(zh ? "分队角色" : "Team split role").font(.headline)
            Picker(zh ? "角色" : "Role", selection: Binding(
                get: { data.player(for: studentId)?.skills.badge ?? "" },
                set: { data.setAthleteBadge(PlayerArchetype(rawValue: $0), for: studentId) })) {
                Text(zh ? "自动" : "Automatic").tag("")
                ForEach(PlayerArchetype.allCases) { role in Text(role.title(chinese: zh)).tag(role.rawValue) }
            }
            .pickerStyle(.menu)
            Text(zh ? "只影响分队，不授予徽章。" : "This only affects team balancing. It cannot unlock a badge.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct BadgeSection: View {
    let group: BadgeGroup
    let shelf: BadgeShelf
    let zh: Bool
    @ScaledMetric(relativeTo: .caption) private var column: CGFloat = 94

    var body: some View {
        let items = RackBadge.allCases.filter { $0.group == group }
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(group.title(zh)).font(.headline)
                Spacer()
                Text("\(items.filter(shelf.has).count) / \(items.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(column, 180)), spacing: 8)], alignment: .leading, spacing: 20) {
                ForEach(items) { badge in
                    let unlocked = shelf.has(badge)
                    NavigationLink(value: badge) {
                        VStack(spacing: 8) {
                            RackDisc(badge: badge, size: 78)
                                .saturation(unlocked ? 1 : 0)
                                .opacity(unlocked ? 1 : 0.4)
                                .overlay(alignment: .bottomTrailing) {
                                    if !unlocked {
                                        Image(systemName: "lock.fill").font(.caption2)
                                            .frame(width: 22, height: 22)
                                            .background(Color(white: 0.21), in: Circle())
                                    }
                                }
                            Text(badge.title(zh))
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .foregroundStyle(unlocked ? Color.white : Color(white: 0.74))
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(badge.title(zh))
                    .accessibilityValue(unlocked ? (zh ? "已获得" : "Earned") : (zh ? "未解锁" : "Locked"))
                    .accessibilityIdentifier("rack.\(badge.rawValue)")
                }
            }
        }
    }
}
