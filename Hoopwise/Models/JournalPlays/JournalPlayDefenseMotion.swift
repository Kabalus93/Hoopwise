import Foundation

// THE DEFENSE IN MOTION (10 Dec 2026, Luther: "they jiggle when they have to
// move … they always perfectly defend so it's impossible to see the effect of
// a screen. It would be nice that one stays caught in a screen for a second
// before chasing or switching … somewhat organic … his colour should go
// yellow and recover the normal colour when he is back in position").
//
// Until then playback averaged each defender's worked-out spot over the last
// 0.35 beat. The spot itself jumps whenever a rule hands a job from one
// defender to another (who helps, who tags, who is "on the ball"), and an
// average of jumps sampled at a moving window shakes: 21–39 reversals of
// direction per play were measured (JournalPlayDefenseMotionTests).
//
// Now each defender is a BODY that CHASES his spot: the step is simulated
// from its start in small ticks; every defender sees his spot a moment late
// (his own reaction, 0.07–0.14 beat), accelerates toward it like a critically
// damped spring that also matches the spot's speed (so he does not trail a
// cutter by a metre), and never runs faster than a defender can. A spot that
// flickers between two places becomes a defender who barely moves.
//
// SCREENS CATCH: when a screen is used, the defender of the man using it (the
// zone defender nearest the screen in a zone) is HELD against the screener's
// body for a while, then released to chase or switch. How long depends on how
// close he was to the screener when the screen was used (a defender already
// under it is not caught at all), on the coach's "Through screens" setting
// (fights through · average · gets caught), and a little on chance seeded by
// who is involved — the same every playback, different from screen to screen.
// The caught defender is drawn YELLOW from the contact until he is back near
// his spot again (`PlayFrame.caught`, 0…1, fading as he closes the gap).
//
// The simulation runs once per drawing and is cached, so playback reads a
// recorded track.

nonisolated extension JournalPlayMath {

    /// Simulation step, in beats.
    static let defenseTick = 0.04

    /// A defender's top speed (metres a beat; a cut is ~4, at its fastest ~6).
    static let defenderTopSpeed = 7.5

    /// How stiffly a defender follows his spot (per beat): settles in ~0.35 beat.
    static let defenderStiffness = 12.0

    /// How much a defender's reading of his spot is smoothed (beats).
    static let aimSmoothing = 0.1

    /// The defense of one step, tick by tick.
    struct DefenseTrack: Sendable {
        var positions: [[JournalCourtPoint]]
        /// 0…1 a tick and a defender: caught on a screen (1), recovering
        /// (fading), back in position (0).
        var caught: [[Double]]
        /// Who each defender guards a tick (man), switches applied.
        var guards: [[Int?]]
        var total: Double

        /// Positions, caught and guards at `now` beats, between two ticks.
        func sample(at now: Double) -> (positions: [JournalCourtPoint], caught: [Double], guards: [Int?]) {
            guard !positions.isEmpty else { return ([], [], []) }
            let x = min(max(now / JournalPlayMath.defenseTick, 0), Double(positions.count - 1))
            let k = Int(x.rounded(.down)), f = x - Double(k)
            guard k + 1 < positions.count, f > 0.0001 else {
                let i = min(k, positions.count - 1)
                return (positions[i], caught[i], guards[i])
            }
            let a = positions[k], b = positions[k + 1]
            let p = a.indices.map { JournalCourtPoint(a[$0].x + (b[$0].x - a[$0].x) * f, a[$0].y + (b[$0].y - a[$0].y) * f) }
            let c = caught[k].indices.map { caught[k][$0] + (caught[k + 1][$0] - caught[k][$0]) * f }
            return (p, c, f < 0.5 ? guards[k] : guards[k + 1])
        }
    }

    /// A defender held by a screen.
    struct ScreenCatch: Equatable, Sendable {
        var defender: Int
        var screener: Int
        var start: Double
        var end: Double
        /// From the screener toward where the defender is held.
        var side: JournalCourtPoint
    }

    /// The step's defense as it moves (cached: playback asks every frame).
    static func defenseTrack(_ diagram: JournalPlayDiagram, court: JournalCourtKind) -> DefenseTrack {
        if let hit = DefenseTrackCache.shared.track(for: diagram, court: court) { return hit }
        let track = simulateDefense(diagram, court: court)
        DefenseTrackCache.shared.store(track, for: diagram, court: court)
        return track
    }

    /// A number in 0…1 that is the same every time for the same inputs.
    static func organic(_ values: Int...) -> Double {
        var h: UInt64 = 0x9E37_79B9_7F4A_7C15
        for v in values {
            h ^= UInt64(bitPattern: Int64(v)) &+ 0x9E37_79B9_7F4A_7C15 &+ (h << 6) &+ (h >> 2)
            h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
            h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
            h ^= h >> 31
        }
        return Double(h % 10_000) / 10_000
    }

    /// How long a screen holds a defender: closeness 0…1 (1 = he ran into the
    /// screener), the coach's setting, and a little chance. Beats.
    static func catchBeats(closeness: Double, fight: DefenseScheme.ScreenFight, seed: Double) -> Double {
        guard closeness > 0 else { return 0 }
        let base = 0.3 + 0.55 * closeness
        let factor: Double
        switch fight {
        case .fights: factor = 0.5
        case .average: factor = 1
        case .caught: factor = 1.6
        }
        return base * factor * (0.75 + 0.5 * seed)
    }

    static func simulateDefense(_ diagram: JournalPlayDiagram, court: JournalCourtKind) -> DefenseTrack {
        let plan = schedule(diagram)
        let total = plan.total
        let dt = defenseTick
        let ticks = max(1, Int((total / dt).rounded(.up)))
        let count = diagram.defense.count
        let scheme = diagram.defenseScheme ?? .standard
        let swaps = switches(diagram, plan: plan)
        let uses = screenUses(diagram, plan: plan, allModes: true)

        // Every tick: where the offense is, who guards whom, each spot.
        var moments: [PlayFrame] = []
        var spots: [[JournalCourtPoint]] = []
        var guardsAt: [[Int?]] = []
        moments.reserveCapacity(ticks + 1)
        for k in 0...ticks {
            let t = min(total, Double(k) * dt)
            let moment = rawFrame(diagram, plan: plan, at: t)
            let g = guards(diagram, at: t, switches: swaps)
            let active = diagram.defenseMode == .man
                ? activeScreens(uses, at: t, ballHolder: ballHolder(players: moment.players, ball: moment.ball)) : []
            moments.append(moment)
            guardsAt.append(g)
            spots.append(defenseSpots(diagram, players: moment.players, ball: moment.ball, guards: g, court: court,
                                      screens: active))
        }

        // Each defender's reaction: 0.07–0.14 beat, his own.
        let lag = (0..<count).map { i in Int(((0.07 + 0.07 * organic(i, 17)) / dt).rounded()) }

        var pos = spots[0]
        var vel = [JournalCourtPoint](repeating: JournalCourtPoint(0, 0), count: count)
        var aimVel = [JournalCourtPoint](repeating: JournalCourtPoint(0, 0), count: count)
        var aim = spots[0]
        var catches: [ScreenCatch] = []
        var pendingUses = uses.filter { $0.used - 0.15 < total }
        var level = [Double](repeating: 0, count: count)
        var caughtOnce = [Bool](repeating: false, count: count)

        var positions: [[JournalCourtPoint]] = [pos]
        var caughtTrack: [[Double]] = [level]
        let w = defenderStiffness

        for k in 1...max(1, ticks) {
            let t = min(total, Double(k) * dt)
            let moment = moments[min(k, moments.count - 1)]

            // A screen used now: who runs into it.
            while let u = pendingUses.first, t >= u.used - 0.15 {
                pendingUses.removeFirst()
                guard let screenerAt = moment.players[u.screener] else { continue }
                let victim: Int? = {
                    if diagram.defenseMode == .man {
                        return guardsAt[max(0, k - 1)].firstIndex(of: u.user)
                    }
                    return pos.indices.min { pos[$0].distance(to: u.spot) < pos[$1].distance(to: u.spot) }
                }()
                guard let d = victim, !catches.contains(where: { $0.defender == d && $0.end > t }) else { continue }
                let distance = pos[d].distance(to: screenerAt)
                // Already under the screen (between it and the rim, well off it)
                // or too far to be in its way: not caught.
                let closeness = min(1, max(0, (3.0 - distance) / 2.0))
                let beats = catchBeats(closeness: closeness, fight: scheme.screenFight,
                                       seed: organic(u.screener, u.user, d, Int(u.used * 100)))
                guard beats >= 0.2 else { continue }
                var side = JournalCourtPoint(pos[d].x - screenerAt.x, pos[d].y - screenerAt.y)
                let len = hypot(side.x, side.y)
                if len < 0.05 {
                    // Straight on top of him: held on the side the user came from.
                    let from = moments[max(0, k - 4)].players[u.user] ?? screenerAt
                    side = JournalCourtPoint(from.x - screenerAt.x, from.y - screenerAt.y)
                }
                let l2 = max(hypot(side.x, side.y), 0.01)
                catches.append(ScreenCatch(defender: d, screener: u.screener, start: t, end: t + beats,
                                           side: JournalCourtPoint(side.x / l2, side.y / l2)))
                caughtOnce[d] = true
            }

            for i in 0..<count {
                let held = catches.first { $0.defender == i && t >= $0.start && t < $0.end }
                var target: JournalCourtPoint
                var targetVel = JournalCourtPoint(0, 0)
                if let held, let screenerAt = moment.players[held.screener],
                   screenerAt.distance(to: moments[max(0, Int((held.start / dt).rounded()))].players[held.screener] ?? screenerAt) < 1.4 {
                    // Pinned against the screener's body.
                    target = JournalCourtPoint(screenerAt.x + held.side.x * 0.85, screenerAt.y + held.side.y * 0.85)
                    level[i] = 1
                } else {
                    // What he reads: his spot a moment ago, smoothed — a spot
                    // that flickers between two places reads as their middle.
                    let seen = spots[max(0, k - lag[i])][i]
                    let before = aim[i]
                    let a = dt / (aimSmoothing + dt)
                    aim[i] = JournalCourtPoint(before.x + (seen.x - before.x) * a, before.y + (seen.y - before.y) * a)
                    target = aim[i]
                    var v = JournalCourtPoint((aim[i].x - before.x) / dt, (aim[i].y - before.y) / dt)
                    let speed = hypot(v.x, v.y)
                    if speed > defenderTopSpeed { v = JournalCourtPoint(v.x / speed * defenderTopSpeed, v.y / speed * defenderTopSpeed) }
                    targetVel = v
                }
                if held != nil { aim[i] = target }
                aimVel[i] = targetVel
                let ax = w * w * (target.x - pos[i].x) + 2 * w * (aimVel[i].x - vel[i].x)
                let ay = w * w * (target.y - pos[i].y) + 2 * w * (aimVel[i].y - vel[i].y)
                vel[i].x += ax * dt
                vel[i].y += ay * dt
                let speed = hypot(vel[i].x, vel[i].y)
                if speed > defenderTopSpeed {
                    vel[i].x *= defenderTopSpeed / speed
                    vel[i].y *= defenderTopSpeed / speed
                }
                pos[i].x += vel[i].x * dt
                pos[i].y += vel[i].y * dt

                // Yellow from the catch until he is back near his spot.
                if caughtOnce[i], held == nil, level[i] > 0 {
                    let gap = pos[i].distance(to: spots[k][i])
                    level[i] = min(level[i], max(0, min(1, (gap - 0.45) / 1.2)))
                }
            }
            positions.append(pos)
            caughtTrack.append(level)
        }
        return DefenseTrack(positions: positions, caught: caughtTrack, guards: guardsAt, total: total)
    }
}

/// The last few simulated steps, so a playback frame reads a recording.
nonisolated final class DefenseTrackCache: @unchecked Sendable {
    static let shared = DefenseTrackCache()
    fileprivate let lock = NSLock()
    fileprivate var entries: [(diagram: JournalPlayDiagram, court: JournalCourtKind, track: JournalPlayMath.DefenseTrack)] = []

    func track(for diagram: JournalPlayDiagram, court: JournalCourtKind) -> JournalPlayMath.DefenseTrack? {
        lock.lock(); defer { lock.unlock() }
        guard let i = entries.firstIndex(where: { $0.court == court && $0.diagram == diagram }) else { return nil }
        let hit = entries.remove(at: i)
        entries.append(hit)
        return hit.track
    }

    func store(_ track: JournalPlayMath.DefenseTrack, for diagram: JournalPlayDiagram, court: JournalCourtKind) {
        lock.lock(); defer { lock.unlock() }
        entries.append((diagram, court, track))
        if entries.count > 12 { entries.removeFirst(entries.count - 12) }
    }
}

extension DefenseTrackCache {
    /// Tests: forget every recorded step.
    func clear() {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll()
    }
}
