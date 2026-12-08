import SwiftUI

// PLAYER BADGES (8 Dec 2026, Luther: "a small in app badge for each player —
// shooter, passer, rebounder, playmaker, point guard (can handle the ball) …
// when splitting teams, I want each team to have one of those … assigning an
// animal to each archetype to keep it fun and engaging, but also let the
// psychology of each animal correspond to the archetype").
//
// SEVEN, each an animal from the sheet he chose (Assets.xcassets/Badges —
// cut from that sheet; see CLAUDE.md for the art's source). All seven are
// POSITIVE, so players may see them — unlike the level names.
//
//   Point guard   Seal          keeps the ball balanced and under control
//   Shooter       Hummingbird   holds still, then hits a tiny target exactly
//   Playmaker     Orca          hunts as a team: reads the play, sets others up
//   Finisher      Ram           charges straight in, never shy of contact
//   Rebounder     Gorilla       long arms and strength: the space is theirs
//   Defender      Bear          guards its ground; nobody gets past
//   All-rounder   Octopus       eight arms, a hand in everything, adapts
//
// (Passer and Playmaker are ONE badge — the Orca — so a team split has one
// "sets others up" role to spread, not two that overlap.)
//
// HOW A PLAYER GETS ONE (`PlayerBadges.automatic`, pure): the trait where
// they stand furthest above THEIR OWN average, read from the blended skills
// (rating + data) — so a weaker player has an identity too. Rebounding is not
// one of the eight skills: it is read from how far their rebounds stand above
// the class's. Nothing standing out by `standOut` = the All-rounder. Fewer
// than four rated skills = no badge yet. THE COACH'S PICK WINS
// (`SkillsEvaluation.badge`, in the synced skills JSON — no schema change).

enum PlayerArchetype: String, CaseIterable, Identifiable, Codable, Sendable {
    case pointGuard, shooter, playmaker, finisher, rebounder, defender, allRounder
    var id: String { rawValue }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "控球手" : "Point guard"
        case .shooter: zh ? "射手" : "Shooter"
        case .playmaker: zh ? "组织者" : "Playmaker"
        case .finisher: zh ? "终结者" : "Finisher"
        case .rebounder: zh ? "篮板手" : "Rebounder"
        case .defender: zh ? "防守者" : "Defender"
        case .allRounder: zh ? "全能手" : "All-rounder"
        }
    }

    func animal(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "海豹" : "Seal"
        case .shooter: zh ? "蜂鸟" : "Hummingbird"
        case .playmaker: zh ? "虎鲸" : "Orca"
        case .finisher: zh ? "公羊" : "Ram"
        case .rebounder: zh ? "大猩猩" : "Gorilla"
        case .defender: zh ? "熊" : "Bear"
        case .allRounder: zh ? "章鱼" : "Octopus"
        }
    }

    /// Why this animal — said to the player.
    func why(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "海豹能把球稳稳顶在鼻尖上：球在手里，一切尽在掌控。" : "A seal keeps the ball balanced on its nose: the ball is safe with them, and under control."
        case .shooter: zh ? "蜂鸟悬停不动，然后精准命中最小的目标。" : "A hummingbird holds perfectly still, then hits the smallest target exactly."
        case .playmaker: zh ? "虎鲸成群合作捕猎：读懂局面，为同伴创造机会。" : "Orcas hunt as a team: they read the play and set the others up."
        case .finisher: zh ? "公羊直冲向前，从不怕对抗。" : "A ram charges straight in and is never shy of contact."
        case .rebounder: zh ? "大猩猩臂长力大：篮下那块地方是它的。" : "A gorilla has the long arms and the strength: the space under the rim is theirs."
        case .defender: zh ? "熊守着自己的地盘，谁也别想过去。" : "A bear guards its ground; nobody gets past."
        case .allRounder: zh ? "章鱼有八只手，什么都能做，随时适应。" : "An octopus has eight arms: a hand in everything, and it adapts."
        }
    }

    /// What earns it, for the coach.
    func basis(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "运球是最突出的技能" : "Ball handling is their strongest skill"
        case .shooter: zh ? "投篮是最突出的技能" : "Shooting is their strongest skill"
        case .playmaker: zh ? "传球、组织和球商最突出" : "Passing, playmaking and game IQ stand out"
        case .finisher: zh ? "终结是最突出的技能" : "Finishing is their strongest skill"
        case .rebounder: zh ? "篮板明显高于全班" : "Their rebounds stand well above the class"
        case .defender: zh ? "防守是最突出的技能" : "Defense is their strongest skill"
        case .allRounder: zh ? "各项均衡，没有单项特别突出" : "Even across the board: no single skill stands out"
        }
    }

    var artName: String {
        switch self {
        case .pointGuard: "badge-seal"
        case .shooter: "badge-hummingbird"
        case .playmaker: "badge-orca"
        case .finisher: "badge-ram"
        case .rebounder: "badge-gorilla"
        case .defender: "badge-bear"
        case .allRounder: "badge-octopus"
        }
    }

    /// How much a team split cares that every team has one: someone to
    /// handle the ball first, then a shooter and a rebounder.
    var balanceWeight: Double {
        switch self {
        case .pointGuard: 1.0
        case .shooter, .rebounder: 0.6
        case .playmaker, .defender, .finisher: 0.3
        case .allRounder: 0
        }
    }
}

enum PlayerBadges {
    /// A trait must stand this far (rating points) above the player's own
    /// average to be their badge; under it they are the All-rounder.
    static let standOut = 0.5
    /// Class spreads above the class's rebounds before Rebounder is possible.
    static let reboundEdge = 0.75

    /// The skills behind each badge that is read from skills.
    static let skills: [(PlayerArchetype, [DrillAttribute])] = [
        (.pointGuard, [.ballHandling]), (.shooter, [.shooting]),
        (.playmaker, [.passing, .playmaking, .gameIQ]),
        (.finisher, [.finishing]), (.defender, [.defense]),
    ]

    /// How far each trait stands above the player's own average, in rating
    /// points (rebounding: class spreads above the class). Nil with fewer
    /// than four skills that have a value.
    static func edges(skills blended: [DrillAttribute: SkillBlend.Skill]) -> [PlayerArchetype: Double]? {
        let values = blended.compactMapValues(\.value)
        guard values.count >= SkillsEvaluation.minimumRated else { return nil }
        let own = values.values.reduce(0, +) / Double(values.count)
        var out: [PlayerArchetype: Double] = [:]
        for (archetype, axes) in skills {
            let mine = axes.compactMap { values[$0] }
            if !mine.isEmpty { out[archetype] = mine.reduce(0, +) / Double(mine.count) - own }
        }
        // Rebounds against the class, as the skill graph compares them.
        let rebounds = (blended[.defense]?.signals ?? []).filter { $0.counted && $0.measure.gameStat == .rebounds }
        let sample = rebounds.reduce(0) { $0 + $1.sample }
        if sample > 0 {
            let distance = rebounds.reduce(0) { $0 + $1.distance * $1.sample } / sample
            if distance >= reboundEdge { out[.rebounder] = distance }
        }
        return out
    }

    /// The badge the data gives (nil = not enough rated yet).
    static func automatic(skills blended: [DrillAttribute: SkillBlend.Skill]) -> PlayerArchetype? {
        guard let edges = edges(skills: blended) else { return nil }
        // The widest edge; ties go to the earlier badge in the list.
        var best: (PlayerArchetype, Double)?
        for archetype in PlayerArchetype.allCases {
            guard let edge = edges[archetype] else { continue }
            if best == nil || edge > best!.1 + 1e-9 { best = (archetype, edge) }
        }
        guard let best, best.1 >= standOut else { return .allRounder }
        return best.0
    }

    /// Every athlete's badge: the coach's pick, else what the blend of their
    /// class gives.
    static func build(students: [Student], programs: [Program], evaluations: [UUID: SkillsEvaluation],
                      blends: [UUID: SkillBlend.ClassBlend]) -> [UUID: PlayerArchetype] {
        var out: [UUID: PlayerArchetype] = [:]
        for student in students {
            if let pick = evaluations[student.id]?.badge.flatMap(PlayerArchetype.init(rawValue:)) {
                out[student.id] = pick
                continue
            }
            guard let program = AthleteCardFacts.comparisonClass(of: student, in: programs),
                  let skills = blends[program.id]?.athletes[student.id] else { continue }
            if let badge = automatic(skills: skills) { out[student.id] = badge }
        }
        return out
    }

    /// One line a split is missing: a team with none of a key badge while
    /// another holds two or more. `teams` = each team's badges.
    static func gaps(_ teams: [[PlayerArchetype]]) -> [(archetype: PlayerArchetype, without: Int, holder: Int, count: Int)] {
        var out: [(archetype: PlayerArchetype, without: Int, holder: Int, count: Int)] = []
        for archetype in [PlayerArchetype.pointGuard, .shooter, .rebounder] {
            let counts = teams.map { team in team.filter { $0 == archetype }.count }
            guard let most = counts.max(), most >= 2, let holder = counts.firstIndex(of: most),
                  let without = counts.firstIndex(of: 0) else { continue }
            out.append((archetype: archetype, without: without, holder: holder, count: most))
        }
        return out
    }
}

extension SwiftDataManager {
    /// The athlete's badge (the coach's pick, else the data's); nil = none yet.
    func badge(for studentId: UUID) -> PlayerArchetype? { badges[studentId] }

    /// Whether the badge was picked by the coach.
    func badgeIsPicked(for studentId: UUID) -> Bool {
        player(for: studentId)?.skills.badge.flatMap(PlayerArchetype.init(rawValue:)) != nil
    }

    /// The coach picks the badge (nil = back to what the data gives). Not an
    /// evaluation: the ratings and their history are untouched.
    func setAthleteBadge(_ badge: PlayerArchetype?, for studentId: UUID) {
        let existing = players.first { $0.studentId == studentId }
        var player = existing ?? Player(studentId: studentId)
        player.skills.badge = badge?.rawValue
        player.updatedAt = Date()
        if existing == nil { addPlayer(player) } else { updatePlayer(player) }
        rebuildSkillTiers()
    }
}

// MARK: - Views

/// The badge's animal in a small white disc — a sticker on a photo's corner.
struct ArchetypeBadge: View {
    let archetype: PlayerArchetype
    var size: CGFloat = 24

    var body: some View {
        Image(archetype.artName)
            .renderingMode(.template)
            .resizable().scaledToFit()
            .foregroundStyle(Color(white: 0.08))
            .padding(size * 0.14)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.white))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5))
            .accessibilityLabel(archetype.title(chinese: LocalizationManager.shared.currentLanguage == .chinese))
    }
}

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
