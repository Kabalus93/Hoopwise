import Foundation

// WHAT A PLAY DOES (29 Nov 2026, Luther: "make play in the hub easier to
// navigate. arrange plays by what they do. Transitions, defense, dead ball
// (inbounds), set series, triggers, actions.. etc").
//
// Until then a play was filed by WHERE it is run — and twenty of his
// twenty-six plays sat under "Half court". A play now has a KIND (stored in
// the same `categoryRaw` string — no schema change) and every kind belongs to
// a GROUP, which is what the library, the plan picker and search arrange by.
//
// The old values ("transition", "halfCourt", "versusMan") are still in the
// store. They are never rewritten in bulk: `JournalPlayPurpose.resolve` reads
// one as the kind its name says ("Spain pick-and-roll" → an action), and the
// stored string changes only when the coach moves the play. A build from
// before this reads a new value as "Other".

/// What a play does. Stored on the play.
nonisolated enum JournalPlayCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case fastBreak
    case earlyOffense
    case pressBreak
    case setSeries
    case trigger
    case action
    case concept
    case motion
    case zoneOffense
    case baselineInbound
    case sidelineInbound
    case special
    case manDefense
    case zoneDefense
    case pressDefense
    case other

    var id: String { rawValue }

    var group: JournalPlayGroup {
        switch self {
        case .fastBreak, .earlyOffense, .pressBreak: .transition
        case .setSeries: .sets
        case .trigger: .triggers
        case .action: .actions
        case .concept: .concepts
        case .motion: .motion
        case .zoneOffense: .zone
        case .baselineInbound, .sidelineInbound, .special: .deadBall
        case .manDefense: .manDefense
        case .zoneDefense: .zoneDefense
        case .pressDefense: .pressDefense
        case .other: .other
        }
    }

    var label: JPString {
        switch self {
        case .fastBreak: "plays.kind.fastBreak"
        case .earlyOffense: "plays.kind.earlyOffense"
        case .pressBreak: "plays.kind.pressBreak"
        case .setSeries: "plays.group.sets"
        case .trigger: "plays.kind.trigger"
        case .action: "plays.kind.action"
        case .concept: "plays.kind.concept"
        case .motion: "plays.group.motion"
        case .zoneOffense: "plays.group.zone"
        case .baselineInbound: "Baseline inbound"
        case .sidelineInbound: "Sideline inbound"
        case .special: "plays.kind.special"
        case .manDefense: "plays.kind.manDefense"
        case .zoneDefense: "plays.kind.zoneDefense"
        case .pressDefense: "plays.kind.pressDefense"
        case .other: "Other"
        }
    }

    /// The name the Claude connector reads and writes.
    var connectorName: String {
        switch self {
        case .fastBreak: "fast_break"
        case .earlyOffense: "early_offense"
        case .pressBreak: "press_break"
        case .setSeries: "set_series"
        case .trigger: "trigger"
        case .action: "action"
        case .concept: "concept"
        case .motion: "motion"
        case .zoneOffense: "zone_offense"
        case .baselineInbound: "baseline_inbound"
        case .sidelineInbound: "sideline_inbound"
        case .special: "special"
        case .manDefense: "man_defense"
        case .zoneDefense: "zone_defense"
        case .pressDefense: "press_defense"
        case .other: "other"
        }
    }
}

/// The two halves of the library (30 Nov 2026, Luther: "2 big
/// subcategories: Defense and offense").
nonisolated enum JournalPlaySide: String, CaseIterable, Identifiable, Sendable {
    case offense
    case defense

    var id: String { rawValue }

    var title: JPString {
        switch self {
        case .offense: "plays.side.offense"
        case .defense: "plays.group.defense"
        }
    }

    var symbol: String {
        switch self {
        case .offense: "basketball"
        case .defense: "shield"
        }
    }

    var groups: [JournalPlayGroup] { JournalPlayGroup.allCases.filter { $0.side == self } }
}

/// The shelves of the library, in the order they are shown: the offense's,
/// then the defense's, then Other.
nonisolated enum JournalPlayGroup: String, CaseIterable, Identifiable, Sendable {
    case transition
    case sets
    case triggers
    case actions
    case concepts
    case motion
    case zone
    case deadBall
    case manDefense
    case zoneDefense
    case pressDefense
    case other

    var id: String { rawValue }

    /// Offense or defense; nil for Other.
    var side: JournalPlaySide? {
        switch self {
        case .manDefense, .zoneDefense, .pressDefense: .defense
        case .other: nil
        default: .offense
        }
    }

    /// Its kinds, in order. One kind: the group is not subdivided.
    var kinds: [JournalPlayCategory] { JournalPlayCategory.allCases.filter { $0.group == self } }

    var title: JPString {
        switch self {
        case .transition: "plays.group.transition"
        case .sets: "plays.group.sets"
        case .triggers: "plays.group.triggers"
        case .actions: "plays.group.actions"
        case .concepts: "plays.group.concepts"
        case .motion: "plays.group.motion"
        case .zone: "plays.group.zone"
        case .deadBall: "plays.group.deadBall"
        case .manDefense: "plays.group.manDefense"
        case .zoneDefense: "plays.group.zoneDefense"
        case .pressDefense: "plays.kind.pressDefense"
        case .other: "Other"
        }
    }

    /// One line saying what belongs here.
    var blurb: JPString {
        switch self {
        case .transition: "plays.blurb.transition"
        case .sets: "plays.blurb.sets"
        case .triggers: "plays.blurb.triggers"
        case .actions: "plays.blurb.actions"
        case .concepts: "plays.blurb.concepts"
        case .motion: "plays.blurb.motion"
        case .zone: "plays.blurb.zone"
        case .deadBall: "plays.blurb.deadBall"
        case .manDefense: "plays.blurb.manDefense"
        case .zoneDefense: "plays.blurb.zoneDefense"
        case .pressDefense: "plays.blurb.pressDefense"
        case .other: "plays.blurb.other"
        }
    }

    var symbol: String {
        switch self {
        case .transition: "hare"
        case .sets: "square.grid.2x2"
        case .triggers: "bolt"
        case .actions: "arrow.triangle.branch"
        case .concepts: "lightbulb"
        case .motion: "arrow.triangle.2.circlepath"
        case .zone: "hexagon"
        case .deadBall: "flag"
        case .manDefense: "person.2"
        case .zoneDefense: "square.split.2x2"
        case .pressDefense: "arrow.up.and.down.and.arrow.left.and.right"
        case .other: "tray"
        }
    }
}

/// One group of the library with the plays in it, kind by kind.
nonisolated struct JournalPlayShelf<Item>: Identifiable {
    let group: JournalPlayGroup
    /// Only the kinds that hold something, in the group's order.
    let kinds: [(kind: JournalPlayCategory, items: [Item])]

    var id: JournalPlayGroup { group }
    var count: Int { kinds.reduce(0) { $0 + $1.items.count } }
    var items: [Item] { kinds.flatMap(\.items) }

    /// `items` on their shelves: groups in library order, empty ones left
    /// out, each item's own order kept.
    static func shelves(_ items: [Item], category: (Item) -> JournalPlayCategory) -> [JournalPlayShelf<Item>] {
        let byKind = Dictionary(grouping: items, by: category)
        return JournalPlayGroup.allCases.compactMap { group in
            let kinds = group.kinds.compactMap { kind in byKind[kind].map { (kind: kind, items: $0) } }
            return kinds.isEmpty ? nil : JournalPlayShelf(group: group, kinds: kinds)
        }
    }
}

/// Reading a stored category — a kind, or one of the values from before
/// kinds — and saying what a play does from its name.
nonisolated enum JournalPlayPurpose {
    /// The starter plays, by key (their text may be Chinese).
    static let starters: [String: JournalPlayCategory] = [
        "numbered-break": .fastBreak,
        "zone-23": .zoneOffense,
        "23-stack": .baselineInbound,
        "box-1": .sidelineInbound,
        "5-out-cutters": .motion,
        "triangle": .motion,
        "horns": .setSeries,
    ]

    /// True for a value written before kinds: the play is placed by its name.
    static func isOld(_ raw: String) -> Bool { JournalPlayCategory(rawValue: raw) == nil }

    /// The kind a stored value stands for.
    static func resolve(raw: String, starterKey: String?, name: String, situation: String) -> JournalPlayCategory {
        if let kind = JournalPlayCategory(rawValue: raw) { return kind }
        if let starterKey, let kind = starters[starterKey] { return kind }
        return suggest(old: raw, name: name, situation: situation)
    }

    /// A category as the connector names it: a kind, or an old name
    /// ("half_court") read through the play's name. Nil when it is neither.
    static func named(_ text: String, name: String, situation: String) -> JournalPlayCategory? {
        let key = text.lowercased().filter { $0.isLetter || $0.isNumber }
        if let kind = JournalPlayCategory.allCases.first(where: {
            $0.rawValue.lowercased() == key || $0.connectorName.replacingOccurrences(of: "_", with: "") == key
        }) { return kind }
        let aliases: [String: JournalPlayCategory] = [
            "blob": .baselineInbound, "slob": .sidelineInbound, "ato": .special, "aftertimeout": .special,
            "sets": .setSeries, "set": .setSeries, "setplay": .setSeries, "triggers": .trigger, "entry": .trigger,
            "actions": .action, "concepts": .concept, "principle": .concept, "principles": .concept, "reads": .concept, "continuity": .motion, "motionoffense": .motion, "againstzone": .zoneOffense,
            "versuszone": .zoneOffense, "zone": .zoneOffense, "secondarybreak": .earlyOffense, "secondary": .earlyOffense,
            "primarybreak": .fastBreak, "press": .pressDefense, "mandefence": .manDefense, "zonedefence": .zoneDefense,
        ]
        if let kind = aliases[key] { return kind }
        let old: [String: String] = [
            "transition": "transition", "fastbreak": "transition", "halfcourt": "halfCourt",
            "versusman": "versusMan", "againstman": "versusMan", "againstmantoman": "versusMan", "man": "versusMan",
        ]
        guard let raw = old[key] else { return nil }
        return suggest(old: raw, name: name, situation: situation)
    }

    /// What `name` says the play does, or nil when the name says nothing
    /// (New play fills its picker from this while the coach types).
    static func fromName(_ name: String) -> JournalPlayCategory? { byName(Words(name)) }

    /// A play filed under an old value, placed by its name, then by when it
    /// is run. Nothing recognised: a set.
    static func suggest(old raw: String, name: String, situation: String) -> JournalPlayCategory {
        let n = Words(name), s = Words(situation)
        if raw == "transition" {
            if n.has(pressBreak) || s.has(["press", "紧逼"]) { return .pressBreak }
            if n.has(early) || s.has(early) { return .earlyOffense }
            return .fastBreak
        }
        return byName(n) ?? bySituation(s) ?? .setSeries
    }

    // MARK: - The words

    private static let pressBreak = ["press break", "press breaker", "破紧逼", "破全场紧逼"]
    private static let early = ["early offense", "early offence", "secondary", "secondary break", "drag", "double drag",
                                "pistol", "早期进攻", "二次进攻", "二次快攻"]
    private static let sets = ["horns", "box", "stack", "floppy", "elbow", "delay", "diamond", "1 4", "1 4 high", "1 4 low",
                               "elevator", "america", "牛角", "箱式", "盒子"]
    private static let motions = ["flex", "shuffle", "swing", "triangle", "princeton", "motion", "continuity", "5 out",
                                  "4 out", "read and react", "dribble drive", "wheel", "连续", "动态", "三角", "普林斯顿",
                                  "五外"]
    // Concepts (30 Nov 2026, Luther, a "Reaction to the ball inside" sheet):
    // principles and reactions the team plays by, not one called play.
    private static let concepts = ["concept", "concepts", "principle", "principles", "reaction", "reactions",
                                   "rules", "概念", "原则", "规则", "反应"]
    private static let triggers = ["zipper", "iverson", "ucla", "chin", "entry", "wide", "发动", "拉链"]
    private static let actions = ["pick and roll", "pick and pop", "pnr", "spain", "ram", "hammer", "chicago", "zoom",
                                  "flare", "stagger", "pin down", "pindown", "dho", "hand off", "handoff", "back screen",
                                  "cross screen", "screen the screener", "sts", "give and go", "pass and cut", "split",
                                  "veer", "ghost", "backdoor", "back door", "blind pig", "pinch post", "wedge", "rip",
                                  "exit", "传切", "挡拆", "掩护", "手递手", "反跑"]

    private static func byName(_ n: Words) -> JournalPlayCategory? {
        if n.has(pressBreak) { return .pressBreak }
        if n.has(["defense", "defence", "defensive", "防守"]) {
            if n.has(["press", "trap", "紧逼", "夹击"]) { return .pressDefense }
            if n.has(["zone", "matchup", "match up", "2 3", "3 2", "1 3 1", "1 2 2", "联防"]) { return .zoneDefense }
            return .manDefense
        }
        if n.has(["press", "trap", "紧逼", "夹击"]) { return .pressDefense }
        if n.has(["blob", "baseline out", "baseline inbound", "底线发球", "底线球"]) { return .baselineInbound }
        if n.has(["slob", "sideline out", "sideline inbound", "边线发球", "边线球"]) { return .sidelineInbound }
        if n.has(["ato", "time out", "timeout", "last shot", "buzzer", "end of game", "暂停后", "绝杀", "最后一攻"]) {
            return .special
        }
        if n.has(["inbound", "inbounds", "out of bounds", "发球", "界外球"]) { return .baselineInbound }
        if n.has(["fast break", "fastbreak", "primary break", "numbered break", "快攻"]) { return .fastBreak }
        if n.has(early) { return .earlyOffense }
        if n.has(["zone", "vs 2 3", "vs 3 2", "vs 1 3 1", "联防"]) { return .zoneOffense }
        if n.has(sets) { return .setSeries }
        if n.has(motions) { return .motion }
        if n.has(concepts) { return .concept }
        if n.has(triggers) { return .trigger }
        if n.has(actions) { return .action }
        return nil
    }

    private static func bySituation(_ s: Words) -> JournalPlayCategory? {
        if s.has(["baseline out of bounds", "blob", "底线发球"]) { return .baselineInbound }
        if s.has(["sideline out of bounds", "slob", "边线发球"]) { return .sidelineInbound }
        if s.has(["after a time out", "after a timeout", "last shot", "暂停后"]) { return .special }
        if s.has(["zone", "联防"]) { return .zoneOffense }
        if s.has(["continuity", "motion", "连续", "动态进攻"]) { return .motion }
        if s.has(["entry", "发动"]) { return .trigger }
        if s.has(["press", "紧逼"]) { return .pressBreak }
        if s.has(early) { return .earlyOffense }
        if s.has(["fast break", "transition", "快攻", "转换"]) { return .fastBreak }
        return nil
    }

    /// Text as whole words: "Spain pick-and-roll" holds "pick and roll" and
    /// "Program" does not hold "ram". Chinese is matched anywhere.
    private struct Words {
        let raw: String
        let padded: String

        init(_ text: String) {
            raw = text.lowercased()
            let folded = raw.folding(options: .diacriticInsensitive, locale: nil)
            let spaced = String(folded.map { $0.isLetter || $0.isNumber ? $0 : " " })
            padded = " " + spaced.split(separator: " ").joined(separator: " ") + " "
        }

        func has(_ words: [String]) -> Bool {
            words.contains { word in
                word.unicodeScalars.contains { $0.value > 0x2E7F } ? raw.contains(word) : padded.contains(" " + word + " ")
            }
        }
    }
}
