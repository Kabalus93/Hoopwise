import Foundation
import CryptoKit

// MARK: - Activity library (October 2026, Luther)
//
// THE drill library. Every activity comes from Luther's sourced "Activity
// Library: U6 to U16" document (FIBA, Jr. NBA, USA Basketball, …), split by
// AGE and by the session BLOCK it belongs to, with an activity TYPE inside.
// It replaced the 121 bundled sample drills.
//
// Activities and games are seeded as ordinary SDDrill records (so plans,
// favourites and media keep working) with DETERMINISTIC ids derived from the
// item's key — every device seeds the same id, and a session plan written on
// the phone resolves on the Mac. Rule options are NOT drills: they are read
// from the library directly and never reach session planning.

enum ActivityAge: String, CaseIterable, Codable, Identifiable {
    case u6 = "U6", u7 = "U7", u8 = "U8", u10 = "U10", u12 = "U12", u14 = "U14", u16 = "U16"
    var id: String { rawValue }

    /// "U6 and under" is how the library names its first tab.
    var title: String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        if self == .u6 { return zh ? "U6及以下" : "U6 & under" }
        return rawValue
    }

    /// The tag the session-plan generator reads (`DrillProfile`). It has no
    /// U7 group, so U7 activities plan as U8 (FIBA's 5–7 band overlaps both).
    var plannerTag: String {
        switch self {
        case .u6: return "u6"
        case .u7, .u8: return "u8"
        case .u10: return "u10"
        case .u12: return "u12"
        case .u14: return "u14"
        case .u16: return "u16"
        }
    }

    var difficulty: DifficultyLevel {
        switch self {
        case .u6, .u7, .u8: return .beginner
        case .u10, .u12: return .intermediate
        case .u14, .u16: return .advanced
        }
    }

    /// This age and every younger one — the library says each tab adds to
    /// the ones before it.
    var upToHere: [ActivityAge] {
        Array(Self.allCases.prefix(through: Self.allCases.firstIndex(of: self)!))
    }
}

/// The four blocks of a session, as the library is organised.
enum ActivityBlock: String, CaseIterable, Codable, Identifiable {
    case routine, smallGames, compete, game
    var id: String { rawValue }

    var title: String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .routine: return zh ? "常规" : "Routine"
        case .smallGames: return zh ? "小游戏" : "Small games"
        case .compete: return zh ? "对抗" : "Compete"
        case .game: return zh ? "比赛" : "Game"
        }
    }
}

/// The library's 55 sub-headings, folded into 15 types (U6's untitled
/// movement-and-ball rows are "Ball & movement").
enum ActivityType: String, CaseIterable, Codable, Identifiable {
    case warmup, ballMovement, dribbling, passing, footwork, layups, shooting, rebounding
    case oneOnOne, defence, teamPlay, post, guards, games, rules
    var id: String { rawValue }

    var title: String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .warmup: return zh ? "热身" : "Warm-up"
        case .ballMovement: return zh ? "球感与移动" : "Ball & movement"
        case .dribbling: return zh ? "运球" : "Dribbling"
        case .passing: return zh ? "传球" : "Passing"
        case .footwork: return zh ? "急停与转身" : "Stops & pivots"
        case .layups: return zh ? "上篮" : "Lay-ups"
        case .shooting: return zh ? "投篮" : "Shooting"
        case .rebounding: return zh ? "篮板" : "Rebounding"
        case .oneOnOne: return zh ? "一对一" : "1 on 1"
        case .defence: return zh ? "防守" : "Defence"
        case .teamPlay: return zh ? "团队配合" : "Team play"
        case .post: return zh ? "内线" : "Post / bigs"
        case .guards: return zh ? "后卫" : "Guards"
        case .games: return zh ? "游戏" : "Games"
        case .rules: return zh ? "规则选项" : "Rule options"
        }
    }

    var icon: String {
        switch self {
        case .warmup: return "flame"
        case .ballMovement: return "figure.run"
        case .dribbling: return "basketball"
        case .passing: return "arrow.left.arrow.right"
        case .footwork: return "figure.walk"
        case .layups: return "arrow.up.forward"
        case .shooting: return "target"
        case .rebounding: return "arrow.down.to.line"
        case .oneOnOne: return "person.2"
        case .defence: return "shield"
        case .teamPlay: return "person.3"
        case .post: return "square.dashed"
        case .guards: return "figure.basketball"
        case .games: return "flag.checkered"
        case .rules: return "list.bullet.rectangle"
        }
    }

    /// The legacy category every drill still carries (planner focus, Mac UI).
    var category: DrillCategory {
        switch self {
        case .warmup: return .warmup
        case .ballMovement, .dribbling, .passing, .footwork: return .skills
        case .layups, .shooting: return .shooting
        case .rebounding, .defence: return .defense
        case .oneOnOne, .teamPlay, .post, .guards, .games, .rules: return .offense
        }
    }
}

/// One row of the library.
struct LibraryActivity: Codable, Identifiable, Hashable {
    /// "<age>|<block>|<name>" — unique and stable; the drill id derives from it.
    let key: String
    let age: ActivityAge
    let block: ActivityBlock
    let type: ActivityType
    /// The library's own sub-heading, kept for reference.
    let group: String?
    /// activity | game | rule
    let kind: String
    var name: String
    /// Chinese title (October 2026 translation, natural coaching Chinese).
    var nameZh: String?
    /// FIBA's own Chinese-edition name, kept when the translation improved
    /// on it, so a coach can still find the page in FIBA's Chinese manual.
    let fibaNameZh: String?
    var howItRuns: String
    var howItRunsZh: String?
    /// The source cell as written (markdown links kept).
    let source: String
    let sourceUrl: String?

    // MARK: Cleaned, extended, illustrated (30 Nov 2026, Luther: "accuracy
    // comes before volume"). All optional: an item not yet audited has none.

    /// The steps, in order, taken from the source only.
    var steps: [String]? = nil
    var stepsZh: [String]? = nil
    /// Coaching points, from the source only.
    var points: [String]? = nil
    var pointsZh: [String]? = nil
    /// The source's own progressions or variations (Jr. NBA's "technical /
    /// competitive load"), from the source only.
    var variations: [String]? = nil
    var variationsZh: [String]? = nil
    /// The source as a title and a page / plan / item ("FIBA Mini-Basketball
    /// coaches manual", "p.12, item 10").
    var sourceTitle: String? = nil
    var sourcePage: String? = nil
    /// verified | corrected | unverifiable | unchecked (nil = unchecked).
    var verification: String? = nil
    /// What the check found, or why it could not be verified.
    var checkNote: String? = nil
    /// The Chinese has been reviewed by Luther. Until then it is shown with
    /// a quiet "not yet reviewed" note.
    var zhReviewed: Bool? = nil
    /// A diagram drawn from the source's own figure or an unambiguous
    /// description; nil with `notDrawn` saying why when it is not drawn.
    var diagram: DrillDrawing? = nil
    var notDrawn: String? = nil
    /// The progression this item is a level of, easiest first.
    var series: LibrarySeriesRef? = nil
    /// Dropped from the library; the key stays so old plans still resolve.
    var removed: Bool? = nil

    // MARK: The Hoopsidian Guide (1 Dec 2026). All optional; checked by
    // tools/library/gen.py against tools/guide/ladder.json.

    /// The rungs this item serves ("passing.3").
    var rungs: [String]? = nil
    /// technical | game — its part in a rung's slot.
    var role: String? = nil
    /// The Guide age groups it suits (the library `age` is where it is filed).
    var suits: [String]? = nil
    /// draft | piloted | confirmed — proven in use (not `verification`).
    var status: String? = nil
    /// The default dose; a phase can change it.
    var dose: GuideDose? = nil
    /// The reviewed edit laid over this row (`LibraryEdit`), never in the
    /// bundled JSON.
    var edit: LibraryEdit? = nil

    var id: UUID { ActivityLibrary.drillId(forKey: key) }
    var isRemoved: Bool { removed == true }
    var isUnverifiable: Bool { verification == "unverifiable" }
    var isChecked: Bool { verification == "verified" || verification == "corrected" }

    /// Two rows are the same activity when their keys match (keys are unique).
    static func == (a: LibraryActivity, b: LibraryActivity) -> Bool {
        a.key == b.key && a.name == b.name && a.howItRuns == b.howItRuns
            && a.steps == b.steps && a.points == b.points && a.variations == b.variations && a.diagram == b.diagram
    }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// Steps in the app's language (English when the Chinese is missing or
    /// does not line up).
    var localizedSteps: [String] {
        if chinese, let stepsZh, stepsZh.count == (steps ?? []).count, !stepsZh.isEmpty { return stepsZh }
        return steps ?? []
    }

    var localizedVariations: [String] {
        if chinese, let variationsZh, variationsZh.count == (variations ?? []).count, !variationsZh.isEmpty { return variationsZh }
        return variations ?? []
    }

    var localizedPoints: [String] {
        if chinese, let pointsZh, pointsZh.count == (points ?? []).count, !pointsZh.isEmpty { return pointsZh }
        return points ?? []
    }

    /// "FIBA Mini-Basketball coaches manual · p.12, item 10", else the cell.
    var sourceLine: String {
        if let sourceTitle, !sourceTitle.isEmpty {
            return [sourceTitle, sourcePage].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return sourceText
    }
    var isRule: Bool { kind == "rule" }

    /// Chinese name in Chinese, when the library has one.
    var displayName: String {
        if LocalizationManager.shared.currentLanguage == .chinese, let nameZh, !nameZh.isEmpty { return nameZh }
        return name
    }

    /// "How it runs" in the app's language.
    var localizedHowItRuns: String {
        if LocalizationManager.shared.currentLanguage == .chinese, let howItRunsZh, !howItRunsZh.isEmpty { return howItRunsZh }
        return howItRuns
    }

    /// The source without markdown link syntax ("Jr. NBA Rookie Plan 5, 7").
    var sourceText: String {
        source.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
    }
}

/// A library item's place in a progression of one skill.
struct LibrarySeriesRef: Codable, Hashable {
    let name: String
    var nameZh: String? = nil
    /// 1 = easiest.
    let level: Int
    /// warmup | skills — where the levels go in a session plan.
    var block: String? = nil
    /// What the series builds (said once, on any level).
    var summary: String? = nil
    var summaryZh: String? = nil
}

/// One age tab: its guidance bullets.
struct LibraryTab: Codable, Hashable {
    let age: ActivityAge
    let title: String
    let guidance: [String]
    let titleZh: String?
    let guidanceZh: [String]?

    var localizedGuidance: [String] {
        if LocalizationManager.shared.currentLanguage == .chinese, let guidanceZh, guidanceZh.count == guidance.count {
            return guidanceZh
        }
        return guidance
    }
}

struct ActivityLibrary: Codable {
    let version: Int
    let tabs: [LibraryTab]
    let items: [LibraryActivity]

    static let shared: ActivityLibrary = {
        do {
            // Resources/ActivityLibrary.json, written by tools/library/gen.py
            // (it was a 2.4 MB string literal in a Swift file — build health).
            guard let url = Bundle.main.url(forResource: "ActivityLibrary", withExtension: "json") else {
                assertionFailure("Activity library is not in the bundle")
                return ActivityLibrary(version: 0, tabs: [], items: [])
            }
            return try JSONDecoder().decode(ActivityLibrary.self, from: Data(contentsOf: url))
        } catch {
            assertionFailure("Activity library failed to decode: \(error)")
            return ActivityLibrary(version: 0, tabs: [], items: [])
        }
    }()

    /// Tag every library drill carries, plus its own `library:<key>` tag.
    static let tag = "library"

    private static let byId: [UUID: LibraryActivity] = Dictionary(
        shared.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    /// The library row a drill was seeded from, if any.
    static func activity(forDrillId id: UUID) -> LibraryActivity? { byId[id] }

    /// Name-based (SHA-256) UUID, version 5 layout: the same key gives the same
    /// id on every device, so concurrent first launches seed the same record.
    static func drillId(forKey key: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("hoopwise.activity-library|" + key).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// Everything except rule options — what is seeded as drills.
    var plannable: [LibraryActivity] { items.filter { !$0.isRule && !$0.isRemoved } }

    func tab(_ age: ActivityAge) -> LibraryTab? { tabs.first { $0.age == age } }

    /// The library's own series (30 Nov 2026): items whose `series` names
    /// the same progression, easiest first, as series records with ids
    /// derived from the series name — every device seeds the same record.
    var series: [DrillItem] {
        var groups: [String: [LibraryActivity]] = [:]
        for item in items where !item.isRule && !item.isRemoved {
            if let ref = item.series { groups[ref.name, default: []].append(item) }
        }
        return groups.keys.sorted().compactMap { name in
            let levels = groups[name]!.sorted { $0.series!.level < $1.series!.level }
            guard levels.count >= 2 else { return nil }
            let first = levels[0].series!
            var s = DrillSeries(id: Self.drillId(forKey: "series|" + name), name: name,
                                levels: levels.map(\.id),
                                block: PhaseDrillEditing.Block(rawValue: first.block ?? "") ?? .warmup)
            s.nameZh = levels.compactMap { $0.series?.nameZh }.first
            s.summary = levels.compactMap { $0.series?.summary }.first ?? ""
            s.summaryZh = levels.compactMap { $0.series?.summaryZh }.first
            var drill = DrillItem(id: s.id, name: name, category: levels[0].type.category, tags: [Self.tag])
            drill = s.applied(to: drill)
            return drill
        }
    }

    /// The drill a library row becomes. Duration 8 min: FIBA puts each
    /// activity at 5–10 minutes (Start Coaching workbook p.26).
    static func drill(for activity: LibraryActivity, createdAt: Date = Date()) -> DrillItem {
        DrillItem(
            id: activity.id,
            name: activity.name,
            category: activity.type.category,
            difficulty: activity.age.difficulty,
            durationMinutes: 8,
            description: activity.howItRuns,
            instructions: activity.steps ?? [],
            keyPoints: activity.points ?? [],
            minPlayers: 1,
            variations: activity.variations ?? [],
            tags: [tag, "library:\(activity.key)", activity.age.plannerTag,
                   "block:\(activity.block.rawValue)", "type:\(activity.type.rawValue)",
                   "kind:\(activity.kind)"],
            createdAt: createdAt,
            updatedAt: createdAt)
    }
}

extension DrillItem {
    /// The library row this drill was seeded from, if it is a library drill.
    var libraryActivity: LibraryActivity? { ActivityLibrary.activity(forDrillId: id) }
    var isLibraryDrill: Bool { tags.contains(ActivityLibrary.tag) }
    /// Kept out of every list and picker: a series record (its levels are
    /// listed instead) or a library item that was dropped in the audit
    /// (its record stays so older plans still resolve).
    var isHiddenFromLibrary: Bool { isSeries || (libraryActivity?.isRemoved ?? false) }
}
