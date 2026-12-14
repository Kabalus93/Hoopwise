import SwiftUI

// MARK: - Add drills (PLN-018, PLN-021, PLN-023)

/// The library to pick from: search every word in name and text, narrow by
/// skill, age, block and source; select several rows (⇧/⌘ click, ⌘A) and add
/// them in one step. Space shows the selected drill. Drills already in the
/// plan say so and are not added twice.
struct DrillPickerSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    /// The plan being added to; nil when picking for something else (a
    /// recurring drill over a phase's sessions).
    var session: SessionEvent? = nil
    var block: PlanBlock = .warmup
    let blockTitle: String
    var startSkill: DrillAttribute? = nil
    let onAdd: ([UUID]) -> Void

    @State private var query = ""
    @State private var skill: DrillAttribute?
    @State private var age: ActivityAge?
    @State private var libraryBlock: ActivityBlock?
    @State private var source: Source = .all
    @State private var selection = Set<UUID>()
    @State private var lookingAt: DrillItem?
    @State private var started = false

    enum Source: String, CaseIterable, Identifiable {
        case all, library, personal, tracked, media
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: tr("All drills", "全部训练")
            case .library: tr("Library", "训练库")
            case .personal: tr("Personal", "个人")
            case .tracked: tr("Tracked", "可记录")
            case .media: tr("Media drills", "视频训练")
            }
        }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var inPlan: Set<UUID> {
        guard let c = session?.curriculum else { return [] }
        return Set(c.warmupDrillIds + c.skillDrillIds + c.gameDrillIds)
    }

    private var rows: [DrillItem] {
        data.drills
            .filter { !$0.isHiddenFromLibrary }
            .filter { d in
                switch source {
                case .all: true
                case .library: d.isLibraryDrill
                case .personal: !d.isLibraryDrill && !d.isMediaDrill
                case .tracked: d.tracking != nil || d.trackedShooting != nil
                case .media: d.isMediaDrill
                }
            }
            .filter { d in age.map { a in d.libraryEntry?.age == a } ?? true }
            .filter { d in libraryBlock.map { b in d.libraryEntry?.block == b } ?? true }
            .filter { d in skill.map { d.attributes[$0] >= 2 } ?? true }
            .filter { d in
                query.isEmpty || DrillFinder.typedMatch(query, in: [d.localizedName, d.name, d.localizedDescription]
                                                        + d.localizedInstructions)
            }
            .sorted { a, b in
                if let skill, a.attributes[skill] != b.attributes[skill] { return a.attributes[skill] > b.attributes[skill] }
                return a.localizedName.localizedStandardCompare(b.localizedName) == .orderedAscending
            }
    }

    var body: some View {
        let rows = rows
        let addable = selection.subtracting(inPlan)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(tr("Add to \(blockTitle)", "添加到「\(blockTitle)」")).font(.headline)
                Spacer()
                TextField(tr("Search all drills", "搜索全部训练"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
            }
            .padding(14)
            HStack(spacing: 10) {
                Picker(tr("Skill", "技能"), selection: $skill) {
                    Text(tr("All skills", "全部技能")).tag(DrillAttribute?.none)
                    ForEach(DrillAttribute.allCases) { a in Text(a.title(chinese: zh)).tag(Optional(a)) }
                }
                Picker(tr("Age", "年龄"), selection: $age) {
                    Text(tr("Any age", "任意年龄")).tag(ActivityAge?.none)
                    ForEach(ActivityAge.allCases) { a in Text(a.rawValue).tag(Optional(a)) }
                }
                Picker(tr("Block", "环节"), selection: $libraryBlock) {
                    Text(tr("Any block", "任意环节")).tag(ActivityBlock?.none)
                    ForEach(ActivityBlock.allCases) { b in Text(b.title).tag(Optional(b)) }
                }
                Picker(tr("Source", "来源"), selection: $source) {
                    ForEach(Source.allCases) { s in Text(s.title).tag(s) }
                }
                Spacer()
            }
            .labelsHidden()
            .controlSize(.small)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            Divider()
            if rows.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxHeight: .infinity)
            } else {
                Table(rows, selection: $selection) {
                    TableColumn(tr("Drill", "训练")) { d in
                        HStack(spacing: 6) {
                            Text(d.localizedName)
                            if inPlan.contains(d.id) {
                                Text(tr("In plan", "已在计划中")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .width(min: 200, ideal: 280)
                    TableColumn(tr("Age · Block", "年龄 · 环节")) { d in
                        Text(d.libraryEntry.map { "\($0.age.rawValue) · \($0.block.title)" } ?? tr("Personal", "个人"))
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 100, ideal: 130)
                    TableColumn(tr("Works on", "练习")) { d in
                        Text(d.attributes.main.map { $0.short(chinese: zh) }.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 100, ideal: 170)
                    TableColumn(tr("Min", "分钟")) { d in
                        Text("\(d.durationMinutes)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .width(44)
                }
                .onKeyPress(.space) {
                    guard let id = selection.first, let d = data.drills.first(where: { $0.id == id }) else { return .ignored }
                    lookingAt = d
                    return .handled
                }
                .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
                    let fresh = ids.subtracting(inPlan)
                    if !fresh.isEmpty { onAdd(order(fresh, rows)); dismiss() }
                }
            }
            Divider()
            HStack {
                Text(tr("\(rows.count) drills · Space shows the selected one · double-click adds it", "\(rows.count) 个训练 · 空格查看 · 双击添加"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(addable.isEmpty ? tr("Add", "添加") : tr("Add \(addable.count)", "添加 \(addable.count) 个")) {
                    onAdd(order(addable, rows)); dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(addable.isEmpty)
            }
            .padding(14)
        }
        .frame(minWidth: 760, minHeight: 540)
        .sheet(item: $lookingAt) { drill in
            DrillQuickLook(drill: drill, add: inPlan.contains(drill.id) ? nil : { onAdd([drill.id]); dismiss() })
        }
        .onAppear {
            guard !started else { return }
            started = true
            skill = startSkill
        }
    }

    /// Selected ids in the order the list shows them.
    private func order(_ ids: Set<UUID>, _ rows: [DrillItem]) -> [UUID] {
        rows.map(\.id).filter { ids.contains($0) }
    }
}

// MARK: - A drill, quickly (Space)

/// The drill as it runs: what it is, its steps and key points, the skills it
/// works, its source. Space or Esc closes it.
struct DrillQuickLook: View {
    @Environment(\.dismiss) private var dismiss
    let drill: DrillItem
    /// From the drill picker: adds it to the plan and closes.
    var add: (() -> Void)? = nil
    @State private var step = 0
    @State private var playing = false
    @State private var viewing: DrillMedia?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var photos: [DrillMedia] { DrillDrawingMedia.viewerMedia(drill.media) }

    /// The coach's own drawing first, else the library's diagram.
    private var drawing: (steps: [PlayPlayer.Step], court: JournalCourtKind)? {
        if let own = drill.media.sorted(by: { $0.sortOrder < $1.sortOrder }).lazy.compactMap({ DrillDrawingMedia.drawing(for: $0) }).first {
            return (own.steps.map { PlayPlayer.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) }, own.court)
        }
        if let diagram = drill.libraryEntry?.diagram, !diagram.steps.isEmpty {
            return (diagram.steps.map { PlayPlayer.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) }, diagram.court)
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(drill.localizedName).font(.title2.weight(.semibold)).textSelection(.enabled)
                        Text(meta).foregroundStyle(.secondary)
                    }
                    if let drawing {
                        PlayPlayer(steps: drawing.steps, court: drawing.court, index: $step, playing: $playing)
                            .frame(height: 320)
                            .accessibilityIdentifier("drill.quickLook.drawing")
                    }
                    if drill.isMediaDrill, !drill.clips.isEmpty {
                        ClipsList(owner: .drill(drill.id), canEdit: false)
                    }
                    if !photos.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(photos) { m in
                                    Button { viewing = m } label: { DrillMediaThumb(media: m) }.buttonStyle(.plain)
                                }
                            }
                        }
                        .accessibilityIdentifier("drill.quickLook.media")
                    }
                    if !drill.localizedDescription.isEmpty {
                        Text(drill.localizedDescription).textSelection(.enabled)
                    }
                    if !drill.localizedInstructions.isEmpty {
                        section(tr("How it runs", "怎么练"), drill.localizedInstructions, numbered: true)
                    }
                    if !drill.localizedKeyPoints.isEmpty {
                        section(tr("Key points", "要点"), drill.localizedKeyPoints, numbered: false)
                    }
                    let main = drill.attributes.main
                    if !main.isEmpty {
                        Text(tr("Works on: ", "练习：") + main.map { $0.title(chinese: zh) }.joined(separator: ", "))
                            .foregroundStyle(.secondary)
                    }
                    if let entry = drill.libraryEntry {
                        Text(tr("Source: \(entry.source)", "来源：\(entry.source)")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Spacer()
                if let add {
                    Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(tr("Add to Plan", "加入计划")) { add(); dismiss() }.keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("drill.addToSession")
                } else {
                    Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(12)
        }
        .frame(width: 560, height: drawing == nil && !drill.isMediaDrill && photos.isEmpty ? 560 : 760)
        .sheet(item: $viewing) { DrillMediaViewer(media: $0) }
        .onKeyPress(.space) { dismiss(); return .handled }
    }

    private var meta: String {
        var parts: [String] = []
        if let e = drill.libraryEntry { parts += [e.age.rawValue, e.block.title, e.type.title] }
        parts.append(tr("\(drill.durationMinutes) min", "\(drill.durationMinutes) 分钟"))
        return parts.joined(separator: " · ")
    }

    private func section(_ title: String, _ lines: [String], numbered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(numbered ? "\(i + 1)." : "•").foregroundStyle(.secondary).monospacedDigit()
                    Text(line).textSelection(.enabled)
                }
            }
        }
    }
}

// MARK: - Generate Plan (PLN-007…012)

/// The iPhone's Generate sheet: build it around (the phase's gaps preselected,
/// the athletes' common focus offered), minutes, level, mix, don't repeat,
/// keep what's planned. Everything not part of a generated plan is kept.
struct GeneratePlanSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let session: SessionEvent
    let hasPlan: Bool
    let onGenerate: (DrillPlanGenerator.Options) -> Void

    @State private var skills: Set<DrillAttribute> = []
    @State private var warmup = 20
    @State private var skillsBlock = 30
    @State private var level = 3
    @State private var engineLevel = 3
    @State private var mix: Mix = .auto
    @State private var avoidLast = true
    @State private var keepExisting = false
    @State private var loaded = false

    enum Mix: String, CaseIterable, Identifiable {
        case auto, allNew, balanced, review
        var id: String { rawValue }
        var share: Double? {
            switch self {
            case .auto: nil
            case .allNew: 0
            case .balanced: 0.5
            case .review: 0.8
            }
        }
        var title: String {
            switch self {
            case .auto: tr("Auto", "自动")
            case .allNew: tr("All new", "全新")
            case .balanced: tr("Half", "各半")
            case .review: tr("Mostly review", "以复习为主")
            }
        }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let context = data.planContext(for: session)
        let common = AthleteFocus.common(among: context.enrolledStudents.map(\.id)) { data.athleteFocus($0) }
        VStack(spacing: 0) {
            Form {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(DrillAttribute.allCases) { axis in
                            Toggle(axis.title(chinese: zh), isOn: Binding(
                                get: { skills.contains(axis) },
                                set: { on in if on { skills.insert(axis) } else { skills.remove(axis) } }))
                                .toggleStyle(.button)
                        }
                    }
                    if !common.isEmpty {
                        HStack(spacing: 8) {
                            Text(tr("Athletes' focus:", "学员的练习重点：")).foregroundStyle(.secondary)
                            ForEach(common, id: \.axis) { item in
                                Button(tr("+ \(item.axis.short(chinese: false)) · \(item.athletes) athletes",
                                          "+ \(item.axis.short(chinese: true)) · \(item.athletes) 名学员")) { skills.insert(item.axis) }
                                    .disabled(skills.contains(item.axis))
                            }
                        }
                        .controlSize(.small)
                    }
                } header: {
                    Text(tr("Build it around", "围绕这些技能"))
                } footer: {
                    Text(tr("Preselected: what this phase's plans have covered least.", "预选：这个阶段的计划练得最少的技能。"))
                }

                Section(tr("Time", "时间")) {
                    Stepper(value: $warmup, in: 5...60, step: 5) {
                        LabeledContent(tr("Warm-up", "热身"), value: tr("\(warmup) min", "\(warmup) 分钟"))
                    }
                    if session.sessionType.hasSkillsBlock {
                        Stepper(value: $skillsBlock, in: 5...90, step: 5) {
                            LabeledContent(tr("Skills", "技术"), value: tr("\(skillsBlock) min", "\(skillsBlock) 分钟"))
                        }
                    }
                }

                Section {
                    Picker(tr("Level", "水平"), selection: $level) {
                        ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker(tr("Mix", "搭配"), selection: $mix) {
                        ForEach(Mix.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle(tr("Don't repeat the last session", "不重复上节课的训练"), isOn: $avoidLast)
                    if hasPlan {
                        Toggle(tr("Keep what's planned, fill the rest", "保留已有计划，补齐其余"), isOn: $keepExisting)
                    }
                } footer: {
                    Text(tr("1 leans on younger ages' drills, 5 borrows older ones. The engine's pick: \(engineLevel).",
                            "1 偏向更小年龄段的训练，5 借用更大年龄段的。引擎建议：\(engineLevel)。"))
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(hasPlan ? tr("Regenerate", "重新生成") : tr("Generate", "生成")) {
                    onGenerate(DrillPlanGenerator.Options(
                        warmupMinutes: warmup,
                        skillsMinutes: skillsBlock,
                        level: level == engineLevel ? nil : level,
                        skills: skills,
                        reviewShare: mix.share,
                        keepExisting: hasPlan && keepExisting,
                        avoidLastSession: avoidLast))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 560, height: 600)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let gaps = DrillPlanGenerator.phaseGaps(context)
            skills = Set(gaps.filter { $0.value >= 0.4 }.sorted { $0.value > $1.value }.prefix(2).map(\.key))
            let cur = session.curriculum
            let length = max(30, Int(session.endTime.timeIntervalSince(session.startTime) / 60))
            warmup = cur.warmupMinutes > 0 ? cur.warmupMinutes : length / 3
            skillsBlock = cur.skillsMinutes > 0 ? cur.skillsMinutes : length / 3
            let resolved = DrillPlanGenerator.resolveLevel(program: context.program, students: context.enrolledStudents,
                                                           players: context.players).0
            engineLevel = resolved
            level = resolved
        }
    }
}

// MARK: - Plan balance (inspector; PLN-017, PLN-018)

/// What the plan works on against what the class needs: the eight skills as
/// an octagon (the plan's minutes shared among its drills' skills; ticks for
/// the target), what it leans on, what it neglects.
struct PlanBalanceInspector: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    var onFind: ((DrillAttribute) -> Void)? = nil
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(tr("Plan Balance", "计划平衡")).font(.headline)
                if !session.sessionType.hasSkillsBlock || data.sessionFormat(session) == .privateClient {
                    Text(tr("Not shown for this kind of session.", "这类课程不显示。"))
                        .foregroundStyle(.secondary)
                } else {
                    content
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var content: some View {
        let inputs = data.planBalance(for: session)
        let plan = PlanCoverage.normalized(inputs.minutes)
        OctagonChart(values: plan, target: inputs.target, chinese: zh)
            .frame(height: 230)
        let total = inputs.minutes.values.reduce(0, +)
        if total == 0 {
            Text(tr("Add drills to see what the plan works on.", "添加训练后即可看到计划练什么。")).foregroundStyle(.secondary)
        } else {
            let leans = PlanCoverage.emphasis(inputs.minutes).prefix(3)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Leans on", "侧重")).font(.subheadline.weight(.semibold))
                ForEach(Array(leans), id: \.self) { axis in
                    LabeledContent(axis.title(chinese: zh), value: tr("~\(Int((inputs.minutes[axis] ?? 0).rounded())) min",
                                                                       "约 \(Int((inputs.minutes[axis] ?? 0).rounded())) 分钟"))
                }
            }
        }
        let neglected = PlanCoverage.neglected(plan: inputs.minutes, target: inputs.target)
        if !neglected.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Neglected", "被忽略")).font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                ForEach(neglected, id: \.self) { axis in
                    HStack {
                        Text(axis.title(chinese: zh))
                        Spacer()
                        if let onFind {
                            Button(tr("Find Drills", "找训练")) { onFind(axis) }.controlSize(.small)
                        }
                    }
                }
            }
        }
        if let weakest = inputs.weakest {
            Text(tr("Group's weakest: \(weakest.axis.title(chinese: false)) (avg \(String(format: "%.1f", weakest.average)))",
                    "全组最弱：\(weakest.axis.title(chinese: true))（平均 \(String(format: "%.1f", weakest.average))）"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The eight skills as an octagon: the plan's shape filled, the target as a
/// tick across each spoke it asks for (orange where neglected).
struct OctagonChart: View {
    let values: [DrillAttribute: Double]
    let target: [DrillAttribute: Double]?
    let chinese: Bool

    var body: some View {
        Canvas { ctx, size in
            let axes = DrillAttribute.allCases
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 30
            func point(_ i: Int, _ r: Double) -> CGPoint {
                let angle = -Double.pi / 2 + Double(i) * 2 * .pi / Double(axes.count)
                return CGPoint(x: center.x + cos(angle) * radius * r, y: center.y + sin(angle) * radius * r)
            }
            for ring in [0.5, 1.0] {
                var p = Path()
                for i in axes.indices { i == 0 ? p.move(to: point(i, ring)) : p.addLine(to: point(i, ring)) }
                p.closeSubpath()
                ctx.stroke(p, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
            }
            for i in axes.indices {
                var spoke = Path(); spoke.move(to: center); spoke.addLine(to: point(i, 1))
                ctx.stroke(spoke, with: .color(.secondary.opacity(0.25)), lineWidth: 0.5)
            }
            var shape = Path()
            for (i, a) in axes.enumerated() {
                let r = max(0.12, values[a] ?? 0)
                i == 0 ? shape.move(to: point(i, r)) : shape.addLine(to: point(i, r))
            }
            shape.closeSubpath()
            ctx.fill(shape, with: .color(.accentColor.opacity(0.18)))
            ctx.stroke(shape, with: .color(.accentColor), lineWidth: 1.75)
            if let target {
                let neglected = Set(PlanCoverage.neglected(plan: values, target: target))
                for (i, a) in axes.enumerated() {
                    guard let t = target[a], t >= 0.45 else { continue }
                    let angle = -Double.pi / 2 + Double(i) * 2 * .pi / Double(axes.count)
                    let c = point(i, t)
                    let dx = -sin(angle) * 7, dy = cos(angle) * 7
                    var tick = Path()
                    tick.move(to: CGPoint(x: c.x - dx, y: c.y - dy)); tick.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
                    ctx.stroke(tick, with: .color(neglected.contains(a) ? .orange : .primary.opacity(0.7)),
                               style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
            }
            for (i, a) in axes.enumerated() {
                let p = point(i, 1.22)
                ctx.draw(Text(a.short(chinese: chinese)).font(.caption2).foregroundStyle(.secondary), at: p)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Plan balance", "计划平衡"))
        .accessibilityValue(DrillAttribute.allCases.map { "\($0.short(chinese: chinese)) \(Int(((values[$0] ?? 0) * 100).rounded()))%" }
                                .joined(separator: ", "))
    }
}
