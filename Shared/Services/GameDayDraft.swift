import Foundation

/// A Game Day as its sheet edits it — opponent, where, tip-off, length, venue,
/// quarters, lineup, rotation, defense, plays, keys, the opponent — and THE
/// writer that turns it into the `.game` session (new: through SessionCreation,
/// never billed; editing: onto the STORED session, games and marks kept).
/// The iPhone's Game Day sheet and the Mac's share it.
struct GameDayDraft {
    var opponent = ""
    var isHome = true
    var start: Date
    var minutes = 60
    var venue = ""
    var starters: [UUID] = []
    var plays: [SessionPlayRef] = []
    var keys: [String] = [""]
    var opponentNotes = ""
    var subs: [PlannedSub] = []
    var defense: GameDefense?
    var defenseNote = ""
    /// "" = one game, "time" or "points".
    var periodsMode = ""
    var quarterMinutes = 10
    var quarterPoints = 30
    var threats: [OpponentPlayer] = []

    init(team: Team, editing: SessionEvent?) {
        let plan = editing?.curriculum.gamePlan ?? GamePlan()
        opponent = plan.opponent
        isHome = plan.isHome
        start = editing?.startTime ?? Self.defaultStart()
        minutes = editing.map { max(20, $0.durationMinutes) } ?? 60
        venue = editing?.location ?? team.homeVenue ?? ""
        starters = plan.starters
        plays = editing?.curriculum.plays ?? []
        keys = plan.keys.isEmpty ? [""] : plan.keys
        opponentNotes = plan.opponentNotes
        subs = plan.subs
        defense = plan.defense
        defenseNote = plan.defenseNote
        periodsMode = plan.periods?.mode.rawValue ?? ""
        quarterMinutes = plan.periods?.minutes ?? 10
        quarterPoints = plan.periods?.points ?? 30
        threats = plan.threats
    }

    /// Next Saturday at 10:00 — a likely game slot, changed in one tap.
    static func defaultStart(now: Date = Date()) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(hour: 10, minute: 0, weekday: 7),
                                  matchingPolicy: .nextTime) ?? now
    }

    static let whenPresets: [(en: String, zh: String)] = [
        ("Early first half", "上半场开始不久"), ("Mid first half", "上半场中段"), ("Late first half", "上半场末"),
        ("Start of second half", "下半场开始"), ("Mid second half", "下半场中段"), ("Late in the game", "比赛末段"),
    ]

    /// The plan as stored: starters and subs only for people on the team,
    /// a sub whose player now starts dropped, blank keys and players left out.
    func plan(over base: GamePlan, people: Set<UUID>) -> GamePlan {
        var plan = base
        plan.opponent = opponent.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.isHome = isHome
        plan.starters = starters.filter { people.contains($0) }
        plan.keys = keys.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        plan.opponentNotes = opponentNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let starting = plan.starters
        plan.subs = subs.filter { people.contains($0.playerIn) && !starting.contains($0.playerIn) }
            .map { sub in
                var s = sub
                s.when = s.when.trimmingCharacters(in: .whitespacesAndNewlines)
                if let out = s.playerOut, !starting.contains(out) { s.playerOut = nil }
                return s
            }
        plan.defense = defense
        plan.defenseNote = defenseNote.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.periods = GamePeriods.Mode(rawValue: periodsMode).map {
            GamePeriods(mode: $0, minutes: quarterMinutes, points: quarterPoints)
        }
        plan.threats = threats.filter { t in
            !t.number.trimmingCharacters(in: .whitespaces).isEmpty || !t.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return plan
    }
}

extension SwiftDataManager {
    /// THE writer of a Game Day. `people` = the team's athletes and its coaches
    /// (who may be in the lineup); `coachIds` join the session's coaches.
    @discardableResult
    func saveGameDay(_ draft: GameDayDraft, team: Team, editing: SessionEvent?,
                     people: [UUID], coachIds: [UUID], chinese: Bool) -> SessionEvent {
        let plan = draft.plan(over: editing?.curriculum.gamePlan ?? GamePlan(), people: Set(people))
        let place = draft.venue.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = plan.title(team: team.name, chinese: chinese)
        if let editing {
            // Onto the STORED session (never a rebuilt record); games, marks
            // and results keep the store's values (keepLiveFields).
            var session = sessionEvents.first { $0.id == editing.id } ?? editing
            session.curriculum.gamePlan = plan
            session.curriculum.plays = draft.plays
            session.title = title
            session.date = draft.start
            session.startTime = draft.start
            session.endTime = draft.start.addingTimeInterval(TimeInterval(draft.minutes * 60))
            session.location = place.isEmpty ? nil : place
            for id in coachIds where !session.curriculum.coachIds.contains(id) {
                session.curriculum.coachIds.append(id)
            }
            updateSessionEvent(session)
            return session
        }
        var curriculum = SessionCurriculum()
        curriculum.teamId = team.id
        curriculum.coachIds = coachIds
        curriculum.gamePlan = plan
        curriculum.plays = draft.plays
        let result = createSession(SessionCreation.Intent(
            group: .unassigned,
            sessionType: .game,
            start: draft.start,
            durationMinutes: draft.minutes,
            title: title,
            location: place.isEmpty ? nil : place,
            roster: people.filter { !coachIds.contains($0) },
            curriculum: curriculum,
            createdByCoachId: loggedInCoachId))
        return result.session
    }
}
