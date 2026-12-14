import SwiftUI

// The store-free bodies of the evidence pages (moved here from the iPhone's
// WhyThisGraph.swift and AthleteDataViews.swift on 14 Dec 2026 so the Mac
// draws the same pages; the iPhone's sheets wrap them unchanged):
// InsightTrendMark / InsightHeading (table pieces), SkillEvidenceBody (the
// evidence behind one skill), AthleteDataModel + AthleteDataBody (an
// athlete's All data page) and AdvancedStatLine.

/// Grey, always: a trend is context, never the number that matters.
struct InsightTrendMark: View {
    let trend: ClassInsights.Trend?

    var body: some View {
        if let trend {
            Image(systemName: trend == .up ? "arrow.up.right" : trend == .down ? "arrow.down.right" : "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityLabel(trend == .up ? "up" : trend == .down ? "down" : "level")
        } else {
            Text("—").font(.caption).foregroundStyle(.tertiary)
        }
    }
}

/// A table's column headings.
struct InsightHeading: View {
    let text: String
    var width: CGFloat? = nil
    var alignment: Alignment = .trailing

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: width, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }
}

// MARK: - The evidence behind one skill

/// The sheet's content, drawn without the store so a test can render it.
struct SkillEvidenceBody: View {
    struct GameRow: Identifiable, Equatable {
        let id = UUID()
        let date: Date
        let minutes: Double?
        let points: Int, rebounds: Int, assists: Int, steals: Int, blocks: Int
        /// Nil in a game where nobody counted turnovers.
        let turnovers: Int?
        static func == (a: GameRow, b: GameRow) -> Bool {
            a.date == b.date && a.points == b.points && a.rebounds == b.rebounds && a.assists == b.assists
                && a.steals == b.steals && a.blocks == b.blocks && a.turnovers == b.turnovers && a.minutes == b.minutes
        }
    }

    let axis: DrillAttribute
    let className: String
    let skill: SkillBlend.Skill?
    let classAverage: Double?
    let ratings: [(date: Date, rating: Int)]
    let ratedOn: Date?
    let games: [GameRow]
    let isChinese: Bool
    var drillName: (UUID) -> String? = { _ in nil }
    var now = Date()
    var preset = SkillBlend.Preset.current

    private var zh: Bool { isChinese }

    /// The athlete's latest games, newest first — the ones the game numbers
    /// are read from (the latest ten).
    static func recentGames(of id: UUID, sessions: [SessionEvent], now: Date = Date()) -> [GameRow] {
        var rows: [GameRow] = []
        for session in sessions where session.startTime <= now && !SessionLifecycle.didNotHappen(session) {
            for game in session.games where GameStatsReport.played(game) && game.participants[id] != nil {
                let line = game.stats(for: id)
                rows.append(GameRow(date: session.startTime,
                                    minutes: game.timedSeconds > 0 ? Double(game.secondsOnCourt?[id] ?? 0) / 60 : nil,
                                    points: line?.points ?? 0, rebounds: line?.rebounds ?? 0, assists: line?.assists ?? 0,
                                    steals: line?.steals ?? 0, blocks: line?.blocks ?? 0,
                                    turnovers: game.countsTurnovers ? (line?.turnovers ?? 0) : nil))
            }
        }
        return Array(rows.sorted { $0.date > $1.date }.prefix(SkillBlend.recentGames))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            strip
            ratingsBlock
            dataBlock
            if !games.isEmpty { gamesBlock }
            Text(zh
                 ? "图上 = 你的评分 × (1 − 数据比重) + 数据所指 × 数据比重。数据比重随样本增加，最多 \(InsightText.percent(preset.rules.ceiling))（评定方式：\(preset.title(chinese: true))）。每个数字都和「\(className)」的学员比较。"
                 : "Graph = your rating × (1 − data weight) + what the data points at × data weight. The weight grows with the sample and never passes \(InsightText.percent(preset.rules.ceiling)) (rating preset: \(preset.title(chinese: false))). Every number is compared with the athletes of \(className).")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // You · Data · Weight · Graph · Class
    private var strip: some View {
        let moved = skill.flatMap { s in s.value.flatMap { v in s.rating.map { abs(v - Double($0)) >= 0.05 } } } ?? false
        return HStack(spacing: 0) {
            cell(zh ? "你" : "YOU", skill?.rating.map(String.init) ?? "—")
            cell(zh ? "数据所指" : "DATA", InsightText.one(skill?.evidence))
            cell(zh ? "数据比重" : "WEIGHT", (skill?.weight ?? 0) > 0 ? InsightText.percent(skill?.weight) : "—")
            cell(zh ? "图上" : "GRAPH", InsightText.one(skill?.value), accent: moved)
            cell(zh ? "全班" : "CLASS", InsightText.one(classAverage))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("evidence.strip")
    }

    private func cell(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(accent ? Color.accentColor : Color.primary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func title(_ text: String, _ detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Spacer()
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private var ratingsBlock: some View {
        // A rating grows stale: its age is said once it is eight weeks old.
        let weeks = ratedOn.map { Int(now.timeIntervalSince($0) / (7 * 86_400)) }
        let age: String? = weeks.flatMap { $0 >= 8 ? (zh ? "\($0) 周前评的" : "rated \($0) weeks ago") : nil }
        return VStack(alignment: .leading, spacing: 8) {
            title(zh ? "你的评分" : "YOUR RATINGS", age)
            if ratings.isEmpty {
                Text(skill?.rating.map { zh ? "现在 \($0) 分" + (ratedOn.map { " · " + InsightText.day($0, chinese: true) } ?? "")
                                           : "\($0) now" + (ratedOn.map { " · " + InsightText.day($0, chinese: false) } ?? "") }
                     ?? (zh ? "未评分" : "Not rated"))
                    .font(.subheadline).monospacedDigit()
            } else {
                ForEach(Array(ratings.reversed().prefix(6).enumerated()), id: \.offset) { _, item in
                    HStack {
                        Text(InsightText.day(item.date, chinese: zh)).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(item.rating)")
                    }
                    .font(.subheadline).monospacedDigit()
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("evidence.ratings")
    }

    private var dataBlock: some View {
        let signals = skill?.signals ?? []
        return VStack(alignment: .leading, spacing: 8) {
            title(zh ? "数据" : "THE DATA", signals.isEmpty ? nil : (zh ? "与全班比较" : "against the class"))
            if signals.isEmpty {
                Text(zh ? "这项技能还没有数据：图上就是你的评分。" : "No data for this skill yet: the graph draws your rating.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(signals.enumerated()), id: \.offset) { _, signal in
                VStack(alignment: .leading, spacing: 2) {
                    Text(SkillBlend.text(signal, chinese: zh, drillName: drillName))
                        .font(.subheadline).monospacedDigit()
                        .foregroundStyle(signal.counted ? Color.primary : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text([InsightText.span(signal.first, signal.last, chinese: zh),
                          signal.counted ? nil : (zh ? "样本太少，未计入" : "too few, not counted")]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("evidence.data")
    }

    private var gamesBlock: some View {
        let showsTurnovers = games.contains { $0.turnovers != nil }
        let showsMinutes = games.contains { $0.minutes != nil }
        func head(_ t: String) -> some View { InsightHeading(text: t, width: 34) }
        func num(_ v: Int?) -> some View {
            Text(v.map(String.init) ?? "—").frame(width: 34, alignment: .trailing)
                .foregroundStyle(v == nil || v == 0 ? Color.secondary : Color.primary)
        }
        return VStack(alignment: .leading, spacing: 6) {
            title(zh ? "最近的比赛" : "RECENT GAMES", zh ? "最近 \(games.count) 场" : "latest \(games.count)")
            HStack(spacing: 4) {
                InsightHeading(text: zh ? "日期" : "Date", alignment: .leading)
                if showsMinutes { head(zh ? "分钟" : "MIN") }
                head(zh ? "得分" : "PTS"); head(zh ? "篮板" : "REB"); head(zh ? "助攻" : "AST")
                head(zh ? "抢断" : "STL"); head(zh ? "盖帽" : "BLK")
                if showsTurnovers { head(zh ? "失误" : "TO") }
            }
            ForEach(games) { game in
                HStack(spacing: 4) {
                    Text(InsightText.day(game.date, chinese: zh)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsMinutes {
                        Text(game.minutes.map { String(format: "%.0f", $0) } ?? "—")
                            .frame(width: 34, alignment: .trailing).foregroundStyle(.secondary)
                    }
                    num(game.points); num(game.rebounds); num(game.assists); num(game.steals); num(game.blocks)
                    if showsTurnovers { num(game.turnovers) }
                }
                .font(.footnote).monospacedDigit()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("evidence.games")
    }
}

// MARK: - All the data

enum AthleteDataScope: String, CaseIterable, Identifiable {
    case recent, all
    var id: String { rawValue }
    func title(chinese zh: Bool) -> String {
        switch self {
        case .recent: zh ? "近期" : "Recent form"
        case .all: zh ? "全部比赛" : "All games"
        }
    }
}

/// Everything the page shows, worked out once.
struct AthleteDataModel: Equatable {
    var numbers: [AthleteDataScope: AdvancedStats.Numbers] = [:]
    var classAverage: [AthleteDataScope: [AdvancedStats.Metric: Double]] = [:]
    var pairs = AdvancedStats.StealPairs()
    var skills: [DrillAttribute: SkillBlend.Skill] = [:]
    var skillAverage: [DrillAttribute: Double] = [:]
    var evaluation: SkillsEvaluation?
    var className: String?
    var ready = false

    static func == (a: AthleteDataModel, b: AthleteDataModel) -> Bool {
        a.numbers == b.numbers && a.pairs == b.pairs && a.skills == b.skills && a.ready == b.ready
            && a.evaluation == b.evaluation && a.className == b.className
    }

    static func make(student: UUID, program: Program?, players: [Player], sessions: [SessionEvent],
                     excluding: Set<UUID> = [], now: Date = Date()) -> AthleteDataModel {
        var model = AthleteDataModel()
        let lines = GameLedger.lines(sessions: sessions, now: now, excluding: excluding)
        let members = program.map { AthleteCardFacts.blendMembers(of: $0, including: student) } ?? [student]
        for scope in AthleteDataScope.allCases {
            func numbers(_ id: UUID) -> AdvancedStats.Numbers {
                let mine = lines[id] ?? []
                return AdvancedStats.numbers(scope == .recent ? GameLedger.recent(mine, now: now) : mine)
            }
            model.numbers[scope] = numbers(student)
            model.classAverage[scope] = members.count >= SkillBlend.minimumPeers ? AdvancedStats.average(members.map(numbers)) : [:]
        }
        model.pairs = AdvancedStats.stealPairs(for: student, sessions: sessions)
        let evaluations = Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        model.evaluation = evaluations[student]
        if let program {
            let blend = SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions, now: now)
            model.skills = blend.athletes[student] ?? [:]
            model.skillAverage = blend.average
            model.className = program.name
        } else if let evaluation = evaluations[student] {
            // No class to compare with: the ratings alone.
            for axis in DrillAttribute.allCases {
                if let rating = evaluation.rating(axis) {
                    model.skills[axis] = SkillBlend.Skill(rating: rating, signals: [], evidence: nil, weight: 0,
                                                         sample: 0, value: Double(rating))
                }
            }
        }
        model.ready = true
        return model
    }
}

/// The page's content, drawn without the store so a test can render it.
struct AthleteDataBody: View {
    let model: AthleteDataModel
    @Binding var scope: AthleteDataScope
    let isChinese: Bool
    var name: (UUID) -> String = { _ in "—" }
    var drillName: (UUID) -> String? = { _ in nil }

    @State private var opened: AdvancedStats.Metric?

    private var zh: Bool { isChinese }
    private var numbers: AdvancedStats.Numbers { model.numbers[scope] ?? AdvancedStats.Numbers() }
    private var rows: [AdvancedStats.Row] {
        AdvancedStats.rows(numbers, classAverage: model.classAverage[scope] ?? [:], chinese: zh)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            scopePicker
            gameBlock
            advancedBlock
            if !model.pairs.tookFrom.isEmpty || !model.pairs.lostTo.isEmpty { pairsBlock }
            evaluationBlock
            evidenceBlock
            graphBlock
            Text(SkillBlend.notUsed(chinese: zh))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pieces

    private func heading(_ text: String, _ detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var scopePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: $scope) {
                ForEach(AthleteDataScope.allCases) { Text($0.title(chinese: zh)).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("athleteData.scope")
            Text(scope == .recent
                 ? (zh ? "近期 = 技能图读的比赛：最近 8 周，不足时取最近 10 场。" : "Recent form = the games the skill graph reads: the last 8 weeks, or the latest 10 when that is more.")
                 : (zh ? "有记录以来的每一场比赛。" : "Every game on record."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // 1. What the live screen recorded.
    private var gameBlock: some View {
        let n = numbers
        func per(_ total: Int, _ games: Int) -> String { games > 0 ? String(format: "%.1f", Double(total) / Double(games)) : "—" }
        var tiles: [(String, String)] = [
            (zh ? "场次" : "GP", "\(n.games)"),
            (zh ? "分钟" : "MIN", n.timedGames > 0 ? String(format: "%.1f", n.minutes / Double(n.timedGames)) : "—"),
            (zh ? "得分" : "PTS", per(n.points, n.games)),
            (zh ? "篮板" : "REB", per(n.rebounds, n.games)),
            (zh ? "助攻" : "AST", per(n.assists, n.games)),
            (zh ? "抢断" : "STL", per(n.steals, n.games)),
            (zh ? "盖帽" : "BLK", per(n.blocks, n.games)),
            (zh ? "失误" : "TO", per(n.turnovers, n.turnoverGames)),
            (zh ? "犯规" : "PF", per(n.fouls, n.foulGames)),
            (zh ? "命中率" : "FG%", n.attempts > 0 ? "\(Int((Double(n.made) / Double(n.attempts) * 100).rounded()))%" : "—"),
        ]
        if n.kindGames > 0 {
            tiles.insert((zh ? "前板" : "OREB", per(n.offensive, n.kindGames)), at: 4)
            tiles.insert((zh ? "后板" : "DREB", per(n.defensive, n.kindGames)), at: 5)
        }
        return VStack(alignment: .leading, spacing: 10) {
            heading(zh ? "比赛数据 · 每场" : "GAME NUMBERS · A GAME",
                    zh ? "现场记录的原始数据。“—” = 没有记录过，不是 0。" : "What the live screen recorded. A dash = never recorded, not zero.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                    VStack(spacing: 2) {
                        Text(tile.1).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(tile.1 == "—" ? Color.secondary : Color.primary)
                        Text(tile.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(EvidenceTile.fill))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.games")
    }

    // 2. The same events as rates and shares.
    private var advancedBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(zh ? "进阶数据" : "ADVANCED",
                    zh ? "同样的事件换一种读法。点一行看算法。" : "The same events read as rates and shares. Tap a row for how it is worked out.")
                .padding(.bottom, 8)
            HStack(spacing: 8) {
                InsightHeading(text: zh ? "数据" : "Number", alignment: .leading)
                InsightHeading(text: zh ? "本人" : "Athlete", width: 104)
                InsightHeading(text: zh ? "全班" : "Class", width: 52)
            }
            .padding(.bottom, 6)
            ForEach(rows) { row in
                Divider()
                Button { withAnimation(.easeInOut(duration: 0.15)) { opened = opened == row.metric ? nil : row.metric } } label: {
                    AdvancedStatLine(row: row, open: opened == row.metric, isChinese: zh)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("athleteData.metric.\(row.metric.rawValue)")
            }
            Divider()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.advanced")
    }

    // 3. The steal log, by opponent.
    private var pairsBlock: some View {
        func list(_ pairs: [(player: UUID, count: Int)]) -> String {
            pairs.prefix(4).map { "\(name($0.player)) ×\($0.count)" }.joined(separator: zh ? "、" : ", ")
        }
        return VStack(alignment: .leading, spacing: 8) {
            heading(zh ? "谁断了谁的球" : "WHO TOOK THE BALL", zh ? "来自记了对象的抢断，全部比赛。" : "From the steals that name who lost the ball, all games.")
            if !model.pairs.tookFrom.isEmpty {
                labelled(zh ? "断过" : "Took it from", list(model.pairs.tookFrom))
            }
            if !model.pairs.lostTo.isEmpty {
                labelled(zh ? "被谁断" : "Lost it to", list(model.pairs.lostTo))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.pairs")
    }

    private func labelled(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).font(.subheadline).foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
            Text(value).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }

    // 4. The coach's ratings.
    private var evaluationBlock: some View {
        let e = model.evaluation
        let count = e?.history.count ?? 0
        let detail: String? = e?.lastEvaluatedDate.map { date in
            let day = InsightText.day(date, chinese: zh)
            return zh ? "上次评估 \(day)" + (count > 1 ? " · 共 \(count) 次" : "") : "Last evaluated \(day)" + (count > 1 ? " · \(count) evaluations" : "")
        }
        return VStack(alignment: .leading, spacing: 8) {
            heading(zh ? "你的评估" : "YOUR EVALUATION", detail ?? (zh ? "还没有评估。" : "Not evaluated yet."))
            if let e, e.isEvaluated {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    ForEach(DrillAttribute.allCases, id: \.self) { axis in
                        HStack {
                            Text(axis.short(chinese: zh)).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            if let change = e.change(axis), change != 0 {
                                Text((change > 0 ? "+" : "−") + "\(abs(change))").font(.caption).foregroundStyle(.secondary)
                            }
                            Text(e.rating(axis).map(String.init) ?? "—")
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(e.rating(axis) == nil ? Color.secondary : Color.primary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(EvidenceTile.fill))
                    }
                }
                let focus = e.focus.compactMap(DrillAttribute.init(rawValue:))
                if !focus.isEmpty {
                    labelled(zh ? "练习重点" : "Focus", focus.map { $0.title(chinese: zh) }.joined(separator: zh ? "、" : ", "))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.evaluation")
    }

    // 5. Every number the graph reads, by where it comes from.
    private struct Fed: Identifiable {
        let id: Int
        let signal: SkillBlend.Signal
        var axes: [DrillAttribute]
    }

    private func fed(_ source: SkillBlend.Source) -> [Fed] {
        var order: [SkillBlend.Measure] = []
        var byMeasure: [SkillBlend.Measure: Fed] = [:]
        for axis in DrillAttribute.allCases {
            for signal in model.skills[axis]?.signals ?? [] where signal.source == source {
                if byMeasure[signal.measure] == nil {
                    order.append(signal.measure)
                    byMeasure[signal.measure] = Fed(id: order.count, signal: signal, axes: [axis])
                } else {
                    byMeasure[signal.measure]?.axes.append(axis)
                }
            }
        }
        return order.compactMap { byMeasure[$0] }
    }

    private var evidenceBlock: some View {
        let sources: [(SkillBlend.Source, String)] = [(.games, zh ? "比赛" : "Games"),
                                                      (.drills, zh ? "记录训练" : "Tracked drills"),
                                                      (.guide, zh ? "训练指南" : "The Guide")]
        return VStack(alignment: .leading, spacing: 12) {
            heading(zh ? "技能图读了什么" : "WHAT SPEAKS FOR THE GRAPH",
                    model.className.map { zh ? "每个数字都和「\($0)」的同学比较，近期数据。" : "Every number against the athletes of \($0), recent form." }
                        ?? (zh ? "没有可比较的训练班：技能图就是你的评分。" : "No class to compare with: the graph is your ratings."))
            ForEach(sources, id: \.0) { source, title in
                let list = fed(source)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if list.isEmpty {
                        Text(zh ? "还没有可以和全班比较的数据。" : "Nothing yet that can be compared with the class.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(list) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SkillBlend.text(item.signal, chinese: zh, drillName: drillName))
                                .font(.footnote).monospacedDigit()
                                .foregroundStyle(item.signal.counted ? Color.primary : Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text([(zh ? "计入：" : "Counts for ") + item.axes.map { $0.short(chinese: zh) }.joined(separator: zh ? "、" : ", "),
                                  InsightText.span(item.signal.first, item.signal.last, chinese: zh),
                                  item.signal.counted ? nil : (zh ? "样本太少，未计入" : "too few, not counted")]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.evidence")
    }

    // 6. What the graph draws.
    private var graphBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(zh ? "技能图" : "THE GRAPH",
                    zh ? "图上 =（1 − 比重）× 你的评分 + 比重 × 数据所指。预设：\(SkillBlend.Preset.current.title(chinese: true))。"
                       : "Graph = (1 − weight) × your rating + weight × where the data points. Preset: \(SkillBlend.Preset.current.title(chinese: false)).")
                .padding(.bottom, 8)
            HStack(spacing: 6) {
                InsightHeading(text: zh ? "技能" : "Skill", alignment: .leading)
                InsightHeading(text: zh ? "你" : "You", width: 34)
                InsightHeading(text: zh ? "数据" : "Data", width: 40)
                InsightHeading(text: zh ? "比重" : "Weight", width: 46)
                InsightHeading(text: zh ? "图上" : "Graph", width: 42)
                InsightHeading(text: zh ? "全班" : "Class", width: 40)
            }
            .padding(.bottom, 6)
            ForEach(DrillAttribute.allCases, id: \.self) { axis in
                let skill = model.skills[axis]
                let moved = skill.flatMap { s in s.value.flatMap { v in s.rating.map { abs(v - Double($0)) >= 0.05 } } } ?? false
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(axis.title(chinese: zh)).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(skill?.rating.map(String.init) ?? "—").frame(width: 34, alignment: .trailing)
                        Text(InsightText.one(skill?.evidence)).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                        Text((skill?.weight ?? 0) > 0 ? InsightText.percent(skill?.weight) : "—")
                            .foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
                        Text(InsightText.one(skill?.value))
                            .fontWeight(moved ? .semibold : .regular)
                            .foregroundStyle(moved ? Color.accentColor : Color.primary)
                            .frame(width: 42, alignment: .trailing)
                        Text(InsightText.one(model.skillAverage[axis])).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                    }
                    .font(.subheadline).monospacedDigit()
                    Text(SkillBlend.feeds(axis, chinese: zh))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 7)
            }
            Divider()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athleteData.graph")
    }
}

/// One advanced number: its name, the athlete's value, the class's, what it
/// stands on and — when it crossed a line — what to do. Open: how it is
/// worked out and what it shows.
struct AdvancedStatLine: View {
    let row: AdvancedStats.Row
    let open: Bool
    let isChinese: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.metric.title(chinese: isChinese))
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(row.value)
                    .font(.subheadline.weight(row.flagged ? .semibold : .regular)).monospacedDigit()
                    .foregroundStyle(row.flagged ? Color.accentColor : (row.hasValue ? Color.primary : Color.secondary))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .frame(width: 104, alignment: .trailing)
                Text(row.classValue ?? "—")
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(width: 52, alignment: .trailing)
            }
            Text(row.basis)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let read = row.read {
                Text(read)
                    .font(.caption).foregroundStyle(row.flagged ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if open {
                Text(row.metric.formula(chinese: isChinese) + " · " + row.metric.shows(chinese: isChinese))
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}


/// The tiles' fill: the iPhone's card colour; on the Mac a quiet system fill
/// that follows the window's appearance (AppTheme follows the in-app theme,
/// which the Mac does not have).
enum EvidenceTile {
    static var fill: Color {
        #if os(macOS)
        Color.secondary.opacity(0.10)
        #else
        AppTheme.cardBackground
        #endif
    }
}
