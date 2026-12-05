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
    /// Every class-mate's blended skills, for the class menu.
    var classSkills: [UUID: [DrillAttribute: SkillBlend.Skill]] = [:]
    /// Found before any floor: the athlete's recent games, and their numbers
    /// from games, drills and the Guide.
    var gamesFound = 0
    var readingsFound = 0

    struct Move: Equatable {
        let axis: DrillAttribute
        let rating: Int
        let value: Double
    }

    /// The skills the data moved (a tenth of a point or more), biggest first.
    static func moves(_ skills: [DrillAttribute: SkillBlend.Skill]) -> [Move] {
        DrillAttribute.allCases.compactMap { axis -> Move? in
            guard let skill = skills[axis], let rating = skill.rating, let value = skill.value,
                  abs(value - Double(rating)) >= 0.05 else { return nil }
            return Move(axis: axis, rating: rating, value: value)
        }
        .sorted { abs($0.value - Double($0.rating)) > abs($1.value - Double($1.rating)) }
    }

    var moves: [Move] { Self.moves(skills) }
    var isRated: Bool { skills.values.contains { $0.rating != nil } }
    var signalCount: Int { skills.values.reduce(0) { $0 + $1.signals.count } }
    var countedCount: Int { skills.values.reduce(0) { $0 + $1.signals.filter(\.counted).count } }

    /// One line: what the data did to this athlete's graph, or why nothing.
    func summary(chinese: Bool) -> String {
        if !isRated { return chinese ? "尚未评分：数据只会移动评分" : "Not rated yet: data only moves a rating" }
        if let top = moves.first {
            let lead = "\(top.axis.title(chinese: chinese)) \(top.rating) → \(String(format: "%.1f", top.value))"
            return chinese ? "数据移动了 \(moves.count) 项技能 · \(lead)"
                           : "\(moves.count) of 8 skills moved by data · \(lead)"
        }
        if countedCount > 0 { return chinese ? "数据与你的评分一致：图没有变化" : "The data agrees with your ratings: no change" }
        if gamesFound > 0, gamesFound < SkillBlend.minimumGames {
            return chinese ? "已有 \(gamesFound) 场比赛，满 \(SkillBlend.minimumGames) 场才计入：图与你的评分相同"
                           : "\(gamesFound) of the \(SkillBlend.minimumGames) games needed: the graph is your ratings"
        }
        if signalCount > 0 || readingsFound > 0 {
            return chinese ? "数据太少，尚未计入：图与你的评分相同" : "Data too thin to count yet: the graph is your ratings"
        }
        return chinese ? "还没有数据：图与你的评分相同" : "No data yet: the graph is your ratings"
    }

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
                                skills: blend.athletes[student.id] ?? [:],
                                classSkills: blend.athletes,
                                gamesFound: blend.gamesFound[student.id] ?? 0,
                                readingsFound: blend.readingsFound[student.id] ?? 0)
    }
}

/// The row under the card (athlete profile and Quick Peep): what the data did
/// to this athlete's graph, in one line; a tap opens the before / after.
struct SkillBlendReviewButton: View {
    let student: Student
    @EnvironmentObject private var dataManager: DataManager
    @State private var showing = false
    @State private var review: SkillBlendReview?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: dataManager.programs) }

    var body: some View {
        if let program {
            Button { showing = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.split.2x1")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isChinese ? "技能图：之前 / 现在" : "Skill graph: before / after")
                            .font(.subheadline.weight(.semibold))
                        Text(review?.summary(chinese: isChinese) ?? program.name)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: 420, alignment: .leading)
                .filmGlass(.regular, in: .rect(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("athlete.blendReview")
            .task(id: reviewKey) {
                review = SkillBlendReview.make(student: student, program: program, players: dataManager.players,
                                               sessions: dataManager.sessionEvents)
            }
            .sheet(isPresented: $showing) {
                SkillBlendReviewSheet(student: student).environmentObject(dataManager)
            }
        }
    }

    /// Worked out again when the athlete, the class or the store changes.
    private var reviewKey: String {
        "\(student.id)|\(program?.id.uuidString ?? "")|\(dataManager.sessionEvents.count)|\(dataManager.players.count)"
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
        AthleteCardFacts.comparisonClass(of: student, in: programs)
    }

    /// A class-mate's line in the menu: the name and how many skills moved.
    private func menuTitle(_ mate: Student) -> String {
        let moved = SkillBlendReview.moves(review?.classSkills[mate.id] ?? [:]).count
        guard moved > 0 else { return mate.primaryDisplayName }
        return isChinese ? "\(mate.primaryDisplayName) · 移动 \(moved) 项" : "\(mate.primaryDisplayName) · \(moved) moved"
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
                            Button(menuTitle(mate)) { student = mate }
                        }
                    } label: {
                        Label(review?.className ?? "", systemImage: "person.2")
                            .labelStyle(.titleAndIcon)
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
            verdict
            graphs
            table
            Text(isChinese
                 ? "现在 = 你的评分 × (1 − 数据比重) + 数据所指 × 数据比重。数据比重 = 样本 ÷ (样本 + 100)，最多一半：训练投篮每球 1，比赛投篮每球 2，一场比赛 6，一次计时或计数成绩 10。你的评分没有被改动。"
                 : "Now = your rating × (1 − data weight) + what the data points at × data weight. Data weight = sample ÷ (sample + 100), never above a half: a drill shot counts 1, a game shot 2, a game 6, a timed or counted result 10. Your rating is not changed.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The answer first: what moved, or why nothing did.
    private var verdict: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(review.summary(chinese: isChinese))
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if review.isRated, review.moves.isEmpty {
                Text(isChinese
                     ? "要计入：最近 8 周（或最近 10 场）至少 5 场比赛；同一项测试至少 20 次训练投篮，或两次计时 / 计数成绩；训练指南至少两次评定；并且班里至少四名学员有同一项数据。下面每项技能列出已找到的数据。"
                     : "To count: 5 games in the last 8 weeks (or the latest 10); 20 drill shots in one test, or two timed or counted results; two Guide ratings; and four class-mates with the same measure. What was found is listed under each skill.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if review.moves.count > 1 {
                Text(review.moves.dropFirst().map {
                    "\($0.axis.title(chinese: isChinese)) \($0.rating) → \(String(format: "%.1f", $0.value))"
                }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("blendReview.verdict")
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
