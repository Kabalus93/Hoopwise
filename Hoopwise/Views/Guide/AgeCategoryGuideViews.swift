import SwiftUI

// MARK: - Age categories hold the Guide (2 Dec 2026, Luther)
//
// "Put the Guide, the path and phase into the Age category so it can be
// navigated … from here". REDESIGNED the same day (Luther: "truly a maze to wrap
// one's head around … intentional, structured and aimed towards human
// understanding, in a way that even a coach who is not trained would come to
// understand"). Every page answers ONE question, in the order a coach asks:
//   the list            — which age?
//   a category          — what is this age, which level fits my group, how does
//                         a season run, what does a session look like?
//   a level (pathway)   — what happens across the season? (a timeline of phases)
//   a phase             — what does a session in it look like? (the 3 blocks in
//                         order, in plain words)
//   a skill (rung)      — what does the player learn, which drills in which
//                         order, which game — sources last
//   the skill map       — every skill of the age, stage by stage
// Words on screen: "level" (C · B · A) for a track, "skill" for a rung,
// "skill map" for the rung map. Read-only (the Guide is bundled).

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

    /// "Level C · Beginner" (the words a coach reads for a track).
    func levelTitle(_ track: String, chinese: Bool) -> String {
        let meaning = ages.trackTitles.first { $0.id == track }?.meaning(chinese: chinese) ?? ""
        return chinese ? "\(track)级 · \(meaning)" : "Level \(track) · \(meaning)"
    }
}

// MARK: - Shared pieces

/// A centred column on a wide window.
private struct GuidePageColumn: ViewModifier {
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        content
            // The Mac: a wider column (1240) — its pages lay out side by side.
            // On the Mac the column starts under the page's title, like Organization.
            .contentMargins(.leading, FilmRoom.isOn ? 20 : max(16, (width - 860) / 2), for: .scrollContent)
            .contentMargins(.trailing, FilmRoom.isOn ? max(20, width - 1260) : max(16, (width - 860) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private extension View {
    func guidePageColumn() -> some View { modifier(GuidePageColumn()) }

    /// A quiet card.
    func guideCard() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
    }
}

/// A section title over a card: a short question-like heading and one line.
private struct GuideHeading: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.bold))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
    }
}

/// The 8-stage ladder with a span lit: where a level starts and ends.
struct GuideStageBar: View {
    let low: Int
    let high: Int
    var tint: Color = .accentColor
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                ForEach(1...8, id: \.self) { s in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(s >= low && s <= high ? tint : Color.primary.opacity(0.08))
                        .frame(height: 8)
                }
            }
            HStack {
                Text(zhGuide ? "阶段 1" : "Stage 1").font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Text(zhGuide ? "第 \(low)–\(high) 阶段" : (low == high ? "Stage \(low)" : "Stages \(low)–\(high)"))
                    .font(.caption2.weight(.semibold)).foregroundStyle(tint)
                Spacer()
                Text("8").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zhGuide ? "第 \(low) 到 \(high) 阶段，共 8 阶段" : "Stages \(low) to \(high) of 8")
    }
}

private func trackTint(_ track: String) -> Color {
    switch track {
    case "C": return .green
    case "B": return .blue
    default: return .purple
    }
}

/// How the Guide runs, drawn once: season → 4 phases → 20 sessions → 3 blocks.
private struct GuideStructureStrip: View {
    var body: some View {
        let g = Guide.shared
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { steps(g) }
            VStack(alignment: .leading, spacing: 6) { steps(g) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func steps(_ g: Guide) -> some View {
        step("calendar", zhGuide ? "一个赛季" : "One season", zhGuide ? "一个级别" : "one level")
        arrow
        step("rectangle.split.2x2", zhGuide ? "4 个阶段" : "4 phases", zhGuide ? "各有一个目的" : "each with one purpose")
        arrow
        step("number", zhGuide ? "每阶段 \(g.ages.sessionsPerPhase) 节课" : "\(g.ages.sessionsPerPhase) sessions", zhGuide ? "实际上过的" : "held, per phase")
        arrow
        step("square.split.1x2", zhGuide ? "每节 3 部分" : "3 blocks", zhGuide ? "各 30 分钟" : "of 30 min each")
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
    }

    private func step(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(sub).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

/// The three blocks of a session, as a proportional bar with what each is for.
private struct GuideSessionShape: View {
    var body: some View {
        let blocks = Guide.shared.ages.session.blocks
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(blockTint(i).opacity(0.85))
                        .frame(height: 10)
                        .frame(maxWidth: .infinity)
                        .layoutPriority(Double(b.minutes))
                }
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(blockTint(i)).frame(width: 9, height: 9).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.title(chinese: zhGuide) + (zhGuide ? " · \(b.minutes) 分钟" : " · \(b.minutes) min"))
                            .font(.subheadline.weight(.semibold))
                        Text(blockMeaning(b.id)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

private func blockTint(_ index: Int) -> Color { [Color.teal, .orange, .green][min(index, 2)] }

private func blockMeaning(_ id: String) -> String {
    switch id {
    case "routine":
        return zhGuide ? "复习：已经学过的技能，每项按全组所在的那一步练；最后教练自选一个小游戏。"
                       : "Review: skills already learned, each at the step the group has reached; then a small game of the coach's choice."
    case "target":
        return zhGuide ? "新技能：本阶段的新目标每节轮流一个，先练技术，再玩配套的游戏。"
                       : "New skill: one of the phase's new targets each session, in turn — the drill first, then its game."
    default:
        return zhGuide ? "比赛：本阶段的比赛形式，教练只看一个团队技能。"
                       : "Game: the phase's game form, with one team skill for the coach to watch."
    }
}

// MARK: - The list (Hub tile)

struct AgeCategoriesScreen: View {
    @EnvironmentObject private var dataManager: DataManager
    @State private var adding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(zhGuide ? "每个年龄组都有自己的训练指南" : "Each age has its own Guide")
                        .font(.headline)
                    Text(zhGuide ? "选一个年龄组：看它的规则、C·B·A 三个级别，以及一个赛季怎么进行。"
                                 : "Pick an age: see its rules, its three levels (C · B · A) and how a season runs.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    GuideStructureStrip()
                }
                .guideCard()

                // The Mac: the ages as a grid of cards, not a long stack.
                LazyVGrid(columns: FilmRoom.isOn ? [GridItem(.adaptive(minimum: 380), spacing: 12, alignment: .top)]
                                                 : [GridItem(.flexible())], spacing: 12) {
                    ForEach(dataManager.ageCategories.sorted { $0.minAge < $1.minAge }) { category in
                        NavigationLink(destination: AgeCategoryScreen(categoryId: category.id)) {
                            AgeCategoryGuideRow(category: category)
                                .guideCard()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("ages.row")
                    }
                }
                Button { adding = true } label: {
                    Label(zhGuide ? "添加年龄组" : "Add Age Category", systemImage: "plus.circle.fill")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("ages.add")
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
        .guidePageColumn()
        .navigationTitle(zhGuide ? "年龄组" : "Age categories")
        .sheet(isPresented: $adding) { AddEditCategoryView(category: nil) }
        .filmRoomPage()
        .accessibilityIdentifier("ages.screen")
    }
}

/// A category card in the list: badge, name, ages, and its three levels drawn.
struct AgeCategoryGuideRow: View {
    let category: CustomAgeCategory

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AgeBadge(shortName: category.shortName, tint: category.color, size: .medium, filled: true)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(category.name).font(.headline).lineLimit(1)
                    if !category.isActive { OrgInactiveTag() }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                Text(zhGuide ? "\(category.minAge)–\(category.maxAge) 岁 · \(gameLine)"
                             : "Ages \(category.minAge)–\(category.maxAge) · \(gameLine)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let age, let group = Guide.shared.ageGroup(age) {
                    HStack(spacing: 10) {
                        ForEach(["C", "B", "A"], id: \.self) { t in
                            let span = group.tracks[t] ?? [1, 1]
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t).font(.caption.weight(.bold)).foregroundStyle(trackTint(t))
                                miniBar(span.first ?? 1, span.last ?? 1, trackTint(t))
                            }
                        }
                    }
                    if Guide.shared.pathways.contains(where: { $0.age == age && $0.isDraft }) {
                        Text(zhGuide ? "草稿 · 尚未审核" : "Draft · not yet reviewed").font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                    }
                } else {
                    Text(zhGuide ? "训练指南暂无此年龄组" : "Not in the Guide yet").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private var age: String? { Guide.shared.ageId(for: category) }

    private var gameLine: String {
        if let age, let g = Guide.shared.ageGroup(age) { return zhGuide ? (g.gameFormatZh ?? g.gameFormat) : g.gameFormat }
        return "\(category.ballSize.displayName) · \(category.rimHeight.displayName)"
    }

    private func miniBar(_ lo: Int, _ hi: Int, _ tint: Color) -> some View {
        HStack(spacing: 1.5) {
            ForEach(1...8, id: \.self) { s in
                Capsule().fill(s >= lo && s <= hi ? tint : Color.primary.opacity(0.08)).frame(width: 7, height: 4)
            }
        }
    }
}

// MARK: - One category

struct AgeCategoryScreen: View {
    /// A wide Mac window: two columns under the levels.
    @State private var wide = false
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let categoryId: UUID
    @State private var editing = false

    private var category: CustomAgeCategory? { dataManager.ageCategories.first { $0.id == categoryId } }
    private let g = Guide.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let category {
                    header(category)
                    if let age = g.ageId(for: category), let group = g.ageGroup(age) {
                        levels(age: age, group: group)
                        if wide {
                            // The Mac: how a season and a session run beside
                            // the age's rules, its skills and its classes.
                            HStack(alignment: .top, spacing: 20) {
                                VStack(alignment: .leading, spacing: 12) {
                                    season()
                                    session()
                                }
                                .frame(maxWidth: .infinity, alignment: .top)
                                VStack(alignment: .leading, spacing: 12) {
                                    rules(age: age, group: group)
                                    skills(age: age)
                                    classes(age: age)
                                }
                                .frame(maxWidth: .infinity, alignment: .top)
                            }
                        } else {
                            season()
                            session()
                            rules(age: age, group: group)
                            skills(age: age)
                            classes(age: age)
                        }
                    } else {
                        Text(zhGuide ? "训练指南还没有这个年龄组的规则。" : "The HoopWise Guide has no rules for this age yet.")
                            .foregroundStyle(.secondary).guideCard()
                    }
                }
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
        .guidePageColumn()
        .onGeometryChange(for: Bool.self) { FilmRoom.isOn && $0.size.width >= 1000 } action: { wide = $0 }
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
        HStack(alignment: .center, spacing: 16) {
            AgeBadge(shortName: c.shortName, tint: c.color, size: .large, filled: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(c.name).font(.title.weight(.bold))
                Text(zhGuide ? "\(c.minAge)–\(c.maxAge) 岁 · \(c.ballSize.displayName) · 篮筐 \(c.rimHeight.displayName)"
                             : "Ages \(c.minAge)–\(c.maxAge) · \(c.ballSize.displayName) ball · \(c.rimHeight.displayName) rim")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let d = c.description, !d.isEmpty {
                    Text(d).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .guideCard()
    }

    /// Which level fits my group? Three cards, each with its span drawn.
    @ViewBuilder
    private func levels(age: String, group: Guide.AgeGroup) -> some View {
        GuideHeading(title: zhGuide ? "哪个级别适合你的组？" : "Which level fits your group?",
                     subtitle: zhGuide ? "每个级别是一个赛季的计划。条形表示这个级别从技能阶梯（共 8 个阶段）的哪里开始、到哪里结束。"
                                       : "Each level is one season's plan. The bar shows where it starts and ends on the skill ladder (8 stages in all).")
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 10) { levelCards(age: age, group: group) }
            VStack(spacing: 10) { levelCards(age: age, group: group) }
        }
    }

    @ViewBuilder
    private func levelCards(age: String, group: Guide.AgeGroup) -> some View {
        ForEach(["C", "B", "A"], id: \.self) { track in
            let span = group.tracks[track] ?? [1, 1]
            let pathway = g.pathway(age: age, track: track)
            let card = VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(track).font(.title.weight(.heavy).monospaced()).foregroundStyle(trackTint(track))
                    Spacer()
                    if pathway?.isDraft == true {
                        Image(systemName: "pencil.and.outline").foregroundStyle(.orange)
                            .accessibilityLabel(zhGuide ? "草稿" : "Draft")
                    }
                }
                Text(g.levelTitle(track, chinese: zhGuide)).font(.headline)
                GuideStageBar(low: span.first ?? 1, high: span.last ?? 1, tint: trackTint(track))
                if let pathway {
                    Text(zhGuide ? (pathway.summaryZh ?? pathway.summary) : pathway.summary)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(zhGuide ? "看这个赛季" : "See the season", systemImage: "arrow.right.circle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(trackTint(track))
                } else {
                    Text(zhGuide ? "还没有编写" : "Not written yet").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.filmCard))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(trackTint(track).opacity(0.35), lineWidth: 1))
            if let pathway {
                NavigationLink(destination: GuidePathwayScreen(pathway: pathway)) { card }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ageCategory.track.\(track)")
            } else {
                card
            }
        }
    }

    private func season() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GuideHeading(title: zhGuide ? "一个赛季怎么进行" : "How a season runs")
            VStack(alignment: .leading, spacing: 10) {
                GuideStructureStrip()
                Text(zhGuide ? "一个阶段按实际上过的课算：一周两次的班 10 周完成，一周一次的班 20 周。取消的课不算。"
                             : "A phase counts sessions actually held: a twice-a-week class finishes one in 10 weeks, a once-a-week class in 20. A cancelled session does not count.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .guideCard()
        }
    }

    private func session() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GuideHeading(title: zhGuide ? "一节课的样子" : "What a session looks like",
                         subtitle: zhGuide ? "每节课 \(g.ages.session.minutes) 分钟，三部分。" : "\(g.ages.session.minutes) minutes, in three blocks.")
            GuideSessionShape().guideCard()
        }
    }

    @ViewBuilder
    private func rules(age: String, group: Guide.AgeGroup) -> some View {
        GuideHeading(title: zhGuide ? "这个年龄的规则" : "The rules at this age")
        VStack(alignment: .leading, spacing: 10) {
            ruleRow("sportscourt", zhGuide ? "比赛" : "Game", zhGuide ? (group.gameFormatZh ?? group.gameFormat) : group.gameFormat)
            ruleRow("basketball", zhGuide ? "器材" : "Equipment", group.hoopwiseEquipment)
            let closed = group.closed.compactMap { g.ages.closedTactics[$0]?.title }
            if !closed.isEmpty {
                ruleRow("lock", zhGuide ? "这个年龄还不教" : "Not taught yet at this age", closed.joined(separator: " · "))
            }
            if let b = group.benchmark { ruleRow("flag.checkered", zhGuide ? "外部标准" : "Outside benchmark", b) }
            ForEach(group.notes ?? [], id: \.self) { note in
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .guideCard()
    }

    private func ruleRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private func skills(age: String) -> some View {
        let counts = g.slotCounts(age: age)
        if counts.total > 0 {
            GuideHeading(title: zhGuide ? "技能图" : "The skill map",
                         subtitle: zhGuide ? "八项技能，每项在这个年龄怎么教：练哪些训练、玩哪个游戏。"
                                           : "The eight skills, and how each is taught at this age: which drills, which game.")
            NavigationLink(destination: GuideRungMapScreen(age: age)) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zhGuide ? "打开技能图" : "Open the skill map").font(.headline)
                        Text(zhGuide ? "\(counts.total) 项技能阶段 · \(counts.named) 项已有训练"
                                     : "\(counts.total) skill stages · \(counts.named) with their drills")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .guideCard()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ageCategory.rungMap")
        }
    }

    @ViewBuilder
    private func classes(age: String) -> some View {
        let following = dataManager.programs.filter { $0.skillTargets?.guide?.age == age }
        if !following.isEmpty {
            GuideHeading(title: zhGuide ? "按指南上课的班" : "Your classes following it")
            VStack(alignment: .leading, spacing: 8) {
                ForEach(following) { p in
                    if let gc = p.skillTargets?.guide {
                        HStack {
                            Text(p.displayName).lineLimit(1)
                            Spacer()
                            Text(zhGuide ? "\(gc.track)级 · 第 \(gc.phase) 阶段" : "Level \(gc.track) · phase \(gc.phase)")
                                .font(.caption.weight(.semibold)).foregroundStyle(trackTint(gc.track))
                        }
                    }
                }
            }
            .guideCard()
        }
    }
}

// MARK: - A level (pathway): the season as a timeline

struct GuidePathwayScreen: View {
    let pathway: Guide.Pathway
    private let g = Guide.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Text(pathway.track).font(.largeTitle.weight(.heavy).monospaced()).foregroundStyle(trackTint(pathway.track))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(pathway.age) · \(g.levelTitle(pathway.track, chinese: zhGuide))").font(.title3.weight(.bold))
                            if pathway.isDraft { GuideDraftBadge() }
                        }
                    }
                    GuideStageBar(low: pathway.entry, high: pathway.target, tint: trackTint(pathway.track))
                    Text(zhGuide ? (pathway.summaryZh ?? pathway.summary) : pathway.summary).font(.subheadline)
                    if let note = pathway.note {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .guideCard()

                GuideHeading(title: zhGuide ? "这个赛季的四个阶段" : "The season, phase by phase",
                             subtitle: zhGuide ? "每个阶段 \(g.ages.sessionsPerPhase) 节课，有一个目的、几项新技能和结束时的检查。点开看那个阶段的一节课。"
                                               : "Each phase is \(g.ages.sessionsPerPhase) sessions with one purpose, a few new skills and a check at the end. Open one to see its sessions.")
                VStack(spacing: 0) {
                    ForEach(pathway.phases, id: \.phase) { phase in
                        NavigationLink(destination: GuidePhaseScreen(pathway: pathway, phase: phase)) {
                            timelineRow(phase, last: phase.phase == pathway.phases.last?.phase)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guidePathway.phase.\(phase.phase)")
                    }
                }
                .guideCard()
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(pathway.age) \(pathway.track)级" : "\(pathway.age) · Level \(pathway.track)")
        .navigationBarTitleDisplayMode(.inline)
        .filmRoomPage()
        .accessibilityIdentifier("guidePathway.screen")
    }

    private func timelineRow(_ phase: Guide.Phase, last: Bool) -> some View {
        let tint = trackTint(pathway.track)
        let first = (phase.phase - 1) * g.ages.sessionsPerPhase + 1
        let end = phase.phase * g.ages.sessionsPerPhase
        let news = phase.targets.filter { $0.again != true }.compactMap { $0.guideRungs.first }
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text("\(phase.phase)")
                    .font(.headline.monospacedDigit()).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(tint))
                if !last { Rectangle().fill(tint.opacity(0.3)).frame(width: 2).frame(maxHeight: .infinity) }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(phase.purpose(chinese: zhGuide)).font(.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                Text(zhGuide ? "第 \(first)–\(end) 节课" : "Sessions \(first)–\(end)").font(.caption).foregroundStyle(.secondary)
                if phase.entryTest == true || phase.exitTest == true {
                    HStack(spacing: 6) {
                        if phase.entryTest == true { testTag(zhGuide ? "开始：入门测试" : "Starts with the entry test") }
                        if phase.exitTest == true { testTag(zhGuide ? "结束：结业测试" : "Ends with the exit test") }
                    }
                }
                if !news.isEmpty {
                    Text(zhGuide ? "这个阶段练的技能" : "Skills this phase works on").font(.caption2.weight(.bold)).foregroundStyle(.secondary).padding(.top, 2)
                    FlowLayout(spacing: 6) {
                        ForEach(news, id: \.id) { r in
                            Text(g.rungLabel(r, age: pathway.age, chinese: zhGuide))
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(tint.opacity(0.12), in: Capsule())
                        }
                    }
                } else {
                    Text(zhGuide ? "没有新技能：复习和比赛" : "No new skill: review and play").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, last ? 0 : 18)
        }
        .contentShape(Rectangle())
    }

    private func testTag(_ s: String) -> some View {
        Text(s).font(.caption2.weight(.bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.orange.opacity(0.15), in: Capsule())
            .foregroundStyle(.orange)
    }
}

// MARK: - A phase: one session, block by block

struct GuidePhaseScreen: View {
    let pathway: Guide.Pathway
    let phase: Guide.Phase
    @State private var showingSheet = false
    private let g = Guide.shared
    private var age: String { pathway.age }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(zhGuide ? "第 \(phase.phase) 阶段 · 共 \(pathway.phases.count) 个" : "PHASE \(phase.phase) OF \(pathway.phases.count)")
                        .font(.caption.weight(.bold)).tracking(1).foregroundStyle(trackTint(pathway.track))
                    Text(phase.purpose(chinese: zhGuide)).font(.title2.weight(.bold))
                    Text(zhGuide ? "\(g.ages.sessionsPerPhase) 节课。下面是这个阶段里一节课的三部分。"
                                 : "\(g.ages.sessionsPerPhase) sessions. Below: the three blocks every session of this phase is made of.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if phase.entryTest == true || phase.exitTest == true {
                        Label(testLine, systemImage: "checklist").font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                    }
                    Button { showingSheet = true } label: {
                        Label(zhGuide ? "阶段计划单（可打印）" : "Phase sheet (printable)", systemImage: "doc.richtext")
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                    .accessibilityIdentifier("guidePhase.sheet")
                }
                .guideCard()

                blockCard(index: 0, id: "routine",
                          lead: zhGuide ? "每节课都练：已经学过的技能，按全组所在的那一步。" : "Every session: skills already learned, at the step the group has reached.") {
                    ForEach(Array(phase.routine.enumerated()), id: \.offset) { _, r in
                        if let rung = r.guideRungs.first { skillLink(rung, note: r.note) }
                    }
                    Text(zhGuide ? "然后：教练自选一个小游戏。" : "Then: a small game of the coach's choice.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                blockCard(index: 1, id: "target",
                          lead: zhGuide ? "每节课一个新技能，轮流：先练技术，再玩它的游戏。" : "One new skill each session, in turn: its drill first, then its game.") {
                    ForEach(Array(phase.targets.enumerated()), id: \.offset) { i, t in
                        if let rung = t.guideRungs.first {
                            skillLink(rung, number: i + 1,
                                      note: [t.covers, t.gamesOnly == true ? (zhGuide ? "只玩游戏" : "Games only") : nil].compactMap { $0 }.joined(separator: " · ").nilIfEmpty)
                        }
                    }
                    if let note = phase.targetsNote { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
                blockCard(index: 2, id: "game",
                          lead: zhGuide ? "本阶段的比赛形式。教练只看一个团队技能。" : "The phase's game form. The coach watches one team skill.") {
                    Text(phase.game.text).font(.subheadline)
                    ForEach(phase.game.forms, id: \.self) { f in
                        if let rung = GuideRung(f.rung) { skillLink(rung, note: f.rule) }
                    }
                    let points = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)
                    if !points.isEmpty {
                        Label((zhGuide ? "观察：" : "Watch for: ")
                              + Array(Set(points.map { g.rungLabel($0, age: age, chinese: zhGuide) })).sorted().joined(separator: " · "),
                              systemImage: "eye")
                            .font(.footnote.weight(.semibold))
                    }
                }

                GuideHeading(title: zhGuide ? "阶段结束时看什么" : "What to check at the end",
                             subtitle: zhGuide ? "没有及格线：只记录结果。" : "No pass mark: results are recorded, not judged.")
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(phase.checks(chinese: zhGuide), id: \.self) { c in
                        Label(c, systemImage: "checkmark.circle").font(.subheadline)
                    }
                    let measured = GuideCheck.rungs(for: phase)
                    if !measured.isEmpty {
                        Text((zhGuide ? "用测试练习测量：" : "Measured with the check drills: ")
                             + measured.map { g.rungLabel($0, age: age, chinese: zhGuide) }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .guideCard()
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(pathway.age) \(pathway.track)级 · 第 \(phase.phase) 阶段" : "\(pathway.age) \(pathway.track) · Phase \(phase.phase)")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSheet) {
            GuidePhaseSheetShare(pathway: pathway, phase: phase.phase)
        }
        .filmRoomPage()
        .accessibilityIdentifier("guidePhase.screen")
    }

    private var testLine: String {
        var parts: [String] = []
        if phase.entryTest == true { parts.append(zhGuide ? "第一节课做入门测试" : "Session 1 is the entry test") }
        if phase.exitTest == true { parts.append(zhGuide ? "最后一节课做结业测试" : "The last session is the exit test") }
        return parts.joined(separator: " · ")
    }

    private func blockCard<Content: View>(index: Int, id: String, lead: String, @ViewBuilder content: () -> Content) -> some View {
        let b = g.ages.session.blocks.first { $0.id == id }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("\(index + 1)")
                    .font(.headline.monospacedDigit()).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(blockTint(index)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(b?.title(chinese: zhGuide) ?? id).font(.headline)
                    if let b { Text(zhGuide ? "\(b.minutes) 分钟" : "\(b.minutes) min").font(.caption).foregroundStyle(.secondary) }
                }
            }
            Text(lead).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .guideCard()
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(blockTint(index)).frame(width: 4).padding(.vertical, 14)
        }
    }

    private func skillLink(_ rung: GuideRung, number: Int? = nil, note: String? = nil) -> some View {
        let slot = g.slot(for: rung, age: age)
        let ready = slot.map { !$0.technical.libraryKeys.isEmpty } ?? false
        return NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
            HStack(alignment: .top, spacing: 10) {
                if let number {
                    Text("\(number)").font(.caption.weight(.bold).monospacedDigit())
                        .frame(width: 20, height: 20).background(Circle().fill(Color.primary.opacity(0.08)))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.rungLabel(rung, age: age, chinese: zhGuide)).font(.subheadline.weight(.semibold))
                    if let learns = g.entry(for: rung)?.learns(chinese: zhGuide) {
                        Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let note { Text(note).font(.caption).foregroundStyle(.tertiary) }
                }
                Spacer(minLength: 0)
                if !ready {
                    Image(systemName: "circle.dashed").foregroundStyle(.orange)
                        .accessibilityLabel(zhGuide ? "资料库暂缺" : "Not in the library yet")
                }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The skill map

struct GuideRungMapScreen: View {
    let age: String
    private let g = Guide.shared

    var body: some View {
        let map = g.slots.first { $0.age == age }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(zhGuide ? "\(age) 技能图" : "\(age) skill map").font(.title2.weight(.bold))
                    Text(zhGuide ? "八项技能，按阶段。每一格是这个年龄怎么教这一阶段：一串由易到难的训练和一个游戏。点开看。"
                                 : "The eight skills, stage by stage. Each tile is how this age teaches that stage: a ladder of drills, easiest first, and one game. Open one to see them.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if map?.draft == true { GuideDraftBadge() }
                }
                .guideCard()
                ForEach(Guide.areaOrder, id: \.self) { area in
                    let slots = (map?.slots ?? []).filter { $0.guideRungs.first?.area == area }
                    if !slots.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(g.area(area)?.title(chinese: zhGuide) ?? area).font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                                ForEach(slots, id: \.self) { slot in
                                    if let rung = slot.guideRungs.first {
                                        NavigationLink(destination: GuideRungScreen(rung: rung, age: age)) {
                                            GuideSlotSummary(slot: slot, rung: rung, age: age)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .guideCard()
                    }
                }
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
        .guidePageColumn()
        .navigationTitle(zhGuide ? "\(age) 技能图" : "\(age) skill map")
        .navigationBarTitleDisplayMode(.inline)
        .filmRoomPage()
        .accessibilityIdentifier("guideRungMap.screen")
    }
}

/// One skill stage as a tile: stage, drills count, game.
private struct GuideSlotSummary: View {
    let slot: Guide.Slot
    let rung: GuideRung
    let age: String
    private let g = Guide.shared

    var body: some View {
        let stages = slot.guideRungs.map(\.stage).sorted()
        VStack(alignment: .leading, spacing: 6) {
            Text(zhGuide ? "第 \(stageText(stages)) 阶段" : "Stage \(stageText(stages))")
                .font(.subheadline.weight(.bold))
            if let learns = g.entry(for: rung)?.learns(chinese: zhGuide) {
                Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                state(zhGuide ? "\(slot.technical.libraryKeys.count) 个训练" : "\(slot.technical.libraryKeys.count) drills",
                      filled: !slot.technical.libraryKeys.isEmpty)
                state(zhGuide ? "游戏" : "Game", filled: slot.game?.libraryKey != nil, missing: slot.game == nil)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func stageText(_ s: [Int]) -> String {
        guard let lo = s.first, let hi = s.last else { return "" }
        return lo == hi ? "\(lo)" : "\(lo)–\(hi)"
    }

    private func state(_ label: String, filled: Bool, missing: Bool = false) -> some View {
        Label(label, systemImage: filled ? "checkmark.circle.fill" : (missing ? "minus.circle" : "circle.dashed"))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(filled ? Color.green : (missing ? .secondary : .orange))
    }
}

// MARK: - A skill at an age

struct GuideRungScreen: View {
    @EnvironmentObject private var dataManager: DataManager
    let rung: GuideRung
    let age: String
    private let g = Guide.shared

    var body: some View {
        let slot = g.slot(for: rung, age: age)
        let lib = ActivityLibrary.shared.items
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(g.area(rung.area)?.title(chinese: zhGuide).uppercased() ?? rung.area)
                        .font(.caption.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                    Text(g.rungLabel(rung, age: age, chinese: zhGuide)).font(.title2.weight(.bold))
                    if let e = g.entry(for: rung) {
                        Text(zhGuide ? "学什么" : "What the player learns").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                        Text(e.learns(chinese: zhGuide)).font(.body)
                        if let pending = e.detailPending {
                            Text(pending).font(.footnote).foregroundStyle(.orange)
                        }
                    }
                    if let closed = g.closedTactic(for: rung, age: age) {
                        Label(zhGuide ? "\(age) 还不教：\(closed)" : "Not taught yet at \(age): \(closed)", systemImage: "lock")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .guideCard()

                if let slot {
                    let items = slot.technical.libraryKeys.compactMap { k in lib.first { $0.key == k } }
                    GuideHeading(title: zhGuide ? "训练阶梯" : "The drill ladder",
                                 subtitle: zhGuide ? "全组从第 1 步开始，大多数人做到了，教练再让全组进入下一步。"
                                                   : "The group starts at step 1 and moves on when most of it can do the step — the coach decides.")
                    VStack(alignment: .leading, spacing: 8) {
                        if items.isEmpty {
                            Text(slot.technical.gap ?? (zhGuide ? "资料库暂缺" : "Not in the library yet"))
                                .font(.subheadline).foregroundStyle(.orange)
                        }
                        ForEach(Array(items.enumerated()), id: \.element.key) { i, item in
                            libraryRow(item, step: i + 1)
                        }
                    }
                    .guideCard()

                    GuideHeading(title: zhGuide ? "游戏" : "The game",
                                 subtitle: zhGuide ? "练完技术后玩：赢这个游戏靠的就是这项技能。" : "Played after the drill: the skill is what wins it.")
                    VStack(alignment: .leading, spacing: 8) {
                        if let game = slot.game {
                            if let key = game.libraryKey, let item = lib.first(where: { $0.key == key }) {
                                libraryRow(item, step: nil)
                            } else {
                                Text(game.name).font(.subheadline.weight(.medium))
                                Text(zhGuide ? "资料库暂缺" : "Not in the library yet").font(.footnote).foregroundStyle(.orange)
                            }
                            if let note = game.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                        } else {
                            Text(slot.gap ?? (zhGuide ? "暂无游戏" : "No game yet")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .guideCard()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(zhGuide ? "出处" : "Where this comes from").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(slot.technical.text).font(.caption).foregroundStyle(.secondary)
                        ForEach(slot.technical.sources, id: \.self) { c in
                            Text("· " + citation(c)).font(.caption2).foregroundStyle(.tertiary)
                        }
                        if let game = slot.game {
                            Text("· " + citation(Guide.Citation(source: game.source, ref: game.nameSource, page: game.page)))
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.horizontal, 4).padding(.top, 6)
                } else {
                    Text(zhGuide ? "\(age) 的技能图里还没有这一项。" : "\(age)'s skill map has no entry for this yet.")
                        .foregroundStyle(.orange).guideCard()
                }
                Spacer(minLength: 90)
            }
            .padding(.vertical, 12)
        }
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
    private func libraryRow(_ item: LibraryActivity, step: Int?) -> some View {
        let label = HStack(spacing: 10) {
            if let step {
                Text("\(step)").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Circle().fill(Color.accentColor))
            } else {
                Image(systemName: "figure.basketball").foregroundStyle(.green).frame(width: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Text(itemLine(item)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        if let drill = dataManager.drills.first(where: { $0.id == item.id }) {
            NavigationLink(destination: DrillDetailView(drill: drill)) { label }
                .buttonStyle(.plain)
                .accessibilityIdentifier("guideRung.item")
        } else {
            label
        }
    }

    private func itemLine(_ item: LibraryActivity) -> String {
        var parts: [String] = []
        parts.append(item.age.rawValue)
        switch item.status {
        case "piloted": parts.append(zhGuide ? "试用过" : "Piloted")
        case "confirmed": parts.append(zhGuide ? "已确认" : "Confirmed")
        default: parts.append(zhGuide ? "草稿" : "Draft")
        }
        return parts.joined(separator: " · ")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
