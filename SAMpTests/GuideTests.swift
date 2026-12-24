import XCTest
@testable import Hoopwise

/// The Hoopsidian Guide's bundled content (tools/guide/ → GuideData.swift).
/// tools/guide/gen.py validates the content before it writes; these pin that
/// what the app decodes is whole and that the lookups answer from it.
final class GuideTests: XCTestCase {
    private var guide: Guide { Guide.shared }

    func testTheGuideDecodesWhole() {
        XCTAssertEqual(guide.ladder.areas.map(\.id), Guide.areaOrder)
        XCTAssertEqual(guide.ages.groups.map(\.id), ["U6", "U8", "U10", "U12", "U14", "U16"])
        XCTAssertEqual(guide.ages.session.blocks.map(\.minutes).reduce(0, +), 90)
        XCTAssertEqual(guide.ages.sessionsPerPhase, 20)
        // Every age group at every track (U10 Luther's, the rest drafted 2 Dec 2026).
        let all = Set(guide.ages.groups.flatMap { g in ["C", "B", "A"].map { "\(g.id) \($0)" } })
        XCTAssertEqual(Set(guide.pathways.map(\.title)), all)
        XCTAssertEqual(Set(guide.slots.map(\.age)), Set(guide.ages.groups.map(\.id)))
        XCTAssertTrue(guide.source("hoopwise")?.isOriginal == true)
    }

    func testEveryAreaCoversEveryStageOnce() {
        for area in guide.ladder.areas {
            XCTAssertEqual(area.entries.flatMap(\.stages).sorted(), Array(1...8), area.id)
        }
        XCTAssertEqual(guide.entry(for: GuideRung("passing.3")!)?.learns.hasPrefix("Stationary: wrap-around"), true)
        XCTAssertEqual(guide.entry(for: GuideRung("rebounding.2")!), guide.entry(for: GuideRung("rebounding.1")!),
                       "stages taught together share one entry")
    }

    func testRungsParse() {
        XCTAssertEqual(GuideRung("ballHandling.4"), GuideRung(area: "ballHandling", stage: 4))
        XCTAssertNil(GuideRung("ballHandling.9"))
        XCTAssertNil(GuideRung("ballHandling"))
        XCTAssertLessThan(GuideRung("ballHandling.5")!, GuideRung("footwork.1")!, "ladder order, then stage")
    }

    func testEveryRungAPathwayUsesHasASlotAndEverySourceIsListed() {
        let ids = Set(guide.sources.map(\.id))
        for p in guide.pathways {
            XCTAssertEqual([p.entry, p.target], guide.ageGroup(p.age)?.tracks[p.track], p.title)
            for phase in p.phases {
                for rung in guide.rungs(in: phase) {
                    XCTAssertNotNil(guide.slot(for: rung, age: p.age), "\(p.title) phase \(phase.phase): \(rung)")
                    XCTAssertNil(guide.closedTactic(for: rung, age: p.age), "\(p.title): \(rung) is closed")
                }
            }
        }
        for map in guide.slots {
            for slot in map.slots {
                XCTAssertTrue(slot.technical.sources.allSatisfy { ids.contains($0.source) }, slot.rungs.description)
                if let game = slot.game {
                    XCTAssertTrue(ids.contains(game.source), game.name)
                } else {
                    XCTAssertNotNil(slot.gap, "a missing game says why: \(slot.rungs)")
                }
            }
        }
    }

    func testTheU10CFirstPhaseIsAsWritten() throws {
        let phase = try XCTUnwrap(guide.pathway(age: "U10", track: "C")?.phases.first)
        XCTAssertEqual(phase.targets.map(\.rungs), [["ballHandling.1", "ballHandling.2"], ["footwork.1"], ["passing.1"], ["shooting.1"]])
        XCTAssertEqual(phase.game.teamRungs, ["teamOffence.1"])
        XCTAssertEqual(guide.slot(for: GuideRung("teamOffence.1")!, age: "U10")?.game?.nameSource, "Königsball/Turmball")
        XCTAssertEqual(guide.slot(for: GuideRung("ballHandling.2")!, age: "U10")?.game?.page, "70")
        XCTAssertEqual(phase.checks.count, 4)
    }

    func testClosedTacticsFollowTheAge() {
        XCTAssertEqual(guide.closedTactic(for: GuideRung("screening.3")!, age: "U10"), "Screens")
        XCTAssertNil(guide.closedTactic(for: GuideRung("screening.3")!, age: "U14"))
        XCTAssertEqual(guide.closedTactic(for: GuideRung("teamDefence.6")!, age: "U14"), "Zone defence")
        XCTAssertNil(guide.closedTactic(for: GuideRung("teamDefence.5")!, age: "U14"))
        XCTAssertNil(guide.closedTactic(for: GuideRung("teamDefence.6")!, age: "U16"))
    }

    func testRebounding5IsAnHonestGap() {
        let slot = guide.slot(for: GuideRung("rebounding.5")!, age: "U10")
        XCTAssertNotNil(slot)
        XCTAssertNil(slot?.game)
        XCTAssertNotNil(slot?.gap)
    }

    func testDosesRead() {
        XCTAssertEqual(GuideDose(sets: 1, seconds: 45).line(chinese: false), "1 × 45 seconds")
        XCTAssertEqual(GuideDose(sets: 3, reps: 10, unit: "passes", unitZh: "次传球").line(chinese: false), "3 × 10 passes")
        XCTAssertEqual(GuideDose(sets: 3, reps: 10, unit: "passes", unitZh: "次传球").line(chinese: true), "3 × 10次传球")
        XCTAssertEqual(GuideDose(seconds: 120).line(chinese: false), "1 × 2 min")
        XCTAssertEqual(GuideDose(text: "2 games to 8 makes").line(chinese: true), "2 games to 8 makes")
    }

    /// Batch 16 (1 Dec 2026): every slot U10 C phase 1 uses has its technical
    /// series and its game in the library, named by the slot and tagged for
    /// the rung at U10.
    func testU10CPhase1HasEverySlotFilled() throws {
        let library = ActivityLibrary.shared.items
        let keys = Set(library.map(\.key))
        let phase = try XCTUnwrap(guide.pathway(age: "U10", track: "C")?.phases.first)
        let rungs = (phase.targets.flatMap(\.rungs) + phase.game.teamRungs).compactMap(GuideRung.init)
        for rung in rungs {
            let slot = try XCTUnwrap(guide.slot(for: rung, age: "U10"), rung.id)
            XCTAssertFalse(slot.technical.libraryKeys.isEmpty, rung.id)
            XCTAssertTrue(slot.technical.libraryKeys.allSatisfy(keys.contains), rung.id)
            let game = try XCTUnwrap(slot.game?.libraryKey, rung.id)
            XCTAssertTrue(keys.contains(game), rung.id)
            XCTAssertFalse(guide.libraryItems(for: rung, age: "U10", role: "game", in: library).isEmpty, rung.id)
        }
        let series = library.filter { $0.series?.name == "Ball handling and the first dribble" }
        XCTAssertEqual(series.map { $0.series!.level }.sorted(), Array(1...7))
    }

    /// The U10 rung map is filled (batch 17): every slot names its technical
    /// work and its game, every key is in the library, and every session of
    /// U10 C, B and A fills with nothing empty except a slot the map itself
    /// leaves without a game (an honest gap, never a guess).
    func testTheU10RungMapIsFilledAndEverySessionFills() throws {
        let library = ActivityLibrary.shared.items
        let keys = Set(library.filter { !$0.isRemoved }.map(\.key))
        let map = try XCTUnwrap(guide.slots.first { $0.age == "U10" })
        for slot in map.slots {
            XCTAssertFalse(slot.technical.libraryKeys.isEmpty, "\(slot.rungs) has no technical work")
            for k in slot.technical.libraryKeys { XCTAssertTrue(keys.contains(k), "\(slot.rungs): \(k)") }
            if let game = slot.game {
                let key = try XCTUnwrap(game.libraryKey, "\(slot.rungs) game \(game.name) not in the library")
                XCTAssertTrue(keys.contains(key), "\(slot.rungs): \(key)")
            }
        }
        for track in ["C", "B", "A"] {
            let pathway = try XCTUnwrap(guide.pathway(age: "U10", track: track))
            for phase in pathway.phases {
                for n in 1...guide.ages.sessionsPerPhase {
                    let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: phase.phase, session: n, library: library))
                    let empties = plan.blocks.flatMap(\.activities).compactMap { a -> String? in
                        guard case .empty(let why) = a.content else { return nil }
                        let gap = a.rung.flatMap { guide.slot(for: $0, age: "U10") }.map { $0.game == nil && a.role == "game" } ?? false
                        return gap ? nil : "\(a.rung?.id ?? "?") \(a.role): \(why)"
                    }
                    XCTAssertEqual(empties, [], "U10 \(track) phase \(phase.phase) session \(n)")
                }
            }
        }
    }

    /// A slot's whole technical list, in the slot's order, is the ladder a
    /// class climbs; a slot naming one series reads as that series did.
    func testASlotsListIsTheLadderInItsOrder() throws {
        let library = ActivityLibrary.shared.items
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let slot = try XCTUnwrap(guide.slot(for: GuideRung(area: "ballHandling", stage: 1), age: "U10"))
        let ladder = GuideFill.ladder(slot, byKey: byKey)
        XCTAssertEqual(ladder.map(\.key), slot.technical.libraryKeys)
        XCTAssertEqual(ladder.compactMap { $0.series?.level }, Array(1...ladder.count), "batch 16's slot is one series in level order")
        XCTAssertEqual(GuideFill.ladderName(slot, levels: ladder, age: "U10"), "Ball handling and the first dribble")

        // A mixed slot (a lone drill, then a series) climbs in the slot's order
        // and is named after its rung.
        let lone = try XCTUnwrap(library.first { $0.series == nil && $0.rungs == nil && !$0.isRule })
        let json = """
        {"rungs": ["ballHandling.1", "ballHandling.2"], "technical": {"text": "t", "sources": [],
         "libraryKeys": ["\(lone.key)", "\(slot.technical.libraryKeys[0])", "\(slot.technical.libraryKeys[1])"]}}
        """
        let mixed = try JSONDecoder().decode(Guide.Slot.self, from: Data(json.utf8))
        let mixedLadder = GuideFill.ladder(mixed, byKey: byKey)
        XCTAssertEqual(mixedLadder.map(\.key), mixed.technical.libraryKeys)
        XCTAssertEqual(GuideFill.ladderName(mixed, levels: mixedLadder, age: "U10"),
                       guide.rungLabel(GuideRung(area: "ballHandling", stage: 1), age: "U10", chinese: false))
    }

    /// Every age group with pathways (U10 Luther's; the others drafted on
    /// 2 Dec 2026): every session of every phase fills. Where the library is
    /// complete (every age since batch 18) nothing is empty but a slot the map leaves
    /// without a game; drafted pathways are marked draft.
    func testEveryAgeGroupsSessionsFill() throws {
        let library = ActivityLibrary.shared.items
        let complete = Set(guide.ages.groups.map(\.id))   // every age's library is filled (2 Dec 2026)
        for pathway in guide.pathways {
            XCTAssertEqual(pathway.isDraft, pathway.age != "U10", "\(pathway.key): drafts are marked, U10 is Luther's")
            for phase in pathway.phases {
                for n in 1...guide.ages.sessionsPerPhase {
                    let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: phase.phase, session: n, library: library),
                                             "\(pathway.key) \(phase.phase).\(n)")
                    guard complete.contains(pathway.age) else { continue }
                    let empties = plan.blocks.flatMap(\.activities).compactMap { a -> String? in
                        guard case .empty(let why) = a.content else { return nil }
                        let gap = a.rung.flatMap { guide.slot(for: $0, age: pathway.age) }.map { $0.game == nil && a.role == "game" } ?? false
                        return gap ? nil : "\(a.rung?.id ?? "?") \(a.role): \(why)"
                    }
                    XCTAssertEqual(empties, [], "\(pathway.key) phase \(phase.phase) session \(n)")
                }
            }
        }
    }

    func testLibraryItemsFindTheirRungByAge() throws {
        let library = ActivityLibrary.shared.items
        // Every rung tag in the library names a real rung.
        for item in library {
            for r in item.rungs ?? [] { XCTAssertNotNil(GuideRung(r), "\(item.key): \(r)") }
        }
        // The lookup reads `suits`, else the age the item is filed under.
        var a = try XCTUnwrap(library.first { $0.age == .u8 })
        a.rungs = ["passing.1"]; a.role = "game"
        var b = try XCTUnwrap(library.first { $0.age == .u12 })
        b.rungs = ["passing.1"]; b.role = "technical"; b.suits = ["U10", "U12"]
        let rung = GuideRung("passing.1")!
        XCTAssertEqual(guide.libraryItems(for: rung, age: "U10", in: [a, b]).map(\.key), [b.key])
        XCTAssertEqual(guide.libraryItems(for: rung, age: "U8", in: [a, b]).map(\.key), [a.key])
        XCTAssertEqual(guide.libraryItems(for: rung, age: "U10", role: "game", in: [a, b]), [])
    }
}
