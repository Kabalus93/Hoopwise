import SwiftUI

// The Guide's pages on the Mac (LEDGER GDE-004…011): each answers one question,
// in the order a coach asks — which level fits my group (the age), what happens
// across the season (the level), what a session in this phase looks like (the
// phase), which drills and which game teach this skill (the skill). Words on
// screen: "level" for a track, "skill" for a rung, "skill map" for the rung map.

private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// A titled block of a Guide page.
private struct GuideBlock<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.mac(.title3))
            if let subtitle {
                Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.secondary.opacity(0.07)))
        }
    }
}

private func blockMeaning(_ id: String) -> String {
    switch id {
    case "routine":
        tr("Review: skills already learned, each at the step the group has reached; then a small game of the coach's choice.",
           "复习：已经学过的技能，每项按全组所在的那一步练；最后教练自选一个小游戏。")
    case "target":
        tr("New skill: one of the phase's new targets each session, in turn — the drill first, then its game.",
           "新技能：本阶段的新目标每节轮流一个，先练技术，再玩配套的游戏。")
    default:
        tr("Game: the phase's game form, with one team skill for the coach to watch.",
           "比赛：本阶段的比赛形式，教练只看一个团队技能。")
    }
}

// MARK: - An age

struct GuideAgePage: View {
    @EnvironmentObject private var data: DataManager
    @State private var wide = true
    let category: CustomAgeCategory
    let openLevel: (String) -> Void
    let edit: () -> Void
    private let g = Guide.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    GuideAgeChip(category: category, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(category.name).font(.mac(.largeTitle))
                        Text(tr("Ages \(category.minAge)–\(category.maxAge) · \(category.ballSize.displayName) ball · \(category.rimHeight.displayName) rim",
                                "\(category.minAge)–\(category.maxAge) 岁 · \(category.ballSize.displayName) · 篮筐 \(category.rimHeight.displayName)"))
                            .foregroundStyle(.secondary)
                        if let d = category.description, !d.isEmpty { Text(d).font(.callout).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button(tr("Edit…", "编辑…"), action: edit)
                }
                if let age = g.ageId(for: category), let group = g.ageGroup(age) {
                    GuideBlock(title: tr("Which level fits your group?", "哪个级别适合你的组？"),
                               subtitle: tr("Each level is one season's plan. The bar shows where it starts and ends on the skill ladder (8 stages in all).",
                                            "每个级别是一个赛季的计划。条形表示这个级别从技能阶梯（共 8 个阶段）的哪里开始、到哪里结束。")) {
                        if wide {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(["C", "B", "A"], id: \.self) { t in levelCard(age: age, group: group, track: t) }
                            }
                        } else {
                            VStack(spacing: 10) {
                                ForEach(["C", "B", "A"], id: \.self) { t in levelCard(age: age, group: group, track: t) }
                            }
                        }
                    }
                    let columns = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 20)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
                    columns {
                        VStack(alignment: .leading, spacing: 22) {
                            GuideBlock(title: tr("How a season runs", "一个赛季怎么进行")) {
                                GuideSeasonStrip()
                                Text(tr("A phase counts sessions actually held: a twice-a-week class finishes one in 10 weeks, a once-a-week class in 20. A cancelled session does not count.",
                                        "一个阶段按实际上过的课算：一周两次的班 10 周完成，一周一次的班 20 周。取消的课不算。"))
                                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            GuideBlock(title: tr("What a session looks like", "一节课的样子"),
                                       subtitle: tr("\(g.ages.session.minutes) minutes, in three blocks.", "每节课 \(g.ages.session.minutes) 分钟，三部分。")) {
                                GuideSessionBlocks()
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                        VStack(alignment: .leading, spacing: 22) {
                            GuideBlock(title: tr("The rules at this age", "这个年龄的规则")) {
                                rule("sportscourt", tr("Game", "比赛"), zh ? (group.gameFormatZh ?? group.gameFormat) : group.gameFormat)
                                rule("basketball", tr("Equipment", "器材"), group.hoopwiseEquipment)
                                let closed = group.closed.compactMap { g.ages.closedTactics[$0]?.title }
                                if !closed.isEmpty { rule("lock", tr("Not taught yet at this age", "这个年龄还不教"), closed.joined(separator: " · ")) }
                                if let b = group.benchmark { rule("flag.checkered", tr("Outside benchmark", "外部标准"), b) }
                                ForEach(group.notes ?? [], id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
                            }
                            let counts = g.slotCounts(age: age)
                            if counts.total > 0 {
                                GuideBlock(title: tr("The skill map", "技能图"),
                                           subtitle: tr("The eight skills, and how each is taught at this age: which drills, which game.",
                                                        "八项技能，每项在这个年龄怎么教：练哪些训练、玩哪个游戏。")) {
                                    HStack {
                                        Text(tr("\(counts.total) skill stages · \(counts.named) with their drills", "\(counts.total) 项技能阶段 · \(counts.named) 项已有训练"))
                                        Spacer()
                                        Button(tr("Open the Skill Map", "打开技能图")) { openLevel("map") }
                                    }
                                }
                            }
                            let following = data.programs.filter { $0.skillTargets?.guide?.age == age }
                            if !following.isEmpty {
                                GuideBlock(title: tr("Your classes following it", "按指南上课的班")) {
                                    ForEach(following) { p in
                                        if let gc = p.skillTargets?.guide {
                                            HStack {
                                                Text(p.displayName).lineLimit(1)
                                                Spacer()
                                                Text(tr("Level \(gc.track) · phase \(gc.phase)", "\(gc.track)级 · 第 \(gc.phase) 阶段"))
                                                    .font(.callout.weight(.semibold)).foregroundStyle(GuideTint.track(gc.track))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                } else {
                    Text(tr("The Hoopsidian Guide has no rules for this age yet.", "训练指南还没有这个年龄组的规则。"))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 760 } action: { wide = $0 }
        .accessibilityIdentifier("ageCategory.screen")
    }

    private func levelCard(age: String, group: Guide.AgeGroup, track: String) -> some View {
        let span = group.tracks[track] ?? [1, 1]
        let pathway = g.pathway(age: age, track: track)
        return Button { if pathway != nil { openLevel(track) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(track).font(.system(size: 26, weight: .heavy, design: .monospaced)).foregroundStyle(GuideTint.track(track))
                    Spacer()
                    if pathway?.isDraft == true { GuideDraftBadge() }
                }
                Text(g.levelTitle(track, chinese: zh)).font(.headline)
                GuideStageBar(low: span.first ?? 1, high: span.last ?? 1, tint: GuideTint.track(track))
                if let pathway {
                    Text(zh ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                        .font(.callout).foregroundStyle(.secondary).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                    Text(tr("See the season →", "看这个赛季 →")).font(.callout.weight(.semibold)).foregroundStyle(GuideTint.track(track))
                } else {
                    Text(tr("Not written yet", "还没有编写")).font(.callout).foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(GuideTint.track(track).opacity(0.35)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(pathway == nil)
        .accessibilityIdentifier("ageCategory.level.\(track)")
    }

    private func rule(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(value).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Season → 4 phases → 20 sessions → 3 blocks.
struct GuideSeasonStrip: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { steps(down: false) }
            VStack(alignment: .leading, spacing: 8) { steps(down: true) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func steps(down: Bool) -> some View {
        let arrow = Image(systemName: down ? "arrow.down" : "arrow.right").font(.caption).foregroundStyle(.tertiary)
            .padding(.leading, down ? 4 : 0)
        let g = Guide.shared
        Group {
            step("calendar", tr("One season", "一个赛季"), tr("one level", "一个级别"))
            arrow
            step("rectangle.split.2x2", tr("4 phases", "4 个阶段"), tr("each with one purpose", "各有一个目的"))
            arrow
            step("number", tr("\(g.ages.sessionsPerPhase) sessions", "每阶段 \(g.ages.sessionsPerPhase) 节课"), tr("held, per phase", "实际上过的"))
            arrow
            step("square.split.1x2", tr("3 blocks", "每节 3 部分"), tr("of 30 min each", "各 30 分钟"))
        }
    }
    private func step(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.callout.weight(.semibold))
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
        }
    }
}

/// The three blocks of a session, as a proportional bar with what each is for.
struct GuideSessionBlocks: View {
    var body: some View {
        let blocks = Guide.shared.ages.session.blocks
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                    RoundedRectangle(cornerRadius: 4).fill(GuideTint.block(i).opacity(0.85)).frame(height: 10)
                        .frame(maxWidth: .infinity).layoutPriority(Double(b.minutes))
                }
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(GuideTint.block(i)).frame(width: 9, height: 9).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.title(chinese: zh) + tr(" · \(b.minutes) min", " · \(b.minutes) 分钟")).font(.callout.weight(.semibold))
                        Text(blockMeaning(b.id)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - A level: the season as a timeline

struct GuideLevelPage: View {
    let pathway: Guide.Pathway
    let open: (Int) -> Void
    private let g = Guide.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Text(pathway.track).font(.system(size: 40, weight: .heavy, design: .monospaced)).foregroundStyle(GuideTint.track(pathway.track))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(pathway.age) · \(g.levelTitle(pathway.track, chinese: zh))").font(.mac(.title2))
                            if pathway.isDraft { GuideDraftBadge() }
                        }
                    }
                    GuideStageBar(low: pathway.entry, high: pathway.target, tint: GuideTint.track(pathway.track)).frame(maxWidth: 420)
                    Text(zh ? (pathway.summaryZh ?? pathway.summary) : pathway.summary).fixedSize(horizontal: false, vertical: true)
                    if let note = pathway.note { Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                GuideBlock(title: tr("The season, phase by phase", "这个赛季的四个阶段"),
                           subtitle: tr("Each phase is \(g.ages.sessionsPerPhase) sessions with one purpose, a few new skills and a check at the end. Choose one to see its sessions.",
                                        "每个阶段 \(g.ages.sessionsPerPhase) 节课，有一个目的、几项新技能和结束时的检查。选一个看那个阶段的一节课。")) {
                    ForEach(pathway.phases, id: \.phase) { phase in
                        Button { open(phase.phase) } label: { row(phase, last: phase.phase == pathway.phases.last?.phase) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("guideLevel.phase.\(phase.phase)")
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .accessibilityIdentifier("guidePathway.screen")
    }

    private func row(_ phase: Guide.Phase, last: Bool) -> some View {
        let tint = GuideTint.track(pathway.track)
        let first = (phase.phase - 1) * g.ages.sessionsPerPhase + 1
        let end = phase.phase * g.ages.sessionsPerPhase
        let news = phase.targets.filter { $0.again != true }.compactMap { $0.guideRungs.first }
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text("\(phase.phase)").font(.headline.monospacedDigit()).foregroundStyle(.white)
                    .frame(width: 30, height: 30).background(Circle().fill(tint))
                if !last { Rectangle().fill(tint.opacity(0.3)).frame(width: 2).frame(maxHeight: .infinity) }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(phase.purpose(chinese: zh)).font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                Text(tr("Sessions \(first)–\(end)", "第 \(first)–\(end) 节课")).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    if phase.entryTest == true { testTag(tr("Starts with the entry test", "开始：入门测试")) }
                    if phase.exitTest == true { testTag(tr("Ends with the exit test", "结束：结业测试")) }
                }
                if news.isEmpty {
                    Text(tr("No new skill: review and play", "没有新技能：复习和比赛")).font(.callout).foregroundStyle(.secondary)
                } else {
                    FlowLayout(spacing: 6) {
                        ForEach(news, id: \.id) { r in
                            Text(g.rungLabel(r, age: pathway.age, chinese: zh)).font(.caption.weight(.medium))
                                .padding(.horizontal, 8).padding(.vertical, 3).background(tint.opacity(0.12), in: Capsule())
                        }
                    }
                }
            }
            .padding(.bottom, last ? 0 : 16)
        }
        .contentShape(Rectangle())
    }

    private func testTag(_ s: String) -> some View {
        Text(s).font(.caption.weight(.bold)).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.orange.opacity(0.15), in: Capsule()).foregroundStyle(.orange)
    }
}

// MARK: - A phase: one session, block by block

struct GuidePhasePage: View {
    let pathway: Guide.Pathway
    let phase: Guide.Phase
    let openSkill: (GuideRung) -> Void
    let print: () -> Void
    var plan: (() -> Void)? = nil
    private let g = Guide.shared
    private var age: String { pathway.age }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("PHASE \(phase.phase) OF \(pathway.phases.count) · \(pathway.age) \(pathway.track)",
                            "第 \(phase.phase) 阶段 · 共 \(pathway.phases.count) 个 · \(pathway.age) \(pathway.track)级"))
                        .font(.caption.weight(.bold)).tracking(1).foregroundStyle(GuideTint.track(pathway.track))
                    Text(phase.purpose(chinese: zh)).font(.mac(.title2))
                    Text(tr("\(g.ages.sessionsPerPhase) sessions. Below: the three blocks every session of this phase is made of.",
                            "\(g.ages.sessionsPerPhase) 节课。下面是这个阶段里一节课的三部分。")).foregroundStyle(.secondary)
                    if phase.entryTest == true || phase.exitTest == true {
                        Label(testLine, systemImage: "checklist").font(.callout.weight(.semibold)).foregroundStyle(.orange)
                    }
                    HStack {
                        if let plan {
                            Button(tr("Phase Plan…", "阶段计划…"), action: plan)
                                .accessibilityIdentifier("guide.phasePlan")
                        }
                        Button(tr("Phase Sheet…", "阶段计划单…"), action: print)
                    }
                    .padding(.top, 4)
                }
                block(0, "routine", lead: tr("Every session: skills already learned, at the step the group has reached.",
                                             "每节课都练：已经学过的技能，按全组所在的那一步。")) {
                    ForEach(Array(phase.routine.enumerated()), id: \.offset) { _, r in
                        if let rung = r.guideRungs.first { skillLink(rung, note: r.note) }
                    }
                    Text(tr("Then: a small game of the coach's choice.", "然后：教练自选一个小游戏。")).font(.callout).foregroundStyle(.secondary)
                }
                block(1, "target", lead: tr("One new skill each session, in turn: its drill first, then its game.",
                                            "每节课一个新技能，轮流：先练技术，再玩它的游戏。")) {
                    ForEach(Array(phase.targets.enumerated()), id: \.offset) { i, t in
                        if let rung = t.guideRungs.first {
                            skillLink(rung, number: i + 1,
                                      note: [t.covers, t.gamesOnly == true ? tr("Games only", "只玩游戏") : nil].compactMap { $0 }.joined(separator: " · "))
                        }
                    }
                    if let note = phase.targetsNote { Text(note).font(.callout).foregroundStyle(.secondary) }
                }
                block(2, "game", lead: tr("The phase's game form. The coach watches one team skill.", "本阶段的比赛形式。教练只看一个团队技能。")) {
                    Text(phase.game.text)
                    ForEach(phase.game.forms, id: \.self) { f in
                        if let rung = GuideRung(f.rung) { skillLink(rung, note: f.rule) }
                    }
                    let points = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)
                    if !points.isEmpty {
                        Label(tr("Watch for: ", "观察：") + Array(Set(points.map { g.rungLabel($0, age: age, chinese: zh) })).sorted().joined(separator: " · "),
                              systemImage: "eye").font(.callout.weight(.semibold))
                    }
                }
                GuideBlock(title: tr("What to check at the end", "阶段结束时看什么"),
                           subtitle: tr("No pass mark: results are recorded, not judged.", "没有及格线：只记录结果。")) {
                    ForEach(phase.checks(chinese: zh), id: \.self) { Label($0, systemImage: "checkmark.circle") }
                    let measured = GuideCheck.rungs(for: phase)
                    if !measured.isEmpty {
                        Text(tr("Measured with the check drills: ", "用测试练习测量：") + measured.map { g.rungLabel($0, age: age, chinese: zh) }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .accessibilityIdentifier("guidePhase.screen")
    }

    private var testLine: String {
        var parts: [String] = []
        if phase.entryTest == true { parts.append(tr("Session 1 is the entry test", "第一节课做入门测试")) }
        if phase.exitTest == true { parts.append(tr("The last session is the exit test", "最后一节课做结业测试")) }
        return parts.joined(separator: " · ")
    }

    private func block<Content: View>(_ index: Int, _ id: String, lead: String, @ViewBuilder content: () -> Content) -> some View {
        let b = g.ages.session.blocks.first { $0.id == id }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("\(index + 1)").font(.headline.monospacedDigit()).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: 7).fill(GuideTint.block(index)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(b?.title(chinese: zh) ?? id).font(.headline)
                    if let b { Text(tr("\(b.minutes) min", "\(b.minutes) 分钟")).font(.caption).foregroundStyle(.secondary) }
                }
            }
            Text(lead).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.secondary.opacity(0.07)))
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(GuideTint.block(index)).frame(width: 4).padding(.vertical, 12) }
        .accessibilityIdentifier("guidePhase.block.\(id)")
    }

    private func skillLink(_ rung: GuideRung, number: Int? = nil, note: String? = nil) -> some View {
        let ready = g.slot(for: rung, age: age).map { !$0.technical.libraryKeys.isEmpty } ?? false
        return Button { openSkill(rung) } label: {
            HStack(alignment: .top, spacing: 10) {
                if let number {
                    Text("\(number)").font(.caption.weight(.bold).monospacedDigit())
                        .frame(width: 20, height: 20).background(Circle().fill(Color.primary.opacity(0.08)))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.rungLabel(rung, age: age, chinese: zh)).font(.callout.weight(.semibold))
                    if let learns = g.entry(for: rung)?.learns(chinese: zh) {
                        Text(learns).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let note, !note.isEmpty { Text(note).font(.caption).foregroundStyle(.tertiary) }
                }
                Spacer(minLength: 0)
                if !ready { Image(systemName: "circle.dashed").foregroundStyle(.orange).help(tr("Not in the library yet", "资料库暂缺")) }
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The skill map

struct GuideSkillMapPage: View {
    let age: String
    let open: (GuideRung) -> Void
    private let g = Guide.shared

    var body: some View {
        let map = g.slots.first { $0.age == age }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("\(age) skill map", "\(age) 技能图")).font(.mac(.title2))
                    Text(tr("The eight skills, stage by stage. Each tile is how this age teaches that stage: a ladder of drills, easiest first, and one game.",
                            "八项技能，按阶段。每一格是这个年龄怎么教这一阶段：一串由易到难的训练和一个游戏。"))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if map?.draft == true { GuideDraftBadge() }
                }
                ForEach(Guide.areaOrder, id: \.self) { area in
                    let slots = (map?.slots ?? []).filter { $0.guideRungs.first?.area == area }
                    if !slots.isEmpty {
                        GuideBlock(title: g.area(area)?.title(chinese: zh) ?? area) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], spacing: 8) {
                                ForEach(slots, id: \.self) { slot in
                                    if let rung = slot.guideRungs.first {
                                        Button { open(rung) } label: { tile(slot, rung) }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .accessibilityIdentifier("guideRungMap.screen")
    }

    private func tile(_ slot: Guide.Slot, _ rung: GuideRung) -> some View {
        let stages = slot.guideRungs.map(\.stage).sorted()
        let text = stages.first.map { lo in lo == stages.last ? "\(lo)" : "\(lo)–\(stages.last ?? lo)" } ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("Stage \(text)", "第 \(text) 阶段")).font(.callout.weight(.bold))
            if let learns = g.entry(for: rung)?.learns(chinese: zh) {
                Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                state(tr("\(slot.technical.libraryKeys.count) drills", "\(slot.technical.libraryKeys.count) 个训练"), filled: !slot.technical.libraryKeys.isEmpty)
                state(tr("Game", "游戏"), filled: slot.game?.libraryKey != nil, missing: slot.game == nil)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }

    private func state(_ label: String, filled: Bool, missing: Bool = false) -> some View {
        Label(label, systemImage: filled ? "checkmark.circle.fill" : (missing ? "minus.circle" : "circle.dashed"))
            .font(.caption.weight(.semibold))
            .foregroundStyle(filled ? Color.green : (missing ? .secondary : .orange))
    }
}

// MARK: - A skill at an age

struct GuideSkillPage: View {
    @EnvironmentObject private var data: DataManager
    let rung: GuideRung
    let age: String
    let openDrill: (UUID) -> Void
    private let g = Guide.shared

    var body: some View {
        let slot = g.slot(for: rung, age: age)
        let lib = ActivityLibrary.shared.items
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text((g.area(rung.area)?.title(chinese: zh) ?? rung.area).uppercased() + " · \(age)")
                        .font(.caption.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                    Text(g.rungLabel(rung, age: age, chinese: zh)).font(.mac(.title2))
                    if let e = g.entry(for: rung) {
                        Text(tr("What the player learns", "学什么")).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                        Text(e.learns(chinese: zh)).font(.title3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        if let pending = e.detailPending { Text(pending).font(.callout).foregroundStyle(.orange) }
                    }
                    if let closed = g.closedTactic(for: rung, age: age) {
                        Label(tr("Not taught yet at \(age): \(closed)", "\(age) 还不教：\(closed)"), systemImage: "lock").foregroundStyle(.secondary)
                    }
                }
                if let slot {
                    let items = slot.technical.libraryKeys.compactMap { k in lib.first { $0.key == k } }
                    GuideBlock(title: tr("The drill ladder", "训练阶梯"),
                               subtitle: tr("The group starts at step 1 and moves on when most of it can do the step — the coach decides.",
                                            "全组从第 1 步开始，大多数人做到了，教练再让全组进入下一步。")) {
                        if items.isEmpty {
                            Text(slot.technical.gap ?? tr("Not in the library yet", "资料库暂缺")).foregroundStyle(.orange)
                        }
                        ForEach(Array(items.enumerated()), id: \.element.key) { i, item in libraryRow(item, step: i + 1) }
                    }
                    GuideBlock(title: tr("The game", "游戏"),
                               subtitle: tr("Played after the drill: the skill is what wins it.", "练完技术后玩：赢这个游戏靠的就是这项技能。")) {
                        if let game = slot.game {
                            if let key = game.libraryKey, let item = lib.first(where: { $0.key == key }) {
                                libraryRow(item, step: nil)
                            } else {
                                Text(game.name).font(.callout.weight(.medium))
                                Text(tr("Not in the library yet", "资料库暂缺")).font(.callout).foregroundStyle(.orange)
                            }
                            if let note = game.note { Text(note).font(.callout).foregroundStyle(.secondary) }
                        } else {
                            Text(slot.gap ?? tr("No game yet", "暂无游戏")).foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("Where this comes from", "出处")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(slot.technical.text).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        ForEach(slot.technical.sources, id: \.self) { c in
                            Text("· " + citation(c)).font(.caption).foregroundStyle(.tertiary)
                        }
                        if let game = slot.game {
                            Text("· " + citation(Guide.Citation(source: game.source, ref: game.nameSource, page: game.page)))
                                .font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                } else {
                    Text(tr("\(age)'s skill map has no entry for this yet.", "\(age) 的技能图里还没有这一项。")).foregroundStyle(.orange)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .accessibilityIdentifier("guideRung.screen")
    }

    private func citation(_ c: Guide.Citation) -> String {
        var s = g.source(c.source)?.title ?? c.source
        if let ref = c.ref { s += " · \(ref)" }
        if let page = c.page { s += tr(" · p. \(page)", " · 第 \(page) 页") }
        return s
    }

    private func libraryRow(_ item: LibraryActivity, step: Int?) -> some View {
        let drill = data.drills.first { $0.id == item.id }
        return Button { if let drill { openDrill(drill.id) } } label: {
            HStack(spacing: 10) {
                if let step {
                    Text("\(step)").font(.callout.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(Circle().fill(Color.accentColor))
                } else {
                    Image(systemName: "figure.basketball").foregroundStyle(.green).frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName).font(.callout.weight(.medium)).multilineTextAlignment(.leading)
                    Text(itemLine(item)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if drill != nil { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
            }
            .padding(8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(drill == nil)
        .accessibilityIdentifier("guideRung.item")
    }

    private func itemLine(_ item: LibraryActivity) -> String {
        let status: String = switch item.status {
        case "piloted": tr("Piloted", "试用过")
        case "confirmed": tr("Confirmed", "已确认")
        default: tr("Draft", "草稿")
        }
        return item.age.rawValue + " · " + status
    }
}
