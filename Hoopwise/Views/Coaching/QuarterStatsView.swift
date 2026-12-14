import SwiftUI

/// BY QUARTER (14 Dec 2026, Luther: "make sure the stats per players can be
/// split per quarter"). The score line quarter by quarter (Q1 Q2 Q3 Q4 · T),
/// then a quarter picked and every player's numbers in it, team by team. In
/// the game recap and on the live screen (⋯ → Stats by quarter). Read from
/// the game's history (GameQuarters): stats logged before quarters were
/// recorded are not split, and the view says so.
struct QuarterStatsView: View {
    let game: SessionGame
    let chinese: Bool
    let name: (UUID) -> String

    @State private var picked = 1

    private var quarters: [GameQuarters.Quarter] { GameQuarters.quarters(of: game) }
    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }
    private func teamName(_ t: GameTeam) -> String { GameTeam.localizedColorName(t.name) }
    private func tint(_ t: GameTeam) -> Color { t.displayColor(for: .dark) }

    var body: some View {
        let qs = quarters
        VStack(alignment: .leading, spacing: 14) {
            GamesInk.title(chinese ? "分节数据" : "BY QUARTER")
            if qs.isEmpty {
                Text(chinese ? "这场比赛的数据没有记录节次（分节记录之前录入的）。"
                             : "This game's stats were logged before quarters were recorded, so they can't be split.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                scoreLine(qs)
                quarterPicker(qs)
                if let q = qs.first(where: { $0.number == picked }) ?? qs.last {
                    ForEach(teams) { team in
                        teamTable(team, quarter: q)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GamesInk.paneBackground(radius: 22))
        .onAppear { picked = qs.last?.number ?? 1 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quarters.card")
    }

    // MARK: Score line

    private func scoreLine(_ qs: [GameQuarters.Quarter]) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                ForEach(qs, id: \.number) { q in
                    Text(GamePeriods.label(q.number, chinese: chinese))
                }
                Text(chinese ? "总分" : "T")
            }
            .font(GamesInk.cond(13, .bold))
            .foregroundStyle(.white.opacity(0.5))
            ForEach(teams) { team in
                GridRow {
                    HStack(spacing: 8) {
                        if let m = team.mascot { TeamMascotBadge(mascot: m, size: 24) }
                        else { Circle().fill(tint(team)).frame(width: 12, height: 12) }
                        Text(teamName(team))
                            .font(GamesInk.cond(17, .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .gridColumnAlignment(.leading)
                    ForEach(qs, id: \.number) { q in
                        Text("\(q.teamPoints[team.id] ?? 0)")
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text("\(game.score(for: team.id))")
                        .foregroundStyle(.white)
                }
                .font(GamesInk.cond(20, .bold))
                .monospacedDigit()
            }
        }
        .accessibilityIdentifier("quarters.scoreLine")
    }

    // MARK: A quarter's players

    private func quarterPicker(_ qs: [GameQuarters.Quarter]) -> some View {
        HStack(spacing: 6) {
            ForEach(qs, id: \.number) { q in
                let on = q.number == picked
                Button { picked = q.number } label: {
                    Text(GamePeriods.label(q.number, chinese: chinese))
                        .font(GamesInk.cond(16, .bold))
                        .foregroundStyle(on ? .black : .white)
                        .frame(minWidth: 52)
                        .padding(.vertical, 8)
                        .background(on ? GamesInk.gold : .white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quarters.pick.\(q.number)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private struct Column: Identifiable {
        let id: String
        let title: String
        let value: (GameQuarters.Line) -> String
    }

    private var columns: [Column] {
        var c: [Column] = [
            Column(id: "pts", title: chinese ? "得分" : "PTS") { "\($0.points)" },
            Column(id: "reb", title: chinese ? "篮板" : "REB") { "\($0.rebounds)" },
            Column(id: "ast", title: chinese ? "助攻" : "AST") { "\($0.assists)" },
            Column(id: "stl", title: chinese ? "抢断" : "STL") { "\($0.steals)" },
            Column(id: "blk", title: chinese ? "盖帽" : "BLK") { "\($0.blocks)" },
        ]
        if game.countsTurnovers { c.append(Column(id: "to", title: chinese ? "失误" : "TO") { "\($0.turnovers)" }) }
        if game.countsFouls { c.append(Column(id: "pf", title: chinese ? "犯规" : "PF") { "\($0.fouls)" }) }
        if game.tracksShots == true {
            c.append(Column(id: "fg", title: chinese ? "投篮" : "FG") { $0.fieldGoals.attempts > 0 ? $0.fieldGoals.text : "–" })
            if game.oneIsFreeThrow {
                c.append(Column(id: "ft", title: chinese ? "罚球" : "FT") { $0.freeThrows.attempts > 0 ? $0.freeThrows.text : "–" })
            }
        }
        return c
    }

    @ViewBuilder
    private func teamTable(_ team: GameTeam, quarter q: GameQuarters.Quarter) -> some View {
        let rows = q.lines
            .filter { (q.teams[$0.key] ?? game.team(of: $0.key)) == team.id && !$0.value.isEmpty }
            .sorted { ($0.value.points, name($1.key)) > ($1.value.points, name($0.key)) }
        if !team.playerIds.isEmpty || !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(tint(team)).frame(width: 10, height: 10)
                    Text(teamName(team).uppercased())
                        .font(GamesInk.cond(14, .bold))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("\(q.teamPoints[team.id] ?? 0)")
                        .font(GamesInk.cond(14, .bold))
                        .foregroundStyle(.white)
                }
                if rows.isEmpty {
                    Text(chinese ? "本节没有记录" : "Nothing recorded this quarter")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 6) {
                            GridRow {
                                Text("").gridColumnAlignment(.leading)
                                ForEach(columns) { Text($0.title) }
                            }
                            .font(GamesInk.cond(12, .bold))
                            .foregroundStyle(.white.opacity(0.45))
                            ForEach(rows, id: \.key) { row in
                                GridRow {
                                    Text(name(row.key))
                                        .accessibilityIdentifier("quarters.player")
                                        .font(GamesInk.cond(16, .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .frame(minWidth: 110, alignment: .leading)
                                        .gridColumnAlignment(.leading)
                                    ForEach(columns) { col in
                                        let v = col.value(row.value)
                                        Text(v)
                                            .font(GamesInk.cond(16, col.id == "pts" ? .heavy : .semibold))
                                            .foregroundStyle(.white.opacity(v == "0" || v == "–" ? 0.35 : 0.95))
                                    }
                                }
                                .monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
    }
}
