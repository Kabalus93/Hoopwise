import SwiftUI

// THE SKILLS EVALUATION CARD — the eight octagon skills, 1–10, the focus
// picker and the evaluation history. What games and drills say about each
// skill is on the card above it, "Why this graph" (5 Dec 2026 — it took the
// place of the evidence lines and of the rating a tracked drill suggested:
// the data now moves the graph itself, by its sample).
// Was the Quick Peep's own section; the athlete profile shows it too since
// 27 Nov 2026 (Luther, markup on the iPad profile: "add here the evaluation
// sliders"). One card, one save path (recordEvaluation through updatePlayer).

struct AthleteSkillsEvaluationCard: View {
    @EnvironmentObject var dataManager: DataManager
    let student: Student
    /// Open with the sliders already out (re-evaluating from a finding).
    var startsEditing = false

    @State private var isEditingSkills = false
    @State private var editedSkills = SkillsEvaluation()

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var player: Player? { dataManager.player(for: student.id) }
    private var skills: SkillsEvaluation { player?.skills ?? SkillsEvaluation() }
    private var enrolledProgram: Program? {
        dataManager.programs.first { $0.enrolledStudentIds.contains(student.id) }
    }

    var body: some View {
        skillsSection
            .onAppear {
                guard startsEditing, !isEditingSkills else { return }
                editedSkills = skills
                isEditingSkills = true
            }
    }

    // MARK: - Skills Evaluation — the eight octagon skills, 1–10
    // (17 Nov 2026, Luther: "make sure it reflects what the engine uses …
    // keep 1–10 … start fresh"). Unrated skills say so.

    private var skillsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(isChinese ? "技能评估" : "Skills Evaluation")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                if let average = skills.axisAverage {
                    Text(String(format: "%.1f", average))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(skillRatingColor(average))
                    Text("/ 10")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                Button(action: {
                    if isEditingSkills {
                        saveSkills()
                    } else {
                        // Unrated skills STAY unrated until their slider is
                        // moved (they used to be filled with 5 and saved).
                        editedSkills = skills
                    }
                    withAnimation(.easeInOut(duration: 0.2)) { isEditingSkills.toggle() }
                }) {
                    Text(isEditingSkills ? (isChinese ? "保存" : "Save")
                         : (skills.isEvaluated ? (isChinese ? "编辑" : "Edit") : (isChinese ? "评估" : "Evaluate")))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(isEditingSkills ? .green : .blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background((isEditingSkills ? Color.green : Color.blue).opacity(0.12))
                        .cornerRadius(6)
                }
                .accessibilityIdentifier("peep.evaluate")
            }

            // The eight ratings as an even column — nothing between the
            // rows (24 Nov 2026, Luther: the evidence lines between them
            // "create chaos").
            VStack(spacing: 10) {
                ForEach(DrillAttribute.allCases, id: \.self) { axis in
                    if isEditingSkills { editableSkillRow(axis: axis) } else { skillBar(axis: axis) }
                }
            }

            if isEditingSkills {
                Button(action: { withAnimation { isEditingSkills = false } }) {
                    Text(isChinese ? "取消" : "Cancel")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(6)
                }
            } else if !skills.isEvaluated {
                Text(isChinese ? "还没有评估。点击「评估」给八项技能打 1–10 分。"
                               : "Not evaluated yet. Tap Evaluate to rate the eight skills 1–10.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !isEditingSkills {
                Divider()
                AthleteFocusPicker(studentId: student.id)
            }

            if skills.isEvaluated, let lastDate = skills.lastEvaluatedDate {
                HStack {
                    Image(systemName: "clock").font(.system(size: 9))
                    Text((isChinese ? "最近评估: \(lastDate.formatted(date: .abbreviated, time: .omitted))"
                                    : "Last evaluated: \(lastDate.formatted(date: .abbreviated, time: .omitted))")
                         + (skills.baseline.map { base in
                             isChinese ? " · 共 \(skills.history.count) 次，变化自 \(base.date.formatted(date: .abbreviated, time: .omitted))"
                                       : " · \(skills.history.count) evaluations, change since \(base.date.formatted(date: .abbreviated, time: .omitted))"
                         } ?? ""))
                        .font(.system(size: 10))
                }
                .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground)
        .cornerRadius(16)
    }

    private func skillBar(axis: DrillAttribute) -> some View {
        let value = skills.rating(axis)
        return HStack(spacing: 8) {
            Image(systemName: axis.icon)
                .font(.system(size: 10))
                .foregroundColor(.accentColor)
                .frame(width: 16)
            Text(axis.title)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 112, alignment: .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.gray.opacity(0.15))
                    if let value {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.accentColor)
                            .frame(width: geo.size.width * CGFloat(value) / 10.0)
                    }
                    // Where the first evaluation stood: a thin grey mark.
                    if let then = skills.baseline?.axes[axis.rawValue], then != value {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.primary.opacity(0.45))
                            .frame(width: 2, height: 10)
                            .offset(x: max(0, geo.size.width * CGFloat(then) / 10.0 - 1))
                    }
                }
            }
            .frame(height: 6)
            Text(value.map { "\($0)" } ?? "—")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(value == nil ? .secondary : .accentColor)
                .frame(width: 20, alignment: .trailing)
            if skills.baseline != nil {
                let change = skills.change(axis) ?? 0
                Text(change == 0 ? "" : (change > 0 ? "+\(change)" : "\(change)"))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(change > 0 ? .green : .red)
                    .frame(width: 22, alignment: .trailing)
                    .accessibilityIdentifier("peep.skill.change")
            }
        }
    }

    private func editableSkillRow(axis: DrillAttribute) -> some View {
        let binding = Binding<Double>(
            get: { Double(editedSkills.rating(axis) ?? 5) },
            set: { editedSkills.setRating(Int($0.rounded()), for: axis) })
        return HStack(spacing: 8) {
            Image(systemName: axis.icon)
                .font(.system(size: 10))
                .foregroundColor(.accentColor)
                .frame(width: 16)
            Text(axis.title)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 112, alignment: .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            // Touching the slider rates the skill where it stands, so a 5
            // can be given without moving it.
            Slider(value: binding, in: 1...10, step: 1) { editing in
                if editing, editedSkills.rating(axis) == nil { editedSkills.setRating(5, for: axis) }
            }
                .opacity(editedSkills.rating(axis) == nil ? 0.45 : 1)
                .accessibilityIdentifier("peep.skill.slider.\(axis.rawValue)")
            Text(editedSkills.rating(axis).map(String.init) ?? "—")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(editedSkills.rating(axis) == nil ? .secondary : .accentColor)
                .frame(width: 20)
                .accessibilityIdentifier("peep.skill.value.\(axis.rawValue)")
        }
    }

    private func skillRatingColor(_ rating: Double) -> Color {
        if rating >= 8 { return .green }
        if rating >= 6 { return .orange }
        return .red
    }
    
    private func saveSkills() {
        // An athlete with no player record yet (one added through the Claude
        // connector has none) gets one here — Save used to keep nothing for
        // them, silently (found 5 Dec 2026).
        let existing = player
        var updatedPlayer = existing ?? Player(studentId: student.id)
        editedSkills.swept = true   // every rating here was set skill by skill
        editedSkills.recordEvaluation(replacing: updatedPlayer.skills)
        updatedPlayer.skills = editedSkills
        updatedPlayer.updatedAt = Date()
        if existing == nil { dataManager.addPlayer(updatedPlayer) } else { dataManager.updatePlayer(updatedPlayer) }
    }

}
