import XCTest
import PDFKit
import SwiftUI
@testable import Hoopwise

/// The phase grid (22 Dec 2026): Guide fill as 20 × 3 boxes, edits on top,
/// class sessions rewritten only when the plan describes, parent wording.
@MainActor
final class GuidePhaseGridTests: XCTestCase {
    private var dm: SwiftDataManager!
    private var program: Program!
    private let now = Date()

    override func setUp() async throws {
        try await super.setUp()
        dm = SwiftDataManager.inMemoryForTesting()
        program = Program(name: "U6 Saturday", ageGroup: .u6)
        dm.addProgram(program)
        GuidePhaseGridEditStore.shared.set(edits: [:], shape: GuidePhaseGridShape())
    }

    override func tearDown() async throws {
        dm = nil; program = nil
        try await super.tearDown()
    }

    @discardableResult
    private func addSession(days: Double, status: SessionEventStatus = .scheduled) -> SessionEvent {
        let start = now.addingTimeInterval(days * 86_400)
        let s = SessionEvent(programId: program.id, title: "U6", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: status, attendeeIds: [])
        dm.addSessionEvent(s)
        return s
    }

    private func fresh(_ s: SessionEvent) -> SessionEvent { dm.sessionEvents.first { $0.id == s.id }! }

    func testTheGuideGridIsTwentySessionsOfThreeStagesFromTodaysFill() throws {
        let boxes = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1)
        XCTAssertEqual(boxes.count, 60)
        XCTAssertEqual(Set(boxes.map(\.session)), Set(1...20))
        XCTAssertEqual(Set(boxes.map(\.stage)), Set(GuidePhaseGrid.stages))
        let first = try XCTUnwrap(GuidePhaseGrid.box(boxes, session: 1, stage: "target"))
        XCTAssertFalse(first.drills.isEmpty, "U6 C phase 1 session 1 has a skill from today's Guide")
        let pathway = try XCTUnwrap(Guide.shared.pathway(age: "U6", track: "C"))
        let plan = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: 1, session: 1, library: ActivityLibrary.shared.items))
        XCTAssertEqual(first.drills.compactMap(\.libraryKey), plan.keys.skills)
    }

    func testAGuideEditWritesUpcomingUntouchedSessionsAndLeavesAHandChange() throws {
        let a = addSession(days: 1), b = addSession(days: 3)
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: false)
        var changed = fresh(b)
        changed.curriculum.warmupDrillIds.append(UUID())
        dm.updateSessionEvent(changed)
        let kept = fresh(b).curriculum

        let key = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.age == .u6 && !$0.isRemoved }?.key)
        let item = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.key == key })
        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "target", programId: nil,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [
                                    GuidePhaseGridDrill(name: item.name, nameZh: item.nameZh,
                                                        drillId: ActivityLibrary.drillId(forKey: key), libraryKey: key)
                                 ]), through: 2)

        XCTAssertEqual(fresh(a).curriculum.skillDrillIds.filter { id in
            !GuideCurriculum.checkIds(fresh(a).curriculum.guide?.checkAreas ?? []).contains(id)
        }, [ActivityLibrary.drillId(forKey: key)])
        XCTAssertTrue(GuideCurriculum.isUntouched(fresh(a).curriculum))
        XCTAssertEqual(fresh(b).curriculum, kept, "a session changed by hand is left alone")
        let shown = GuidePhaseGrid.classBoxes(program: dm.programs.first { $0.id == program.id }!, phase: 1,
                                              sessions: dm.sessionEvents,
                                              drills: Dictionary(dm.drills.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x }))
        XCTAssertEqual(GuidePhaseGrid.box(shown, session: 2, stage: "target")?.handChanged, true)
    }

    func testAClassEditStaysOnThatClassAndCanRewriteTheEditedStageOfAHandChange() throws {
        var other = Program(name: "U6 Sunday", ageGroup: .u6)
        dm.addProgram(other)
        let a = addSession(days: 1)
        let start = now.addingTimeInterval(2 * 86_400)
        let otherSession = SessionEvent(programId: other.id, title: "U6", date: start, startTime: start,
                                        endTime: start.addingTimeInterval(3600), status: .scheduled, attendeeIds: [])
        dm.addSessionEvent(otherSession)
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: false)
        dm.followGuide(programId: other.id, age: "U6", track: "C", phase: 1, replacePlanned: false)

        var changed = fresh(a)
        changed.curriculum.gameDrillIds.append(UUID())
        dm.updateSessionEvent(changed)

        let key = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.age == .u6 && $0.kind != "game" && !$0.isRemoved }?.key)
        let item = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.key == key })
        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "target", programId: program.id,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [
                                    GuidePhaseGridDrill(name: item.name, libraryKey: key)
                                 ]))

        let skills = fresh(a).curriculum.skillDrillIds.filter {
            !GuideCurriculum.checkIds(fresh(a).curriculum.guide?.checkAreas ?? []).contains($0)
        }
        XCTAssertEqual(skills, [ActivityLibrary.drillId(forKey: key)])
        XCTAssertFalse(GuideCurriculum.isUntouched(fresh(a).curriculum), "the other stages keep the hand change")
        let otherFresh = dm.sessionEvents.first { $0.id == otherSession.id }!
        XCTAssertNotEqual(otherFresh.curriculum.skillDrillIds, skills, "the other class is left as it was")
        other = dm.programs.first { $0.id == other.id }!
        _ = other
    }

    func testShorteningAStretchPutsTheLaterSessionsBack() throws {
        let a = addSession(days: 1), b = addSession(days: 3)
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: false)
        let key = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.age == .u6 && !$0.isRemoved }?.key)
        let item = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.key == key })
        let drill = GuidePhaseGridDrill(name: item.name, nameZh: item.nameZh,
                                        drillId: ActivityLibrary.drillId(forKey: key), libraryKey: key)
        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "target", programId: nil,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [drill]), through: 2)
        let stretched = [ActivityLibrary.drillId(forKey: key)]
        XCTAssertEqual(fresh(b).curriculum.skillDrillIds.filter {
            !GuideCurriculum.checkIds(fresh(b).curriculum.guide?.checkAreas ?? []).contains($0)
        }, stretched)

        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "target", programId: nil,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [drill]), through: 1)
        let pathway = try XCTUnwrap(Guide.shared.pathway(age: "U6", track: "C"))
        let fill = try XCTUnwrap(GuideFill.plan(pathway: pathway, phase: 1, session: 2, library: ActivityLibrary.shared.items))
        XCTAssertEqual(fresh(b).curriculum.skillDrillIds.filter {
            !GuideCurriculum.checkIds(fresh(b).curriculum.guide?.checkAreas ?? []).contains($0)
        }, fill.keys.skills.map(ActivityLibrary.drillId(forKey:)))
        XCTAssertEqual(fresh(a).curriculum.skillDrillIds.filter {
            !GuideCurriculum.checkIds(fresh(a).curriculum.guide?.checkAreas ?? []).contains($0)
        }, stretched)
        let boxes = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1)
        XCTAssertEqual(GuidePhaseGrid.box(boxes, session: 1, stage: "target")?.drills.first?.spanEnd, 1)
        XCTAssertEqual(GuidePhaseGrid.box(boxes, session: 2, stage: "target")?.edited, false)
    }

    func testAHeldSessionIsRewrittenWhenTheClassPlanIsSaved() throws {
        let held = addSession(days: -2, status: .completed)
        _ = addSession(days: 2)
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: false)
        var stored = fresh(held)
        let marker = UUID()
        stored.curriculum.warmupDrillIds = [marker]
        stored.curriculum.guide = GuideSessionRef(pathway: "U6-C", phase: 1, session: 1, warmupKeys: [marker.uuidString])
        dm.updateSessionEvent(stored)

        let key = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.age == .u6 && !$0.isRemoved }?.key)
        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "routine", programId: program.id,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [
                                    GuidePhaseGridDrill(name: "Held stays", libraryKey: key)
                                 ]))
        XCTAssertEqual(fresh(held).curriculum.warmupDrillIds, [ActivityLibrary.drillId(forKey: key)])
    }

    func testTheSameRoutineDrillFusesAcrossConsecutiveSessions() throws {
        let boxes = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1)
        let first = try XCTUnwrap(GuidePhaseGrid.box(boxes, session: 1, stage: "routine")?.drills.first)
        let second = try XCTUnwrap(GuidePhaseGrid.box(boxes, session: 2, stage: "routine")?.drills.first)
        XCTAssertEqual(first.libraryKey, second.libraryKey)
        XCTAssertEqual(first.spanStart, 1)
        XCTAssertGreaterThan(first.spanEnd, 1)
        XCTAssertEqual(second.spanStart, 1)
        XCTAssertEqual(second.spanEnd, first.spanEnd)
    }

    func testShrinkingAFusedDrillWorksFromEitherEdge() throws {
        let boxes = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1)
        let routine = try XCTUnwrap(GuidePhaseGrid.box(boxes, session: 1, stage: "routine")?.drills.first)
        XCTAssertGreaterThan(routine.spanEnd, 3)

        var right = GuidePhaseGridEditStore.shared.edits
        for item in GuidePhaseGrid.spanReplacements(boxes: boxes, drill: routine, stage: "routine", start: 1, end: 3) {
            right[GuidePhaseGridEdits.guidePlace(age: "U6", track: "C", phase: 1, session: item.session, stage: "routine")] = item.replacement
        }
        let afterRight = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1, edits: right)
        let kept = try XCTUnwrap(GuidePhaseGrid.box(afterRight, session: 1, stage: "routine")?.drills.first)
        XCTAssertEqual(kept.spanStart, 1)
        XCTAssertEqual(kept.spanEnd, 3)
        XCTAssertFalse(GuidePhaseGrid.box(afterRight, session: 4, stage: "routine")?.drills.contains { $0.libraryKey == routine.libraryKey } ?? true)

        var left = right
        let shrunk = try XCTUnwrap(GuidePhaseGrid.box(afterRight, session: 2, stage: "routine")?.drills.first { $0.libraryKey == routine.libraryKey })
        for item in GuidePhaseGrid.spanReplacements(boxes: afterRight, drill: shrunk, stage: "routine", start: 2, end: 3) {
            left[GuidePhaseGridEdits.guidePlace(age: "U6", track: "C", phase: 1, session: item.session, stage: "routine")] = item.replacement
        }
        let afterLeft = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1, edits: left)
        XCTAssertFalse(GuidePhaseGrid.box(afterLeft, session: 1, stage: "routine")?.drills.contains { $0.libraryKey == routine.libraryKey } ?? true)
        let moved = try XCTUnwrap(GuidePhaseGrid.box(afterLeft, session: 2, stage: "routine")?.drills.first { $0.libraryKey == routine.libraryKey })
        XCTAssertEqual(moved.spanStart, 2)
        XCTAssertEqual(moved.spanEnd, 3)
    }

    func testStretchingOneDrillLeavesTheLaterSessionsOtherDrills() throws {
        let key = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.age == .u6 && !$0.isRemoved }?.key)
        let item = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.key == key })
        let fill = try XCTUnwrap(GuidePhaseGrid.box(GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1),
                                                    session: 2, stage: "routine"))
        let stretched = GuidePhaseGridDrill(name: item.name, nameZh: item.nameZh,
                                            drillId: ActivityLibrary.drillId(forKey: key), libraryKey: key, through: 2)
        dm.setGuidePhaseGridEdit(age: "U6", track: "C", phase: 1, session: 1, stage: "routine", programId: nil,
                                 replacement: GuidePhaseGridReplacement(kind: .drills, drills: [stretched], through: 2))
        let later = try XCTUnwrap(GuidePhaseGrid.box(GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1),
                                                     session: 2, stage: "routine"))
        XCTAssertTrue(later.drills.contains { $0.libraryKey == key })
        XCTAssertEqual(later.drills.first { $0.libraryKey == key }?.spanStart, 1)
        XCTAssertGreaterThanOrEqual(later.drills.first { $0.libraryKey == key }?.spanEnd ?? 0, 2)
        for drill in fill.drills where drill.libraryKey != key {
            XCTAssertTrue(later.drills.contains { $0.libraryKey == drill.libraryKey }, drill.name)
        }
    }

    func testTheCoachPDFIsLandscapeAndKeepsEmptyBoxes() throws {
        let facts = try XCTUnwrap(GuidePhaseGridFacts.guide(age: "U6", track: "C", phase: 1, chineseFirst: true))
        let pages = GuidePhaseGridRenderer.pages(facts)
        XCTAssertEqual(pages.count, 4)
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)))
        XCTAssertEqual(pdf.pageCount, 4)
        let page = try XCTUnwrap(pdf.page(at: 0))
        XCTAssertEqual(page.bounds(for: .mediaBox).size, CGSize(width: 842, height: 595))
        let text = page.string ?? ""
        XCTAssertTrue(text.contains("阶段") || text.contains("Phase") || text.contains("U6"))
        XCTAssertTrue(text.contains("待填写") || text.contains("Still to fill") || facts.boxes.contains(where: \.stillToFill) == false
                      || text.contains("待填写"))
        XCTAssertFalse(text.contains("End-of-phase checks"))
        XCTAssertFalse(text.contains("阶段结束时的检查"))
        XCTAssertFalse(text.contains(pathwayPurposePrefix), text)
    }

    private var pathwayPurposePrefix: String {
        Guide.shared.pathway(age: "U6", track: "C")?.phases.first?.purpose ?? "Entry test"
    }

    func testTheParentGuideReadsTheGuidePurposeAndChecksNotTheInternalLine() throws {
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: true)
        _ = dm.alignGuidePhases(programId: program.id)
        let stored = try XCTUnwrap(dm.programs.first { $0.id == program.id })
        let input = ProgramGuideDocument.makeInput(program: stored, dataManager: dm, notes: ProgramGuideNotes(),
                                                   academyName: "Club", isChinese: false)
        XCTAssertFalse(input.phases.isEmpty)
        for phase in input.phases {
            XCTAssertFalse(GuidePhaseGrid.isInternalGuideSummary(phase.summary ?? ""), phase.summary ?? "")
            XCTAssertFalse((phase.summary ?? "").contains("phase 1 of 4"))
            XCTAssertTrue(phase.parentPhaseStory)
            XCTAssertFalse(phase.objectives.isEmpty, "the checks are the end goal")
        }
        let first = try XCTUnwrap(input.phases.first)
        let pathway = try XCTUnwrap(Guide.shared.pathway(age: "U6", track: "C"))
        XCTAssertEqual(first.summary, pathway.phases[0].purpose)
        XCTAssertEqual(first.objectives, pathway.phases[0].checks)
        XCTAssertLessThanOrEqual(first.learningSkills.count, 3)

        let url = try ProgramGuideDocument.renderPDF(input)
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(text.contains("What we are learning in this phase"))
        XCTAssertTrue(text.contains("The goal by the end of this phase"))
        XCTAssertTrue(text.contains(pathway.phases[0].purpose))
        XCTAssertTrue(text.contains(pathway.phases[0].checks[0]))
        XCTAssertFalse(text.contains("phase 1 of 4"))
        XCTAssertFalse(text.contains("Guide U6 C"))
    }
}
