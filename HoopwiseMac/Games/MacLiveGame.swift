import SwiftUI
import AppKit

// THE LIVE GAME on the Mac (SPEC.md §4.4; LEDGER LIV-*): the game being
// scored and its clock. Every rule is the shared one (LiveGameRules,
// GameStatAction, GameClock, LiveGameWrites): the clock counts wall time, a
// time quarter stops at its buzzer, a points quarter at its milestone; court
// time and plus-minus go to the floor while the clock runs; writes are
// batched 0.6 s and flushed when the window closes.

@MainActor @Observable
final class MacLiveGame {
    var game: SessionGame
    let sessionId: UUID
    /// The game clock, in seconds played.
    private(set) var timerSeconds: Int
    private(set) var running = false
    /// The value the next basket (or miss) counts.
    var basketValue: Int
    /// The last thing said on the footer line.
    private(set) var message: String?
    /// "Rebound?" is open after a miss until this moment.
    private(set) var reboundUntil: Date?

    private var clockMark: Date?
    private var pendingCourt: [UUID: Int] = [:]
    private var alarmFired = false
    private let writes = LiveGameWrites()
    private weak var data: DataManager?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    init(game: SessionGame, sessionId: UUID, data: DataManager) {
        self.game = game
        self.sessionId = sessionId
        self.data = data
        timerSeconds = game.clockSeconds ?? 0
        basketValue = game.basketValue
    }

    var quarter: Int { game.quarter(at: timerSeconds) }
    var isExpired: Bool { game.periods?.mode != .points && timerSeconds >= game.totalSeconds && game.totalSeconds > 0 }
    var reboundOpen: Bool { (reboundUntil ?? .distantPast) > Date() }

    /// The clock as shown: what is left of a time quarter, else time played.
    var clockText: String {
        let shown: Int
        if let p = game.periods, p.mode == .time {
            let inQuarter = timerSeconds - (min(quarter, p.count) - 1) * p.quarterSeconds
            shown = max(0, p.quarterSeconds - inQuarter)
        } else if game.periods?.mode == .points {
            shown = timerSeconds
        } else {
            shown = max(0, game.totalSeconds - timerSeconds)
        }
        return String(format: "%d:%02d", shown / 60, shown % 60)
    }

    // MARK: Writing

    private func save() {
        game.updatedAt = Date()
        guard let data else { return }
        writes.schedule(game, sessionId: sessionId, dataManager: data)
    }

    /// Writes everything now (the window closes, the app goes to the back).
    func flush() {
        flushCourt()
        save()
        writes.flush()
    }

    private func flushCourt() {
        if game.startedAt != nil, game.clockSeconds != timerSeconds { game.clockSeconds = timerSeconds }
        guard !pendingCourt.isEmpty else { return }
        let seconds = pendingCourt
        pendingCourt = [:]
        game.addCourtSeconds(seconds)
    }

    func say(_ text: String) {
        message = text
        let said = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if self?.message == said { self?.message = nil }
        }
    }

    // MARK: Clock

    func toggleClock() {
        guard game.status != .completed else { return }
        if running { flushCourt() }
        running.toggle()
        clockMark = running ? Date() : nil
        if running {
            if game.status == .ready { game.startedAt = Date(); alarmFired = false }
            game.status = .inProgress
        } else {
            game.status = .paused
        }
        save()
    }

    func resetClock() {
        pendingCourt = [:]
        game.secondsOnCourt = nil
        game.plusMinus = nil
        game.clockSeconds = nil
        game.quarterEnds = nil
        timerSeconds = 0
        running = false
        clockMark = nil
        game.status = .ready
        game.startedAt = nil
        alarmFired = false
        save()
    }

    /// One tick of the wall clock (the window calls it every second).
    func tick(now: Date = Date()) {
        guard running, game.status == .inProgress else { clockMark = nil; return }
        let step = GameClock.advance(mark: clockMark, now: now)
        clockMark = step.mark
        guard step.seconds > 0 else { return }
        let before = timerSeconds
        var seconds = step.seconds
        var quarterEnded: Int?
        if let p = game.periods, p.mode == .time, before < game.totalSeconds {
            let boundary = (before / p.quarterSeconds + 1) * p.quarterSeconds
            if before + seconds >= boundary {
                seconds = boundary - before
                quarterEnded = boundary / p.quarterSeconds
            }
        }
        timerSeconds += seconds
        for p in game.floorPlayers.keys { pendingCourt[p, default: 0] += seconds }
        if let ended = quarterEnded {
            running = false
            clockMark = nil
            game.noteQuarterEnd(ended, scores: game.teamScores)
            flushCourt()
            game.status = .paused
            save()
            if ended < (game.periods?.count ?? 1) {
                NSSound(named: "Glass")?.play()
                say(zh ? "第\(ended)节结束 · 按空格开始第\(ended + 1)节" : "End of Q\(ended) · Space starts Q\(ended + 1)")
                return
            }
        }
        if timerSeconds / 15 != before / 15 { flushCourt() }
        if !alarmFired && isExpired {
            alarmFired = true
            NSSound(named: "Sosumi")?.play()
            say(zh ? "时间到 · 比赛可以结束了" : "Time · the game can end")
        }
    }

    func endQuarterNow() {
        guard let p = game.periods, p.mode == .time, timerSeconds < game.totalSeconds else { return }
        let ended = quarter
        running = false
        clockMark = nil
        timerSeconds = ended * p.quarterSeconds
        game.noteQuarterEnd(ended, scores: game.teamScores)
        flushCourt()
        if game.status == .inProgress { game.status = .paused }
        save()
        say(ended < p.count ? (zh ? "第\(ended)节结束" : "End of Q\(ended)") : (zh ? "最后一节结束" : "Last quarter over"))
    }

    // MARK: Recording

    func log(_ action: GameStatAction) {
        guard game.status != .completed else { return }
        let old = game.teamScores
        game.log(action, clock: timerSeconds, basketValue: basketValue)
        scoresChanged(old: old)
        switch action.kind {
        case .points, .miss: basketValue = game.basketValue
        default: break
        }
        switch action.kind {
        case .miss: reboundUntil = Date().addingTimeInterval(GameScoringSettings.reboundSeconds)
        case .points, .rebound, .steal, .turnover: reboundUntil = nil
        default: break
        }
        say(describe(action))
        save()
    }

    func undo() {
        let old = game.teamScores
        guard game.undoLastAction() else { return }
        reboundUntil = nil
        scoresChanged(old: old)
        say(zh ? "已撤销" : "Undone")
        save()
    }

    func closeRebound() { reboundUntil = nil }

    /// The teams on the board: in a Continuous game the two of this
    /// possession (the third waits at the other basket), else every team on
    /// court.
    var scoringTeams: [GameTeam] {
        game.gameType == .continuousFullCourt && game.continuousOrder.count == 3 ? game.continuousMatchup : game.teamsForScoring
    }

    /// Continuous: the possession is over (or, back = a tap too many).
    func changePossession(back: Bool = false) {
        guard game.status != .completed else { return }
        if back { game.previousContinuousPossession() } else { game.nextContinuousPossession() }
        reboundUntil = nil
        if let a = game.continuousOrder.first, game.continuousOrder.count == 3 {
            let d = game.continuousOrder[1]
            say(zh ? "\(GameTeam.localizedColorName(a.name))进攻\(GameTeam.localizedColorName(d.name))"
                   : "\(GameTeam.localizedColorName(a.name)) attack \(GameTeam.localizedColorName(d.name))")
        }
        save()
    }

    /// Plus-minus to the floor; quarters by points end at their milestone.
    private func scoresChanged(old: [UUID: Int]) {
        let new = game.teamScores
        if let p = game.periods, p.mode == .points {
            let ids = game.teamsForScoring.map(\.id)
            let before = ids.map { old[$0] ?? 0 }.max() ?? 0
            let after = ids.map { new[$0] ?? 0 }.max() ?? 0
            if after > before, after / p.points > before / p.points, before < p.target {
                let leader = game.teamsForScoring.max { (new[$0.id] ?? 0) < (new[$1.id] ?? 0) }
                let name = leader.map { GameTeam.localizedColorName($0.name) } ?? ""
                let ended = after >= p.target ? p.count : min(p.count, after / p.points)
                game.noteQuarterEnd(ended, scores: new)
                if running { toggleClock() }
                NSSound(named: "Glass")?.play()
                say(after >= p.target
                    ? (zh ? "\(name) 先到 \(p.target) 分 · 比赛结束" : "\(name) reach \(p.target) first · game over")
                    : (zh ? "第\(ended)节结束 · \(name) 先到 \(ended * p.points) 分" : "End of Q\(ended) · \(name) reached \(ended * p.points)"))
            }
        }
        guard game.startedAt != nil else { return }
        for team in Set(old.keys).union(new.keys) {
            game.recordScoreChange(team: team, by: (new[team] ?? 0) - (old[team] ?? 0))
        }
    }

    func typeScore(_ team: UUID, _ value: Int) {
        guard game.typeScore(team, value) else { return }
        save()
    }

    func substitute(in incoming: UUID, out outgoing: UUID, team: UUID, answering: [UUID] = []) {
        guard let t = game.teams.first(where: { $0.id == team }),
              game.canSubstitute(in: incoming, out: outgoing, team: team) else { return }
        game.substitute(in: incoming, out: outgoing, team: team, onCourt: game.onCourtCount(of: t), answering: answering)
        say(zh ? "\(name(incoming)) 换下 \(name(outgoing))" : "\(name(incoming)) in for \(name(outgoing))")
        save()
    }

    /// A planned sub the coach skips (Game Day): not prompted again.
    func skipPlannedSub(_ sub: PlannedSub) {
        game.plannedSubsDone = (game.plannedSubsDone ?? []) + [sub.id]
        save()
    }

    /// Before anything happened (clock never run, no stat, no score), a team
    /// waiting can go on in another's place; that team takes its place in the
    /// queue (the iPhone's "Who's up instead?").
    var lineupEditable: Bool {
        guard game.status != .completed, !game.waitingTeams.isEmpty, timerSeconds == 0, !running else { return false }
        let noStats = game.playerStats.allSatisfy {
            $0.points == 0 && $0.rebounds == 0 && $0.assists == 0 && $0.steals == 0 && $0.blocks == 0
        }
        return noStats && game.baskets.isEmpty && game.teamScores.values.allSatisfy { $0 == 0 }
    }

    func putOnCourt(_ waiting: GameTeam, replacing current: GameTeam) {
        guard lineupEditable, let slot = game.activeTeamIds.firstIndex(of: current.id),
              let a = game.teams.firstIndex(where: { $0.id == current.id }),
              let b = game.teams.firstIndex(where: { $0.id == waiting.id }) else { return }
        game.activeTeamIds[slot] = waiting.id
        game.teams.swapAt(a, b)
        say(zh ? "\(GameTeam.localizedColorName(waiting.name))上场" : "\(GameTeam.localizedColorName(waiting.name)) are up")
        save()
    }

    func resetGame() {
        running = false
        clockMark = nil
        pendingCourt = [:]
        game.resetToStart()
        timerSeconds = 0
        alarmFired = false
        basketValue = game.basketValue
        reboundUntil = nil
        save()
    }

    func endGame() {
        flushCourt()
        running = false
        clockMark = nil
        game.endGame()
        save()
        writes.flush()
    }

    /// Finishes this game and returns the next one (already written).
    func startNextGame(onCourt: [UUID], number: Int) -> SessionGame {
        running = false
        clockMark = nil
        flushCourt()
        game.finishForNextGame()
        save()
        writes.flush()
        let next = game.nextGame(number: number, onCourt: onCourt)
        data?.appendSessionGame(toSessionId: sessionId, game: next)
        return next
    }

    // MARK: Words

    func name(_ id: UUID) -> String {
        data?.students.first { $0.id == id }?.primaryDisplayName
            ?? data?.staffCoaches.first { $0.id == id }?.name ?? "—"
    }

    func describe(_ a: GameStatAction) -> String {
        let who = name(a.playerId)
        switch a.kind {
        case .points(let n):
            return "+\(n) \(who)" + (a.assistId.map { zh ? " · 助攻 \(name($0))" : " · assist \(name($0))" } ?? "")
        case .rebound: return (zh ? "篮板 " : "Rebound ") + who
        case .steal: return (zh ? "抢断 " : "Steal ") + who + (a.counterpartId.map { zh ? " · 断 \(name($0))" : " · from \(name($0))" } ?? "")
        case .block: return (zh ? "盖帽 " : "Block ") + who
        case .miss:
            let v = a.shotValue ?? game.basketValue
            let kind = v == 1 && game.oneIsFreeThrow ? (zh ? "罚球" : "free throw") : "\(v)"
            return zh ? "\(kind)不中 \(who) · 篮板？" : "Missed \(kind) · \(who) · rebound?"
        case .turnover: return (zh ? "失误 " : "Turnover ") + who
        case .foul: return (zh ? "犯规 " : "Foul ") + who + " · \(game.stats(for: a.playerId)?.fouls ?? 0) PF"
        }
    }
}
