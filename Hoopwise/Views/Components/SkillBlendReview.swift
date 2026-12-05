import SwiftUI

// BEFORE / AFTER (5 Dec 2026, Luther, phase 1 of the evidence model: "show me
// before/after graphs"). The card's graph as it was — the coach's ratings
// against the class's average rating — beside the graph as it is now: the
// blended values (Services/SkillBlend.swift) against the class's average of
// them. Under the two, each skill: the rating, what the data points at, how
// much of the value the data is, the value drawn, and the evidence behind it.
//
// A REVIEW TOOL for this phase, opened from the athlete profile under the
// card. The athlete page's "Why this graph" (phase 3) takes its place.

struct SkillBlendReview {
    let studentId: UUID
    let className: String
    let members: [UUID]
    /// 0…1 for the octagon: the athlete, and the class ring where there is one.
    let before: [DrillAttribute: Double]
    let beforeHasClass: Bool
    let after: [DrillAttribute: Double]
    let afterHasClass: Bool
    let skills: [DrillAttribute: SkillBlend.Skill]

    /// The card's own drawing rule: the class's average is the middle ring,
    /// the athlete by their distance from it, the edge `reach` points away.
    static func shape(values: [DrillAttribute: Double], average: [DrillAttribute: Double],
                      widest: Double) -> (shape: [DrillAttribute: Double], againstClass: Bool) {
        guard !values.isEmpty, !average.isEmpty, values.keys.allSatisfy({ average[$0] != nil }) else {
            return (values.mapValues { $0 / 10 }, false)
        }
        let reach = min(AthleteCardFacts.spreadRange.upperBound, max(AthleteCardFacts.spreadRange.lowerBound, widest))
        var out: [DrillAttribute: Double] = [:]
        for (axis, value) in values {
            out[axis] = min(1, max(0.04, 0.5 + 0.5 * (value - (average[axis] ?? value)) / reach))
        }
        return (out, true)
    }

    static func make(student: Student, program: Program, players: [Player], sessions: [SessionEvent],
                     now: Date = Date()) -> SkillBlendReview {
        let members = AthleteCardFacts.blendMembers(of: program, including: student.id)
        let evaluations = Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        let blend = SkillBlend.make(members: members, evaluations: evaluations, sessions: sessions, now: now)

        // Before: the ratings alone, as the card drew them until now.
        var ratings: [DrillAttribute: Double] = [:], average: [DrillAttribute: Double] = [:]
        var widest = 0.0
        for axis in DrillAttribute.allCases {
            if let r = evaluations[student.id]?.rating(axis) { ratings[axis] = Double(r) }
            let all = members.compactMap { evaluations[$0]?.rating(axis) }.map(Double.init)
            guard all.count >= 2 else { continue }
            let mean = all.reduce(0, +) / Double(all.count)
            average[axis] = mean
            for r in all { widest = max(widest, abs(r - mean)) }
        }
        let before = shape(values: ratings, average: average, widest: widest)
        let after = shape(values: blend.values(student.id), average: blend.average, widest: blend.widest)
        return SkillBlendReview(studentId: student.id, className: program.name, members: members,
                                before: before.shape, beforeHasClass: before.againstClass,
                                after: after.shape, afterHasClass: after.againstClass,
                                skills: blend.athletes[student.id] ?? [:])
    }
}

/// The button under the card on the athlete profile.
struct SkillBlendReviewButton: View {
    let student: Student
    @EnvironmentObject private var dataManager: DataManager
    @State private var showing = false

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { SkillBlendReviewSheet.program(of: student, in: dataManager.programs) }

    var body: some View {
        if program != nil {
            Button { showing = true } label: {
                Label(isChinese ? "技能图：之前 / 现在" : "Graph: before / after", systemImage: "square.split.2x1")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .filmGlass(.regular, in: .capsule)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("athlete.blendReview")
            .sheet(isPresented: $showing) {
                SkillBlendReviewSheet(student: student).environmentObject(dataManager)
            }
        }
    }
}

struct SkillBlendReviewSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var student: Student
    @State private var review: SkillBlendReview?

    init(student: Student) { _student = State(initialValue: student) }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// The class the card compares the athlete with (as AthleteCardFacts picks
    /// it); nil for a private client.
    static func program(of student: Student, in programs: [Program]) -> Program? {
        let program = student.programId.flatMap { id in programs.first { $0.id == id } }
            ?? programs.first { $0.enrolledStudentIds.contains(student.id) }
        guard let program, program.programType != .privateSessions else { return nil }
        return program
    }

    private var classMates: [Student] {
        guard let review else { return [] }
        return review.members.compactMap { id in dataManager.students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let review {
                        SkillBlendReviewBody(review: review, isChinese: isChinese, drillName: drillName)
                    } else {
                        Text(isChinese ? "没有可比较的训练班。" : "No class to compare with.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(student.primaryDisplayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(classMates) { mate in
                            Button(mate.primaryDisplayName) { student = mate }
                        }
                    } label: {
                        Label(review?.className ?? "", systemImage: "person.2")
                    }
                    .accessibilityIdentifier("blendReview.athlete")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .task(id: student.id) {
                review = Self.program(of: student, in: dataManager.programs).map {
                    SkillBlendReview.make(student: student, program: $0, players: dataManager.players,
                                          sessions: dataManager.sessionEvents)
                }
            }
        }
        .presentationSizing(.page)
    }

    private func drillName(_ id: UUID) -> String? {
        dataManager.drills.first { $0.id == id }?.localizedName
    }
}

/// The two graphs and the table under them — the sheet's content, drawn
/// without the store so a test can render it.
struct SkillBlendReviewBody: View {
    let review: SkillBlendReview
    let isChinese: Bool
    var drillName: (UUID) -> String? = { _ in nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            graphs
            table
            Text(isChinese
                 ? "现在 = 你的评分 × (1 − 数据比重) + 数据所指 × 数据比重。数据比重 = 样本 ÷ (样本 + 100)，最多一半：训练投篮每球 1，比赛投篮每球 2，一场比赛 6，一次计时或计数成绩 10。你的评分没有被改动。"
                 : "Now = your rating × (1 − data weight) + what the data points at × data weight. Data weight = sample ÷ (sample + 100), never above a half: a drill shot counts 1, a game shot 2, a game 6, a timed or counted result 10. Your rating is not changed.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var graphs: some View {
        HStack(alignment: .top, spacing: 12) {
            graph(isChinese ? "之前 · 只有你的评分" : "Before · your ratings only", review.before, ring: review.beforeHasClass)
            graph(isChinese ? "现在 · 加上数据" : "Now · with the evidence", review.after, ring: review.afterHasClass)
        }
        .accessibilityIdentifier("blendReview.graphs")
    }

    private func graph(_ title: String, _ values: [DrillAttribute: Double], ring: Bool) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if values.isEmpty {
                Text(isChinese ? "尚未评分" : "Not rated yet")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 190)
            } else {
                AttributeOctagon(values: values,
                                 standing: ring ? Dictionary(uniqueKeysWithValues: DrillAttribute.allCases.map { ($0, 0.5) }) : nil)
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func number(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "—" }

    private var table: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(isChinese ? "技能" : "Skill").frame(maxWidth: .infinity, alignment: .leading)
                Text(isChinese ? "你" : "You").frame(width: 44, alignment: .trailing)
                Text(isChinese ? "数据" : "Data").frame(width: 52, alignment: .trailing)
                Text(isChinese ? "比重" : "Weight").frame(width: 60, alignment: .trailing)
                Text(isChinese ? "现在" : "Now").frame(width: 52, alignment: .trailing)
            }
            .font(.caption).foregroundStyle(.secondary)
            .padding(.bottom, 6)
            ForEach(DrillAttribute.allCases) { axis in
                let skill = review.skills[axis]
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(axis.title(chinese: isChinese)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(skill?.rating.map(String.init) ?? "—").frame(width: 44, alignment: .trailing)
                        Text(number(skill?.evidence)).frame(width: 52, alignment: .trailing)
                        Text((skill?.weight ?? 0) > 0 ? "\(Int(((skill?.weight ?? 0) * 100).rounded()))%" : "—")
                            .frame(width: 60, alignment: .trailing)
                        Text(number(skill?.value))
                            .fontWeight(.semibold)
                            .foregroundStyle(changed(skill) ? Color.accentColor : Color.primary)
                            .frame(width: 52, alignment: .trailing)
                    }
                    .font(.subheadline).monospacedDigit()
                    ForEach(Array((skill?.signals ?? []).enumerated()), id: \.offset) { _, signal in
                        Text(SkillBlend.text(signal, chinese: isChinese, drillName: drillName)
                             + (signal.counted ? "" : (isChinese ? " · 样本太少，未计入" : " · too few, not counted")))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("blendReview.skill.\(axis.rawValue)")
            }
        }
    }

    private func changed(_ skill: SkillBlend.Skill?) -> Bool {
        guard let skill, let value = skill.value, let rating = skill.rating else { return false }
        return abs(value - Double(rating)) >= 0.05
    }
}
