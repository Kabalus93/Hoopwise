import SwiftUI

// MARK: - The Guide on the program page and the session plan (1 Dec 2026)
//
// GuideProgramCard: a group class follows a pathway (age · C/B/A), its phase's
// sessions fill from the Guide, the series levels the class has reached, the
// phase sheet. GuideSessionCard: a filled session's three blocks with each
// activity's rung, series level and anything still empty, the session sheet,
// and "the group is ready" to move a series up.

private var guideChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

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
                if guide != nil { menu }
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
            VStack(alignment: .leading, spacing: 6) {
                Text(zh ? "系列练习进度" : "WHERE THE GROUP IS")
                    .font(.caption2.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                ForEach(rows) { row in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title(chinese: zh)).font(.subheadline.weight(.medium))
                            Text(Guide.shared.rungLabel(row.rung, age: guide.age, chinese: zh))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { move(row, -1) } label: { Image(systemName: "minus.circle") }
                            .disabled(row.level <= 1)
                            .accessibilityIdentifier("guide.series.down.\(row.rung.id)")
                        Text(zh ? "第 \(row.level)/\(row.levels) 级" : "Level \(row.level) of \(row.levels)")
                            .font(.footnote.monospacedDigit())
                            .accessibilityIdentifier("guide.series.level.\(row.rung.id)")
                        Button { move(row, 1) } label: { Image(systemName: "plus.circle") }
                            .disabled(row.level >= row.levels)
                            .accessibilityIdentifier("guide.series.up.\(row.rung.id)")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.top, 4)
        }
        Button { showingPhaseSheet = true } label: {
            Label(zh ? "阶段计划单" : "Phase sheet", systemImage: "doc.richtext")
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("guide.phaseSheet")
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
                    Text(zh ? "接下来的 \(upcoming.count) 节课会按这个阶段的第 1–\(max(upcoming.count, 1)) 节填写。"
                            : "The next \(upcoming.count) scheduled sessions fill as this phase's sessions 1–\(max(upcoming.count, 1)).")
                        .font(.subheadline)
                    if planned > 0 {
                        Toggle(zh ? "替换已有的 \(planned) 份计划" : "Replace the \(planned) plans already there", isOn: $replacePlanned)
                            .accessibilityIdentifier("guide.replace")
                    }
                } footer: {
                    Text(zh ? "一个阶段是20节实际上的课：取消或跳过的课不算，计划会顺延。你在某节课里的修改只留在那节课。"
                            : "A phase is 20 sessions held: a skipped class does not count and its plan moves on. A change you make in a session stays in that session.")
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

struct GuideSessionCard: View {
    @EnvironmentObject private var dataManager: DataManager
    let session: SessionEvent
    let canEdit: Bool
    var onChange: () -> Void = {}
    @State private var showingSheet = false

    private var zh: Bool { guideChinese }

    private var context: (ref: GuideSessionRef, pathway: Guide.Pathway, plan: GuideFill.Plan, programId: UUID?)? {
        guard let ref = session.curriculum.guide,
              let pathway = Guide.shared.pathway(age: ref.age, track: ref.track) else { return nil }
        let program = session.programId.flatMap { id in dataManager.programs.first { $0.id == id } }
        let state = program?.skillTargets?.guide?.state ?? GuideFill.ClassState()
        guard let plan = GuideFill.plan(pathway: pathway, phase: ref.phase, session: ref.session, state: state,
                                        library: ActivityLibrary.shared.items) else { return nil }
        return (ref, pathway, plan, session.programId)
    }

    var body: some View {
        if let ctx = context {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zh ? "训练指南" : "GUIDE")
                            .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                        Text(zh ? "\(ctx.pathway.age) \(ctx.pathway.track)级 · 第 \(ctx.ref.phase) 阶段 · 第 \(ctx.ref.session)/\(ctx.plan.sessions) 节"
                                : "\(ctx.pathway.age) \(ctx.pathway.track) · Phase \(ctx.ref.phase) · Session \(ctx.ref.session) of \(ctx.plan.sessions)")
                            .font(.headline)
                            .accessibilityIdentifier("guide.session.title")
                    }
                    Spacer()
                    Button { showingSheet = true } label: {
                        Label(zh ? "课程单" : "Session sheet", systemImage: "doc.richtext")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("guide.sessionSheet")
                }
                if !GuideCurriculum.isUntouched(session.curriculum) {
                    Label(zh ? "这节课的计划你改过：下面是指南原来的安排。" : "You changed this session's plan: below is what the Guide set.",
                          systemImage: "pencil.circle")
                        .font(.footnote).foregroundStyle(.orange)
                }
                checksView(ref: ctx.ref, pathway: ctx.pathway)
                ForEach(ctx.plan.blocks, id: \.id) { block in
                    blockView(block, age: ctx.pathway.age, programId: ctx.programId)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("session.guide")
            .sheet(isPresented: $showingSheet) {
                GuideSessionSheetShare(session: session, plan: ctx.plan, pathway: ctx.pathway)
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
                    Label(zh ? "阶段测试" : "Phase checks", systemImage: "checklist")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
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

    private func blockView(_ block: GuideFill.Block, age: String, programId: UUID?) -> some View {
        let title = Guide.shared.ages.session.blocks.first { $0.id == block.id }?.title(chinese: zh) ?? block.title
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(zh ? "\(block.minutes) 分钟" : "\(block.minutes) min").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(block.activities.enumerated()), id: \.offset) { _, a in
                activityRow(a, age: age, programId: programId)
            }
            if !block.teachingPoints.isEmpty {
                let points = block.teachingPoints.map { Guide.shared.rungLabel($0, age: age, chinese: zh) }
                Text((zh ? "观察重点：" : "Look for: ") + points.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func activityRow(_ a: GuideFill.Activity, age: String, programId: UUID?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(roleWord(a.role))
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(roleColor(a.role).opacity(0.15), in: Capsule())
                .foregroundStyle(roleColor(a.role))
            VStack(alignment: .leading, spacing: 2) {
                switch a.content {
                case .item(let key):
                    let item = ActivityLibrary.shared.items.first { $0.key == key }
                    Text(item?.displayName ?? key).font(.subheadline).lineLimit(2)
                case .empty(let why):
                    Text(why).font(.subheadline).foregroundStyle(.orange)
                        .accessibilityIdentifier("guide.empty")
                case .coachChoice:
                    Text(zh ? "教练自选一个小游戏" : "A small game of your choice").font(.subheadline).foregroundStyle(.secondary)
                }
                Text(detailLine(a, age: age))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if canEdit, let programId, let rung = a.rung, let level = a.seriesLevel, let levels = a.seriesLevels, level < levels {
                Button {
                    dataManager.moveGuideSeries(programId: programId, rung: rung, by: 1, levels: levels)
                    onChange()
                } label: {
                    Image(systemName: "arrow.up.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(zh ? "全组已掌握，进入下一级" : "The group is ready: next level")
                .accessibilityIdentifier("guide.session.levelUp")
            }
        }
    }

    private func detailLine(_ a: GuideFill.Activity, age: String) -> String {
        var parts: [String] = []
        if let rung = a.rung { parts.append(Guide.shared.rungLabel(rung, age: age, chinese: zh)) }
        if let level = a.seriesLevel, let levels = a.seriesLevels {
            parts.append(zh ? "第 \(level)/\(levels) 级" : "level \(level) of \(levels)")
        }
        if let rule = a.rule { parts.append(rule) }
        return parts.joined(separator: " · ")
    }

    private func roleWord(_ role: String) -> String {
        switch role {
        case "technical": return zh ? "技术" : "DRILL"
        case "game": return zh ? "游戏" : "GAME"
        default: return zh ? "小游戏" : "SMALL GAME"
        }
    }

    private func roleColor(_ role: String) -> Color {
        switch role {
        case "technical": return .blue
        case "game": return .green
        default: return .secondary
        }
    }
}
