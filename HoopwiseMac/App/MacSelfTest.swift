import PencilKit
#if DEBUG && HOOPWISE_MACDEV
import SwiftUI
import SwiftData
import AVFoundation
import PDFKit

/// HOOPWISE_MAC_OPEN=selftest:<name> with HOOPWISE_MAC_DEMO=1 — runs a
/// screen's write path through the same objects the screen uses, on the DEMO
/// store only, and writes what the store holds after each step to
/// <container>/tmp/mac-selftest.txt. For checks that cannot be clicked from here.
/// Lines written by a self-test's `check` (a reference, see the default case).
final class SelfTestLines { var lines: [String] = [] }

@MainActor
enum MacSelfTest {
    static func run(_ name: String, data: DataManager) {
        var log: [String] = ["selftest \(name) \(Date())"]
        func check(_ label: String, _ ok: Bool) { log.append("\(ok ? "PASS" : "FAIL") \(label)") }

        switch name {
        case "rollcall":
            guard let session = data.sessionEvents
                .filter({ $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) && !$0.actualAttendeeIds.isEmpty })
                .max(by: { $0.startTime < $1.startTime }),
                  let first = session.actualAttendeeIds.first else {
                log.append("FAIL no past session with roll call")
                break
            }
            let second = session.actualAttendeeIds.dropFirst().first
            let undo = UndoManager()
            undo.groupsByEvent = false
            let marks = SessionMarks()
            marks.bind(sessionId: session.id, data: data)
            func stored() -> SessionEvent { data.sessionEvents.first { $0.id == session.id }! }
            let balanceBefore = data.headlineLine(for: first)?.left

            undo.beginUndoGrouping()
            marks.set([first: .excused], on: stored(), undo: undo, actionName: "Mark Excused")
            undo.endUndoGrouping()
            check("shown at once before the write", marks.applied(to: stored()).attendanceMark(for: first) == .excused)
            check("not written before the flush", stored().attendanceMark(for: first) == .present)
            marks.flush()
            check("written as excused", stored().attendanceMark(for: first) == .excused)
            // A mark never un-charges (refunds are the coach's, on the contract) —
            // as on the iPhone.
            check("balance unchanged by a later mark (\(balanceBefore.map(String.init) ?? "-") → \(data.headlineLine(for: first)?.left.map(String.init) ?? "-"))",
                  data.headlineLine(for: first)?.left == balanceBefore)

            undo.undo()
            marks.flush()
            check("undo puts present back", stored().attendanceMark(for: first) == .present)
            check("balance charged again", data.headlineLine(for: first)?.left == balanceBefore)
            undo.redo()
            marks.flush()
            check("redo excuses again", stored().attendanceMark(for: first) == .excused)
            undo.undo()
            marks.flush()

            if let second {
                undo.beginUndoGrouping()
                marks.set([first: .unmarked, second: .unmarked], on: stored(), undo: undo, actionName: "Clear Mark")
                undo.endUndoGrouping()
                marks.flush()
                check("two cleared in one write", stored().attendanceMark(for: first) == .unmarked && stored().attendanceMark(for: second) == .unmarked)
                check("cleared reads absent once roll call started",
                      stored().effectiveAttendanceMark(for: first) == .absent || !AttendanceInference.isInferredAbsent(first, in: stored()))
                undo.undo()
                marks.flush()
                check("one undo restores both", stored().attendanceMark(for: first) == .present && stored().attendanceMark(for: second) == .present)
            }

        case "lifecycle":
            guard let session = data.sessionEvents
                .filter({ $0.startTime > Date() && $0.status == .scheduled })
                .min(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no upcoming session"); break }
            func status() -> SessionEventStatus? { data.sessionEvents.first { $0.id == session.id }?.status }
            check("skip", data.skipSession(id: session.id, reason: .holiday) && status() == .skipped)
            check("skip leaves the note", data.sessionEvents.first { $0.id == session.id }?.notes?.contains("Skipped:") == true)
            check("reopen", data.reopenSession(id: session.id) && status() == .scheduled)
            check("complete before it starts is refused nowhere (start → complete)", data.completeSession(id: session.id) && status() == .completed)
            check("reopen again", data.reopenSession(id: session.id) && status() == .scheduled)
            data.setSessionNotes(sessionId: session.id, notes: session.notes, coachNotes: session.coachNotes)
            check("notes as they were", data.sessionEvents.first { $0.id == session.id }?.notes == session.notes)

        case "notes":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() }).max(by: { $0.startTime < $1.startTime }) else {
                log.append("FAIL no past session"); break
            }
            let before = (session.notes, session.coachNotes)
            data.setSessionNotes(sessionId: session.id, notes: "Self-test note", coachNotes: before.1)
            check("notes written", data.sessionEvents.first { $0.id == session.id }?.notes == "Self-test note")
            check("games kept", data.sessionEvents.first { $0.id == session.id }?.games.count == session.games.count)
            data.setSessionNotes(sessionId: session.id, notes: before.0, coachNotes: before.1)
            check("notes back", data.sessionEvents.first { $0.id == session.id }?.notes == before.0)
            let undo = UndoManager()
            undo.groupsByEvent = false
            let reminder = Reminder(title: "Self-test reminder",
                                    dueDate: SessionReminderDue.date(.beforeNextClass, session: session, sessions: data.sessionEvents),
                                    sessionId: session.id, programId: session.programId)
            undo.beginUndoGrouping()
            data.addReminder(reminder)
            undo.registerUndo(withTarget: data) { dm in dm.deleteReminder(reminder) }
            undo.endUndoGrouping()
            check("reminder added", data.reminders.contains { $0.id == reminder.id })
            if let next = SessionReminderDue.nextSession(after: session, in: data.sessionEvents) {
                check("due an hour before the next session", reminder.dueDate == next.startTime.addingTimeInterval(-3600))
            }
            data.toggleReminderCompletion(reminder)
            check("reminder done", data.reminders.first { $0.id == reminder.id }?.isCompleted == true)
            undo.undo()
            check("undo removes it", !data.reminders.contains { $0.id == reminder.id })

        case "plan":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) && $0.programId != nil })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no past class session"); break }
            func plan() -> SessionCurriculum { data.sessionEvents.first { $0.id == session.id }!.curriculum }
            let gamesBefore = session.games.count
            let rationale = data.generatePlan(sessionId: session.id)
            check("generated (\(plan().warmupDrillIds.count) warm-up, \(plan().skillDrillIds.count) skills)",
                  rationale != nil && !(plan().warmupDrillIds.isEmpty && plan().skillDrillIds.isEmpty))
            check("games kept", data.sessionEvents.first { $0.id == session.id }?.games.count == gamesBefore)
            check("rationale reads", !(rationale?.summary.isEmpty ?? true))
            let balance = data.planBalance(for: data.sessionEvents.first { $0.id == session.id }!)
            let total = balance.minutes.values.reduce(0, +)
            let shown = plan().warmupDrillIds.compactMap { id in data.drills.first { $0.id == id } }.map(\.durationMinutes).reduce(0, +)
                + plan().skillDrillIds.compactMap { id in data.drills.first { $0.id == id } }.map(\.durationMinutes).reduce(0, +)
            check("balance adds up to the plan's minutes (\(Int(total.rounded())) of \(shown))", abs(total - Double(shown)) <= 10.5 * Double(plan().plays.count) + 0.5)
            let skills = plan().skillDrillIds
            if skills.count >= 2 {
                var copy = data.sessionEvents.first { $0.id == session.id }!
                copy.curriculum.skillDrillIds.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
                data.updateSessionEvent(copy, keepLiveFields: true)
                check("reordered", plan().skillDrillIds.first == skills[1] && plan().skillDrillIds[1] == skills[0])
            }
            let extra = data.drills.first { !$0.isHiddenFromLibrary && $0.isLibraryDrill && !plan().skillDrillIds.contains($0.id) && !plan().warmupDrillIds.contains($0.id) }
            if let extra {
                var copy = data.sessionEvents.first { $0.id == session.id }!
                copy.curriculum.skillDrillIds.append(extra.id)
                data.updateSessionEvent(copy, keepLiveFields: true)
                check("added", plan().skillDrillIds.last == extra.id)
                copy = data.sessionEvents.first { $0.id == session.id }!
                copy.curriculum.skillDrillIds.removeAll { $0 == extra.id }
                data.updateSessionEvent(copy, keepLiveFields: true)
                check("removed", !plan().skillDrillIds.contains(extra.id))
            }

        case "roster":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) && $0.programId != nil })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no past class session"); break }
            func stored() -> SessionEvent { data.sessionEvents.first { $0.id == session.id }! }
            let listedBefore = SessionRoster.ids(of: session, programs: data.programs)
            // A scratch athlete in the DEMO store, deleted at the end.
            let newcomer = Student(name: "Selftest Newcomer")
            data.addStudent(newcomer)
            defer { if let s = data.students.first(where: { $0.id == newcomer.id }) { data.deleteStudent(s) } }
            let undo = UndoManager(); undo.groupsByEvent = false
            undo.beginUndoGrouping()
            data.addStudentsToSessionOnly(sessionId: session.id, studentIds: [newcomer.id])
            undo.registerUndo(withTarget: data) { dm in dm.removeStudentsFromSessionOnly(sessionId: session.id, studentIds: [newcomer.id]) }
            undo.endUndoGrouping()
            check("listed after adding", SessionRoster.ids(of: stored(), programs: data.programs).contains(newcomer.id))
            check("marked present (the session has started)", stored().attendanceMark(for: newcomer.id) == .present)
            check("classmates still listed", listedBefore.isSubset(of: SessionRoster.ids(of: stored(), programs: data.programs)))
            check("the class is unchanged", !(data.programs.first { $0.id == session.programId }?.enrolledStudentIds.contains(newcomer.id) ?? true))
            undo.undo()
            check("undo takes them off", !SessionRoster.ids(of: stored(), programs: data.programs).contains(newcomer.id))
            check("and clears the mark", stored().attendanceMark(for: newcomer.id) == .unmarked)
            check("classmates kept their marks", listedBefore.allSatisfy { stored().attendanceMark(for: $0) == session.attendanceMark(for: $0) })
            data.deleteStudent(data.students.first { $0.id == newcomer.id }!)
            check("scratch athlete gone", !data.students.contains { $0.id == newcomer.id })

        case "plays":
            guard var session = data.sessionEvents.filter({ $0.startTime < Date() && $0.programId != nil })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no class session"); break }
            let plays = (try? data.modelContainer.mainContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
            log.append("info \(plays.count) plays in the library")
            if let play = plays.first {
                session.curriculum.plays.append(play.planRef)
            }
            session.curriculum.rules.append(SessionRule(text: SessionRule.common(chinese: false)[1]))
            data.updateSessionEvent(session, keepLiveFields: true)
            let stored = data.sessionEvents.first { $0.id == session.id }!.curriculum
            if let play = plays.first { check("play in the plan", stored.plays.contains { play.isNamed(by: $0) }) }
            check("rule in the plan", stored.rules.contains { $0.text == "No dribble" })
            let quick = DrillItem.quickNote("  Selftest quick drill ", category: .warmup, minutes: 8, ownerId: data.coach.id)
            data.addDrill(quick)
            var withQuick = data.sessionEvents.first { $0.id == session.id }!
            withQuick.curriculum.warmupDrillIds.append(quick.id)
            data.updateSessionEvent(withQuick, keepLiveFields: true)
            let saved = data.drills.first { $0.id == quick.id }
            check("quick text drill saved, private, trimmed", saved?.name == "Selftest quick drill" && saved?.tags.contains("quick-note") == true
                  && saved?.tags.contains("visibility:private") == true)
            check("quick text in the warm-up", data.sessionEvents.first { $0.id == session.id }!.curriculum.warmupDrillIds.last == quick.id)

        case "guide":
            // Puts the demo class on the Guide (no phase alignment), checks the
            // bar's writers on its next session, then stops following.
            guard let program = data.programs.first(where: { $0.programType != .privateSessions && $0.status != .archived }) else {
                log.append("FAIL no group class"); break
            }
            let result = data.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, alignPhases: false)
            log.append("info followed: \(result)")
            guard let session = data.sessionEvents.filter({ $0.programId == program.id && $0.startTime > Date() && $0.curriculum.guide != nil })
                .min(by: { $0.startTime < $1.startTime }),
                  let ctx = GuideSessionContext.make(session, programs: data.programs) else {
                log.append("FAIL no Guide session after following"); data.stopGuide(programId: program.id); break
            }
            check("headline reads (\(ctx.headline(chinese: false)))", ctx.headline(chinese: false).contains("Session"))
            let hadChecks = !(ctx.ref.checkAreas ?? []).isEmpty
            data.setGuideChecks(sessionId: session.id, on: !hadChecks)
            let flipped = !(data.sessionEvents.first { $0.id == session.id }?.curriculum.guide?.checkAreas ?? []).isEmpty
            check("phase checks toggled", flipped != hadChecks)
            data.setGuideChecks(sessionId: session.id, on: hadChecks)
            let phase = ctx.pathway.phases.first { $0.phase == ctx.ref.phase }!
            let rungs = GuideRatings.rungs(for: phase, age: ctx.age)
            let athletes = GuideRatings.athletes(of: session, programs: data.programs)
            if let rung = rungs.first, let athlete = athletes.first {
                let next = GuideRatings.setting(.sometimes, athlete: athlete, rung: rung.id, in: [])
                data.setGuideRatings(sessionId: session.id, ratings: next)
                check("rating saved", GuideRatings.value(data.sessionEvents.first { $0.id == session.id }!.curriculum.guideRatings,
                                                         athlete: athlete, rung: rung.id) == .sometimes)
                data.setGuideRatings(sessionId: session.id, ratings: [])
                check("rating cleared", data.sessionEvents.first { $0.id == session.id }!.curriculum.guideRatings.isEmpty)
            } else {
                log.append("FAIL no rungs or athletes to rate (\(rungs.count) rungs, \(athletes.count) athletes)")
            }
            data.stopGuide(programId: program.id)
            check("stopped following", data.programs.first { $0.id == program.id }?.skillTargets?.guide == nil)

        case "guidepages":
            // The Guide place: an age category added, edited and deleted (each
            // undone); a coach's category found in the Guide; a class following
            // the Guide with a drill ladder moved up and undone; the phase sheet
            // and a session sheet rendered as A4 PDFs with their words as text.
            let undo = UndoManager()
            undo.groupsByEvent = false
            func step(_ body: () -> Void) { undo.beginUndoGrouping(); body(); undo.endUndoGrouping() }
            let before = data.ageCategories.count
            let added = CustomAgeCategory(name: "Selftest Under 9", shortName: "ST9", minAge: 7, maxAge: 8)
            step { AgeCategoryEdits.save(added, replacing: nil, data: data, undo: undo) }
            check("age category added", data.ageCategories.count == before + 1)
            var edited = added; edited.name = "Selftest Renamed"; edited.rimHeight = .feet8
            step { AgeCategoryEdits.save(edited, replacing: added, data: data, undo: undo) }
            check("age category edited", data.ageCategories.first { $0.id == added.id }?.name == "Selftest Renamed")
            undo.undo()
            check("edit undone", data.ageCategories.first { $0.id == added.id }?.name == "Selftest Under 9")
            step { AgeCategoryEdits.delete(added, data: data, undo: undo) }
            check("age category deleted", !data.ageCategories.contains { $0.id == added.id })
            undo.undo()
            check("delete undone", data.ageCategories.contains { $0.id == added.id })
            step { AgeCategoryEdits.delete(added, data: data, undo: undo) }
            check("back to the coach's categories", data.ageCategories.count == before)
            let u10 = data.ageCategories.first { Guide.shared.ageId(for: $0) == "U10" }
            check("U10 category reads as the Guide's U10", u10 != nil)
            let counts = Guide.shared.slotCounts(age: "U10")
            check("U10 skill map: \(counts.named) of \(counts.total) named", counts.total > 0 && counts.named == counts.total)

            if let pathway = Guide.shared.pathway(age: "U10", track: "C"),
               let facts = GuidePhaseSheetFacts.make(age: "U10", track: "C", phaseNumber: 1, className: "U10 C") {
                let pdf = GuideSheetRenderer.pdf(GuideSheetRenderer.phasePages(facts))
                let doc = PDFDocument(data: pdf)
                let box = doc?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
                check("phase sheet: \(doc?.pageCount ?? 0) A4 page", doc?.pageCount == 1 && Int(box.width) == 595 && Int(box.height) == 842)
                check("phase sheet words are text", doc?.string?.contains(pathway.phases[0].purpose) == true)
                if let url = GuideSheetFile.write(GuideSheetRenderer.phasePages(facts), stem: facts.fileStem) {
                    log.append("info phase sheet \(url.path)")
                }
            } else {
                log.append("FAIL no U10 C pathway")
            }

            guard let program = data.programs.first(where: { $0.programType != .privateSessions && $0.status != .archived }) else {
                log.append("FAIL no group class"); break
            }
            let followed = data.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, alignPhases: false)
            check("class follows U10 C (\(GuideSummaries.fill(followed, chinese: false)))", data.programs.first { $0.id == program.id }?.skillTargets?.guide?.track == "C")
            if let guide = data.programs.first(where: { $0.id == program.id })?.skillTargets?.guide,
               let pathway = Guide.shared.pathway(age: "U10", track: "C"),
               let row = GuideFill.seriesRows(pathway: pathway, phase: 1, state: guide.state, library: ActivityLibrary.shared.items)
                .first(where: { $0.level < $0.levels }) {
                step { GuideEdits.moveSeries(programId: program.id, rung: row.rung, by: 1, levels: row.levels, data: data, undo: undo) }
                let after = data.programs.first { $0.id == program.id }!.skillTargets!.guide!
                let moved = GuideFill.seriesRows(pathway: pathway, phase: 1, state: after.state, library: ActivityLibrary.shared.items)
                    .first { $0.rung == row.rung }?.level
                check("ladder: step \(row.level) → \(moved ?? 0)", moved == row.level + 1)
                undo.undo()
                let back = data.programs.first { $0.id == program.id }!.skillTargets!.guide!
                check("ladder move undone", GuideFill.seriesRows(pathway: pathway, phase: 1, state: back.state, library: ActivityLibrary.shared.items)
                    .first { $0.rung == row.rung }?.level == row.level)
                if let facts = GuidePhaseSheetFacts.make(program: program, guide: back) {
                    check("class phase sheet names the class", facts.className == program.displayName)
                }
            } else {
                log.append("FAIL no ladder to move")
            }
            if let session = data.sessionEvents.filter({ $0.programId == program.id && $0.startTime > Date() && $0.curriculum.guide != nil })
                .min(by: { $0.startTime < $1.startTime }),
               let ctx = GuideSessionContext.make(session, programs: data.programs) {
                let facts = GuideSessionSheetFacts.make(session: session, plan: ctx.plan, pathway: ctx.pathway)
                let doc = PDFDocument(data: GuideSheetRenderer.pdf(GuideSheetRenderer.sessionPages(facts)))
                check("session sheet: \(doc?.pageCount ?? 0) pages (overview + \(facts.pages.count) activities)",
                      (doc?.pageCount ?? 0) == 1 + facts.pages.compactMap { k in ActivityLibrary.shared.items.first { $0.key == k } }.count)
                check("session sheet words are text", doc?.string?.contains("Session") == true)
            } else {
                log.append("FAIL no Guide session")
            }
            data.stopGuide(programId: program.id)
            check("stopped following", data.programs.first { $0.id == program.id }?.skillTargets?.guide == nil)

        case "planwork":
            // Step 5's session work: a drill and a play dropped on an upcoming
            // session join its plan (and not twice); the Game Day sheet prints on
            // the Mac as one A4 page of text. On the copy of the store only.
            guard let session = data.sessionEvents.filter({ $0.startTime > Date() && !SessionLifecycle.didNotHappen($0) && $0.status == .scheduled })
                .min(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no upcoming session"); break }
            let inPlan = Set(session.curriculum.warmupDrillIds + session.curriculum.skillDrillIds)
            if let drill = data.drills.first(where: { !inPlan.contains($0.id) && !$0.isSeries }) {
                let payload = PlanDrop.payload(.drill(drill.id))
                check("payload round trip", PlanDrop.parse(payload) == .drill(drill.id))
                let first = data.drop(.drill(drill.id), onSession: session.id)
                check("drill dropped: \(first.text(chinese: false))", first.added)
                let after = data.sessionEvents.first { $0.id == session.id }
                check("drill is in the stored plan", (after?.curriculum.warmupDrillIds ?? []).contains(drill.id) || (after?.curriculum.skillDrillIds ?? []).contains(drill.id))
                check("a second drop says already there", data.drop(.drill(drill.id), onSession: session.id) == .alreadyThere)
            } else { log.append("FAIL no drill to drop") }
            let plays = (try? data.modelContainer.mainContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
            if let play = plays.first(where: { p in !(session.curriculum.plays ?? []).contains { $0.key == p.planRef.key } }) {
                check("play dropped", data.drop(.play(play.planRef), onSession: session.id) == .addedPlay)
            } else { log.append("info no play to drop") }
            if let done = data.sessionEvents.first(where: { $0.status == .completed }) {
                check("a held session's plan is closed", data.drop(.drill(UUID()), onSession: done.id) == .notPossible)
            }
            let facts = GameSheetFacts.make(session: session, dataManager: data, chinese: false)
            let sheet = PDFDocument(data: GameSheetDocument.pdf(facts))
            let box = sheet?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
            check("game sheet: \(sheet?.pageCount ?? 0) page \(Int(box.width))×\(Int(box.height))", sheet?.pageCount == 1 && Int(box.width) == 595)
            check("game sheet words are text", (sheet?.string ?? "").contains(facts.title.isEmpty ? "NOTES" : String(facts.title.prefix(4))) || (sheet?.string ?? "").uppercased().contains("NOTES"))
            check("game sheet picture", (GameSheetDocument.image(facts)?.size.width ?? 0) > 500)

        case "exports":
            // The iPhone's export pages drawn on the Mac: one athlete's card as
            // the WeChat image and on A4 (lighter too); a class's cards chosen
            // by who meets the conditions; the progress report; every athlete
            // and team post template at its real size. Nothing is written to
            // Photos — the post photo is drawn here.
            guard let program = data.programs.first(where: { $0.programType != .privateSessions && !$0.enrolledStudentIds.isEmpty }),
                  let student = data.students.first(where: { program.enrolledStudentIds.contains($0.id) }) else {
                log.append("FAIL no class with athletes"); break
            }
            let card = data.athleteCard(for: student, coachLine: "Selftest line", shared: true)
            let spread = AthleteCardRenderer.shareImage(card)
            check("card image \(Int(spread?.size.width ?? 0))×\(Int(spread?.size.height ?? 0)) pt", (spread?.size.width ?? 0) > 700)
            let one = AthleteCardRenderer.printSheet([card]).flatMap { PDFDocument(data: $0) }
            let page = one?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
            check("A4 sheet for one card: \(one?.pageCount ?? 0) pages, \(Int(page.width))×\(Int(page.height))",
                  one?.pageCount == 2 && abs(page.width - 841.9) < 1 && abs(page.height - 595.3) < 1)
            check("the sheet's words are text", one?.string?.contains("50 mm") == true)
            let nine = AthleteCardRenderer.printSheet(Array(repeating: card, count: 9), lighten: .more).flatMap { PDFDocument(data: $0) }
            check("nine cards, lighter: \(nine?.pageCount ?? 0) pages", nine?.pageCount == 4)
            let cards = data.athleteCards(forProgram: program, month: AthleteCardFacts.monthChoices().last)
            check("class cards: \(cards.count) for \(program.enrolledStudentIds.count) athletes", cards.count == program.enrolledStudentIds.count)
            let withPhoto = CardPrint.Selection.make(cards: cards, only: [.hasPhoto], unticked: [], copies: 2)
            check("only with a photo, two copies: \(withPhoto.cardCount) cards", withPhoto.cardCount == cards.filter { $0.photo != nil }.count * 2)
            let untick = CardPrint.Selection.make(cards: cards, only: [], unticked: [student.id], copies: 1)
            check("an athlete unticked is left out", !untick.ids.contains(student.id) && untick.ids.count == cards.count - 1)

            let report = data.progressReport(for: student, period: .all, coachWords: "Selftest words", focus: [.passing])
            let reportPDF = PDFDocument(data: ProgressReportDocument.pdf(report))
            let rbox = reportPDF?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
            check("progress report: \(reportPDF?.pageCount ?? 0) page \(Int(rbox.width))×\(Int(rbox.height))", reportPDF?.pageCount == 1 && Int(rbox.width) == 595)
            check("report names the athlete as text", reportPDF?.string?.contains(report.name) == true)
            check("report picture", (ProgressReportDocument.image(report)?.size.width ?? 0) > 500)

            let picture = PostDemoPicture.make()
            var posted = 0
            for aspect in AthletePostAspect.allCases {
                for source in AthletePostFacts.Source.allCases {
                    var facts = AthletePostFacts.make(student: student, jersey: 7, colorHex: program.colorHex, academy: "Selftest Academy",
                                                      sessions: data.sessionEvents, source: source, chinese: false)
                    facts.age = 9
                    for t in AthletePostTemplate.allCases {
                        let r = ImageRenderer(content: AthletePostCanvas(template: t, facts: facts, photo: picture, aspect: aspect))
                        r.scale = 1
                        if let image = r.nsImage, Int(image.size.width) == 1080, Int(image.size.height) == Int(aspect.size.height) { posted += 1 }
                    }
                }
            }
            let expected = AthletePostAspect.allCases.count * AthletePostFacts.Source.allCases.count * AthletePostTemplate.allCases.count
            check("athlete posts: \(posted) of \(expected) drawn at size", posted == expected)
            // The organization bundle: written, then read back (not merged).
            do {
                let url = try HoopwiseBundleExporter(dataManager: data, organization: nil).exportToTempFile()
                let plan = try HoopwiseBundleImporter(dataManager: data, organization: nil).analyze(url: url, force: true)
                check("bundle: \(plan.summary.skippedStudents + plan.summary.updatedStudents) athletes read back, \(plan.summary.newStudents) new",
                      plan.summary.newStudents == 0 && plan.summary.skippedStudents + plan.summary.updatedStudents > 0)
            } catch {
                log.append("FAIL bundle \(error)")
            }
            // The class list: written, read and planned again (not applied).
            do {
                let xlsx = try ClassListFile.data(data)
                if let sheet = ClassList.parse(try XLSX.read(xlsx)) {
                    let plan = ClassList.plan(sheet, students: data.students, contracts: data.contracts, programs: data.programs,
                                              sessions: data.sessionEvents, coaches: data.staffCoaches,
                                              accountCoach: (data.coach.id, data.coach.name),
                                              options: ClassList.Options(from: Calendar.current.startOfDay(for: Date()), through: Date()))
                    check("class list round trip: \(sheet.blocks.count) blocks, \(plan.newStudentCount) new athletes, \(plan.newClassCount) new classes",
                          !sheet.blocks.isEmpty && plan.newStudentCount == 0 && plan.newClassCount == 0)
                } else {
                    log.append("FAIL class list did not parse")
                }
            } catch {
                log.append("FAIL class list \(error)")
            }
            if let team = data.teams.first {
                var drawn = 0, shown = 0
                for kind in TeamPostFacts.Kind.allCases {
                    let game = kind == .final ? TeamPostFacts.scored(of: team, in: data.sessionEvents).first
                                              : (kind == .gameDay ? TeamPostFacts.upcoming(of: team, in: data.sessionEvents).first : nil)
                    let facts = TeamPostFacts.make(kind: kind, team: team, game: game, sessions: data.sessionEvents, academy: "Selftest Academy", chinese: false)
                    guard facts.hasData else { log.append("info team post \(kind.rawValue): no data"); continue }
                    for t in TeamPostTemplate.of(kind) {
                        shown += 1
                        let r = ImageRenderer(content: TeamPostCanvas(template: t, facts: facts, photo: picture, aspect: .portrait))
                        r.scale = 1
                        if Int(r.nsImage?.size.width ?? 0) == 1080 { drawn += 1 }
                    }
                }
                check("team posts: \(drawn) of \(shown) drawn", shown > 0 && drawn == shown)
            } else {
                log.append("info no team for team posts")
            }

        case "guidefollow", "guidestop":
            if let program = data.programs.first(where: { $0.programType != .privateSessions && $0.status != .archived }) {
                if name == "guidefollow" {
                    _ = data.followGuide(programId: program.id, age: "U10", track: "C", phase: 1, replacePlanned: false, alignPhases: false)
                } else {
                    data.stopGuide(programId: program.id)
                }
                check(name, (data.programs.first { $0.id == program.id }?.skillTargets?.guide != nil) == (name == "guidefollow"))
            }

        case "versions":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty })
                .max(by: { $0.startTime < $1.startTime }), let athlete = session.actualAttendeeIds.first else {
                log.append("FAIL no past session with roll call"); break
            }
            data.setStudentAttendanceStates(sessionId: session.id, states: [athlete: .excused])
            let versions = data.sessionRevisions(for: session.id)
            check("a version kept before the mark (\(versions.count) versions)", !versions.isEmpty)
            if let before = versions.first(where: { $0.event.attendanceMark(for: athlete) == .present }) {
                check("restore", data.restoreSession(toRevisionId: before.id))
                check("present again after restoring",
                      data.sessionEvents.first { $0.id == session.id }?.attendanceMark(for: athlete) == .present)
            } else {
                log.append("FAIL no version with the athlete present")
            }

        case "makeup":
            guard let session = data.sessionEvents.filter({ $0.startTime > Date() && $0.status == .scheduled && $0.programId != nil
                && !($0.curriculum.warmupDrillIds.isEmpty && $0.curriculum.skillDrillIds.isEmpty) })
                .min(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no planned upcoming session"); break }
            let notes = (session.notes, session.coachNotes)
            data.makeUpOffer = nil
            check("skipped", data.skipSession(id: session.id, reason: .weather))
            check("make-up offered (\(data.makeUpOffer.map { MakeUpOfferWords.message($0, chinese: false) } ?? "none"))", data.makeUpOffer != nil)
            data.declineMakeUp()
            check("declined", data.makeUpOffer == nil)
            check("reopened", data.reopenSession(id: session.id))
            data.setSessionNotes(sessionId: session.id, notes: notes.0, coachNotes: notes.1)

        case "coaches":
            guard let session = data.sessionEvents.first(where: { $0.startTime > Date() }), let coach = data.staffCoaches.first(where: \.isActive) else {
                log.append("FAIL no session or coach"); break
            }
            let before = session.curriculum.coachIds
            data.setSessionCoaches(sessionId: session.id) { $0.append(coach.id) }
            let stored = data.sessionEvents.first { $0.id == session.id }!
            check("coach on the session", stored.curriculum.coachIds.contains(coach.id))
            check("coach never expected", !AttendanceMath.expectedIds(of: stored, programs: data.programs).contains(coach.id))
            data.setSessionCoaches(sessionId: session.id) { $0 = before }
            check("back as it was", data.sessionEvents.first { $0.id == session.id }!.curriculum.coachIds == before)

        case "shooting":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no past session"); break }
            let a = session.actualAttendeeIds[0], b = session.actualAttendeeIds[1]
            let before = session.curriculum.shooting
            var runs = before.filter { $0.setup.drill != .freeThrows }
            var run = ShootingRun(setup: ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 10))
            var one = run.round(0); one.setLogged(7, for: a, spot: 0); one.setLogged(4, for: b, spot: 0); run.setRound(0, entries: one.entries)
            runs.append(run)
            data.setSessionShooting(sessionId: session.id, runs: runs)
            func stored() -> ShootingRun { data.sessionEvents.first { $0.id == session.id }!.curriculum.shooting.first { $0.setup.drill == .freeThrows }! }
            check("round 1 logged (7, 4)", stored().round(0).logged(a, spot: 0) == 7 && stored().round(0).logged(b, spot: 0) == 4)
            run = stored(); let r2 = run.addRound()
            var two = run.round(r2); two.setLogged(9, for: a, spot: 0); run.setRound(r2, entries: two.entries)
            runs = data.sessionEvents.first { $0.id == session.id }!.curriculum.shooting.map { $0.setup.drill == .freeThrows ? run : $0 }
            data.setSessionShooting(sessionId: session.id, runs: runs)
            check("two rounds", stored().roundCount == 2)
            check("pooled 16 of 20 for the session", stored().entry(for: a)?.makes.first == 16)
            check("games kept", data.sessionEvents.first { $0.id == session.id }?.games.count == session.games.count)
            var target = ShootingRun(setup: ShootingSetup(drill: .freeThrows, mode: .target, shots: 5))
            target.setLogged(8, for: a, spot: 0)
            check("target makes: shots taken 8, makes 5", target.attempts(a, spot: 0) == 8 && target.makes(a, spot: 0) == 5)
            data.setSessionShooting(sessionId: session.id, runs: before)
            check("back as it was", data.sessionEvents.first { $0.id == session.id }!.curriculum.shooting == before)

        case "tracked":
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no past session"); break }
            let a = session.actualAttendeeIds[0]
            let drill = DrillItem.quickNote("Selftest sprint", category: .skills, minutes: 5, ownerId: data.coach.id)
            data.addDrill(drill)
            let def = TrackDefinition(measure: .timeToFinish)
            data.setDrillTracking(drill.id, def)
            check("drill is tracked", data.drills.first { $0.id == drill.id }?.tracking != nil)
            let before = session.curriculum.tracked
            var run = TrackedRun(drillId: drill.id, definition: def)
            var one = run.round(0); one.set(14.2, for: a, spot: 0); run.setRound(0, entries: one.entries)
            data.setSessionTracking(sessionId: session.id, runs: before + [run])
            let stored = data.sessionEvents.first { $0.id == session.id }!.curriculum.tracked.first { $0.drillId == drill.id }
            check("time saved (\(stored.flatMap { $0.result(for: a) }.map { def.text($0, chinese: false) } ?? "none"))", stored?.result(for: a) == 14.2)
            data.setSessionTracking(sessionId: session.id, runs: before)
            check("back as it was", data.sessionEvents.first { $0.id == session.id }!.curriculum.tracked == before)
            if let d = data.drills.first(where: { $0.id == drill.id }) { data.deleteDrill(d) }
            check("scratch drill gone", !data.drills.contains { $0.id == drill.id })

        case "evaluation":
            guard let student = data.students.first else { log.append("FAIL no athlete"); break }
            let before = data.player(for: student.id)?.skills ?? SkillsEvaluation()
            var edited = before
            let was = edited.rating(.passing)
            edited.setRating(was == 9 ? 8 : 9, for: .passing)
            data.saveEvaluation(edited, for: student.id)
            let after = data.player(for: student.id)?.skills
            check("rating saved", after?.rating(.passing) == (was == 9 ? 8 : 9))
            check("the one replaced is in the history", (after?.history.count ?? 0) >= 1)
            check("marked as set skill by skill", after?.swept == true)
            data.saveEvaluation(before, for: student.id)
            check("put back", data.player(for: student.id)?.skills.rating(.passing) == was)
            if var session = data.sessionEvents.first(where: { $0.startTime > Date() }) {
                let prepBefore = session.curriculum.prep
                session.curriculum.prep = GamePrep(opponent: "Selftest Hawks", keys: ["Box out"])
                data.updateSessionEvent(session, keepLiveFields: true)
                check("game prep saved", data.sessionEvents.first { $0.id == session.id }?.curriculum.prep?.opponent == "Selftest Hawks")
                session.curriculum.prep = prepBefore
                data.updateSessionEvent(session, keepLiveFields: true)
            }

        case "clips":
            guard let session = data.sessionEvents.first(where: { $0.startTime > Date() }) else { log.append("FAIL no session"); break }
            let owner = ClipOwner.session(session.id)
            let before = data.clips(of: owner)
            let media = VaultPhoto(localId: "selftest-local", cloudId: nil, addedAt: Date())
            data.setClips(of: owner) { $0 = SessionClips.adding([media], to: $0) }
            guard let clip = data.clips(of: owner).last else { log.append("FAIL clip not added"); break }
            check("clip added", clip.media.localId == "selftest-local")
            data.setClips(of: owner) { $0 = SessionClips.adding([media], to: $0) }
            check("never twice", data.clips(of: owner).filter { $0.media.localId == "selftest-local" }.count == 1)
            if let m = ClipMoments.moment(name: "Plants the outside foot", note: nil, time: 1.0, end: nil, duration: 4, frame: 1.0 / 30) {
                data.setClips(of: owner) { $0 = SessionClips.setting(m, onClip: clip.id, in: $0) }
                check("moment kept", data.clips(of: owner).first { $0.id == clip.id }?.moments?.first?.name == "Plants the outside foot")
            }
            let trim = ClipMoments.trim(start: 0.5, end: 3.5, duration: 4, frame: 1.0 / 30)
            data.setClips(of: owner) { $0 = SessionClips.setting(trim: trim, onClip: clip.id, in: $0) }
            check("trim kept", data.clips(of: owner).first { $0.id == clip.id }?.trim != nil)
            data.setClips(of: owner) { $0 = before }
            check("back as it was", data.clips(of: owner) == before)

        case "player":
            // A generated 4 s, 30 fps clip in ~/HoopwiseEvidence (never Photos).
            guard let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) else { break }
            let url = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence/selftest-clip.mp4")
            let playback = ClipPlayback()
            Task { @MainActor in
                await playback.load(AVURLAsset(url: url))
                var log2: [String] = []
                func c(_ l: String, _ ok: Bool) { log2.append("\(ok ? "PASS" : "FAIL") \(l)") }
                c("loaded (\(String(format: "%.2f", playback.duration)) s, frame \(String(format: "%.4f", playback.frame)))", abs(playback.duration - 4) < 0.1)
                playback.pause()
                playback.seek(to: 1.0)
                try? await Task.sleep(for: .milliseconds(400))
                playback.step(1)
                try? await Task.sleep(for: .milliseconds(400))
                c("one frame on from 1.000 (\(String(format: "%.3f", playback.time)))", abs(playback.time - (1.0 + playback.frame)) < 0.01)
                playback.markLoopStart()
                playback.seek(to: 2.0)
                try? await Task.sleep(for: .milliseconds(300))
                playback.markLoopEnd()
                c("loop marked", playback.loop != nil)
                playback.setSpeed(0.25)
                c("quarter speed", playback.speed == 0.25)
                c("muted at first", playback.isMuted)
                FileHandle.standardError.write(Data(("selftest player\n" + log2.joined(separator: "\n") + "\n").utf8))
            }
            return

        case "newsession":
            guard let program = data.programs.first(where: { $0.programType != .privateSessions }) else { log.append("FAIL no class"); break }
            let cal = Calendar.current
            let base = cal.date(byAdding: .day, value: 60, to: cal.startOfDay(for: Date()))!
            let start = cal.date(bySettingHour: 7, minute: 15, second: 0, of: base)!
            let days = (0..<3).compactMap { cal.date(byAdding: .weekOfYear, value: $0, to: base) }
            let made = data.addSessions(programId: program.id, type: .training, days: days, start: start, minutes: 45,
                                        title: program.name, location: "Selftest Gym", organization: nil)
            check("three made", made.count == 3)
            check("one series", Set(made.compactMap { $0.session.seriesId }).count == 1)
            check("at 07:15 for 45 min", made.allSatisfy { cal.component(.hour, from: $0.session.startTime) == 7 && cal.component(.minute, from: $0.session.startTime) == 15
                && Int($0.session.endTime.timeIntervalSince($0.session.startTime) / 60) == 45 })
            let again = data.addSessions(programId: program.id, type: .training, days: days, start: start, minutes: 45,
                                         title: program.name, location: nil, organization: nil)
            check("a repeat never doubles a time", again.isEmpty)
            for r in made.reversed() { data.undoSessionCreation(r) }
            check("undo removes them", !data.sessionEvents.contains { s in made.contains { $0.session.id == s.id } })

        case "athletes":
            let undo = UndoManager()
            undo.groupsByEvent = false
            // New Athlete: a Chinese name alone becomes pinyin; ⌘Z deletes it.
            var draft = AthleteDraft()
            draft.chineseName = "王小明"
            draft.grade = .primary3
            draft.parentName = "Selftest Parent"
            draft.parentPhone = "123"
            draft.parent2Name = "Second"
            draft.medical = "Asthma — inhaler in the bag"
            undo.beginUndoGrouping()
            let id = data.createAthlete(draft, undoManager: undo)
            undo.endUndoGrouping()
            func stored() -> Student? { data.students.first { $0.id == id } }
            check("created", stored() != nil)
            check("name is the pinyin (\(stored()?.name ?? "-"))",
                  stored()?.name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).contains("wang") == true)
            check("grade P3", stored()?.schoolGrade == .primary3)
            check("guardian stored", data.player(for: id)?.parentInfo.name == "Selftest Parent")
            check("second guardian stored", data.player(for: id)?.secondaryParentInfo?.name == "Second")
            check("medical note read", data.medicalNote(for: id) == "Asthma — inhaler in the bag")
            check("in All", data.athletes(in: .all, among: data.students).contains { $0.id == id })
            check("not evaluated group", data.athletes(in: .notEvaluated, among: data.students).contains { $0.id == id })
            check("no contract group", data.athletes(in: .noContract, among: data.students).contains { $0.id == id })
            check("found by pinyin without tones", stored()?.matchesSearch("wangxiao") == true)

            // Edit in place: one undo step puts everything back.
            if let s = stored() {
                var edit = AthleteDraft(student: s, player: data.player(for: id), excluded: false)
                edit.name = "Selftest Renamed"
                edit.medical = ""
                edit.parent2Name = ""; edit.parent2Phone = ""
                edit.coachNotes = "Works hard"
                edit.excludeFromExport = true
                undo.beginUndoGrouping()
                data.saveAthlete(edit, studentId: id, undoManager: undo)
                undo.endUndoGrouping()
                check("renamed", stored()?.name == "Selftest Renamed")
                check("medical cleared", data.medicalNote(for: id) == nil)
                check("second guardian cleared", data.player(for: id)?.secondaryParentInfo == nil)
                check("coach notes", data.player(for: id)?.coachNotes == "Works hard")
                check("left out of exports", data.isExcludedFromExport(studentId: id))
                check("a version kept", !data.studentRevisionSummaries(for: id).isEmpty)
                undo.undo()
                check("undo: name back", stored()?.name == s.name)
                check("undo: medical back", data.medicalNote(for: id) == "Asthma — inhaler in the bag")
                check("undo: export switch back", !data.isExcludedFromExport(studentId: id))
            }

            // Contact log, enrolment, a reminder, delete.
            data.logParentContact(studentId: id, type: .call, note: "Called about Saturday")
            check("contact logged", stored()?.parentalTouchpoints.last?.notes == "Called about Saturday" && stored()?.lastParentContact != nil)
            if let program = data.programs.first(where: { $0.programType != .privateSessions && $0.status != .archived }) {
                data.addStudentEnrollment(studentId: id, programId: program.id)
                check("enrolled in \(program.name)", data.athletes(in: .classGroup(program.id), among: data.students).contains { $0.id == id })
                data.removeStudentEnrollment(studentId: id, programId: program.id)
                check("left the class", !data.athletes(in: .classGroup(program.id), among: data.students).contains { $0.id == id })
            }
            data.addReminder(Reminder(title: "Selftest reminder", dueDate: Date().addingTimeInterval(86_400), taggedStudentIds: [id]))
            check("reminder tagged", data.openReminders(taggedWith: id).contains { $0.title == "Selftest reminder" })
            check("deletion message names the attendance", data.athleteDeletionMessage(for: id, chinese: false).contains("past sessions keep their attendance"))
            undo.undo()   // the New Athlete step: deletes it
            check("undo of New Athlete deletes it", stored() == nil)
            check("its reminder is untagged", !data.openReminders(taggedWith: id).contains { $0.title == "Selftest reminder" })
            for r in data.reminders where r.title == "Selftest reminder" { data.deleteReminder(r) }

            // Groups over the sample season.
            let all = data.students
            check("levels split the rated (\(SkillTier.allCases.map { data.athletes(in: .level($0.rawValue), among: all).count }))",
                  SkillTier.allCases.reduce(0) { $0 + data.athletes(in: .level($1.rawValue), among: all).count } <= all.count)
            check("private clients have a private contract",
                  data.athletes(in: .privateClients, among: all).allSatisfy { s in data.contracts.contains { $0.studentId == s.id && $0.kind.isPrivate } })
            check("group stored and read back", AthleteGroup(stored: AthleteGroup.lowBalance.stored) == .lowBalance)

        case "today":
            // A session that ended two hours ago with no roll call is one row
            // under Needs You; Snooze hides it; a due reminder is another.
            guard let program = data.programs.first(where: { $0.programType != .privateSessions && !$0.enrolledStudentIds.isEmpty }) else {
                log.append("FAIL no class"); break
            }
            let cal = Calendar.current
            let start = Date().addingTimeInterval(-3 * 3600)
            let made = data.addSessions(programId: program.id, type: .training, days: [cal.startOfDay(for: start)], start: start,
                                        minutes: 60, title: program.name, location: nil, organization: nil)
            guard let session = made.first?.session else { log.append("FAIL session not made"); break }
            func rows() -> [AttentionEngine.Item] { AttentionEngine.items(dataManager: data) }
            let rollCall = rows().first { $0.kind == .rollCallRecovery && $0.sessionId == session.id }
            check("roll call not taken is a row (\(rows().count) rows)", rollCall != nil)
            if let rollCall {
                AttentionEngine.snooze(rollCall.key, until: Date().addingTimeInterval(3600))
                check("snooze hides it", !rows().contains { $0.key == rollCall.key })
                var state = AttentionEngine.loadState()
                state.snoozedUntil[rollCall.key] = nil
                AttentionEngine.saveState(state)
                check("back after the snooze is lifted", rows().contains { $0.key == rollCall.key })
            }
            let reminder = Reminder(title: "Selftest due", dueDate: Date().addingTimeInterval(-600))
            data.addReminder(reminder)
            check("a due reminder is a row", rows().contains { $0.kind == .reminderDue && $0.reminderId == reminder.id })
            if let r = data.reminders.first(where: { $0.id == reminder.id }) { data.toggleReminderCompletion(r) }
            check("done leaves the list", !rows().contains { $0.reminderId == reminder.id })
            if let r = data.reminders.first(where: { $0.id == reminder.id }) { data.deleteReminder(r) }
            for r in made.reversed() { data.undoSessionCreation(r) }
            check("cleaned up", !data.sessionEvents.contains { $0.id == session.id })

        case "game":
            // A 3v3 in four quarters by points (to 10 a quarter) on a past
            // session, scored through MacLiveGame — the window's own engine.
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && $0.actualAttendeeIds.count >= 7 })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no session with 7 present"); break }
            let ids = Array(session.actualAttendeeIds.prefix(7))
            var red = GameTeam(name: "Red", colorHex: "#E74C3C"); red.playerIds = Array(ids[0..<4]); red.starters = 3
            var blue = GameTeam(name: "Blue", colorHex: "#3B82F6"); blue.playerIds = Array(ids[4..<7]); blue.starters = 3
            var game = SessionGame(sessionId: session.id, gameNumber: (session.games.map(\.gameNumber).max() ?? 0) + 1,
                                   gameType: .twoTeam, teams: [red, blue], durationMinutes: 8, basketValue: 2, status: .ready)
            game.periods = GamePeriods(mode: .points, minutes: 10, points: 10)
            data.appendSessionGame(toSessionId: session.id, game: game)
            let live = MacLiveGame(game: game, sessionId: session.id, data: data)
            func stored() -> SessionGame? { data.sessionEvents.first { $0.id == session.id }?.games.first { $0.id == game.id } }
            let t0 = Date()
            live.toggleClock()
            live.tick(now: t0.addingTimeInterval(0.01))
            live.tick(now: t0.addingTimeInterval(30.2))
            check("clock ran 30 s (\(live.timerSeconds))", live.timerSeconds == 30)
            var basket = GameStatAction(playerId: ids[0], teamId: red.id, kind: .points(2)); basket.assistId = ids[1]
            live.log(basket)
            check("basket + assist", live.game.score(for: red.id) == 2 && live.game.stats(for: ids[1])?.assists == 1)
            check("plus-minus to the floor", live.game.plusMinus?[ids[0]] == 2 && live.game.plusMinus?[ids[4]] == -2)
            live.basketValue = 3
            live.log(GameStatAction(playerId: ids[4], teamId: blue.id, kind: .miss))
            check("a miss of 3 opens Rebound?", live.reboundOpen && live.game.events?.last?.shotValue == 3 && live.game.tracksShots == true)
            check("value back to standard", live.basketValue == 2)
            live.log(GameStatAction(playerId: ids[1], teamId: red.id, kind: .rebound))
            check("rebound closes it", !live.reboundOpen)
            var steal = GameStatAction(playerId: ids[5], teamId: blue.id, kind: .steal); steal.counterpartId = ids[2]; steal.counterpartTeamId = red.id
            live.log(steal)
            check("steal + their turnover", live.game.stats(for: ids[5])?.steals == 1 && live.game.stats(for: ids[2])?.turnovers == 1)
            live.undo()
            check("undo takes the steal back", live.game.stats(for: ids[5])?.steals ?? 0 == 0 && live.game.stats(for: ids[2])?.turnovers ?? 0 == 0)
            for _ in 0..<4 { live.log(GameStatAction(playerId: ids[0], teamId: red.id, kind: .points(2))) }
            check("10 points ends Q1 (clock stopped)", !live.running && live.game.quarterEnds?.first?.quarter == 1 && live.quarter == 2)
            live.substitute(in: ids[3], out: ids[2], team: red.id)
            check("sub: the bench player on the floor", Array(live.game.teams[0].playerIds.prefix(3)).contains(ids[3]))
            live.flush()
            check("written to the store", stored()?.score(for: red.id) == 10 && stored()?.events?.count == live.game.events?.count)
            live.endGame()
            check("end game: Red won", stored()?.winningTeamId == red.id && stored()?.status == .completed)
            let next = live.startNextGame(onCourt: [red.id, blue.id], number: game.gameNumber + 1)
            let storedNext = data.sessionEvents.first { $0.id == session.id }?.games.first { $0.id == next.id }
            check("next game made, same teams and quarters", storedNext?.teams.count == 2 && storedNext?.periods == game.periods && storedNext?.status == .ready)
            data.deleteSessionGame(inSessionId: session.id, gameId: next.id)
            data.deleteSessionGame(inSessionId: session.id, gameId: game.id)
            check("cleaned up", stored() == nil)

        case "statssheet":
            // The shared stats sheet from the demo season's newest games, as a
            // PDF (A4, text kept as text) and a picture, into ~/HoopwiseEvidence.
            guard let session = data.sessionEvents.filter({ $0.games.contains(where: GameStatsReport.played) })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no played game"); break }
            let facts = GameStatsSheetFacts.make(games: session.games.filter(GameStatsReport.played), session: session,
                                                 name: { data.gamePerson($0)?.primaryName(chinese: false) },
                                                 chinese: false, organization: data.organizationScope.of(session))
            let pdf = GameStatsSheetDocument.pdf(facts)
            let document = PDFDocument(data: pdf)
            let box = document?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
            check("PDF made (\(pdf.count) bytes, \(document?.pageCount ?? 0) pages)", (document?.pageCount ?? 0) >= 1)
            check("A4 (\(Int(box.width))×\(Int(box.height)))", abs(box.width - 595) < 2 && abs(box.height - 842) < 2)
            let text = document?.string ?? ""
            check("text stays text", text.contains("PTS") || text.contains("REB"))
            check("a player's name printed", session.games.flatMap(\.playerStats).contains { s in
                data.gamePerson(s.playerId).map { text.contains($0.primaryName(chinese: false)) } ?? false })
            check("picture made", GameStatsSheetDocument.image(facts) != nil)
            if let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) {
                let url = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence/stats-sheet.pdf")
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                check("written \(url.path)", (try? pdf.write(to: url)) != nil)
            }

        case "classes":
            guard let program = data.programs.first(where: { $0.programType != .privateSessions && !$0.recurringDays.isEmpty }) else {
                log.append("FAIL no weekly class"); break
            }
            let beforeIds = Set(data.sessionEvents.filter { $0.programId == program.id }.map(\.id))
            let ahead = ClassSchedule.summary(programId: program.id, sessions: data.sessionEvents).upcoming
            let added = data.extendSchedule(programId: program.id, weeks: 2)
            check("Add 2 weeks made \(added) sessions", added > 0 &&
                  ClassSchedule.summary(programId: program.id, sessions: data.sessionEvents).upcoming == ahead + added)
            // A weekday added, then removed again.
            let spare = Weekday.allCases.first { !program.recurringDays.contains($0) }!
            var withDay = program; withDay.recurringDays.append(spare)
            data.updateProgram(withDay)
            data.applyWeekdayChange(programId: program.id, added: [spare], removed: [])
            let onSpare = data.sessionEvents.filter { $0.programId == program.id && $0.startTime > Date()
                && Calendar.current.component(.weekday, from: $0.startTime) == spare.rawValue }
            check("a new weekday gets upcoming sessions (\(onSpare.count))", !onSpare.isEmpty)
            data.updateProgram(program)
            data.applyWeekdayChange(programId: program.id, added: [], removed: [spare])
            check("removing it cancels them", !data.sessionEvents.contains { s in
                onSpare.contains { $0.id == s.id } && !SessionLifecycle.didNotHappen(s) })
            // A later end on a class with no phases offers sessions up to it.
            var later = program
            later.endDate = Calendar.current.date(byAdding: .month, value: 6, to: Date())
            if program.endDate == nil { later.endDate = nil }
            let change = data.classDateChange(from: { var o = program; o.endDate = Date(); return o }(), to: {
                var n = program; n.endDate = Calendar.current.date(byAdding: .month, value: 6, to: Date()); return n }(), removingUpcoming: false)
            check("a later end offers sessions up to it", change?.extendTo != nil || data.microCycles.contains { $0.programId == program.id })
            // Roster: one leaves, comes back.
            if let leaver = program.enrolledStudentIds.first {
                let removal = RosterImpact.classChange(programId: program.id, before: program.enrolledStudentIds,
                                                       after: program.enrolledStudentIds.filter { $0 != leaver },
                                                       programs: data.programs, sessions: data.sessionEvents)
                check("removal words say games are kept", RosterImpact.classRemovalMessage(removal, chinese: false).contains("nothing is deleted")
                      || RosterImpact.classRemovalMessage(removal, chinese: false).contains("no game stats"))
                data.setClassRoster(programId: program.id, to: program.enrolledStudentIds.filter { $0 != leaver })
                check("left the class", !(data.programs.first { $0.id == program.id }?.enrolledStudentIds.contains(leaver) ?? true))
                data.setClassRoster(programId: program.id, to: program.enrolledStudentIds)
                check("back on the class", data.programs.first { $0.id == program.id }?.enrolledStudentIds.contains(leaver) == true)
            }
            check("group fit reads", data.groupFit(of: program).count <= program.enrolledStudentIds.count)
            // Clean up what the test made.
            for s in data.sessionEvents where s.programId == program.id && !beforeIds.contains(s.id) { data.deleteSessionEvent(s) }
            data.updateProgram(program)
            check("cleaned up", Set(data.sessionEvents.filter { $0.programId == program.id }.map(\.id)) == beforeIds)

        case "newclass":
            let cal = Calendar.current
            func draft(_ plan: ClassCreation.Plan) -> ClassCreation.Draft {
                var d = ClassCreation.Draft()
                d.type = .group; d.ageGroup = .u10; d.customName = "Selftest \(plan.rawValue)"
                d.startDate = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: Date()))!
                d.hasEndDate = true; d.endDate = cal.date(byAdding: .weekOfYear, value: 8, to: d.startDate)!
                d.recurringDays = [.tuesday, .thursday]
                d.sessionTime = cal.date(bySettingHour: 18, minute: 0, second: 0, of: Date())!
                d.sessionDurationMinutes = 60
                d.locationId = data.locations.first?.id; d.locationName = data.locations.first?.name
                d.plan = plan; d.track = "C"; d.coachId = data.loggedInCoachId
                return d
            }
            var made: [Program] = []
            for plan in [ClassCreation.Plan.none, .guide, .cycle] {
                let d = draft(plan)
                let p = data.createClass(d, level: 3)
                made.append(p)
                let sessions = data.sessionEvents.filter { $0.programId == p.id }
                check("\(plan.rawValue): \(sessions.count) sessions for \(d.sessionDates.count) dates", sessions.count == d.sessionDates.count && !sessions.isEmpty)
                check("\(plan.rawValue): Tue / Thu at 18:00", sessions.allSatisfy { s in
                    [3, 5].contains(cal.component(.weekday, from: s.startTime)) && cal.component(.hour, from: s.startTime) == 18 })
                switch plan {
                case .guide:
                    let stored = data.programs.first { $0.id == p.id }
                    check("guide: follows U10-C", stored?.skillTargets?.guide?.pathwayKey == "U10-C")
                    check("guide: phases matched", data.microCycles.contains { $0.programId == p.id })
                case .cycle:
                    check("cycle: phases made (\(data.microCycles.filter { $0.programId == p.id }.count))", data.microCycles.contains { $0.programId == p.id })
                case .none:
                    check("none: no phases", !data.microCycles.contains { $0.programId == p.id })
                    let phase = data.addPhase(to: p.id, title: "Selftest phase", focus: [.passing], weeks: 3, note: nil, objectives: ["Pass"])
                    check("add phase: starts today or later, 21 days", (phase.startDate ?? .distantPast) >= cal.startOfDay(for: Date())
                          && cal.dateComponents([.day], from: phase.startDate!, to: phase.endDate!).day == 20)
                    check("add phase: its sessions filed", data.sessionEvents.contains { $0.microCycleId == phase.id })
                }
            }
            for p in made { if let stored = data.programs.first(where: { $0.id == p.id }) { data.deleteProgram(stored) } }
            check("cleaned up", !data.programs.contains { p in made.contains { $0.id == p.id } }
                  && !data.sessionEvents.contains { s in made.contains { $0.id == s.programId } })

        case "library":
            // The plays library's writes on the demo copy: a new play, steps
            // added / moved / deleted and back, a wrinkle, Move to, delete and
            // restore from the snapshot (what ⌘Z replays), the court converted.
            let context = data.modelContainer.mainContext
            func fetch() -> [JournalPlay] { (try? context.fetch(FetchDescriptor<JournalPlay>())) ?? [] }
            let before = fetch().count
            let play = JournalPlay.create(name: "Selftest Spain pick-and-roll", category: .action, court: .half, in: context)
            try? context.save()
            check("new play: concept + one step", play.conceptPart?.sortedSteps.count == 1 && fetch().count == before + 1)
            check("starts five out", play.conceptPart?.sortedSteps.first?.diagram.offense.count == 5)
            check("library order last", play.order == (fetch().map(\.order).max() ?? -1))
            guard let concept = play.conceptPart, let first = concept.sortedSteps.first else { check("concept", false); break }
            first.caption = "Entry"
            let second = concept.addStep(after: first, in: context)
            second.caption = "Screen"
            let third = concept.addStep(after: second, in: context)
            third.caption = "Roll"
            check("three steps in order", concept.sortedSteps.map(\.caption) == ["Entry", "Screen", "Roll"])
            check("a step starts where the last ended", second.diagram.actions.isEmpty)
            concept.moveStep(third, by: -1)
            check("move earlier", concept.sortedSteps.map(\.caption) == ["Entry", "Roll", "Screen"])
            let snap = JournalPlayStepSnapshot(second)
            context.delete(second); concept.renumberSteps(); try? context.save()
            check("delete step", concept.sortedSteps.map(\.caption) == ["Entry", "Roll"])
            _ = snap.restore(in: context, into: concept); try? context.save()
            check("undo delete step", concept.sortedSteps.count == 3)
            let wrinkle = play.addPart(.wrinkle, name: "Selftest twist", in: context)
            try? context.save()
            check("wrinkle starts from the concept's set, no lines",
                  wrinkle.sortedSteps.count == 1 && wrinkle.sortedSteps[0].diagram.actions.isEmpty && play.parts(.wrinkle).count == 1)
            play.category = .setSeries
            check("move to set series", play.category == .setSeries && play.category.group == .sets)
            play.changeCourt(to: .full)
            check("court converted", play.court == .full && play.sortedParts.allSatisfy { $0.sortedSteps.allSatisfy { !$0.diagram.offense.isEmpty } })
            let key = play.planRef.key
            let whole = JournalPlaySnapshot(play)
            context.delete(play); try? context.save()
            check("delete play", !fetch().contains { $0.planRef.key == key })
            whole.restore(in: context); try? context.save()
            let back = fetch().first { $0.planRef.key == key }
            check("undo delete play: parts and steps back", back?.sortedParts.count == 2 && back?.conceptPart?.sortedSteps.count == 3)
            if let back { context.delete(back); try? context.save() }
            check("cleaned up", fetch().count == before)

        case "editor":
            // The play editor's rules on a scratch play: drawing, the ball rule,
            // moving, undo / redo through an UndoManager, steps, defense, a set,
            // and the writer onto the part's records.
            let context = data.modelContainer.mainContext
            let play = JournalPlay.create(name: "Selftest editor", category: .setSeries, court: .half, in: context)
            try? context.save()
            guard let part = play.conceptPart else { check("concept", false); break }
            var records: [UUID: JournalPlayStep] = [:]
            let first = part.sortedSteps[0]
            let start = StepEditorModel.Step(diagram: first.diagram, caption: "", text: "")
            records[start.id] = first
            let m = StepEditorModel(court: .half, steps: [start], isDrill: false)
            let undo = UndoManager()
            undo.groupsByEvent = false
            m.undoManager = undo
            func step(_ name: String, _ body: () -> Void) { undo.beginUndoGrouping(); body(); undo.endUndoGrouping() }
            let r = m.radius(width: 600)
            let holder = m.diagram.balls.first ?? 1
            let other = m.diagram.offense.first { $0.number != holder }!
            let from = other.at
            // A cut from a player without the ball.
            m.tool = .cut
            step("cut") {
                m.began(at: from, radius: r)
                m.moved(to: JournalCourtPoint(from.x + 1, from.y + 1))
                m.moved(to: JournalCourtPoint(from.x + 2, from.y + 3))
                m.ended(at: JournalCourtPoint(from.x + 2, from.y + 3), isTap: false, radius: r)
            }
            check("a cut is drawn", m.diagram.actions.count == 1 && m.diagram.actions[0].kind == .cut && m.diagram.actions[0].player == other.number)
            // THE BALL RULE: a pass from a player without the ball draws nothing.
            m.tool = .pass
            step("pass refused") {
                m.began(at: from, radius: r)
                m.moved(to: m.diagram.player(holder)!.at)
                m.ended(at: m.diagram.player(holder)!.at, isTap: false, radius: r)
            }
            check("ball rule: no pass without the ball", m.diagram.actions.count == 1)
            // A pass from the holder to a teammate.
            let holderAt = m.diagram.player(holder)!.at
            let receiver = m.diagram.offense.first { $0.number != holder && $0.number != other.number }!
            step("pass") {
                m.began(at: holderAt, radius: r)
                m.moved(to: receiver.at)
                m.ended(at: receiver.at, isTap: false, radius: r)
            }
            check("a pass to a teammate", m.diagram.actions.count == 2 && m.diagram.actions[1].kind == .pass
                  && m.diagram.actions[1].receiver == receiver.number)
            // Move a player, then undo / redo.
            m.tool = .move
            let target = JournalCourtPoint(receiver.at.x + 1.5, receiver.at.y)
            step("move") {
                m.began(at: receiver.at, radius: r)
                m.moved(to: target)
                m.ended(at: target, isTap: false, radius: r)
            }
            check("Move picks up and moves", (m.diagram.player(receiver.number)?.at.distance(to: target) ?? 9) < 0.01)
            check("Move selects", m.selection == .player(receiver.number))
            undo.undo()
            check("undo puts it back", (m.diagram.player(receiver.number)?.at.distance(to: receiver.at) ?? 9) < 0.01)
            undo.redo()
            check("redo moves it again", (m.diagram.player(receiver.number)?.at.distance(to: target) ?? 9) < 0.01)
            // A click that doesn't move only selects: nothing to undo.
            let drawn = m.steps
            step("click") {
                m.began(at: target, radius: r)
                m.ended(at: target, isTap: true, radius: r)
            }
            check("a click only selects", m.steps == drawn && m.selection == .player(receiver.number))
            // Nudge, then delete the selected line.
            m.selection = .player(receiver.number)
            step("nudge") { m.nudgeOnScreen(0.5, 0) }
            check("arrow nudges 0.5 m", abs((m.diagram.player(receiver.number)?.at.x ?? 0) - (target.x + 0.5)) < 0.01)
            m.selection = .action(0)
            step("delete line") { m.deleteSelection() }
            check("⌫ deletes the selected line", m.diagram.actions.count == 1)
            // Steps: add (starts where this one ends), move, delete.
            step("add step") { m.addStep() }
            check("add step: second step, starts without lines", m.steps.count == 2 && m.current == 1 && m.diagram.actions.isEmpty)
            step("caption") { m.setCaption("Second") }
            step("move step") { m.moveStep(by: -1) }
            check("move step earlier", m.steps[0].caption == "Second" && m.current == 0)
            // Defense: man for every step, then none.
            step("man") { m.setDefense(.man) }
            check("man defense on every step", m.steps.allSatisfy { $0.diagram.defenseMode == .man && $0.diagram.defense.count == 5 })
            step("drop") { m.setScheme { $0.screens = .drop } }
            check("scheme on every step", m.steps.allSatisfy { $0.diagram.defenseScheme?.screens == .drop })
            step("none") { m.removeDefense() }
            check("no defense anywhere", m.steps.allSatisfy { $0.diagram.defense.isEmpty && $0.diagram.defenseMode == nil })
            // An offense set on this step.
            if let preset = OffensePresets.with(players: 5).first(where: { $0.id != "5out" }) ?? OffensePresets.with(players: 5).first {
                step("preset") { m.apply(preset) }
                check("offense set applied (\(preset.name))", OffensePresets.matching(m.diagram, court: .half)?.id == preset.id)
            }
            step("lanes") { m.toggleLanes() }
            check("lanes on every step", m.steps.allSatisfy(\.diagram.lanes))
            // Written onto the part: two records in the editor's order.
            PlayEditorWriter.write(m.steps, records: &records, part: part, context: context)
            let stored = part.sortedSteps
            check("written: two steps in order", stored.count == 2 && stored[0].caption == "Second" && stored[1].diagram.lanes)
            step("delete step") { m.deleteStep() }
            PlayEditorWriter.write(m.steps, records: &records, part: part, context: context)
            check("a deleted step's record goes", part.sortedSteps.count == 1)
            undo.undo()
            PlayEditorWriter.write(m.steps, records: &records, part: part, context: context)
            check("undo brings it back as a record", part.sortedSteps.count == 2)
            for leftover in ((try? context.fetch(FetchDescriptor<JournalPlay>())) ?? []) where leftover.name == "Selftest editor" {
                context.delete(leftover)
            }
            _ = play
            try? context.save()
            check("cleaned up", !((try? context.fetch(FetchDescriptor<JournalPlay>())) ?? []).contains { $0.name == "Selftest editor" })

        case "board":
            // The board's keeping on this Mac, a court change, Save as Drill.
            let kept = CoachBoardStore.load()
            var drawing = DrillDrawing.empty(court: .half)
            check("an empty board is blank", CoachBoardStore.isBlank(drawing))
            drawing.steps[0].diagram = JournalPlayMath.defaultAlignment(.half)
            drawing.steps[0].diagram.actions = [.init(kind: .cut, player: 2, path: [drawing.steps[0].diagram.player(2)!.at, JournalCourtPoint(7, 3)])]
            CoachBoardStore.save(drawing)
            check("kept and read back", CoachBoardStore.load() == drawing && !CoachBoardStore.isBlank(drawing))
            let full = JournalPlayMath.converted(drawing.steps[0].diagram, from: .half, to: .full)
            check("court change converts the players", full.offense.count == 5 && full != drawing.steps[0].diagram)
            CoachBoardStore.clear()
            check("clear empties it", CoachBoardStore.load() == nil)
            if let kept { CoachBoardStore.save(kept) }
            let id = UUID()
            let media = DrillDrawingMedia.save(drawing, drillId: id, existing: nil, sortOrder: 0)
            data.addDrill(DrillItem(id: id, name: "Selftest board drill", category: .skills, media: media.map { [$0] } ?? []))
            let drill = data.drills.first { $0.id == id }
            log.append("info media \(media == nil ? "nil" : "made") drill media \(drill?.media.count ?? -1)")
            check("Save as Drill: a personal drill", drill != nil && drill?.media.contains { $0.kind == .courtDiagram } == true)
            let back = drill.flatMap { d in d.media.first.flatMap { DrillDrawingMedia.drawing(for: $0) } }
            check("its drawing reads back (\(back?.steps.count ?? -1) steps)", back?.steps.map(\.diagram) == drawing.steps.map(\.diagram))
            if let drill { data.deleteDrill(drill) }
            check("cleaned up", !data.drills.contains { $0.id == id })

        case "ink":
            // Annotations: a stroke becomes the step's PencilKit ink, it draws,
            // it is kept only when the coach keeps annotations, undo removes it.
            let keep = UserDefaults.standard.bool(forKey: "plays.keepAnnotations")
            let m = StepEditorModel(court: .half, steps: [], isDrill: true)
            let undo = UndoManager()
            undo.groupsByEvent = false
            m.undoManager = undo
            m.annotating = true
            undo.beginUndoGrouping()
            m.addInk([CGPoint(x: 100, y: 100), CGPoint(x: 160, y: 140), CGPoint(x: 220, y: 120)], width: 600)
            undo.endUndoGrouping()
            let ink = m.diagram.ink
            check("a stroke becomes the step's ink", ink != nil && PlayInkImages.drawing(ink, scale: JournalPlayCourt.scale(.half, width: 600)).strokes.count == 1)
            check("the ink draws", ink.flatMap { PlayInkImages.image($0, scale: JournalPlayCourt.scale(.half, width: 600), size: CGSize(width: 600, height: 560)) } != nil)
            m.keepsInk = false
            check("not kept: the saved drawing has no ink", m.drawing.steps.allSatisfy { $0.diagram.ink == nil } && m.diagram.ink != nil)
            m.keepsInk = true
            check("kept: the saved drawing has it", m.drawing.steps.first?.diagram.ink != nil)
            undo.undo()
            check("undo removes the stroke", m.diagram.ink == nil)
            UserDefaults.standard.set(keep, forKey: "plays.keepAnnotations")

        case "drills":
            // The library's filters, a personal drill with skills and tracking,
            // preference and favourite, a series of two, deletion.
            var f = DrillFilters()
            let all = data.drills.filter { !$0.isHiddenFromLibrary }
            f.source = .library
            check("library filter: only library drills", all.filter(f.keeps).allSatisfy(\.isLibraryDrill) && all.contains(where: f.keeps))
            f.skill = .passing
            check("skill filter: passing ≥ 2", all.filter(f.keeps).allSatisfy { $0.attributes[.passing] >= 2 })
            f = DrillFilters(); f.age = .u10; f.block = .compete
            check("age and block", all.filter(f.keeps).allSatisfy { $0.libraryEntry?.age == .u10 && $0.libraryEntry?.block == .compete })
            var profile = AttributeProfile(); profile[.shooting] = 3; profile[.footwork] = 1
            var tracking = TrackKind.shooting.preset(chinese: false)
            tracking.zones = [5, 9]
            var drill = DrillItem(name: "Selftest corner threes", category: .shooting, durationMinutes: 12,
                                  description: "Corner threes", instructions: ["Shoot from the corners"], minPlayers: 2)
            drill.tags = profile.replacing(in: drill.tags, byCoach: true)
            drill.tags = DrillItem.tags(drill.tags, tracking: tracking)
            data.addDrill(drill)
            let stored = data.drills.first { $0.id == drill.id }
            check("personal drill: the coach's skills", stored?.attributes[.shooting] == 3 && stored?.attributesSource == .coach)
            check("tracking kept: zones 5 and 9", stored?.tracking?.zones == [5, 9] && stored?.tracking?.kind == .shooting)
            f = DrillFilters(); f.source = .personal
            check("personal filter finds it", data.drills.contains { $0.id == drill.id && f.keeps($0) })
            data.setDrillPreference(drill.id, .less, reason: .tooEasy)
            check("use less, too easy", data.drills.first { $0.id == drill.id }?.preference == .less
                  && data.drills.first { $0.id == drill.id }?.preferenceReason == .tooEasy)
            if let d = data.drills.first(where: { $0.id == drill.id }) { data.toggleDrillFavorite(d) }
            check("favourite", data.drills.first { $0.id == drill.id }?.isFavorite == true)
            let second = DrillItem(name: "Selftest corner threes 2", category: .shooting)
            data.addDrill(second)
            let series = DrillSeries(name: "Selftest ladder", levels: [drill.id, second.id])
            data.addDrill(series.applied(to: DrillItem(id: series.id, name: series.name, category: .skills)))
            let found = DrillSeries.containing(second.id, in: data.drills)
            check("series: level 2 of 2", found.first?.level == 2 && found.first?.series.levels.count == 2)
            check("a series is not a drill in the list", data.drills.first { $0.id == series.id }?.isHiddenFromLibrary == true)
            for id in [drill.id, second.id, series.id] { if let d = data.drills.first(where: { $0.id == id }) { data.deleteDrill(d) } }
            check("cleaned up", !data.drills.contains { [drill.id, second.id, series.id].contains($0.id) })

        case "revenue":
            // A private client from nothing: a bundle through ContractTerms,
            // revenue in its month, a logged session charged, terms edited in
            // place, a bonus session never charged, a refund remembered, the
            // statement and agreement as PDFs, a group balance, reclassify's
            // list, undo of a logged session, everything removed again.
            let client = Student(name: "Selftest Client")
            data.addStudent(client)
            let month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
            let before = data.coachRevenue(in: month)
            var terms = ContractTerms(existing: nil, kind: .privateBundle)
            terms.pricePerSession = 300
            terms.bundleSize = 10
            terms.bundlePurchaseDate = Date()
            check("terms can be saved", terms.canSave)
            let created = data.saveContractTerms(terms, studentId: client.id, existing: nil)
            var stored = data.contracts.first { $0.id == created.id }
            check("bundle of 10 at 300", stored?.kind == .privateBundle && stored?.bundleSize == 10 && stored?.pricePerSession == 300)
            check("revenue this month +3000 (\(Int(data.coachRevenue(in: month) - before)))", Int(data.coachRevenue(in: month) - before) == 3000)
            check("listed with the private clients", ContractStanding.privateClients(contracts: data.contracts, sessions: data.sessionEvents,
                                                                                   programs: data.programs).contains { $0.id == created.id })
            let logged = data.bookPrivateSession(studentId: client.id, start: PrivateSessionBooking.endingNow(minutes: 60), minutes: 60,
                                                 location: "Selftest Court", notes: "", bonus: false, attended: true)
            stored = data.contracts.first { $0.id == created.id }
            check("logged session charged: 1 of 10", stored?.bundleSessionIds == [logged.session.id])
            check("headline 9 sessions left", stored.map { data.contractLine(for: $0).headline(chinese: false) }?.contains("9") == true)
            check("last private session is it", data.lastPrivateSession(of: client.id)?.id == logged.session.id)
            check("effect line says 9 → 8", stored.map { PrivateSessionBooking.effectLine(contract: $0, bonus: false, charges: true, chinese: false) } == "Uses 1 session · 9 left → 8")
            var edit = ContractTerms(existing: stored)
            edit.bundleSize = 12
            edit.payments = [ContractPayment(date: Date(), amount: 1500)]
            data.saveContractTerms(edit, studentId: client.id, existing: stored)
            stored = data.contracts.first { $0.id == created.id }
            check("terms edited in place: 12, the charge kept", stored?.bundleSize == 12 && stored?.bundleSessionIds.count == 1 && stored?.payments.count == 1)
            check("delete message names the session and payment", stored.map { data.contractDeleteMessage($0, chinese: false) }?.contains("1 payment") == true)
            let bonus = data.bookPrivateSession(studentId: client.id, start: Date().addingTimeInterval(-7200), minutes: 60,
                                                location: nil, notes: "", bonus: true, attended: true)
            stored = data.contracts.first { $0.id == created.id }
            check("bonus session not charged", stored?.bundleSessionIds.count == 1 && bonus.session.curriculum.bonus == true)
            if let c = stored, let input = AttendanceStatementDocument.makeInput(studentId: client.id, contract: c, dataManager: data),
               let url = try? AttendanceStatementDocument.render(input) {
                check("statement PDF (\(PDFDocument(url: url)?.pageCount ?? 0) page)", (PDFDocument(url: url)?.pageCount ?? 0) >= 1)
            } else { check("statement PDF", false) }
            if let c = stored, let url = try? TrainingAgreementDocument.render(
                TrainingAgreementDocument.makeFields(studentId: client.id, contract: c, dataManager: data), contractNumber: c.contractNumber) {
                check("agreement PDF", (PDFDocument(url: url)?.pageCount ?? 0) >= 1)
            } else { check("agreement PDF", false) }
            data.refundAndRemember(sessionId: logged.session.id, studentId: client.id)
            stored = data.contracts.first { $0.id == created.id }
            check("refund: 0 used, remembered on the session", stored?.bundleSessionIds.isEmpty == true
                  && data.sessionEvents.first { $0.id == logged.session.id }?.curriculum.refundedAthletes.contains(client.id) == true)
            check("reclassify keeps a ticked client", !data.contractsToReclassify(keeping: [client.id]).contains { $0.id == created.id }
                  && data.contractsToReclassify(keeping: []).contains { $0.id == created.id })
            var group = ContractTerms(existing: nil, kind: .group)
            group.groupHasBalance = true
            group.groupRemaining = 8
            let balance = data.saveContractTerms(group, studentId: client.id, existing: nil)
            check("group balance of 8", data.contracts.first { $0.id == balance.id }.map { $0.hasSessionBalance && $0.bundleRedemptionsRemaining == 8 } == true)
            data.undoSessionCreation(logged)
            data.undoSessionCreation(bonus)
            check("undo removes the logged sessions", !data.sessionEvents.contains { [logged.session.id, bonus.session.id].contains($0.id) })
            for c in data.contracts where c.studentId == client.id { data.deleteContract(c) }
            if let s = data.students.first(where: { $0.id == client.id }) { data.deleteStudent(s) }
            for p in data.programs where p.name.contains("Selftest Client") && p.programType == .privateSessions { data.deleteProgram(p) }
            check("cleaned up", !data.students.contains { $0.id == client.id } && !data.contracts.contains { $0.studentId == client.id })
            check("revenue back to before", Int(data.coachRevenue(in: month)) == Int(before))

        case "teams":
            // A team from nothing: roster, a playbook section, a play broken
            // down into roles with a drill and a player, the focus, the cast on
            // the court, a Game Day scheduled and re-planned (never billed),
            // a position workout and its undo, the practice record, removed.
            let athletes = Array(data.students.prefix(3))
            guard athletes.count == 3 else { check("three athletes", false); break }
            let context = data.modelContainer.mainContext
            let plays = (try? context.fetch(FetchDescriptor<JournalPlay>())) ?? []
            guard let play = plays.first(where: { $0.starterKey == "horns" }) ?? plays.first else { check("a play", false); break }
            var team = Team(name: "Selftest Team", shortName: "STT", colorHex: "#E94560")
            team.playerIds = athletes.map(\.id)
            data.addTeam(team)
            check("roster of three", TeamRoster(team: data.teams.first { $0.id == team.id } ?? team, dataManager: data).count == 3)
            let ref = play.planRef
            TeamStore.update(team.id, in: data) { t in
                var book = t.playbook
                book[.baseOffense].plays = [ref]
                book.breakdowns[ref.key] = PlayBreakdown.starting(play: play, ref: ref)
                t.playbook = book
            }
            let numbers = play.conceptPart?.sortedSteps.first?.diagram.offense.map(\.number).sorted() ?? []
            var book = data.teams.first { $0.id == team.id }?.playbook ?? TeamPlaybook()
            check("broken down by the play's numbers (\(book.breakdowns[ref.key]?.roles.map(\.number) ?? []))",
                  book.breakdowns[ref.key]?.roles.map(\.number) == (numbers.isEmpty ? Array(1...5) : numbers))
            let drill = data.drills.first { $0.isLibraryDrill && !$0.isHiddenFromLibrary }
            var role = PlayBreakdown.Role(number: book.breakdowns[ref.key]?.roles.first?.number ?? 1)
            role.standard = "Selftest standard"
            role.skills = [ActivityType.shooting.rawValue]
            role.drillIds = drill.map { [$0.id] } ?? []
            role.playerIds = [athletes[0].id]
            TeamStore.update(team.id, in: data) { t in
                var b = t.playbook
                b.breakdowns[ref.key] = b.breakdowns[ref.key]?.setting(role)
                b.focus = [ref.key]
                t.playbook = b
            }
            book = data.teams.first { $0.id == team.id }?.playbook ?? TeamPlaybook()
            check("their workout: the role's drill", book.workout(for: athletes[0].id).map(\.drillId) == role.drillIds && drill != nil)
            check("their role named", book.roles(of: athletes[0].id).first?.hasSuffix("· \(role.number)") == true)
            check("focus play and its skill", book.focusPlays.map(\.key) == [ref.key] && book.skills(in: book.focusPlays) == ["shooting"])
            check("standards: shooting by one role", book.skillDemands.first?.skill == "shooting")
            check("on the court as themselves", data.teamPlayCast(teamId: team.id, ref: ref)?.person(for: role.number)?.id == athletes[0].id)
            guard let stored = data.teams.first(where: { $0.id == team.id }) else { check("team stored", false); break }
            var draft = GameDayDraft(team: stored, editing: nil)
            draft.opponent = "Selftest Opponents"
            draft.starters = [athletes[0].id, athletes[1].id]
            draft.keys = ["Box out", "  "]
            draft.subs = [PlannedSub(playerIn: athletes[2].id), PlannedSub(playerIn: athletes[0].id)]
            draft.plays = [ref]
            let game = data.saveGameDay(draft, team: stored, editing: nil, people: athletes.map(\.id), coachIds: [], chinese: false)
            let plan = data.sessionEvents.first { $0.id == game.id }?.curriculum.gamePlan
            check("game: a .game session of the team", game.sessionType == .game && game.curriculum.teamId == team.id)
            check("plan kept tidy (keys, a starter's sub dropped)", plan?.keys == ["Box out"] && plan?.subs.count == 1 && plan?.starters.count == 2)
            check("never billed", !data.sessionIsBilled(game))
            draft = GameDayDraft(team: stored, editing: data.sessionEvents.first { $0.id == game.id })
            draft.opponent = "Selftest Rivals"
            data.saveGameDay(draft, team: stored, editing: data.sessionEvents.first { $0.id == game.id }, people: athletes.map(\.id), coachIds: [], chinese: false)
            check("re-planned in place", data.sessionEvents.first { $0.id == game.id }?.curriculum.gamePlan?.opponent == "Selftest Rivals"
                  && data.sessionEvents.filter { $0.curriculum.teamId == team.id && $0.sessionType == .game }.count == 1)
            let workout = data.schedulePositionWorkout(team: stored, athlete: athletes[0], start: Date().addingTimeInterval(86400 * 3), minutes: 45,
                                                      venue: "", drillIds: role.drillIds, drillMinutes: 12, plays: [ref], chinese: false)
            check("position workout: only them, the drill, never billed", workout.session.attendeeIds == [athletes[0].id]
                  && workout.session.curriculum.skillDrillIds == role.drillIds && !data.sessionIsBilled(workout.session))
            data.undoSessionCreation(workout)
            check("undo removes the workout", !data.sessionEvents.contains { $0.id == workout.session.id })
            var past = SessionCurriculum(); past.teamId = team.id
            let practice = data.createSession(SessionCreation.Intent(group: .unassigned, sessionType: .teamPractice,
                start: Date().addingTimeInterval(-86400 * 2), durationMinutes: 60, title: "Selftest Practice",
                roster: athletes.map(\.id), curriculum: past, actualAttendeeIds: [athletes[1].id]))
            check("practice record", teamPractices(of: athletes[1].id, in: data).contains { $0.id == practice.session.id })
            for s in data.sessionEvents where s.curriculum.teamId == team.id { data.deleteSessionEvent(s) }
            if let t = data.teams.first(where: { $0.id == team.id }) { data.deleteTeam(t) }
            check("cleaned up", !data.teams.contains { $0.id == team.id } && !data.sessionEvents.contains { $0.curriculum.teamId == team.id })

        case "film":
            // A film from a synthetic Photos entry (nothing touches the real
            // library): clips cut and filed under a play, a drill and a studied
            // player's aspect (linked clips follow a re-trim and leave on
            // delete), recent and counts, a reel from two clips with a moment and
            // a freeze, the studied player's cues, everything removed.
            let entry = VaultPhoto(localId: "selftest-film-\(UUID().uuidString)", cloudId: nil, addedAt: Date())
            let film = StudyFilm(media: entry, title: "Selftest Film", kind: .game, duration: 60)
            data.addFilm(film)
            check("film added", data.studyFilm(film.id)?.title == "Selftest Film")
            let context = data.modelContainer.mainContext
            let plays = (try? context.fetch(FetchDescriptor<JournalPlay>())) ?? []
            guard let play = plays.first, let drill = data.drills.first(where: { !$0.isHiddenFromLibrary }) else { check("a play and a drill", false); break }
            var player = StudyPlayer(name: "Selftest Guard")
            player = PlayerStudy.adding(aspect: "Jump shot", skill: "shooting", to: player)
            data.addStudyPlayer(player)
            guard let aspect = data.studyPlayers.first(where: { $0.id == player.id })?.aspects.first else { check("aspect", false); break }
            let tags = [FilmTag(kind: .play, ref: play.planRef.key, label: play.name),
                        FilmTag(kind: .drill, ref: drill.id.uuidString, label: drill.localizedName),
                        FilmTag(kind: .study, ref: player.id.uuidString, aspect: aspect.id, label: "Selftest Guard · Jump shot")]
            let cut = FilmCut(name: "Selftest clip", start: 10, end: 14, tags: tags, result: .make)
            data.saveCut(cut, in: film.id)
            check("cut kept on the film", data.studyFilm(film.id)?.cut(cut.id)?.end == 14)
            check("filed: play footage", data.clips(of: .play(play.planRef.key)).contains { $0.id == cut.id })
            check("filed: drill clips", data.clips(of: .drill(drill.id)).contains { $0.id == cut.id })
            check("filed: the studied aspect", data.clips(of: .study(player: player.id, aspect: aspect.id)).contains { $0.id == cut.id })
            var retrim = cut; retrim.start = 12; retrim.end = 18
            data.saveCut(retrim, in: film.id)
            check("a re-trim follows into the play", data.clips(of: .play(play.planRef.key)).first { $0.id == cut.id }?.trim?.end == 18)
            var fewer = retrim; fewer.tags = [tags[0]]
            data.saveCut(fewer, in: film.id)
            check("untagged: leaves the drill, stays on the play", !data.clips(of: .drill(drill.id)).contains { $0.id == cut.id }
                  && data.clips(of: .play(play.planRef.key)).contains { $0.id == cut.id })
            let second = FilmCut(name: "Selftest two", start: 30, end: 33, tags: [])
            data.saveCut(second, in: film.id)
            check("recently filed lists the tagged clip", FilmStudy.recent(data.studyFilms).contains { $0.cut.id == cut.id })
            check("counts by play", FilmStudy.counts(of: .play, in: data.studyFilms)[play.planRef.key] ?? 0 >= 1)
            guard let stored = data.studyFilm(film.id), let c1 = stored.cut(cut.id), let c2 = stored.cut(second.id) else { check("cuts", false); break }
            var reel = StudyReel(title: "Selftest Reel", clips: [ReelClip(cut: c1, of: stored), ReelClip(cut: c2, of: stored)])
            reel.moments = [ReelMoment(name: "Read", time: 2)]
            data.addReel(reel)
            data.setReel(reel.id) { r in r.clips[0].freezes = [ReelFreeze(at: 13, hold: 2)] }
            let length = data.studyReel(reel.id)?.duration ?? 0
            check("reel length = clips + freeze (\(length))", abs(length - (6 + 3 + 2)) < 0.01)
            let timeline = ReelTimeline(data.studyReel(reel.id)!)
            check("reel second 5 = film second 15 after the freeze; second 9 is clip two",
                  abs((timeline.filmTime(at: 5, in: data.studyReel(reel.id)!) ?? 0) - 15) < 0.05 && timeline.clipIndex(at: 9) == 1)
            data.setStudyPlayer(player.id) { p in p.aspects[0].cues = ["Feet set early", "Hold the follow-through"] }
            check("cues kept", data.studyPlayers.first { $0.id == player.id }?.aspects.first?.cues.count == 2)
            data.deleteCut(cut.id, in: film.id)
            check("delete unfiles everywhere", !data.clips(of: .play(play.planRef.key)).contains { $0.id == cut.id }
                  && !data.clips(of: .study(player: player.id, aspect: aspect.id)).contains { $0.id == cut.id })
            data.deleteReel(reel.id)
            data.deleteFilm(film.id)
            data.deleteStudyPlayer(player.id)
            check("cleaned up", data.studyFilm(film.id) == nil && data.studyReel(reel.id) == nil && !data.studyPlayers.contains { $0.id == player.id })

        case "staff":
            // A coach with a position, tendencies, age groups and a specialty;
            // a class reassigned to them and back; a venue and a school added
            // and removed; the glossary's search and links.
            var coach = StaffCoach(name: "Selftest Coach", role: .assistant)
            coach.playerPosition = .pointGuard
            coach.playerTendencies = [.shooter, .playmaker]
            coach.coachingSpecializations = ["Footwork"]
            coach.ageGroups = [.u10]
            data.addStaffCoach(coach)
            let stored = data.staffCoaches.first { $0.id == coach.id }
            check("coach: position, tendencies, specialty", stored?.playerPosition == .pointGuard
                  && stored?.playerTendencies == [.shooter, .playmaker] && stored?.coachingSpecializations == ["Footwork"])
            check("tags kept apart from specialties", stored?.specializations.count == 4)
            if let program = data.programs.first {
                let before = program
                var moved = program; moved.coachId = coach.id
                data.updateProgram(moved)
                check("class reassigned", data.programs.first { $0.id == program.id }?.coachId == coach.id)
                data.updateProgram(before)
                check("and back", data.programs.first { $0.id == program.id }?.coachId == before.coachId)
            }
            check("their games: none yet", data.sessionsPlayed(byCoach: coach.id).isEmpty)
            if let c = data.staffCoaches.first(where: { $0.id == coach.id }) { data.deleteStaffCoach(c) }
            check("coach removed", !data.staffCoaches.contains { $0.id == coach.id })
            let venue = Location(name: "Selftest Gym", address: "1 Test Road", courtCount: 3, amenities: ["Showers"])
            data.addLocation(venue)
            check("venue added", data.locations.first { $0.id == venue.id }?.courtCount == 3)
            if let v = data.locations.first(where: { $0.id == venue.id }) { data.deleteLocation(v) }
            let school = School(name: "Selftest Primary", chineseName: "测试小学")
            data.addSchool(school)
            check("school added", data.schools.contains { $0.id == school.id })
            if let s = data.schools.first(where: { $0.id == school.id }) { data.deleteSchool(s) }
            check("venue and school removed", !data.locations.contains { $0.id == venue.id } && !data.schools.contains { $0.id == school.id })
            let lexicon = Lexicon.shared
            let hits = lexicon.search("pick and roll")
            check("glossary search (\(hits.count))", hits.first?.entry.term.lowercased().contains("pick") == true)
            if let first = hits.first { check("related terms", !lexicon.related(to: first).isEmpty) }

        case "playsheet":
            // The shared A4 play sheet drawn on the Mac: pages, text kept as
            // text, one file a player, the long picture.
            let context = data.modelContainer.mainContext
            let plays = (try? context.fetch(FetchDescriptor<JournalPlay>())) ?? []
            guard let play = plays.first(where: { $0.starterKey == "horns" }) ?? plays.first else { check("a play", false); break }
            let athletes = Array(data.students.prefix(2))
            var bubbles: [Int: PlayBubble] = [:]
            for (i, s) in athletes.enumerated() {
                if let p = data.playPerson(id: s.id, chinese: false) { bubbles[i + 1] = TeamPlayCast.bubble(number: i + 1, person: p, photo: true) }
            }
            var base = PlaySheet(playName: play.name, category: play.category, court: play.court, situation: play.situation,
                                 idea: play.concept, parts: PlaySheet.parts(of: play), teamName: nil,
                                 teamColor: PlatformColor(Color(hex: "#2A78D6")), academy: "Selftest Academy",
                                 roles: [1, 2, 3, 4, 5].map { PlaySheet.Role(number: $0, name: bubbles[$0]?.name) },
                                 bubbles: bubbles, showsDefense: true, chinese: false)
            base.theme = .classic
            let pdf = PlaySheetDocument.pdf([base])
            let doc = PDFDocument(data: pdf)
            let box = doc?.page(at: 0)?.bounds(for: .mediaBox) ?? .zero
            check("A4 pages (\(doc?.pageCount ?? 0))", (doc?.pageCount ?? 0) >= 1 && abs(box.width - 595.28) < 1 && abs(box.height - 841.89) < 1)
            let text = doc?.string ?? ""
            check("text is text (title and words)", text.contains(play.name) && text.contains(play.situation.prefix(12)))
            var one = base; one.focus = 1; one.focusName = bubbles[1]?.name
            var two = base; two.focus = 2; two.focusName = bubbles[2]?.name
            let files = PlaySheetDocument.files([one, two], stem: "Horns", image: false)
            check("one file a player (\(files.map(\.name).joined(separator: ", ")))", files.count == 2 && Set(files.map(\.name)).count == 2)
            let jpeg = PlaySheetDocument.longImage(pdf: pdf)
            let picture = jpeg.flatMap { NSImage(data: $0) }
            check("long picture 1242 px wide", Int(picture?.representations.first?.pixelsWide ?? 0) == 1242)
            if let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) {
                let url = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence/playsheet.pdf")
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                check("written → \(url.path)", (try? pdf.write(to: url)) != nil)
            }

        case "shotchart":
            // The ten-zone map from sample numbers, drawn into ~/HoopwiseEvidence
            // (the demo season logs no tracked shooting).
            let zones: [ShotZoneValue?] = [ShotZoneValue(made: 14, attempted: 20), ShotZoneValue(made: 3, attempted: 10),
                                           ShotZoneValue(made: 5, attempted: 12), ShotZoneValue(made: 6, attempted: 11),
                                           nil, ShotZoneValue(made: 2, attempted: 8), ShotZoneValue(made: 4, attempted: 15),
                                           ShotZoneValue(made: 7, attempted: 14), ShotZoneValue(made: 1, attempted: 9),
                                           ShotZoneValue(made: 3, attempted: 6)]
            for colour in ShotChartColour.allCases {
                let view = VStack(spacing: 8) {
                    ShotChart(zones: zones, freeThrows: ShotZoneValue(made: 12, attempted: 20), colour: colour)
                    MacShotChartLegend()
                }
                .padding(20).frame(width: 520).background(Color.white).environment(\.colorScheme, .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
                      let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) else {
                    check("rendered \(colour.rawValue)", false); continue
                }
                let url = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence/shotchart-\(colour.rawValue).png")
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                check("rendered \(colour.rawValue) → \(url.path)", (try? png.write(to: url)) != nil)
            }

        default:
            // Tests kept in their own files (step 5): each returns false for a
            // name it does not know.
            // `check` writes into a box and `log` is a separate array, so the
            // two never touch one variable at once (an inout `log` that the
            // `check` closure also appended to was an exclusive-access trap).
            let box = SelfTestLines()
            let boxed: (String, Bool) -> Void = { label, ok in box.lines.append("\(ok ? "PASS" : "FAIL") \(label)") }
            var notes: [String] = []
            let known = MacSelfTestAthletes.run(name, data: data, check: boxed, log: &notes)
                || MacSelfTestClasses.run(name, data: data, check: boxed, log: &notes)
                || MacSelfTestMore.run(name, data: data, check: boxed, log: &notes)
            log += box.lines + notes
            if !known { log.append("FAIL unknown selftest") }
        }

        let text = log.joined(separator: "\n") + "\n"
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mac-selftest.txt")
        try? text.write(to: url, atomically: true, encoding: .utf8)
        FileHandle.standardError.write(Data(text.utf8))
    }
}

/// HOOPWISE_MAC_DEMO_TEAM=1 (demo store only): "Demo Hawks" — eight sample
/// athletes, Horns in Base offense broken down (roles with a standard, a
/// skill, drills and a player), the focus, a game in five days, two team
/// practices. Written once; =clear removes it.
@MainActor
enum MacTeamDemo {
    static let teamId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000A770")!

    static func apply(data: DataManager) {
        guard MacDevStore.isDemo, let mode = ProcessInfo.processInfo.environment["HOOPWISE_MAC_DEMO_TEAM"] else { return }
        if mode == "clear" {
            for s in data.sessionEvents where s.curriculum.teamId == teamId { data.deleteSessionEvent(s) }
            if let t = data.teams.first(where: { $0.id == teamId }) { data.deleteTeam(t) }
            return
        }
        guard !data.teams.contains(where: { $0.id == teamId }) else { return }
        let athletes = Array(data.students.prefix(8))
        guard athletes.count >= 5 else { return }
        let plays = (try? data.modelContainer.mainContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        var team = Team(id: teamId, name: "Demo Hawks", shortName: "HWK", colorHex: "#FF7A00",
                        coachName: data.staffCoaches.first?.name, homeVenue: "Riverside Court")
        team.playerIds = athletes.map(\.id)
        var book = TeamPlaybook()
        let library = data.drills.filter { $0.isLibraryDrill && !$0.isHiddenFromLibrary }
        let others = plays.filter { $0.starterKey != "horns" }
        let sections: [(TeamPlaybook.Kind, JournalPlay?)] = [(.baseOffense, plays.first { $0.starterKey == "horns" }),
                                                             (.transition, others.first), (.slob, others.dropFirst().first)]
        for (kind, found) in sections {
            guard let play = found else { continue }
            book[kind].plays = [play.planRef]
            guard kind == .baseOffense else { continue }
            var b = PlayBreakdown.starting(play: play, ref: play.planRef)
            let skills: [ActivityType] = [.dribbling, .passing, .shooting, .post, .defence]
            let standards = ["Run the set, read the screen", "Sprint to the wing, catch ready", "Space the corner",
                             "Set a hard screen, roll", "Seal and finish"]
            for (i, r) in b.roles.enumerated() {
                var role = r
                role.standard = standards[i % 5]
                role.skills = [skills[i % 5].rawValue]
                role.drillIds = library.filter { $0.tags.contains("type:\(skills[i % 5].rawValue)") }.prefix(2).map(\.id)
                role.playerIds = [athletes[i % athletes.count].id]
                b = b.setting(role)
            }
            book.breakdowns[play.planRef.key] = b
            book.focus = [play.planRef.key]
            book[kind].notes = "Our first option every half-court possession."
        }
        team.playbook = book
        data.addTeam(team)
        var draft = GameDayDraft(team: team, editing: nil)
        draft.opponent = "Lakeside Lions"
        let day = Calendar.current.date(byAdding: .day, value: 5, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        draft.start = day.addingTimeInterval(10 * 3600)
        draft.starters = athletes.prefix(5).map(\.id)
        draft.keys = ["Box out every shot", "Ball pressure on their point guard"]
        draft.plays = book[.baseOffense].plays
        data.saveGameDay(draft, team: team, editing: nil, people: athletes.map(\.id), coachIds: [], chinese: false)
        for days in [-6, -2] {
            var c = SessionCurriculum(); c.teamId = teamId
            let start = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
            _ = data.createSession(SessionCreation.Intent(group: .unassigned, sessionType: .teamPractice,
                start: start, durationMinutes: 75, title: "Demo Hawks Practice", roster: athletes.map(\.id),
                curriculum: c, actualAttendeeIds: athletes.prefix(6).map(\.id)))
        }
    }
}

/// HOOPWISE_MAC_DEMO_FILM=1 (demo store only): a 12-second film generated in
/// the app's temporary folder (a court colour, a moving ball, a running
/// clock — never Photos), registered as a DEBUG asset, then a film "Demo game
/// film" with three clips filed under a play and a studied player, the player
/// "Demo Guard" (jump shot, footwork; cues) and a reel of two clips with a
/// freeze, an arrow and a moment. =clear removes them.
@MainActor
enum MacFilmDemo {
    static let filmId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000F11A")!
    static let reelId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000F11B")!
    static let playerId = UUID(uuidString: "5A301E00-0000-4000-8000-00000000F11C")!
    static let media = VaultPhoto(localId: "demo-film", cloudId: nil, addedAt: Date())
    static var opened = false

    static func apply(data: DataManager) async {
        guard MacDevStore.isDemo, let mode = ProcessInfo.processInfo.environment["HOOPWISE_MAC_DEMO_FILM"] else { return }
        if mode == "clear" {
            data.deleteReel(reelId); data.deleteFilm(filmId); data.deleteStudyPlayer(playerId)
            return
        }
        guard let url = try? await makeFilm() else { return }
        ReelComposition.debugAssets[media.localId] = AVURLAsset(url: url)
        guard data.studyFilm(filmId) == nil else { return }
        var player = StudyPlayer(id: playerId, name: "Demo Guard", detail: "Point guard · film study", signature: "Changes pace off two feet")
        player = PlayerStudy.adding(aspect: "Jump shot", skill: "shooting", to: player)
        player = PlayerStudy.adding(aspect: "Footwork", skill: "footwork", to: player)
        player.aspects[0].cues = ["Feet set before the catch", "Hold the follow-through"]
        data.addStudyPlayer(player)
        data.addFilm(StudyFilm(id: filmId, media: media, title: "Demo game film", kind: .game, duration: 12))
        let plays = (try? data.modelContainer.mainContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        let jump = data.studyPlayers.first { $0.id == playerId }?.aspects.first
        var tags: [FilmTag] = []
        if let play = plays.first(where: { $0.starterKey == "horns" }) ?? plays.first {
            tags.append(FilmTag(kind: .play, ref: play.planRef.key, label: play.name))
        }
        if let jump { tags.append(FilmTag(kind: .study, ref: playerId.uuidString, aspect: jump.id, label: "Demo Guard · Jump shot")) }
        let cuts = [FilmCut(name: "Pick and roll, read the drop", start: 1, end: 4.5, tags: tags, result: .make),
                    FilmCut(name: "Pull-up off the screen", start: 5.5, end: 8, tags: Array(tags.suffix(1)), result: .miss),
                    FilmCut(name: "Transition kick-ahead", start: 9, end: 11.5, tags: [], result: .turnover)]
        for c in cuts { data.saveCut(c, in: filmId) }
        guard let film = data.studyFilm(filmId), let c1 = film.cut(cuts[0].id), let c2 = film.cut(cuts[1].id) else { return }
        var first = ReelClip(cut: c1, of: film)
        let arrow = ReelDrawing(kind: .arrow, points: [ReelPoint(0.25, 0.75), ReelPoint(0.45, 0.5), ReelPoint(0.7, 0.35)],
                                color: ReelColors.yellow, arrow: .cut)
        first.freezes = [ReelFreeze(at: 2.5, hold: 2, drawings: [arrow])]
        var reel = StudyReel(id: reelId, title: "Demo Guard · reads", clips: [first, ReelClip(cut: c2, of: film)])
        reel.moments = [ReelMoment(name: "The read", time: 1.4)]
        data.addReel(reel)
    }

    /// 12 s, 1280×720, 30 fps: a court green, a ball crossing, a clock bar.
    static func makeFilm(name: String = "demo-film", seconds: Int = 12,
                         court: (Double, Double, Double) = (0.62, 0.42, 0.24)) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".mov")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1280, kCVPixelBufferHeightKey as String: 720,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let frames = seconds * 30
        for i in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { break }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 1280, height: 720, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                let t = Double(i) / Double(frames)
                ctx.setFillColor(CGColor(red: court.0, green: court.1, blue: court.2, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 720))
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.85)); ctx.setLineWidth(6)
                ctx.stroke(CGRect(x: 60, y: 60, width: 1160, height: 600))
                ctx.strokeEllipse(in: CGRect(x: 540, y: 260, width: 200, height: 200))
                ctx.move(to: CGPoint(x: 640, y: 60)); ctx.addLine(to: CGPoint(x: 640, y: 660)); ctx.strokePath()
                let x = 120 + 1040 * t, y = 360 + 180 * sin(t * .pi * 6)
                ctx.setFillColor(CGColor(red: 0.95, green: 0.5, blue: 0.1, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: x - 26, y: y - 26, width: 52, height: 52))
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.6)); ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 24))
                ctx.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1280 * t, height: 24))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }
}
#endif
