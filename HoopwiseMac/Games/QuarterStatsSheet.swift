import SwiftUI

// STATS BY QUARTER (LEDGER LIV-021; the iPhone's QuarterStatsView): the score
// line Q1 … T, then one quarter picked and each team's players in it — PTS
// REB AST STL BLK, TO / PF where the game counted them, FG / FT where shots
// were counted. Read from the game's history (GameQuarters, shared); stats
// logged before quarters were recorded cannot be split, and the sheet says so.

struct QuarterStatsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let game: SessionGame
    let name: (UUID) -> String

    @State private var picked = 0

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }

    private struct Column: Identifiable {
        let id: String
        let title: String
        let value: (GameQuarters.Line) -> String
    }

    private var columns: [Column] {
        var c: [Column] = [
            Column(id: "pts", title: tr("PTS", "得分")) { "\($0.points)" },
            Column(id: "reb", title: tr("REB", "篮板")) { "\($0.rebounds)" },
            Column(id: "ast", title: tr("AST", "助攻")) { "\($0.assists)" },
            Column(id: "stl", title: tr("STL", "抢断")) { "\($0.steals)" },
            Column(id: "blk", title: tr("BLK", "盖帽")) { "\($0.blocks)" },
        ]
        if game.countsTurnovers { c.append(Column(id: "to", title: tr("TO", "失误")) { "\($0.turnovers)" }) }
        if game.countsFouls { c.append(Column(id: "pf", title: tr("PF", "犯规")) { "\($0.fouls)" }) }
        if game.tracksShots == true {
            c.append(Column(id: "fg", title: tr("FG", "投篮")) { $0.fieldGoals.attempts > 0 ? $0.fieldGoals.text : "–" })
            if game.oneIsFreeThrow {
                c.append(Column(id: "ft", title: tr("FT", "罚球")) { $0.freeThrows.attempts > 0 ? $0.freeThrows.text : "–" })
            }
        }
        return c
    }

    var body: some View {
        let qs = GameQuarters.quarters(of: game)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(tr("Stats by Quarter", "分节数据")).font(.mac(.title2))
                Spacer()
                if !qs.isEmpty {
                    Picker("", selection: $picked) {
                        ForEach(qs, id: \.number) { Text(GamePeriods.label($0.number, chinese: zh)).tag($0.number) }
                    }
                    .pickerStyle(.segmented).fixedSize()
                    .accessibilityIdentifier("quarters.pick")
                }
            }
            if qs.isEmpty {
                ContentUnavailableView(tr("Not split by quarter", "没有按节记录"), systemImage: "square.split.2x2",
                                       description: Text(tr("This game's stats were logged before quarters were recorded, so they can't be split.",
                                                            "这场比赛的数据没有记录节次（分节记录之前录入的）。")))
            } else {
                scoreLine(qs)
                Divider()
                ScrollView {
                    if let q = qs.first(where: { $0.number == picked }) ?? qs.last {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(teams) { team in teamTable(team, quarter: q) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            HStack {
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 720, height: 560)
        .onAppear { if picked == 0 { picked = qs.last?.number ?? 1 } }
        .accessibilityIdentifier("quarters.card")
    }

    private func scoreLine(_ qs: [GameQuarters.Quarter]) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 6) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                ForEach(qs, id: \.number) { Text(GamePeriods.label($0.number, chinese: zh)) }
                Text(tr("T", "总分"))
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(teams) { team in
                GridRow {
                    HStack(spacing: 8) {
                        TeamMark(team: team, size: 22)
                        Text(GameTeam.localizedColorName(team.name)).font(.headline).lineLimit(1)
                    }
                    .gridColumnAlignment(.leading)
                    ForEach(qs, id: \.number) { q in
                        Text("\(q.teamPoints[team.id] ?? 0)")
                            .fontWeight(q.number == picked ? .bold : .regular)
                            .foregroundStyle(q.number == picked ? Color.primary : Color.secondary)
                    }
                    Text("\(game.score(for: team.id))").font(.headline)
                }
                .font(.title3).monospacedDigit()
            }
        }
        .accessibilityIdentifier("quarters.scoreLine")
    }

    @ViewBuilder
    private func teamTable(_ team: GameTeam, quarter q: GameQuarters.Quarter) -> some View {
        let rows = q.lines
            .filter { (q.teams[$0.key] ?? game.team(of: $0.key)) == team.id && !$0.value.isEmpty }
            .sorted { ($0.value.points, name($1.key)) > ($1.value.points, name($0.key)) }
        if !team.playerIds.isEmpty || !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TeamMark(team: team, size: 18)
                    Text(GameTeam.localizedColorName(team.name)).font(.headline)
                    Text("\(q.teamPoints[team.id] ?? 0)").font(.headline).monospacedDigit().foregroundStyle(.secondary)
                }
                if rows.isEmpty {
                    Text(tr("Nothing recorded this quarter", "本节没有记录")).font(.callout).foregroundStyle(.secondary)
                } else {
                    Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 5) {
                        GridRow {
                            Text(tr("Player", "球员")).gridColumnAlignment(.leading)
                            ForEach(columns) { Text($0.title) }
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Divider().gridCellUnsizedAxes(.horizontal)
                        ForEach(rows, id: \.key) { row in
                            GridRow {
                                Text(name(row.key)).lineLimit(1).frame(minWidth: 140, alignment: .leading)
                                    .accessibilityIdentifier("quarters.player")
                                ForEach(columns) { col in
                                    let v = col.value(row.value)
                                    Text(v)
                                        .fontWeight(col.id == "pts" ? .semibold : .regular)
                                        .foregroundStyle(v == "0" || v == "–" ? Color.secondary : Color.primary)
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
