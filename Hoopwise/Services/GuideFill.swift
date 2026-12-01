import Foundation

// MARK: - Filling a session from the Guide (1 Dec 2026)
//
// The handoff's "How a session is filled", as a pure function: a class's
// pathway, its phase and its session number (1–20, held sessions only) give the
// three blocks. Nothing here is stored and nothing is guessed:
//   · Block 1, routine — the phase's routine rungs, each its slot's technical
//     SERIES at the level this class has reached (the coach raises it; a
//     routine marked "from the top" starts at the series' last level). The
//     coach adds a small game of their choice: shown as an open place.
//   · Block 2, new target — the phase's targets in order, one per session,
//     rotating: the slot's technical drill at the class's level, then its
//     paired game. A "games again" entry puts each of its rungs in turn, game
//     only.
//   · Block 3, game — the phase's game forms (each its rung's slot game), with
//     the team rung and any teaching point as what the coach looks for.
// A rung whose slot names nothing in the library — or a game the source does
// not have — comes back EMPTY with the reason, never substituted.
enum GuideFill {

    /// One place in a block.
    struct Activity: Hashable {
        enum Content: Hashable {
            /// A library activity.
            case item(key: String)
            /// Nothing yet; why.
            case empty(String)
            /// The coach picks (Block 1's small game).
            case coachChoice
        }
        var rung: GuideRung?
        /// "technical" | "game" | "smallGame"
        var role: String
        var content: Content
        /// The series this item is a level of, and where (level of levels).
        var seriesName: String? = nil
        var seriesLevel: Int? = nil
        var seriesLevels: Int? = nil
        /// What the rung's part covers ("first half: speed dribble, …").
        var covers: String? = nil
        /// A rule the game is played with.
        var rule: String? = nil

        var key: String? { if case .item(let k) = content { return k } else { return nil } }
        var isEmpty: Bool { if case .empty = content { return true } else { return false } }
    }

    struct Block: Hashable {
        /// routine | target | game (Guide.Block ids)
        var id: String
        var title: String
        var minutes: Int
        var activities: [Activity]
        /// Block 3: the team rungs and teaching points the coach looks for.
        var teachingPoints: [GuideRung] = []
    }

    struct Plan: Hashable {
        var pathway: String
        var phase: Int
        var session: Int
        var sessions: Int
        var blocks: [Block]
        var entryTest: Bool
        var exitTest: Bool
        /// The phase checks this session takes (an entry or exit test day):
        /// one rung per measured area, run with the GuideCheck drills.
        var checks: [GuideRung] = []

        var emptyCount: Int { blocks.flatMap(\.activities).filter(\.isEmpty).count }
    }

    /// The class's own state: the series level it has reached per rung (the
    /// coach raises it — "a series climbs only when the coach says so").
    struct ClassState: Hashable {
        var seriesLevel: [String: Int] = [:]   // rung id → level
    }

    /// The plan for `session` (1-based, clamped to the phase) of `phase`.
    static func plan(pathway: Guide.Pathway, phase number: Int, session: Int,
                     state: ClassState = ClassState(), guide: Guide = .shared,
                     library: [LibraryActivity]) -> Plan? {
        guard let phase = pathway.phases.first(where: { $0.phase == number }) else { return nil }
        let total = guide.ages.sessionsPerPhase
        let n = min(max(session, 1), total)
        let byKey = Dictionary(library.filter { !$0.isRemoved }.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let age = pathway.age

        func minutes(_ id: String) -> Int { guide.ages.session.blocks.first { $0.id == id }?.minutes ?? 30 }
        func title(_ id: String) -> String { guide.ages.session.blocks.first { $0.id == id }?.title ?? id }

        func series(_ slot: Guide.Slot) -> [LibraryActivity] { GuideFill.ladder(slot, byKey: byKey) }

        func technical(_ rung: GuideRung, from: String?, covers: String?) -> Activity {
            guard let slot = guide.slot(for: rung, age: age) else {
                return Activity(rung: rung, role: "technical", content: .empty("No slot for \(rung.id) at \(age)"))
            }
            let levels = series(slot)
            guard !levels.isEmpty else {
                return Activity(rung: rung, role: "technical",
                                content: .empty(slot.technical.gap ?? "Not in the library yet"), covers: covers)
            }
            let start = from == "top" ? levels.count : 1
            let reached = slot.rungs.compactMap { state.seriesLevel[$0] }.first
            let level = min(max(reached ?? start, 1), levels.count)
            let item = levels[level - 1]
            let one = levels.count > 1
            return Activity(rung: rung, role: "technical", content: .item(key: item.key),
                            seriesName: one ? GuideFill.ladderName(slot, levels: levels, age: age, guide: guide) : nil,
                            seriesLevel: one ? level : nil, seriesLevels: one ? levels.count : nil, covers: covers)
        }

        func game(_ rung: GuideRung, rule: String? = nil) -> Activity {
            guard let slot = guide.slot(for: rung, age: age) else {
                return Activity(rung: rung, role: "game", content: .empty("No slot for \(rung.id) at \(age)"))
            }
            guard let g = slot.game else {
                return Activity(rung: rung, role: "game", content: .empty(slot.gap ?? "No game"), rule: rule)
            }
            guard let key = g.libraryKey, byKey[key] != nil else {
                return Activity(rung: rung, role: "game",
                                content: .empty("Not in the library yet: \(g.name) (\(g.nameSource), p.\(g.page ?? "?"))"), rule: rule)
            }
            return Activity(rung: rung, role: "game", content: .item(key: key), rule: rule)
        }

        // Block 1 — one series per slot (rungs taught together share a slot).
        var routine: [Activity] = []
        var seenSlots = Set<[String]>()
        for r in phase.routine {
            for rung in r.guideRungs {
                let slotRungs = guide.slot(for: rung, age: age)?.rungs ?? [rung.id]
                guard seenSlots.insert(slotRungs).inserted else { continue }
                routine.append(technical(rung, from: r.from, covers: nil))
            }
        }
        routine.append(Activity(rung: nil, role: "smallGame", content: .coachChoice))

        // Block 2 — rotation over the targets; a games-again entry contributes
        // each of its rungs in turn.
        var turns: [(rung: GuideRung, gamesOnly: Bool, covers: String?)] = []
        for t in phase.targets {
            if t.gamesOnly == true {
                turns += t.guideRungs.map { ($0, true, nil) }
            } else if let first = t.guideRungs.first {
                turns.append((first, false, t.covers))
            }
        }
        var target: [Activity] = []
        if !turns.isEmpty {
            let turn = turns[(n - 1) % turns.count]
            if !turn.gamesOnly { target.append(technical(turn.rung, from: nil, covers: turn.covers)) }
            target.append(game(turn.rung))
        }

        // Block 3.
        let forms = phase.game.forms.compactMap { f in GuideRung(f.rung).map { game($0, rule: f.rule) } }
        let points = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)

        let entry = n == 1 && phase.entryTest == true
        let exit = n == total && phase.exitTest == true
        return Plan(pathway: pathway.title, phase: number, session: n, sessions: total,
                    blocks: [
                        Block(id: "routine", title: title("routine"), minutes: minutes("routine"), activities: routine),
                        Block(id: "target", title: title("target"), minutes: minutes("target"), activities: target),
                        Block(id: "game", title: title("game"), minutes: minutes("game"), activities: forms, teachingPoints: points),
                    ],
                    entryTest: entry, exitTest: exit,
                    checks: entry || exit ? GuideCheck.rungs(for: phase) : [])
    }
}

// MARK: - The series a phase climbs

extension GuideFill {
    /// One technical series the phase uses, with where the class stands on it.
    struct SeriesRow: Hashable, Identifiable {
        var rung: GuideRung
        var name: String
        var nameZh: String?
        var level: Int
        var levels: Int
        var id: String { rung.id }
        func title(chinese: Bool) -> String { chinese ? (nameZh ?? name) : name }
    }

    /// Every slot series the phase's routine and targets use, once each.
    static func seriesRows(pathway: Guide.Pathway, phase number: Int, state: ClassState,
                           guide: Guide = .shared, library: [LibraryActivity]) -> [SeriesRow] {
        guard let phase = pathway.phases.first(where: { $0.phase == number }) else { return [] }
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [SeriesRow] = []
        var seen = Set<[String]>()
        let entries: [(GuideRung, String?)] =
            phase.routine.flatMap { r in r.guideRungs.map { ($0, r.from) } }
            + phase.targets.filter { $0.gamesOnly != true }.compactMap { t in t.guideRungs.first.map { ($0, nil) } }
        for (rung, from) in entries {
            guard let slot = guide.slot(for: rung, age: pathway.age), seen.insert(slot.rungs).inserted else { continue }
            let ladder = ladder(slot, byKey: byKey)
            let levels = ladder.count
            guard levels > 1 else { continue }
            let key = slot.guideRungs.first ?? rung
            let start = from == "top" ? levels : 1
            let level = min(max(slot.rungs.compactMap { state.seriesLevel[$0] }.first ?? start, 1), levels)
            rows.append(SeriesRow(rung: key, name: ladderName(slot, levels: ladder, age: pathway.age, guide: guide),
                                  nameZh: ladderName(slot, levels: ladder, age: pathway.age, guide: guide, chinese: true),
                                  level: level, levels: levels))
        }
        return rows
    }

    /// A slot's technical LADDER: every item it names, in the slot's order —
    /// the order a class climbs (one step a level; "a series climbs only when
    /// the coach says so"). A slot naming one library series in level order
    /// (batch 16) reads exactly as that series did.
    static func ladder(_ slot: Guide.Slot, byKey: [String: LibraryActivity]) -> [LibraryActivity] {
        slot.technical.libraryKeys.compactMap { byKey[$0] }.filter { !$0.isRemoved }
    }

    /// What the ladder is called: its library series when every step is one
    /// series, else the rung ("Ball handling and dribbling 3").
    static func ladderName(_ slot: Guide.Slot, levels: [LibraryActivity], age: String, guide: Guide = .shared,
                           chinese: Bool = false) -> String {
        let names = Set(levels.compactMap { $0.series?.name })
        if names.count == 1, levels.allSatisfy({ $0.series != nil }), let s = levels.first?.series {
            return chinese ? (s.nameZh ?? s.name) : s.name
        }
        guard let rung = slot.guideRungs.first else { return "" }
        return guide.rungLabel(rung, age: age, chinese: chinese)
    }
}
