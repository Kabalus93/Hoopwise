import XCTest
import SwiftUI
import SwiftData
@testable import Hoopwise

/// The library cleaned, extended and illustrated (30 Nov 2026, Luther:
/// "accuracy comes before volume"): the audit's fields, reviewed edits kept
/// beside the bundled text, library series, and every diagram rendered.
@MainActor
final class LibraryAuditTests: XCTestCase {

    private var dm: SwiftDataManager!

    override func setUp() async throws {
        dm = SwiftDataManager.inMemoryForTesting()
    }

    private func sample(_ extra: String = "") throws -> LibraryActivity {
        let json = """
        {"key":"U8|routine|Test","age":"U8","block":"routine","type":"dribbling","kind":"activity",
         "name":"Test","nameZh":"测试","howItRuns":"Dribble.","howItRunsZh":"运球。","source":"Mini p.1",
         "steps":["One","Two"],"stepsZh":["一","二"],"points":["Eyes up"],"pointsZh":["抬头"]\(extra)}
        """
        return try JSONDecoder().decode(LibraryActivity.self, from: Data(json.utf8))
    }

    func testEveryItemDecodesWithTheAuditFieldsOptional() {
        let lib = ActivityLibrary.shared
        XCTAssertGreaterThanOrEqual(lib.items.count, 476)
        for item in lib.items {
            if let steps = item.steps, let zh = item.stepsZh { XCTAssertEqual(steps.count, zh.count, item.key) }
            if let points = item.points, let zh = item.pointsZh { XCTAssertEqual(points.count, zh.count, item.key) }
            if item.diagram != nil { XCTAssertNil(item.notDrawn, item.key) }
            XCTAssertTrue(["verified", "corrected", "unverifiable", "unchecked", nil].contains(item.verification), item.key)
        }
    }

    func testAGeneratedDiagramDecodes() throws {
        // What tools/library/gen.py writes: every list present, step ids, caption and text.
        let a = try sample(#","diagram":{"version":1,"court":"half","steps":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","caption":"","text":"","diagram":{"offense":[{"number":1,"at":{"x":7.5,"y":8}}],"defense":[],"actions":[],"notes":[],"balls":[1],"ball":1,"cones":[{"x":7.5,"y":4}]}}]}"#)
        XCTAssertEqual(a.diagram?.steps.count, 1)
        XCTAssertEqual(a.diagram?.steps.first?.diagram.cones.count, 1)
    }

    func testTheEditTagRoundTripsAndLaysOverTheLibrary() throws {
        let a = try sample()
        var edit = LibraryEdit()
        edit.steps = ["One", "Two", "Three"]
        edit.note = "the source has three steps"
        edit.by = "claude"
        edit.at = Date(timeIntervalSince1970: 1_800_000_000)
        let tags = DrillItem.tags(["library"], libraryEdit: edit)
        XCTAssertEqual(DrillItem.libraryEdit(in: tags), edit)
        let after = a.applying(edit)
        XCTAssertEqual(after.steps, ["One", "Two", "Three"])
        XCTAssertNil(after.stepsZh, "Chinese of a rewritten list no longer says the same thing")
        XCTAssertEqual(after.pointsZh, ["抬头"], "untouched lists keep their Chinese")
        XCTAssertEqual(DrillItem.tags(tags, libraryEdit: nil), ["library"], "nil removes the edit")
    }

    func testChineseInAnEditIsUnreviewed() throws {
        var a = try sample(#","zhReviewed":true"#)
        XCTAssertEqual(a.zhReviewed, true)
        var edit = LibraryEdit()
        edit.nameZh = "新名字"
        a = a.applying(edit)
        XCTAssertEqual(a.nameZh, "新名字")
        XCTAssertEqual(a.zhReviewed, false)
    }

    func testTheReseedKeepsAnEditAndCarriesTheSteps() throws {
        guard let item = ActivityLibrary.shared.plannable.first else { return XCTFail("empty library") }
        dm.syncActivityLibrary()
        var edit = LibraryEdit()
        edit.name = "Corrected name"
        dm.setLibraryEdit(item.id, edit)
        dm.syncActivityLibrary()
        let stored = try XCTUnwrap(dm.drills.first { $0.id == item.id })
        XCTAssertEqual(stored.libraryEdit?.name, "Corrected name")
        XCTAssertEqual(stored.libraryEntry?.name, "Corrected name")
        XCTAssertEqual(stored.instructions, item.steps ?? [])
        dm.setLibraryEdit(item.id, nil)
        XCTAssertNil(dm.drills.first { $0.id == item.id }?.libraryEdit)
    }

    func testLibrarySeriesAreSeededReadOnlyAndInOrder() throws {
        dm.syncActivityLibrary()
        for record in ActivityLibrary.shared.series {
            let series = try XCTUnwrap(DrillSeries(drill: record))
            XCTAssertTrue(series.isLibrary)
            XCTAssertGreaterThanOrEqual(series.levels.count, 2)
            let levels = series.levels.compactMap { ActivityLibrary.activity(forDrillId: $0)?.series?.level }
            XCTAssertEqual(levels, levels.sorted(), "easiest first")
            XCTAssertTrue(dm.drills.contains { $0.id == record.id }, "seeded")
        }
    }

    /// Renders every library diagram, step by step, so a checker can compare
    /// it with the source's figure. Writes only when the runner is given
    /// HOOPWISE_RENDER_LIBRARY=1 (TEST_RUNNER_HOOPWISE_RENDER_LIBRARY=1);
    /// prints the folder. Always checks each drawing renders.
    func testEveryDiagramRenders() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_LIBRARY"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("library-diagrams", isDirectory: true)
        if write {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        // HOOPWISE_RENDER_LIBRARY_JSON=<path> renders a freshly generated
        // library (tools/library/gen.py writes build/library-sources/
        // library.json) without rebuilding the app.
        var items = ActivityLibrary.shared.items
        if let path = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_LIBRARY_JSON"],
           let data = FileManager.default.contents(atPath: path) {
            items = try JSONDecoder().decode(ActivityLibrary.self, from: data).items
        }
        let only = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_ONLY"]
        var count = 0
        for item in items where only == nil || item.type.rawValue == only {
            guard let drawing = item.diagram else { continue }
            for (n, step) in drawing.steps.enumerated() {
                let width: CGFloat = 900
                let view = JournalPlayDiagramView(diagram: step.diagram, court: drawing.court)
                    .frame(width: width, height: width / JournalPlayCourt.aspectRatio(drawing.court))
                    .background(Color.white)
                    .environment(\.colorScheme, .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                let image = try XCTUnwrap(renderer.uiImage, item.key)
                count += 1
                if write {
                    let safe = item.key.replacingOccurrences(of: "|", with: "__")
                        .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "_")
                    try image.pngData()?.write(to: folder.appendingPathComponent("\(safe)__step\(n + 1).png"))
                }
            }
        }
        if write { print("LIBRARY-DIAGRAMS \(count) → \(folder.path)") }
    }
}
