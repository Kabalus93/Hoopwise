import SwiftUI

// NEW DRILL / EDIT DRILL (LEDGER DRL-070…078): one form, the iPhone's —
// name, kind, level, minutes, players; the description (Return asks AI to
// write the steps, the key points, what it develops and how it could be
// tracked — filling only what is blank or still AI's last answer); WHAT IT
// DEVELOPS (eight rows, kept as the coach's rating only when changed here);
// how it runs and the key points; TRACKING (the kind first, which sets the
// rest up: measure, amount, unit, course, sides, zones on the shot map, the
// skills it speaks for as main or some); a SERIES to join. Edit writes onto a
// copy of the stored drill. A new drill's drawing is added from its page.

struct DrillForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let editing: DrillItem?
    var created: (UUID) -> Void = { _ in }

    @State private var name = ""
    @State private var category: DrillCategory = .skills
    @State private var difficulty: DifficultyLevel = .beginner
    @State private var minutes = 10
    @State private var players = 4
    @State private var description = ""
    @State private var instructions: [String] = []
    @State private var keyPoints: [String] = []
    @State private var skills = AttributeProfile()
    @State private var skillsChanged = false
    @State private var tracking: TrackDefinition?
    @State private var suggestedTracking: TrackDefinition?
    @State private var seriesChoice = ""
    @State private var newSeriesName = ""
    @State private var writing = false
    @State private var lastWritten: DrillWriterResult?
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                basics
                descriptionSection
                skillsSection
                linesSection(tr("How it runs", "怎么练"), $instructions, add: tr("Add a Step", "添加一步"))
                linesSection(tr("Key points", "要点"), $keyPoints, add: tr("Add a Point", "添加要点"))
                trackingSection
                if editing == nil || !(editing?.isLibraryDrill ?? false) { seriesSection }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if writing { ProgressView().controlSize(.small); Text(tr("AI is writing…", "AI 正在写…")).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(editing == nil ? tr("Create Drill", "创建训练") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
                    .accessibilityIdentifier("drillForm.save")
            }
            .padding(14)
        }
        .frame(width: 620, height: 760)
        .onAppear(perform: load)
    }

    // MARK: - Sections

    private var basics: some View {
        Section(editing == nil ? tr("New Drill", "新建训练") : tr("Edit Drill", "编辑训练")) {
            TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("drillForm.name")
            Picker(tr("Kind", "类型"), selection: $category) {
                ForEach(DrillCategory.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker(tr("Level", "难度"), selection: $difficulty) {
                ForEach(DifficultyLevel.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Stepper(tr("\(minutes) min", "\(minutes) 分钟"), value: $minutes, in: 1...60)
            Stepper(tr("\(players) players or more", "至少 \(players) 人"), value: $players, in: 1...20)
        }
    }

    private var descriptionSection: some View {
        Section {
            TextField(tr("Description", "说明"), text: $description, axis: .vertical)
                .lineLimit(3...8)
                .onSubmit(write)
                .accessibilityIdentifier("drillForm.description")
        } header: {
            HStack(spacing: 6) {
                Text(tr("Description", "说明"))
                if writing { ProgressView().controlSize(.mini) }
            }
        } footer: {
            Text(DrillProvider.current.key == nil
                 ? tr("Describe the drill. Add an API key in Settings → AI to generate the steps.", "写下怎么练；在设置里填 AI 的密钥，它就能写步骤。")
                 : tr("Press Return and AI writes the steps, key points and skills from it — only where they are blank.", "按回车，AI 会根据说明写步骤、要点和能力——只填空白处。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var skillsSection: some View {
        Section(tr("What it develops", "训练能力")) {
            ForEach(DrillAttribute.allCases) { a in
                Picker(a.title(chinese: zh), selection: Binding(get: { skills[a] }, set: { skills[a] = $0; skillsChanged = true })) {
                    Text(tr("None", "无")).tag(0)
                    Text(tr("Touched", "涉及")).tag(1)
                    Text(tr("Worked", "练到")).tag(2)
                    Text(tr("Main", "主要")).tag(3)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("drillForm.skill.\(a.rawValue)")
            }
        }
    }

    private func linesSection(_ title: String, _ lines: Binding<[String]>, add: String) -> some View {
        Section(title) {
            ForEach(lines.wrappedValue.indices, id: \.self) { i in
                HStack {
                    Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit()
                    TextField("", text: Binding(get: { lines.wrappedValue.indices.contains(i) ? lines.wrappedValue[i] : "" },
                                                set: { if lines.wrappedValue.indices.contains(i) { lines.wrappedValue[i] = $0 } }), axis: .vertical)
                    Button { lines.wrappedValue.remove(at: i) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                }
            }
            Button(add) { lines.wrappedValue.append("") }
        }
    }

    private var trackingSection: some View {
        Section {
            Toggle(tr("Track results", "记录成绩"), isOn: Binding(get: { tracking != nil }, set: { on in
                tracking = on ? (suggestedTracking ?? TrackKind.shooting.preset(chinese: zh)) : nil
            }))
            .accessibilityIdentifier("drillForm.track")
            if let s = suggestedTracking, tracking == nil {
                HStack {
                    Text(tr("AI suggests tracking: ", "AI 建议记录：") + s.kind.title(chinese: zh)).font(.caption)
                    Button(tr("Use", "采用")) { tracking = s }.controlSize(.small)
                }
            }
            if let t = tracking { trackingRows(t) }
        } header: {
            Text(tr("Tracking", "记录成绩"))
        } footer: {
            Text(tr("Results are logged on the session's plan, compared with the athlete's own and their grade's, and suggest a rating for the skills it speaks for.",
                    "成绩在课程计划里记录，与自己和同年级比较，并为相关能力建议评分。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func trackingRows(_ t: TrackDefinition) -> some View {
        Picker(tr("Kind", "类型"), selection: Binding(get: { t.kind }, set: { tracking = $0.preset(chinese: zh) })) {
            ForEach(TrackKind.allCases) { Text($0.title(chinese: zh)).tag($0) }
        }
        Picker(tr("Measure", "方式"), selection: Binding(get: { t.measure }, set: { m in
            var new = t.kind.preset(measure: m, chinese: zh)
            new.skills = t.skills; new.some = t.some; new.zones = t.zones; new.spots = t.spots
            tracking = new
        })) {
            ForEach(t.kind.measures) { Text(t.kind.measureTitle($0, chinese: zh)).tag($0) }
        }
        if t.measure == .madeOf || t.measure == .inTime {
            Stepper(t.measure == .madeOf ? tr("\(t.amount) shots", "\(t.amount) 次") : tr("\(t.amount) seconds", "\(t.amount) 秒"),
                    value: Binding(get: { t.amount }, set: { tracking?.amount = $0 }),
                    in: t.measure == .madeOf ? 1...500 : 5...1200, step: t.measure == .madeOf ? 1 : 5)
        }
        if t.measure == .inTime || t.measure == .count {
            TextField(tr("What is counted", "数什么"), text: Binding(get: { t.unit }, set: { tracking?.unit = $0 }))
        }
        if t.measure == .count {
            Picker(tr("Better is", "越…越好"), selection: Binding(get: { t.higherIsBetter }, set: { tracking?.higherIsBetter = $0 })) {
                Text(tr("Higher", "越高")).tag(true)
                Text(tr("Lower", "越低")).tag(false)
            }
            .pickerStyle(.segmented)
        }
        if t.kind.usesCourse, t.measure != .count {
            Picker(tr("Course", "距离"), selection: Binding(get: { t.course }, set: { tracking?.course = $0 })) {
                Text(tr("None", "无")).tag(TrackCourse?.none)
                ForEach(TrackCourse.allCases) { Text($0.title(chinese: zh)).tag(Optional($0)) }
            }
        }
        if t.kind.usesShotMap {
            LabeledContent(tr("Shot from", "投篮位置")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 4)], alignment: .leading, spacing: 4) {
                    ForEach(0..<10, id: \.self) { z in
                        let on = t.zones.contains(z)
                        Button(TrackDefinition.zoneShort[zh ? 1 : 0][z]) {
                            if on { tracking?.zones.removeAll { $0 == z } } else { tracking?.zones.append(z) }
                        }
                        .buttonStyle(.bordered)
                        .tint(on ? .accentColor : nil)
                        .controlSize(.small)
                    }
                }
            }
        } else {
            Toggle(tr("Log by side (left / right)", "按左右记录"), isOn: Binding(get: { !t.spots.isEmpty }, set: { on in
                tracking?.spots = on ? (zh ? ["左", "右"] : ["Left", "Right"]) : []
            }))
        }
        LabeledContent(tr("Speaks for", "计入能力")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 4)], alignment: .leading, spacing: 4) {
                ForEach(DrillAttribute.allCases) { a in
                    let main = t.skills.contains(a.rawValue) && !t.some.contains(a.rawValue)
                    let some = t.some.contains(a.rawValue)
                    Button(a.short(chinese: zh) + (main ? " · " + tr("Main", "主要") : some ? " · " + tr("Some", "部分") : "")) {
                        // Off → Main → Some → off.
                        if main { tracking?.some.append(a.rawValue) }
                        else if some { tracking?.skills.removeAll { $0 == a.rawValue }; tracking?.some.removeAll { $0 == a.rawValue } }
                        else { tracking?.skills.append(a.rawValue) }
                    }
                    .buttonStyle(.bordered)
                    .tint(main ? .accentColor : some ? .orange : nil)
                    .controlSize(.small)
                }
            }
        }
    }

    private var seriesSection: some View {
        let all = DrillSeries.all(in: data.drills).filter { !$0.isLibrary }
        return Section {
            Picker(tr("Series", "系列"), selection: $seriesChoice) {
                Text(tr("None", "无")).tag("")
                ForEach(all) { Text($0.displayName).tag($0.id.uuidString) }
                Text(tr("New series…", "新系列…")).tag("new")
            }
            if seriesChoice == "new" {
                TextField(tr("Series name", "系列名称"), text: $newSeriesName)
            }
        } footer: {
            Text(tr("A series is a ladder of drills, easiest first; it joins as the next level. A phase can spread a whole series over its sessions.",
                    "系列是一组由易到难的训练；它会成为下一级。阶段可以把整个系列分到各节课里。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Load, AI, save

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let d = editing else { return }
        name = d.name
        category = d.category
        difficulty = d.difficulty
        minutes = d.durationMinutes
        players = d.minPlayers
        description = d.description
        instructions = d.instructions
        keyPoints = d.keyPoints
        skills = d.attributes
        tracking = d.tracking
    }

    /// AI fills what is blank (or still its own last answer).
    private func write() {
        let provider = DrillProvider.current
        guard let key = provider.key, !description.trimmingCharacters(in: .whitespaces).isEmpty, !writing else { return }
        writing = true
        Task {
            let body = DrillWriter.requestBody(name:name,description:description,minPlayers:players,minutes:minutes)
            let result = try? DrillWriter.parse(await provider.structured(body,key:key))
            writing = false
            guard let result else { return }
            let cleanSteps = instructions.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if cleanSteps.isEmpty || cleanSteps == lastWritten?.instructions { instructions = result.instructions }
            let cleanPoints = keyPoints.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if cleanPoints.isEmpty || cleanPoints == lastWritten?.keyPoints { keyPoints = result.keyPoints }
            if !skillsChanged, let values = result.attributes, values.count == DrillAttribute.allCases.count {
                for (a, v) in zip(DrillAttribute.allCases, values) { skills[a] = max(0, min(3, v)) }
            }
            suggestedTracking = result.tracking?.definition(chinese: zh)
            lastWritten = result
        }
    }

    private func save() {
        let steps = instructions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let points = keyPoints.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var cleaned = tracking
        if var t = cleaned {
            t.spots = t.spots.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if t.spots.count == 1 { t.spots = [] }
            if !t.kind.usesShotMap { t.zones = [] }
            if !t.kind.usesCourse || t.measure == .count { t.course = nil }
            t.some = t.some.filter { t.skills.contains($0) }
            t.unit = t.unit.trimmingCharacters(in: .whitespaces)
            cleaned = t
        }
        if var updated = editing.flatMap({ e in data.drills.first { $0.id == e.id } }) {
            updated.name = trimmedName
            updated.category = category
            updated.difficulty = difficulty
            updated.durationMinutes = minutes
            updated.description = description
            updated.instructions = steps
            updated.keyPoints = points
            updated.minPlayers = players
            updated.tags = DrillItem.tags(updated.tags, tracking: cleaned)
            if skillsChanged { updated.tags = skills.replacing(in: updated.tags, byCoach: true) }
            updated.updatedAt = Date()
            data.updateDrill(updated)
            joinSeries(updated.id)
            dismiss()
        } else {
            let id = UUID()
            var drill = DrillItem(id: id, name: trimmedName, category: category, difficulty: difficulty, durationMinutes: minutes,
                                  description: description, instructions: steps, keyPoints: points, minPlayers: players)
            if !skills.isEmpty { drill.tags = skills.replacing(in: drill.tags, byCoach: skillsChanged) }
            drill.tags = DrillItem.tags(drill.tags, tracking: cleaned)
            data.addDrill(drill)
            joinSeries(id)
            dismiss()
            created(id)
        }
    }

    private func joinSeries(_ drillId: UUID) {
        if seriesChoice == "new" {
            let name = newSeriesName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            let series = DrillSeries(name: name, levels: [drillId])
            data.addDrill(series.applied(to: DrillItem(id: series.id, name: name, category: .skills)))
        } else if let id = UUID(uuidString: seriesChoice),
                  let record = data.drills.first(where: { $0.id == id }),
                  var series = DrillSeries(drill: record), !series.levels.contains(drillId) {
            series.levels.append(drillId)
            data.updateDrill(series.applied(to: record))
        }
    }
}
