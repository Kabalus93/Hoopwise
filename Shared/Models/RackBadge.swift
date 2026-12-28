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
    case core, specialty, common, uncommon, rare, signature
    var id: Int { rawValue }
    func title(_ zh: Bool) -> String {
        switch self {
        case .core: zh ? "核心徽章" : "Starting seven"
        case .specialty: zh ? "个人专长" : "Specialties"
        case .common: zh ? "普通" : "Common"
        case .uncommon: zh ? "进阶" : "Uncommon"
        case .rare: zh ? "稀有" : "Rare"
        case .signature: zh ? "高光时刻" : "Signature"
        }
    }
}

enum RackBadge: String, Identifiable, CaseIterable, Sendable {
    case pointGuard, shooter, playmaker, finisher, rebounder, defender, allRounder
    case footwork, vision, pickpocket, chemistry
    case firstConnection, bothHands, showingUp
    case secondChances, turningTheCorner, everyAngle
    case cleanSheet, noWeakSide, acrossTheBoard
    case everyoneEats, fourForFour, zoneSweep

    var id: String { rawValue }
    var role: PlayerArchetype? { PlayerArchetype(rawValue: rawValue) }

    var group: BadgeGroup {
        switch self {
        case .pointGuard, .shooter, .playmaker, .finisher, .rebounder, .defender, .allRounder: .core
        case .footwork, .vision, .pickpocket, .chemistry: .specialty
        case .firstConnection, .bothHands, .showingUp: .common
        case .secondChances, .turningTheCorner, .everyAngle: .uncommon
        case .cleanSheet, .noWeakSide, .acrossTheBoard: .rare
        case .everyoneEats, .fourForFour, .zoneSweep: .signature
        }
    }

    var artName: String? {
        switch self {
        case .footwork: "badge-ibex"
        case .vision: "badge-owl"
        case .pickpocket: "badge-mantis"
        case .chemistry: "badge-dolphins"
        default: role?.artName
        }
    }

    var symbol: String {
        switch self {
        case .firstConnection: "link"
        case .bothHands: "hands.clap.fill"
        case .showingUp: "calendar.badge.checkmark"
        case .secondChances: "arrow.triangle.2.circlepath"
        case .turningTheCorner: "chart.line.uptrend.xyaxis"
        case .everyAngle: "scope"
        case .cleanSheet: "checkmark.shield.fill"
        case .noWeakSide: "arrow.left.arrow.right"
        case .acrossTheBoard: "die.face.5.fill"
        case .everyoneEats: "person.3.fill"
        case .fourForFour: "clock.fill"
        case .zoneSweep: "basketball.fill"
        default: "medal.fill"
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
        case .firstConnection: zh ? "初次连线" : "First Connection"
        case .bothHands: zh ? "左右开弓" : "Both Hands"
        case .showingUp: zh ? "坚持到场" : "Showing Up"
        case .secondChances: zh ? "二次机会" : "Second Chances"
        case .turningTheCorner: zh ? "突破自我" : "Turning the Corner"
        case .everyAngle: zh ? "五点开花" : "Every Angle"
        case .cleanSheet: zh ? "零失误" : "Clean Sheet"
        case .noWeakSide: zh ? "左右全能" : "No Weak Side"
        case .acrossTheBoard: zh ? "五项全能" : "Across the Board"
        case .everyoneEats: zh ? "全员得分" : "Everyone Eats"
        case .fourForFour: zh ? "四节在线" : "Four for Four"
        case .zoneSweep: zh ? "十区通关" : "Zone Sweep"
        default: role?.title(chinese: zh) ?? rawValue
        }
    }

    func target(_ zh: Bool) -> String {
        switch self {
        case .footwork: zh ? "步法与运动能力达到 8 分。" : "Reach 8/10 in footwork and athleticism."
        case .vision: zh ? "球商与视野达到 8 分。" : "Reach 8/10 in game IQ and vision."
        case .pickpocket: zh ? "单场抢断 3 次。" : "Get 3 steals in one game."
        case .chemistry: zh ? "与同一名队友在至少两场比赛中连线，双方各送出至少 3 次助攻。" : "Connect in at least two games with the same teammate, with 3 assists each way in total."
        case .firstConnection: zh ? "首次助攻队友得分。" : "Set up a teammate’s basket for the first time."
        case .bothHands: zh ? "一次上篮测试中，左右手各进至少 3 球。" : "Make 3 layups with each hand in one test."
        case .showingUp: zh ? "在同一课程中出席 5 次。" : "Attend 5 sessions in one program."
        case .secondChances: zh ? "单场抢下 3 个可确认的前场篮板。" : "Grab 3 offensive rebounds in one game with misses recorded."
        case .turningTheCorner: zh ? "同一投篮测试最近 3 节课的命中率比前 3 节提高 10 个百分点，两组各至少出手 30 次。" : "Improve by 10 percentage points on the same shooting test. Compare the latest 3 sessions to the previous 3, with 30+ shots per group."
        case .everyAngle: zh ? "一次五点投篮测试，同一距离每点 5 投至少 2 中。" : "Make at least 2 of 5 at every spot in one five-spot test from the same range."
        case .cleanSheet: zh ? "单场至少 5 次助攻，零失误。比赛需有失误记录。" : "Record 5 assists and no turnovers in a game where turnovers are tracked."
        case .noWeakSide: zh ? "两节不同的课上，上篮测试左右手均做到 10 投至少 8 中。" : "Make at least 8 of 10 layups with each hand in one test. Repeat in another session."
        case .acrossTheBoard: zh ? "单场拿下运动战进球、助攻、篮板、抢断和盖帽各至少一次。" : "Make a field goal and record an assist, rebound, steal and block in the same game."
        case .everyoneEats: zh ? "单场为所有上场队友各送出至少 1 次助攻，至少 3 名队友。" : "Assist every teammate who played in one game, with at least 3 different teammates scoring from your passes."
        case .fourForFour: zh ? "一场四节比赛中，每节至少命中一记运动战进球并送出一次助攻。" : "Make a field goal and record an assist in each quarter of a four-quarter game."
        case .zoneSweep: zh ? "一次投篮热图测试中，全部 10 个区域各进至少 2 球。" : "Make at least 2 shots in every one of the 10 zones during a single shot-chart test."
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
