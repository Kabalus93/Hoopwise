import SwiftUI

// MARK: - Age categories hold the Guide (2 Dec 2026, Luther)
//
// "Put the Guide, the path and phase into the Age category so it can be
// navigated … from here" and "Move Age category here" (the Hub). The age
// categories have their own Hub tile (AgeCategoriesScreen). Opening a category
// shows its own facts and, when the Guide has rules for that age, the Guide:
// the age's rules, the three tracks (C · B · A) each with its pathway, a
// pathway's four phases, a phase's three blocks and checks, and each rung's
// slot (technical work, game, library items, what is still empty). The rung
// map lists every slot of the age. Read-only for now — the Guide is bundled
// (tools/guide/); what "edit" should cover is Luther's call.

private var zhGuide: Bool { LocalizationManager.shared.currentLanguage == .chinese }

extension Guide {
    /// The Guide age group a coach's age category stands for: its short name
    /// ("U10"), else "Under 10" in its name, else the same ages. Nil when the
    /// Guide has no rules for that age (U18, Adult).
    func ageId(for category: CustomAgeCategory) -> String? {
        let short = category.shortName.trimmingCharacters(in: .whitespaces).uppercased()
        if ageGroup(short) != nil { return short }
        let digits = category.name.filter(\.isNumber)
        if !digits.isEmpty, ageGroup("U\(digits)") != nil,
           category.name.localizedCaseInsensitiveContains("under") || category.name.uppercased().hasPrefix("U") {
            return "U\(digits)"
        }
        return ages.groups.first { $0.ages.first == category.minAge && $0.ages.last == category.maxAge }?.id
    }

    /// Slots of `age` whose technical work names a library item, and all slots.
    func slotCounts(age: String) -> (named: Int, total: Int) {
        let map = slots.first { $0.age == age }?.slots ?? []
        return (map.filter { !$0.technical.libraryKeys.isEmpty }.count, map.count)
    }
}

// MARK: - The list (Hub tile)

struct AgeCategoriesScreen: View {
    @EnvironmentObject private var dataManager: DataManager
    @State private var adding = false

    var body: some View {
        List {
            Section {
                ForEach(dataManager.ageCategories.sorted { $0.minAge < $1.minAge }) { category in
                    NavigationLink(destination: AgeCategoryScreen(categoryId: category.id)) {
                        AgeCategoryGuideRow(category: category)
                    }
                    .accessibilityIdentifier("ages.row")
                }
                Button { adding = true } label: {
                    Label(zhGuide ? "添加年龄组" : "Add Age Category", systemImage: "plus.circle.fill")
                        .font(.body.weight(.medium))
                }
                .accessibilityIdentifier("ages.add")
            } footer: {
                Text(zhGuide ? "每个年龄组有自己的训练指南：C、B、A 三个级别，每个级别一条路径，每条路径四个阶段。"
                             : "Each age category carries its part of the HoopWise Guide: three tracks (C · B · A), a pathway for each, four phases in each pathway.")
            }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(zhGuide ? "年龄组" : "Age categories")
        .sheet(isPresented: $adding) { AddEditCategoryView(category: nil) }
        .filmRoomPage()
        .accessibilityIdentifier("ages.screen")
    }
}

/// A centred ≤ 860 pt column on a wide window, as Organization reads.
private struct GuidePageColumn: ViewModifier {
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, FilmRoom.isOn ? 4 : max(20, (width - 860) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private extension View {
    func guidePageColumn() -> some View { modifier(GuidePageColumn()) }
}

/// A category row with its Guide line.
struct AgeCategoryGuideRow: View {
    let category: CustomAgeCategory

    var body: some View {
        HStack(spacing: 12) {
            AgeBadge(shortName: category.shortName, tint: category.color, size: .medium, filled: true)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(category.name).font(.body.weight(.medium)).lineLimit(1)
                    if !category.isActive { OrgInactiveTag() }
                }
                Text(zhGuide ? "\(category.minAge)–\(category.maxAge) 岁 · \(category.ballSize.displayName) · \(category.rimHeight.displayName)"
                             : "Ages \(category.minAge)–\(category.maxAge) · \(category.ballSize.displayName) · \(category.rimHeight.displayName)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Text(guideLine).font(.caption).foregroundStyle(guideColor).lineLimit(1)
            }
        }
    }

    private var age: String? { Guide.shared.ageId(for: category) }
    private var pathwayCount: Int { age.map { a in Guide.shared.pathways.filter { $0.age == a }.count } ?? 0 }

    private var guideLine: String {
        guard age != nil else { return zhGuide ? "指南暂无此年龄组" : "Not in the Guide yet" }
        if pathwayCount == 0 { return zhGuide ? "指南：年龄规则 · 路径尚未编写" : "Guide: age rules · pathways not written yet" }
        return zhGuide ? "指南：\(pathwayCount) 条路径" : "Guide: \(pathwayCount) of 3 pathways"
    }
    private var guideColor: Color { pathwayCount > 0 ? .accentColor : .secondary }
}

// MARK: - One category

struct AgeCategoryScreen: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let categoryId: UUID
    @State private var editing = false

    private var category: CustomAgeCategory? { dataManager.ageCategories.first { $0.id == categoryId } }
    private let g = Guide.shared

    var body: some View {
        List {
            if let category {
                header(category)
                if let age = g.ageId(for: category), let group = g.ageGroup(age) {
                    tracks(age: age, group: group)
                    rules(age: age, group: group)
                    rungMap(age: age)
                    classes(age: age)
                } else {
                    Section {
                        Text(zhGuide ? "训练指南还没有这个年龄组的规则。" : "The HoopWise Guide has no rules for this age yet.")
                            .foregroundStyle(.secondary)
                    } header: { Text(zhGuide ? "训练指南" : "Guide") }
                }
            }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(category?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(zhGuide ? "编辑" : "Edit") { editing = true }
                    .accessibilityIdentifier("ageCategory.edit")
            }
        }
        .sheet(isPresented: $editing) {
            if let category { AddEditCategoryView(category: category).environmentObject(dataManager) }
        }
        .onChange(of: category == nil) { _, gone in if gone { dismiss() } }
        .filmRoomPage()
        .accessibilityIdentifier("ageCategory.screen")
    }

    private func header(_ c: CustomAgeCategory) -> some View {
        Section {
            HStack(spacing: 14) {
                AgeBadge(shortName: c.shortName, tint: c.color, size: .large, filled: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.name).font(.title2.weight(.bold))
                    Text(zhGuide ? "\(c.minAge)–\(c.maxAge) 岁 · \(c.ballSize.displayName) · 篮筐 \(c.rimHeight.displayName)"
                                 : "Ages \(c.minAge)–\(c.maxAge) · \(c.ballSize.displayName) · \(c.rimHeight.displayName) rim")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let d = c.description, !d.isEmpty {
                        Text(d).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func tracks(age: String, group: Guide.AgeGroup) -> some View {
        Section {
            ForEach(["C", "B", "A"], id: \.self) { track in
                let stages = group.tracks[track] ?? []
                if let pathway = g.pathway(age: age, track: track) {
                    NavigationLink(destination: GuidePathwayScreen(pathway: pathway)) {
                        trackRow(track, stages: stages, detail: (zhGuide
                                 ? "\(pathway.phases.count) 个阶段 · \(pathway.phases.count * g.ages.sessionsPerPhase) 节课"
                                 : "\(pathway.phases.count) phases · \(pathway.phases.count * g.ages.sessionsPerPhase) sessions")
                                 + (pathway.isDraft ? (zhGuide ? " · 草稿" : " · draft") : ""),
                                 written: true)
                    }
                    .accessibilityIdentifier("ageCategory.track.\(track)")
                } else {
                    trackRow(track, stages: stages, detail: zhGuide ? "路径尚未编写" : "Pathway not written yet", written: false)
                }
            }
        } header: {
            Text(zhGuide ? "训练指南 · \(age) 路径" : "Guide · \(age) pathways")
        } footer: {
            Text(zhGuide ? "每条路径一个赛季：四个阶段，每阶段 \(g.ages.sessionsPerPhase) 节实际上过的课。"
                         : "A pathway is one season: four phases of \(g.ages.sessionsPerPhase) sessions held.")
        }
    }

    private func trackRow(_ track: String, stages: [Int], detail: String, written: Bool) -> some View {
        HStack(spacing: 12) {
            Text(track)
                .font(.title3.weight(.bold).monospaced())
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(written ? 0.15 : 0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .foregroundStyle(written ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(g.trackTitle(track, chinese: zhGuide)).font(.body.weight(.medium))
                if let lo = stages.first, let hi = stages.last {
                    Text((zhGuide ? "阶梯 \(lo) → \(hi)" : "Stage \(lo) → \(hi)") + " · " + detail)
                        .font(.caption).foregroundStyle(written ? .secondary : .tertiary)
                }
            }
        }
    }

    @ViewBuilder
    private func rules(age: String, group: Guide.AgeGroup) -> some View {
        Section {
            fact(zhGuide ? "比赛形式" : "Game", zhGuide ? (group.gameFormatZh ?? group.gameFormat) : group.gameFormat)
            fact(zhGuide ? "器材" : "Equipment", group.hoopwiseEquipment)
            fact(zhGuide ? "每节课" : "Session",
                 g.ages.session.blocks.map { "\($0.title(chinese: zhGuide)) \($0.minutes)" + (zhGuide ? "分" : "′") }.joined(separator: " · "))
            let closed = group.closed.compactMap { g.ages.closedTactics[$0]?.title }
            if !closed.isEmpty { fact(zhGuide ? "暂不开放" : "Closed at this age", closed.joined(separator: " · ")) }
            if let b = group.benchmark { fact(zhGuide ? "外部标准" : "Benchmark", b) }
            ForEach(group.notes ?? [], id: \.self) { note in
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text(zhGuide ? "年龄规则" : "Age rules") }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline)
        }
    }

    @ViewBuilder
    private func rungMap(age: String) -> some View {
        let counts = g.slotCounts(age: age)
        Section {
            if counts.total > 0 {
                NavigationLink(destination: GuideRungMapScreen(age: age)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zhGuide ? "阶梯图" : "Rung map").font(.body.weight(.medium))
                        Text(zhGuide ? "\(counts.total) 个位置 · \(counts.named) 个已有资料库练习"
                                     : "\(counts.total) slots · \(counts.named) with a library drill")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("ageCategory.rungMap")
            } else {
                Text(zhGuide ? "这个年龄组的阶梯图尚未编写。" : "This age's rung map is not written yet.")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text(zhGuide ? "每个阶梯在这个年龄用哪套技术练习、哪个游戏来教。"
                         : "Which technical work and which game teach each rung at this age.")
        }
    }

    @ViewBuilder
    private func classes(age: String) -> some View {
        let following = dataManager.programs.filter { $0.skillTargets?.guide?.age == age }
        if !following.isEmpty {
            Section {
                ForEach(following) { p in
                    if let gc = p.skillTargets?.guide {
                        HStack {
                            Text(p.displayName).lineLimit(1)
                            Spacer()
                            Text(zhGuide ? "\(gc.track)级 · 第 \(gc.phase) 阶段" : "\(gc.track) · phase \(gc.phase)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text(zhGuide ? "按指南上课的班" : "Classes following it") }
        }
    }
}

// MARK: - A pathway

struct GuidePathwayScreen: View {
    let pathway: Guide.Pathway
    private let g = Guide.shared

    var body: some View {
        List {
            Section {
                if pathway.isDraft { GuideDraftBadge() }
                Text(zhGuide ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                Text(zhGuide ? "阶梯 \(pathway.entry) → \(pathway.target)" : "Stage \(pathway.entry) → \(pathway.target)")
                    .font(.subheadline.weight(.semibold))
                if let note = pathway.note {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text(g.trackTitle(pathway.track, chinese: zhGuide)) }

            Section {
                ForEach(pathway.phases, id: \.phase) { phase in
                    NavigationLink(destination: GuidePhaseScreen(pathway: pathway, phase: phase)) {
                        phaseRow(phase)
                    }
                    .accessibilityIdentifier("guidePathway.phase.\(phase.phase)")
                }
            } header: { Text(zhGuide ? "阶段" : "Phases") }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(pathway.age) \(pathway.track)级" : pathway.title)
        .filmRoomPage()
        .accessibilityIdentifier("guidePathway.screen")
    }

    private func phaseRow(_ phase: Guide.Phase) -> some View {
        let first = (phase.phase - 1) * g.ages.sessionsPerPhase + 1
        let last = phase.phase * g.ages.sessionsPerPhase
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(zhGuide ? "第 \(phase.phase) 阶段" : "Phase \(phase.phase)").font(.body.weight(.semibold))
                if phase.entryTest == true { tag(zhGuide ? "入门测试" : "Entry test") }
                if phase.exitTest == true { tag(zhGuide ? "结业测试" : "Exit test") }
            }
            Text(phase.purpose(chinese: zhGuide)).font(.subheadline)
            Text((zhGuide ? "第 \(first)–\(last) 节 · " : "Sessions \(first)–\(last) · ")
                 + phase.targets.compactMap { $0.guideRungs.first.map { g.rungLabel($0, age: pathway.age, chinese: zhGuide) } }
                    .joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(.vertical, 2)
    }

    private func tag(_ s: String) -> some View {
        Text(s).font(.caption2.weight(.bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.orange.opacity(0.15), in: Capsule())
            .foregroundStyle(.orange)
    }
}

// MARK: - A phase

struct GuidePhaseScreen: View {
    let pathway: Guide.Pathway
    let phase: Guide.Phase
    @State private var showingSheet = false
    private let g = Guide.shared
    private var age: String { pathway.age }

    private func block(_ id: String) -> String {
        guard let b = g.ages.session.blocks.first(where: { $0.id == id }) else { return id }
        return b.title(chinese: zhGuide) + (zhGuide ? " · \(b.minutes) 分钟" : " · \(b.minutes) min")
    }

    var body: some View {
        List {
            Section {
                Text(phase.purpose(chinese: zhGuide)).font(.headline)
                if phase.entryTest == true || phase.exitTest == true {
                    Text(testLine).font(.footnote).foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(Array(phase.targets.enumerated()), id: \.offset) { _, t in
                    if let rung = t.guideRungs.first {
                        NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
                            rungRow(rung, kind: t.again == true ? (zhGuide ? "再练" : "Again") : nil,
                                    lines: [t.covers, t.gamesOnly == true ? (zhGuide ? "只练游戏" : "Games only") : nil, t.reading].compactMap { $0 })
                        }
                    }
                }
                if let note = phase.targetsNote { Text(note).font(.footnote).foregroundStyle(.secondary) }
            } header: { Text(block("target")) } footer: {
                Text(zhGuide ? "每节课一个新目标，轮流进行。" : "One target a session, in turn.")
            }

            Section {
                ForEach(Array(phase.routine.enumerated()), id: \.offset) { _, r in
                    if let rung = r.guideRungs.first {
                        NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
                            rungRow(rung, kind: nil, lines: [r.text, r.note, r.reading].compactMap { $0 })
                        }
                    }
                }
            } header: { Text(block("routine")) } footer: {
                Text(zhGuide ? "教练另加一个自选小游戏。" : "The coach adds a small game of their choice.")
            }

            Section {
                Text(phase.game.text)
                ForEach(phase.game.forms, id: \.self) { f in
                    if let rung = GuideRung(f.rung) {
                        NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
                            rungRow(rung, kind: f.gameOnly == true ? (zhGuide ? "只比赛" : "Game only") : nil,
                                    lines: [f.rule].compactMap { $0 })
                        }
                    }
                }
                let points = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)
                if !points.isEmpty {
                    Text((zhGuide ? "教学重点：" : "Teaching point: ")
                         + points.map { g.rungLabel($0, age: age, chinese: zhGuide) }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text(block("game")) }

            Section {
                ForEach(phase.checks(chinese: zhGuide), id: \.self) { c in
                    Label(c, systemImage: "checkmark.circle").font(.subheadline)
                }
                let measured = GuideCheck.rungs(for: phase)
                if !measured.isEmpty {
                    Text((zhGuide ? "测量：" : "Measured: ")
                         + measured.map { g.rungLabel($0, age: age, chinese: zhGuide) }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text(zhGuide ? "阶段检查" : "Phase checks") } footer: {
                Text(zhGuide ? "没有及格线：只记录结果。" : "No pass mark: results are recorded, not judged.")
            }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(pathway.age) \(pathway.track)级 · 第 \(phase.phase) 阶段"
                                 : "\(pathway.title) · Phase \(phase.phase)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingSheet = true } label: {
                    Label(zhGuide ? "阶段计划单" : "Phase sheet", systemImage: "doc.richtext")
                }
                .accessibilityIdentifier("guidePhase.sheet")
            }
        }
        .sheet(isPresented: $showingSheet) {
            GuidePhaseSheetShare(pathway: pathway, phase: phase.phase)
        }
        .filmRoomPage()
        .accessibilityIdentifier("guidePhase.screen")
    }

    private var testLine: String {
        var parts: [String] = []
        if phase.entryTest == true { parts.append(zhGuide ? "开始时做入门测试" : "Starts with the entry test") }
        if phase.exitTest == true { parts.append(zhGuide ? "结束时做结业测试" : "Ends with the exit test") }
        return parts.joined(separator: " · ")
    }

    private func rungRow(_ rung: GuideRung, kind: String?, lines: [String]) -> some View {
        let slot = g.slot(for: rung, age: age)
        let empty = slot == nil || slot!.technical.libraryKeys.isEmpty || slot!.game?.libraryKey == nil
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(g.rungLabel(rung, age: age, chinese: zhGuide)).font(.body.weight(.medium))
                if let kind {
                    Text(kind).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                if empty {
                    Image(systemName: "circle.dashed").font(.caption).foregroundStyle(.orange)
                        .accessibilityLabel(zhGuide ? "有空缺" : "Something is still empty")
                }
            }
            if let learns = g.entry(for: rung)?.learns(chinese: zhGuide) {
                Text(learns).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(lines, id: \.self) { Text($0).font(.caption).foregroundStyle(.tertiary) }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - The rung map

struct GuideRungMapScreen: View {
    let age: String
    private let g = Guide.shared

    var body: some View {
        let map = g.slots.first { $0.age == age }
        List {
            if let note = map?.note {
                Section { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
            ForEach(Guide.areaOrder, id: \.self) { area in
                let slots = (map?.slots ?? []).filter { $0.guideRungs.first?.area == area }
                if !slots.isEmpty {
                    Section {
                        ForEach(slots, id: \.self) { slot in
                            if let rung = slot.guideRungs.first {
                                NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
                                    GuideSlotSummary(slot: slot, rung: rung, age: age)
                                }
                            }
                        }
                    } header: { Text(g.area(area)?.title(chinese: zhGuide) ?? area) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(age) 阶梯图" : "\(age) rung map")
        .filmRoomPage()
        .accessibilityIdentifier("guideRungMap.screen")
    }
}

private struct GuideSlotSummary: View {
    let slot: Guide.Slot
    let rung: GuideRung
    let age: String
    private let g = Guide.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(g.rungLabel(rung, age: age, chinese: zhGuide)).font(.body.weight(.medium))
            HStack(spacing: 10) {
                state(zhGuide ? "练习" : "Drill", filled: !slot.technical.libraryKeys.isEmpty)
                state(zhGuide ? "游戏" : "Game", filled: slot.game?.libraryKey != nil, missing: slot.game == nil)
            }
        }
    }

    private func state(_ label: String, filled: Bool, missing: Bool = false) -> some View {
        Label(label, systemImage: filled ? "checkmark.circle.fill" : (missing ? "xmark.circle" : "circle.dashed"))
            .font(.caption)
            .foregroundStyle(filled ? Color.green : .orange)
    }
}

// MARK: - A rung at an age

struct GuideRungScreen: View {
    @EnvironmentObject private var dataManager: DataManager
    let rung: GuideRung
    let age: String
    private let g = Guide.shared

    var body: some View {
        let slot = g.slot(for: rung, age: age)
        let lib = ActivityLibrary.shared.items
        List {
            Section {
                if let e = g.entry(for: rung) {
                    Text(e.learns(chinese: zhGuide))
                    if let pending = e.detailPending {
                        Text(pending).font(.footnote).foregroundStyle(.orange)
                    }
                }
                if let closed = g.closedTactic(for: rung, age: age) {
                    Label(zhGuide ? "\(age) 暂不开放：\(closed)" : "Closed at \(age): \(closed)", systemImage: "lock")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text(zhGuide ? "学什么" : "What the player learns") }

            if let slot {
                Section {
                    Text(slot.technical.text).font(.subheadline)
                    ForEach(slot.technical.sources, id: \.self) { c in
                        Text(citation(c)).font(.caption).foregroundStyle(.secondary)
                    }
                    let items = slot.technical.libraryKeys.compactMap { k in lib.first { $0.key == k } }
                    ForEach(items, id: \.key) { item in libraryRow(item) }
                    if items.isEmpty {
                        Text(slot.technical.gap ?? (zhGuide ? "资料库暂缺" : "Not in the library yet"))
                            .font(.subheadline).foregroundStyle(.orange)
                    }
                } header: { Text(zhGuide ? "技术练习" : "Technical work") }

                Section {
                    if let game = slot.game {
                        Text(game.name).font(.subheadline.weight(.medium))
                        Text(citation(Guide.Citation(source: game.source, ref: game.nameSource, page: game.page)))
                            .font(.caption).foregroundStyle(.secondary)
                        if let note = game.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                        if let key = game.libraryKey, let item = lib.first(where: { $0.key == key }) {
                            libraryRow(item)
                        } else {
                            Text(zhGuide ? "资料库暂缺" : "Not in the library yet").font(.subheadline).foregroundStyle(.orange)
                        }
                    } else {
                        Text(slot.gap ?? (zhGuide ? "暂无游戏" : "No game yet")).font(.subheadline).foregroundStyle(.orange)
                    }
                } header: { Text(zhGuide ? "游戏" : "Game") }

                let tagged = g.libraryItems(for: rung, age: age, in: lib)
                    .filter { !slot.technical.libraryKeys.contains($0.key) && $0.key != slot.game?.libraryKey }
                if !tagged.isEmpty {
                    Section {
                        ForEach(tagged, id: \.key) { libraryRow($0) }
                    } header: { Text(zhGuide ? "也标注了这个阶梯" : "Also tagged for this rung") }
                }
            } else {
                Section {
                    Text(zhGuide ? "\(age) 的阶梯图里还没有这个阶梯。" : "\(age)'s rung map has no slot for this rung yet.")
                        .foregroundStyle(.orange)
                }
            }
        }
        .listStyle(.insetGrouped)
        .guidePageColumn()
        .navigationTitle(g.rungLabel(rung, age: age, chinese: zhGuide))
        .navigationBarTitleDisplayMode(.inline)
        .filmRoomPage()
        .accessibilityIdentifier("guideRung.screen")
    }

    private func citation(_ c: Guide.Citation) -> String {
        let title = g.source(c.source)?.title ?? c.source
        var s = title
        if let ref = c.ref { s += " · \(ref)" }
        if let page = c.page { s += zhGuide ? " · 第 \(page) 页" : " · p. \(page)" }
        return s
    }

    @ViewBuilder
    private func libraryRow(_ item: LibraryActivity) -> some View {
        let label = HStack(spacing: 8) {
            Image(systemName: item.role == "game" ? "figure.basketball" : "list.number")
                .foregroundStyle(item.role == "game" ? Color.green : .blue)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName).font(.subheadline)
                Text(itemLine(item)).font(.caption).foregroundStyle(.secondary)
            }
        }
        if let drill = dataManager.drills.first(where: { $0.id == item.id }) {
            NavigationLink(destination: DrillDetailView(drill: drill)) { label }
                .accessibilityIdentifier("guideRung.item")
        } else {
            label
        }
    }

    private func itemLine(_ item: LibraryActivity) -> String {
        var parts: [String] = [item.age.rawValue]
        if let s = item.series {
            parts.append(zhGuide ? "\(s.nameZh ?? s.name) 第 \(s.level) 级" : "\(s.name) level \(s.level)")
        }
        switch item.status {
        case "piloted": parts.append(zhGuide ? "试用过" : "Piloted")
        case "confirmed": parts.append(zhGuide ? "已确认" : "Confirmed")
        default: parts.append(zhGuide ? "草稿" : "Draft")
        }
        return parts.joined(separator: " · ")
    }
}
