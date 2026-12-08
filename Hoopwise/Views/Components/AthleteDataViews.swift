import SwiftUI

// ALL THE DATA (8 Dec 2026, Luther: "I want every data collected in game,
// evaluation by coach and by the guide exposed"). One page an athlete, opened
// from "Why this graph", and one table a class, opened from the class's
// Insights. In the order the data flows:
//
//   1. GAME NUMBERS — what the live screen recorded, a game;
//   2. ADVANCED — the same events read as rates and shares (AdvancedStats),
//      each with the class's, what it stands on, and — where it crosses a
//      line — what to do about it;
//   3. WHO TOOK THE BALL — the steal log, by opponent;
//   4. YOUR EVALUATION — the eight ratings, since when, the change;
//   5. WHAT SPEAKS FOR THE GRAPH — every number from games, drills and the
//      Guide that the skill graph reads, and the skills it counts for;
//   6. THE GRAPH — You · Data · Weight · Graph · Class, a skill a row.
//
// Numbers before sentences; ONE accent colour marks the number that crossed a
// line; under a floor a row says what is missing, never a guess.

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

// MARK: - The athlete's page

struct AthleteDataSheet: View {
    let student: Student
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @State private var model = AthleteDataModel()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: dataManager.programs) }
    private var key: String {
        let ratings = dataManager.player(for: student.id)?.skills.axes.description ?? ""
        return "\(student.id)|\(program?.id.uuidString ?? "")|\(dataManager.sessionEvents.count)|\(ratings)|\(SkillBlend.Preset.current.rawValue)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if model.ready {
                        AthleteDataBody(model: model,
                                        scope: Binding(get: { AthleteDataScope(rawValue: scopeRaw) ?? .recent },
                                                       set: { scopeRaw = $0.rawValue }),
                                        isChinese: zh,
                                        name: { id in dataManager.students.first { $0.id == id }?.primaryDisplayName ?? "—" },
                                        drillName: { id in dataManager.drills.first { $0.id == id }?.localizedName })
                    } else {
                        ProgressView().padding(.top, 60)
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle(zh ? "\(student.primaryDisplayName) · 全部数据" : "\(student.primaryDisplayName) · All data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .task(id: key) {
                let coaches = Set(dataManager.staffCoaches.map(\.id))
                model = AthleteDataModel.make(student: student.id, program: program, players: dataManager.players,
                                              sessions: dataManager.sessionEvents, excluding: coaches)
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("athleteData.sheet")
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
                    .background(RoundedRectangle(cornerRadius: 10).fill(AppTheme.cardBackground))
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
                        .background(RoundedRectangle(cornerRadius: 10).fill(AppTheme.cardBackground))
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

// MARK: - The class's table

struct ClassDataSheet: View {
    let program: Program
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @AppStorage("classData.sort") private var sortRaw = AdvancedStats.Metric.efficiency.rawValue
    @State private var numbers: [AthleteDataScope: [UUID: AdvancedStats.Numbers]] = [:]
    @State private var ready = false
    @State private var opened: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var scope: AthleteDataScope { AthleteDataScope(rawValue: scopeRaw) ?? .recent }
    private var sort: AdvancedStats.Metric { AdvancedStats.Metric(rawValue: sortRaw) ?? .efficiency }
    private let columns = AdvancedStats.Metric.tabled
    private let cell: CGFloat = 62

    private var members: [UUID] {
        let current = numbers[scope] ?? [:]
        return program.enrolledStudentIds
            .filter { (current[$0]?.games ?? 0) > 0 }
            .sorted { a, b in
                let x = current[a]?.value(sort), y = current[b]?.value(sort)
                switch (x, y) {
                case let (x?, y?) where x != y: return x > y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.uuidString < b.uuidString
                }
            }
    }

    private func name(_ id: UUID) -> String { dataManager.students.first { $0.id == id }?.primaryDisplayName ?? "—" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("", selection: $scopeRaw) {
                        ForEach(AthleteDataScope.allCases) { Text($0.title(chinese: zh)).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 360)
                    .accessibilityIdentifier("classData.scope")
                    if !ready {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else if members.isEmpty {
                        Text(zh ? "这个训练班还没有打过比赛。" : "This class has not played a game yet.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        table
                        legend
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .filmRoomPage()
            .navigationTitle(zh ? "\(program.name) · 进阶数据" : "\(program.name) · Advanced stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .task(id: "\(program.id)|\(dataManager.sessionEvents.count)") {
                let coaches = Set(dataManager.staffCoaches.map(\.id))
                let lines = GameLedger.lines(sessions: dataManager.sessionEvents, excluding: coaches)
                var out: [AthleteDataScope: [UUID: AdvancedStats.Numbers]] = [:]
                for scope in AthleteDataScope.allCases {
                    for id in program.enrolledStudentIds {
                        let mine = lines[id] ?? []
                        out[scope, default: [:]][id] = AdvancedStats.numbers(scope == .recent ? GameLedger.recent(mine) : mine)
                    }
                }
                numbers = out
                ready = true
            }
            .sheet(item: $opened) { student in
                AthleteDataSheet(student: student).environmentObject(dataManager)
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("classData.sheet")
    }

    private var table: some View {
        let current = numbers[scope] ?? [:]
        let average = AdvancedStats.average(members.compactMap { current[$0] })
        return HStack(alignment: .top, spacing: 0) {
            // The names stay put; the numbers scroll beside them.
            VStack(alignment: .leading, spacing: 0) {
                Text(zh ? "学员" : "Athlete").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(height: 30, alignment: .leading)
                ForEach(members, id: \.self) { id in
                    Divider()
                    Button {
                        opened = dataManager.students.first { $0.id == id }
                    } label: {
                        Text(name(id)).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                            .frame(height: 36, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("classData.row")
                }
                Divider()
                Text(zh ? "全班平均" : "Class average").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(height: 36, alignment: .leading)
            }
            .frame(width: 132)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        head(zh ? "场次" : "GP", selected: false) {}
                        ForEach(columns) { metric in
                            head(metric.short(chinese: zh), selected: metric == sort) { sortRaw = metric.rawValue }
                                .accessibilityIdentifier("classData.sort.\(metric.rawValue)")
                        }
                    }
                    .frame(height: 30)
                    ForEach(members, id: \.self) { id in
                        Divider()
                        HStack(spacing: 0) {
                            value("\(current[id]?.games ?? 0)", dim: false)
                            ForEach(columns) { metric in
                                let v = current[id]?.value(metric)
                                value(v.map { AdvancedStats.text(metric, $0) } ?? "—", dim: v == nil, strong: metric == sort && v != nil)
                            }
                        }
                        .frame(height: 36)
                    }
                    Divider()
                    HStack(spacing: 0) {
                        value("", dim: true)
                        ForEach(columns) { metric in
                            value(average[metric].map { AdvancedStats.text(metric, $0) } ?? "—", dim: true)
                        }
                    }
                    .frame(height: 36)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("classData.table")
    }

    private func head(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 10, weight: selected ? .bold : .semibold))
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: cell, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func value(_ text: String, dim: Bool, strong: Bool = false) -> some View {
        Text(text).font(.subheadline.weight(strong ? .semibold : .regular)).monospacedDigit()
            .foregroundStyle(dim ? Color.secondary : Color.primary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: cell, alignment: .trailing)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(zh ? "点列名排序，点学员看全部数据。“—” = 样本还不够。" : "Tap a column to sort, an athlete for all their data. A dash = not enough of it yet.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(columns) { metric in
                Text("\(metric.short(chinese: zh)) — \(metric.title(chinese: zh)): \(metric.formula(chinese: zh))")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
