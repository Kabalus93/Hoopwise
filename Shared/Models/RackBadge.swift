import Foundation

/// Permanent first unlock. Partner names are resolved at display time only.
nonisolated struct BadgeStamp: Codable, Hashable, Sendable {
    let date: Date
    var sessionID: UUID?
    var gameID: UUID?
    var partnerID: UUID?
    var given: Int?
    var received: Int?

    static func earliest(_ a: Self, _ b: Self) -> Self {
        a.date <= b.date ? a : b
    }
}

enum BadgeGroup: Int, CaseIterable, Identifiable {
    case core, specialty
    var id: Int { rawValue }
    func title(_ zh: Bool) -> String {
        switch self {
        case .core: zh ? "核心徽章" : "Starting seven"
        case .specialty: zh ? "个人专长" : "Specialties"
        }
    }
}

enum RackBadge: String, Identifiable, CaseIterable, Sendable {
    case pointGuard, shooter, playmaker, finisher, rebounder, defender, allRounder
    case footwork, vision, pickpocket, chemistry

    var id: String { rawValue }
    var role: PlayerArchetype? { PlayerArchetype(rawValue: rawValue) }

    var group: BadgeGroup {
        switch self {
        case .pointGuard, .shooter, .playmaker, .finisher, .rebounder, .defender, .allRounder: .core
        case .footwork, .vision, .pickpocket, .chemistry: .specialty
        }
    }

    var artName: String {
        switch self {
        case .footwork: "badge-ibex"
        case .vision: "badge-owl"
        case .pickpocket: "badge-mantis"
        case .chemistry: "badge-dolphins"
        default: role?.artName ?? "badge-\(rawValue)"
        }
    }

    func animal(_ zh: Bool) -> String? {
        switch self {
        case .footwork: zh ? "北山羊" : "Ibex"
        case .vision: zh ? "猫头鹰" : "Owl"
        case .pickpocket: zh ? "螳螂" : "Mantis"
        case .chemistry: zh ? "海豚" : "Dolphins"
        default: role?.animal(chinese: zh)
        }
    }

    func title(_ zh: Bool) -> String {
        switch self {
        case .footwork: zh ? "步法大师" : "Footwork"
        case .vision: zh ? "球场视野" : "Vision"
        case .pickpocket: zh ? "抢断高手" : "Pickpocket"
        case .chemistry: zh ? "默契搭档" : "Chemistry"
        default: role?.title(chinese: zh) ?? rawValue
        }
    }

    func target(_ zh: Bool) -> String {
        switch self {
        case .footwork: zh ? "步法与运动能力达到 8 分。" : "Reach 8/10 in footwork and athleticism."
        case .vision: zh ? "球商与视野达到 8 分。" : "Reach 8/10 in game IQ and vision."
        case .pickpocket: zh ? "单场抢断 3 次。" : "Get 3 steals in one game."
        case .chemistry: zh ? "与同一名队友在至少两场比赛中连线，双方各送出至少 3 次助攻。" : "Connect in at least two games with the same teammate, with 3 assists each way in total."
        default: role?.basis(chinese: zh) ?? ""
        }
    }
}

extension BadgeShelf {
    func has(_ badge: RackBadge) -> Bool {
        if let role = badge.role { return earned.contains(role) }
        return stamps[badge.rawValue] != nil
    }

    var collection: [RackBadge] {
        let extras = RackBadge.allCases.filter { $0.role == nil && has($0) }.sorted {
            (stamps[$0.rawValue]?.date ?? .distantPast) > (stamps[$1.rawValue]?.date ?? .distantPast)
        }
        return ordered.compactMap { RackBadge(rawValue: $0.rawValue) } + extras
    }
}

enum BadgeTier: Int, CaseIterable, Sendable {
    case bronze, silver, gold, legendary

    func title(_ zh: Bool) -> String {
        switch self {
        case .bronze: zh ? "青铜" : "Bronze"
        case .silver: zh ? "白银" : "Silver"
        case .gold: zh ? "黄金" : "Gold"
        case .legendary: zh ? "传奇" : "Legendary"
        }
    }

    // Keep the original key for first unlocks so old clients can merge awards.
    func key(_ badge: RackBadge) -> String {
        self == .bronze ? badge.rawValue : "\(badge.rawValue).\(rawValue)"
    }

    var games: Int { [1, 5, 15, 50][rawValue] }
    var connections: Int { [2, 5, 15, 50][rawValue] }
    var assistsEach: Int { [3, 10, 30, 100][rawValue] }
    var sessions: Int { [0, 10, 30, 100][rawValue] }
    var rating: Int { [8, 8, 9, 10][rawValue] }
    var coreCount: Int { 3 + rawValue }
}

extension RackBadge {
    func qualifies(_ line: GameLedger.Line) -> Bool {
        switch self {
        case .shooter: (line.attempts ?? 0) >= 5 && (line.made ?? 0) * 100 >= (line.attempts ?? 0) * 55
        case .playmaker: line.assists >= 3
        case .finisher: line.baskets >= 4
        case .rebounder: line.rebounds >= 4
        case .defender: line.steals + line.blocks >= 2
        case .pickpocket: line.steals >= 3
        default: false
        }
    }

    func milestone(_ tier: BadgeTier, _ zh: Bool) -> String {
        if tier == .bronze { return target(zh) }
        switch self {
        case .allRounder:
            return zh ? "其他核心徽章中有 \(tier.coreCount) 枚达到\(tier.title(zh))或以上。"
                      : "Reach \(tier.title(zh)) or higher on \(tier.coreCount) other core badges."
        case .chemistry:
            return zh ? "与同一队友在 \(tier.connections) 场比赛中连线，双方累计各送出 \(tier.assistsEach) 次助攻。"
                      : "Connect in \(tier.connections) games with one teammate and total \(tier.assistsEach) assists each way."
        case .pointGuard, .footwork, .vision:
            let skill = self == .pointGuard ? (zh ? "控球" : "Ball handling") :
                self == .footwork ? (zh ? "步法与运动能力" : "Footwork and athleticism") : (zh ? "球商与视野" : "Game IQ and vision")
            return zh ? "\(skill)达到 \(tier.rating) 分，累计出勤 \(tier.sessions) 节课。"
                      : "\(skill) \(tier.rating)/10 and \(tier.sessions) completed sessions attended."
        default: break
        }
        let stat: String
        switch self {
        case .shooter: stat = zh ? "至少出手 5 次且命中率达 55%" : "55% shooting on 5+ attempts"
        case .playmaker: stat = zh ? "至少 3 次助攻" : "3+ assists"
        case .finisher: stat = zh ? "得分折合至少 4 球" : "4+ basket equivalents"
        case .rebounder: stat = zh ? "至少 4 个篮板" : "4+ rebounds"
        case .defender: stat = zh ? "抢断和盖帽合计至少 2 次" : "2+ steals and blocks combined"
        case .pickpocket: stat = zh ? "至少 3 次抢断" : "3+ steals"
        default: return target(zh)
        }
        return zh ? "在 \(tier.games) 场比赛中，单场\(stat)。" : "\(stat) in each of \(tier.games) completed games."
    }
}

extension BadgeShelf {
    func tier(for badge: RackBadge) -> BadgeTier? {
        guard has(badge) else { return nil }
        return BadgeTier.allCases.last { stamps[$0.key(badge)] != nil } ?? .bronze
    }

    mutating func promote(history: BadgeHistory, id: UUID, group: UUID?, ratings: [RackBadge: Double], now: Date) {
        let lines = (history.games[id] ?? []).filter { group == nil || $0.programId == group }
        let attendance = history.attendance[id, default: 0]
        for badge in RackBadge.allCases where badge != .allRounder && badge != .chemistry {
            let games = badge == .pickpocket ? history.games[id] ?? [] : lines
            let count = ratings[badge] == nil ? games.count(where: badge.qualifies) : 0
            for level in BadgeTier.allCases {
                let key = level.key(badge)
                let fraction: Double
                if let rating = ratings[badge] {
                    let practice = level.sessions == 0 ? 1 : Double(attendance) / Double(level.sessions)
                    fraction = min(rating / Double(level.rating), practice)
                } else if level == .bronze, let role = badge.role {
                    fraction = progress[role] ?? 0
                } else {
                    fraction = Double(count) / Double(level.games)
                }
                milestoneProgress[key] = min(1, fraction)
                if level != .bronze, has(badge), fraction >= 1, stamps[key] == nil {
                    stamps[key] = BadgeStamp(date: now)
                }
            }
        }
        for level in BadgeTier.allCases {
            let count = RackBadge.allCases.filter {
                $0.group == .core && $0 != .allRounder && (tier(for: $0)?.rawValue ?? -1) >= level.rawValue
            }.count
            let key = level.key(.allRounder)
            milestoneProgress[key] = min(1, Double(count) / Double(level.coreCount))
            if level != .bronze, count >= level.coreCount, stamps[key] == nil {
                stamps[key] = BadgeStamp(date: now)
            }
            milestoneProgress[level.key(.chemistry)] = history.chemistryProgress[id]?[level] ?? 0
        }
    }
}
