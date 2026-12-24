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

    func testOverlappingSpansEachKeepOneLane() {
        let boxes = screenshotRoutine()
        let places = GuidePhaseGrid.lanePlaces(boxes: boxes, stage: "routine", sessions: Array(1...5))
        XCTAssertEqual(places.count, 6)
        var laneByName: [String: Int] = [:]
        for place in places {
            laneByName[place.drillId] = place.lane
        }
        XCTAssertEqual(laneByName["Ball around the body|"], 0)
        XCTAssertEqual(laneByName["Toss, clap, catch|"], 1)
        XCTAssertEqual(laneByName["Ball between the ankles|"], 2)
        XCTAssertEqual(laneByName["Dribbling in a Linear Path|"], 3)
        XCTAssertEqual(laneByName["Around the knees, moving the feet|"], 2)
        XCTAssertEqual(laneByName["Figure 8 around the legs, no dribble|"], 2)
        for session in 1...5 {
            let covering = places.filter { $0.spanStart <= session && session <= $0.spanEnd }
            XCTAssertEqual(Set(covering.map(\.lane)).count, covering.count, "session \(session) shares a lane")
        }
        for place in places {
            XCTAssertEqual(places.filter { $0.key == place.key }.count, 1)
        }
    }

    func testAStretchStopsWhenTheLaneIsTaken() throws {
        let boxes = screenshotRoutine()
        let around = try XCTUnwrap(GuidePhaseGrid.box(boxes, session: 2, stage: "routine")?
            .drills.first { $0.name == "Around the knees, moving the feet" })
        let blockedLeft = GuidePhaseGrid.allowedStretch(boxes: boxes, stage: "routine", drill: around,
                                                        start: 1, end: 4, sessions: Array(1...5))
        XCTAssertEqual(blockedLeft.start, 2)
        XCTAssertEqual(blockedLeft.end, 4)
        let blockedRight = GuidePhaseGrid.allowedStretch(boxes: boxes, stage: "routine", drill: around,
                                                         start: 2, end: 5, sessions: Array(1...5))
        XCTAssertEqual(blockedRight.start, 2)
        XCTAssertEqual(blockedRight.end, 4)

        let only = [routineBox(session: 1, names: [("Alone", 1, 1)])]
            + (2...5).map { routineBox(session: $0, names: []) }
        let alone = try XCTUnwrap(GuidePhaseGrid.box(only, session: 1, stage: "routine")?.drills.first)
        let free = GuidePhaseGrid.allowedStretch(boxes: only, stage: "routine", drill: alone,
                                                 start: 1, end: 3, sessions: Array(1...5))
        XCTAssertEqual(free.start, 1)
        XCTAssertEqual(free.end, 3)
    }

    func testRulesSaveWithoutReplacingHandEditedGameOrOtherSessionRules() throws {
        let session = addSession(days: 1)
        dm.followGuide(programId: program.id, age: "U6", track: "C", phase: 1, replacePlanned: false)
        var edited = fresh(session)
        edited.curriculum.gameDrillIds = [UUID()]
        let manual = SessionRule(text: "Stay wide")
        edited.curriculum.rules.append(manual)
        dm.updateSessionEvent(edited)
        let current = try XCTUnwrap(dm.programs.first { $0.id == program.id })
        let before = GuidePhaseGrid.classBoxes(program: current, phase: 1, sessions: [fresh(session)], drills: [:])
        XCTAssertTrue(GuidePhaseGrid.box(before, session: 1, stage: "game")?.rules.contains(manual) == true)

        let key = GuidePhaseGridEdits.classPlace(programId: program.id, age: "U6", track: "C",
                                                 phase: 1, session: 1, stage: "rules")
        var edit = GuidePhaseGridReplacement(kind: .guide, through: 1)
        edit.ruleChanges = [.init(text: "No dribble", libraryKey: nil, removed: false)]
        dm.commitGuidePhaseGrid(edits: [key: edit], shape: .init(), age: "U6", track: "C")
        let saved = fresh(session).curriculum
        XCTAssertEqual(saved.gameDrillIds, edited.curriculum.gameDrillIds)
        XCTAssertTrue(saved.rules.contains(manual))
        XCTAssertEqual(saved.rules.filter { $0.text == "No dribble" }.count, 1)
        XCTAssertEqual(GuidePhaseGridEditStore.shared.edits[key]?.ruleChanges, edit.ruleChanges)
    }

    func testBatchRemovalKeepsOtherStagesAndLaterOccurrencesAndRejectsOverrides() throws {
        var boxes = [
            routineBox(session: 1, names: [("Repeat", 1, 2)]),
            routineBox(session: 2, names: [("Repeat", 1, 2), ("Cut", 2, 2), ("Keep", 2, 3)]),
            routineBox(session: 4, names: [("Repeat", 4, 4)]),
            routineBox(session: 1, names: [("Repeat", 1, 2)])
        ]
        boxes[3].stage = "target"
        let selection: Set<PhaseDrillSelection> = [
            .init(drillId: boxes[0].drills[0].id, stage: "routine", session: 1),
            .init(drillId: boxes[1].drills[1].id, stage: "routine", session: 2)
        ]
        let edits = try XCTUnwrap(PhaseDrillSelection.removals(selection, in: boxes, total: 4))
        XCTAssertEqual(edits.map { $0.0.session }, [1, 2])
        XCTAssertEqual(edits.first?.1.kind, .empty)
        XCTAssertEqual(edits.last?.1.drills.map(\.name), ["Keep"])
        XCTAssertEqual(edits.last?.1.drills.first?.through, 3)

        boxes[1].handChanged = true
        XCTAssertNil(PhaseDrillSelection.removals(selection, in: boxes, total: 4))
    }

    func testTheSameDrillInTwoSpansGetsTwoPlaces() {
        let boxes = [
            routineBox(session: 1, names: [("Repeat", 1, 2)]),
            routineBox(session: 2, names: [("Repeat", 1, 2)]),
            routineBox(session: 3, names: []),
            routineBox(session: 4, names: [("Repeat", 4, 4)]),
            routineBox(session: 5, names: [])
        ]
        let places = GuidePhaseGrid.lanePlaces(boxes: boxes, stage: "routine", sessions: Array(1...5))
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(Set(places.map(\.key)).count, 2)
        XCTAssertEqual(places.map(\.lane), [0, 0])
    }

    func testTheGuideFillGivesEveryChipItsOwnLane() {
        let boxes = GuidePhaseGrid.guideBoxes(age: "U6", track: "C", phase: 1)
        for stage in GuidePhaseGrid.stages {
            let places = GuidePhaseGrid.lanePlaces(boxes: boxes, stage: stage, sessions: Array(1...20))
            for session in 1...20 {
                let covering = places.filter { $0.spanStart <= session && session <= $0.spanEnd }
                XCTAssertEqual(Set(covering.map(\.lane)).count, covering.count, "\(stage) session \(session)")
            }
        }
    }

    /// The Mac plan that drew "Around the knees" over the session 1 chips:
    /// two spans across 1–5, two chips only in session 1, a span on 2–4, and a chip on session 5.
    private func screenshotRoutine() -> [GuidePhaseGrid.Box] {
        let across: [(String, Int, Int)] = [
            ("Ball around the body", 1, 5),
            ("Toss, clap, catch", 1, 5)
        ]
        return [
            routineBox(session: 1, names: across + [("Ball between the ankles", 1, 1), ("Dribbling in a Linear Path", 1, 1)]),
            routineBox(session: 2, names: across + [("Around the knees, moving the feet", 2, 4)]),
            routineBox(session: 3, names: across + [("Around the knees, moving the feet", 2, 4)]),
            routineBox(session: 4, names: across + [("Around the knees, moving the feet", 2, 4)]),
            routineBox(session: 5, names: across + [("Figure 8 around the legs, no dribble", 5, 5)])
        ]
    }

    private func routineBox(session: Int, names: [(String, Int, Int)]) -> GuidePhaseGrid.Box {
        let drills = names.map { GuidePhaseGrid.Drill(name: $0.0, spanStart: $0.1, spanEnd: $0.2) }
        return GuidePhaseGrid.Box(session: session, stage: "routine", drills: drills, empty: drills.isEmpty,
                                  spanStart: session, spanEnd: session, edited: true, handChanged: false)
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

    func testCompactRulesStayOnOneGridPage() throws {
        var facts = try XCTUnwrap(GuidePhaseGridFacts.guide(age: "U6", track: "C", phase: 1, chineseFirst: false))
        facts.chineseFirst = true
        facts.sessionFrom = 6
        facts.sessionTo = 10
        facts.boxes = []
        for n in 6...10 {
            for stage in ["routine", "target", "game"] {
                let lanes = stage == "game" ? 0 : 4
                var box = routineBox(session: n, names: (0..<lanes).map { ("Drill \($0)", n, n) })
                box.stage = stage
                if stage == "game" {
                    box.rules = ["不抢手中球", "走步宽松判罚", "进攻3秒内出手"].map { SessionRule(text: $0) }
                }
                facts.boxes.append(box)
            }
        }
        let pages = GuidePhaseGridRenderer.pages(facts)
        XCTAssertEqual(pages.count, 1)
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)))
        // PDFKit can extract Chinese glyphs as compatibility radicals.
        let text = try XCTUnwrap(pdf.string).precomposedStringWithCompatibilityMapping
        for rule in ["不抢手中球", "走步宽松判罚", "进攻3秒内出手"] {
            XCTAssertEqual(text.components(separatedBy: rule).count - 1, 5)
        }
        XCTAssertFalse(text.contains("待填写"))
        for i in facts.boxes.indices where facts.boxes[i].stage == "game" {
            let n = facts.boxes[i].session
            facts.boxes[i].drills = [.init(name: "3v3", spanStart: n, spanEnd: n)]
            facts.boxes[i].empty = false
        }
        XCTAssertEqual(GuidePhaseGridRenderer.pages(facts).count, 1)
    }

    func testPrintedGameRulesRespectRangeAndContinueWithoutDrills() throws {
        var facts = try XCTUnwrap(GuidePhaseGridFacts.guide(age: "U6", track: "C", phase: 1, chineseFirst: false))
        facts.sessionFrom = 6
        facts.sessionTo = 10
        facts.boxes = (6...11).map { n in
            var box = routineBox(session: n, names: [])
            box.stage = "game"
            box.rules = [SessionRule(text: n == 11 ? "ExcludedRule" : "No dribble")]
            return box
        }
        facts.boxes[1].drills = [.init(name: "Scrimmage", spanStart: 7, spanEnd: 7)]
        facts.boxes[1].empty = false
        facts.boxes[4].rules.append(SessionRule(text: String(repeating: "Rotate after passing. ", count: 60) + "LastCue"))
        for n in 6...10 {
            for stage in ["routine", "target"] {
                var box = routineBox(session: n, names: [("Warmup", n, n)])
                box.stage = stage
                facts.boxes.append(box)
            }
        }
        let pages = GuidePhaseGridRenderer.pages(facts)
        XCTAssertGreaterThan(pages.count, 1)
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)))
        let text = try XCTUnwrap(pdf.string)
        XCTAssertEqual(text.components(separatedBy: "No dribble").count - 1, 5)
        XCTAssertTrue(text.contains("Scrimmage"))
        XCTAssertTrue(text.contains("LastCue"))
        XCTAssertFalse(text.contains("ExcludedRule"))
        XCTAssertFalse(text.contains("Still to fill"))
        let translated = GuidePhaseGridRenderer.ruleRows([SessionRule(text: "No dribble")], chineseFirst: true, width: 140)
        XCTAssertTrue(translated.joined().contains("不许运球"))
    }

    func testAChosenStretchPrintsThoseSessionsAndTheStoredDrillText() throws {
        var facts = try XCTUnwrap(GuidePhaseGridFacts.guide(age: "U6", track: "A", phase: 1, chineseFirst: true))
        facts.sessionFrom = 6
        facts.sessionTo = 10
        let notes = GuidePhaseGridNotes.notes(boxes: facts.boxes, range: 6...10, drills: [])
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.contains { !$0.howItRuns.isEmpty })
        let pages = GuidePhaseGridRenderer.pages(facts, notes: notes)
        XCTAssertGreaterThanOrEqual(pages.count, 2)
        let pdf = try XCTUnwrap(PDFDocument(data: GuideSheetRenderer.pdf(pages, size: GuideSheetRenderer.landscapeSize)))
        XCTAssertEqual(pdf.pageCount, pages.count)
        let grid = try XCTUnwrap(pdf.page(at: 0)?.string) ?? ""
        XCTAssertTrue(grid.contains("6") && grid.contains("10"), grid)
        XCTAssertFalse(grid.contains("第 1–5 节") || grid.contains("Sessions 1–5"), grid)
        let notesText = (1..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        let sample = try XCTUnwrap(notes.first { !$0.howItRuns.isEmpty })
        XCTAssertTrue(notesText.contains("训练说明") || notesText.contains("DRILL NOTES")
                      || notesText.contains(sample.name) || notesText.contains(sample.nameZh ?? ""), notesText)
        XCTAssertFalse(notesText.contains("步骤") && notesText.contains("要点"))
        XCTAssertEqual(facts.fileStem, "PhasePlan_U6A_P1_S6-10")
        if let drawn = notes.first(where: { $0.drawing != nil }) {
            XCTAssertFalse(drawn.drawing?.steps.isEmpty ?? true)
        }
    }

    func testNotesKeepAStoredDiagramAndItsConsecutivePictures() throws {
        let drawn = try XCTUnwrap(ActivityLibrary.shared.items.first { ($0.diagram?.steps.count ?? 0) > 1 })
        let boxes = [
            GuidePhaseGrid.Box(session: 1, stage: "game", drills: [
                GuidePhaseGrid.Drill(name: drawn.name, nameZh: drawn.nameZh,
                                     drillId: drawn.id, libraryKey: drawn.key)
            ], empty: false, spanStart: 1, spanEnd: 1, edited: false, handChanged: false)
        ]
        let notes = GuidePhaseGridNotes.notes(boxes: boxes, range: 1...1, drills: [])
        let note = try XCTUnwrap(notes.first)
        XCTAssertEqual(note.drawing?.steps.count, drawn.diagram?.steps.count)
        XCTAssertGreaterThan(note.drawing?.steps.count ?? 0, 1)
        let plain = try XCTUnwrap(ActivityLibrary.shared.items.first { $0.name == "1-2-3 Stop" })
        XCTAssertNil(GuidePhaseGridNotes.drawing(record: nil, library: plain),
                     "a drill the library left undrawn stays without a picture")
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
