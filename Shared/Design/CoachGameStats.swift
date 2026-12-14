import SwiftUI

// A COACH'S GAMES BY FORMAT (9 Dec 2026, Luther: "let each coach profile keep
// track of their performances in different formats of games. 3v3, 4v4, 5v5 …
// as adults they might be interested in knowing their advanced stats. nothing
// too crazy but something decent"). On the coach's profile: All · 3v3 · 5v5 …
// (only the formats they have played), then the tiles, what a game looks like
// for them, and a short list of numbers worked out from the counted stats —
// each with what it was counted from. A number a game did not record is left
// out, never shown as zero. The numbers: Services/GameBox.swift.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// The tile's fill: the film-room card on the iPhone and iPad, a quiet pane on the Mac.
private var coachStatsCard: Color {
    #if canImport(UIKit)
    Color.filmCard
    #else
    Color.secondary.opacity(0.07)
    #endif
}

struct CoachGameStatsSections: View {
    let formats: GameBox.Formats
    /// 0 = every game, 1…5 = that many a side, −1 = games without a format.
    @Binding var choice: Int

    private var choices: [Int] { [0] + formats.sides + (formats.other == nil ? [] : [-1]) }

    private var box: GameBox.Line {
        if choice > 0, let line = formats.bySide[choice] { return line }
        if choice == -1, let other = formats.other { return other }
        return formats.all
    }

    private func title(_ c: Int) -> String {
        switch c {
        case 0: isChinese ? "全部" : "All"
        case -1: isChinese ? "其他" : "Other"
        default: GameBox.formatLabel(c)
        }
    }

    private func one(_ v: Double) -> String { String(format: "%.1f", v) }

    var body: some View {
        let box = box
        Section {
            VStack(spacing: 10) {
                if choices.count >= 2 {
                    Picker(isChinese ? "赛制" : "Format", selection: $choice) {
                        ForEach(choices, id: \.self) { Text(title($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("coach.format")
                }
                HStack(spacing: 10) {
                    tile("\(box.games)", gamesCaption(box))
                    tile(one(box.perGame(box.points)), isChinese ? "场均得分" : "PTS / game")
                    tile(one(box.perGame(box.rebounds)), isChinese ? "场均篮板" : "REB / game")
                    tile(one(box.perGame(box.assists)), isChinese ? "场均助攻" : "AST / game")
                }
                .accessibilityIdentifier("coach.statTiles")
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        Section {
            HStack(spacing: 0) {
                mini(one(box.perGame(box.steals)), isChinese ? "抢断" : "STL")
                mini(one(box.perGame(box.blocks)), isChinese ? "盖帽" : "BLK")
                if let turnovers = box.turnovers, box.numbers.turnoverGames > 0 {
                    mini(one(Double(turnovers) / Double(box.numbers.turnoverGames)), isChinese ? "失误" : "TO")
                }
                if let fouls = box.fouls, box.numbers.foulGames > 0 {
                    mini(one(Double(fouls) / Double(box.numbers.foulGames)), isChinese ? "犯规" : "PF")
                }
                if let minutes = box.minutes, box.numbers.timedGames > 0 {
                    mini(one(minutes / Double(box.numbers.timedGames)), isChinese ? "分钟" : "MIN")
                }
            }
            .padding(.vertical, 2)
            if let made = box.made, let attempts = box.attempts, attempts > 0, let share = box.fieldGoalShare {
                LabeledContent(isChinese ? "投篮" : "Field goals") {
                    Text("\(made)/\(attempts) · \(GameBox.percent(share))").monospacedDigit()
                }
            }
        } header: {
            Text(isChinese ? "每场" : "Per game")
        }

        let rows = advancedRows(box)
        Section {
            if rows.isEmpty {
                Text(isChinese ? "这些比赛没有记录投丢、失误或计时，暂时算不出进阶数据。"
                               : "These games did not count misses or turnovers, or run the clock — nothing to work out yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title).font(.body)
                        Text(row.caption).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(row.value).font(.title3.weight(.semibold).monospacedDigit())
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("coach.advanced.\(row.id)")
            }
        } header: {
            Text(isChinese ? "进阶数据" : "Advanced")
        } footer: {
            Text(isChinese ? "只统计比赛里记录过的数据：命中率需要「进球 + 投丢」，上场时间和正负值需要开表计时。场次少时数字波动大。"
                           : "Only what a game recorded: shooting needs Makes + misses, minutes and plus-minus need the clock running. A few games swing a lot.")
        }
    }

    private func gamesCaption(_ box: GameBox.Line) -> String {
        let record = box.wins + box.losses > 0 ? " · \(box.wins)–\(box.losses)" : ""
        return (isChinese ? "比赛" : "Games") + record
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(coachStatsCard, in: .rect(cornerRadius: 14, style: .continuous))
    }

    private func mini(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit())
            Text(label).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Advanced

    struct Row: Identifiable {
        let id: String
        let title: String
        let value: String
        let caption: String
    }

    private func advancedRows(_ box: GameBox.Line) -> [Row] {
        let zh = isChinese
        let n = box.numbers
        var rows: [Row] = []
        if let pps = box.pointsPerShot {
            rows.append(Row(id: "pps", title: zh ? "每次出手得分" : "Points per shot", value: String(format: "%.2f", pps),
                            caption: zh ? "\(n.attempts) 次出手得 \(GameBox.number(n.shotPoints)) 分（每球按 2 分）"
                                        : "\(GameBox.number(n.shotPoints)) points on \(n.attempts) shots, two a basket"))
        }
        if let usage = box.usage {
            let even = box.usageEven.map { zh ? " · 平均分配是 \(GameBox.percent($0))" : " · an even share is \(GameBox.percent($0))" } ?? ""
            rows.append(Row(id: "usage", title: zh ? "球权占比" : "Usage", value: GameBox.percent(usage),
                            caption: (zh ? "占本队出手与失误的比例" : "Share of the team's shots and turnovers") + even))
        }
        if let pair = box.assistTurnover, pair.assists + pair.turnovers > 0 {
            rows.append(Row(id: "astTo", title: zh ? "助攻失误比" : "Assists per turnover", value: GameBox.assistTurnover(pair),
                            caption: zh ? "\(pair.assists) 次助攻，\(pair.turnovers) 次失误" : "\(pair.assists) assists, \(pair.turnovers) turnovers"))
        }
        if let rate = box.turnoverRate {
            rows.append(Row(id: "toRate", title: zh ? "失误率" : "Turnover rate", value: GameBox.percent(rate),
                            caption: zh ? "失误 ÷（出手 + 助攻 + 失误）" : "Turnovers ÷ (shots + assists + turnovers)"))
        }
        if let eff = box.efficiencyPerGame {
            rows.append(Row(id: "eff", title: zh ? "效率值" : "Efficiency", value: one(eff),
                            caption: zh ? "每场：得分 + 篮板 + 助攻 + 抢断 + 盖帽 − 投丢 − 失误"
                                        : "A game: PTS + REB + AST + STL + BLK − missed shots − turnovers"))
        }
        if let pm = box.plusMinus, n.plusMinusGames > 0 {
            let each = Double(pm) / Double(n.plusMinusGames)
            rows.append(Row(id: "plusMinus", title: zh ? "正负值" : "Plus-minus", value: (each > 0 ? "+" : (each < 0 ? "−" : "")) + one(abs(each)),
                            caption: zh ? "每场在场时本队净胜分 · \(n.plusMinusGames) 场计时比赛"
                                        : "The team's margin a game while on court · \(n.plusMinusGames) timed game\(n.plusMinusGames == 1 ? "" : "s")"))
        }
        if let o = box.offensive, let d = box.defensive, n.kindGames > 0, o + d > 0 {
            let games = Double(n.kindGames)
            rows.append(Row(id: "rebounds", title: zh ? "进攻 · 防守篮板" : "Rebounds, offensive · defensive",
                            value: "\(one(Double(o) / games)) · \(one(Double(d) / games))",
                            caption: zh ? "每场 · 根据投丢的是哪一队判断" : "A game · told by which team missed the shot"))
        }
        if let share = box.assistedShare, n.loggedBaskets >= 3 {
            rows.append(Row(id: "assisted", title: zh ? "接传球得分" : "Baskets off a pass", value: GameBox.percent(share),
                            caption: zh ? "\(n.loggedBaskets) 个进球里有 \(n.assistedBaskets) 个来自助攻"
                                        : "\(n.assistedBaskets) of \(n.loggedBaskets) baskets came off an assist"))
        }
        return rows
    }
}
