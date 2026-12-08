import Foundation

// Balanced teams from what the app knows (26 Nov 2026, Luther, markup on
// Create Game: "give each team an oct diagram to see the balance live" and
// "a button that balances the teams based on data: their levels, shooting
// power, defense, chemistry").
//
// Pure. A player's PROFILE is the eight octagon skills on 0…1:
//  · the BLENDED skill (Services/SkillBlend.swift, ÷ 10) — the coach's rating
//    moved by what drills, games and the Guide show, by sample size. Since
//    5 Dec 2026 (Luther: "use the blended skill once, no second games term")
//    this is the ONLY place games enter the balance: the separate 30 %
//    game-rank evidence and the who-wins term in the cost are gone (both
//    counted the same games a second time);
//  · the rating alone where there is no evidence.
// A skill with neither is UNKNOWN — it is left out of a team's average and
// counts as the group's average when balancing, so a child nobody has
// rated neither helps nor hurts a team.
// STRENGTH is the average of the known skills; the skill level in the group
// only when no skill is known; nothing known = the middle.
//
// BALANCING starts from a snake draft by strength and then swaps pairs
// between teams while a swap makes the teams more even on: strength,
// each skill (shooting and defense count double), and CHEMISTRY — the
// passer → scorer links between teammates, so one team does not get every
// pair that already finds each other.

enum TeamBalance {

    struct Profile: Equatable {
        let id: UUID
        /// Known skills only, 0…1.
        var axes: [DrillAttribute: Double] = [:]
        /// 0…1.
        var strength: Double = 0.5
        /// False when nothing at all is known about the player.
        var known = false
    }

    /// Passer → scorer links between two players, either way.
    static func links(players: Set<UUID>, sessions: [SessionEvent]) -> [Pair: Int] {
        var out: [Pair: Int] = [:]
        for basket in GameChemistry.baskets(in: sessions).baskets {
            guard let passer = basket.assisterId, passer != basket.scorerId,
                  players.contains(passer), players.contains(basket.scorerId) else { continue }
            out[Pair(passer, basket.scorerId), default: 0] += 1
        }
        return out
    }

    struct Pair: Hashable {
        let a: UUID, b: UUID
        init(_ x: UUID, _ y: UUID) {
            if x.uuidString < y.uuidString { a = x; b = y } else { a = y; b = x }
        }
    }

    // MARK: Profiles

    static func profiles(players: [UUID],
                         evaluations: [UUID: SkillsEvaluation],
                         tiers: [UUID: SkillTier],
                         blend: SkillBlend.ClassBlend = SkillBlend.ClassBlend()) -> [UUID: Profile] {
        var out: [UUID: Profile] = [:]
        for id in players {
            var profile = Profile(id: id)
            for axis in DrillAttribute.allCases {
                if let value = blend.value(id, axis) {
                    profile.axes[axis] = value / 10
                } else if let rating = evaluations[id]?.rating(axis) {
                    profile.axes[axis] = Double(rating) / 10
                }
            }
            let skills = profile.axes.isEmpty ? nil
                : profile.axes.values.reduce(0, +) / Double(profile.axes.count)
            let level = tiers[id].map(levelValue)
            // The level only when no skill is known: it is built from the
            // same ratings and games, so blending it counted them twice.
            profile.strength = skills ?? level ?? 0.5
            profile.known = skills != nil || level != nil
            out[id] = profile
        }
        return out
    }

    static func levelValue(_ tier: SkillTier) -> Double {
        switch tier {
        case .best: 0.8
        case .better: 0.65
        case .average: 0.5
        case .belowAverage: 0.35
        case .bottom: 0.2
        }
    }

    // MARK: A team

    struct TeamShape: Equatable {
        /// Each skill's average over the players it is known for (0 when for
        /// none) — the octagon.
        var axes: [DrillAttribute: Double] = [:]
        /// 0…10, the team's average strength.
        var strength = 0.0
        /// Players with anything known / on the team.
        var known = 0
        var players = 0
    }

    static func shape(of ids: [UUID], profiles: [UUID: Profile]) -> TeamShape {
        var shape = TeamShape(players: ids.count)
        let members = ids.compactMap { profiles[$0] }
        shape.known = members.filter(\.known).count
        for axis in DrillAttribute.allCases {
            let values = members.compactMap { $0.axes[axis] }
            shape.axes[axis] = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        }
        if !members.isEmpty {
            shape.strength = members.map(\.strength).reduce(0, +) / Double(members.count) * 10
        }
        return shape
    }

    /// Where two or more teams differ most: the skills whose team averages
    /// are at least `gap` apart, widest first, with the team that leads.
    static func gaps(_ shapes: [TeamShape], gap: Double = 0.1) -> [(axis: DrillAttribute, leader: Int, by: Double)] {
        guard shapes.count >= 2 else { return [] }
        var out: [(axis: DrillAttribute, leader: Int, by: Double)] = []
        for axis in DrillAttribute.allCases {
            let values = shapes.map { $0.axes[axis] ?? 0 }
            // A team where nobody is rated on the skill says nothing.
            guard !values.contains(0), let top = values.max(), let low = values.min(),
                  top - low >= gap, let leader = values.firstIndex(of: top) else { continue }
            out.append((axis, leader, top - low))
        }
        return out.sorted { $0.by > $1.by }
    }

    // MARK: Balancing

    static func axisWeight(_ axis: DrillAttribute) -> Double {
        axis == .shooting || axis == .defense ? 2 : 1
    }

    /// How uneven a split is — 0 is perfectly even.
    static func cost(_ teams: [[UUID]], profiles: [UUID: Profile], links: [Pair: Int],
                     groupAxes: [DrillAttribute: Double], badges: [UUID: PlayerArchetype] = [:]) -> Double {
        guard teams.count >= 2 else { return 0 }
        func spread(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
        func mean(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }

        let strength = spread(teams.map { team in mean(team.map { profiles[$0]?.strength ?? 0.5 }) })

        var skills = 0.0, weights = 0.0
        for axis in DrillAttribute.allCases {
            let middle = groupAxes[axis] ?? 0.5
            let w = axisWeight(axis)
            skills += w * spread(teams.map { team in mean(team.map { profiles[$0]?.axes[axis] ?? middle }) })
            weights += w
        }
        skills /= weights

        var chemistry = 0.0
        let total = links.values.reduce(0, +)
        if total > 0 {
            let inside = teams.map { team -> Double in
                let set = Set(team)
                return Double(links.filter { set.contains($0.key.a) && set.contains($0.key.b) }.values.reduce(0, +))
            }
            chemistry = spread(inside) / Double(total)
        }
        return 3 * strength + 2 * skills + 0.5 * chemistry + badgeWeight * badgeCost(teams, badges: badges)
    }

    /// What two of a key badge on one team is worth against strength: 0.2
    /// per point guard too many — about what 0.7 of a rating point of team
    /// strength costs, so badges are spread unless that unbalances the teams.
    static let badgeWeight = 0.2

    /// How unevenly the badges are spread (8 Dec 2026, Luther: "when
    /// splitting teams, I want each team to have one of those"): for each
    /// badge, how far the fullest team is from the emptiest BEYOND what the
    /// count makes unavoidable (three point guards over two teams is 2 + 1),
    /// weighted by how much a team needs that badge.
    static func badgeCost(_ teams: [[UUID]], badges: [UUID: PlayerArchetype]) -> Double {
        guard !badges.isEmpty, teams.count >= 2 else { return 0 }
        var out = 0.0
        for archetype in PlayerArchetype.allCases where archetype.balanceWeight > 0 {
            let counts = teams.map { team in team.filter { badges[$0] == archetype }.count }
            let total = counts.reduce(0, +)
            guard total > 0 else { continue }
            let unavoidable = total % teams.count == 0 ? 0 : 1
            let spread = (counts.max() ?? 0) - (counts.min() ?? 0)
            out += archetype.balanceWeight * Double(max(0, spread - unavoidable))
        }
        return out
    }

    /// The players split into `teamCount` teams, sizes at most one apart,
    /// each team's strongest first (they take the starter slots).
    /// Deterministic: the same players and data give the same teams.
    static func balanced(players: [UUID], teamCount: Int, profiles: [UUID: Profile],
                         links: [Pair: Int] = [:], badges: [UUID: PlayerArchetype] = [:]) -> [[UUID]] {
        guard teamCount >= 1 else { return [] }
        func strength(_ id: UUID) -> Double { profiles[id]?.strength ?? 0.5 }
        let order = players.sorted {
            strength($0) != strength($1) ? strength($0) > strength($1) : $0.uuidString < $1.uuidString
        }
        var teams = Array(repeating: [UUID](), count: teamCount)
        for (i, id) in order.enumerated() {
            let round = i / teamCount, seat = i % teamCount
            teams[round.isMultiple(of: 2) ? seat : teamCount - 1 - seat].append(id)
        }
        guard teamCount >= 2 else { return teams }

        var groupAxes: [DrillAttribute: Double] = [:]
        for axis in DrillAttribute.allCases {
            let values = players.compactMap { profiles[$0]?.axes[axis] }
            if !values.isEmpty { groupAxes[axis] = values.reduce(0, +) / Double(values.count) }
        }

        var best = cost(teams, profiles: profiles, links: links, groupAxes: groupAxes, badges: badges)
        var passes = 0
        while passes < 60 {
            passes += 1
            var improved: (cost: Double, teams: [[UUID]])?
            for i in 0..<teamCount {
                for j in (i + 1)..<teamCount {
                    for a in teams[i].indices {
                        for b in teams[j].indices {
                            var trial = teams
                            trial[i][a] = teams[j][b]
                            trial[j][b] = teams[i][a]
                            let c = cost(trial, profiles: profiles, links: links, groupAxes: groupAxes, badges: badges)
                            if c < (improved?.cost ?? best) - 1e-9 { improved = (c, trial) }
                        }
                    }
                }
            }
            guard let improved else { break }
            teams = improved.teams
            best = improved.cost
        }
        return teams.map { team in
            team.sorted {
                strength($0) != strength($1) ? strength($0) > strength($1) : $0.uuidString < $1.uuidString
            }
        }
    }
}
