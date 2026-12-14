#if DEBUG && HOOPWISE_MACDEV
import SwiftUI
import SwiftData
import PDFKit

/// Self-tests for the class page, phases and new sessions (HOOPWISE_MAC_OPEN=selftest:<name>). Returns false for
/// a name it does not know. Demo store only; never Photos, Calendar or Spotlight.
@MainActor
enum MacSelfTestClasses {
    static func run(_ name: String, data: DataManager, check: (String, Bool) -> Void, log: inout [String]) -> Bool {
        switch name {
        case "classwork":
            classwork(data: data, check: check, log: &log)
        case "cycleseed":
            // For captures only (a tagged demo store): the weekly group class gets
            // a 12-week cycle that stays, and a series laid over its first phase.
            guard let program = data.programs.first(where: { !SessionPrivacy.isPrivate($0) && !$0.recurringDays.isEmpty && $0.skillTargets?.guide == nil }),
                  !data.microCycles.contains(where: { $0.programId == program.id }) else { log.append("info already seeded"); break }
            let start = Calendar.current.startOfDay(for: Date())
            let input = CyclePlanner.Input(program: program, start: start,
                                           target: Calendar.current.date(byAdding: .day, value: 12 * 7 - 1, to: start)!, level: 3, emphasis: [])
            let r = CyclePlanner.apply(CyclePlanner.plan(input), input: input, dataManager: data)
            check("seeded \(r.phases) phases", r.phases > 0)
        default:
            return false
        }
        return true
    }

    /// Every write path the step-5 class work added, each undone again.
    private static func classwork(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        guard let program = data.programs.first(where: { !SessionPrivacy.isPrivate($0) && !$0.recurringDays.isEmpty && $0.skillTargets?.guide == nil }) else {
            log.append("FAIL no weekly group class"); return
        }
        let id = program.id
        let undo = UndoManager()
        undo.groupsByEvent = false
        func step(_ body: () -> Void) { undo.beginUndoGrouping(); body(); undo.endUndoGrouping() }
        func stored() -> Program { data.programs.first { $0.id == id }! }
        func sessions() -> [SessionEvent] { data.sessionEvents.filter { $0.programId == id } }
        func phases() -> [MicroCycle] { data.microCycles.filter { $0.programId == id }.sorted { $0.phaseNumber < $1.phaseNumber } }
        log.append("info class \(program.name): \(sessions().count) sessions, \(phases().count) phases")

        // Skill targets (CLS-036): only the axes change; undo puts them back.
        let targetsBefore = stored().skillTargets
        step { ClassWrites.saveTargets(["shooting": 7, "defense": 6], programId: id, data: data, undoManager: undo) }
        check("targets saved", stored().skillTargets?.target(.shooting) == 7 && stored().skillTargets?.target(.defense) == 6)
        check("targets keep the level", stored().skillTargets?.level == targetsBefore?.level)
        undo.undo()
        check("targets undone", (stored().skillTargets?.axes ?? [:]) == (targetsBefore?.axes ?? [:]))

        // Training level (CLS-029).
        let levelBefore = stored().skillTargets?.level
        let newLevel = (levelBefore ?? 3) == 5 ? 4 : 5
        step { ClassWrites.setLevel(newLevel, programId: id, data: data, undoManager: undo) }
        check("level set to \(newLevel)", stored().skillTargets?.level == newLevel)
        undo.undo()
        check("level undone", stored().skillTargets?.level == levelBefore)

        // Plan a cycle (PHS-011) over 8 weeks from after the last phase / today.
        let sessionsBefore = Set(sessions().map(\.id)), phasesBefore = Set(phases().map(\.id))
        let start = max(Calendar.current.startOfDay(for: CyclePlanner.nextCycleStart(programId: id, phases: data.microCycles) ?? Date()),
                        Calendar.current.startOfDay(for: Date()))
        let input = CyclePlanner.Input(program: stored(), start: start,
                                       target: Calendar.current.date(byAdding: .day, value: 8 * 7 - 1, to: start)!,
                                       level: 3, emphasis: [])
        let planned = CyclePlanner.plan(input)
        check("cycle preview has phases (\(planned.count))", !planned.isEmpty)
        var result = CyclePlanner.Result()
        step {
            let before = ClassSnapshot(data, programId: id)
            result = CyclePlanner.apply(planned, input: input, dataManager: data)
            before.registerUndo(undo, data: data, name: "Plan a Cycle")
        }
        log.append("info cycle: \(result.phases) phases · \(result.sessionsCreated) new sessions · \(result.sessionsPlanned) plans")
        check("cycle made its phases", result.phases == planned.count && phases().count == phasesBefore.count + planned.count)
        check("cycle sessions are in the new phases", sessions().filter { !sessionsBefore.contains($0.id) }
            .allSatisfy { s in s.microCycleId.map { !phasesBefore.contains($0) } ?? false })

        // Manage Phases: reorder two new phases (PHS-005); undo puts their dates back.
        let newPhases = phases().filter { !phasesBefore.contains($0.id) }
        if newPhases.count >= 2, let i = phases().firstIndex(where: { $0.id == newPhases[0].id }) {
            let first = newPhases[0], second = newPhases[1]
            step {
                let before = ClassSnapshot(data, programId: id)
                data.reorderPhases(in: id, oldIndices: IndexSet(integer: i), newOffset: i + 2)
                before.registerUndo(undo, data: data, name: "Reorder Phases")
            }
            let movedFirst = data.microCycles.first { $0.id == first.id }!, movedSecond = data.microCycles.first { $0.id == second.id }!
            check("reorder swaps the two phases", movedSecond.phaseNumber < movedFirst.phaseNumber
                  && (movedSecond.startDate ?? .distantFuture) < (movedFirst.startDate ?? .distantPast))
            undo.undo()
            let back = data.microCycles.first { $0.id == first.id }!
            check("reorder undone", back.phaseNumber == first.phaseNumber && back.startDate == first.startDate)
            undo.redo()
            check("reorder redone", data.microCycles.first { $0.id == first.id }!.phaseNumber == movedFirst.phaseNumber)
            undo.undo()
        } else {
            log.append("info fewer than two new phases — reorder not run")
        }

        // A recurring drill over a phase's upcoming sessions (PHS-008), then removed (PHS-007).
        if let phase = newPhases.first {
            let upcoming = PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id)
            let inUse = Set(upcoming.flatMap { $0.curriculum.warmupDrillIds + $0.curriculum.skillDrillIds })
            if let drill = data.drills.first(where: { $0.isLibraryDrill && !$0.isHiddenFromLibrary && !inUse.contains($0.id) }), !upcoming.isEmpty {
                var added = 0
                step { added = PhaseDrillWrites.apply(.add([drill.id], .warmup), to: upcoming.map(\.id), programId: id, data: data, undoManager: undo) }
                let holding = PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id).filter { $0.curriculum.warmupDrillIds.contains(drill.id) }
                check("recurring drill in \(added) of \(upcoming.count) sessions", added == upcoming.count && holding.count == upcoming.count)
                let usage = PhaseDrillEditing.usage(in: PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id))
                check("drills in this phase shows it n/n", usage.first { $0.drillId == drill.id }?.sessionIds.count == upcoming.count)
                undo.undo()
                check("recurring drill undone", !PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id)
                    .contains { $0.curriculum.warmupDrillIds.contains(drill.id) })
                undo.redo()
                let some = Array(upcoming.prefix(2).map(\.id))
                var removed = 0
                step { removed = PhaseDrillWrites.apply(.remove([drill.id]), to: some, programId: id, data: data, undoManager: undo) }
                check("removed from \(removed) chosen sessions, kept in the rest", removed == some.count
                      && PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id)
                        .filter { $0.curriculum.warmupDrillIds.contains(drill.id) }.count == upcoming.count - some.count)
                undo.undo()
                undo.undo()
            } else {
                log.append("info no drill or no upcoming session for the recurring-drill test")
            }

            // A series spread over the phase (PHS-009).
            if let series = DrillSeries.all(in: data.drills).first(where: { $0.levels.count >= 2 }) {
                let over = PhaseDrillEditing.editableSessions(data.sessionEvents, phaseId: phase.id)
                var n = 0
                step { n = PhaseDrillWrites.spread(series, block: .skills, overflow: .stop, over: over, programId: id, data: data, undoManager: undo) }
                let firstLevel = series.levels[0]
                let firstSession = data.sessionEvents.first { $0.id == over.first?.id }
                check("series \(series.displayName) spread over \(n) sessions, level 1 first",
                      n > 0 && firstSession?.curriculum.skillDrillIds.contains(firstLevel) == true)
                // Nothing changes, so nothing is registered (no group: an empty one would take an undo).
                let again = PhaseDrillWrites.spread(series, block: .skills, overflow: .stop, over: over, programId: id, data: data, undoManager: undo)
                check("spreading again changes nothing (never doubles)", again == 0)
                undo.undo()
                check("series undone", data.sessionEvents.first { $0.id == over.first?.id }?.curriculum == over.first?.curriculum)
            } else {
                log.append("info no drill series — spread not run")
            }

            // Add a session inside the phase (PHS-003).
            let day = ClassSessionDay.next(for: stored(), inside: phase, data: data)
            check("add-a-session opens inside or after the phase", Calendar.current.startOfDay(for: day) >= Calendar.current.startOfDay(for: phase.startDate ?? Date()))
            let made = data.addSessions(programId: id, type: .training, days: [Calendar.current.startOfDay(for: day)], start: day,
                                        minutes: 60, title: program.name, location: nil, organization: nil)
            let landed = made.first?.session
            let window = landed.flatMap { s in data.microCycles.first { p in
                p.programId == id && p.startDate != nil && p.endDate != nil
                    && SessionIntegrity.phaseWindow(start: p.startDate!, end: p.endDate!, contains: s.startTime, calendar: .current) } }
            check("the added session is on a free day and filed by its date (\(window?.title ?? "no phase"))",
                  landed != nil && landed?.microCycleId == window?.id
                  && sessions().filter { Calendar.current.isDate($0.startTime, inSameDayAs: day) }.count == 1)
            for r in made.reversed() { data.undoSessionCreation(r) }
        }

        undo.undo()   // the cycle
        check("cycle undone: phases back to \(phasesBefore.count)", Set(phases().map(\.id)) == phasesBefore)
        check("cycle undone: sessions back to \(sessionsBefore.count)", Set(sessions().map(\.id)) == sessionsBefore)

        // Clean up duplicates (CLS-011): a second session at the same time is merged away.
        if let next = sessions().filter({ $0.startTime > Date() && $0.status == .scheduled }).min(by: { $0.startTime < $1.startTime }) {
            let twin = data.createSession(SessionCreation.Intent(group: .program(id), start: next.startTime,
                                                                 durationMinutes: next.durationMinutes, createdByCoachId: data.loggedInCoachId))
            let dupes = data.duplicateSessionGroups(forProgramId: id).reduce(0) { $0 + max(0, $1.count - 1) }
            check("a twin is counted as a duplicate (\(dupes))", dupes >= 1)
            let removed = data.dedupeProgramSessions(forProgramId: id)
            check("cleanup removed \(removed)", removed >= 1 && data.duplicateSessionGroups(forProgramId: id).isEmpty)
            check("one session left at that time", sessions().filter { $0.startTime == next.startTime && !SessionLifecycle.didNotHappen($0) }.count == 1)
            _ = twin
        }

        // Delete upcoming in series (CAL-014): only what is ahead goes.
        let extendBefore = Set(sessions().map(\.id))
        let added = data.extendSchedule(programId: id, weeks: 3)
        if added > 1, let one = sessions().filter({ !extendBefore.contains($0.id) }).min(by: { $0.startTime < $1.startTime }) {
            let ahead = data.upcomingInSeries(of: one)
            check("series offers \(ahead.count) upcoming", ahead.count == added)
            let gone = data.deleteRecurringSeries(of: one)
            check("deleted \(gone) upcoming, held kept", gone == added && Set(sessions().map(\.id)) == extendBefore)
        } else {
            log.append("info extend added \(added) — series delete not run")
        }

        // The Guide's sessions (CLS-014) on a class following U10 C.
        let guideBefore = ClassSnapshot(data, programId: id)
        data.followGuide(programId: id, age: "U10", track: "C", phase: 1, replacePlanned: false, alignPhases: false)
        let needed = data.guideSessionsNeeded(programId: id)
        log.append("info Guide needs \(needed) more sessions")
        if needed > 0 {
            let n = data.extendSchedule(programId: id, sessions: needed)
            check("Add the \(needed): \(n) added, none needed after", n == needed && data.guideSessionsNeeded(programId: id) == 0)
        }
        data.stopGuide(programId: id)
        guideBefore.restore(data)
        check("Guide test undone", Set(sessions().map(\.id)) == Set(guideBefore.sessions.keys) && stored().skillTargets?.guide == nil)

        // Team practice (ASN-002/004).
        // A scratch team when the store has none (deleted again below).
        var scratchTeam: Team?
        if !data.teams.contains(where: { !$0.playerIds.isEmpty }) {
            let t = Team(name: "Self-test Team", shortName: "STT", playerIds: Array(data.students.prefix(4).map(\.id)), homeVenue: "Riverside Court")
            data.addTeam(t)
            scratchTeam = t
        }
        defer { if let t = scratchTeam { data.deleteTeam(t) } }
        if let team = data.teams.first(where: { !$0.playerIds.isEmpty }) {
            let day = Calendar.current.date(byAdding: .day, value: 9, to: Calendar.current.startOfDay(for: Date()))!
            let made = data.addTeamPractices(team: team, days: [day, Calendar.current.date(byAdding: .day, value: 7, to: day)!],
                                             start: Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: day)!,
                                             minutes: 75, location: team.homeVenue, chinese: false)
            let s = made.first?.session
            check("team practice: two, one series", made.count == 2 && made[0].session.seriesId != nil && made[0].session.seriesId == made[1].session.seriesId)
            check("team practice: no class, team's roster and team id", s?.programId == nil && s?.sessionType == .teamPractice
                  && s?.curriculum.teamId == team.id && Set(s?.attendeeIds ?? []).isSubset(of: Set(team.playerIds)))
            for r in made.reversed() { data.undoSessionCreation(r) }
            check("team practice undone", !data.sessionEvents.contains { m in made.contains { $0.session.id == m.id } })
        } else {
            log.append("info no team — team practice not run")
        }

        // The Parent Guide (CLS-037): A4 PDF with text, and the long image.
        let guideInput = ProgramGuideDocument.makeInput(program: stored(), dataManager: data, notes: ProgramGuideStore.notes(for: id),
                                                  academyName: ProgramGuideStore.academyName(for: data.organizationScope.of(stored())),
                                                  isChinese: false)
        if let url = try? ProgramGuideDocument.renderPDF(guideInput), let pdf = PDFDocument(url: url) {
            let size = pdf.page(at: 0)?.bounds(for: .mediaBox).size ?? .zero
            check("parent guide: \(pdf.pageCount) A4 page(s) with text", pdf.pageCount >= 1 && abs(size.width - 595) < 2
                  && (pdf.string ?? "").contains(stored().name))
        } else {
            check("parent guide PDF", false)
        }
        if let image = try? ProgramGuideDocument.renderLongImage(guideInput), let picture = NSImage(contentsOf: image) {
            check("parent guide long image \(Int(picture.size.width))×\(Int(picture.size.height))", picture.size.height > picture.size.width)
        } else {
            check("parent guide long image", false)
        }
        log.append("info gaps: " + ProgramGuideDocument.gaps(in: guideInput).joined(separator: " · "))
    }
}
#endif
