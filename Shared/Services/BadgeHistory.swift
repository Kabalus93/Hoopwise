import Foundation

/// One chronological scan per rebuild. The same completed game lines feed the
/// original seven, so an open score pad never grants a permanent game award.
struct BadgeHistory {
    private(set) var games: [UUID: [GameLedger.Line]] = [:]
    private(set) var awards: [UUID: [String: BadgeStamp]] = [:]

    private var attendance: [UUID: [UUID: Int]] = [:]
    private var strongHands = Set<UUID>()
    private struct Test: Hashable { let player: UUID; let setup: String }
    private nonisolated struct Totals {
        var makes = 0
        var shots = 0
        static func + (a: Self, b: Self) -> Self {
            Self(makes: a.makes + b.makes, shots: a.shots + b.shots)
        }
    }
    private var history: [Test: [Totals]] = [:]

    private struct Pair: Hashable {
        let first: UUID
        let second: UUID
        init(_ a: UUID, _ b: UUID) {
            (first, second) = a.uuidString < b.uuidString ? (a, b) : (b, a)
        }
    }
    private struct Connections {
        var forward = 0
        var reverse = 0
        var games = 0
    }
    private var pairs: [Pair: Connections] = [:]

    init(sessions: [SessionEvent], now: Date) {
        var seenSessions = Set<UUID>()
        var seenGames = Set<UUID>()
        let dated = sessions.filter { $0.startTime <= now && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime == $1.startTime ? $0.id.uuidString < $1.id.uuidString : $0.startTime < $1.startTime }
        for session in dated where seenSessions.insert(session.id).inserted {
            let stamp = BadgeStamp(date: session.startTime, sessionID: session.id)
            if let program = session.programId {
                for id in Set(session.actualAttendeeIds) where session.attendanceMark(for: id) == .present {
                    attendance[program, default: [:]][id, default: 0] += 1
                    if attendance[program]?[id] == 5 { grant(.showingUp, id, stamp) }
                }
            }
            drills(session.curriculum.shooting, stamp: stamp)
            for game in session.games where game.status == .completed && seenGames.insert(game.id).inserted {
                record(game, in: session)
            }
        }
    }

    private mutating func grant(_ badge: RackBadge, _ id: UUID, _ stamp: BadgeStamp) {
        if awards[id]?[badge.rawValue] == nil { awards[id, default: [:]][badge.rawValue] = stamp }
    }

    private mutating func drills(_ runs: [ShootingRun], stamp: BadgeStamp) {
        var totals: [Test: Totals] = [:]
        var handsThisSession = Set<UUID>()
        for run in runs where run.hasResults {
            for round in run.rounds {
                for id in round.reporters {
                    guard let r = round.result(for: id) else { continue }
                    let spots = (0..<r.setup.drill.spotCount).compactMap { r.shots(at: $0) }
                    switch r.setup.drill {
                    case .layups:
                        if r.makes.count == 2 && r.makes.allSatisfy({ ($0 ?? 0) >= 3 }) {
                            grant(.bothHands, id, stamp)
                        }
                        if spots.count == 2 && spots.allSatisfy({ $0.attempted == 10 && $0.made >= 8 }) {
                            handsThisSession.insert(id)
                        }
                    case .twos, .threes:
                        if spots.count == 5 && spots.allSatisfy({ $0.attempted == 5 && $0.made >= 2 }) {
                            grant(.everyAngle, id, stamp)
                        }
                    case .shotChart:
                        if spots.count == 10 && spots.allSatisfy({ $0.made >= 2 }) { grant(.zoneSweep, id, stamp) }
                    default: break
                    }
                    // Pool identical rounds once per session. Incomplete tests
                    // and makes-per-minute results have no comparable accuracy.
                    guard spots.count == r.setup.drill.spotCount, r.attempted > 0 else { continue }
                    let key = Test(player: id, setup: r.setup.key)
                    totals[key, default: Totals()].makes += r.made
                    totals[key, default: Totals()].shots += r.attempted
                }
            }
        }
        for id in handsThisSession where !strongHands.insert(id).inserted { grant(.noWeakSide, id, stamp) }
        for (key, total) in totals {
            var window = Array((history[key] ?? []).suffix(5))
            window.append(total)
            history[key] = window
            guard window.count == 6 else { continue }
            let before = window.prefix(3).reduce(Totals(), +)
            let after = window.suffix(3).reduce(Totals(), +)
            guard before.shots >= 30, after.shots >= 30 else { continue }
            let gain = Double(after.makes) / Double(after.shots) - Double(before.makes) / Double(before.shots)
            if gain >= 0.1 - 1e-10 { grant(.turningTheCorner, key.player, stamp) }
        }
    }

    private mutating func record(_ game: SessionGame, in session: SessionEvent) {
        let stamp = BadgeStamp(date: session.startTime, sessionID: session.id, gameID: game.id)
        let lines = GameLedger.lines(of: game, in: session)
        let team = game.participants
        let quarters = game.periods?.count == 4 ? GameQuarters.quarters(of: game) : []
        var scorers = Set<UUID>()
        var targets: [UUID: Set<UUID>] = [:]
        var connected = Set<Pair>()
        for basket in game.baskets where basket.points > 0 && !(basket.points == 1 && game.oneIsFreeThrow) {
            let scorer = basket.scorerId
            scorers.insert(scorer)
            guard let passer = basket.assisterId, passer != scorer else { continue }
            grant(.firstConnection, passer, stamp)
            targets[passer, default: []].insert(scorer)
            let pair = Pair(passer, scorer)
            if connected.insert(pair).inserted { pairs[pair, default: Connections()].games += 1 }
            if passer == pair.first { pairs[pair, default: Connections()].forward += 1 }
            else { pairs[pair, default: Connections()].reverse += 1 }
        }
        for pair in connected.sorted(by: { ($0.first.uuidString, $0.second.uuidString) < ($1.first.uuidString, $1.second.uuidString) }) {
            guard let c = pairs[pair], c.games >= 2, min(c.forward, c.reverse) >= 3 else { continue }
            var shared = stamp
            shared.partnerID = pair.second
            shared.given = c.forward
            shared.received = c.reverse
            grant(.chemistry, pair.first, shared)
            shared.partnerID = pair.first
            shared.given = c.reverse
            shared.received = c.forward
            grant(.chemistry, pair.second, shared)
        }
        for line in lines {
            let id = line.playerId
            games[id, default: []].append(line)
            if line.steals >= 3 { grant(.pickpocket, id, stamp) }
            if (line.offensiveRebounds ?? 0) >= 3 { grant(.secondChances, id, stamp) }
            if line.turnovers == 0 && line.assists >= 5 { grant(.cleanSheet, id, stamp) }
            if line.assists > 0, line.steals > 0, line.blocks > 0, line.rebounds > 0,
               scorers.contains(id) || (line.made ?? 0) > 0 {
                grant(.acrossTheBoard, id, stamp)
            }
            if let assisted = targets[id], assisted.count >= 3 {
                let teammates = Set(team.compactMap { $0.value == line.teamId ? $0.key : nil }).subtracting([id])
                if teammates.count >= 3 && teammates.isSubset(of: assisted) { grant(.everyoneEats, id, stamp) }
            }
            if quarters.count == 4 && quarters.allSatisfy({ q in
                guard let stats = q.lines[id] else { return false }
                return stats.fieldGoals.made > 0 && stats.assists > 0
            }) { grant(.fourForFour, id, stamp) }
        }
    }
}
