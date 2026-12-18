#if DEBUG
import Foundation

/// A demo team to look at the stat cards with (16 Dec 2026): "Riverside
/// Coaches" — the sample season's two coaches and eight of its athletes (ten,
/// so the 5v5 practices are five a side) — with practices of 3v3 and 5v5 and
/// three Game Days against opponents (3v3), spread over the last four weeks.
/// DEMO STORE ONLY; fixed ids; HOOPWISE_DEMO_TEAM=1 writes it once (again
/// when the stored team is an older, smaller one), =clear removes it.
enum TeamStatsDemo {
    private static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "5A301E00-0000-4000-9000-%012d", n))! }
    static let teamId = id(1)

    @MainActor
    static func run(_ dm: DataManager) {
        guard ScreenshotStore.isActive, let mode = ProcessInfo.processInfo.environment["HOOPWISE_DEMO_TEAM"] else { return }
        if mode == "clear" { remove(dm); return }
        if let team = dm.teams.first(where: { $0.id == teamId }) {
            guard team.playerIds != members else { return }
            remove(dm)   // an older demo team (eight people: its "5v5" was 4v4)
        }
        write(dm)
    }

    @MainActor
    private static func remove(_ dm: DataManager) {
        for s in dm.sessionEvents where s.curriculum.teamId == teamId { dm.deleteSessionEvent(s) }
        if let team = dm.teams.first(where: { $0.id == teamId }) { dm.deleteTeam(team) }
    }

    static let members = SampleSeason.coachIds + Array(SampleSeason.studentIds.prefix(8))

    /// How much each member scores, passes, rebounds and defends, 0…1.
    private static let profiles: [(scoring: Double, passing: Double, boards: Double, defense: Double)] = [
        (0.9, 0.5, 0.5, 0.4), (0.5, 0.9, 0.3, 0.6),          // the two coaches
        (0.7, 0.3, 0.4, 0.4), (0.3, 0.7, 0.3, 0.5), (0.4, 0.3, 0.9, 0.7),
        (0.3, 0.4, 0.4, 0.3), (0.6, 0.6, 0.5, 0.5), (0.2, 0.3, 0.6, 0.8),
        (0.5, 0.4, 0.7, 0.6), (0.4, 0.5, 0.3, 0.4),
    ]

    @MainActor
    private static func write(_ dm: DataManager) {
        let present = members.filter { m in dm.staffCoaches.contains { $0.id == m } || dm.students.contains { $0.id == m } }
        guard present.count == members.count else { return }
        dm.addTeam(Team(id: teamId, name: "Riverside Coaches", shortName: "RVC", colorHex: "#E94560",
                        playerIds: members, coachId: SampleSeason.coachIds[0], coachName: "Marcus Lee",
                        homeVenue: "Riverside Court"))
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        // (days ago, players a side, a Game Day against whom)
        let plan: [(Int, Int, String?)] = [(27, 3, nil), (24, 5, nil), (20, 3, nil), (17, 3, "Eastside"),
                                           (13, 5, nil), (10, 3, nil), (8, 3, "Harbor Hawks"), (6, 5, nil),
                                           (4, 3, nil), (2, 3, "Tigers")]
        for (n, (ago, side, opponent)) in plan.enumerated() {
            guard let day = cal.date(byAdding: .day, value: -ago, to: today),
                  let start = cal.date(bySettingHour: 19, minute: 0, second: 0, of: day) else { continue }
            var curriculum = SessionCurriculum()
            curriculum.teamId = teamId
            curriculum.coachIds = SampleSeason.coachIds
            if let opponent {
                var game = GamePlan()
                game.opponent = opponent
                curriculum.gamePlan = game
            }
            var intent = SessionCreation.Intent(group: .unassigned, start: start, durationMinutes: 90, status: .completed)
            intent.sessionType = opponent == nil ? .teamPractice : .game
            intent.roster = Array(SampleSeason.studentIds.prefix(8))
            intent.curriculum = curriculum
            var session = dm.createSession(intent).session
            if opponent != nil {
                session.games = [gameDay(session.id, players: rotate(members, by: n).prefix(5).map { $0 }, side: side, seed: n)]
            } else {
                let players = rotate(members, by: n * 3)
                session.games = (0..<2).map { g in
                    scrimmage(session.id, number: g + 1, players: Array(rotate(players, by: g).prefix(side * 2)), side: side, seed: n * 2 + g)
                }
            }
            dm.updateSessionEvent(session, keepLiveFields: false)
        }
    }

    private static func rotate(_ ids: [UUID], by k: Int) -> [UUID] {
        guard !ids.isEmpty else { return ids }
        let s = k % ids.count
        return Array(ids[s...] + ids[..<s])
    }

    private struct Dice {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(1 << 31)
        }
    }

    private static func profile(_ p: UUID) -> (scoring: Double, passing: Double, boards: Double, defense: Double) {
        return profiles[members.firstIndex(of: p) ?? 0]
    }

    private static func pick(_ ids: [UUID], _ dice: inout Dice, weight: (UUID) -> Double) -> UUID {
        let total = ids.reduce(0) { $0 + max(0.05, weight($1)) }
        var r = dice.next() * total
        for p in ids { r -= max(0.05, weight(p)); if r <= 0 { return p } }
        return ids.last ?? UUID()
    }

    /// Fills one team's stat lines: `possessions` scoring trips, then misses,
    /// rebounds, steals, blocks, turnovers and fouls.
    private static func play(_ g: inout SessionGame, team: GameTeam, possessions: Int, dice: inout Dice,
                             stats: inout [UUID: SessionPlayerStats]) {
        for _ in 0..<possessions {
            let scorer = pick(team.playerIds, &dice) { profile($0).scoring }
            let assister = dice.next() < 0.5 ? pick(team.playerIds.filter { $0 != scorer }, &dice) { profile($0).passing } : nil
            g.baskets.append(GameBasket(scorerId: scorer, assisterId: assister, points: 2, teamId: team.id))
            stats[scorer]?.points += 2
            if let assister { stats[assister]?.assists += 1 }
            g.teamScores[team.id, default: 0] += 2
        }
        for p in team.playerIds {
            let a = profile(p)
            stats[p]?.misses = Int(dice.next() * (2 + 6 * a.scoring))
            stats[p]?.rebounds = Int(dice.next() * (2 + 7 * a.boards))
            stats[p]?.steals = Int(dice.next() * 3 * a.defense)
            stats[p]?.blocks = dice.next() < 0.3 * a.defense + 0.2 * a.boards ? 1 : 0
            stats[p]?.turnovers = Int(dice.next() * 2.5)
            stats[p]?.fouls = Int(dice.next() * 2.4)
        }
    }

    private static func scrimmage(_ sessionId: UUID, number: Int, players: [UUID], side: Int, seed: Int) -> SessionGame {
        var dice = Dice(state: UInt64(seed * 104_729 + 31))
        var red = GameTeam(name: "Red", colorHex: "#E74C3C", playerIds: [])
        var blue = GameTeam(name: "Blue", colorHex: "#3B82F6", playerIds: [])
        for (i, p) in players.enumerated() { if i % 2 == 0 { red.playerIds.append(p) } else { blue.playerIds.append(p) } }
        red.starters = side
        blue.starters = side
        var g = SessionGame(sessionId: sessionId, gameNumber: number, gameType: .twoTeam, teams: [red, blue],
                            durationMinutes: 12, basketValue: 2, status: .completed)
        g.activeTeamIds = [red.id, blue.id]
        g.tracksShots = true
        g.playersPerSide = side
        var stats: [UUID: SessionPlayerStats] = [:]
        for team in [red, blue] { for p in team.playerIds { stats[p] = SessionPlayerStats(playerId: p, gameId: g.id, teamId: team.id) } }
        let trips = side == 3 ? 10 : 8
        play(&g, team: red, possessions: trips + Int(dice.next() * 6), dice: &dice, stats: &stats)
        play(&g, team: blue, possessions: trips + Int(dice.next() * 6), dice: &dice, stats: &stats)
        g.playerStats = stats.values.sorted { $0.playerId.uuidString < $1.playerId.uuidString }
        let r = g.teamScores[red.id] ?? 0, b = g.teamScores[blue.id] ?? 0
        g.winningTeamId = r == b ? nil : (r > b ? red.id : blue.id)
        return g
    }

    private static func gameDay(_ sessionId: UUID, players: [UUID], side: Int, seed: Int) -> SessionGame {
        var dice = Dice(state: UInt64(seed * 7_919 + 5))
        var ours = GameTeam(id: teamId, name: "Riverside Coaches", colorHex: "#E94560", playerIds: players)
        ours.starters = side
        let theirs = GameTeam(id: GamePlan.opponentTeamId, name: "Opponent", colorHex: "#8E8E93")
        var g = SessionGame(sessionId: sessionId, gameNumber: 1, gameType: .twoTeam, teams: [ours, theirs],
                            durationMinutes: 20, basketValue: 2, status: .completed)
        g.activeTeamIds = [teamId, GamePlan.opponentTeamId]
        g.tracksShots = true
        var stats: [UUID: SessionPlayerStats] = [:]
        for p in players { stats[p] = SessionPlayerStats(playerId: p, gameId: g.id, teamId: teamId) }
        play(&g, team: ours, possessions: 12 + Int(dice.next() * 8), dice: &dice, stats: &stats)
        g.teamScores[GamePlan.opponentTeamId] = 2 * (11 + Int(dice.next() * 8))
        g.playerStats = stats.values.sorted { $0.playerId.uuidString < $1.playerId.uuidString }
        return g
    }
}
#endif
