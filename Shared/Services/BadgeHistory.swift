import Foundation

/// One chronological scan per rebuild. The same completed game lines feed the
/// original seven, so an open score pad never grants a permanent game award.
struct BadgeHistory {
    private(set) var games: [UUID: [GameLedger.Line]] = [:]
    private(set) var awards: [UUID: [String: BadgeStamp]] = [:]

    private(set) var attendance: [UUID: Int] = [:]
    private(set) var chemistryProgress: [UUID: [BadgeTier: Double]] = [:]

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
            if session.status == .completed {
                for id in Set(session.actualAttendeeIds) { attendance[id, default: 0] += 1 }
            }
            for game in session.games where game.status == .completed && seenGames.insert(game.id).inserted {
                record(game, in: session)
            }
        }
    }

    private mutating func grant(_ badge: RackBadge, _ id: UUID, _ stamp: BadgeStamp) {
        if awards[id]?[badge.rawValue] == nil { awards[id, default: [:]][badge.rawValue] = stamp }
    }

    private mutating func record(_ game: SessionGame, in session: SessionEvent) {
        let stamp = BadgeStamp(date: session.startTime, sessionID: session.id, gameID: game.id)
        let lines = GameLedger.lines(of: game, in: session)
        var connected = Set<Pair>()
        for basket in game.baskets where basket.points > 0 && !(basket.points == 1 && game.oneIsFreeThrow) {
            let scorer = basket.scorerId
            guard let passer = basket.assisterId, passer != scorer else { continue }
            let pair = Pair(passer, scorer)
            if connected.insert(pair).inserted { pairs[pair, default: Connections()].games += 1 }
            if passer == pair.first { pairs[pair, default: Connections()].forward += 1 }
            else { pairs[pair, default: Connections()].reverse += 1 }
        }
        for pair in connected.sorted(by: { ($0.first.uuidString, $0.second.uuidString) < ($1.first.uuidString, $1.second.uuidString) }) {
            guard let c = pairs[pair] else { continue }
            for tier in BadgeTier.allCases {
                let progress = min(1, Double(c.games) / Double(tier.connections),
                                   Double(min(c.forward, c.reverse)) / Double(tier.assistsEach))
                for id in [pair.first, pair.second] {
                    let best = chemistryProgress[id]?[tier] ?? 0
                    guard progress > best else { continue }
                    chemistryProgress[id, default: [:]][tier] = progress
                    guard progress >= 1 else { continue }
                    var shared = stamp
                    shared.partnerID = id == pair.first ? pair.second : pair.first
                    shared.given = id == pair.first ? c.forward : c.reverse
                    shared.received = id == pair.first ? c.reverse : c.forward
                    awards[id, default: [:]][tier.key(.chemistry)] = shared
                }
            }
        }
        for line in lines {
            let id = line.playerId
            games[id, default: []].append(line)
            if line.steals >= 3 { grant(.pickpocket, id, stamp) }
        }
    }
}
