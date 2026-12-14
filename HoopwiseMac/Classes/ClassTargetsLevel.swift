import SwiftUI

// SKILL TARGETS (LEDGER CLS-006, CLS-036) and the TRAINING LEVEL card
// (CLS-029), as on the iPhone's class page: targets on the eight octagon
// skills, each unset ("—") until its slider is moved, ✕ to take one off, the
// class's athletes compared on the skills they are rated on; the level 1–5
// the plan generator reads, with what the evaluations suggest. Saving writes
// the STORED class (only the targets, or only the level) — one undo step.

struct SkillTargetsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let programId: UUID

    @State private var targets = ProgramSkillTargets()
    @State private var changed = false
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { data.programs.first { $0.id == programId } }

    var body: some View {
        VStack(spacing: 0) {
            if let p = program {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        header(p)
                        overall
                        sliders(p)
                        if !p.enrolledStudentIds.isEmpty { athletes(p) }
                    }
                    .padding(22)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!changed)
                    .accessibilityIdentifier("targets.save")
            }
            .padding(14)
        }
        .frame(width: 620, height: 720)
        .accessibilityIdentifier("targets.sheet")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            targets = program?.skillTargets ?? ProgramSkillTargets()
        }
    }

    private func header(_ p: Program) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: p.colorHex)).frame(width: 6, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("SKILL EXPECTATIONS", "技能期望")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Text(p.resolvedDisplayName(in: data.programs)).font(.mac(.title2))
                Text(tr("\(p.ageGroup.displayName) · \(p.enrolledCount) athletes", "\(p.ageGroup.rawValue) · \(p.enrolledCount) 名学员"))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var overall: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("Overall Target", "总体目标")).font(.headline)
                Spacer()
                if let o = targets.overallTarget {
                    Text(String(format: "%.1f", o)).font(.mac(.figure)).monospacedDigit()
                        .foregroundStyle(o >= 7 ? .green : .orange)
                    Text("/ 10").foregroundStyle(.secondary)
                } else {
                    Text(tr("Not set", "未设定")).foregroundStyle(.secondary)
                }
            }
            ProgressView(value: (targets.overallTarget ?? 0) / 10)
                .tint((targets.overallTarget ?? 0) >= 7 ? .green : .orange)
            Text(tr("Set a target only on the skills this class is about. Athletes are compared on the skills you have rated them on.",
                    "只给这个班要练的技能设目标。学员只在你评过的技能上作比较。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func sliders(_ p: Program) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("SKILL TARGETS", "技能目标")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(DrillAttribute.allCases, id: \.self) { axis in
                    let value = targets.target(axis)
                    GridRow {
                        Label(axis.title(chinese: zh), systemImage: axis.icon)
                            .frame(width: 170, alignment: .leading)
                        Slider(value: Binding(get: { Double(value ?? 5) },
                                              set: { targets.setTarget(Int($0.rounded()), for: axis); changed = true }),
                               in: 1...10, step: 1)
                            .tint(Color(hex: p.colorHex))
                            .opacity(value == nil ? 0.45 : 1)
                            .accessibilityIdentifier("targets.slider.\(axis.rawValue)")
                        Text(value.map(String.init) ?? "—")
                            .font(.headline).monospacedDigit()
                            .foregroundStyle(value == nil ? .secondary : .primary)
                            .frame(width: 26, alignment: .trailing)
                            .accessibilityIdentifier("targets.value.\(axis.rawValue)")
                        Button { targets.setTarget(nil, for: axis); changed = true } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .opacity(value == nil ? 0 : 1)
                        .disabled(value == nil)
                        .help(tr("No target for \(axis.title(chinese: false))", "不设\(axis.title(chinese: true))目标"))
                    }
                }
            }
        }
    }

    private func athletes(_ p: Program) -> some View {
        let rows = p.enrolledStudentIds.compactMap { id in data.students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 8) {
            Text(tr("ENROLLED ATHLETES · \(rows.count)", "本班学员 · \(rows.count)")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            ForEach(rows) { s in
                let skills = data.player(for: s.id)?.skills
                HStack(spacing: 10) {
                    AthleteAvatar(student: s, program: p.id, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.primaryDisplayName)
                        if let skills, targets.comparable(skills) > 0 {
                            let below = targets.below(skills).count
                            if below == 0 {
                                Label(tr("Meets the targets they are rated on", "已评的技能都达到目标"), systemImage: "checkmark.circle.fill")
                                    .font(.caption).foregroundStyle(.green)
                            } else {
                                Label(tr("\(below) skill\(below > 1 ? "s" : "") below target", "\(below) 项技能低于目标"),
                                      systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption).foregroundStyle(.orange)
                            }
                        } else {
                            Text(targets.hasTargets ? tr("Not rated on these skills yet", "这些技能还没评过") : tr("No targets set", "未设目标"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let average = skills?.ratedAverage {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(String(format: "%.1f", average)).font(.headline).monospacedDigit()
                                .foregroundStyle(average >= (targets.overallTarget ?? 0) ? .green : .orange)
                            if let o = targets.overallTarget {
                                let diff = average - o
                                Text(diff >= 0 ? "+" + String(format: "%.1f", diff) : String(format: "%.1f", diff))
                                    .font(.caption).monospacedDigit().foregroundStyle(diff >= 0 ? .green : .orange)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func save() {
        ClassWrites.saveTargets(targets.axes, programId: programId, data: data, undoManager: undoManager)
        dismiss()
    }
}

/// Training level 1–5 (not on a Guide class — its level is C · B · A on the
/// Guide card — nor on a private client's class).
struct TrainingLevelBlock: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let program: Program
    @State private var draft: Double = 3

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var stored: Int? { program.skillTargets?.level }
    private var enrolled: [Student] { data.students.filter { program.enrolledStudentIds.contains($0.id) } }
    private var suggestion: (level: Int, rated: Int, average: Double)? {
        DrillPlanGenerator.suggestedLevel(students: enrolled, players: enrolled.compactMap { data.player(for: $0.id) })
    }

    var body: some View {
        let level = Int(draft.rounded())
        CardSection(title: tr("Training Level", "训练水平"), id: "program.levelCard") {
            Text("\(level) · \(TrainingLevel.name(level, chinese: zh))").font(.headline).foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("program.level.value")
        } content: {
            Slider(value: $draft, in: 1...5, step: 1) {
                Text(tr("Training level", "训练水平"))
            } minimumValueLabel: {
                Text("1").font(.caption).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text("5").font(.caption).foregroundStyle(.secondary)
            } onEditingChanged: { editing in
                if !editing { save(Int(draft.rounded())) }
            }
            .labelsHidden()
            .accessibilityIdentifier("program.level")
            Text(TrainingLevel.window(level, ageGroup: program.ageGroup, chinese: zh)).font(.callout).foregroundStyle(.secondary)
            if let s = suggestion {
                HStack(spacing: 8) {
                    Text(tr("Evaluations suggest \(s.level) (\(s.rated)/\(enrolled.count) rated, avg \(String(format: "%.1f", s.average)))",
                            "球员评估建议 \(s.level)（\(s.rated)/\(enrolled.count) 人已评，均分 \(String(format: "%.1f", s.average))）"))
                        .font(.caption).foregroundStyle(.secondary)
                    if stored != nil, stored != s.level {
                        Button(tr("Use", "采用")) { draft = Double(s.level); save(s.level) }
                            .controlSize(.small)
                            .accessibilityIdentifier("program.level.use")
                    }
                }
            } else {
                Text(stored == nil ? tr("Not set: plans use 3 until enough players are evaluated", "未设定：评估不足时按 3 生成计划")
                                   : tr("Too few players evaluated to suggest a level", "评估人数不足，无法给出建议"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { draft = Double(stored ?? suggestion?.level ?? 3) }
        .onChange(of: program.skillTargets?.level) { _, new in if let new { draft = Double(new) } }
    }

    private func save(_ level: Int) {
        ClassWrites.setLevel(level, programId: program.id, data: data, undoManager: undoManager)
    }
}

/// The class-page writes above, on the STORED class (only the field they
/// change — the Guide, the level and the old six targets are kept), each one
/// undo step. Also what the self-test calls.
@MainActor
enum ClassWrites {
    static func saveTargets(_ axes: [String: Int], programId: UUID, data: DataManager, undoManager: UndoManager?) {
        guard var stored = data.programs.first(where: { $0.id == programId }) else { return }
        let before = ClassSnapshot(data, programId: programId)
        var t = stored.skillTargets ?? ProgramSkillTargets()
        t.axes = axes
        t.lastUpdatedDate = Date()
        stored.skillTargets = t
        stored.updatedAt = Date()
        data.updateProgram(stored)
        before.registerUndo(undoManager, data: data, name: tr("Skill Targets", "技能目标"))
    }

    static func setLevel(_ level: Int, programId: UUID, data: DataManager, undoManager: UndoManager?) {
        guard var current = data.programs.first(where: { $0.id == programId }), current.skillTargets?.level != level else { return }
        let before = ClassSnapshot(data, programId: programId)
        var t = current.skillTargets ?? ProgramSkillTargets()
        t.level = level
        current.skillTargets = t
        current.updatedAt = Date()
        data.updateProgram(current)
        before.registerUndo(undoManager, data: data, name: tr("Change Training Level", "修改训练水平"))
    }
}
