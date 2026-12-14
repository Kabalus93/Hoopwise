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

// InsightTrendMark, InsightHeading and SkillEvidenceBody live in
// Shared/Design/EvidenceBodies.swift (the Mac draws the same pages).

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
