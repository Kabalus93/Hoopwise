import Foundation

// MARK: - What adding or removing an athlete touches (4 Dec 2026, Luther)
//
// "If I remove or add a student at the session level, then it should only
// add / remove them to that particular session. If I remove or add them at the
// class level then they would be added / removed from all sessions going
// forward. Important though that in either case I am made aware of whether or
// not their game data is being carried or deleted too (preferably never
// automatically delete)."
//
// THE RULES:
//   · SESSION LEVEL (the session page's Add Athlete and Manage Students): that
//     one session's roster. The class and its other sessions are untouched.
//   · CLASS LEVEL (the class page's roster): the class and its UPCOMING
//     sessions — scheduled ones that have not started. Sessions already held
//     or under way keep them as they were.
//   · GAME DATA IS NEVER DELETED by either. A game stat belongs to the game it
//     was scored in and stays on the athlete's profile and card; removing
//     someone from a roster never touches a game. Wrong stats are corrected in
//     the game itself.
//   · A removed athlete's ATTENDANCE MARK on the session(s) they leave is
//     cleared, so nothing stays charged for a session they are no longer on
//     (the one redemption authority returns it).
// Pure: it says what a change will touch, so the screens can say it first.
enum RosterImpact {

    /// Games `id` took part in across `sessions` — played games, in sessions
    /// that happened (GameStatsReport's own rules).
    static func games(of id: UUID, in sessions: [SessionEvent]) -> Int {
        sessions.filter { !SessionLifecycle.didNotHappen($0) }.reduce(0) { total, session in
            total + session.games.filter { GameStatsReport.played($0) && $0.participants[id] != nil }.count
        }
    }

    /// `id` has an attendance mark on the session.
    static func hasMark(_ id: UUID, in session: SessionEvent) -> Bool {
        session.actualAttendeeIds.contains(id) || session.excusedAbsences.contains(id)
            || session.unexcusedAbsences.contains(id)
    }

    /// A session is under way or over (its start has come): someone added to it
    /// was there, so they are marked present; before that they are only
    /// expected — they used to be marked present (and charged) on a session
    /// days away, and every classmate then read "Absent" on it.
    static func hasStarted(_ session: SessionEvent, now: Date) -> Bool {
        session.status == .inProgress || session.status == .completed || session.startTime <= now
    }

    // MARK: Session level

    struct SessionRemoval: Equatable {
        /// Removed athletes with a mark here (it will be cleared).
        var marked: [UUID] = []
        /// Games they played in THIS session (kept, still counted).
        var gamesHere = 0
    }

    static func sessionRemoval(_ ids: [UUID], from session: SessionEvent) -> SessionRemoval {
        SessionRemoval(marked: ids.filter { hasMark($0, in: session) },
                       gamesHere: ids.reduce(0) { $0 + games(of: $1, in: [session]) })
    }

    /// What taking `names` off one session does, in words — the class stays,
    /// the mark is cleared and refunded, no game data is deleted.
    static func sessionRemovalMessage(names: [String], removal: SessionRemoval, chinese: Bool) -> String {
        let who = names.prefix(3).joined(separator: chinese ? "、" : ", ")
            + (names.count > 3 ? (chinese ? " 等 \(names.count) 人" : " and \(names.count - 3) more") : "")
        var lines = [chinese ? "\(who)只离开这节课；训练班和其他课不变。"
                             : "\(who) \(names.count == 1 ? "leaves" : "leave") this session only; the class and its other sessions are unchanged."]
        if !removal.marked.isEmpty {
            lines.append(chinese ? "这节课的考勤会清除，已扣的课时退回。"
                                 : "The attendance mark here is cleared, and any session it charged goes back to the balance.")
        }
        let games = removal.gamesHere
        lines.append(games > 0
            ? (chinese ? "这节课的 \(games) 场比赛数据保留，照常计入个人资料——不会自动删除。数据有误请在那场比赛里改。"
                       : "Stats from \(games) game\(games == 1 ? "" : "s") in this session stay and still count on the profile — nothing is deleted. If a stat is wrong, correct it in that game.")
            : (chinese ? "这节课没有比赛数据；其他比赛数据都保留。" : "No game stats in this session; all other game stats stay."))
        return lines.joined(separator: "\n\n")
    }

    // MARK: Class level

    struct ClassChange: Equatable {
        var added: [UUID] = []
        var removed: [UUID] = []
        /// Upcoming sessions of the class (what the added join, what the
        /// removed leave).
        var upcoming = 0
        /// Sessions of the class already held that the removed were expected at
        /// or marked on — they stay on those.
        var heldKept = 0
        /// Games the removed played in this class — kept, still counted.
        var gamesKept = 0
        var isEmpty: Bool { added.isEmpty && removed.isEmpty }
    }

    static func classChange(programId: UUID, before: [UUID], after: [UUID], programs: [Program],
                            sessions: [SessionEvent], now: Date = Date()) -> ClassChange {
        let beforeSet = Set(before), afterSet = Set(after)
        var change = ClassChange()
        change.added = after.filter { !beforeSet.contains($0) }
        change.removed = before.filter { !afterSet.contains($0) }
        let mine = sessions.filter { $0.programId == programId }
        change.upcoming = ProgramSessionSync.upcoming(of: programId, in: mine, now: now).count
        let held = mine.filter { !SessionLifecycle.didNotHappen($0) && hasStarted($0, now: now) }
        let removed = Set(change.removed)
        change.heldKept = held.filter { s in
            removed.contains { hasMark($0, in: s) || AttendanceMath.expectedIds(of: s, programs: programs).contains($0) }
        }.count
        change.gamesKept = change.removed.reduce(0) { $0 + games(of: $1, in: mine) }
        return change
    }
}

extension RosterImpact {
    /// What adding athletes to a group session does, said before choosing
    /// "this session only" or "the class" (both apps).
    static func sessionAddMessage(started: Bool, upcoming: Int, chinese: Bool) -> String {
        let mark = started
            ? (chinese ? "这节课已开始：标记为到场（有课时的话扣 1 节）。" : "This session has started: they're marked present (one session from their balance, if they have one).")
            : (chinese ? "这节课还没开始：先列入名单，点名时再标记。" : "This session hasn't started: they're on the roster, marked at roll call.")
        let scope = chinese
            ? "「只加入这节课」：训练班和其他课不变。「并加入训练班」：之后的 \(upcoming) 节课也都有他们。"
            : "This session only: the class and its other sessions are unchanged. With the class: they're also on its \(upcoming) upcoming sessions."
        let games = chinese ? "他们在其他训练班的比赛数据都保留，照常计入。" : "Their game stats from other classes stay and still count."
        return [mark, scope, games].joined(separator: "\n\n")
    }
}

extension RosterImpact {
    /// What leaving a class touches — and that no game data is deleted
    /// (lifted from the class page, 14 Dec 2026).
    static func classRemovalMessage(_ c: ClassChange, chinese zh: Bool) -> String {
        var lines = [zh ? "他们离开训练班和之后的 \(c.upcoming) 节课（那些课上的考勤会清除）。"
                        : "They leave the class and its \(c.upcoming) upcoming sessions (any marks on those are cleared)."]
        lines.append(zh ? "已经上过的 \(c.heldKept) 节课不变：考勤和扣的课时都保留。"
                        : "The \(c.heldKept) sessions already held stay as they were — attendance and charges included.")
        lines.append(c.gamesKept > 0
            ? (zh ? "他们在这个班的 \(c.gamesKept) 场比赛数据保留，照常计入个人资料——不会自动删除。"
                  : "Their stats from \(c.gamesKept) game\(c.gamesKept == 1 ? "" : "s") in this class stay and still count on their profile — nothing is deleted.")
            : (zh ? "他们在这个班没有比赛数据；其他比赛数据都保留。" : "They have no game stats in this class; all their other game stats stay."))
        if !c.added.isEmpty {
            lines.append(zh ? "同时加入 \(c.added.count) 人。" : "\(c.added.count) others join at the same time.")
        }
        return lines.joined(separator: "\n\n")
    }
}
