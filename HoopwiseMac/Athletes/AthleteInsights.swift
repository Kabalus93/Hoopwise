import SwiftUI
import Charts

// The card's reading sections (SPEC.md §4.5; LEDGER ATH-009, 015–021):
// Why this graph (the blended skills against the class, the strongest
// evidence a skill), Shooting (the ten-zone map + 3PT · 2PT · FT session by
// session), Tracked drills (standings among the same grade), Guide ratings,
// Team workout, and the level path sheet. All read the shared readers the
// iPhone reads; nothing here writes.

// MARK: - Why this graph

struct AthleteWhySection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @State private var why = ClassInsights.Why()
    @State private var blend = SkillBlend.ClassBlend()
    @State private var className = ""
    @State private var opened: DrillAttribute?
    @State private var allData = false
    @State private var debugClassTable = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: data.programs) }

    private var key: String {
        let ratings = data.player(for: student.id)?.skills.axes.description ?? ""
        return "\(student.id)|\(program?.id.uuidString ?? "")|\(data.sessionEvents.count)|\(data.players.count)|\(ratings)|\(SkillBlend.Preset.current.rawValue)"
    }

    var body: some View {
        if program != nil {
            CardSection(title: tr("Why This Graph", "图表说明"), id: "athlete.why") {
                HStack(spacing: 10) {
                    Text(tr("Against \(className) · \(SkillBlend.Preset.current.title(chinese: zh))",
                            "对比\(className) · \(SkillBlend.Preset.current.title(chinese: zh))"))
                        .font(.callout).foregroundStyle(.secondary)
                    Button { allData = true } label: { Label(tr("All Data…", "全部数据…"), systemImage: "tablecells") }
                        .controlSize(.small)
                        .help(tr("Every number behind this athlete on one page", "这名学员的全部数据"))
                        .accessibilityIdentifier("athlete.allData")
                }
            } content: {
                if !why.isRated {
                    Text(tr("Rate the skills first — the graph starts from your ratings.", "先为技能评分——图表从你的评分开始。"))
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 24) {
                        if !why.workOn.isEmpty {
                            labelled(why.workOnIsPick ? tr("Work on (your pick)", "练习重点（你选的）") : tr("Work on", "练习重点"),
                                     why.workOn.map { $0.title(chinese: zh) }.joined(separator: ", "), .orange)
                        }
                        if let s = why.strongest { labelled(tr("Strongest", "最强"), s.title(chinese: zh), .accentColor) }
                    }
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                        GridRow {
                            Text(tr("Skill", "技能"))
                            Text(tr("You", "评分")).gridColumnAlignment(.trailing)
                            Text(tr("Graph", "图表")).gridColumnAlignment(.trailing)
                            Text(tr("Vs class", "对比全班")).gridColumnAlignment(.trailing)
                            Text(tr("Trend", "趋势"))
                            Text(tr("What speaks for it", "依据"))
                            Text("")
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Divider().gridCellUnsizedAxes(.horizontal)
                        ForEach(why.ordered) { row in
                            GridRow(alignment: .firstTextBaseline) {
                                Text(row.axis.title(chinese: zh)).lineLimit(1)
                                Text(row.rating.map(String.init) ?? "—").foregroundStyle(row.rating == nil ? .tertiary : .primary)
                                Text(InsightText.one(row.value))
                                    .fontWeight(row.moved ? .semibold : .regular)
                                    .foregroundStyle(row.moved ? Color.accentColor : .primary)
                                Text(InsightText.signed(row.versusClass)).foregroundStyle(.secondary)
                                trend(row.trend)
                                Text(row.lead.map { SkillBlend.text($0, chinese: zh, drillName: drillName) }
                                     ?? (row.rating == nil ? tr("not rated", "未评分") : tr("no data — your rating alone", "没有数据 · 只有你的评分")))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                Button { opened = row.axis } label: { Image(systemName: "info.circle") }
                                    .buttonStyle(.borderless)
                                    .help(tr("The evidence behind \(row.axis.title(chinese: zh))", "\(row.axis.title(chinese: zh))的依据"))
                                    .accessibilityIdentifier("why.row.\(row.axis.rawValue)")
                            }
                            .monospacedDigit()
                        }
                    }
                }
            }
            .task(id: key) { compute() }
            #if DEBUG
            // HOOPWISE_MAC_ATHLETE_SHEET=alldata|evidence|classdata (screenshots).
            .task {
                try? await Task.sleep(for: .seconds(1.5))
                switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_ATHLETE_SHEET"] {
                case "alldata": allData = true
                case "evidence": opened = .shooting
                case "classdata": debugClassTable = true
                default: break
                }
            }
            .sheet(isPresented: $debugClassTable) { if let program { ClassAdvancedStatsSheet(program: program) } }
            #endif
            .sheet(isPresented: $allData) { AthleteDataMacSheet(student: student) }
            .sheet(item: $opened) { axis in
                SkillEvidenceMacSheet(student: student, axis: axis, className: className,
                                      skill: blend.athletes[student.id]?[axis], classAverage: blend.average[axis])
            }
        }
    }

    private func compute() {
        guard let program else { return }
        className = program.name
        let evaluations = Dictionary(data.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        let both = ClassInsights.blends(members: AthleteCardFacts.blendMembers(of: program, including: student.id),
                                        evaluations: evaluations, sessions: data.sessionEvents)
        let pick = (evaluations[student.id]?.focus ?? []).compactMap(DrillAttribute.init(rawValue:))
        blend = both.now
        why = ClassInsights.why(student.id, pick: pick, blend: both.now, earlier: both.earlier)
    }

    private func drillName(_ id: UUID) -> String? { data.drills.first { $0.id == id }?.localizedName }

    private func labelled(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.headline).foregroundStyle(tint)
        }
    }

    private func trend(_ t: ClassInsights.Trend?) -> some View {
        let symbol: String = switch t {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .flat: "arrow.right"
        case nil: "minus"
        }
        return Image(systemName: symbol).foregroundStyle(.secondary).font(.caption)
            .accessibilityLabel(t?.rawValue ?? "")
    }
}

// MARK: - Shooting

struct AthleteShootingSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @AppStorage("mac.shotChart.colour") private var colourRaw = ShotChartColour.bands.rawValue

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let zones = ShootingHistory.zoneMap(for: student.id, sessions: data.sessionEvents)
        let ft = ShootingHistory.freeThrows(for: student.id, sessions: data.sessionEvents)
        let trend = ShootingHistory.trend(for: student.id, sessions: data.sessionEvents)
        let any = zones.contains { ($0?.attempted ?? 0) > 0 } || (ft?.attempted ?? 0) > 0
        if any {
            CardSection(title: tr("Shooting", "投篮"), id: "athlete.shooting") {
                Picker("", selection: $colourRaw) {
                    ForEach(ShotChartColour.allCases, id: \.rawValue) { Text($0.title(chinese: zh)).tag($0.rawValue) }
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                .accessibilityIdentifier("shotChart.colour")
            } content: {
                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 6) {
                        ShotChart(zones: zones, freeThrows: ft, colour: ShotChartColour(rawValue: colourRaw) ?? .bands)
                            .frame(maxWidth: 380)
                        if colourRaw == ShotChartColour.bands.rawValue { MacShotChartLegend() }
                    }
                    if trend.count >= 2 { trendChart(trend) }
                }
            }
        }
    }

    private func trendChart(_ points: [ShootingHistory.SessionShooting]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                figure("3PT", points.compactMap(\.threes))
                figure("2PT", points.compactMap(\.twos))
                figure("FT", points.compactMap(\.freeThrows))
            }
            Chart {
                ForEach(points, id: \.sessionId) { p in
                    if let v = p.threes, v.attempted > 0 { LineMark(x: .value("Day", p.date), y: .value("%", v.share * 100)).foregroundStyle(by: .value("Kind", "3PT")) }
                    if let v = p.twos, v.attempted > 0 { LineMark(x: .value("Day", p.date), y: .value("%", v.share * 100)).foregroundStyle(by: .value("Kind", "2PT")) }
                    if let v = p.freeThrows, v.attempted > 0 { LineMark(x: .value("Day", p.date), y: .value("%", v.share * 100)).foregroundStyle(by: .value("Kind", "FT")) }
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis { AxisMarks(values: [0, 50, 100]) { v in AxisGridLine(); AxisValueLabel { Text("\(v.as(Int.self) ?? 0)%") } } }
            .frame(minWidth: 220, maxWidth: .infinity, minHeight: 160)
            .accessibilityIdentifier("athlete.shootingTrend")
        }
    }

    /// Every shot so far, and the latest session against all before it.
    private func figure(_ title: String, _ values: [ShotZoneValue]) -> some View {
        let all = values.reduce(ShotZoneValue(made: 0, attempted: 0)) { ShotZoneValue(made: $0.made + $1.made, attempted: $0.attempted + $1.attempted) }
        let before = values.dropLast().reduce(ShotZoneValue(made: 0, attempted: 0)) { ShotZoneValue(made: $0.made + $1.made, attempted: $0.attempted + $1.attempted) }
        let last = values.last
        let up: Bool? = (last.map { $0.attempted > 0 } ?? false) && before.attempted > 0 ? (last!.share >= before.share) : nil
        return VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 3) {
                Text(all.attempted > 0 ? "\(Int((all.share * 100).rounded()))%" : "—").font(.mac(.title2)).monospacedDigit()
                if let up { Image(systemName: up ? "arrow.up" : "arrow.down").font(.caption).foregroundStyle(.secondary) }
            }
            Text(all.attempted > 0 ? "\(Int(all.made))/\(Int(all.attempted))" : " ").font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

// MARK: - Tracked drills

struct AthleteTrackedSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let grade = student.currentSchoolGrade()
        let peers = grade == nil ? [] : data.students.filter { $0.currentSchoolGrade() == grade }.map(\.id)
        let standings = CustomTrackHistory.standings(for: student.id, peers: peers, drills: data.drills, sessions: data.sessionEvents)
        if !standings.isEmpty {
            CardSection(title: tr("Tracked Drills", "记录型练习"), id: "athlete.tracked") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(standings, id: \.self) { s in
                        Text(CustomTrackHistory.text(s, chinese: zh)).font(.callout)
                    }
                }
            }
        }
    }
}

// MARK: - Guide ratings

struct AthleteGuideRatingsSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let rows = GuideRatings.latest(of: student.id, sessions: data.sessionEvents)
        if !rows.isEmpty {
            CardSection(title: tr("Guide Ratings", "训练指南评价"), id: "athlete.guideRatings") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(rows, id: \.rung) { row in
                        if let latest = row.entries.first {
                            HStack(spacing: 10) {
                                Text(label(row.rung, pathway: latest.pathway)).lineLimit(1)
                                Spacer()
                                HStack(spacing: 3) {
                                    ForEach(Array(row.entries.prefix(6).reversed().enumerated()), id: \.offset) { _, e in
                                        Circle().fill(colour(e.value)).frame(width: 7, height: 7)
                                    }
                                }
                                Text(latest.value.title(chinese: zh)).foregroundStyle(colour(latest.value)).frame(width: 110, alignment: .trailing)
                                Text(latest.date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                                    .foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                            }
                        }
                    }
                    Text(tr("The coach's word from the Block 3 game. No pass mark.", "第三部分比赛中的教练观察，没有及格线。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func label(_ rung: GuideRung, pathway: String) -> String {
        Guide.shared.rungLabel(rung, age: String(pathway.split(separator: "-").first ?? ""), chinese: zh)
    }

    private func colour(_ v: GuideRatingValue) -> Color {
        switch v {
        case .notYet: .orange
        case .sometimes: .blue
        case .mostOfTheTime: .green
        }
    }
}

// MARK: - Team workout

struct AthleteTeamWorkoutSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    var body: some View {
        let teams = data.teams.filter { !$0.playbook.workout(for: student.id).isEmpty }
        if !teams.isEmpty {
            CardSection(title: tr("Team Workout", "球队个人训练"), id: "athlete.teamWorkout") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(teams) { team in
                        let items = team.playbook.workout(for: student.id)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Circle().fill(Color(hex: team.colorHex)).frame(width: 10, height: 10)
                                Text(team.name).font(.headline)
                                Text(team.playbook.roles(of: student.id).joined(separator: ", ")).foregroundStyle(.secondary)
                            }
                            ForEach(items) { item in
                                HStack {
                                    Text(data.drills.first { $0.id == item.drillId }?.localizedName ?? tr("A drill no longer in the library", "已不在库中的练习"))
                                    Spacer()
                                    Text(item.sources.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                                }
                                .font(.callout)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - The level path

/// Where the athlete stands in the class and what moves them up (LEDGER
/// ATH-002's level path): the skill average against the class's, the bands,
/// how far to the next level. Level names are for the coach.
struct LevelPathSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let program = data.levelProgram(for: studentId)
            let standing = program.flatMap { data.levelStanding(for: studentId, in: $0) }
            VStack(alignment: .leading, spacing: 16) {
                if let program, let standing {
                    HStack(spacing: 10) {
                        Circle().fill(Color(hex: standing.tier.hex)).frame(width: 14, height: 14)
                        Text(standing.tier.title(chinese: zh)).font(.mac(.title))
                        Spacer()
                        Text(tr("\(program.name) · \(standing.ranked) ranked", "\(program.name) · \(standing.ranked) 人有水平"))
                            .foregroundStyle(.secondary)
                    }
                    bands(standing)
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                        GridRow {
                            Text(tr("Skill average", "技能平均")).foregroundStyle(.secondary)
                            Text(InsightText.one(standing.value) + tr("  ·  class \(InsightText.one(standing.groupValue))", "  ·  全班 \(InsightText.one(standing.groupValue))"))
                        }
                        if let rating = standing.rating {
                            GridRow {
                                Text(tr("Your ratings alone", "只看你的评分")).foregroundStyle(.secondary)
                                Text(InsightText.one(rating))
                            }
                        }
                        GridRow {
                            Text(tr("From the class average", "与全班平均相差")).foregroundStyle(.secondary)
                            Text(InsightText.signed(standing.delta))
                        }
                    }
                    .monospacedDigit()
                    if let next = standing.next {
                        Text(standing.needed.map {
                            tr("To reach \(next.title(chinese: zh)): about \(InsightText.one($0)) more on the skill average (\(InsightText.one(standing.gap)) to go).",
                               "要达到“\(next.title(chinese: zh))”：技能平均大约再提高 \(InsightText.one($0))（还差 \(InsightText.one(standing.gap))）。")
                        } ?? tr("\(next.title(chinese: zh)) is \(InsightText.one(standing.gap)) away.", "离“\(next.title(chinese: zh))”还差 \(InsightText.one(standing.gap))。"))
                    } else {
                        Text(tr("At the top of the class.", "在班里最高的水平。"))
                    }
                    if let cushion = standing.cushion {
                        Text(tr("\(InsightText.one(cushion)) above the level below.", "比下一级高 \(InsightText.one(cushion))。")).foregroundStyle(.secondary)
                    }
                    Text(tr("Level names are for you — tell the athlete the numbers.", "水平名称只给教练看——和学员说具体的数字。"))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(tr("No level yet", "暂无水平")).font(.mac(.title))
                    Text(tr("A level needs four rated skills, and three athletes of the class with ratings.",
                            "需要评估至少四项技能，并且班里至少三名学员有评分。"))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            Spacer(minLength: 0)
            Divider()
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(14)
        }
        .frame(width: 480, height: 400)
        .accessibilityIdentifier("level.sheet")
    }

    /// The five bands, worst to best, with where they stand on them.
    private func bands(_ s: SkillLevel.Standing) -> some View {
        let tiers = SkillTier.allCases.reversed()
        let lo = -2.5, hi = 2.5
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    ForEach(Array(tiers), id: \.rawValue) { t in
                        Rectangle().fill(Color(hex: t.hex).opacity(t == s.tier ? 0.95 : 0.35))
                    }
                }
                .clipShape(Capsule())
                let x = geo.size.width * CGFloat((min(max(s.delta, lo), hi) - lo) / (hi - lo))
                Circle().fill(.white).overlay(Circle().stroke(Color.primary, lineWidth: 2))
                    .frame(width: 14, height: 14).offset(x: x - 7)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}
