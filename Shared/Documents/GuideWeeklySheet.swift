import SwiftUI

// MARK: - The Guide's WEEKLY SHEET (16 Dec 2026, Luther)
//
// "Add a share button, to export the guide on a weekly basis, as I am supposed
// to share it with the coaches so they learn my methods. Something in this
// structure of Amigo but instead of three months set it to our guide's pace."
// It replaces the weekly sample-lesson PDFs he wrote by hand per age
// ("第5周 + 第6周 示例课 U8"): Chinese first, English under it, the 90 minutes
// as three 30-minute blocks, a diagram when there is one.
//
// THE PACE: a week is the class's sessions that week (1–3), counted through the
// pathway's phases of 20 held sessions — week 5 at two a week is sessions 9–10
// of phase 1; at once a week, a phase is 20 weeks. Nothing is invented: every
// line comes from the Guide or the library, a place the library does not fill
// says so, a ladder is shown whole (the coach climbs it when the group has it).
//
// THE LAYOUT, Amigo's: the academy's logo and name, a band in the level's
// colour, then a table Goal 目标 | Items 项目 | Details 细节, grouped by week and
// block (0–30 routine, 30–60 review + new, 60–90 game). One level a page (or
// more, when it runs over: the rows flow onto the next A4 page). A second week
// of the same phase repeats only what changes (Block 2), as his sheets did.

private let pageSize = GuideSheetRenderer.pageSize
private let ink = Color(red: 0.11, green: 0.12, blue: 0.14)
private let soft = Color(red: 0.40, green: 0.42, blue: 0.46)
private let hair = Color(red: 0.78, green: 0.79, blue: 0.81)
private let margin: CGFloat = 34
private let contentWidth = pageSize.width - margin * 2
private let goalWidth: CGFloat = 122
private let itemsWidth: CGFloat = 172
private let cellPad: CGFloat = 6

// MARK: The pace

nonisolated enum GuideWeekly {
    /// One session of the season: its phase, its number in the phase, and its
    /// place in the whole season (1-based).
    struct Slot: Hashable {
        var phase: Int
        var session: Int
        var index: Int
    }

    static func sessionCount(_ pathway: Guide.Pathway, perPhase: Int) -> Int {
        pathway.phases.count * perPhase
    }

    /// How many weeks the season takes at `perWeek` sessions a week.
    static func weeks(_ pathway: Guide.Pathway, perWeek: Int, perPhase: Int) -> Int {
        let n = sessionCount(pathway, perPhase: perPhase)
        let k = max(perWeek, 1)
        return (n + k - 1) / k
    }

    static func slot(index: Int, pathway: Guide.Pathway, perPhase: Int) -> Slot? {
        let phases = pathway.phases.map(\.phase).sorted()
        guard index >= 1, perPhase > 0 else { return nil }
        let p = (index - 1) / perPhase
        guard p < phases.count else { return nil }
        return Slot(phase: phases[p], session: (index - 1) % perPhase + 1, index: index)
    }

    /// The sessions of week `week` (1-based) at `perWeek` a week; empty past
    /// the season's end.
    static func slots(week: Int, perWeek: Int, pathway: Guide.Pathway, perPhase: Int) -> [Slot] {
        let k = max(perWeek, 1)
        guard week >= 1 else { return [] }
        return ((week - 1) * k + 1 ... week * k).compactMap { slot(index: $0, pathway: pathway, perPhase: perPhase) }
    }

    /// The week a class is in: the week of its next session (held + 1).
    static func week(ofPhase phase: Int, held: Int, perWeek: Int, perPhase: Int) -> Int {
        let index = (max(phase, 1) - 1) * perPhase + min(held, perPhase - 1) + 1
        let k = max(perWeek, 1)
        return (index + k - 1) / k
    }
}

// MARK: Facts

struct GuideWeeklySettings: Hashable {
    var age: String
    var tracks: [String]
    var week: Int = 1
    /// Weeks on the sheet (1 or 2).
    var weeks: Int = 1
    var perWeek: Int = 2
    var chineseFirst: Bool = true

    static let perWeekKey = "guide.weekly.perWeek"
    static let chineseFirstKey = "guide.weekly.chineseFirst"
    static let weeksKey = "guide.weekly.weeks"

    /// What the sheet opens on for `age`: every level the age has, the pace of
    /// the classes following it (their weekdays — else what the coach chose
    /// last, else two a week), and the week the first such class is in.
    static func suggested(age: String, programs: [Program], sessions: [SessionEvent],
                          guide g: Guide = .shared, defaults: UserDefaults = .standard) -> GuideWeeklySettings {
        let tracks = ["C", "B", "A"].filter { g.pathway(age: age, track: $0) != nil }
        let following = programs.filter { $0.skillTargets?.guide?.age == age && $0.status != .archived }
        let counts = following.map { min(max($0.recurringDays.count, 1), 3) }
        let mode = Dictionary(grouping: counts, by: { $0 }).max { $0.value.count < $1.value.count }?.key
        let stored = defaults.integer(forKey: perWeekKey)
        let perWeek = mode ?? (stored > 0 ? stored : 2)
        var week = 1
        if let p = following.first, let gc = p.skillTargets?.guide {
            let held = GuideCurriculum.heldCount(sessions: sessions, programId: p.id, pathway: gc.pathwayKey, phase: gc.phase)
            week = GuideWeekly.week(ofPhase: gc.phase, held: held, perWeek: perWeek, perPhase: g.ages.sessionsPerPhase)
        }
        let weeks = defaults.integer(forKey: weeksKey)
        return GuideWeeklySettings(age: age, tracks: tracks, week: week, weeks: weeks == 2 ? 2 : 1, perWeek: perWeek,
                                   chineseFirst: defaults.object(forKey: chineseFirstKey) as? Bool ?? true)
    }

    func remember(_ defaults: UserDefaults = .standard) {
        defaults.set(perWeek, forKey: Self.perWeekKey)
        defaults.set(chineseFirst, forKey: Self.chineseFirstKey)
        defaults.set(weeks, forKey: Self.weeksKey)
    }

    /// The most weeks any chosen level's season takes.
    func seasonWeeks(_ g: Guide = .shared) -> Int {
        tracks.compactMap { g.pathway(age: age, track: $0) }
            .map { GuideWeekly.weeks($0, perWeek: perWeek, perPhase: g.ages.sessionsPerPhase) }.max() ?? 1
    }
}

struct GuideWeeklyFacts {
    struct Row: Hashable {
        /// A small label over the goal ("Session 9").
        var tag: GuideLine?
        var goal: GuideLine
        var goalLines: [GuideLine]
        var items: [Item]
        /// The row's own details; each item's key points follow them.
        var details: [GuideLine]

        /// What the Details column shows: the row's lines, then the key points
        /// of every item still on the sheet.
        var shownDetails: [GuideLine] { details + items.filter { !$0.removed }.flatMap(\.points) }
    }

    /// What kind of thing an item is — which drills the coach is offered to
    /// swap it for.
    enum Role: String, Hashable {
        case routine, smallGame, review, technical, game, coachRule, other
    }

    struct Item: Hashable {
        /// "Review" / "New" / "Compete": a bold lead-in.
        var lead: GuideLine?
        var text: GuideLine
        var empty = false
        /// The item's key points, shown in the Details column.
        var points: [GuideLine] = []
        /// Where it sits in the Guide (`GuideWeeklyEdits`), when the coach can
        /// change it.
        var place: String? = nil
        var role: Role = .other
        /// What the Guide says, when the coach changed it.
        var guideText: GuideLine? = nil
        /// Taken off the sheet by the coach (kept so it can come back).
        var removed = false

        var edited: Bool { guideText != nil || removed }
    }

    struct Diagram: Hashable {
        var key: String
        var name: GuideLine
    }

    enum Chunk: Hashable {
        case week(title: GuideLine, sessions: GuideLine, purpose: GuideLine?)
        case block(time: String, title: GuideLine, note: GuideLine?)
        case row(Row)
        case note(GuideLine)
        case diagrams([Diagram])
    }

    struct Level: Hashable {
        var track: String
        var band: GuideLine
        var draft: Bool
        var chunks: [Chunk]
    }

    var academy: String
    var organizationId: UUID?
    var age: String
    var ageLine: GuideLine
    var weekLine: GuideLine
    var levels: [Level]
    var chineseFirst: Bool
    var fileStem: String

    static func tint(_ track: String) -> Color {
        switch track {
        case "C": return Color(red: 0.20, green: 0.60, blue: 0.32)
        case "B": return Color(red: 0.13, green: 0.44, blue: 0.84)
        default: return Color(red: 0.58, green: 0.27, blue: 0.80)
        }
    }

    static func make(_ settings: GuideWeeklySettings, organizationId: UUID? = nil,
                     edits: [String: GuideWeeklyReplacement] = [:],
                     guide g: Guide = .shared, library: [LibraryActivity] = ActivityLibrary.shared.items) -> GuideWeeklyFacts {
        let perPhase = g.ages.sessionsPerPhase
        let byKey = Dictionary(library.filter { !$0.isRemoved }.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let age = settings.age
        let group = g.ageGroup(age)
        let weeks = Array(settings.week ..< settings.week + max(settings.weeks, 1))

        // Block times: 0–30, 30–60, 60–90 from the Guide's own blocks.
        var times: [String: String] = [:]
        var start = 0
        for b in g.ages.session.blocks {
            times[b.id] = "\(start)–\(start + b.minutes)"
            start += b.minutes
        }
        func blockTitle(_ id: String) -> GuideLine {
            let b = g.ages.session.blocks.first { $0.id == id }
            return line(b?.title ?? id, b?.titleZh)
        }
        func rungLine(_ r: GuideRung) -> GuideLine {
            line(g.rungLabel(r, age: age, chinese: false), g.rungLabel(r, age: age, chinese: true))
        }
        func learns(_ r: GuideRung) -> GuideLine? {
            g.entry(for: r).map { line($0.learns, $0.learnsZh) }
        }
        func name(_ a: LibraryActivity) -> GuideLine { line(a.name, a.nameZh) }
        func points(_ a: LibraryActivity?, _ n: Int) -> [GuideLine] {
            guard let a else { return [] }
            let en = a.points ?? [], zh = a.pointsZh ?? []
            return en.prefix(n).enumerated().map { i, p in line(p, zh.count == en.count ? zh[i] : nil) }
        }
        func chain(_ steps: [LibraryActivity]) -> GuideLine {
            let en = steps.map(\.name).joined(separator: " → ")
            let hasZh = steps.contains { $0.nameZh?.isEmpty == false }
            return line(en, hasZh ? steps.map { $0.nameZh ?? $0.name }.joined(separator: " → ") : nil)
        }
        func plan(_ pathway: Guide.Pathway, _ s: GuideWeekly.Slot) -> GuideFill.Plan? {
            GuideFill.plan(pathway: pathway, phase: s.phase, session: s.session, guide: g, library: library)
        }
        func pointLines(_ en: [String], _ zh: [String]?) -> [GuideLine] {
            en.enumerated().map { i, p in line(p, zh?.count == en.count ? zh?[i] : nil) }
        }
        /// The item with the coach's change laid over it. `keepLead`: a swap
        /// keeps "New" / "Compete" / "Game", not a ladder's name.
        func applying(_ item: Item, keepLead: Bool = true) -> Item {
            guard let place = item.place, let r = edits[place], r.changes else { return item }
            var out = item
            switch r.kind {
            case .removed:
                out.removed = true
            case .drill, .text:
                out.guideText = item.text
                out.text = line(r.name.isEmpty ? (r.nameZh ?? "") : r.name, r.nameZh)
                out.points = pointLines(r.points, r.pointsZh)
                out.empty = false
                if !keepLead { out.lead = nil }
            case .guide:
                break
            }
            return out
        }
        /// The name the session's new skill goes by on the sheet (the
        /// coach's swap counts): what the next session reviews.
        func targetName(_ p: GuideFill.Plan?, _ s: GuideWeekly.Slot, track: String) -> GuideLine? {
            guard let block = p?.blocks.first(where: { $0.id == "target" }) else { return nil }
            for (i, a) in block.activities.enumerated() where a.role == "technical" {
                let place = GuideWeeklyEdits.session(age: age, track: track, phase: s.phase, session: s.session, item: i)
                if let r = edits[place], r.changes {
                    if r.kind == .removed { continue }
                    return line(r.name.isEmpty ? (r.nameZh ?? "") : r.name, r.nameZh)
                }
                if let k = a.key, let item = byKey[k] { return name(item) }
            }
            return nil
        }

        var levels: [Level] = []
        for track in settings.tracks {
            guard let pathway = g.pathway(age: age, track: track) else { continue }
            var chunks: [Chunk] = []
            var firstWeekOfPhase: [Int: Int] = [:]   // phase → the week its blocks 1 and 3 were shown
            var diagrams: [Diagram] = []

            for week in weeks {
                let slots = GuideWeekly.slots(week: week, perWeek: settings.perWeek, pathway: pathway, perPhase: perPhase)
                guard !slots.isEmpty else {
                    chunks.append(.note(line("Week \(week): the season has ended (\(pathway.phases.count) phases of \(perPhase) sessions).",
                                             "第\(week)周：本赛季已结束（\(pathway.phases.count)个阶段，每阶段\(perPhase)节课）。")))
                    continue
                }
                let byPhase = Dictionary(grouping: slots, by: \.phase)
                let phases = byPhase.keys.sorted()
                let sessionsEn = phases.map { ph -> String in
                    let ns = byPhase[ph]!.map(\.session)
                    return "Phase \(ph) · " + (ns.count == 1 ? "session \(ns[0])" : "sessions \(ns.first!)–\(ns.last!)")
                }.joined(separator: " + ")
                let sessionsZh = phases.map { ph -> String in
                    let ns = byPhase[ph]!.map(\.session)
                    return "第\(ph)阶段 · " + (ns.count == 1 ? "第\(ns[0])节" : "第\(ns.first!)–\(ns.last!)节")
                }.joined(separator: " + ")
                let purposePhase = pathway.phases.first { $0.phase == phases.first }
                let newPhase = phases.contains { firstWeekOfPhase[$0] == nil }
                chunks.append(.week(title: line("Week \(week)", "第\(week)周"),
                                    sessions: line(sessionsEn, sessionsZh),
                                    purpose: newPhase ? purposePhase.map { line($0.purpose, $0.purposeZh) } : nil))

                for ph in phases {
                    guard let phase = pathway.phases.first(where: { $0.phase == ph }) else { continue }
                    let phaseSlots = byPhase[ph]!
                    let shownIn = firstWeekOfPhase[ph]
                    if shownIn == nil { firstWeekOfPhase[ph] = week }

                    // BLOCK 1 — the routine ladders, whole.
                    if shownIn == nil {
                        chunks.append(.block(time: times["routine"] ?? "", title: blockTitle("routine"),
                                             note: line("Climb each ladder one step at a time, when the group has it.",
                                                        "每个阶梯一步一步往上走：小组掌握了再换下一步。")))
                        var seen = Set<[String]>()
                        for r in phase.routine {
                            for rung in r.guideRungs {
                                guard let slot = g.slot(for: rung, age: age), seen.insert(slot.rungs).inserted else { continue }
                                let steps = GuideFill.ladder(slot, byKey: byKey)
                                let place = GuideWeeklyEdits.routine(age: age, track: track, phase: ph, rungs: slot.rungs)
                                var keyPoints = points(steps.first, 2)
                                if keyPoints.isEmpty, !r.text.isEmpty { keyPoints = [line(r.text, nil)] }
                                var items: [Item] = []
                                if steps.isEmpty {
                                    items.append(applying(Item(lead: nil, text: line("Not in the library yet\(slot.technical.gap.map { ": \($0)" } ?? "")",
                                                                                    "资料库暂缺"), empty: true,
                                                               points: keyPoints, place: place, role: .routine)))
                                } else {
                                    let ladder = GuideFill.ladderName(slot, levels: steps, age: age, guide: g)
                                    let ladderZh = GuideFill.ladderName(slot, levels: steps, age: age, guide: g, chinese: true)
                                    let ladderItem = applying(Item(lead: line(steps.count > 1 ? "\(ladder) · \(steps.count) steps" : ladder,
                                                                              steps.count > 1 ? "\(ladderZh) · 共\(steps.count)步" : ladderZh),
                                                                   text: chain(steps), points: keyPoints, place: place, role: .routine),
                                                              keepLead: false)
                                    items.append(ladderItem)
                                    if r.from == "top", !ladderItem.edited {
                                        items.append(Item(lead: nil, text: line("Start from the last step", "从最后一步开始")))
                                    }
                                }
                                chunks.append(.row(Row(tag: nil, goal: rungLine(rung),
                                                       goalLines: learns(rung).map { [$0] } ?? [],
                                                       items: items, details: [])))
                            }
                        }
                        chunks.append(.row(Row(tag: nil, goal: line("Small game", "小游戏"), goalLines: [],
                                               items: [applying(Item(lead: nil, text: line("The coach chooses, based on how ready the kids are",
                                                                                           "教练根据孩子的准备情况来选"),
                                                                     place: GuideWeeklyEdits.smallGame(age: age, track: track, phase: ph),
                                                                     role: .smallGame))],
                                               details: [])))
                    }

                    if shownIn != nil, ph == phases.first {
                        chunks.append(.note(line("Warm-up routine (0–30) and game (60–90) as week \(shownIn!).",
                                                 "热身常规（0–30）和比赛（60–90）同第\(shownIn!)周。")))
                    }

                    // BLOCK 2 — one target a session: review, new, compete.
                    chunks.append(.block(time: times["target"] ?? "", title: blockTitle("target"), note: nil))
                    for s in phaseSlots {
                        guard let p = plan(pathway, s) else { continue }
                        let block = p.blocks.first { $0.id == "target" }
                        let acts = block?.activities ?? []
                        let rung = acts.compactMap(\.rung).first
                        var items: [Item] = []
                        if let prev = GuideWeekly.slot(index: s.index - 1, pathway: pathway, perPhase: perPhase),
                           let review = targetName(plan(pathway, prev), prev, track: track) {
                            items.append(Item(lead: line("Review", "复习"), text: review, role: .review))
                        }
                        var details: [GuideLine] = []
                        if let covers = acts.compactMap(\.covers).first { details.append(line(covers, nil)) }
                        func addDiagram(_ key: String?) {
                            guard let key, let item = byKey[key], item.diagram?.steps.isEmpty == false,
                                  !diagrams.contains(where: { $0.key == key }) else { return }
                            diagrams.append(Diagram(key: key, name: name(item)))
                        }
                        for (i, a) in acts.enumerated() {
                            let technical = a.role == "technical"
                            let lead = technical ? line("New", "新内容") : line("Compete", "对抗")
                            let place = GuideWeeklyEdits.session(age: age, track: track, phase: s.phase, session: s.session, item: i)
                            let role: Role = technical ? .technical : .game
                            var guideKey: String?
                            var item: Item
                            switch a.content {
                            case .item(let key):
                                guard let lib = byKey[key] else { continue }
                                var text = name(lib)
                                if let l = a.seriesLevel, let n = a.seriesLevels {
                                    text = line("\(text.en) (step \(l) of \(n))", text.zh.map { "\($0)（第\(l)/\(n)步）" })
                                }
                                if let rule = a.rule { text = line("\(text.en) · rule: \(rule)", text.zh.map { "\($0) · 规则：\(rule)" }) }
                                item = Item(lead: lead, text: text, points: points(lib, technical ? 2 : 1), place: place, role: role)
                                guideKey = key
                            case .empty(let why):
                                item = Item(lead: lead, text: line("Not in the library yet: \(why)", "资料库暂缺"), empty: true,
                                            place: place, role: role)
                            case .coachChoice:
                                continue
                            }
                            item = applying(item)
                            items.append(item)
                            if !item.removed {
                                addDiagram(item.edited ? edits[place]?.libraryKey : guideKey)
                            }
                        }
                        chunks.append(.row(Row(tag: line("Session \(s.session)", "第\(s.session)节"),
                                               goal: rung.map(rungLine) ?? line("Target", "目标"),
                                               goalLines: rung.flatMap(learns).map { [$0] } ?? [],
                                               items: items, details: details)))
                        if !p.checks.isEmpty {
                            let checks: [Item] = p.checks.compactMap { r in
                                guard let c = GuideCheck.forArea(r.area)?.row else { return nil }
                                return Item(lead: rungLine(r), text: line(c.what, c.whatZh))
                            }
                            chunks.append(.row(Row(tag: line("Session \(s.session)", "第\(s.session)节"),
                                                   goal: line(p.entryTest ? "Entry test" : "Exit test",
                                                              p.entryTest ? "阶段入口测试" : "阶段结束测试"),
                                                   goalLines: [line("Phase checks", "阶段测试")],
                                                   items: checks,
                                                   details: [line("Log each athlete's result · no pass mark", "记录每个学员的成绩 · 不设及格线")])))
                        }
                    }

                    // BLOCK 3 — the phase's game.
                    if shownIn == nil {
                        chunks.append(.block(time: times["game"] ?? "", title: blockTitle("game"), note: nil))
                        let team = (phase.game.teamRungs + (phase.game.teachingPoints ?? [])).compactMap(GuideRung.init)
                        var items: [Item] = []
                        if let group {
                            items.append(Item(lead: line("Format", "比赛形式"), text: line(group.gameFormat, group.gameFormatZh)))
                        }
                        var details: [GuideLine] = []
                        for f in phase.game.forms {
                            guard let rung = GuideRung(f.rung) else { continue }
                            let slot = g.slot(for: rung, age: age)
                            let place = GuideWeeklyEdits.game(age: age, track: track, phase: ph, rung: f.rung)
                            if let key = slot?.game?.libraryKey, let gm = byKey[key] {
                                var text = name(gm)
                                if let rule = f.rule { text = line("\(text.en) · rule: \(rule)", text.zh.map { "\($0) · 规则：\(rule)" }) }
                                items.append(applying(Item(lead: line("Game", "比赛"), text: text, points: points(gm, 1),
                                                           place: place, role: .game)))
                            } else if let gm = slot?.game {
                                items.append(applying(Item(lead: line("Game", "比赛"),
                                                           text: line("\(gm.name) — not in the library yet", "\(gm.name) · 资料库暂缺"),
                                                           empty: true, place: place, role: .game)))
                            } else {
                                items.append(applying(Item(lead: line("Game", "比赛"),
                                                           text: line(slot?.gap ?? "No game for this skill yet", "暂无这个技能的比赛"),
                                                           empty: true, place: place, role: .game)))
                            }
                        }
                        items.append(applying(Item(lead: nil, text: line("+ one coach rule related to what was learned",
                                                                         "+ 一条教练规则，配合所学内容"),
                                                   place: GuideWeeklyEdits.coachRule(age: age, track: track, phase: ph),
                                                   role: .coachRule)))
                        details = team.compactMap(learns) + details
                        chunks.append(.row(Row(tag: nil, goal: line("Look for", "观察重点"),
                                               goalLines: team.map(rungLine), items: items, details: details)))
                    }
                }
            }
            if !diagrams.isEmpty { chunks.append(.diagrams(Array(diagrams.prefix(2)))) }

            let meaning = g.ages.trackTitles.first { $0.id == track }
            levels.append(Level(
                track: track,
                band: line("\(age) · Level \(track) · \(meaning?.meaning ?? "") — Weekly plan",
                           "\(age) · \(track)级 · \(meaning?.meaningZh ?? meaning?.meaning ?? "") — 周训练计划"),
                draft: pathway.isDraft,
                chunks: chunks))
        }

        let w = settings.week, last = settings.week + max(settings.weeks, 1) - 1
        let weekLine = w == last ? line("Week \(w)", "第\(w)周") : line("Weeks \(w)–\(last)", "第\(w)–\(last)周")
        let ageLine = line("\(settings.perWeek) session\(settings.perWeek == 1 ? "" : "s") a week · \(g.ages.session.minutes) min · \(group?.gameFormat ?? "")",
                           "每周\(settings.perWeek)节课 · 每节\(g.ages.session.minutes)分钟 · \(group?.gameFormatZh ?? group?.gameFormat ?? "")")
        return GuideWeeklyFacts(
            academy: ProgramGuideStore.academyName(for: organizationId),
            organizationId: organizationId,
            age: age,
            ageLine: ageLine,
            weekLine: weekLine,
            levels: levels,
            chineseFirst: settings.chineseFirst,
            fileStem: "Guide_\(age)_\(w == last ? "Week\(w)" : "Weeks\(w)-\(last)")")
    }
}

private func line(_ en: String, _ zh: String?) -> GuideLine {
    GuideLine(en: en, zh: (zh?.isEmpty == false && zh != en) ? zh : nil)
}

// MARK: Pieces

private extension GuideLine {
    func primary(_ zhFirst: Bool) -> String { zhFirst ? (zh ?? en) : en }
    func secondary(_ zhFirst: Bool) -> String? { zhFirst ? (zh == nil ? nil : en) : zh }
}

/// One line in the sheet's two languages: the first big, the other under it.
private struct Duo: View {
    let l: GuideLine
    let zhFirst: Bool
    var size: CGFloat = 8.5
    var weight: Font.Weight = .regular
    var color: Color = ink
    var align: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: align, spacing: 1) {
            Text(l.primary(zhFirst)).font(.system(size: size, weight: weight)).foregroundStyle(color)
            if let s = l.secondary(zhFirst) {
                Text(s).font(.system(size: max(size - 1.8, 6), weight: weight == .regular ? .regular : .medium))
                    .foregroundStyle(soft)
            }
        }
        .multilineTextAlignment(align == .center ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PageHeader: View {
    let facts: GuideWeeklyFacts
    let level: GuideWeeklyFacts.Level
    var body: some View {
        let z = facts.chineseFirst
        let tint = GuideWeeklyFacts.tint(level.track)
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Text(facts.academy.isEmpty ? "Hoopsidian" : facts.academy)
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(ink)
                    .withAcademyLogo(22, spacing: 7)
                    .environment(\.academyOrganization, facts.organizationId)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(facts.weekLine.primary(z)).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
                    Text(facts.ageLine.primary(z)).font(.system(size: 7)).foregroundStyle(soft)
                }
                Text(facts.age).font(.system(size: 30, weight: .heavy)).foregroundStyle(ink).padding(.leading, 10)
            }
            .padding(.bottom, 8)
            VStack(spacing: 1) {
                Text(level.band.primary(z)).font(.system(size: 10.5, weight: .bold))
                if let s = level.band.secondary(z) { Text(s).font(.system(size: 7.5, weight: .medium)).opacity(0.9) }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(tint)
            if level.draft {
                Text(z ? "草稿 · 尚未审核  Draft · not yet reviewed" : "Draft · not yet reviewed  草稿 · 尚未审核")
                    .font(.system(size: 6.5, weight: .semibold)).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity).padding(.top, 2)
            }
            // The columns, Amigo's.
            HStack(spacing: 0) {
                head("Goal", "目标").padding(.leading, cellPad).frame(width: goalWidth, alignment: .leading)
                head("Items", "项目").padding(.leading, cellPad).frame(width: itemsWidth, alignment: .leading)
                head("Details", "细节").padding(.leading, cellPad).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .overlay(alignment: .bottom) { Rectangle().fill(tint).frame(height: 1.2) }
            .overlay(alignment: .top) { Rectangle().fill(tint).frame(height: 0.6).offset(y: -1) }
            .padding(.top, 4)
        }
        .frame(width: contentWidth)
    }

    private func head(_ en: String, _ zh: String) -> some View {
        Text(facts.chineseFirst ? "\(zh)  \(en)" : "\(en)  \(zh)")
            .font(.system(size: 8, weight: .bold)).italic().foregroundStyle(ink)
    }
}

private struct ChunkView: View {
    let chunk: GuideWeeklyFacts.Chunk
    let zhFirst: Bool
    let tint: Color

    var body: some View {
        Group {
            switch chunk {
            case let .week(title, sessions, purpose):
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(title.primary(zhFirst)).font(.system(size: 11, weight: .heavy)).foregroundStyle(ink)
                        if let s = title.secondary(zhFirst) { Text(s).font(.system(size: 8, weight: .semibold)).foregroundStyle(soft) }
                        Text("·").foregroundStyle(soft)
                        Text(sessions.primary(zhFirst)).font(.system(size: 8.5, weight: .semibold)).foregroundStyle(tint)
                    }
                    if let s = sessions.secondary(zhFirst) { Text(s).font(.system(size: 6.5)).foregroundStyle(soft) }
                    if let purpose { Duo(l: purpose, zhFirst: zhFirst, size: 7.5, color: ink, align: .center).padding(.top, 1) }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 9).padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(tint).frame(height: 1.2) }
            case let .block(time, title, note):
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(time).font(.system(size: 11, weight: .heavy)).monospacedDigit().foregroundStyle(tint)
                    Duo(l: title, zhFirst: zhFirst, size: 8.5, weight: .bold)
                    Spacer(minLength: 6)
                    if let note { Duo(l: note, zhFirst: zhFirst, size: 6.8, color: soft).frame(maxWidth: 240, alignment: .trailing) }
                }
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(tint.opacity(0.09))
                .overlay(alignment: .bottom) { Rectangle().fill(hair).frame(height: 0.5) }
            case let .row(row):
                rowView(row)
            case let .note(l):
                Duo(l: l, zhFirst: zhFirst, size: 7.5, color: soft)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4).padding(.horizontal, 5)
                    .overlay(alignment: .bottom) { Rectangle().fill(hair).frame(height: 0.5) }
            case let .diagrams(list):
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(zhFirst ? "图解" : "Diagrams").font(.system(size: 11, weight: .heavy)).foregroundStyle(ink)
                        Text(zhFirst ? "DIAGRAMS" : "图解").font(.system(size: 7.5, weight: .bold)).tracking(0.8).foregroundStyle(tint)
                    }
                    .padding(.top, 10)
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(list, id: \.self) { d in
                            if let drawing = ActivityLibrary.shared.items.first(where: { $0.key == d.key })?.diagram,
                               let step = drawing.steps.first {
                                VStack(alignment: .leading, spacing: 4) {
                                    JournalPlayDiagramView(diagram: step.diagram, court: drawing.court)
                                        .environment(\.playThemeOverride, .classic)
                                        .frame(width: 200)
                                        .overlay { Rectangle().stroke(hair, lineWidth: 0.5) }
                                    Duo(l: d.name, zhFirst: zhFirst, size: 8, weight: .semibold).frame(width: 200, alignment: .leading)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(width: contentWidth)
    }

    private func rowView(_ row: GuideWeeklyFacts.Row) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                if let tag = row.tag {
                    Text(tag.primary(zhFirst) + (tag.secondary(zhFirst).map { " · \($0)" } ?? ""))
                        .font(.system(size: 6.5, weight: .bold)).foregroundStyle(tint)
                }
                Duo(l: row.goal, zhFirst: zhFirst, size: 8.5, weight: .bold)
                ForEach(row.goalLines, id: \.self) { Duo(l: $0, zhFirst: zhFirst, size: 7) }
            }
            .padding(cellPad)
            .frame(width: goalWidth, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(hair).frame(width: 0.5).frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(row.items.filter { !$0.removed }, id: \.self) { item in
                    ItemCell(item: item, zhFirst: zhFirst, tint: tint)
                }
            }
            .padding(cellPad)
            .frame(width: itemsWidth - 0.5, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(hair).frame(width: 0.5).frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(row.shownDetails, id: \.self) { d in
                    HStack(alignment: .top, spacing: 4) {
                        Text("●").font(.system(size: 4.5)).foregroundStyle(ink).padding(.top, 2.5)
                        Duo(l: d, zhFirst: zhFirst, size: 7.5)
                    }
                }
            }
            .padding(cellPad)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Rectangle().fill(hair).frame(height: 0.5) }
    }
}

/// One item in the Items column. On screen (the share sheet sets
/// `guideWeeklyEdit`) an item the coach can change is a button, and a changed
/// one carries a small mark; the PDF has neither.
private struct ItemCell: View {
    let item: GuideWeeklyFacts.Item
    let zhFirst: Bool
    let tint: Color
    @Environment(\.guideWeeklyEdit) private var edit

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 1) {
            if let lead = item.lead {
                Text(lead.primary(zhFirst) + (lead.secondary(zhFirst).map { " · \($0)" } ?? ""))
                    .font(.system(size: 6.5, weight: .bold)).foregroundStyle(item.empty ? .orange : tint)
            }
            Duo(l: item.text, zhFirst: zhFirst, size: 8, color: item.empty ? .orange : ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if let edit, item.place != nil {
            Button { edit(item) } label: {
                content
                    .contentShape(Rectangle())
                    .background(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.edited ? Color.orange.opacity(0.12) : tint.opacity(0.06))
                            .padding(-2)
                    }
                    .overlay(alignment: .topTrailing) {
                        if item.edited {
                            Image(systemName: "pencil.circle.fill").font(.system(size: 7)).foregroundStyle(.orange)
                                .offset(x: 3, y: -3)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("guideWeekly.item")
        } else {
            content
        }
    }
}

extension EnvironmentValues {
    /// Set on the share sheet's preview: tapping an item the coach can change
    /// calls it. nil when the page is printed.
    @Entry var guideWeeklyEdit: ((GuideWeeklyFacts.Item) -> Void)? = nil
}

private struct PageFooter: View {
    let facts: GuideWeeklyFacts
    let page: String
    var body: some View {
        HStack {
            Text(facts.chineseFirst ? "训练指南 · Hoopsidian Guide" : "Hoopsidian Guide · 训练指南")
            Spacer()
            Text(spaced(facts.academy)).font(.system(size: 8, weight: .medium)).foregroundStyle(ink)
            Spacer()
            Text(page)
        }
        .font(.system(size: 6.5)).foregroundStyle(soft)
        .frame(width: contentWidth)
    }

    /// "爱 美 高 篮 球 俱 乐 部": a Chinese name spaced like a letterhead.
    private func spaced(_ s: String) -> String {
        s.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF } && !s.contains(" ")
            ? s.map(String.init).joined(separator: " ") : s
    }
}

struct GuideWeeklyPage: View {
    let facts: GuideWeeklyFacts
    let level: GuideWeeklyFacts.Level
    let chunks: [GuideWeeklyFacts.Chunk]
    let pageLabel: String

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(facts: facts, level: level)
            ForEach(Array(chunks.enumerated()), id: \.offset) { _, c in
                ChunkView(chunk: c, zhFirst: facts.chineseFirst, tint: GuideWeeklyFacts.tint(level.track))
            }
            Spacer(minLength: 0)
            PageFooter(facts: facts, page: pageLabel)
        }
        .padding(.horizontal, margin).padding(.top, GuideWeeklyRenderer.top).padding(.bottom, GuideWeeklyRenderer.bottom)
        .frame(width: pageSize.width, height: pageSize.height, alignment: .top)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

// MARK: Pages

@MainActor
enum GuideWeeklyRenderer {
    nonisolated static let top: CGFloat = 26
    nonisolated static let bottom: CGFloat = 20

    static func height<V: View>(_ view: V) -> CGFloat {
        let renderer = ImageRenderer(content: view.frame(width: contentWidth).environment(\.colorScheme, .light))
        renderer.proposedSize = ProposedViewSize(width: contentWidth, height: nil)
        var h: CGFloat = 0
        renderer.render { size, _ in h = size.height }
        return h
    }

    /// Each level's chunks flowed onto A4 pages: a band or a week heading is
    /// never left alone at a page's foot.
    static func pages(_ facts: GuideWeeklyFacts) -> [AnyView] {
        var laid: [(GuideWeeklyFacts.Level, [GuideWeeklyFacts.Chunk])] = []
        let footer = height(PageFooter(facts: facts, page: "1/1"))
        for level in facts.levels {
            let tint = GuideWeeklyFacts.tint(level.track)
            let room = pageSize.height - top - bottom - footer - height(PageHeader(facts: facts, level: level)) - 6
            let heights = level.chunks.map { height(ChunkView(chunk: $0, zhFirst: facts.chineseFirst, tint: tint)) }
            var page: [GuideWeeklyFacts.Chunk] = []
            var used: CGFloat = 0
            for (i, c) in level.chunks.enumerated() {
                var need = heights[i]
                switch c {
                case .week, .block:
                    // Keep a heading with what follows it.
                    if i + 1 < heights.count { need += heights[i + 1] }
                default: break
                }
                if used + need > room, !page.isEmpty {
                    laid.append((level, page))
                    page = []; used = 0
                }
                page.append(c)
                used += heights[i]
            }
            if !page.isEmpty || level.chunks.isEmpty { laid.append((level, page)) }
        }
        let total = laid.count
        return laid.enumerated().map { i, p in
            AnyView(GuideWeeklyPage(facts: facts, level: p.0, chunks: p.1, pageLabel: "\(i + 1)/\(total)"))
        }
    }
}
