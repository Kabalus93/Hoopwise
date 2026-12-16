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
}
