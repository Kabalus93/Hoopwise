import SwiftUI

// MARK: - The Guide on the program page and the session plan (1 Dec 2026)
//
// GuideProgramCard: a group class follows a pathway (age · C/B/A), its phase's
// sessions fill from the Guide, the series levels the class has reached, the
// phase sheet. GuideSessionCard: a filled session's three blocks with each
// activity's rung, series level and anything still empty, the session sheet,
// and "the group is ready" to move a series up.

private var guideChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// A drafted pathway or rung map (2 Dec 2026): not yet reviewed by Luther.
struct GuideDraftBadge: View {
    var body: some View {
        Label(guideChinese ? "草稿 · 尚未审核" : "Draft · not yet reviewed", systemImage: "pencil.and.outline")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.orange.opacity(0.14), in: Capsule())
            .foregroundStyle(.orange)
            .accessibilityIdentifier("guide.draft")
    }
}

/// The age groups that have a written pathway.
private var guideAges: [String] {
    var seen = Set<String>()
    return Guide.shared.pathways.map(\.age).filter { seen.insert($0).inserted }
}

struct GuideProgramCard: View {
    @EnvironmentObject private var dataManager: DataManager
    @Binding var program: Program
    @State private var choosing = false
    @State private var showingPhaseSheet = false
    @State private var message: String?
    @State private var confirmingStop = false
    @State private var confirmingAlign = false
    /// The two explanations (the drill ladders, the team skills) fold behind
    /// "How this works" and stay folded on this device (4 Dec 2026): they are
    /// read once, and were two paragraphs on every visit.
    @AppStorage("guide.card.explains") private var explains = true

    private var zh: Bool { guideChinese }
    private var stored: Program { dataManager.programs.first { $0.id == program.id } ?? program }
    private var guide: GuideClass? { stored.skillTargets?.guide }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .foregroundStyle(Color.accentColor)
                Text(zh ? "训练指南" : "GUIDE")
                    .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                Spacer()
                if guide != nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { explains.toggle() }
                    } label: {
                        Label(zh ? "怎么用" : "How this works", systemImage: explains ? "chevron.up" : "questionmark.circle")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityIdentifier("guide.how")
                    menu
                }
            }
            if let guide, let pathway = Guide.shared.pathway(age: guide.age, track: guide.track) {
                following(guide, pathway)
            } else {
                Text(zh ? "按训练指南安排这个班：路径的各阶段会填好每节课的计划。"
                        : "Plan this class from the HoopWise Guide: its pathway's phases fill each session's plan.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { choosing = true } label: {
                    Label(zh ? "按指南上课" : "Follow the Guide", systemImage: "arrow.right.circle.fill")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("guide.follow")
            }
            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("guide.message")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("program.guide")
        .sheet(isPresented: $choosing) {
            GuideFollowSheet(program: stored) { text in
                message = text
                refresh()
            }
            .environmentObject(dataManager)
        }
        .sheet(isPresented: $showingPhaseSheet) {
            if let guide {
                GuidePhaseSheetShare(program: stored, guide: guide)
                    .environmentObject(dataManager)
            }
        }
        .confirmationDialog(zh ? "不再按指南上课？" : "Stop following the Guide?", isPresented: $confirmingStop, titleVisibility: .visible) {
            Button(zh ? "停止" : "Stop following", role: .destructive) {
                dataManager.stopGuide(programId: program.id)
                refresh()
            }
        } message: {
            Text(zh ? "已经填好的计划保留不变。" : "Plans already filled stay as they are.")
        }
        .confirmationDialog(zh ? "让本班的阶段与训练指南一致？" : "Match this class's phases to the Guide?",
                            isPresented: $confirmingAlign, titleVisibility: .visible) {
            Button(zh ? "让阶段一致" : "Match the phases") {
                let plan = dataManager.alignGuidePhases(programId: program.id)
                let r = dataManager.fillGuideSessions(programId: program.id)
                message = alignSummary(plan) + " · " + summary(r)
                refresh()
            }
            .accessibilityIdentifier("guide.alignPhases.confirm")
        } message: {
            Text(zh ? "已经上过课的阶段原样保留（进行中的阶段到最后一节已上的课为止）。后面的阶段换成指南的阶段，接下来的课按每阶段20节分进去。不会删除任何一节课或它的考勤、比赛、笔记。"
                    : "Phases with sessions already held stay exactly as they are (the one in progress ends at its last held session). The upcoming phases are replaced by the Guide's, and the upcoming sessions are shared out 20 a phase. No session is deleted, and no attendance, game or note is touched.")
        }
    }

    private func alignSummary(_ p: GuidePhaseAlignment.Plan) -> String {
        var parts: [String] = []
        let made = p.create.count + p.reuse.count
        parts.append(zh ? "\(made) 个指南阶段" : "\(made) Guide phases")
        if !p.remove.isEmpty { parts.append(zh ? "移除了 \(p.remove.count) 个未开始的阶段" : "\(p.remove.count) upcoming phases replaced") }
        let keptCount = p.kept.count + p.update.count
        if keptCount > 0 { parts.append(zh ? "保留 \(keptCount) 个已上过的阶段" : "\(keptCount) held phases kept") }
        return parts.joined(separator: " · ")
    }

    private var menu: some View {
        Menu {
            Button { choosing = true } label: {
                Label(zh ? "更换路径或阶段" : "Change pathway or phase", systemImage: "arrow.triangle.2.circlepath")
            }
            Button {
                let r = dataManager.fillGuideSessions(programId: program.id)
                message = summary(r)
                refresh()
            } label: {
                Label(zh ? "重新填写后面的课" : "Fill upcoming sessions again", systemImage: "square.and.pencil")
            }
            Button { confirmingAlign = true } label: {
                Label(zh ? "让阶段与指南一致" : "Match the phases to the Guide", systemImage: "rectangle.stack.badge.plus")
            }
            .accessibilityIdentifier("guide.alignPhases")
            Button(role: .destructive) { confirmingStop = true } label: {
                Label(zh ? "停止按指南上课" : "Stop following", systemImage: "xmark.circle")
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3)
        }
        .accessibilityIdentifier("guide.menu")
    }

    @ViewBuilder
    private func following(_ guide: GuideClass, _ pathway: Guide.Pathway) -> some View {
        let held = GuideCurriculum.heldCount(sessions: dataManager.sessionEvents, programId: program.id,
                                             pathway: guide.pathwayKey, phase: guide.phase)
        let total = Guide.shared.ages.sessionsPerPhase
        let phase = pathway.phases.first { $0.phase == guide.phase }
        VStack(alignment: .leading, spacing: 4) {
            Text("\(guide.age) · \(Guide.shared.trackTitle(guide.track, chinese: zh))")
                .font(.title3.weight(.bold))
                .accessibilityIdentifier("guide.pathway")
            if pathway.isDraft { GuideDraftBadge() }
            Text(zh ? "第 \(guide.phase) 阶段 · \(phase?.purpose(chinese: true) ?? "")"
                    : "Phase \(guide.phase) · \(phase?.purpose(chinese: false) ?? "")")
                .font(.subheadline)
            Text(zh ? "已上 \(held) / \(total) 节" : "\(held) of \(total) sessions held")
                .font(.footnote).foregroundStyle(.secondary)
            ProgressView(value: Double(min(held, total)), total: Double(total))
                .tint(Color.accentColor)
                .padding(.top, 2)
        }
        let rows = GuideFill.seriesRows(pathway: pathway, phase: guide.phase, state: guide.state,
                                        library: ActivityLibrary.shared.items)
        if !rows.isEmpty {
            // THE DRILL LADDERS (2 Dec 2026, Luther: "I don't quite understand
            // what 'where the group is' needs from me and what would change").
            VStack(alignment: .leading, spacing: 8) {
                Text(zh ? "技能阶梯" : "THE DRILL LADDERS")
                    .font(.caption2.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                if explains {
                Text(zh ? "本阶段每项技能都有一串由易到难的训练。你的课现在用的是其中一步。全组大多数人做到了，就点「下一步」：之后还没上、也没改过的课会换成下一步的训练；已上的课不变。退一步也一样。"
                        : "Each skill this phase works on has a ladder of drills, easiest first. Your sessions use one step of it. When most of the group can do that drill, tap Next: the upcoming sessions you have not changed switch to the next drill. Sessions already held never change. Back works the same way.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(rows) { row in ladderRow(row, age: guide.age) }
            }
            .padding(.top, 4)
        }
        let rated = phase.map { GuideRatings.rungs(for: $0, age: guide.age) } ?? []
        if !rated.isEmpty, !program.enrolledStudentIds.isEmpty {
            let standing = GuideRatings.standing(rungs: rated, athletes: program.enrolledStudentIds, programId: program.id,
                                                 sessions: dataManager.sessionEvents)
            VStack(alignment: .leading, spacing: 8) {
                Text(zh ? "团队技能 · 教练评分" : "TEAM SKILLS · YOUR RATINGS")
                    .font(.caption2.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                if explains {
                Text(zh ? "每个孩子最近一次的评分（在课上「教练评分」里给出）。全组三分之二做到「大多数时候」，就可以往前走了。"
                        : "Each child's latest word, given in a session's Coach rating. When two thirds of the group are at \"most of the time\", the group is ready to move on.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(standing, id: \.rung) { st in
                    GuideStandingBar(title: Guide.shared.rungLabel(st.rung, age: guide.age, chinese: zh), standing: st)
                }
            }
            .padding(.top, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("guide.teamSkills")
        }
        Button { showingPhaseSheet = true } label: {
            Label(zh ? "阶段计划单" : "Phase sheet", systemImage: "doc.richtext")
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("guide.phaseSheet")
    }

    /// One drill ladder: the skill, the drill the sessions use now, the next
    /// one, and Back / Next.
    private func ladderRow(_ row: GuideFill.SeriesRow, age: String) -> some View {
        let byKey = Dictionary(ActivityLibrary.shared.items.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        let ladder = Guide.shared.slot(for: row.rung, age: age).map { GuideFill.ladder($0, byKey: byKey) } ?? []
        let now = row.level >= 1 && row.level <= ladder.count ? ladder[row.level - 1].displayName : ""
        let next = row.level < ladder.count ? ladder[row.level].displayName : nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(Guide.shared.rungLabel(row.rung, age: age, chinese: zh)).font(.subheadline.weight(.semibold))
                Spacer()
                Text(zh ? "第 \(row.level)/\(row.levels) 步" : "Step \(row.level) of \(row.levels)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityIdentifier("guide.series.level.\(row.rung.id)")
            }
            // A thin track: one tick a step, filled up to the class's step.
            HStack(spacing: 2) {
                ForEach(1...max(row.levels, 1), id: \.self) { i in
                    Capsule().fill(i <= row.level ? Color.accentColor : Color.primary.opacity(0.1)).frame(height: 4)
                }
            }
            Text((zh ? "现在：" : "Now: ") + now).font(.footnote)
            if let next { Text((zh ? "下一步：" : "Next: ") + next).font(.footnote).foregroundStyle(.secondary) }
            HStack(spacing: 8) {
                Button { move(row, -1) } label: { Label(zh ? "退一步" : "Back", systemImage: "chevron.left") }
                    .disabled(row.level <= 1)
                    .accessibilityIdentifier("guide.series.down.\(row.rung.id)")
                Button { move(row, 1) } label: {
                    Label(zh ? "全组已掌握 · 下一步" : "Group has it · Next", systemImage: "chevron.right")
                }
                .buttonStyle(.borderedProminent)
                .disabled(row.level >= row.levels)
                .accessibilityIdentifier("guide.series.up.\(row.rung.id)")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func move(_ row: GuideFill.SeriesRow, _ step: Int) {
        dataManager.moveGuideSeries(programId: program.id, rung: row.rung, by: step, levels: row.levels)
        refresh()
    }

    private func refresh() {
        if let p = dataManager.programs.first(where: { $0.id == program.id }) { program = p }
    }

    private func summary(_ r: SwiftDataManager.GuideFillResult) -> String {
        var parts: [String] = []
        parts.append(zh ? "已填写 \(r.filled) 节课" : "\(r.filled) sessions filled")
        if r.keptPlanned > 0 { parts.append(zh ? "\(r.keptPlanned) 节保留教练的计划" : "\(r.keptPlanned) kept as you planned them") }
        if r.emptyPlaces > 0 { parts.append(zh ? "\(r.emptyPlaces) 处资料库暂缺" : "\(r.emptyPlaces) places not in the library yet") }
        if r.missingSessions > 0 { parts.append(zh ? "本阶段还差 \(r.missingSessions) 节课" : "the phase needs \(r.missingSessions) more sessions on the calendar") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Choosing the pathway

struct GuideFollowSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let onDone: (String) -> Void

    @State private var age = "U10"
    @State private var track = "C"
    @State private var phase = 1
    @State private var replacePlanned = false

    private var zh: Bool { guideChinese }
    private var pathway: Guide.Pathway? { Guide.shared.pathway(age: age, track: track) }
    private var upcoming: [SessionEvent] {
        GuideCurriculum.assign(sessions: dataManager.sessionEvents, programId: program.id, firstNumber: 1).map(\.0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(zh ? "年龄组" : "Age group", selection: $age) {
                        ForEach(guideAges, id: \.self) { Text($0).tag($0) }
                    }
                    Picker(zh ? "级别" : "Track", selection: $track) {
                        ForEach(["C", "B", "A"], id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("guide.track")
                    if let pathway {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Guide.shared.trackTitle(track, chinese: zh)).font(.headline)
                            if pathway.isDraft { GuideDraftBadge() }
                            Text(zh ? "从第 \(pathway.entry) 阶段到第 \(pathway.target) 阶段"
                                    : "From stage \(pathway.entry) to stage \(pathway.target)")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(zh ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text(zh ? "路径" : "Pathway") }

                if let pathway {
                    Section {
                        Picker(zh ? "阶段" : "Phase", selection: $phase) {
                            ForEach(pathway.phases, id: \.phase) { p in
                                Text(zh ? "第 \(p.phase) 阶段 · \(p.purpose(chinese: true))" : "Phase \(p.phase) · \(p.purpose(chinese: false))")
                                    .tag(p.phase)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: { Text(zh ? "从哪个阶段开始" : "Start at") }
                }

                Section {
                    let planned = upcoming.filter { $0.curriculum.totalDrillCount > 0 && !GuideCurriculum.isUntouched($0.curriculum) }.count
                    Text(zh ? "接下来的 \(upcoming.count) 节课从第 \(phase) 阶段起按顺序填写，每阶段20节。"
                            : "The next \(upcoming.count) scheduled sessions fill from phase \(phase) on, in order, 20 a phase.")
                        .font(.subheadline)
                    if planned > 0 {
                        Toggle(zh ? "替换已有的 \(planned) 份计划" : "Replace the \(planned) plans already there", isOn: $replacePlanned)
                            .accessibilityIdentifier("guide.replace")
                    }
                } footer: {
                    Text(zh ? "一个阶段是20节实际上的课：取消或跳过的课不算，计划会顺延。你在某节课里的修改只留在那节课。本班的阶段也会变成指南的阶段：已上过课的阶段原样保留，后面的阶段被替换；不会删除任何课或它的考勤、比赛、笔记。"
                            : "A phase is 20 sessions held: a skipped session does not count and its plan moves on. A change you make in a session stays in that session. The class's phases become the Guide's too: phases with sessions already held stay as they are, the upcoming ones are replaced; no session, attendance, game or note is deleted.")
                }
            }
            .navigationTitle(zh ? "按指南上课" : "Follow the Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(zh ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "开始" : "Follow") {
                        let r = dataManager.followGuide(programId: program.id, age: age, track: track,
                                                        phase: phase, replacePlanned: replacePlanned)
                        var parts = [zh ? "已填写 \(r.filled) 节课" : "\(r.filled) sessions filled"]
                        if r.keptPlanned > 0 { parts.append(zh ? "\(r.keptPlanned) 节保留原计划" : "\(r.keptPlanned) kept as planned") }
                        if r.emptyPlaces > 0 { parts.append(zh ? "\(r.emptyPlaces) 处资料库暂缺" : "\(r.emptyPlaces) places not in the library yet") }
                        if r.missingSessions > 0 { parts.append(zh ? "本阶段还差 \(r.missingSessions) 节课" : "the phase needs \(r.missingSessions) more sessions on the calendar") }
                        onDone(parts.joined(separator: " · "))
                        dismiss()
                    }
                    .disabled(pathway == nil)
                    .accessibilityIdentifier("guide.follow.confirm")
                }
            }
            .onAppear {
                let existing = program.skillTargets?.guide
                let fromProgram = program.ageGroup.rawValue.uppercased()
                age = existing?.age ?? (guideAges.contains(fromProgram) ? fromProgram : (guideAges.first ?? "U10"))
                track = existing?.track ?? "C"
                phase = existing?.phase ?? 1
            }
        }
    }
}

// MARK: - The session's Guide card

/// What a Guide session's plan is made of (2 Dec 2026): its place in the
/// pathway, the plan GuideFill makes for it, and which plan drill is which
/// ladder step — so the plan rows below can say so, instead of a second list.
struct GuideSessionContext {
    let ref: GuideSessionRef
    let pathway: Guide.Pathway
    let plan: GuideFill.Plan
    let programId: UUID?
    /// Plan drill id → the Guide place it fills.
    let byDrill: [UUID: GuideFill.Activity]

    @MainActor
    static func make(_ session: SessionEvent, programs: [Program]) -> GuideSessionContext? {
        guard let ref = session.curriculum.guide,
              let pathway = Guide.shared.pathway(age: ref.age, track: ref.track) else { return nil }
        let program = session.programId.flatMap { id in programs.first { $0.id == id } }
        // Only while the class still follows the Guide: after "Stop following"
        // a filled session kept its bar, had no Generate Plan and offered a
        // "next step" button that did nothing. Its plan stays as it is.
        guard program?.skillTargets?.guide != nil else { return nil }
        let state = program?.skillTargets?.guide?.state ?? GuideFill.ClassState()
        guard let plan = GuideFill.plan(pathway: pathway, phase: ref.phase, session: ref.session, state: state,
                                        library: ActivityLibrary.shared.items) else { return nil }
        var byDrill: [UUID: GuideFill.Activity] = [:]
        for a in plan.blocks.flatMap(\.activities) {
            if let key = a.key { byDrill[ActivityLibrary.drillId(forKey: key)] = a }
        }
        return GuideSessionContext(ref: ref, pathway: pathway, plan: plan, programId: session.programId, byDrill: byDrill)
    }

    var age: String { pathway.age }

    /// The ladder a technical activity climbs (every step the slot names).
    func ladder(_ a: GuideFill.Activity) -> [LibraryActivity] {
        guard let rung = a.rung, let slot = Guide.shared.slot(for: rung, age: age) else { return [] }
        let byKey = Dictionary(ActivityLibrary.shared.items.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        return GuideFill.ladder(slot, byKey: byKey)
    }

    /// Places with nothing in the library yet (shown on the bar; the plan
    /// below cannot show what does not exist).
    var empties: [GuideFill.Activity] { plan.blocks.flatMap(\.activities).filter(\.isEmpty) }

    /// Block 1's small game of the coach's choice, Block 3's teaching points.
    var lookFor: [GuideRung] { plan.blocks.first { $0.id == "game" }?.teachingPoints ?? [] }
}

/// A Guide session's bar at the top of the Plan tab (2 Dec 2026, Luther: the
/// Guide list above the plan repeated it). It says the plan below follows the
/// Guide and holds what only the Guide has: the session sheet, the phase
/// checks and the coach rating. The plan rows carry each drill's ladder step.
struct GuideSessionCard: View {
    @EnvironmentObject private var dataManager: DataManager
    let session: SessionEvent
    let canEdit: Bool
    var onChange: () -> Void = {}
    @State private var showingSheet = false
    @State private var showingRatings = false

    private var zh: Bool { guideChinese }

    var body: some View {
        if let ctx = GuideSessionContext.make(session, programs: dataManager.programs) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 36, height: 36)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(zh ? "按训练指南" : "FOLLOWING THE GUIDE")
                            .font(.caption2.weight(.bold)).tracking(1.1).foregroundStyle(.secondary)
                        Text(zh ? "\(ctx.pathway.age) \(ctx.pathway.track)级 · 第 \(ctx.ref.phase) 阶段 · 第 \(ctx.ref.session)/\(ctx.plan.sessions) 节"
                                : "\(ctx.pathway.age) \(ctx.pathway.track) · Phase \(ctx.ref.phase) · Session \(ctx.ref.session) of \(ctx.plan.sessions)")
                            .font(.headline)
                            .accessibilityIdentifier("guide.session.title")
                    }
                    Spacer(minLength: 4)
                    Button { showingSheet = true } label: {
                        Label(zh ? "课程单" : "Session sheet", systemImage: "doc.richtext")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("guide.sessionSheet")
                }
                Text(zh ? "下面的计划来自训练指南：热身 = 第一部分，技能 = 第二部分，比赛 = 第三部分。每个训练标明它属于哪条技能阶梯、是第几步。"
                        : "The plan below comes from the Guide: Warm-up is Block 1, Skills is Block 2, Game is Block 3. Each drill says which skill ladder it belongs to and which step.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !GuideCurriculum.isUntouched(session.curriculum) {
                    Label(zh ? "这节课的计划你改过：改动只在这节课。" : "You changed this session's plan: the change stays in this session.",
                          systemImage: "pencil.circle")
                        .font(.footnote).foregroundStyle(.orange)
                }
                if !ctx.empties.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zh ? "资料库暂缺：" : "Not in the library yet:")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                        ForEach(Array(ctx.empties.enumerated()), id: \.offset) { _, a in
                            if case .empty(let why) = a.content {
                                Text("· " + (a.rung.map { Guide.shared.rungLabel($0, age: ctx.age, chinese: zh) + " — " } ?? "") + why)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("guide.empty")
                }
                checksView(ref: ctx.ref, pathway: ctx.pathway)
                ratingsView(ref: ctx.ref, pathway: ctx.pathway)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("session.guide")
            .sheet(isPresented: $showingSheet) {
                GuideSessionSheetShare(session: session, plan: ctx.plan, pathway: ctx.pathway)
                    .environmentObject(dataManager)
            }
            .sheet(isPresented: $showingRatings, onDismiss: onChange) {
                GuideRatingSheet(sessionId: session.id, pathway: ctx.pathway, phase: ctx.ref.phase)
                    .environmentObject(dataManager)
            }
        }
    }

    /// PHASE CHECKS: the tracked check drills this session takes (a test
    /// day), each at its rung; the coach can put them in or take them out.
    @ViewBuilder
    private func checksView(ref: GuideSessionRef, pathway: Guide.Pathway) -> some View {
        let areas = ref.checkAreas ?? []
        let phase = pathway.phases.first { $0.phase == ref.phase }
        let rungs = phase.map(GuideCheck.rungs(for:)) ?? []
        if !areas.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Label(zh ? "阶段测试" : "Phase checks", systemImage: "checklist")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                        if ref.calendarTest == true {
                            Text(zh ? "测试周：每 \(Guide.shared.checks.testEveryWeeks) 周一次，不论进行到阶段的哪一节"
                                    : "Test week: every \(Guide.shared.checks.testEveryWeeks) weeks, wherever the class is in its phase")
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("guide.checks.calendar")
                        }
                    }
                    Spacer()
                    if canEdit {
                        Button(zh ? "移除" : "Remove") {
                            dataManager.setGuideChecks(sessionId: session.id, on: false); onChange()
                        }
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("guide.checks.remove")
                    }
                }
                ForEach(rungs.filter { areas.contains($0.area) }, id: \.id) { rung in
                    if let check = GuideCheck.forArea(rung.area) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Guide.shared.rungLabel(rung, age: pathway.age, chinese: zh))
                                .font(.subheadline)
                            Text(check.tracking.summary(chinese: zh))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("guide.check.row")
                    }
                }
                Text(zh ? "暂无及格线：在下面的计划里记录每个学员的成绩，成绩会保存到学员档案。"
                        : "No pass mark yet: log each athlete's result on the plan below; it is kept on their profile.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("guide.checks")
        } else if canEdit, !rungs.isEmpty {
            Button {
                dataManager.setGuideChecks(sessionId: session.id, on: true); onChange()
            } label: {
                Label(zh ? "加入阶段测试" : "Add the phase checks", systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("guide.checks.add")
        }
    }

    /// THE COACH'S RATING: each player on the phase's team rung (and
    /// rebounding), not yet / sometimes / most of the time, given in the
    /// Block 3 game. A summary here; the sheet rates.
    @ViewBuilder
    private func ratingsView(ref: GuideSessionRef, pathway: Guide.Pathway) -> some View {
        if let phase = pathway.phases.first(where: { $0.phase == ref.phase }) {
            let rungs = GuideRatings.rungs(for: phase, age: pathway.age)
            let athletes = GuideRatings.athletes(of: session, programs: dataManager.programs)
            let ratings = session.curriculum.guideRatings
            if !rungs.isEmpty, !athletes.isEmpty, canEdit || !ratings.isEmpty {
                let rated = Set(ratings.filter { athletes.contains($0.athleteId) }.map(\.athleteId)).count
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "person.3.sequence")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zh ? "教练评分" : "Coach rating").font(.subheadline.weight(.semibold))
                        Text(rungs.map { Guide.shared.rungLabel($0, age: pathway.age, chinese: zh) }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(zh ? "已评 \(rated)/\(athletes.count) 名学员 · 暂无及格线"
                                : "\(rated) of \(athletes.count) athletes rated · no pass mark yet")
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityIdentifier("guide.rating.count")
                    }
                    Spacer(minLength: 0)
                    if canEdit {
                        Button(zh ? "评分" : "Rate") { showingRatings = true }
                            .buttonStyle(.bordered)
                            .font(.subheadline.weight(.semibold))
                            .accessibilityIdentifier("guide.rating.open")
                    }
                }
                .padding(10)
                .background(Color.green.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("guide.rating")
            }
        }
    }

}

// MARK: - Rating sheet

/// Rates the group on the phase's team rung(s) and rebounding (2 Dec 2026,
/// redesigned: Luther — one list per skill repeated every child, "almost
/// endless scrolling"). ONE row per child, one compact control per skill side
/// by side; a tap writes at once (setGuideRatings); tapping the chosen word
/// again clears it. On top: what the rating is for and where the group stands.
struct GuideRatingSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let sessionId: UUID
    let pathway: Guide.Pathway
    let phase: Int
    @State private var ratings: [GuideRating] = []
    @State private var loaded = false

    private var zh: Bool { guideChinese }

    private var session: SessionEvent? { dataManager.sessionEvents.first { $0.id == sessionId } }

    private var rungs: [GuideRung] {
        pathway.phases.first { $0.phase == phase }.map { GuideRatings.rungs(for: $0, age: pathway.age) } ?? []
    }

    private var athletes: [Student] {
        guard let session else { return [] }
        let ids = GuideRatings.athletes(of: session, programs: dataManager.programs)
        return ids.compactMap { id in dataManager.students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    private func short(_ rung: GuideRung) -> String {
        Guide.shared.rungLabel(rung, age: pathway.age, chinese: zh)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(zh ? "这是做什么的" : "What this is for")
                            .font(.subheadline.weight(.semibold))
                        Text(zh ? "在第三部分的比赛里看每个孩子能否做到本阶段的团队技能（以及篮板）。你的评价会：记在孩子档案上；汇总成全组的情况，显示在本班的训练指南卡片上；全组三分之二做到「大多数时候」时，提示可以往前走；阶段结束时作为团队技能的检查。没有及格线。"
                                : "In the Block 3 game, watch whether each child does this phase's team skill (and rebounding). Your word: goes on the child's profile; adds up to where the group stands, shown on the class's Guide card; tells you when two thirds of the group are at \"most of the time\" — time to move on; and is the phase's check for team skills. No pass mark.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(rungs, id: \.id) { rung in
                        standingRow(rung)
                    }
                }
                Section {
                    ForEach(athletes, id: \.id) { student in
                        row(student)
                    }
                } header: {
                    Text(zh ? "全组 · 每人一行" : "The group · one row each")
                } footer: {
                    Text(zh ? "再点一次已选的词可清除。" : "Tap the chosen word again to clear it.")
                }
            }
            .navigationTitle(zh ? "教练评分" : "Coach rating")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "完成" : "Done") { dismiss() }
                        .accessibilityIdentifier("guide.rating.done")
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            ratings = session?.curriculum.guideRatings ?? []
            loaded = true
        }
    }

    /// The group on one skill, this session: bar of the three words + unrated.
    private func standingRow(_ rung: GuideRung) -> some View {
        let ids = athletes.map(\.id)
        var st = GuideGroupStanding(rung: rung)
        for id in ids {
            switch GuideRatings.value(ratings, athlete: id, rung: rung.id) {
            case .mostOfTheTime: st.mostOfTheTime += 1
            case .sometimes: st.sometimes += 1
            case .notYet: st.notYet += 1
            case nil: st.unrated += 1
            }
        }
        return GuideStandingBar(title: short(rung), learns: Guide.shared.entry(for: rung)?.learns(chinese: zh), standing: st)
    }

    private func row(_ student: Student) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                StudentAvatarView(student: student, size: 30)
                Text(student.primaryDisplayName).font(.subheadline.weight(.medium))
                if let second = student.secondaryNameLine {
                    Text(second).font(.caption).foregroundStyle(.secondary)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) { controls(student) }
                VStack(alignment: .leading, spacing: 8) { controls(student) }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide.rating.row")
    }

    @ViewBuilder
    private func controls(_ student: Student) -> some View {
        ForEach(rungs, id: \.id) { rung in
            let current = GuideRatings.value(ratings, athlete: student.id, rung: rung.id)
            VStack(alignment: .leading, spacing: 3) {
                if rungs.count > 1 {
                    Text(short(rung)).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    ForEach(GuideRatingValue.allCases, id: \.self) { value in
                        let on = current == value
                        Button {
                            let next: GuideRatingValue? = on ? nil : value
                            ratings = GuideRatings.setting(next, athlete: student.id, rung: rung.id, in: ratings)
                            dataManager.setGuideRatings(sessionId: sessionId, ratings: ratings)
                            HapticFeedback.impact(.light)
                        } label: {
                            Text(value.shortTitle(chinese: zh))
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background(on ? GuideRatingValue.tint(value) : Color.primary.opacity(0.06), in: Capsule())
                                .foregroundStyle(on ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(value.title(chinese: zh))
                        .accessibilityIdentifier("guide.rating.\(value.key)")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }
}

extension GuideRatingValue {
    /// The words on the small buttons.
    func shortTitle(chinese: Bool) -> String {
        switch self {
        case .notYet: return chinese ? "还不会" : "Not yet"
        case .sometimes: return chinese ? "有时" : "Sometimes"
        case .mostOfTheTime: return chinese ? "大多数时候" : "Most"
        }
    }

    static func tint(_ v: GuideRatingValue) -> Color {
        switch v {
        case .notYet: return .orange
        case .sometimes: return .blue
        case .mostOfTheTime: return .green
        }
    }
}

/// One skill's standing in the group: a stacked bar (most · sometimes · not
/// yet · not rated), the counts, and "ready to move on" when it is.
struct GuideStandingBar: View {
    let title: String
    var learns: String? = nil
    let standing: GuideGroupStanding
    private var zh: Bool { guideChinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if standing.ready {
                    Label(zh ? "全组可以往前走" : "Group ready to move on", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                        .accessibilityIdentifier("guide.standing.ready")
                }
            }
            if let learns {
                Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            GeometryReader { geo in
                let total = max(standing.total, 1)
                HStack(spacing: 2) {
                    segment(standing.mostOfTheTime, total, geo.size.width, .green)
                    segment(standing.sometimes, total, geo.size.width, .blue)
                    segment(standing.notYet, total, geo.size.width, .orange)
                    segment(standing.unrated, total, geo.size.width, Color.primary.opacity(0.12))
                }
            }
            .frame(height: 8)
            Text(zh ? "大多数时候 \(standing.mostOfTheTime) · 有时 \(standing.sometimes) · 还不会 \(standing.notYet) · 未评 \(standing.unrated)"
                    : "Most of the time \(standing.mostOfTheTime) · Sometimes \(standing.sometimes) · Not yet \(standing.notYet) · Not rated \(standing.unrated)")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guide.standing")
    }

    @ViewBuilder
    private func segment(_ n: Int, _ total: Int, _ width: CGFloat, _ color: Color) -> some View {
        if n > 0 {
            Capsule().fill(color).frame(width: max(4, width * CGFloat(n) / CGFloat(total) - 2))
        }
    }
}

// MARK: - On the athlete's profile

/// The athlete's Guide ratings (2 Dec 2026): per rung, the latest word, when,
/// and the words before it as dots. Hidden until there is one.
struct GuideRatingsProfileSection: View {
    @EnvironmentObject private var dataManager: DataManager
    let studentId: UUID
    private var zh: Bool { guideChinese }

    var body: some View {
        let rows = GuideRatings.latest(of: studentId, sessions: dataManager.sessionEvents)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label(zh ? "训练指南评分" : "Guide ratings", systemImage: "person.3.sequence")
                    .font(.headline)
                ForEach(rows, id: \.rung) { row in
                    if let latest = row.entries.first {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(label(row.rung, pathway: latest.pathway)).font(.subheadline.weight(.semibold))
                                Text(latest.date.formatted(date: .abbreviated, time: .omitted)
                                     + (row.entries.count > 1 ? (zh ? " · 共 \(row.entries.count) 次" : " · \(row.entries.count) ratings") : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 3) {
                                ForEach(Array(row.entries.prefix(6).reversed().enumerated()), id: \.offset) { _, e in
                                    Circle().fill(color(e.value)).frame(width: 7, height: 7)
                                }
                            }
                            Text(latest.value.title(chinese: zh))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(color(latest.value))
                        }
                    }
                }
                Text(zh ? "第三部分比赛中的教练观察，没有及格线。" : "The coach's word from the Block 3 game. No pass mark.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("athlete.guideRatings")
        }
    }

    private func label(_ rung: GuideRung, pathway: String) -> String {
        let age = String(pathway.split(separator: "-").first ?? "")
        return Guide.shared.rungLabel(rung, age: age, chinese: zh)
    }

    private func color(_ v: GuideRatingValue) -> Color {
        switch v {
        case .notYet: return .orange
        case .sometimes: return .blue
        case .mostOfTheTime: return .green
        }
    }
}
