import SwiftUI

// Stable role IDs are used in team balancing and in previously synced evaluations.
// Specialties live in RackBadge and never enter a team split.
enum PlayerArchetype: String, CaseIterable, Identifiable, Codable, Sendable {
    case pointGuard, shooter, playmaker, finisher, rebounder, defender, allRounder
    var id: String { rawValue }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "控球手" : "Handles"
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
        case .pointGuard: zh ? "狐狸" : "Fox"
        case .shooter: zh ? "游隼" : "Peregrine"
        case .playmaker: zh ? "虎鲸" : "Orca"
        case .finisher: zh ? "美洲豹" : "Jaguar"
        case .rebounder: zh ? "狞猫" : "Caracal"
        case .defender: zh ? "灰熊" : "Grizzly"
        case .allRounder: zh ? "章鱼" : "Octopus"
        }
    }

    /// Why this animal — said to the player.
    func why(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "像狐狸一样压低重心，虚晃一下，再变向突破。" : "Like a fox, stay low, sell the fake and change direction without losing control."
        case .shooter: zh ? "游隼俯冲时紧盯目标。瞄准篮筐，稳稳出手。" : "A peregrine locks onto one target. Find your spot and trust your release."
        case .playmaker: zh ? "虎鲸靠默契配合捕猎。读懂防守，为队友创造机会。" : "Orcas hunt together. Read the defence and create an opening for a teammate."
        case .finisher: zh ? "像美洲豹一样抓住空当，果断完成最后一击。" : "A jaguar commits to the pounce. Take the opening and finish the play."
        case .rebounder: zh ? "狞猫能跃起捕鸟。判断落点，在最高点双手抓牢篮板。" : "A caracal leaps to catch prey in midair. Meet the ball at its highest point with both hands."
        case .defender: zh ? "像灰熊一样站稳脚步，封住突破路线，伺机出手。" : "Like a grizzly, hold your ground, close the lane and challenge the shot."
        case .allRounder: zh ? "像章鱼一样多面，球队需要什么，你就能补上什么。" : "An octopus can reach in many directions. You give your team several ways to win."
        }
    }

    /// What earns it, for the coach.
    func basis(chinese zh: Bool) -> String {
        switch self {
        case .pointGuard: zh ? "控球 8 分" : "Ball handling 8/10"
        case .shooter: zh ? "投篮 8 分，或至少出手 15 次且命中率达 55%" : "Shooting 8/10 or 55% on 15+ shots"
        case .playmaker: zh ? "传球、组织和球商平均 8 分，或场均 3 次助攻" : "Passing, playmaking and IQ average 8/10 or 3 assists per game"
        case .finisher: zh ? "终结 8 分或场均进 4 球" : "Finishing 8/10 or 4 basket equivalents per game"
        case .rebounder: zh ? "场均 4 个篮板" : "4 rebounds per game"
        case .defender: zh ? "防守 8 分或场均抢断和盖帽合计 2 次" : "Defense 8/10 or 2 steals and blocks combined per game"
        case .allRounder: zh ? "获得其他 6 枚核心徽章中的任意 3 枚" : "Earn three of the six other core badges"
        }
    }

    var artName: String {
        switch self {
        case .pointGuard: "badge-fox"
        case .shooter: "badge-peregrine"
        case .playmaker: "badge-orca"
        case .finisher: "badge-jaguar"
        case .rebounder: "badge-caracal"
        case .defender: "badge-grizzly"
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
    func badge(for studentId: UUID) -> PlayerArchetype? { badgeShelves[studentId]?.ordered.first }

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
            .background(Circle().fill(archetype == .allRounder ? Color(red: 1, green: 0.77, blue: 0.23) : Color.white))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5))
            .accessibilityLabel(archetype.title(chinese: LocalizationManager.shared.currentLanguage == .chinese))
    }
}

struct BadgeShelf: Equatable {
    var earned: Set<PlayerArchetype> = []
    var progress: [PlayerArchetype: Double] = [:]
    var milestoneProgress: [String: Double] = [:]
    var stamps: [String: BadgeStamp] = [:]
    var ordered: [PlayerArchetype] {
        PlayerArchetype.allCases.filter { earned.contains($0) }.sorted {
            if $0 == .allRounder || $1 == .allRounder { return $0 == .allRounder && $1 != .allRounder }
            return progress[$0, default: 0] > progress[$1, default: 0]
        }
    }

    static func scores(_ skills: [DrillAttribute: SkillBlend.Skill], evaluation: SkillsEvaluation?,
                       lines: [GameLedger.Line]) -> [PlayerArchetype: Double] {
        var result: [PlayerArchetype: Double] = [:]
        for (role, axes) in PlayerBadges.skills {
            let values = axes.compactMap { axis in
                skills[axis]?.value ?? evaluation?.rating(axis).map(Double.init)
            }
            // A single Vision rating must not also award Playmaker.
            if values.count == axes.count, !values.isEmpty {
                result[role] = values.reduce(0,+) / Double(values.count) / 8
            }
        }
        guard lines.count >= 3 else { return result }
        let n = Double(lines.count)
        result[.rebounder] = Double(lines.reduce(0) { $0 + $1.rebounds }) / (4 * n)
        result[.defender] = max(result[.defender] ?? 0, Double(lines.reduce(0) { $0 + $1.steals + $1.blocks }) / (2 * n))
        result[.finisher] = max(result[.finisher] ?? 0, lines.reduce(0.0) { $0 + $1.baskets } / (4 * n))
        result[.playmaker] = max(result[.playmaker] ?? 0, Double(lines.reduce(0) { $0 + $1.assists }) / (3 * n))
        let shots = lines.compactMap(\.attempts).reduce(0,+)
        if shots >= 15 {
            result[.shooter] = max(result[.shooter] ?? 0, Double(lines.compactMap(\.made).reduce(0,+)) / (Double(shots) * 0.55))
        }
        return result
    }

    static func award(scores: [PlayerArchetype: Double], peers: [[PlayerArchetype: Double]],
                      previous: Set<PlayerArchetype>) -> Self {
        var shelf = Self(earned: previous.subtracting([.allRounder]), progress: scores)
        for (role, score) in scores where role != .allRounder {
            let rivals = peers.compactMap { $0[role] }
            if score >= 1 || (score >= 0.75 && rivals.count >= 2 && rivals.allSatisfy { $0 < score }) {
                shelf.earned.insert(role)
            }
        }
        shelf.progress[.allRounder] = Double(shelf.earned.count) / 3
        if shelf.earned.count >= 3 { shelf.earned.insert(.allRounder) }
        return shelf
    }

    static func build(students: [Student], programs: [Program], evaluations: [UUID: SkillsEvaluation],
                      blends: [UUID: SkillBlend.ClassBlend], sessions: [SessionEvent], now: Date) -> [UUID: Self] {
        let history = BadgeHistory(sessions: sessions, now: now)
        var groups: [UUID: UUID] = [:]
        var values: [UUID: [PlayerArchetype: Double]] = [:]
        for student in students {
            let id = student.id
            let group = AthleteCardFacts.comparisonClass(of: student, in: programs)?.id
            groups[id] = group
            let lines = (history.games[id] ?? []).filter { group == nil || $0.programId == group }
            values[id] = scores(group.flatMap { blends[$0]?.athletes[id] } ?? [:], evaluation: evaluations[id], lines: lines)
        }
        return values.reduce(into: [:]) { output, entry in
            let id = entry.key
            let peers = groups[id].map { group in
                groups.compactMap { other, g in g == group && other != id ? values[other] : nil }
            } ?? []
            let record = evaluations[id]
            var stamps = record?.badgeStamps ?? [:]
            stamps.merge(history.awards[id] ?? [:], uniquingKeysWith: BadgeStamp.earliest)
            let previous = (record?.earnedBadges ?? []).union(stamps.keys.compactMap(PlayerArchetype.init(rawValue:)))
            var shelf = award(scores: entry.value, peers: peers, previous: previous)
            // Legacy membership has no date. Only stamp first-time unlocks.
            for role in shelf.earned.subtracting(previous) { stamps[role.rawValue] = BadgeStamp(date: now) }
            let skills = groups[id].flatMap { blends[$0]?.athletes[id] }
            var ratings: [RackBadge: Double] = [:]
            for (axis, badge) in [(DrillAttribute.ballHandling, RackBadge.pointGuard), (.footwork, .footwork), (.gameIQ, .vision)] {
                let rating = skills?[axis]?.value ?? record?.rating(axis).map(Double.init) ?? 0
                ratings[badge] = rating
                if badge.group == .specialty, rating >= Double(BadgeTier.bronze.rating), stamps[badge.rawValue] == nil {
                    stamps[badge.rawValue] = BadgeStamp(date: now)
                }
            }
            shelf.stamps = stamps
            shelf.promote(history: history, id: id, group: groups[id], ratings: ratings, now: now)
            output[id] = shelf
        }
    }
}
