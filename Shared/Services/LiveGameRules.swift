import Foundation

// THE LIVE GAME'S RULES, written once (lifted from Hoopwise/Views/Coaching/
// LiveGameScoringView.swift, 14 Dec 2026, so the native Mac game window plays
// by the same rules; the iPhone / iPad call these). Unchanged in behaviour.

extension SessionGame {
    /// The game's whole length in seconds: every quarter by time, else its minutes.
    var totalSeconds: Int {
        if let p = periods, p.mode == .time { return p.quarterSeconds * p.count }
        return durationMinutes * 60
    }

    /// The teams being scored: those on court, else every team.
    var teamsForScoring: [GameTeam] { activeTeams.isEmpty ? teams : activeTeams }

    /// The highest score on court (quarters by points read it).
    var topScore: Int { teamsForScoring.map { score(for: $0.id) }.max() ?? 0 }

    /// The quarter being played at `clock` seconds (1 without quarters).
    func quarter(at clock: Int) -> Int { periods?.quarter(clock: clock, topScore: topScore) ?? 1 }

    /// Records one action: the clock and quarter it happened in, the value of
    /// a miss, the history; a miss means the game counts its shots.
    mutating func log(_ action: GameStatAction, clock: Int, basketValue: Int) {
        if action.kind == .miss, tracksShots != true { tracksShots = true }
        var action = action
        action.clock = clock
        // The quarter it happened in (before it counts: the basket that
        // reaches 30 belongs to Q1), so the stats split by quarter.
        if periods != nil { action.period = quarter(at: clock) }
        // A miss is a miss of the value selected (+1 = a free throw).
        if action.kind == .miss, action.shotValue == nil { action.shotValue = basketValue }
        action.apply(to: &self)
        events = (events ?? []) + [action]
    }

    /// Takes the last action back. False when there is none.
    @discardableResult
    mutating func undoLastAction() -> Bool {
        guard let last = events?.last else { return false }
        last.undo(on: &self)
        events?.removeLast()
        if events?.isEmpty == true { events = nil }
        return true
    }

    /// Each team's score when a quarter ends — how a team without players
    /// (the score pad) splits by quarter. Kept once a quarter.
    mutating func noteQuarterEnd(_ quarter: Int, scores: [UUID: Int]) {
        var ends = (quarterEnds ?? []).filter { $0.quarter != quarter }
        ends.append(QuarterEnd(quarter: quarter, scores: scores))
        quarterEnds = ends.sorted { $0.quarter < $1.quarter }
    }

    /// A score typed in for a team (the opponent's, often after the game):
    /// written as it is; a finished game's result follows the new score.
    /// False when nothing changed.
    @discardableResult
    mutating func typeScore(_ team: UUID, _ value: Int) -> Bool {
        guard score(for: team) != value else { return false }
        teamScores[team] = value
        updatedAt = Date()
        if status == .completed {
            let ids = activeTeamIds
            let scores = ids.map { score(for: $0) }
            var winner: UUID?
            if let top = scores.max(), scores.filter({ $0 == top }).count == 1 {
                winner = ids.first { score(for: $0) == top }
            }
            if winner != winningTeamId {
                // The record follows the new result: the old one taken back,
                // the new one counted (as End Game counts it).
                func record(_ w: UUID?, _ step: Int) {
                    guard let w else { return }
                    for id in ids {
                        guard let i = teams.firstIndex(where: { $0.id == id }) else { continue }
                        if id == w { teams[i].wins = max(0, teams[i].wins + step) }
                        else { teams[i].losses = max(0, teams[i].losses + step) }
                    }
                }
                record(winningTeamId, -1)
                record(winner, 1)
                winningTeamId = winner
            }
        }
        return true
    }

    /// RESET GAME: back to before the first point — scores, stat lines, the
    /// basket and steal logs, the history, court time, plus-minus and the
    /// clock. Teams, lineups and settings stay. A game already finished gives
    /// back the win and loss it recorded.
    mutating func resetToStart() {
        if status == .completed, let winner = winningTeamId {
            for id in activeTeamIds {
                guard let i = teams.firstIndex(where: { $0.id == id }) else { continue }
                if id == winner { teams[i].wins = max(0, teams[i].wins - 1) }
                else { teams[i].losses = max(0, teams[i].losses - 1) }
            }
        }
        for id in teamScores.keys { teamScores[id] = 0 }
        playerStats = []
        baskets = []
        stealLog = nil
        events = nil
        secondsOnCourt = nil
        plusMinus = nil
        subbedIds = []
        clockSeconds = nil
        quarterEnds = nil
        winningTeamId = nil
        endedAt = nil
        startedAt = nil
        status = .ready
    }

    /// END GAME: completed now; the winner is the top score; its record and
    /// the others' losses counted.
    mutating func endGame(now: Date = Date()) {
        status = .completed
        endedAt = now
        if let maxScore = teamScores.values.max(),
           let winningTeamId = teamScores.first(where: { $0.value == maxScore })?.key {
            self.winningTeamId = winningTeamId
        }
        if let winnerId = winningTeamId {
            if let winnerIndex = teams.firstIndex(where: { $0.id == winnerId }) { teams[winnerIndex].wins += 1 }
            for teamId in activeTeamIds where teamId != winnerId {
                if let loserIndex = teams.firstIndex(where: { $0.id == teamId }) { teams[loserIndex].losses += 1 }
            }
        }
    }

    /// NEXT GAME, first half: this game finishes (a unique top score above
    /// zero wins and is counted) unless it already did.
    mutating func finishForNextGame(now: Date = Date()) {
        guard status != .completed else { return }
        status = .completed
        endedAt = now
        let scores = activeTeamIds.map { ($0, score(for: $0)) }
        if let best = scores.max(by: { $0.1 < $1.1 }), best.1 > 0,
           scores.filter({ $0.1 == best.1 }).count == 1 {
            winningTeamId = best.0
            for (id, _) in scores {
                guard let i = teams.firstIndex(where: { $0.id == id }) else { continue }
                if id == best.0 { teams[i].wins += 1 } else { teams[i].losses += 1 }
            }
        }
    }

    /// NEXT GAME, second half: a fresh game with the same teams and lineups,
    /// minutes, basket value, format, quarters and bench; `onCourt` playing.
    func nextGame(number: Int, onCourt: [UUID]) -> SessionGame {
        var next = SessionGame(
            sessionId: sessionId,
            gameNumber: number,
            gameType: gameType,
            teams: teams,
            activeTeamIds: onCourt,
            durationMinutes: durationMinutes,
            basketValue: basketValue,
            status: .ready)
        next.playersPerSide = playersPerSide
        next.plannedSubsDone = plannedSubsDone
        next.tracksShots = tracksShots
        next.periods = periods
        next.commonBench = commonBench
        return next
    }

    /// The teams the next game starts with when more teams wait than fit:
    /// the winner stays on, the next waiting team comes in.
    func suggestedNextTeams() -> [UUID] {
        let onCourt = max(2, gameType.requiredTeams)
        if teams.count <= onCourt { return teams.map(\.id) }
        let active = teamsForScoring
        var pick: [UUID] = []
        if gameType == .twoTeam {
            if let winner = active.max(by: { score(for: $0.id) < score(for: $1.id) }), score(for: winner.id) > 0 {
                pick.append(winner.id)
            }
            pick += waitingTeams.map(\.id)
            pick += active.map(\.id)
        } else {
            pick = active.map(\.id)
        }
        var seen = Set<UUID>()
        return Array(pick.filter { seen.insert($0).inserted }.prefix(onCourt))
    }

    // MARK: Substitutions

    /// Players on the floor for a team: its first `starters` (everyone on a
    /// team set up before starters existed).
    func onCourtCount(of team: GameTeam) -> Int { min(team.starters ?? team.playerIds.count, team.playerIds.count) }

    /// A substitution is possible: the outgoing player is on the team and the
    /// incoming one on its bench or the common bench.
    func canSubstitute(in incoming: UUID, out outgoing: UUID, team teamId: UUID) -> Bool {
        guard let t = teams.firstIndex(where: { $0.id == teamId }),
              teams[t].playerIds.contains(outgoing) else { return false }
        return commonBench?.contains(incoming) == true || teams[t].playerIds.contains(incoming)
    }

    /// `incoming` comes on for `outgoing`. From the common bench he takes the
    /// place on THIS team and the replaced player goes back to the shared
    /// bench (remembered as having played for this team); on a team's own
    /// bench they swap places. Once the game is under way both played.
    /// `answering` = the planned subs this answers.
    mutating func substitute(in incoming: UUID, out outgoing: UUID, team teamId: UUID, onCourt: Int, answering: [UUID] = []) {
        guard let t = teams.firstIndex(where: { $0.id == teamId }),
              let b = teams[t].playerIds.firstIndex(of: outgoing) else { return }
        let fromCommon = commonBench?.firstIndex(of: incoming)
        let a = teams[t].playerIds.firstIndex(of: incoming)
        guard fromCommon != nil || a != nil else { return }
        if teams[t].starters == nil { teams[t].starters = onCourt }
        if let fromCommon {
            teams[t].playerIds[b] = incoming
            commonBench?[fromCommon] = outgoing
            var last = benchTeams ?? [:]
            last[outgoing] = teamId
            last[incoming] = nil
            benchTeams = last
        } else if let a {
            teams[t].playerIds.swapAt(a, b)
        }
        if startedAt != nil || status == .inProgress || status == .paused {
            for p in [incoming, outgoing] where !subbedIds.contains(p) { subbedIds.append(p) }
        }
        let answered = answering.filter { !(plannedSubsDone ?? []).contains($0) }
        if !answered.isEmpty { plannedSubsDone = (plannedSubsDone ?? []) + answered }
        updatedAt = Date()
    }
}

// Lifted from Hoopwise/Views/Coaching/GameHistorySheet.swift (14 Dec 2026).
extension SessionGame {
    /// Takes back event `index` and removes it from the history.
    mutating func removeEvent(at index: Int) {
        guard var list = events, list.indices.contains(index) else { return }
        list[index].undo(on: &self)
        list.remove(at: index)
        events = list.isEmpty ? nil : list
    }

    /// Takes back event `index` and applies `new` in its place.
    mutating func replaceEvent(at index: Int, with new: GameStatAction) {
        guard var list = events, list.indices.contains(index) else { return }
        list[index].undo(on: &self)
        new.apply(to: &self)
        list[index] = new
        events = list
        if new.kind == .miss, tracksShots != true { tracksShots = true }
    }

    /// The team a player is playing for in this game (a team's list, else
    /// the team they left for the common bench).
    func team(of player: UUID) -> UUID? {
        teams.first { $0.playerIds.contains(player) }?.id ?? benchTeams?[player]
    }
}

// Lifted from Hoopwise/Views/Hub/OrganizationRows.swift (14 Dec 2026).
// MARK: - A coach on the floor

extension StaffCoach {
    /// The coach as a player for a scrimmage or game prep session: a
    /// display-only Student value (never saved) with the coach's id, names,
    /// colour and photo, so rosters, game setup and the live game draw them
    /// like anyone else. Their stats are kept out of athlete reports
    /// (GameStatsReport `excluding`).
    @MainActor
    func asGuestPlayer(dataManager: DataManager) -> Student {
        var player = Student(id: id, name: name, chineseName: chineseName, avatarColor: avatarColor)
        let photo = profileImageData
            ?? (id == dataManager.loggedInCoachId ? dataManager.coach.profileImageData : nil)
        player.thumbnailImageData = photo
        return player
    }
}

extension DataManager {
    /// Anyone who can be on a game's floor: an athlete, else an organization
    /// coach as a display-only player (`asGuestPlayer`).
    func gamePerson(_ id: UUID?) -> Student? {
        guard let id else { return nil }
        if let s = students.first(where: { $0.id == id }) { return s }
        return staffCoaches.first { $0.id == id }?.asGuestPlayer(dataManager: self)
    }

    /// A team's coaches (members of its roster who are organization coaches).
    func teamCoachIds(_ team: Team) -> [UUID] {
        team.playerIds.filter { id in
            !students.contains { $0.id == id } && staffCoaches.contains { $0.id == id }
        }
    }
}

extension SwiftDataManager {
    /// The games a recap compares a game with: the class's earlier played
    /// games (skipped sessions out, staff coaches stripped) and this
    /// session's earlier games. Lifted from GameRecapView (14 Dec 2026).
    func recapHistory(of game: SessionGame, sessionGames: [SessionGame]) -> [SessionGame] {
        let earlierHere = sessionGames.filter { $0.id != game.id && $0.gameNumber < game.gameNumber && GameStatsReport.played($0) }
        guard let me = sessionEvents.first(where: { $0.id == game.sessionId }), let pid = me.programId else { return earlierHere }
        let coachIds = Set(staffCoaches.map(\.id))
        let earlier = sessionEvents.filter { $0.programId == pid && $0.id != me.id && $0.startTime < me.startTime && !SessionLifecycle.didNotHappen($0) }
        return earlier.flatMap { GameStatsReport.withoutPlayers(coachIds, in: $0).games.filter(GameStatsReport.played) } + earlierHere
    }
}

// CONTINUOUS (16 Dec 2026): three teams, one possession at a time — the
// attackers against the defenders of the basket they attack, the third team
// waiting at the other basket. When the possession ends (a basket, or the
// defense wins the ball) the defenders attack the other way against the team
// waiting there, and the old attackers stay to defend this basket. Kept in
// each team's `role` (attacking · defendingA = this basket · defendingB = the
// other), so it survives a reopened game. It replaces a role flip that ran
// only at the end of a round and could leave two teams "attacking".
extension SessionGame {
    /// [attacking, defending this basket, waiting at the other one].
    var continuousOrder: [GameTeam] {
        guard gameType == .continuousFullCourt else { return [] }
        let three = Array(teamsForScoring.prefix(3))
        guard three.count == 3 else { return three }
        func with(_ role: TeamRole) -> GameTeam? { three.first { $0.role == role } }
        if let a = with(.attacking), let d = with(.defendingA), let w = with(.defendingB) { return [a, d, w] }
        return three
    }

    /// The two teams playing this possession (attackers first).
    var continuousMatchup: [GameTeam] { Array(continuousOrder.prefix(2)) }

    /// The possession is over: the defenders attack, the waiting team defends.
    mutating func nextContinuousPossession() {
        let order = continuousOrder
        guard order.count == 3 else { return }
        setContinuousOrder([order[1].id, order[2].id, order[0].id])
    }

    /// Back one possession (a tap too many).
    mutating func previousContinuousPossession() {
        let order = continuousOrder
        guard order.count == 3 else { return }
        setContinuousOrder([order[2].id, order[0].id, order[1].id])
    }

    /// Puts a team on the attack, keeping the cycle's order.
    mutating func setContinuousAttacker(_ id: UUID) {
        var order = continuousOrder.map(\.id)
        guard order.count == 3, let i = order.firstIndex(of: id) else { return }
        order = Array(order[i...] + order[..<i])
        setContinuousOrder(order)
    }

    private mutating func setContinuousOrder(_ ids: [UUID]) {
        let roles: [TeamRole] = [.attacking, .defendingA, .defendingB]
        for (id, role) in zip(ids, roles) {
            if let i = teams.firstIndex(where: { $0.id == id }) { teams[i].role = role }
        }
        updatedAt = Date()
    }
}
