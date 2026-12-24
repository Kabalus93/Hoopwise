import Foundation

// MARK: - The Hoopsidian Guide (1 Dec 2026, Luther)
//
// A training curriculum: one skill ladder (eight areas × eight stages, from
// the USA Basketball curriculum), age rules with three tracks per age (C
// beginner, B intermediate, A elite), and per age and track a PATHWAY — one
// season of four phases of 20 sessions. A phase names RUNGS (one area at one
// stage), never drills; the age's rung map (its SLOTS) says which technical
// work and which game teach each rung, and the library items tagged for a rung
// are what a session shows. A slot without a library item is shown as empty —
// never filled with a guess.
//
// Bundled content, like the activity library: tools/guide/ is the source of
// truth and tools/guide/gen.py writes GuideData.swift. Nothing here is stored
// or synced; a class's place in its pathway lives with the class.

/// One area at one stage: "passing.3".
nonisolated struct GuideRung: Hashable, Comparable, CustomStringConvertible {
    let area: String
    let stage: Int

    init(area: String, stage: Int) {
        self.area = area
        self.stage = stage
    }

    init?(_ id: String) {
        let parts = id.split(separator: ".")
        guard parts.count == 2, let stage = Int(parts[1]), (1...8).contains(stage) else { return nil }
        self.init(area: String(parts[0]), stage: stage)
    }

    var id: String { "\(area).\(stage)" }
    var description: String { id }

    static func < (a: GuideRung, b: GuideRung) -> Bool {
        (Guide.areaOrder.firstIndex(of: a.area) ?? 99, a.stage) < (Guide.areaOrder.firstIndex(of: b.area) ?? 99, b.stage)
    }
}

/// A dose: "1 × 45 s", "3 × 10 passes", or the source's own words.
nonisolated struct GuideDose: Codable, Hashable {
    var sets: Int? = nil
    var seconds: Int? = nil
    var reps: Int? = nil
    var unit: String? = nil
    var unitZh: String? = nil
    var text: String? = nil
    var textZh: String? = nil

    func line(chinese: Bool) -> String {
        if let text { return chinese ? (textZh ?? text) : text }
        let n = sets ?? 1
        if let seconds {
            let time = seconds % 60 == 0 && seconds >= 60
                ? (chinese ? "\(seconds / 60)分钟" : "\(seconds / 60) min")
                : (chinese ? "\(seconds)秒" : "\(seconds) seconds")
            return "\(n) × \(time)"
        }
        if let reps {
            let u = chinese ? (unitZh ?? unit ?? "次") : (unit ?? "reps")
            return chinese ? "\(n) × \(reps)\(u)" : "\(n) × \(reps) \(u)"
        }
        return ""
    }
}

nonisolated struct Guide: Codable {
    let sources: [Source]
    let ladder: Ladder
    let ages: Ages
    let checks: Checks
    let slots: [SlotMap]
    let pathways: [Pathway]

    // MARK: Sources

    struct Source: Codable, Hashable {
        let id: String
        let title: String
        let url: String?
        let use: String
        let note: String?
        var isOriginal: Bool { id == "hoopwise" }
    }

    /// A citation: the source, what in it, and the page.
    struct Citation: Codable, Hashable {
        let source: String
        let ref: String?
        let page: String?
    }

    // MARK: Ladder

    struct Ladder: Codable {
        let source: String
        let note: String
        let levels: [String: [Int]]
        let areas: [Area]
    }

    struct Area: Codable, Hashable {
        let id: String
        let title: String
        /// Ball handling, footwork, passing, shooting, rebounding: the areas a
        /// track's stages apply to. Screening and the team areas follow the age.
        let individual: Bool
        let closedUntil: String?
        let entries: [Entry]
        var titleZh: String? = nil
        func title(chinese: Bool) -> String { chinese ? (titleZh ?? title) : title }
    }

    struct Entry: Codable, Hashable {
        let stages: [Int]
        let learns: String
        let detailPending: String?
        let empty: Bool?
        var learnsZh: String? = nil
        func learns(chinese: Bool) -> String { chinese ? (learnsZh ?? learns) : learns }
    }

    // MARK: Ages

    struct Ages: Codable {
        let note: String
        let session: Session
        let groups: [AgeGroup]
        let closedTactics: [String: Tactic]
        let trackTitles: [TrackTitle]
        let tracksNote: String
        let phaseTemplate: [PhasePurpose]
        let sessionsPerPhase: Int
    }

    struct Session: Codable {
        let minutes: Int
        let blocks: [Block]
        let note: String
    }

    struct Block: Codable, Hashable {
        /// routine | target | game
        let id: String
        let title: String
        let minutes: Int
        var titleZh: String? = nil
        func title(chinese: Bool) -> String { chinese ? (titleZh ?? title) : title }
    }

    struct AgeGroup: Codable, Hashable {
        let id: String
        let ages: [Int]
        let hoopwiseEquipment: String
        let federation: String
        let gameFormat: String
        let closed: [String]
        let benchmark: String?
        /// "C" → [entry, target]
        let tracks: [String: [Int]]
        let notes: [String]?
        var gameFormatZh: String? = nil
    }

    struct Tactic: Codable, Hashable {
        let title: String
        let area: String?
        let fromStage: Int?
    }

    struct TrackTitle: Codable, Hashable {
        let id: String
        let meaning: String
        var meaningZh: String? = nil
        func meaning(chinese: Bool) -> String { chinese ? (meaningZh ?? meaning) : meaning }
    }

    struct PhasePurpose: Codable, Hashable {
        let phase: Int
        let sessions: [Int]
        let purpose: String
    }

    // MARK: Checks

    struct Checks: Codable {
        let note: String
        let phaseChecks: [PhaseCheck]
        let teamRating: TeamRating
        let benchmark: Benchmark
        let testEveryWeeks: Int
    }

    struct PhaseCheck: Codable, Hashable {
        let area: String
        /// timeToFinish | madeOf | inTime | rating
        let measure: String
        let amount: Int?
        let unit: String?
        let what: String
        /// Unreviewed Chinese (1 Dec 2026).
        var whatZh: String? = nil
        let source: String
        let borrowed: Borrowed?

        func what(chinese: Bool) -> String { chinese ? (whatZh ?? what) : what }
    }

    struct Borrowed: Codable, Hashable {
        let source: String
        let page: String?
        let what: String
    }

    struct TeamRating: Codable {
        let scale: [String]
        let titles: [String]
        let what: String
        let source: String
    }

    struct Benchmark: Codable {
        let what: String
        let levels: [String: Int]
        let source: String
    }

    // MARK: Slots

    /// One age's rung map.
    struct SlotMap: Codable {
        let age: String
        let note: String
        let slots: [Slot]
        /// Drafted (2 Dec 2026), not yet reviewed by Luther.
        var draft: Bool? = nil
    }

    /// One rung (or a range of stages taught together) at one age: its
    /// technical work and its game.
    struct Slot: Codable, Hashable {
        let rungs: [String]
        let technical: Technical
        let game: Game?
        /// Why there is no game (never made up).
        let gap: String?

        var guideRungs: [GuideRung] { rungs.compactMap(GuideRung.init) }
    }

    struct Technical: Codable, Hashable {
        let text: String
        let sources: [Citation]
        let libraryKeys: [String]
        let gap: String?

        /// A slot whose library items are not written yet may leave
        /// `libraryKeys` out (the drafted age groups, 2 Dec 2026): it reads as
        /// none, never as a failure of the whole Guide.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            text = try c.decode(String.self, forKey: .text)
            sources = try c.decodeIfPresent([Citation].self, forKey: .sources) ?? []
            libraryKeys = try c.decodeIfPresent([String].self, forKey: .libraryKeys) ?? []
            gap = try c.decodeIfPresent(String.self, forKey: .gap)
        }
    }

    struct Game: Codable, Hashable {
        /// English name.
        let name: String
        /// The name in the source, to find the page.
        let nameSource: String
        let source: String
        let page: String?
        let libraryKey: String?
        let note: String?
    }

    // MARK: Pathways

    /// One season for one age at one track.
    struct Pathway: Codable, Hashable {
        let age: String
        let track: String
        let entry: Int
        let target: Int
        let summary: String
        let note: String?
        let phases: [Phase]
        var summaryZh: String? = nil
        /// Drafted (2 Dec 2026), not yet reviewed by Luther. U10's are his.
        var draft: Bool? = nil

        var title: String { "\(age) \(track)" }
        var isDraft: Bool { draft == true }
        var key: String { "\(age)-\(track)" }
    }

    struct Phase: Codable, Hashable {
        let phase: Int
        let purpose: String
        let entryTest: Bool?
        let exitTest: Bool?
        /// Block 2, one per session, rotating.
        let targets: [Target]
        let targetsNote: String?
        /// Block 3.
        let game: GameForm
        /// Block 1.
        let routine: [Routine]
        let checks: [String]
        var purposeZh: String? = nil
        var checksZh: [String]? = nil
        func purpose(chinese: Bool) -> String { chinese ? (purposeZh ?? purpose) : purpose }
        func checks(chinese: Bool) -> [String] {
            if chinese, let checksZh, checksZh.count == checks.count { return checksZh }
            return checks
        }
    }

    struct Target: Codable, Hashable {
        let rungs: [String]
        let text: String
        /// 1 or 2 when a rung is split across two phases ("first half").
        let part: Int?
        /// What this part covers.
        let covers: String?
        /// Repeats earlier rungs (not a new rung).
        let again: Bool?
        /// Only the rungs' games, not their technical work.
        let gamesOnly: Bool?
        /// How the program's words were read into rungs, when it took reading.
        let reading: String?

        var guideRungs: [GuideRung] { rungs.compactMap(GuideRung.init) }
    }

    struct Routine: Codable, Hashable {
        let rungs: [String]
        let text: String
        /// first | top: where in the series the routine starts.
        let from: String?
        let note: String?
        let part: Int?
        let reading: String?

        var guideRungs: [GuideRung] { rungs.compactMap(GuideRung.init) }
    }

    struct GameForm: Codable, Hashable {
        let text: String
        let teamRungs: [String]
        let teachingPoints: [String]?
        let forms: [Form]
    }

    struct Form: Codable, Hashable {
        /// The rung whose slot game is played.
        let rung: String
        let rule: String?
        /// The game is played without teaching its rung.
        let gameOnly: Bool?
    }
}

// MARK: - Lookups

nonisolated extension Guide {
    static let areaOrder = ["ballHandling", "footwork", "passing", "shooting", "rebounding",
                            "screening", "teamDefence", "teamOffence"]

    static let shared: Guide = {
        do {
            return try JSONDecoder().decode(Guide.self, from: Data(embeddedJSON.utf8))
        } catch {
            assertionFailure("Guide failed to decode: \(error)")
            return Guide(sources: [], ladder: Ladder(source: "", note: "", levels: [:], areas: []),
                         ages: Ages(note: "", session: Session(minutes: 90, blocks: [], note: ""), groups: [],
                                    closedTactics: [:], trackTitles: [], tracksNote: "", phaseTemplate: [], sessionsPerPhase: 20),
                         checks: Checks(note: "", phaseChecks: [], teamRating: TeamRating(scale: [], titles: [], what: "", source: ""),
                                        benchmark: Benchmark(what: "", levels: [:], source: ""), testEveryWeeks: 10),
                         slots: [], pathways: [])
        }
    }()

    func source(_ id: String) -> Source? { sources.first { $0.id == id } }

    /// "Ball handling 1–2" — a rung by its slot's stages at `age`.
    func rungLabel(_ rung: GuideRung, age: String, chinese: Bool) -> String {
        let title = area(rung.area)?.title(chinese: chinese) ?? rung.area
        let stages = (slot(for: rung, age: age)?.guideRungs ?? [rung]).filter { $0.area == rung.area }.map(\.stage).sorted()
        guard let lo = stages.first, let hi = stages.last, lo != hi else { return "\(title) \(rung.stage)" }
        return "\(title) \(lo)–\(hi)"
    }

    func trackTitle(_ track: String, chinese: Bool) -> String {
        let meaning = ages.trackTitles.first { $0.id == track }?.meaning(chinese: chinese) ?? ""
        return chinese ? "\(track)级 · \(meaning)" : "\(track) · \(meaning)"
    }
    func area(_ id: String) -> Area? { ladder.areas.first { $0.id == id } }
    func ageGroup(_ id: String) -> AgeGroup? { ages.groups.first { $0.id == id } }

    /// What the player learns at this rung.
    func entry(for rung: GuideRung) -> Entry? {
        area(rung.area)?.entries.first { $0.stages.contains(rung.stage) }
    }

    func pathway(age: String, track: String) -> Pathway? {
        pathways.first { $0.age == age && $0.track == track }
    }

    /// The slot that teaches `rung` at `age`, nil when the age has none.
    func slot(for rung: GuideRung, age: String) -> Slot? {
        slots.first { $0.age == age }?.slots.first { $0.rungs.contains(rung.id) }
    }

    /// The tactic the age closes for this rung, nil when it is open.
    func closedTactic(for rung: GuideRung, age: String) -> String? {
        guard let group = ageGroup(age) else { return nil }
        for id in group.closed {
            if let t = ages.closedTactics[id], t.area == rung.area, rung.stage >= (t.fromStage ?? 1) { return t.title }
        }
        if let a = area(rung.area), let until = a.closedUntil,
           let i = ages.groups.firstIndex(where: { $0.id == age }),
           let j = ages.groups.firstIndex(where: { $0.id == until }), i < j {
            return a.title
        }
        return nil
    }

    /// Every rung a phase uses, in ladder order.
    func rungs(in phase: Phase) -> [GuideRung] {
        let ids = phase.targets.flatMap(\.rungs) + phase.routine.flatMap(\.rungs)
            + phase.game.teamRungs + (phase.game.teachingPoints ?? []) + phase.game.forms.map(\.rung)
        return Array(Set(ids.compactMap(GuideRung.init))).sorted()
    }
}

extension Guide {
    /// Library items tagged for `rung` that suit `age` (an item with no
    /// `suits` suits the age it is filed under).
    func libraryItems(for rung: GuideRung, age: String, role: String? = nil,
                      in library: [LibraryActivity]) -> [LibraryActivity] {
        library.filter { item in
            guard !item.isRemoved, (item.rungs ?? []).contains(rung.id) else { return false }
            if let role, item.role != role { return false }
            if let suits = item.suits, !suits.isEmpty { return suits.contains(age) }
            return item.age.rawValue == age
        }
    }
}
