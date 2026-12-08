import SwiftUI

// WHY THIS GRAPH (5 Dec 2026, Luther, phase 3: "Why their graph is like this,
// what to work on, how they're trending … numbers before sentences, one accent
// colour, no verdict from tiny samples, tap a line to see the evidence behind
// it"). One row a skill on the athlete profile and in the Quick Peep: the
// coach's rating, the strongest evidence, the value the graph draws, how far
// that stands from the class, and the trend. A tap opens the evidence behind
// the skill — the ratings with their dates, each number with its count and
// dates, the athlete's recent games.
//
// It takes the place of the evaluation card's "from games and drills" block
// and of phase 1's before / after tool. Numbers come from Services/
// SkillBlend.swift through Services/ClassInsights.swift.

// MARK: - Shared pieces (one accent colour: the number that matters in a row)

enum InsightText {
    static func one(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "—" }
    static func signed(_ v: Double?) -> String {
        guard let v else { return "—" }
        return (v >= 0 ? "+" : "−") + String(format: "%.1f", abs(v))
    }
    static func percent(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))%" } ?? "—" }
    static func day(_ date: Date, chinese zh: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: zh ? "zh_CN" : "en_US")
        f.dateFormat = zh ? "M月d日" : "d MMM"
        return f.string(from: date)
    }
    /// "4 Nov – 2 Dec", or the one day.
    static func span(_ first: Date?, _ last: Date?, chinese zh: Bool) -> String? {
        guard let first, let last else { return nil }
        let a = day(first, chinese: zh), b = day(last, chinese: zh)
        return a == b ? a : "\(a) – \(b)"
    }
}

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

// MARK: - The card

/// "Why this graph" as a page of its own.
struct WhyThisGraphPage: View {
    let student: Student
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                WhyThisGraphCard(student: student, asPage: true)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .padding(16)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(zh ? "为什么是这张图" : "Why this graph")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "完成" : "Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// On the profile and the Quick Peep: ONE row — "Why this graph", what to
/// work on and the strongest skill — that opens the whole page (8 Dec 2026,
/// Luther, markup: "collapse all this under a single button that opens the
/// page 'Why this graph'"). The page is the same view with `asPage`.
struct WhyThisGraphCard: View {
    let student: Student
    var asPage = false
    @State private var showsPage = false
    @EnvironmentObject private var dataManager: DataManager
    @State private var why = ClassInsights.Why()
    @State private var blend = SkillBlend.ClassBlend()
    @State private var opened: DrillAttribute?
    @State private var showsAllData = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: dataManager.programs) }

    /// Worked out again when the athlete, the class, a rating or a session changes.
    private var key: String {
        let ratings = dataManager.players.first { $0.studentId == student.id }?.skills.axes.description ?? ""
        return "\(student.id)|\(program?.id.uuidString ?? "")|\(dataManager.sessionEvents.count)|\(dataManager.players.count)|\(ratings)|\(SkillBlend.Preset.current.rawValue)"
    }

    var body: some View {
        if let program {
            Group {
                if asPage { page(program) } else { row }
            }
            .task(id: key) {
                let players = dataManager.players
                let evaluations = Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
                let both = ClassInsights.blends(members: AthleteCardFacts.blendMembers(of: program, including: student.id),
                                                evaluations: evaluations, sessions: dataManager.sessionEvents)
                let pick = (evaluations[student.id]?.focus ?? []).compactMap(DrillAttribute.init(rawValue:))
                blend = both.now
                why = ClassInsights.why(student.id, pick: pick, blend: both.now, earlier: both.earlier)
            }
            .sheet(isPresented: $showsPage) {
                WhyThisGraphPage(student: student).environmentObject(dataManager)
            }
            .sheet(isPresented: $showsAllData) {
                AthleteDataSheet(student: student).environmentObject(dataManager)
            }
            .sheet(item: $opened) { axis in
                SkillEvidenceSheet(student: student, axis: axis, className: program.name,
                                   skill: blend.athletes[student.id]?[axis], classAverage: blend.average[axis])
                    .environmentObject(dataManager)
            }
        }
    }

    /// The collapsed row.
    private var row: some View {
        Button { showsPage = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(zh ? "为什么是这张图" : "Why this graph")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(rowLine)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(AppTheme.cardBackground)
            .cornerRadius(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("athlete.why")
    }

    private var rowLine: String {
        guard why.isRated else { return zh ? "还没有评估" : "Not rated yet" }
        var parts: [String] = []
        if !why.workOn.isEmpty { parts.append((zh ? "练习重点：" : "Work on ") + names(why.workOn)) }
        if let s = why.strongest { parts.append((zh ? "最强：" : "Strongest ") + s.title(chinese: zh)) }
        return parts.isEmpty ? (zh ? "每项技能和它的依据" : "Every skill and what it stands on") : parts.joined(separator: " · ")
    }

    /// The whole page.
    private func page(_ program: Program) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(program)
            if !why.isRated {
                Text(zh ? "还没有评估。数据只会移动评分，不能代替评分。" : "Not rated yet. Data moves a rating; it does not stand in for one.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                summary
                table
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground)
        .cornerRadius(16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("why.page")
    }

    private func header(_ program: Program) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(program.name)
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 8)
            // Every number behind the athlete, on one page (8 Dec 2026).
            Button { showsAllData = true } label: {
                Label(zh ? "全部数据" : "All data", systemImage: "tablecells")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
            .accessibilityIdentifier("athlete.allData")
        }
    }

    private func names(_ axes: [DrillAttribute]) -> String {
        axes.map { $0.title(chinese: zh) }.joined(separator: zh ? "、" : ", ")
    }

    /// "Work on Shooting, Ball handling · strongest Defense" — two labelled values.
    private var summary: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) { workOn; strongest; Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 8) { workOn; strongest }
        }
    }

    @ViewBuilder private var workOn: some View {
        if !why.workOn.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(why.workOnIsPick ? (zh ? "练习重点 · 你选的" : "WORK ON · YOUR PICK") : (zh ? "练习重点" : "WORK ON"))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                Text(names(why.workOn))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("why.workOn")
        }
    }

    @ViewBuilder private var strongest: some View {
        if let axis = why.strongest {
            VStack(alignment: .leading, spacing: 2) {
                Text(zh ? "最强" : "STRONGEST")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                Text(axis.title(chinese: zh)).font(.subheadline.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("why.strongest")
        }
    }

    private var table: some View {
        let shown = why.ordered
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                InsightHeading(text: zh ? "技能" : "Skill", alignment: .leading)
                InsightHeading(text: zh ? "你" : "You", width: 30)
                InsightHeading(text: zh ? "图上" : "Graph", width: 42)
                InsightHeading(text: zh ? "比全班" : "Vs class", width: 52)
                InsightHeading(text: zh ? "趋势" : "Trend", width: 36)
            }
            .padding(.bottom, 6)
            ForEach(shown) { row in
                Divider()
                Button { opened = row.axis } label: { line(row) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("why.row.\(row.axis.rawValue)")
            }
            Divider()
            HStack {
                Spacer(minLength: 8)
                Text(zh ? "点一行看依据" : "Tap a row for the evidence")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.top, 8)
        }
    }

    private func line(_ row: ClassInsights.WhyRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(row.axis.title(chinese: zh))
                    .font(.subheadline)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(row.rating.map(String.init) ?? "—")
                    .foregroundStyle(row.rating == nil ? .tertiary : .primary)
                    .frame(width: 30, alignment: .trailing)
                // The number that matters: what the graph draws, when the
                // data moved it.
                Text(InsightText.one(row.value))
                    .fontWeight(row.moved ? .semibold : .regular)
                    .foregroundStyle(row.moved ? Color.accentColor : (row.value == nil ? Color.secondary : Color.primary))
                    .frame(width: 42, alignment: .trailing)
                Text(InsightText.signed(row.versusClass))
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
                InsightTrendMark(trend: row.trend)
                    .frame(width: 36, alignment: .trailing)
            }
            .font(.subheadline).monospacedDigit()
            Text(row.lead.map { SkillBlend.text($0, chinese: zh, drillName: drillName) }
                 ?? (row.rating == nil ? (zh ? "未评分" : "not rated")
                                       : (zh ? "没有数据 · 只有你的评分" : "no data — your rating alone")))
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func drillName(_ id: UUID) -> String? {
        dataManager.drills.first { $0.id == id }?.localizedName
    }
}

// MARK: - The evidence behind one skill

struct SkillEvidenceSheet: View {
    let student: Student
    let axis: DrillAttribute
    let className: String
    let skill: SkillBlend.Skill?
    let classAverage: Double?

    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var rerating = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var evaluation: SkillsEvaluation? { dataManager.player(for: student.id)?.skills }

    var body: some View {
        NavigationStack {
            ScrollView {
                SkillEvidenceBody(axis: axis, className: className, skill: skill, classAverage: classAverage,
                                  ratings: evaluation?.series(axis) ?? [], ratedOn: evaluation?.lastEvaluatedDate,
                                  games: SkillEvidenceBody.recentGames(of: student.id, sessions: dataManager.sessionEvents),
                                  isChinese: zh, drillName: { id in dataManager.drills.first { $0.id == id }?.localizedName })
                    .padding(20)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle("\(student.primaryDisplayName) · \(axis.title(chinese: zh))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(zh ? "重新评分" : "Re-rate") { rerating = true }
                        .accessibilityIdentifier("evidence.rerate")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(isPresented: $rerating) {
                ReRateSheet(student: student).environmentObject(dataManager)
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("evidence.sheet")
    }
}

/// The evaluation card with its sliders out, for a re-rate from an insight.
struct ReRateSheet: View {
    let student: Student
    @Environment(\.dismiss) private var dismiss
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                AthleteSkillsEvaluationCard(student: student, startsEditing: true).padding(16)
            }
            .navigationTitle(student.primaryDisplayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
        }
    }
}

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
