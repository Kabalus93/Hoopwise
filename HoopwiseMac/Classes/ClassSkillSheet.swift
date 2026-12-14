import SwiftUI

// ONE SKILL ACROSS THE CLASS (LEDGER CLS-021): every athlete's rating, what
// the data points at, the value the graph draws and its distance from the
// class, lowest first; a row (double-click, Return, or Show Evidence in its
// menu) opens the evidence behind that athlete's skill. Read only.

struct ClassSkillSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let axis: DrillAttribute
    let report: ClassInsights.Report

    @State private var selection: UUID?
    @State private var evidenceFor: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    struct Row: Identifiable {
        let id: UUID
        let name: String
        let rating: Int?
        let evidence: Double?
        let value: Double?
        let versusClass: Double?
        let moved: Bool
    }

    private var rows: [Row] {
        let average = report.blend.average[axis]
        return program.enrolledStudentIds.compactMap { id in data.students.first { $0.id == id } }
            .map { s -> Row in
                let skill = report.blend.athletes[s.id]?[axis]
                let moved = skill.flatMap { k in k.value.flatMap { v in k.rating.map { abs(v - Double($0)) >= 0.05 } } } ?? false
                return Row(id: s.id, name: s.primaryDisplayName, rating: skill?.rating, evidence: skill?.evidence,
                           value: skill?.value, versusClass: skill?.value.flatMap { v in average.map { v - $0 } }, moved: moved)
            }
            .sorted { a, b in
                switch (a.value, b.value) {
                case let (x?, y?): return x != y ? x < y : a.id.uuidString < b.id.uuidString
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                }
            }
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(axis.title(chinese: zh)) · \(program.name)").font(.headline)
                    Text(tr("Class average \(InsightText.one(report.blend.average[axis])) · lowest first",
                            "全班平均 \(InsightText.one(report.blend.average[axis])) · 从低到高"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            Table(rows, selection: $selection) {
                TableColumn(tr("Athlete", "学员")) { r in Text(r.name).lineLimit(1) }
                    .width(min: 160, ideal: 220)
                TableColumn(tr("You", "你")) { r in Text(r.rating.map(String.init) ?? "—").monospacedDigit() }
                    .width(44)
                TableColumn(tr("Data", "数据")) { r in Text(InsightText.one(r.evidence)).monospacedDigit().foregroundStyle(.secondary) }
                    .width(54)
                TableColumn(tr("Graph", "图上")) { r in
                    Text(InsightText.one(r.value)).monospacedDigit()
                        .fontWeight(r.moved ? .semibold : .regular)
                        .foregroundStyle(r.moved ? Color.accentColor : Color.primary)
                }
                .width(54)
                TableColumn(tr("Vs class", "比全班")) { r in Text(InsightText.signed(r.versusClass)).monospacedDigit().foregroundStyle(.secondary) }
                    .width(64)
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                if let id = ids.first {
                    Button(tr("Show Evidence", "查看依据")) { open(id) }
                }
            } primaryAction: { ids in
                if let id = ids.first { open(id) }
            }
            .accessibilityIdentifier("insights.skill.table")
            Divider()
            Text(tr("Graph = the value the athlete's graph draws: your rating, moved by games, drills and the Guide where they have enough to say. Double-click a row for the evidence.",
                    "图上 = 学员图表上画的数值：你的评分，再由比赛、训练和训练指南在数据足够时调整。双击一行查看依据。"))
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 10)
        }
        .frame(width: 600, height: 560)
        .accessibilityIdentifier("insights.skill.sheet")
        .sheet(item: $evidenceFor) { s in
            SkillEvidenceMacSheet(student: s, axis: axis, className: program.name,
                                  skill: report.blend.athletes[s.id]?[axis], classAverage: report.blend.average[axis])
        }
    }

    private func open(_ id: UUID) {
        evidenceFor = data.students.first { $0.id == id }
    }
}
