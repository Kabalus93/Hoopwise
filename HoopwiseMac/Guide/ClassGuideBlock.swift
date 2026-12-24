import SwiftUI

// THE GUIDE ON A CLASS (LEDGER GDE-020…027): a group class follows a pathway
// (age · C / B / A); its phases' sessions fill from the Guide. Not following:
// Follow the Guide…. Following: the pathway, the phase, n of 20 held, the
// DRILL LADDERS (step N of M, now / next, Back / Group has it · Next — each move
// one undo step), TEAM SKILLS (the coach's latest ratings, the group's standing),
// the Phase Sheet; the menu: Change Pathway or Phase…, Fill Upcoming Sessions
// Again, Match the Phases to the Guide… (asks), Stop Following… (asks). What a
// fill did is said in a line under the card.

struct ClassGuideBlock: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let program: Program
    @State private var choosing = false
    @State private var confirmingStop = false
    @State private var confirmingAlign = false
    @State private var message: String?
    @State private var sheet: ContractDocument?
    @AppStorage("guide.card.explains") private var explains = true

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var guide: GuideClass? { program.skillTargets?.guide }

    var body: some View {
        CardSection(title: tr("Guide", "训练指南"), id: "program.guide") {
            if guide != nil {
                HStack(spacing: 12) {
                    Button(explains ? tr("Hide the Explanations", "收起说明") : tr("How This Works", "怎么用")) { explains.toggle() }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("guide.how")
                    menu
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                if let guide, let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) {
                    following(guide, pathway)
                } else {
                    Text(tr("Plan this class from the Hoopsidian Guide: its pathway's phases fill each session's plan.",
                            "按训练指南安排这个班：路径的各阶段会填好每节课的计划。"))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Follow the Guide…", "按指南上课…")) { choosing = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("guide.follow")
                }
                if let message {
                    Text(message).font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("guide.message")
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.secondary.opacity(0.07)))
        }
        .sheet(isPresented: $choosing) {
            GuideFollowForm(program: program) { message = $0 }
        }
        .sheet(item: $sheet) { ContractDocumentSheet(document: $0) }
        .confirmationDialog(tr("Stop following the Guide?", "不再按指南上课？"), isPresented: $confirmingStop, titleVisibility: .visible) {
            Button(tr("Stop Following", "停止"), role: .destructive) {
                data.stopGuide(programId: program.id)
                message = tr("No longer following the Guide; the plans already filled stay.", "不再按指南上课；已经填好的计划保留。")
            }
        } message: {
            Text(tr("Plans already filled stay as they are.", "已经填好的计划保留不变。"))
        }
        .confirmationDialog(tr("Match this class's phases to the Guide?", "让本班的阶段与训练指南一致？"),
                            isPresented: $confirmingAlign, titleVisibility: .visible) {
            Button(tr("Match the Phases", "让阶段一致")) {
                let plan = data.alignGuidePhases(programId: program.id)
                let r = data.fillGuideSessions(programId: program.id)
                message = GuideSummaries.align(plan, chinese: zh) + " · " + GuideSummaries.fill(r, chinese: zh)
            }
            .accessibilityIdentifier("guide.alignPhases.confirm")
        } message: {
            Text(tr("Phases with sessions already held stay exactly as they are (the one in progress ends at its last held session). The upcoming phases are replaced by the Guide's, and the upcoming sessions are shared out 20 a phase. No session is deleted, and no attendance, game or note is touched.",
                    "已经上过课的阶段原样保留（进行中的阶段到最后一节已上的课为止）。后面的阶段换成指南的阶段，接下来的课按每阶段20节分进去。不会删除任何一节课或它的考勤、比赛、笔记。"))
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_GUIDE_SHEET"] == "class" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { openPhaseSheet() }
            }
        }
        #endif
    }

    private var menu: some View {
        Menu {
            Button(tr("Change Pathway or Phase…", "更换路径或阶段…")) { choosing = true }
            Button(tr("Fill Upcoming Sessions Again", "重新填写后面的课")) {
                message = GuideSummaries.fill(data.fillGuideSessions(programId: program.id), chinese: zh)
            }
            Button(tr("Match the Phases to the Guide…", "让阶段与指南一致…")) { confirmingAlign = true }
                .accessibilityIdentifier("guide.alignPhases")
            Divider()
            Button(tr("Stop Following…", "停止按指南上课…"), role: .destructive) { confirmingStop = true }
        } label: {
            Label(tr("Guide Actions", "指南操作"), systemImage: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityIdentifier("guide.menu")
    }

    @ViewBuilder
    private func following(_ guide: GuideClass, _ pathway: Guide.Pathway) -> some View {
        let held = GuideCurriculum.heldCount(sessions: data.sessionEvents, programId: program.id,
                                             pathway: guide.pathwayKey, phase: guide.phase)
        let total = Guide.shared.ages.sessionsPerPhase
        let phase = pathway.phases.first { $0.phase == guide.phase }
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("\(guide.age) · \(Guide.shared.trackTitle(guide.track, chinese: zh))").font(.mac(.title3))
                        .accessibilityIdentifier("guide.pathway")
                    if pathway.isDraft { GuideDraftBadge() }
                }
                Text(tr("Phase \(guide.phase) · \(phase?.purpose(chinese: false) ?? "")", "第 \(guide.phase) 阶段 · \(phase?.purpose(chinese: true) ?? "")"))
                Text(tr("\(held) of \(total) sessions held", "已上 \(held) / \(total) 节")).font(.callout).foregroundStyle(.secondary)
                ProgressView(value: Double(min(held, total)), total: Double(total)).frame(maxWidth: 360)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Button(tr("Phase Plan", "阶段计划")) {
                    GuidePhaseGridWindow.open(GuidePhaseGridTarget(age: guide.age, track: guide.track, phase: guide.phase, programId: program.id))
                }
                .accessibilityIdentifier("guide.phaseGrid")
                Button(tr("Phase Sheet…", "阶段计划单…")) { openPhaseSheet() }
                    .accessibilityIdentifier("guide.phaseSheet")
            }
        }
        let rows = GuideFill.seriesRows(pathway: pathway, phase: guide.phase, state: guide.state, library: ActivityLibrary.shared.items)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("THE DRILL LADDERS", "技能阶梯")).font(.caption.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                if explains {
                    Text(tr("Each skill this phase works on has a ladder of drills, easiest first. Your sessions use one step of it. When most of the group can do that drill, choose Next: the upcoming sessions you have not changed switch to the next drill. Sessions already held never change. Back works the same way.",
                            "本阶段每项技能都有一串由易到难的训练。你的课现在用的是其中一步。全组大多数人做到了，就点「下一步」：之后还没上、也没改过的课会换成下一步的训练；已上的课不变。退一步也一样。"))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(rows) { row in ladder(row, age: guide.age) }
                }
            }
        }
        let rated = phase.map { GuideRatings.rungs(for: $0, age: guide.age) } ?? []
        if !rated.isEmpty, !program.enrolledStudentIds.isEmpty {
            let standing = GuideRatings.standing(rungs: rated, athletes: program.enrolledStudentIds, programId: program.id,
                                                 sessions: data.sessionEvents)
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("TEAM SKILLS · YOUR RATINGS", "团队技能 · 教练评分")).font(.caption.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                if explains {
                    Text(tr("Each child's latest word, given in a session's Coach Rating. When two thirds of the group are at \"most of the time\", the group is ready to move on.",
                            "每个孩子最近一次的评分（在课上「教练评分」里给出）。全组三分之二做到「大多数时候」，就可以往前走了。"))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(standing, id: \.rung) { st in
                    GuideStandingBar(title: Guide.shared.rungLabel(st.rung, age: guide.age, chinese: zh), standing: st)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("guide.teamSkills")
        }
    }

    private func ladder(_ row: GuideFill.SeriesRow, age: String) -> some View {
        let byKey = Dictionary(ActivityLibrary.shared.items.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        let steps = Guide.shared.slot(for: row.rung, age: age).map { GuideFill.ladder($0, byKey: byKey) } ?? []
        let now = row.level >= 1 && row.level <= steps.count ? steps[row.level - 1].displayName : ""
        let next = row.level < steps.count ? steps[row.level].displayName : nil
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(Guide.shared.rungLabel(row.rung, age: age, chinese: zh)).font(.callout.weight(.semibold))
                Spacer()
                Text(tr("Step \(row.level) of \(row.levels)", "第 \(row.level)/\(row.levels) 步")).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityIdentifier("guide.series.level.\(row.rung.id)")
            }
            HStack(spacing: 2) {
                ForEach(1...max(row.levels, 1), id: \.self) { i in
                    Capsule().fill(i <= row.level ? Color.accentColor : Color.primary.opacity(0.1)).frame(height: 4)
                }
            }
            Text(tr("Now: ", "现在：") + now).font(.callout)
            if let next { Text(tr("Next: ", "下一步：") + next).font(.callout).foregroundStyle(.secondary) }
            HStack(spacing: 8) {
                Button(tr("Back", "退一步")) { move(row, -1) }
                    .disabled(row.level <= 1)
                    .accessibilityIdentifier("guide.series.down.\(row.rung.id)")
                Button(tr("Group Has It · Next", "全组已掌握 · 下一步")) { move(row, 1) }
                    .buttonStyle(.borderedProminent)
                    .disabled(row.level >= row.levels)
                    .accessibilityIdentifier("guide.series.up.\(row.rung.id)")
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func move(_ row: GuideFill.SeriesRow, _ step: Int) {
        GuideEdits.moveSeries(programId: program.id, rung: row.rung, by: step, levels: row.levels, data: data, undo: undoManager)
    }

    private func openPhaseSheet() {
        guard let guide, let facts = GuidePhaseSheetFacts.make(program: program, guide: guide),
              let url = GuideSheetFile.write(GuideSheetRenderer.phasePages(facts), stem: facts.fileStem) else { return }
        sheet = ContractDocument(url: url, title: tr("Phase Sheet", "阶段计划单"))
    }
}

/// What a Guide action did, in a line.
enum GuideSummaries {
    static func fill(_ r: SwiftDataManager.GuideFillResult, chinese zh: Bool) -> String {
        var parts = [zh ? "已填写 \(r.filled) 节课" : "\(r.filled) sessions filled"]
        if r.keptPlanned > 0 { parts.append(zh ? "\(r.keptPlanned) 节保留教练的计划" : "\(r.keptPlanned) kept as you planned them") }
        if r.emptyPlaces > 0 { parts.append(zh ? "\(r.emptyPlaces) 处资料库暂缺" : "\(r.emptyPlaces) places not in the library yet") }
        if r.missingSessions > 0 { parts.append(zh ? "本阶段还差 \(r.missingSessions) 节课" : "the phase needs \(r.missingSessions) more sessions on the calendar") }
        return parts.joined(separator: " · ")
    }

    static func align(_ p: GuidePhaseAlignment.Plan, chinese zh: Bool) -> String {
        var parts: [String] = []
        let made = p.create.count + p.reuse.count
        parts.append(zh ? "\(made) 个指南阶段" : "\(made) Guide phases")
        if !p.remove.isEmpty { parts.append(zh ? "移除了 \(p.remove.count) 个未开始的阶段" : "\(p.remove.count) upcoming phases replaced") }
        let kept = p.kept.count + p.update.count
        if kept > 0 { parts.append(zh ? "保留 \(kept) 个已上过的阶段" : "\(kept) held phases kept") }
        return parts.joined(separator: " · ")
    }
}

/// Undoable Guide edits.
enum GuideEdits {
    @MainActor
    static func moveSeries(programId: UUID, rung: GuideRung, by step: Int, levels: Int, data: DataManager, undo: UndoManager?) {
        data.moveGuideSeries(programId: programId, rung: rung, by: step, levels: levels)
        undo?.registerUndo(withTarget: data) { dm in moveSeries(programId: programId, rung: rung, by: -step, levels: levels, data: dm, undo: undo) }
        undo?.setActionName(step > 0 ? tr("Next Drill", "下一步训练") : tr("Drill Before", "退一步训练"))
    }
}

// MARK: - Choosing the pathway

struct GuideFollowForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let done: (String) -> Void

    @State private var age = "U10"
    @State private var track = "C"
    @State private var phase = 1
    @State private var replacePlanned = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var ages: [String] {
        var seen = Set<String>()
        return Guide.shared.pathways.map(\.age).filter { seen.insert($0).inserted }
    }
    private var pathway: Guide.Pathway? { Guide.shared.pathway(age: age, track: track) }
    private var upcoming: [SessionEvent] {
        GuideCurriculum.assign(sessions: data.sessionEvents, programId: program.id, firstNumber: 1).map(\.0)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(tr("Pathway", "路径")) {
                    Picker(tr("Age group", "年龄组"), selection: $age) { ForEach(ages, id: \.self) { Text($0).tag($0) } }
                        .accessibilityIdentifier("guide.age")
                    Picker(tr("Level", "级别"), selection: $track) { ForEach(["C", "B", "A"], id: \.self) { Text($0).tag($0) } }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("guide.track")
                    if let pathway {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(Guide.shared.trackTitle(track, chinese: zh)).font(.headline)
                                if pathway.isDraft { GuideDraftBadge() }
                            }
                            Text(tr("From stage \(pathway.entry) to stage \(pathway.target)", "从第 \(pathway.entry) 阶段到第 \(pathway.target) 阶段"))
                                .foregroundStyle(.secondary)
                            Text(zh ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text(tr("Not written yet", "还没有编写")).foregroundStyle(.secondary)
                    }
                }
                if let pathway {
                    Section(tr("Start at", "从哪个阶段开始")) {
                        Picker(tr("Phase", "阶段"), selection: $phase) {
                            ForEach(pathway.phases, id: \.phase) { p in
                                Text(tr("Phase \(p.phase) · \(p.purpose(chinese: false))", "第 \(p.phase) 阶段 · \(p.purpose(chinese: true))")).tag(p.phase)
                            }
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()
                    }
                }
                Section {
                    let planned = upcoming.filter { $0.curriculum.totalDrillCount > 0 && !GuideCurriculum.isUntouched($0.curriculum) }.count
                    Text(tr("The next \(upcoming.count) scheduled sessions fill from phase \(phase) on, in order, 20 a phase.",
                            "接下来的 \(upcoming.count) 节课从第 \(phase) 阶段起按顺序填写，每阶段20节。"))
                    if planned > 0 {
                        Toggle(tr("Replace the \(planned) plans already there", "替换已有的 \(planned) 份计划"), isOn: $replacePlanned)
                            .accessibilityIdentifier("guide.replace")
                    }
                } footer: {
                    Text(tr("A phase is 20 sessions held: a skipped session does not count and its plan moves on. A change you make in a session stays in that session. The class's phases become the Guide's too: phases with sessions already held stay as they are, the upcoming ones are replaced; no session, attendance, game or note is deleted.",
                            "一个阶段是20节实际上的课：取消或跳过的课不算，计划会顺延。你在某节课里的修改只留在那节课。本班的阶段也会变成指南的阶段：已上过课的阶段原样保留，后面的阶段被替换；不会删除任何课或它的考勤、比赛、笔记。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Follow", "开始")) {
                    let r = data.followGuide(programId: program.id, age: age, track: track, phase: phase, replacePlanned: replacePlanned)
                    done(GuideSummaries.fill(r, chinese: zh))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(pathway == nil)
                .accessibilityIdentifier("guide.follow.confirm")
            }
            .padding(12)
        }
        .frame(width: 560, height: 600)
        .onAppear {
            let existing = program.skillTargets?.guide
            let fromProgram = program.ageGroup.rawValue.uppercased()
            age = existing?.age ?? (ages.contains(fromProgram) ? fromProgram : (ages.first ?? "U10"))
            track = existing?.track ?? "C"
            phase = existing?.phase ?? 1
        }
        .onChange(of: age) { _, _ in if pathway?.phases.contains(where: { $0.phase == phase }) != true { phase = 1 } }
        .onChange(of: track) { _, _ in if pathway?.phases.contains(where: { $0.phase == phase }) != true { phase = 1 } }
    }
}
