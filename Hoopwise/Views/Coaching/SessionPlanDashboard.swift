import SwiftUI

// The top of a session's Plan as a DASHBOARD (November 2026, Luther: "the
// plan page becomes a dashboard for the session"): the plan's octagon — what
// its drills and plays train, weighted by minutes — over a dashed TARGET from
// the phase focus and the program's skill targets (a team practice: its
// focus plays' skills), what it leans on, and what it neglects with a way to
// fix it (the drill picker, filtered to drills strong on that axis).

struct SessionPlanDashboard: View {
    let curriculum: SessionCurriculum
    let drills: [DrillItem]
    let teams: [Team]
    let phaseFocus: [TrainingFocus]
    let skillTargets: ProgramSkillTargets?
    var teamSkills: [String] = []
    /// The expected athletes' average rating per skill (their evaluations):
    /// weak skills join the target (17 Nov 2026).
    var groupRatings: [DrillAttribute: Double] = [:]
    var canEdit = true
    var onFind: (DrillAttribute) -> Void

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let minutes = PlanCoverage.minutes(of: curriculum, drills: drills,
                                           playProfile: { PlanCoverage.playProfile($0, teams: teams) })
        let plan = PlanCoverage.normalized(minutes)
        let target = PlanCoverage.target(phaseFocus: phaseFocus, skillTargets: skillTargets, teamSkills: teamSkills,
                                         groupRatings: groupRatings)
        let neglected = PlanCoverage.neglected(plan: minutes, target: target)
        let leans = PlanCoverage.emphasis(minutes).prefix(3)
        let weak = PlanCoverage.groupWeakness(groupRatings).keys
            .sorted { (groupRatings[$0] ?? 0) < (groupRatings[$1] ?? 0) }
        let empty = plan.isEmpty

        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(isChinese ? "计划平衡" : "PLAN BALANCE").font(.caption2.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: "octagon").font(.caption)
            }
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("plan.dashboard")

            if empty {
                // Nothing planned yet: a small chart, centred, the line under it.
                VStack(spacing: 8) {
                    AttributeOctagon(values: [:], target: target, flagged: Set(neglected))
                        .frame(width: 240, height: 150)
                    Text(isChinese ? "添加训练后，这里会显示计划练了哪些能力。" : "Add drills and this shows what the plan trains.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            } else {
                OctagonCardLayout {
                    AttributeOctagon(values: plan, target: target, flagged: Set(neglected))
                        .frame(width: 240, height: 190)
                } details: {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isChinese ? "侧重" : "Leans on").font(.caption).foregroundStyle(.secondary)
                            ForEach(Array(leans), id: \.self) { axis in
                                HStack(spacing: 6) {
                                    Image(systemName: axis.icon).font(.caption).foregroundStyle(Color.accentColor).frame(width: 18)
                                    Text(axis.title).font(.subheadline.weight(.semibold))
                                    Text(isChinese ? "约 \(Int((minutes[axis] ?? 0).rounded())) 分钟" : "~\(Int((minutes[axis] ?? 0).rounded())) min")
                                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if !neglected.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(isChinese ? "被忽略" : "Neglected").font(.caption).foregroundStyle(.orange)
                                ForEach(neglected, id: \.self) { axis in
                                    HStack(spacing: 6) {
                                        Image(systemName: axis.icon).font(.caption).foregroundStyle(.orange).frame(width: 18)
                                        Text(axis.title).font(.subheadline.weight(.medium))
                                        Spacer(minLength: 4)
                                        if canEdit {
                                            Button(isChinese ? "找训练" : "Find drills") { onFind(axis) }
                                                .font(.caption.weight(.semibold))
                                                .buttonStyle(.bordered)
                                                .controlSize(.mini)
                                                .accessibilityIdentifier("plan.find.\(axis.rawValue)")
                                        }
                                    }
                                }
                            }
                        } else if target != nil {
                            Label(isChinese ? "覆盖了本阶段的重点" : "Covers what this stage asks for", systemImage: "checkmark.circle.fill")
                                .font(.footnote.weight(.medium)).foregroundStyle(.green)
                        }
                    }
                }

            }
            if target != nil {
                HStack(spacing: 14) {
                    legend(dashed: false, text: isChinese ? "计划" : "Plan")
                    legend(dashed: true, text: teamSkills.isEmpty
                           ? (isChinese ? "目标：阶段重点 + 训练班目标" : "Target: phase focus + class goals")
                           : (isChinese ? "目标：球队重点战术" : "Target: the team's focus plays"))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                if !weak.isEmpty {
                    // Where the evaluation part of the target comes from.
                    Text((isChinese ? "本组较弱：" : "Group's weakest: ")
                         + weak.prefix(3).map { "\($0.title) (\(isChinese ? "平均" : "avg") \(String(format: "%.1f", groupRatings[$0] ?? 0)))" }
                            .joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("plan.groupWeakest")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard, in: .rect(cornerRadius: 18))
    }

    private func legend(dashed: Bool, text: String) -> some View {
        HStack(spacing: 6) {
            if dashed {
                // The target is a tick across a spoke, so its key is one.
                Capsule().fill(Color.primary.opacity(0.55)).frame(width: 2.5, height: 12)
                    .frame(width: 14)
            } else {
                Capsule().fill(Color.accentColor).frame(width: 14, height: 2)
            }
            Text(text)
        }
    }
}

// MARK: - The program: what each phase's plans train

/// On the program page: one phase at a time (the current one first), the
/// octagon of everything its sessions' plans train against the same target
/// as a session — phase focus + program goals — and what it neglects. Generate
/// Plan reads the same gap (DrillPlanGenerator.phaseGaps).
struct PhaseCoverageCard: View {
    let program: Program
    @EnvironmentObject var dataManager: DataManager
    @State private var phaseId: UUID?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var phases: [MicroCycle] {
        dataManager.microCycles.filter { $0.programId == program.id }
            .sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
    }

    private var defaultPhase: MicroCycle? {
        let now = Date()
        return phases.first { ($0.startDate ?? .distantFuture) <= now && ($0.endDate ?? .distantPast) >= now }
            ?? phases.first { ($0.startDate ?? .distantPast) > now } ?? phases.last
    }

    var body: some View {
        if let phase = phases.first(where: { $0.id == phaseId }) ?? defaultPhase {
            card(phase)
        }
    }

    private func card(_ phase: MicroCycle) -> some View {
        let sessions = dataManager.sessionEvents.filter {
            $0.microCycleId == phase.id && !SessionLifecycle.didNotHappen($0)
        }
        let planned = sessions.filter { $0.curriculum.totalDrillCount > 0 }
        var minutes: [DrillAttribute: Double] = [:]
        for session in planned {
            for (axis, v) in PlanCoverage.minutes(of: session.curriculum, drills: dataManager.drills,
                                                  playProfile: { PlanCoverage.playProfile($0, teams: dataManager.teams) }) {
                minutes[axis, default: 0] += v
            }
        }
        // One of the Guide's own phases: its focus areas are a rough mapping
        // of the Guide's skills made when the phases were matched, not a
        // target the coach set — only the coach's skill targets are held
        // against it (it flagged Shooting in a phase that teaches lay-ups).
        let guidePhase = program.skillTargets?.guide?.guidePhaseIds.values.contains(phase.id) ?? false
        let target = PlanCoverage.target(phaseFocus: guidePhase ? [] : phase.focus, skillTargets: program.skillTargets)
        let neglected = PlanCoverage.neglected(plan: minutes, target: target)
        let leans = PlanCoverage.emphasis(minutes).prefix(3)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label {
                    Text(isChinese ? "阶段训练平衡" : "PHASE BALANCE").font(.caption2.weight(.bold)).monospaced()
                } icon: { Image(systemName: "octagon").font(.caption) }
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("program.coverage")
                Spacer()
                if phases.count > 1 {
                    Menu {
                        ForEach(phases) { p in
                            Button(p.title) { phaseId = p.id }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(phase.title).lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down").font(.caption2)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("program.coverage.phase")
                } else {
                    Text(phase.title).font(.subheadline.weight(.semibold))
                }
            }
            OctagonCardLayout {
                AttributeOctagon(values: PlanCoverage.normalized(minutes), target: target, flagged: Set(neglected))
                    .frame(width: 230, height: 170)
            } details: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(isChinese ? "\(planned.count) / \(sessions.count) 节课已有计划" : "\(planned.count) of \(sessions.count) sessions planned")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !leans.isEmpty {
                        Text((isChinese ? "侧重：" : "Leans on: ") + leans.map(\.title).joined(separator: ", "))
                            .font(.subheadline)
                    }
                    if planned.isEmpty {
                        // Nothing planned is not "everything neglected".
                        Text(isChinese ? "这个阶段的课还没有计划。" : "No session of this phase has a plan yet.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if !neglected.isEmpty {
                        // A class on the Guide has no Generate Plan: its
                        // sessions are the Guide's, so this is information.
                        let guided = program.skillTargets?.guide != nil
                        Text((guided ? (isChinese ? "用时较少：" : "Little time on: ")
                                     : (isChinese ? "被忽略：" : "Neglected: ")) + neglected.map(\.title).joined(separator: ", "))
                            .font(.subheadline.weight(.medium)).foregroundStyle(.orange)
                        Text(guided
                             ? (isChinese ? "这些课由训练指南安排。想多练这些，就在某节课里加上自己的训练，只留在那节课。"
                                          : "The Guide sets these sessions. For more of these, add a drill of your own to a session; it stays in that session.")
                             : (isChinese ? "生成计划时会补上这些。" : "Generate Plan leans toward these."))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if target != nil && !planned.isEmpty {
                        Label(isChinese ? "覆盖了阶段重点" : "Covers the phase focus", systemImage: "checkmark.circle.fill")
                            .font(.footnote.weight(.medium)).foregroundStyle(.green)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.filmCard, in: .rect(cornerRadius: 18))
    }
}
