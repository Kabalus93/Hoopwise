import SwiftUI
import UIKit

// MARK: - The Guide's printed sheets (1 Dec 2026)
//
// Both bilingual, English with Chinese under it, on A4, for a coach or a
// parent without HoopWise (the handoff's "Printed sheets"). Layout borrowed
// from the sheets Luther supplied, never their words or branding:
//   · PHASE SHEET — one page, three columns: Goal (the skill area and what the
//     player should reach), Items (the drills and games), Details (the
//     coaching points), then the phase checks.
//   · SESSION SHEET — page 1 the session at a glance (each block: its
//     activities, a one-line detail, the dose, the block's time), then one page
//     per activity (how it runs, steps, key points, the diagram if the library
//     has one).
// Every word comes from the Guide content or the library; Chinese the coach
// has not reviewed is said so in the footer. No dose is invented: until a
// phase sets one, the sheet says the coach sets it.

private let pageSize = CGSize(width: 595, height: 842)
private let ink = Color(red: 0.11, green: 0.12, blue: 0.14)
private let soft = Color(red: 0.42, green: 0.44, blue: 0.48)
private let hair = Color(red: 0.80, green: 0.81, blue: 0.83)
private let accent = Color(red: 0.10, green: 0.36, blue: 0.80)

struct GuideLine: Hashable {
    var en: String
    var zh: String?
}

private func line(_ en: String, _ zh: String?) -> GuideLine {
    GuideLine(en: en, zh: (zh?.isEmpty == false && zh != en) ? zh : nil)
}

private func firstSentence(_ s: String) -> String {
    let stops: [Character] = [".", "。", "!", "！"]
    if let i = s.firstIndex(where: { stops.contains($0) }) { return String(s[...i]) }
    return s
}

private func library(_ key: String) -> LibraryActivity? {
    ActivityLibrary.shared.items.first { $0.key == key }
}

// MARK: Facts

struct GuidePhaseSheetFacts {
    struct Row: Hashable {
        var kind: GuideLine
        var goal: GuideLine
        var learns: [GuideLine]
        var items: [GuideLine]
        var details: [GuideLine]
    }
    var className: String
    var academy: String
    /// The class's organization (ORGANIZATIONS.md): its logo in the footer.
    var organizationId: UUID? = nil
    var title: GuideLine
    var purpose: GuideLine
    var ageLine: GuideLine
    var rows: [Row]
    var checks: [GuideLine]
    var fileStem: String

    static func make(program: Program, guide: GuideClass) -> GuidePhaseSheetFacts? {
        var facts = make(age: guide.age, track: guide.track, phaseNumber: guide.phase, className: program.displayName)
        // The class's organization's name (ORGANIZATIONS.md).
        let organization = SwiftDataManager.shared.organizationScope.of(program)
        facts?.organizationId = organization
        facts?.academy = ProgramGuideStore.academyName(for: organization)
        return facts
    }

    /// A phase as the Guide writes it, with no class (the age category page).
    static func make(age ageId: String, track: String, phaseNumber: Int, className: String) -> GuidePhaseSheetFacts? {
        let g = Guide.shared
        let guide = (age: ageId, track: track, phase: phaseNumber)
        guard let pathway = g.pathway(age: guide.age, track: guide.track),
              let phase = pathway.phases.first(where: { $0.phase == guide.phase }) else { return nil }
        let age = pathway.age
        let lib = ActivityLibrary.shared.items

        func learns(_ rungs: [GuideRung]) -> [GuideLine] {
            var seen = Set<String>()
            return rungs.compactMap { r in
                guard let e = g.entry(for: r), seen.insert(e.learns).inserted else { return nil }
                return line(e.learns, e.learnsZh)
            }
        }
        func seriesItems(_ slot: Guide.Slot) -> [LibraryActivity] {
            let named = slot.technical.libraryKeys.compactMap { k in lib.first { $0.key == k } }
            guard let first = named.first, let s = first.series else { return Array(named.prefix(1)) }
            return named.filter { $0.series?.name == s.name }.sorted { ($0.series?.level ?? 0) < ($1.series?.level ?? 0) }
        }
        func game(_ slot: Guide.Slot) -> LibraryActivity? { slot.game?.libraryKey.flatMap(library) }
        func points(_ items: [LibraryActivity], each: Int, max: Int) -> [GuideLine] {
            var out: [GuideLine] = []
            for item in items {
                let en = item.points ?? [], zh = item.pointsZh ?? []
                for i in 0..<min(each, en.count) where out.count < max {
                    out.append(line(en[i], zh.count == en.count ? zh[i] : nil))
                }
            }
            return out
        }
        func goal(_ rung: GuideRung) -> GuideLine {
            line(g.rungLabel(rung, age: age, chinese: false), g.rungLabel(rung, age: age, chinese: true))
        }
        func missing(_ slot: Guide.Slot?) -> [GuideLine] {
            guard let slot else { return [line("No slot yet", "暂无")] }
            var out: [GuideLine] = []
            if seriesItems(slot).isEmpty { out.append(line("Drill: not in the library yet", "练习：资料库暂缺")) }
            if slot.game == nil { out.append(line("Game: \(slot.gap ?? "none")", "游戏：暂无")) }
            else if game(slot) == nil, let gm = slot.game {
                out.append(line("Game: \(gm.name) (\(gm.nameSource), p.\(gm.page ?? "?")) — not in the library yet", "游戏：资料库暂缺"))
            }
            return out
        }

        var rows: [Row] = []
        for t in phase.targets {
            guard let rung = t.guideRungs.first, let slot = g.slot(for: rung, age: age) else { continue }
            let tech = t.gamesOnly == true ? [] : seriesItems(slot)
            let gm = game(slot)
            var items = tech.enumerated().map { i, a in line("\(i + 1). \(a.name)", a.nameZh.map { "\(i + 1). \($0)" }) }
            if let gm { items.append(line("Game: \(gm.name)", gm.nameZh.map { "游戏：\($0)" })) }
            items += missing(slot).filter { t.gamesOnly != true || $0.en.hasPrefix("Game") }
            var details: [GuideLine] = []
            if let covers = t.covers { details.append(line(covers, nil)) }
            details += points(tech.prefix(1) + (gm.map { [$0] } ?? []), each: 1, max: 3)
            rows.append(Row(kind: line(t.again == true ? "Again" : "New target", t.again == true ? "再练" : "新目标"),
                            goal: goal(rung), learns: learns(t.guideRungs), items: items, details: details))
        }
        let targetSlots = Set(phase.targets.compactMap { t in t.guideRungs.first.flatMap { g.slot(for: $0, age: age)?.rungs } })
        for r in phase.routine {
            guard let rung = r.guideRungs.first, let slot = g.slot(for: rung, age: age) else { continue }
            let tech = seriesItems(slot)
            var items: [GuideLine]
            var details: [GuideLine] = [line(r.text, nil)]
            if targetSlots.contains(slot.rungs) {
                // The same series as a target above: said once, not listed twice.
                items = [line("The series above", "同上方的系列练习")]
            } else {
                items = tech.enumerated().map { i, a in line("\(i + 1). \(a.name)", a.nameZh.map { "\(i + 1). \($0)" }) }
                if tech.isEmpty { items += missing(slot).filter { $0.en.hasPrefix("Drill") } }
                details += points(Array(tech.prefix(1)), each: 1, max: 2)
            }
            let same = targetSlots.contains(slot.rungs)
            rows.append(Row(kind: line("Routine", "常规"), goal: goal(rung), learns: same ? [] : learns(r.guideRungs),
                            items: items, details: details))
        }
        for f in phase.game.forms {
            guard let rung = GuideRung(f.rung), let slot = g.slot(for: rung, age: age) else { continue }
            let gm = game(slot)
            var items: [GuideLine] = gm.map { [line($0.name, $0.nameZh)] } ?? missing(slot).filter { $0.en.hasPrefix("Game") }
            if let rule = f.rule { items.append(line("Rule: \(rule)", nil)) }
            let teach = f.gameOnly == true ? [] : [rung]
            let points = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)
            rows.append(Row(kind: line("Game", "比赛"),
                            goal: teach.isEmpty ? line("Game form", "比赛形式") : goal(rung),
                            learns: learns(teach.isEmpty ? [] : points), items: items,
                            details: Self.gamePoints(gm)))
        }

        let group = g.ageGroup(age)
        let zhChecks = phase.checks(chinese: true)
        let checks = phase.checks.enumerated().map { i, c in line(c, zhChecks[i] == c ? nil : zhChecks[i]) }
        return GuidePhaseSheetFacts(
            className: className,
            academy: ProgramGuideStore.academyName,
            title: line("\(age) \(guide.track) · Phase \(phase.phase) of \(pathway.phases.count)",
                        "\(age) \(guide.track)级 · 第 \(phase.phase)/\(pathway.phases.count) 阶段"),
            purpose: line(phase.purpose, phase.purposeZh),
            ageLine: line("\(group?.gameFormat ?? "") · \(g.ages.sessionsPerPhase) sessions · \(g.ages.session.minutes) min a session",
                          group?.gameFormatZh.map { "\($0) · \(g.ages.sessionsPerPhase) 节课 · 每节 \(g.ages.session.minutes) 分钟" }),
            rows: rows,
            checks: checks,
            fileStem: "Guide_\(age)\(guide.track)_Phase\(phase.phase)")
    }

    private static func gamePoints(_ gm: LibraryActivity?) -> [GuideLine] {
        guard let gm else { return [] }
        let en = gm.points ?? [], zh = gm.pointsZh ?? []
        return en.prefix(1).enumerated().map { i, p in line(p, zh.count == en.count ? zh[i] : nil) }
    }
}

struct GuideSessionSheetFacts {
    struct Activity: Hashable {
        var key: String?
        var role: GuideLine
        var name: GuideLine
        var detail: GuideLine?
        var dose: GuideLine
        var rung: GuideLine?
        var empty: Bool
    }
    struct Block: Hashable {
        var title: GuideLine
        var minutes: Int
        var activities: [Activity]
        var lookFor: [GuideLine]
    }
    var className: String
    var academy: String
    var organizationId: UUID? = nil
    var when: String
    var venue: String?
    var title: GuideLine
    var blocks: [Block]
    var pages: [String]     // library keys, one page each, in order
    var fileStem: String

    static func make(session: SessionEvent, plan: GuideFill.Plan, pathway: Guide.Pathway) -> GuideSessionSheetFacts {
        let g = Guide.shared
        let age = pathway.age
        let df = DateFormatter()
        df.dateFormat = "EEE d MMM yyyy · HH:mm"
        var pages: [String] = []
        let blocks: [Block] = plan.blocks.map { b in
            let meta = g.ages.session.blocks.first { $0.id == b.id }
            let acts: [Activity] = b.activities.map { a in
                let role: GuideLine = {
                    switch a.role {
                    case "technical": return line("Drill", "技术练习")
                    case "game": return line("Game", "游戏")
                    default: return line("Small game", "小游戏")
                    }
                }()
                let rung = a.rung.map { line(g.rungLabel($0, age: age, chinese: false), g.rungLabel($0, age: age, chinese: true)) }
                let doseLine = line("Dose: the coach sets it", "量：由教练决定")
                switch a.content {
                case .item(let key):
                    let item = library(key)
                    if !pages.contains(key) { pages.append(key) }
                    var level = ""
                    if let l = a.seriesLevel, let n = a.seriesLevels { level = " · level \(l) of \(n)" }
                    let dose = item?.dose.map { line($0.line(chinese: false), $0.line(chinese: true)) } ?? doseLine
                    return Activity(key: key, role: role,
                                    name: line((item?.name ?? key) + level, item?.nameZh),
                                    detail: item.map { line(firstSentence($0.howItRuns), $0.howItRunsZh.map(firstSentence)) },
                                    dose: a.rule.map { line("Rule: \($0)", nil) } ?? dose, rung: rung, empty: false)
                case .empty(let why):
                    return Activity(key: nil, role: role, name: line(why, "资料库暂缺"), detail: nil, dose: doseLine, rung: rung, empty: true)
                case .coachChoice:
                    return Activity(key: nil, role: role, name: line("A small game of the coach's choice", "教练自选的小游戏"),
                                    detail: nil, dose: doseLine, rung: nil, empty: false)
                }
            }
            let look = b.teachingPoints.map { r -> GuideLine in
                let e = g.entry(for: r)
                return line("\(g.rungLabel(r, age: age, chinese: false)): \(e?.learns ?? "")",
                            e?.learnsZh.map { "\(g.rungLabel(r, age: age, chinese: true))：\($0)" })
            }
            return Block(title: line(meta?.title ?? b.title, meta?.titleZh), minutes: b.minutes, activities: acts, lookFor: look)
        }
        // The phase checks this session takes, as their own block first.
        var allBlocks = blocks
        let areas = session.curriculum.guide?.checkAreas ?? []
        if !areas.isEmpty, let phase = pathway.phases.first(where: { $0.phase == plan.phase }) {
            let checks: [Activity] = GuideCheck.rungs(for: phase).filter { areas.contains($0.area) }.compactMap { r in
                guard let check = GuideCheck.forArea(r.area) else { return nil }
                return Activity(key: nil, role: line("Check", "测试"),
                                name: line(g.rungLabel(r, age: age, chinese: false), g.rungLabel(r, age: age, chinese: true)),
                                detail: check.row.map { line($0.what, $0.whatZh) },
                                dose: line("Log each athlete's result · no pass mark yet", "记录每个学员的成绩 · 暂无及格线"),
                                rung: nil, empty: false)
            }
            allBlocks.insert(Block(title: line("Phase checks", "阶段测试"), minutes: 0, activities: checks, lookFor: []), at: 0)
        }
        let dayStem = DateFormatter()
        dayStem.dateFormat = "yyyy-MM-dd"
        return GuideSessionSheetFacts(
            className: session.title,
            academy: ProgramGuideStore.academyName(for: SwiftDataManager.shared.organizationScope.of(session)),
            organizationId: SwiftDataManager.shared.organizationScope.of(session),
            when: df.string(from: session.startTime),
            venue: session.location,
            title: line("\(age) \(pathway.track) · Phase \(plan.phase) · Session \(plan.session) of \(plan.sessions)",
                        "\(age) \(pathway.track)级 · 第 \(plan.phase) 阶段 · 第 \(plan.session)/\(plan.sessions) 节"),
            blocks: allBlocks,
            pages: pages,
            fileStem: "Guide_Session_\(dayStem.string(from: session.startTime))")
    }
}

// MARK: Pages

private struct SheetFrame<Content: View>: View {
    var eyebrow: GuideLine
    var title: String
    var subtitle: String
    var page: String
    var academy: String
    var organization: UUID? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(accent).frame(height: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(eyebrow.en.uppercased())\(eyebrow.zh.map { "  ·  \($0)" } ?? "")")
                    .font(.system(size: 7.5, weight: .bold)).tracking(1).foregroundStyle(accent)
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(ink)
                Text(subtitle).font(.system(size: 8.5)).foregroundStyle(soft)
            }
            .padding(.top, 14).padding(.bottom, 10)
            content
            Spacer(minLength: 0)
            Rectangle().fill(hair).frame(height: 0.5)
            HStack {
                Text(academy.isEmpty ? "HoopWise Guide" : "\(academy) · HoopWise Guide")
                    .withAcademyLogo(academy.isEmpty ? 0 : 11, spacing: 4)
                    .environment(\.academyOrganization, organization)
                Spacer()
                Text("中文译文尚未审核 · Chinese not yet reviewed")
                Spacer()
                Text(page)
            }
            .font(.system(size: 6.5)).foregroundStyle(soft)
            .padding(.top, 5)
        }
        .padding(.horizontal, 34).padding(.bottom, 22)
        .frame(width: pageSize.width, height: pageSize.height, alignment: .top)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

private struct Bilingual: View {
    var l: GuideLine
    var size: CGFloat = 8.5
    var weight: Font.Weight = .regular
    /// Chinese on the same line, after the English (short names).
    var inline = false
    var body: some View {
        if inline {
            (Text(l.en).font(.system(size: size, weight: weight)).foregroundColor(ink)
             + Text(l.zh.map { "  \($0)" } ?? "").font(.system(size: size - 0.5)).foregroundColor(soft))
                .fixedSize(horizontal: false, vertical: true)
        } else {
            stacked
        }
    }
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(l.en).font(.system(size: size, weight: weight)).foregroundStyle(ink)
            if let zh = l.zh { Text(zh).font(.system(size: size - 0.5, weight: weight)).foregroundStyle(soft) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct GuidePhaseSheetPage: View {
    let facts: GuidePhaseSheetFacts

    var body: some View {
        SheetFrame(eyebrow: line("Phase sheet", "阶段计划单"), title: facts.className,
                   subtitle: "\(facts.title.en)  ·  \(facts.title.zh ?? "")", page: "1/1", academy: facts.academy, organization: facts.organizationId) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top) {
                    Bilingual(l: facts.purpose, size: 11, weight: .semibold)
                    Spacer()
                    Bilingual(l: facts.ageLine, size: 7.5)
                        .frame(width: 210, alignment: .trailing)
                        .multilineTextAlignment(.trailing)
                }
                header
                ForEach(Array(facts.rows.enumerated()), id: \.offset) { _, row in
                    rowView(row)
                    Rectangle().fill(hair).frame(height: 0.5)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("PHASE CHECKS  ·  阶段检查").font(.system(size: 7.5, weight: .bold)).tracking(1).foregroundStyle(accent)
                    ForEach(Array(facts.checks.enumerated()), id: \.offset) { i, c in
                        HStack(alignment: .top, spacing: 4) {
                            Text("\(i + 1).").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(ink)
                            Bilingual(l: c)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("GOAL · 目标").frame(width: 150, alignment: .leading)
            Text("ITEMS · 内容").frame(width: 170, alignment: .leading)
            Text("DETAILS · 要点").frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 7.5, weight: .bold)).tracking(0.8).foregroundStyle(soft)
        .padding(.top, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(ink).frame(height: 1).offset(y: 4) }
        .padding(.bottom, 4)
    }

    private func rowView(_ row: GuidePhaseSheetFacts.Row) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(row.kind.en.uppercased())\(row.kind.zh.map { " · \($0)" } ?? "")")
                    .font(.system(size: 6.5, weight: .bold)).foregroundStyle(accent)
                Bilingual(l: row.goal, size: 9, weight: .semibold)
                ForEach(row.learns, id: \.self) { Bilingual(l: $0, size: 7) }
            }
            .frame(width: 150, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(row.items, id: \.self) { Bilingual(l: $0, size: 7.5, inline: true) }
            }
            .frame(width: 170, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(row.details, id: \.self) { d in
                    HStack(alignment: .top, spacing: 3) {
                        Text("•").font(.system(size: 7)).foregroundStyle(soft)
                        Bilingual(l: d, size: 7)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct GuideSessionOverviewPage: View {
    let facts: GuideSessionSheetFacts
    let pageLabel: String

    var body: some View {
        SheetFrame(eyebrow: line("Session sheet", "课程单"), title: facts.className,
                   subtitle: "\(facts.when)\(facts.venue.map { "  ·  \($0)" } ?? "")  ·  \(facts.title.en)  ·  \(facts.title.zh ?? "")",
                   page: pageLabel, academy: facts.academy, organization: facts.organizationId) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(facts.blocks.enumerated()), id: \.offset) { _, b in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Bilingual(l: b.title, size: 11, weight: .bold)
                            Spacer()
                            if b.minutes > 0 { Text("\(b.minutes) min · \(b.minutes) 分钟").font(.system(size: 9, weight: .semibold)).foregroundStyle(ink) }
                        }
                        .padding(.bottom, 2)
                        .overlay(alignment: .bottom) { Rectangle().fill(ink).frame(height: 1).offset(y: 3) }
                        ForEach(Array(b.activities.enumerated()), id: \.offset) { _, a in
                            HStack(alignment: .top, spacing: 8) {
                                Bilingual(l: a.role, size: 7, weight: .bold).frame(width: 52, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Bilingual(l: a.name, size: 9.5, weight: .semibold)
                                    if let d = a.detail { Bilingual(l: d, size: 7.5) }
                                    if let r = a.rung { Text("\(r.en) · \(r.zh ?? "")").font(.system(size: 6.5)).foregroundStyle(accent) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Bilingual(l: a.dose, size: 7.5).frame(width: 110, alignment: .leading)
                            }
                            .padding(.vertical, 3)
                            Rectangle().fill(hair).frame(height: 0.5)
                        }
                        if !b.lookFor.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("LOOK FOR · 观察重点").font(.system(size: 6.5, weight: .bold)).foregroundStyle(accent)
                                ForEach(b.lookFor, id: \.self) { Bilingual(l: $0, size: 7.5) }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct GuideActivityPage: View {
    let item: LibraryActivity
    let facts: GuideSessionSheetFacts
    let pageLabel: String

    var body: some View {
        SheetFrame(eyebrow: line("Activity", "练习"), title: item.name,
                   subtitle: "\(item.nameZh ?? "")  ·  \(item.sourceLine)", page: pageLabel, academy: facts.academy, organization: facts.organizationId) {
            VStack(alignment: .leading, spacing: 10) {
                pair("HOW IT RUNS", "怎么做", [item.howItRuns], item.howItRunsZh.map { [$0] })
                if let steps = item.steps, !steps.isEmpty {
                    pair("STEPS", "步骤", steps.enumerated().map { "\($0.offset + 1). \($0.element)" },
                         item.stepsZh.map { $0.enumerated().map { "\($0.offset + 1). \($0.element)" } }, numbered: true)
                }
                if let points = item.points, !points.isEmpty {
                    pair("KEY POINTS", "要点", points.map { "• \($0)" }, item.pointsZh.map { $0.map { "• \($0)" } })
                }
                if let vars = item.variations, !vars.isEmpty {
                    pair("HARDER VERSIONS", "进阶", vars.map { "• \($0)" }, item.variationsZh.map { $0.map { "• \($0)" } })
                }
                if let drawing = item.diagram, let first = drawing.steps.first {
                    JournalPlayDiagramView(diagram: first.diagram, court: drawing.court)
                        .frame(width: 260)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func pair(_ en: String, _ zh: String, _ left: [String], _ right: [String]?, numbered: Bool = false) -> some View {
        let right = (right?.count == left.count) ? right : nil
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(en)  ·  \(zh)").font(.system(size: 7.5, weight: .bold)).tracking(1).foregroundStyle(accent)
            ForEach(left.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 14) {
                    Text(left[i]).font(.system(size: 8.5)).foregroundStyle(ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(right?[i] ?? "").font(.system(size: 8.5)).foregroundStyle(soft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: Rendering

@MainActor
enum GuideSheetRenderer {
    static func pdf(_ pages: [AnyView]) -> Data {
        let bounds = CGRect(origin: .zero, size: pageSize)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { ctx in
            for page in pages {
                ctx.beginPage()
                let renderer = ImageRenderer(content: page)
                renderer.proposedSize = ProposedViewSize(pageSize)
                let cg = ctx.cgContext
                renderer.render { size, draw in
                    cg.saveGState()
                    cg.translateBy(x: 0, y: size.height)
                    cg.scaleBy(x: 1, y: -1)
                    draw(cg)
                    cg.restoreGState()
                }
            }
        }
    }

    static func phasePages(_ facts: GuidePhaseSheetFacts) -> [AnyView] { [AnyView(GuidePhaseSheetPage(facts: facts))] }

    static func sessionPages(_ facts: GuideSessionSheetFacts) -> [AnyView] {
        let items = facts.pages.compactMap(library)
        let total = 1 + items.count
        var pages: [AnyView] = [AnyView(GuideSessionOverviewPage(facts: facts, pageLabel: "1/\(total)"))]
        for (i, item) in items.enumerated() {
            pages.append(AnyView(GuideActivityPage(item: item, facts: facts, pageLabel: "\(i + 2)/\(total)")))
        }
        return pages
    }
}

// MARK: Share sheets

private struct GuideSheetShare: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let fileStem: String
    let pages: [AnyView]
    let previewId: String
    @State private var sharing: [Any]?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let scale = min((geo.size.width - 32) / pageSize.width, 1)
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(pages.indices, id: \.self) { i in
                            pages[i]
                                .compositingGroup()
                                .scaleEffect(scale)
                                .frame(width: pageSize.width * scale, height: pageSize.height * scale)
                                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .accessibilityIdentifier(previewId)
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        let url = file(fileStem + ".pdf")
                        try? GuideSheetRenderer.pdf(pages).write(to: url)
                        sharing = [url]
                    } label: { Label("PDF", systemImage: "doc.richtext").frame(maxWidth: .infinity, minHeight: 30) }
                    .accessibilityIdentifier("guideSheet.pdf")
                    Button {
                        let controller = UIPrintInteractionController.shared
                        let info = UIPrintInfo(dictionary: nil)
                        info.outputType = .general
                        info.jobName = title
                        controller.printInfo = info
                        controller.printingItem = GuideSheetRenderer.pdf(pages)
                        controller.present(animated: true)
                    } label: { Label(zh ? "打印" : "Print", systemImage: "printer").frame(maxWidth: .infinity, minHeight: 30) }
                    .accessibilityIdentifier("guideSheet.print")
                }
                .buttonStyle(.borderedProminent)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                ShareSheet(items: sharing ?? [])
            }
        }
    }

    private func file(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GuideSheets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }
}

struct GuidePhaseSheetShare: View {
    private let facts: GuidePhaseSheetFacts?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    init(program: Program, guide: GuideClass) {
        facts = GuidePhaseSheetFacts.make(program: program, guide: guide)
    }

    /// The pathway's own phase, no class (the age category page).
    init(pathway: Guide.Pathway, phase: Int) {
        facts = GuidePhaseSheetFacts.make(age: pathway.age, track: pathway.track, phaseNumber: phase,
                                          className: "\(pathway.age) \(pathway.track)")
    }

    var body: some View {
        if let facts {
            GuideSheetShare(title: zh ? "阶段计划单" : "Phase sheet", fileStem: facts.fileStem,
                            pages: GuideSheetRenderer.phasePages(facts), previewId: "guideSheet.phase")
        }
    }
}

struct GuideSessionSheetShare: View {
    let session: SessionEvent
    let plan: GuideFill.Plan
    let pathway: Guide.Pathway
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let facts = GuideSessionSheetFacts.make(session: session, plan: plan, pathway: pathway)
        GuideSheetShare(title: zh ? "课程单" : "Session sheet", fileStem: facts.fileStem,
                        pages: GuideSheetRenderer.sessionPages(facts), previewId: "guideSheet.session")
    }
}
