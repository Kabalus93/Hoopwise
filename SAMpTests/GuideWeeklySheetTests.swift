import XCTest
import PDFKit
import SwiftUI
@testable import Hoopwise

/// The Guide's weekly sheet (16 Dec 2026): the pace (a week = that week's
/// sessions, 20 a phase) and the sheet itself (A4, real text, one level a page
/// or more). TEST_RUNNER_HOOPWISE_RENDER_WEEKLY=1 writes sample PDFs and pages
/// as PNGs and prints the folder.
@MainActor
final class GuideWeeklySheetTests: XCTestCase {

    private let g = Guide.shared

    func testAWeekIsThatWeeksSessionsAtTheGuidesPace() throws {
        let pathway = try XCTUnwrap(g.pathway(age: "U10", track: "C"))
        let per = g.ages.sessionsPerPhase
        XCTAssertEqual(per, 20)
        // Two a week: week 5 = sessions 9–10 of phase 1; week 11 = phase 2's first two.
        XCTAssertEqual(GuideWeekly.slots(week: 5, perWeek: 2, pathway: pathway, perPhase: per).map(\.session), [9, 10])
        XCTAssertEqual(GuideWeekly.slots(week: 11, perWeek: 2, pathway: pathway, perPhase: per).map(\.phase), [2, 2])
        XCTAssertEqual(GuideWeekly.slots(week: 11, perWeek: 2, pathway: pathway, perPhase: per).map(\.session), [1, 2])
        // Three a week: week 7 straddles phases 1 and 2.
        let w7 = GuideWeekly.slots(week: 7, perWeek: 3, pathway: pathway, perPhase: per)
        XCTAssertEqual(w7.map(\.phase), [1, 1, 2])
        XCTAssertEqual(w7.map(\.session), [19, 20, 1])
        // Once a week a phase is 20 weeks; the season ends after the last.
        XCTAssertEqual(GuideWeekly.weeks(pathway, perWeek: 1, perPhase: per), pathway.phases.count * 20)
        XCTAssertTrue(GuideWeekly.slots(week: pathway.phases.count * 20 + 1, perWeek: 1, pathway: pathway, perPhase: per).isEmpty)
        // A class in phase 2 with 9 held is in week 15 at two a week (its 30th session).
        XCTAssertEqual(GuideWeekly.week(ofPhase: 2, held: 9, perWeek: 2, perPhase: per), 15)
    }

    func testTheSheetIsA4WithEveryLevelAndRealText() throws {
        let settings = GuideWeeklySettings(age: "U10", tracks: ["C", "B", "A"], week: 5, weeks: 1, perWeek: 2, chineseFirst: true)
        let facts = GuideWeeklyFacts.make(settings)
        XCTAssertEqual(facts.levels.map(\.track), ["C", "B", "A"])
        for level in facts.levels {
            let rows = level.chunks.compactMap { c -> GuideWeeklyFacts.Row? in if case .row(let r) = c { return r } else { return nil } }
            XCTAssertTrue(rows.contains { $0.tag?.en == "Session 9" }, "Block 2 has a row a session")
            XCTAssertTrue(rows.contains { $0.tag?.en == "Session 10" })
            XCTAssertTrue(rows.contains { $0.goal.en == "Small game" }, "Block 1 ends with the coach's small game")
            XCTAssertTrue(rows.contains { $0.goal.en == "Look for" }, "Block 3")
            let blocks = level.chunks.filter { if case .block = $0 { return true } else { return false } }
            XCTAssertEqual(blocks.count, 3)
        }
        let pages = GuideWeeklyRenderer.pages(facts)
        XCTAssertGreaterThanOrEqual(pages.count, 3, "one level a page at least")
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(pages)))
        XCTAssertEqual(pdf.pageCount, pages.count)
        let page = try XCTUnwrap(pdf.page(at: 0))
        XCTAssertEqual(page.bounds(for: .mediaBox).size, CGSize(width: 595, height: 842))
        XCTAssertTrue(page.string?.contains("Week 5") == true, "text stays text")

        // A second week of the same phase repeats only Block 2.
        let two = GuideWeeklyFacts.make(GuideWeeklySettings(age: "U10", tracks: ["C"], week: 5, weeks: 2, perWeek: 2))
        let blocks = two.levels[0].chunks.filter { if case .block = $0 { return true } else { return false } }
        XCTAssertEqual(blocks.count, 4, "3 in week 5, Block 2 only in week 6")
        XCTAssertTrue(two.levels[0].chunks.contains { if case .note = $0 { return true } else { return false } })

        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_WEEKLY"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("guide-weekly", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            func write(_ name: String, _ f: GuideWeeklyFacts) throws {
                let pages = GuideWeeklyRenderer.pages(f)
                try GuideSheetRenderer.pdf(pages).write(to: dir.appendingPathComponent("\(name).pdf"))
                for (i, p) in pages.enumerated() {
                    let r = ImageRenderer(content: p); r.scale = 2
                    try r.uiImage?.pngData()?.write(to: dir.appendingPathComponent("\(name)-\(i + 1).png"))
                }
            }
            try write("u10-week5", facts)
            try write("u10c-weeks5-6", two)
            try write("u8-week5-en", GuideWeeklyFacts.make(GuideWeeklySettings(age: "U8", tracks: ["C", "B", "A"], week: 5, weeks: 1, perWeek: 2, chineseFirst: false)))
            try write("u8-week1", GuideWeeklyFacts.make(GuideWeeklySettings(age: "U8", tracks: ["B"], week: 1, weeks: 2, perWeek: 2)))
            print("GUIDE WEEKLY:", dir.path)
        }
    }

    // MARK: The coach's changes (16 Dec 2026)

    private func rows(_ f: GuideWeeklyFacts, _ track: Int = 0) -> [GuideWeeklyFacts.Row] {
        f.levels[track].chunks.compactMap { c -> GuideWeeklyFacts.Row? in if case .row(let r) = c { return r } else { return nil } }
    }

    func testTheCoachCanSwapRewriteRemoveAndRestore() throws {
        let settings = GuideWeeklySettings(age: "U10", tracks: ["C"], week: 5, weeks: 1, perWeek: 2)
        let plain = GuideWeeklyFacts.make(settings)
        let s9 = try XCTUnwrap(rows(plain).first { $0.tag?.en == "Session 9" })
        let new9 = try XCTUnwrap(s9.items.first { $0.role == .technical })
        let place = try XCTUnwrap(new9.place)
        XCTAssertTrue(place.hasPrefix("U10|C|p1|s9|"), place)

        // SWAP for a library drill: its name and key points take the place.
        let other = try XCTUnwrap(ActivityLibrary.shared.items.first { !$0.isRemoved && ($0.points ?? []).count >= 2 && $0.name != new9.text.en })
        let swap = GuideWeeklyReplacement(kind: .drill, name: other.name, nameZh: other.nameZh,
                                          points: Array(other.points!.prefix(2)), libraryKey: other.key)
        let swapped = GuideWeeklyFacts.make(settings, edits: [place: swap])
        let row9 = try XCTUnwrap(rows(swapped).first { $0.tag?.en == "Session 9" })
        let item = try XCTUnwrap(row9.items.first { $0.place == place })
        XCTAssertEqual(item.text.en, other.name)
        XCTAssertEqual(item.lead?.en, "New", "a swap keeps its lead")
        XCTAssertEqual(item.guideText, new9.text)
        XCTAssertTrue(row9.shownDetails.contains { $0.en == other.points![0] })
        XCTAssertFalse(row9.shownDetails.contains { new9.points.contains($0) && !other.points!.contains($0.en) },
                       "the Guide drill's key points left with it")
        // Session 10 reviews what session 9 now teaches.
        let row10 = try XCTUnwrap(rows(swapped).first { $0.tag?.en == "Session 10" })
        XCTAssertEqual(row10.items.first { $0.role == .review }?.text.en, other.name)

        // The place does not depend on the pace: at one a week, session 9 is week 9.
        let weekly = GuideWeeklyFacts.make(GuideWeeklySettings(age: "U10", tracks: ["C"], week: 9, weeks: 1, perWeek: 1),
                                           edits: [place: swap])
        XCTAssertTrue(rows(weekly).flatMap(\.items).contains { $0.text.en == other.name })

        // REWRITE in the coach's own words.
        let own = GuideWeeklyReplacement(kind: .text, name: "Two-ball dribble", nameZh: "双球运球", points: ["Eyes up"])
        let rewritten = GuideWeeklyFacts.make(settings, edits: [place: own])
        let ownItem = try XCTUnwrap(rows(rewritten).flatMap(\.items).first { $0.place == place })
        XCTAssertEqual(ownItem.text, GuideLine(en: "Two-ball dribble", zh: "双球运球"))
        XCTAssertEqual(ownItem.points.map(\.en), ["Eyes up"])

        // REMOVE: kept in the facts (so it can come back), not on the page.
        let removed = GuideWeeklyFacts.make(settings, edits: [place: GuideWeeklyReplacement(kind: .removed)])
        let gone = try XCTUnwrap(rows(removed).flatMap(\.items).first { $0.place == place })
        XCTAssertTrue(gone.removed)
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(GuideWeeklyRenderer.pages(removed))))
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined()
        XCTAssertFalse(text.contains(new9.text.en), "a removed item is not printed")

        // BACK TO THE GUIDE'S.
        let restored = GuideWeeklyFacts.make(settings, edits: [place: GuideWeeklyReplacement(kind: .guide)])
        XCTAssertEqual(rows(restored).flatMap(\.items).first { $0.place == place }, new9)

        // Routine, small game, Block 3 game and the coach rule can be changed too.
        let roles = Set(rows(plain).flatMap(\.items).filter { $0.place != nil }.map(\.role))
        XCTAssertTrue(roles.isSuperset(of: [.routine, .smallGame, .technical, .game, .coachRule]), "\(roles)")
    }

    func testTwoDevicesChangesMergeNewestWins() throws {
        let old = Date(timeIntervalSince1970: 1000), new = Date(timeIntervalSince1970: 2000)
        let a = GuideWeeklyEditsRecord(edits: ["x": GuideWeeklyReplacement(kind: .text, name: "A", editedAt: old),
                                               "y": GuideWeeklyReplacement(kind: .removed, editedAt: new)])
        let b = GuideWeeklyEditsRecord(edits: ["x": GuideWeeklyReplacement(kind: .guide, editedAt: new),
                                               "y": GuideWeeklyReplacement(kind: .text, name: "B", editedAt: old)])
        let merged = GuideWeeklyEdits.merged([a, b])
        XCTAssertEqual(merged["x"]?.kind, .guide, "back to the Guide's later wins over an older change")
        XCTAssertEqual(merged["y"]?.kind, .removed)
        // The caption round-trips.
        let caption = try XCTUnwrap(GuideWeeklyEdits.caption(a))
        XCTAssertEqual(GuideWeeklyEdits.decode(caption: caption), a)
    }

    func testTheWriterKeepsOneRowAndStoresTheChange() throws {
        let manager = SwiftDataManager.inMemoryForTesting()
        manager.setGuideWeeklyEdit("U10|C|p1|s9|a0", GuideWeeklyReplacement(kind: .text, name: "Mine"))
        manager.setGuideWeeklyEdit("U10|C|p1|smallgame", GuideWeeklyReplacement(kind: .removed))
        XCTAssertEqual(GuideWeeklyEditStore.shared.edits["U10|C|p1|s9|a0"]?.name, "Mine")
        XCTAssertEqual(GuideWeeklyEditStore.shared.changes(age: "U10").count, 2)
        manager.setGuideWeeklyEdit("U10|C|p1|s9|a0", GuideWeeklyReplacement(kind: .guide))
        XCTAssertEqual(GuideWeeklyEditStore.shared.changes(age: "U10").count, 1)
        manager.setGuideWeeklyEdit("U10|C|p1|smallgame", GuideWeeklyReplacement(kind: .guide))
    }
}
