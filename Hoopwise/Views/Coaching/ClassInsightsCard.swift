import SwiftUI

// THE CLASS PAGE'S INSIGHTS (5 Dec 2026, Luther, phase 3). Three tables, in the
// order of what he asked the analytics to do after "why each athlete's graph
// looks the way it is" (which is the athlete's own card):
//
//   1. GROUP FOCUS for the next sessions — each skill's class rating, where
//      the data puts it, how much of the recent plans trained it, the sample;
//   2. PRIVATE-SESSION CANDIDATES — who is furthest behind the class, on
//      what, with the evidence and the trend;
//   3. YOUR RATING AGAINST THE DATA — where the two disagree, with enough
//      sample behind the data.
//
// Numbers before sentences; ONE accent colour marks the number that matters
// in a row; nothing from a tiny sample (Services/ClassInsights.swift holds
// the floors); a tap on any row opens the evidence behind it.

struct ClassInsightsCard: View {
    let program: Program
    /// Inside its own sheet (opened from a session's Games tab): no card frame.
    var framed = true

    @EnvironmentObject private var dataManager: DataManager
    @State private var report = ClassInsights.Report()
    @State private var ready = false
    @State private var width: CGFloat = 0
    @State private var showsAllSkills = false
    @State private var showsAllDisagreements = false
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case evidence(Student, DrillAttribute)
        case rerate(Student)
        case skill(DrillAttribute)
        case advanced
        var id: String {
            switch self {
            case .evidence(let s, let a): "e\(s.id)\(a.rawValue)"
            case .rerate(let s): "r\(s.id)"
            case .skill(let a): "s\(a.rawValue)"
            case .advanced: "advanced"
            }
        }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var wide: Bool { width >= 560 }

    private var key: String {
        let ratings = dataManager.players.filter { program.enrolledStudentIds.contains($0.studentId) }
            .map { "\($0.studentId)\($0.skills.axes.description)" }.joined()
        return "\(program.id)|\(program.enrolledStudentIds.count)|\(dataManager.sessionEvents.count)|\(ratings.hashValue)|\(SkillBlend.Preset.current.rawValue)"
    }

    private func student(_ id: UUID) -> Student? { dataManager.students.first { $0.id == id } }
    private func name(_ id: UUID) -> String { student(id)?.primaryDisplayName ?? "—" }
    private func drillName(_ id: UUID) -> String? { dataManager.drills.first { $0.id == id }?.localizedName }

    var body: some View {
        if !SessionPrivacy.isPrivate(program), program.enrolledStudentIds.count >= SkillLevel.minimumGroup {
            VStack(alignment: .leading, spacing: 20) {
                header
                if !ready {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 8)
                } else if report.rated < SkillLevel.minimumGroup {
                    Text(zh ? "先给至少三名学员评分（每人四项技能以上），这里才能说出全班需要什么。"
                            : "Rate at least three athletes (four skills each) and this will say what the class needs.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("insights.waiting")
                } else {
                    focusBlock
                    candidatesBlock
                    disagreementBlock
                }
            }
            .padding(framed ? 16 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(framed ? AppTheme.cardBackground : Color.clear)
            .cornerRadius(framed ? 16 : 0)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("program.insights")
            .task(id: key) {
                let evaluations = Dictionary(dataManager.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
                report = ClassInsights.make(program: program, evaluations: evaluations,
                                            sessions: dataManager.sessionEvents, drills: dataManager.drills)
                ready = true
            }
            .sheet(item: $sheet) { item in
                switch item {
                case .evidence(let student, let axis):
                    SkillEvidenceSheet(student: student, axis: axis, className: program.name,
                                       skill: report.blend.athletes[student.id]?[axis], classAverage: report.blend.average[axis])
                        .environmentObject(dataManager)
                case .rerate(let student):
                    ReRateSheet(student: student).environmentObject(dataManager)
                case .skill(let axis):
                    ClassSkillSheet(program: program, axis: axis, report: report).environmentObject(dataManager)
                case .advanced:
                    ClassDataSheet(program: program).environmentObject(dataManager)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Label {
                Text(zh ? "洞察" : "INSIGHTS").font(.caption.weight(.bold))
            } icon: {
                Image(systemName: "chart.bar.doc.horizontal").font(.caption).foregroundStyle(Color.accentColor)
            }
            // The class's advanced stats, a player a row (8 Dec 2026).
            Button { sheet = .advanced } label: {
                Label(zh ? "进阶数据" : "Advanced stats", systemImage: "tablecells")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
            .accessibilityIdentifier("insights.advanced")
            Spacer()
            if ready {
                Text(zh ? "\(report.rated)/\(report.members) 人已评分 · 最近 8 周 · \(SkillBlend.Preset.current.title(chinese: true))"
                        : "\(report.rated) of \(report.members) rated · last 8 weeks · \(SkillBlend.Preset.current.title(chinese: false))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func blockTitle(_ title: String, _ detail: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func more(_ text: String, id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: 1 — Group focus

    private var focusBlock: some View {
        let rows = showsAllSkills ? report.focus : Array(report.focus.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            blockTitle(zh ? "接下来几节课的全班重点" : "Group focus for the next sessions",
                       zh ? "评分 · 比赛 · 训练 · 计划时间" : "ratings · games · drills · plan time")
                .padding(.bottom, 8)
            HStack(spacing: 8) {
                InsightHeading(text: zh ? "技能" : "Skill", alignment: .leading)
                InsightHeading(text: zh ? "评分" : "Rated", width: 40)
                if wide { InsightHeading(text: zh ? "数据与评分" : "Data against rating", width: 150, alignment: .leading) }
                else { InsightHeading(text: zh ? "数据" : "Data", width: 40) }
                InsightHeading(text: zh ? "练了" : "Trained", width: 50)
                if wide { InsightHeading(text: zh ? "样本" : "Sample", width: 92) }
            }
            .padding(.bottom, 6)
            ForEach(rows) { row in
                Divider()
                Button { sheet = .skill(row.axis) } label: { focusLine(row) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("insights.focus.\(row.axis.rawValue)")
            }
            Divider()
            if report.focus.count > 3 {
                more(showsAllSkills ? (zh ? "收起" : "Show fewer")
                                    : (zh ? "另外 \(report.focus.count - 3) 项技能" : "\(report.focus.count - 3) more skills"),
                     id: "insights.focus.more") { withAnimation(.easeInOut(duration: 0.2)) { showsAllSkills.toggle() } }
            }
            if !report.focus.contains(where: \.isFocus) {
                Text(zh ? "没有哪项明显落后：全班各项技能相当。" : "No skill stands out: the class is level across its skills.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 2)
            }
            if report.plannedSessions == 0 {
                Text(zh ? "最近 8 周没有带计划的课：「练了」一栏为空。" : "No planned sessions in the last 8 weeks: nothing under Trained.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 2)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.focus")
    }

    private func focusLine(_ row: ClassInsights.FocusRow) -> some View {
        HStack(spacing: 8) {
            // The number that matters here is WHICH skill: the focus is named
            // in the accent colour.
            Text(row.axis.title(chinese: zh))
                .fontWeight(row.isFocus ? .semibold : .regular)
                .foregroundStyle(row.isFocus ? Color.accentColor : Color.primary)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(InsightText.one(row.rated)).frame(width: 40, alignment: .trailing)
            if wide {
                RatingDataBar(rated: row.rated, data: row.data).frame(width: 150, height: 14)
            } else {
                Text(InsightText.one(row.data)).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            }
            Text(InsightText.percent(row.trained)).foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
            if wide {
                Text(row.sample.text(chinese: zh)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(width: 92, alignment: .trailing)
            }
        }
        .font(.subheadline).monospacedDigit()
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: 2 — Private-session candidates

    private var candidatesBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            blockTitle(zh ? "适合上私教课的学员" : "Private session candidates",
                       zh ? "落后全班 1.5 分以上 · 数据一致 · 出勤 75% 以上" : "1.5 behind the class · data agrees · attends 75%+")
                .padding(.bottom, 8)
            if report.candidates.isEmpty {
                Text(zh ? "没有人落后全班 1.5 分并有数据支持。" : "Nobody is 1.5 points behind the class with data to back it.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("insights.candidates.none")
            } else {
                HStack(spacing: 8) {
                    InsightHeading(text: zh ? "学员" : "Athlete", alignment: .leading)
                    if wide { InsightHeading(text: zh ? "重点" : "Focus", width: 150, alignment: .leading) }
                    InsightHeading(text: zh ? "差距" : "Gap", width: 44)
                    InsightHeading(text: zh ? "趋势" : "Trend", width: 40)
                }
                .padding(.bottom, 6)
                ForEach(report.candidates) { c in
                    Divider()
                    Button {
                        if let s = student(c.studentId), let axis = c.focus.first { sheet = .evidence(s, axis) }
                    } label: { candidateLine(c) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("insights.candidate")
                }
                Divider()
            }
            if !report.absentees.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(zh ? "落后，但先要出勤" : "BEHIND, AND MISSING SESSIONS")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    ForEach(report.absentees) { a in
                        Text("\(name(a.studentId)) · \(zh ? "出勤" : "attends") \(InsightText.percent(a.attendance)) · \(a.axis.title(chinese: zh)) \(InsightText.signed(a.gap))")
                            .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 10)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("insights.absentees")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.candidates")
    }

    private func candidateLine(_ c: ClassInsights.Candidate) -> some View {
        let focus = c.focus.map { $0.title(chinese: zh) }.joined(separator: zh ? "、" : ", ")
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(name(c.studentId)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if wide {
                    Text(focus).lineLimit(1).minimumScaleFactor(0.8).frame(width: 150, alignment: .leading)
                }
                Text(InsightText.signed(c.gap))
                    .fontWeight(.semibold).foregroundStyle(Color.accentColor)
                    .frame(width: 44, alignment: .trailing)
                InsightTrendMark(trend: c.trend).frame(width: 40, alignment: .trailing)
            }
            .font(.subheadline).monospacedDigit()
            Text(([wide ? nil : focus] + [c.evidence.map { SkillBlend.text($0, chinese: zh, drillName: drillName) }])
                .compactMap { $0 }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: 3 — Your rating against the data

    private var disagreementBlock: some View {
        let rows = showsAllDisagreements ? report.disagreements : Array(report.disagreements.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            blockTitle(zh ? "你的评分与数据" : "Your rating against the data",
                       zh ? "数据背后至少 8 场比赛或 30 次投篮" : "8 games or 30 shots behind the data")
                .padding(.bottom, 8)
            if report.disagreements.isEmpty {
                Text(zh ? "在有足够数据的地方，你的评分和数据相差不到 1.5 分。"
                        : "Where there is enough data, your ratings are within 1.5 points of it.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("insights.disagreements.none")
            } else {
                HStack(spacing: 8) {
                    InsightHeading(text: zh ? "学员" : "Athlete", alignment: .leading)
                    if wide { InsightHeading(text: zh ? "技能" : "Skill", width: 110, alignment: .leading) }
                    InsightHeading(text: zh ? "你" : "You", width: 30)
                    InsightHeading(text: zh ? "数据" : "Data", width: 40)
                    if wide { InsightHeading(text: zh ? "样本" : "Sample", width: 92) }
                    Color.clear.frame(width: 64, height: 1)
                }
                .padding(.bottom, 6)
                ForEach(rows) { d in
                    Divider()
                    disagreementLine(d)
                }
                Divider()
                if report.disagreements.count > 5 {
                    more(showsAllDisagreements ? (zh ? "收起" : "Show fewer")
                                               : (zh ? "另外 \(report.disagreements.count - 5) 条" : "\(report.disagreements.count - 5) more"),
                         id: "insights.disagreements.more") {
                        withAnimation(.easeInOut(duration: 0.2)) { showsAllDisagreements.toggle() }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.disagreements")
    }

    private func disagreementLine(_ d: ClassInsights.Disagreement) -> some View {
        // A rating grows stale: its age is said once it is eight weeks old.
        let weeks = d.ratedOn.map { Int(Date().timeIntervalSince($0) / (7 * 86_400)) }
        let age: String? = weeks.flatMap { $0 >= 8 ? (zh ? "\($0) 周前评的" : "rated \($0) w ago") : nil }
        let under = [wide ? nil : d.axis.title(chinese: zh), wide ? nil : d.sample.text(chinese: zh), age]
            .compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 8) {
            Button {
                if let s = student(d.studentId) { sheet = .evidence(s, d.axis) }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(d.studentId)).lineLimit(1).minimumScaleFactor(0.8)
                        if !under.isEmpty { Text(under).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if wide { Text(d.axis.title(chinese: zh)).lineLimit(1).minimumScaleFactor(0.8).frame(width: 110, alignment: .leading) }
                    Text("\(d.rating)").frame(width: 30, alignment: .trailing)
                    Text(InsightText.one(d.data))
                        .fontWeight(.semibold).foregroundStyle(Color.accentColor)
                        .frame(width: 40, alignment: .trailing)
                    if wide {
                        Text(d.sample.text(chinese: zh)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8).frame(width: 92, alignment: .trailing)
                    }
                }
                .font(.subheadline).monospacedDigit()
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("insights.disagreement")
            Button {
                if let s = student(d.studentId) { sheet = .rerate(s) }
            } label: {
                Text(zh ? "重评" : "Re-rate")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.45), lineWidth: 0.75))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .frame(width: 64, alignment: .trailing)
            .accessibilityIdentifier("insights.rerate")
        }
        .padding(.vertical, 9)
    }
}

/// The class's rating as a grey fill on a 1…10 track, and where the data
/// puts the skill as an accent tick.
struct RatingDataBar: View {
    let rated: Double?
    let data: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18)).frame(height: 6)
                if let rated {
                    Capsule().fill(Color.secondary.opacity(0.75))
                        .frame(width: max(3, geo.size.width * rated / 10), height: 6)
                }
                if let data {
                    RoundedRectangle(cornerRadius: 1).fill(Color.accentColor)
                        .frame(width: 3, height: 14)
                        .offset(x: min(geo.size.width - 3, max(0, geo.size.width * data / 10 - 1.5)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .accessibilityHidden(true)
    }
}

/// One skill across the class: every athlete's rating, what the data points
/// at, the value the graph draws and its distance from the class.
struct ClassSkillSheet: View {
    let program: Program
    let axis: DrillAttribute
    let report: ClassInsights.Report

    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var rows: [(student: Student, skill: SkillBlend.Skill?)] {
        program.enrolledStudentIds.compactMap { id in dataManager.students.first { $0.id == id } }
            .map { ($0, report.blend.athletes[$0.id]?[axis]) }
            .sorted { a, b in
                switch (a.skill?.value, b.skill?.value) {
                case let (x?, y?): return x != y ? x < y : a.student.id.uuidString < b.student.id.uuidString
                case (.some, nil): return true
                default: return false
                }
            }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        InsightHeading(text: zh ? "学员" : "Athlete", alignment: .leading)
                        InsightHeading(text: zh ? "你" : "You", width: 34)
                        InsightHeading(text: zh ? "数据" : "Data", width: 44)
                        InsightHeading(text: zh ? "图上" : "Graph", width: 46)
                        InsightHeading(text: zh ? "比全班" : "Vs class", width: 56)
                    }
                    .padding(.bottom, 6)
                    ForEach(rows, id: \.student.id) { row in
                        Divider()
                        NavigationLink {
                            ScrollView {
                                SkillEvidenceBody(axis: axis, className: program.name, skill: row.skill,
                                                  classAverage: report.blend.average[axis],
                                                  ratings: dataManager.player(for: row.student.id)?.skills.series(axis) ?? [],
                                                  ratedOn: dataManager.player(for: row.student.id)?.skills.lastEvaluatedDate,
                                                  games: SkillEvidenceBody.recentGames(of: row.student.id, sessions: dataManager.sessionEvents),
                                                  isChinese: zh, drillName: { id in dataManager.drills.first { $0.id == id }?.localizedName })
                                    .padding(20).frame(maxWidth: 720).frame(maxWidth: .infinity)
                            }
                            .filmRoomPage()
                            .navigationTitle(row.student.primaryDisplayName)
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            let moved = row.skill.flatMap { s in s.value.flatMap { v in s.rating.map { abs(v - Double($0)) >= 0.05 } } } ?? false
                            HStack(spacing: 8) {
                                Text(row.student.primaryDisplayName).lineLimit(1).minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(row.skill?.rating.map(String.init) ?? "—").frame(width: 34, alignment: .trailing)
                                Text(InsightText.one(row.skill?.evidence)).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                                Text(InsightText.one(row.skill?.value))
                                    .fontWeight(moved ? .semibold : .regular)
                                    .foregroundStyle(moved ? Color.accentColor : Color.primary)
                                    .frame(width: 46, alignment: .trailing)
                                Text(InsightText.signed(row.skill?.value.flatMap { v in report.blend.average[axis].map { v - $0 } }))
                                    .foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                            }
                            .font(.subheadline).monospacedDigit()
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("insights.skill.athlete")
                    }
                    Divider()
                    Text(zh ? "全班平均 \(InsightText.one(report.blend.average[axis])) · 从低到高 · 点一行看依据"
                            : "Class average \(InsightText.one(report.blend.average[axis])) · lowest first · tap a row for the evidence")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top, 10)
                }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle("\(axis.title(chinese: zh)) · \(program.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("insights.skill.sheet")
    }
}

/// The class's insights in a sheet of their own (a session's Games tab links here).
struct ClassInsightsSheet: View {
    let program: Program
    @Environment(\.dismiss) private var dismiss
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                ClassInsightsCard(program: program, framed: false)
                    .padding(20)
                    .frame(maxWidth: 860)
                    .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle(program.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
    }
}
