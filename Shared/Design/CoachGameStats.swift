import SwiftUI

// A COACH'S GAMES BY FORMAT (9 Dec 2026, Luther: "let each coach profile keep
// track of their performances in different formats of games. 3v3, 4v4, 5v5 …
// as adults they might be interested in knowing their advanced stats. nothing
// too crazy but something decent"). On the coach's profile: All · 3v3 · 5v5 …
// (only the formats they have played), then the tiles, what a game looks like
// for them, and a short list of numbers worked out from the counted stats —
// each with what it was counted from. A number a game did not record is left
// out, never shown as zero. The numbers: Services/GameBox.swift.
//
// THE COACH'S OWN STAT CARD (16 Dec 2026, Luther: "every coach to also have
// their own stats cards … make sure there is a difference between an
// individual's stat in a 3v3 vs a 5v5"): the four tiles became the card
// (Design/TeamMemberCard.swift), and "All" left the format choice — a game
// average over a 3v3 to 100 and a 5v5 describes neither. The profile opens on
// the format they played most; the card lists their other formats.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct CoachGameStatsSections<Photo: View>: View {
    /// The coach (as `asGuestPlayer`) or any player.
    let person: Student
    /// Everyone in the games they played (what the badge compares with).
    let group: SquadStats.Group
    /// The format chosen; one they have not played means their most played.
    @Binding var choice: Int
    @ViewBuilder let photo: (CGFloat) -> Photo

    /// Their formats, most games first.
    private var played: [SquadStats.FormatLine] { group.formats(of: person.id) }
    private var shown: Int? { played.contains { $0.format == choice } ? choice : played.first?.format }

    private func one(_ v: Double) -> String { String(format: "%.1f", v) }

    var body: some View {
        let shown = shown
        let box = shown.flatMap { group.line(person.id, format: $0) }
        Section {
            VStack(spacing: 10) {
                if played.count >= 2 {
                    Picker(isChinese ? "赛制" : "Format", selection: Binding(get: { shown ?? choice }, set: { choice = $0 })) {
                        ForEach(played.map(\.format).sorted { a, b in a == SquadStats.otherFormat ? false : (b == SquadStats.otherFormat ? true : a < b) },
                                id: \.self) { f in
                            Text(SquadStats.formatLabel(f, chinese: isChinese)).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("coach.format")
                }
                TeamMemberCard(facts: MemberCardFacts.make(person, isCoach: true, group: group, format: shown, chinese: isChinese),
                               accent: .indigo, photo: photo)
                    .accessibilityIdentifier("coach.statCard")
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        if let box {
            let more = moreAGame(box)
            if !more.isEmpty {
                Section {
                    HStack(spacing: 0) {
                        ForEach(more, id: \.1) { value, label in mini(value, label) }
                    }
                    .padding(.vertical, 2)
                    if let made = box.made, let attempts = box.attempts, attempts > 0, let share = box.fieldGoalShare {
                        LabeledContent(isChinese ? "投篮" : "Field goals") {
                            Text("\(made)/\(attempts) · \(GameBox.percent(share))").monospacedDigit()
                        }
                    }
                } header: {
                    Text(isChinese ? "每场还有" : "Also a game")
                }
            }

            let rows = GameBox.advancedRows(box, chinese: isChinese)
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
                Text(isChinese ? "进阶数据 · \(shown.map { SquadStats.formatLabel($0, chinese: true) } ?? "")"
                               : "Advanced · \(shown.map { SquadStats.formatLabel($0, chinese: false) } ?? "")")
            } footer: {
                Text(isChinese ? "每个数字只来自同一种赛制的比赛。命中率需要「进球 + 投丢」，上场时间和正负值需要开表计时。场次少时数字波动大。"
                               : "Every number comes from one format's games. Shooting needs Makes + misses, minutes and plus-minus need the clock running. A few games swing a lot.")
            }
        }
    }

    /// What the card does not show: turnovers, fouls, minutes — where counted.
    private func moreAGame(_ box: GameBox.Line) -> [(String, String)] {
        var out: [(String, String)] = []
        if let turnovers = box.turnovers, box.numbers.turnoverGames > 0 {
            out.append((one(Double(turnovers) / Double(box.numbers.turnoverGames)), isChinese ? "失误" : "TO"))
        }
        if let fouls = box.fouls, box.numbers.foulGames > 0 {
            out.append((one(Double(fouls) / Double(box.numbers.foulGames)), isChinese ? "犯规" : "PF"))
        }
        if let minutes = box.minutes, box.numbers.timedGames > 0 {
            out.append((one(minutes / Double(box.numbers.timedGames)), isChinese ? "分钟" : "MIN"))
        }
        return out
    }

    private func mini(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit())
            Text(label).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Advanced rows (the coach's profile and a player's games with a team)

extension GameBox {
    struct AdvancedRow: Identifiable {
        let id: String
        let title: String
        let value: String
        let caption: String
    }

    static func advancedRows(_ box: GameBox.Line, chinese zh: Bool) -> [AdvancedRow] {
        let n = box.numbers
        var rows: [AdvancedRow] = []
        if let pps = box.pointsPerShot {
            rows.append(AdvancedRow(id: "pps", title: zh ? "每次出手得分" : "Points per shot", value: String(format: "%.2f", pps),
                            caption: zh ? "\(n.attempts) 次出手得 \(GameBox.number(n.shotPoints)) 分（每球按 2 分）"
                                        : "\(GameBox.number(n.shotPoints)) points on \(n.attempts) shots, two a basket"))
        }
        if let usage = box.usage {
            let even = box.usageEven.map { zh ? " · 平均分配是 \(GameBox.percent($0))" : " · an even share is \(GameBox.percent($0))" } ?? ""
            rows.append(AdvancedRow(id: "usage", title: zh ? "球权占比" : "Usage", value: GameBox.percent(usage),
                            caption: (zh ? "占本队出手与失误的比例" : "Share of the team's shots and turnovers") + even))
        }
        if let pair = box.assistTurnover, pair.assists + pair.turnovers > 0 {
            rows.append(AdvancedRow(id: "astTo", title: zh ? "助攻失误比" : "Assists per turnover", value: GameBox.assistTurnover(pair),
                            caption: zh ? "\(pair.assists) 次助攻，\(pair.turnovers) 次失误" : "\(pair.assists) assists, \(pair.turnovers) turnovers"))
        }
        if let rate = box.turnoverRate {
            rows.append(AdvancedRow(id: "toRate", title: zh ? "失误率" : "Turnover rate", value: GameBox.percent(rate),
                            caption: zh ? "失误 ÷（出手 + 助攻 + 失误）" : "Turnovers ÷ (shots + assists + turnovers)"))
        }
        if let eff = box.efficiencyPerGame {
            rows.append(AdvancedRow(id: "eff", title: zh ? "效率值" : "Efficiency", value: String(format: "%.1f", eff),
                            caption: zh ? "每场：得分 + 篮板 + 助攻 + 抢断 + 盖帽 − 投丢 − 失误"
                                        : "A game: PTS + REB + AST + STL + BLK − missed shots − turnovers"))
        }
        if let pm = box.plusMinus, n.plusMinusGames > 0 {
            let each = Double(pm) / Double(n.plusMinusGames)
            rows.append(AdvancedRow(id: "plusMinus", title: zh ? "正负值" : "Plus-minus", value: (each > 0 ? "+" : (each < 0 ? "−" : "")) + String(format: "%.1f", abs(each)),
                            caption: zh ? "每场在场时本队净胜分 · \(n.plusMinusGames) 场计时比赛"
                                        : "The team's margin a game while on court · \(n.plusMinusGames) timed game\(n.plusMinusGames == 1 ? "" : "s")"))
        }
        if let o = box.offensive, let d = box.defensive, n.kindGames > 0, o + d > 0 {
            let games = Double(n.kindGames)
            rows.append(AdvancedRow(id: "rebounds", title: zh ? "进攻 · 防守篮板" : "Rebounds, offensive · defensive",
                            value: String(format: "%.1f · %.1f", Double(o) / games, Double(d) / games),
                            caption: zh ? "每场 · 根据投丢的是哪一队判断" : "A game · told by which team missed the shot"))
        }
        if let share = box.assistedShare, n.loggedBaskets >= 3 {
            rows.append(AdvancedRow(id: "assisted", title: zh ? "接传球得分" : "Baskets off a pass", value: GameBox.percent(share),
                            caption: zh ? "\(n.loggedBaskets) 个进球里有 \(n.assistedBaskets) 个来自助攻"
                                        : "\(n.assistedBaskets) of \(n.loggedBaskets) baskets came off an assist"))
        }
        return rows
    }
}
