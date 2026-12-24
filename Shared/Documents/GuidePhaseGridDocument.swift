import SwiftUI
import CoreText

// The phase grid as a coach PDF (22 Dec 2026): bilingual, Chinese first like
// the weekly sheet; landscape A4; five session columns; empty boxes marked.

struct GuidePhaseGridFacts {
    var academy: String
    var age: String
    var track: String
    var phase: Int
    var purpose: GuideLine
    var checks: [GuideLine]
    var className: String?
    var chineseFirst: Bool
    var boxes: [GuidePhaseGrid.Box]
    var draft: Bool
    /// Inclusive session stretch for a partial export. nil prints the whole phase.
    var sessionFrom: Int? = nil
    var sessionTo: Int? = nil

    var sessionRange: ClosedRange<Int>? {
        guard let from = sessionFrom, let to = sessionTo else { return nil }
        return min(from, to)...max(from, to)
    }

    var fileStem: String {
        let who = className.map { $0.replacingOccurrences(of: " ", with: "") + "_" } ?? ""
        let stretch = sessionRange.map { "_S\($0.lowerBound)-\($0.upperBound)" } ?? ""
        return "PhasePlan_\(who)\(age)\(track)_P\(phase)\(stretch)"
    }

    @MainActor
    static func guide(age: String, track: String, phase: Int, chineseFirst: Bool) -> GuidePhaseGridFacts? {
        guard let pathway = Guide.shared.pathway(age: age, track: track),
              let p = GuidePhaseGrid.phaseModel(pathway: pathway, phase: phase) else { return nil }
        let org = OrganizationStore.homeIdentity
        return GuidePhaseGridFacts(
            academy: org.name.isEmpty ? (org.chineseName.isEmpty ? "Hoopsidian" : org.chineseName) : org.name,
            age: age, track: track, phase: phase,
            purpose: GuideLine(en: p.purpose, zh: p.purposeZh),
            checks: zip(p.checks, p.checksZh ?? p.checks).map { GuideLine(en: $0, zh: $1) },
            className: nil, chineseFirst: chineseFirst,
            boxes: GuidePhaseGrid.guideBoxes(age: age, track: track, phase: phase),
            draft: pathway.isDraft)
    }

    @MainActor
    static func ofClass(_ program: Program, sessions: [SessionEvent], drills: [DrillItem],
                        phase: Int, chineseFirst: Bool) -> GuidePhaseGridFacts? {
        guard let guide = program.skillTargets?.guide,
              let pathway = Guide.shared.pathway(age: guide.age, track: guide.track),
              let p = GuidePhaseGrid.phaseModel(pathway: pathway, phase: phase) else { return nil }
        let org = OrganizationStore.homeIdentity
        let byId = Dictionary(drills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return GuidePhaseGridFacts(
            academy: org.name.isEmpty ? (org.chineseName.isEmpty ? "Hoopsidian" : org.chineseName) : org.name,
            age: guide.age, track: guide.track, phase: phase,
            purpose: GuideLine(en: p.purpose, zh: p.purposeZh),
            checks: zip(p.checks, p.checksZh ?? p.checks).map { GuideLine(en: $0, zh: $1) },
            className: program.name, chineseFirst: chineseFirst,
            boxes: GuidePhaseGrid.classBoxes(program: program, phase: phase, sessions: sessions, drills: byId),
            draft: pathway.isDraft)
    }
}

private struct PhasePrintBand {
    let stage: String
    let lanes: Range<Int>
    let places: [GuidePhaseGrid.LanePlace]
    let drillCount: Int
    let rules: [Int: [String]]

    static let gridHeight: CGFloat = 406
    static let lineHeight: CGFloat = 12
    static let minimumDrillHeight: CGFloat = 32
    var drillsOnPage: Int { max(0, min(drillCount, lanes.upperBound) - lanes.lowerBound) }
    var minimumHeight: CGFloat { fixedHeight + CGFloat(drillsOnPage) * Self.minimumDrillHeight }
    var fixedHeight: CGFloat {
        let lines = lanes.count - drillsOnPage
        let textHeight = CGFloat(lines) * Self.lineHeight
        return 16 + (drillsOnPage == 0 ? max(40, textHeight) : textHeight)
    }
}

/// Stored words for one drill on a stretch export. Empty fields stay empty.
struct GuidePhaseGridDrillNote: Identifiable {
    var id: String
    var name: String
    var nameZh: String?
    var stages: [String]
    var sessions: [Int]
    var howItRuns: String
    var howItRunsZh: String?
    var steps: [String]
    var stepsZh: [String]?
    var points: [String]
    var pointsZh: [String]?
    /// Coach drawing first, else the library diagram. Nil when the drill has none.
    var drawing: DrillDrawing? = nil
}

enum GuidePhaseGridNotes {
    /// Unique drills whose bars cover the stretch, in first-seen order.
    /// Text comes from the library row (with any coach edit) or the personal drill.
    @MainActor
    static func notes(boxes: [GuidePhaseGrid.Box], range: ClosedRange<Int>,
                      drills: [DrillItem], pendingLibrary: [String: LibraryEdit] = [:],
                      pendingOwn: [UUID: DrillItem] = [:]) -> [GuidePhaseGridDrillNote] {
        let stored = Dictionary(drills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var order: [String] = []
        var found: [String: GuidePhaseGridDrillNote] = [:]
        for session in range {
            for stage in GuidePhaseGrid.stages {
                guard let box = GuidePhaseGrid.box(boxes, session: session, stage: stage) else { continue }
                for drill in box.drills {
                    let key = drill.libraryKey ?? drill.drillId?.uuidString ?? drill.name
                    if var note = found[key] {
                        if !note.stages.contains(stage) { note.stages.append(stage) }
                        if !note.sessions.contains(session) { note.sessions.append(session) }
                        found[key] = note
                    } else {
                        order.append(key)
                        found[key] = note(for: drill, key: key, stage: stage, session: session,
                                          stored: stored, pendingLibrary: pendingLibrary, pendingOwn: pendingOwn)
                    }
                }
            }
        }
        return order.compactMap { found[$0] }
    }

    @MainActor
    private static func note(for drill: GuidePhaseGrid.Drill, key: String, stage: String, session: Int,
                             stored: [UUID: DrillItem], pendingLibrary: [String: LibraryEdit],
                             pendingOwn: [UUID: DrillItem]) -> GuidePhaseGridDrillNote {
        if let libraryKey = drill.libraryKey,
           let original = ActivityLibrary.shared.items.first(where: { $0.key == libraryKey }) {
            let record = stored[original.id]
            let activity = original.applying(pendingLibrary[libraryKey] ?? record?.libraryEdit)
            return GuidePhaseGridDrillNote(
                id: key, name: activity.name, nameZh: activity.nameZh ?? drill.nameZh,
                stages: [stage], sessions: [session],
                howItRuns: activity.howItRuns, howItRunsZh: emptyToNil(activity.howItRunsZh),
                steps: activity.steps ?? [], stepsZh: activity.stepsZh,
                points: activity.points ?? [], pointsZh: activity.pointsZh,
                drawing: drawing(record: record, library: activity))
        }
        if let id = drill.drillId, let record = pendingOwn[id] ?? stored[id] {
            if let activity = record.libraryEntry {
                return GuidePhaseGridDrillNote(
                    id: key, name: activity.name, nameZh: activity.nameZh ?? drill.nameZh,
                    stages: [stage], sessions: [session],
                    howItRuns: activity.howItRuns, howItRunsZh: emptyToNil(activity.howItRunsZh),
                    steps: activity.steps ?? [], stepsZh: activity.stepsZh,
                    points: activity.points ?? [], pointsZh: activity.pointsZh,
                    drawing: drawing(record: record, library: activity))
            }
            let cache = DrillChinese.read(record.tags)
            let stepsZh = record.instructions.enumerated().map { cache.match("steps.\($0.offset)", $0.element) ?? "" }
            let pointsZh = record.keyPoints.enumerated().map { cache.match("points.\($0.offset)", $0.element) ?? "" }
            return GuidePhaseGridDrillNote(
                id: key, name: record.name, nameZh: cache.match("name", record.name) ?? drill.nameZh,
                stages: [stage], sessions: [session],
                howItRuns: record.description, howItRunsZh: cache.match("description", record.description),
                steps: record.instructions, stepsZh: stepsZh.contains(where: { !$0.isEmpty }) ? stepsZh : nil,
                points: record.keyPoints, pointsZh: pointsZh.contains(where: { !$0.isEmpty }) ? pointsZh : nil,
                drawing: drawing(record: record, library: nil))
        }
        return GuidePhaseGridDrillNote(
            id: key, name: drill.name, nameZh: drill.nameZh, stages: [stage], sessions: [session],
            howItRuns: "", howItRunsZh: nil, steps: [], stepsZh: nil, points: [], pointsZh: nil)
    }

    /// The coach's own drawing first, else the library diagram. Nothing is invented.
    @MainActor
    static func drawing(record: DrillItem?, library: LibraryActivity?) -> DrillDrawing? {
        if let record,
           let own = record.media.sorted(by: { $0.sortOrder < $1.sortOrder }).compactMap({ DrillDrawingMedia.drawing(for: $0) }).first {
            return own
        }
        if let diagram = library?.diagram, !diagram.steps.isEmpty { return diagram }
        return nil
    }

    struct Slice {
        var left: [GuidePhaseGridDrillNote]
        var right: [GuidePhaseGridDrillNote]
    }

    /// Packs notes onto as many pages as the diagrams need. Left column first.
    static func slices(_ notes: [GuidePhaseGridDrillNote]) -> [Slice] {
        if notes.isEmpty { return [Slice(left: [], right: [])] }
        let budget: CGFloat = 478
        var pages: [Slice] = []
        var i = 0
        while i < notes.count {
            var left: [GuidePhaseGridDrillNote] = []
            var right: [GuidePhaseGridDrillNote] = []
            var leftHeight: CGFloat = 0
            var rightHeight: CGFloat = 0
            while i < notes.count {
                let h = height(notes[i])
                if left.isEmpty || leftHeight + h <= budget {
                    left.append(notes[i]); leftHeight += h; i += 1
                } else if right.isEmpty || rightHeight + h <= budget {
                    right.append(notes[i]); rightHeight += h; i += 1
                } else {
                    break
                }
            }
            pages.append(Slice(left: left, right: right))
        }
        return pages
    }

    static func height(_ note: GuidePhaseGridDrillNote) -> CGFloat {
        var text: CGFloat = 14
        if !note.howItRuns.isEmpty { text += 16 }
        if let zh = note.howItRunsZh, !zh.isEmpty, zh != note.howItRuns { text += 14 }
        guard let drawing = note.drawing, !drawing.steps.isEmpty else { return text + 6 }
        return max(text, 74) + 8
    }

    private static func emptyToNil(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }
}

enum GuidePhaseGridRenderer {
    private static let gridWidth: CGFloat = 794
    fileprivate static let gutter: CGFloat = 88
    fileprivate static func columnWidth(_ count: Int) -> CGFloat { (gridWidth - gutter) / CGFloat(count) }

    @MainActor
    // Rules share one compact text block per session. Measure only actual lines.
    static func ruleRows(_ rules: [SessionRule], chineseFirst: Bool, width: CGFloat) -> [String] {
        let english = SessionRule.common(chinese: false)
        let chinese = SessionRule.common(chinese: true)
        let font = CTFontCreateUIFontForLanguage(.system, 9.5, nil) ?? CTFontCreateWithName("Helvetica" as CFString, 9.5, nil)
        var rows: [String] = []
        for rule in rules {
            let title: String
            if let activity = rule.activity {
                if chineseFirst, let zh = activity.nameZh, !zh.isEmpty { title = zh }
                else { title = activity.name }
            } else if let i = english.firstIndex(of: rule.text) ?? chinese.firstIndex(of: rule.text),
                      english.indices.contains(i), chinese.indices.contains(i) {
                title = chineseFirst ? chinese[i] : english[i]
            } else {
                title = rule.text
            }
            let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let attributed = NSAttributedString(string: text, attributes: [.font: font])
            let typesetter = CTTypesetterCreateWithAttributedString(attributed)
            var start = 0
            while start < attributed.length {
                let length = CTTypesetterSuggestLineBreak(typesetter, start, Double(width - 24))
                let end = length > 0 ? start + length : attributed.length
                let chunk = (text as NSString).substring(with: NSRange(location: start, length: end - start))
                rows.append((start == 0 ? "• " : "  ") + chunk.trimmingCharacters(in: .whitespacesAndNewlines))
                start = end
            }
        }
        return rows
    }

    @MainActor
    static func pages(_ facts: GuidePhaseGridFacts, notes: [GuidePhaseGridDrillNote] = []) -> [AnyView] {
        let total = facts.boxes.map(\.session).max() ?? 0
        let first = max(1, facts.sessionRange?.lowerBound ?? 1)
        let last = min(total, facts.sessionRange?.upperBound ?? total)
        let per = GuidePhaseGrid.columnsPerPage
        var sheets: [([Int], [PhasePrintBand], Int)] = []
        if last >= first {
        for start in stride(from: first, through: last, by: per) {
            let sessions = Array(start...min(last,start + per - 1))
            var bands: [PhasePrintBand] = []
            var available = PhasePrintBand.gridHeight
            var part = 1
            for stage in GuidePhaseGrid.stages {
                let places = GuidePhaseGrid.lanePlaces(boxes: facts.boxes, stage: stage, sessions: sessions)
                var rules: [Int: [String]] = [:]
                if stage == "game" {
                    for n in sessions {
                        let items = GuidePhaseGrid.box(facts.boxes, session: n, stage: stage)?.rules ?? []
                        rules[n] = ruleRows(items, chineseFirst: facts.chineseFirst, width: columnWidth(sessions.count))
                    }
                }
                let ruleCount = rules.values.map(\.count).max() ?? 0
                let drillCount = (places.map(\.lane).max() ?? (ruleCount == 0 ? 0 : -1)) + 1
                let count = max(1, drillCount + ruleCount)
                var lower = 0
                while lower < count {
                    func makeBand(_ upper: Int) -> PhasePrintBand {
                        .init(stage: stage, lanes: lower..<upper, places: places, drillCount: drillCount, rules: rules)
                    }
                    // Keep the block together unless it exceeds a whole sheet.
                    var band = makeBand(count)
                    if band.minimumHeight > available && !bands.isEmpty {
                        sheets.append((sessions,bands,part))
                        part += 1
                        bands = []
                        available = PhasePrintBand.gridHeight
                    }
                    if band.minimumHeight > available {
                        band = makeBand(lower + 1)
                        while band.lanes.upperBound < count {
                            let next = makeBand(band.lanes.upperBound + 1)
                            guard next.minimumHeight <= available else { break }
                            band = next
                        }
                    }
                    bands.append(band)
                    lower = band.lanes.upperBound
                    available -= band.minimumHeight
                }
            }
            if !bands.isEmpty { sheets.append((sessions,bands,part)) }
        }
        }
        let slices = facts.sessionRange == nil ? [] : GuidePhaseGridNotes.slices(notes)
        let pageCount = sheets.count + slices.count
        var pages: [AnyView] = sheets.enumerated().map { index, sheet in
            AnyView(GuidePhaseGridPage(facts: facts, sessions: sheet.0, bands: sheet.1,
                                       part: sheet.2, page: index + 1, pages: pageCount))
        }
        for (offset, slice) in slices.enumerated() {
            pages.append(AnyView(GuidePhaseGridNotesPage(facts: facts, slice: slice,
                                                         page: sheets.count + offset + 1, pages: pageCount)))
        }
        return pages
    }
}

private struct GuidePhaseGridPage: View {
    let facts: GuidePhaseGridFacts
    let sessions: [Int]
    let bands: [PhasePrintBand]
    let part: Int
    let page: Int
    let pages: Int
    private var z: Bool { facts.chineseFirst }
    private let ink = Color(red: 0.06, green: 0.14, blue: 0.22)
    private let soft = Color(white: 0.32)
    private let rule = Color(white: 0.78)
    private let gutter = GuidePhaseGridRenderer.gutter
    private var unit: CGFloat { GuidePhaseGridRenderer.columnWidth(sessions.count) }
    private var first: Int { sessions.first ?? 1 }
    private var last: Int { sessions.last ?? first }
    private var strideHeight: CGFloat {
        let space = PhasePrintBand.gridHeight - bands.reduce(CGFloat.zero) { $0 + $1.fixedHeight }
        let count = bands.reduce(0) { $0 + $1.drillsOnPage }
        return space / CGFloat(max(1, count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text([facts.academy, facts.className].compactMap { $0 }.joined(separator: "   /   "))
                Spacer()
                if facts.draft { Text(z ? "草稿" : "DRAFT").foregroundStyle(Color(red: 0.65, green: 0.22, blue: 0.05)) }
                Text(z ? "阶段计划   /   PHASE PLAN" : "PHASE PLAN   /   阶段计划")
            }.font(.system(size: 10, weight: .semibold)).lineLimit(1).frame(height: 20)
            HStack(alignment: .firstTextBaseline) {
                Text("\(facts.age)   /   " + (z ? "\(facts.track) 级   /   第 \(facts.phase) 阶段" : "Level \(facts.track)   /   Phase \(facts.phase)"))
                    .font(.system(size: 20,weight: .bold))
                Spacer()
                if part > 1 { Text(z ? "续页 \(part)" : "Continued · \(part)").font(.system(size: 10,weight: .bold)) }
                Text(z ? "第 \(first)–\(last) 节" : "Sessions \(first)–\(last)").font(.system(size: 14,weight: .semibold))
            }.frame(height: 39)
            HStack(spacing: 0) {
                Text(z ? "训练环节" : "Block").frame(width: gutter)
                ForEach(sessions, id: \.self) { n in
                    let changed = facts.boxes.contains { $0.session == n && $0.handChanged }
                    Text((z ? "第 \(n) 节" : "Session \(n)") + (changed ? " *" : "")).frame(width: unit)
                }
            }.font(.system(size: 11,weight: .bold)).foregroundStyle(.white).frame(height: 27).background(ink)
            ForEach(bands.indices, id: \.self) { i in band(bands[i]) }
            Spacer(minLength: 0)
            HStack {
                Text(z ? "教练记录" : "Coach notes").font(.system(size: 10,weight: .semibold))
                Rectangle().fill(rule).frame(height: 0.6).offset(y: 5)
            }.frame(height: 26)
            HStack {
                Text(z ? "横条覆盖的每节课均安排该训练   ·   * 该课次已单独调整" : "Repeat each drill across its full bar   ·   * Session adjusted individually")
                Spacer()
                Text("\(page)  /  \(pages)").bold()
            }.font(.system(size: 9)).foregroundStyle(soft).frame(height: 21)
        }
        .foregroundStyle(ink)
        .padding(.horizontal,24).padding(.vertical,20)
        .frame(width: 842,height: 595).background(.white).environment(\.colorScheme,.light)
    }

    private func band(_ b: PhasePrintBand) -> some View {
        let h = strideHeight * CGFloat(b.drillsOnPage) + b.fixedHeight
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text(GuidePhaseGrid.stageTitle(b.stage, chinese: z)).font(.system(size: 11,weight: .bold))
                    Text(GuidePhaseGrid.stageTitle(b.stage, chinese: !z)).font(.system(size: 9))
                    Text("\(GuidePhaseGrid.stageMinutes(b.stage)) " + (z ? "分钟" : "min")).font(.system(size: 9,weight: .semibold))
                }.frame(width: gutter,height: h).background(Color(white: 0.94))
                ForEach(sessions,id: \.self) { n in
                    let empty = b.lanes.lowerBound == 0 && (b.rules[n] ?? []).isEmpty && !b.places.contains { $0.spanStart <= n && n <= $0.spanEnd }
                    Text(empty ? (z ? "待填写" : "Still to fill") : "")
                        .font(.system(size: 9)).foregroundStyle(soft)
                        .frame(width: unit,height: h)
                        .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 0.5) }
                }
            }
            ForEach(sessions, id: \.self) { n in
                let rows = b.rules[n] ?? []
                ForEach(rows.indices.filter { b.lanes.contains(b.drillCount + $0) }, id: \.self) { i in
                    let line = i - max(0, b.lanes.lowerBound - b.drillCount)
                    Text(verbatim: rows[i])
                        .font(.system(size: 9.5)).minimumScaleFactor(0.8).lineLimit(1)
                        .frame(width: unit - 16, height: PhasePrintBand.lineHeight, alignment: .leading)
                        .offset(x: gutter + CGFloat(n - first) * unit + 8,
                                y: 8 + CGFloat(b.drillsOnPage) * strideHeight + CGFloat(line) * PhasePrintBand.lineHeight)
                }
            }
            ForEach(b.places.filter { b.lanes.contains($0.lane) }, id: \.key) { p in
                let n = max(first,p.spanStart)
                let width = unit * CGFloat(min(last,p.spanEnd) - n + 1) - 8
                if let drill = GuidePhaseGrid.box(facts.boxes,session: n,stage: b.stage)?.drills.first(where: { GuidePhaseGrid.laneKey($0) == p.key }) {
                    bar(drill,width: width)
                        .offset(x: gutter + CGFloat(n - first) * unit + 4, y: 8 + max(0, (strideHeight - 66) / 2) + CGFloat(p.lane - b.lanes.lowerBound) * strideHeight)
                }
            }
        }.overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 0.7) }
    }

    private func bar(_ d: GuidePhaseGrid.Drill,width: CGFloat) -> some View {
        let second = d.title(chinese: !z)
        let title = d.title(chinese: z)
        let height = min(66, strideHeight - 3)
        return VStack(alignment: .leading,spacing: 1) {
            Text((d.spanStart < first ? "‹ " : "") + title + (d.spanEnd > last ? " ›" : ""))
                .font(.system(size: 10.5,weight: .semibold)).layoutPriority(1)
            if second != title && !second.isEmpty {
                Text(second).font(.system(size: 9)).foregroundStyle(soft)
            }
        }
        .lineLimit(3).minimumScaleFactor(0.82)
        .padding(.horizontal,7).padding(.vertical,2)
        .padding(.trailing,d.spans && width > 260 ? 78 : 0)
        .frame(width: width,height: height,alignment: .leading)
        .overlay(alignment: .trailing) {
            if d.spans && width > 260 {
                Text((z ? "课次 " : "Sessions ") + "\(d.spanStart)–\(d.spanEnd)")
                    .font(.system(size: 9,weight: .semibold)).foregroundStyle(soft)
                    .padding(.trailing,10)
            }
        }
        .background(Color(red: 0.94,green: 0.96,blue: 0.98))
        .overlay(alignment: .leading) { Rectangle().fill(ink).frame(width: 2) }
        .overlay { Rectangle().strokeBorder(Color(white:0.68),lineWidth:0.5) }
    }
}

private struct GuidePhaseGridNotesPage: View {
    let facts: GuidePhaseGridFacts
    let slice: GuidePhaseGridNotes.Slice
    let page: Int
    let pages: Int
    private var z: Bool { facts.chineseFirst }
    private let ink = Color(red: 0.06, green: 0.14, blue: 0.22)
    private let soft = Color(white: 0.32)
    private let rule = Color(white: 0.78)
    private var first: Int { facts.sessionRange?.lowerBound ?? 1 }
    private var last: Int { facts.sessionRange?.upperBound ?? first }
    private var empty: Bool { slice.left.isEmpty && slice.right.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text([facts.academy, facts.className].compactMap { $0 }.joined(separator: "   /   "))
                Spacer()
                if facts.draft { Text(z ? "草稿" : "DRAFT").foregroundStyle(Color(red: 0.65, green: 0.22, blue: 0.05)) }
                Text(z ? "训练说明   /   DRILL NOTES" : "DRILL NOTES   /   训练说明")
            }.font(.system(size: 10, weight: .semibold)).lineLimit(1).frame(height: 20)
            HStack(alignment: .firstTextBaseline) {
                Text("\(facts.age)   /   " + (z ? "\(facts.track) 级   /   第 \(facts.phase) 阶段" : "Level \(facts.track)   /   Phase \(facts.phase)"))
                    .font(.system(size: 20,weight: .bold))
                Spacer()
                Text(z ? "第 \(first)–\(last) 节" : "Sessions \(first)–\(last)").font(.system(size: 14,weight: .semibold))
            }.frame(height: 39)
            if empty {
                Text(z ? "这一段还没有安排训练。" : "No drills are placed in this stretch.")
                    .font(.system(size: 12)).foregroundStyle(soft).padding(.top, 12)
            } else {
                HStack(alignment: .top, spacing: 18) {
                    GuidePhaseGridNoteColumn(notes: slice.left, chineseFirst: z)
                    GuidePhaseGridNoteColumn(notes: slice.right, chineseFirst: z)
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            HStack {
                Text(z ? "每项只取训练原文的第一句。有图的训练在说明旁印出现成的图。" : "Each line is the first sentence of the stored drill text. A stored diagram sits beside that drill.")
                Spacer()
                Text("\(page)  /  \(pages)").bold()
            }.font(.system(size: 9)).foregroundStyle(soft).frame(height: 21)
        }
        .foregroundStyle(ink)
        .padding(.horizontal,24).padding(.vertical,20)
        .frame(width: 842,height: 595).background(.white).environment(\.colorScheme,.light)
    }
}

private struct GuidePhaseGridNoteColumn: View {
    let notes: [GuidePhaseGridDrillNote]
    let chineseFirst: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(notes) { note in
                GuidePhaseGridNoteBlock(note: note, chineseFirst: chineseFirst)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GuidePhaseGridNoteBlock: View {
    let note: GuidePhaseGridDrillNote
    let chineseFirst: Bool
    private let ink = Color(red: 0.06, green: 0.14, blue: 0.22)
    private let soft = Color(white: 0.32)
    private let rule = Color(white: 0.78)

    var body: some View {
        let title = chineseFirst ? ((note.nameZh?.isEmpty == false) ? note.nameZh! : note.name) : (note.name.isEmpty ? (note.nameZh ?? "") : note.name)
        let other = chineseFirst ? note.name : (note.nameZh ?? "")
        let howSource = chineseFirst ? ((note.howItRunsZh?.isEmpty == false) ? note.howItRunsZh! : note.howItRuns) : note.howItRuns
        let howOtherSource = chineseFirst ? note.howItRuns : (note.howItRunsZh ?? "")
        let how = firstSentence(howSource)
        let howOther = firstSentence(howOtherSource)
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(.system(size: 10, weight: .bold)).lineLimit(1)
                if !other.isEmpty, other != title {
                    Text(other).font(.system(size: 8.5)).foregroundStyle(soft).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(placeLine(note)).font(.system(size: 8, weight: .semibold)).foregroundStyle(soft).lineLimit(1)
            }
            if let drawing = note.drawing, !drawing.steps.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    GuidePhaseGridNoteDiagrams(drawing: drawing)
                    description(how: how, howOther: howOther)
                }
            } else {
                description(how: how, howOther: howOther)
            }
        }
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 0.5) }
        .foregroundStyle(ink)
    }

    @ViewBuilder
    private func description(how: String, howOther: String) -> some View {
        if !how.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(how).font(.system(size: 8.5)).lineLimit(3)
                if !howOther.isEmpty, howOther != how {
                    Text(howOther).font(.system(size: 8)).foregroundStyle(soft).lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// First sentence of the stored how-it-runs line. Nothing is rewritten.
    private func firstSentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let stops: [Character] = [".", "。", "!", "！"]
        if let i = trimmed.firstIndex(where: { stops.contains($0) }) { return String(trimmed[...i]) }
        return trimmed
    }

    private func placeLine(_ note: GuidePhaseGridDrillNote) -> String {
        let blocks = note.stages.map { GuidePhaseGrid.stageTitle($0, chinese: chineseFirst) }.joined(separator: " · ")
        let sessions = sessionLine(note.sessions)
        return blocks + "   " + sessions
    }

    private func sessionLine(_ sessions: [Int]) -> String {
        let sorted = sessions.sorted()
        guard let first = sorted.first else { return "" }
        var ranges: [(Int, Int)] = []
        var start = first, end = first
        for n in sorted.dropFirst() {
            if n == end + 1 { end = n }
            else { ranges.append((start, end)); start = n; end = n }
        }
        ranges.append((start, end))
        let body = ranges.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)–\($0.1)" }.joined(separator: ", ")
        return chineseFirst ? "第 \(body) 节" : "Sessions \(body)"
    }
}

/// Existing diagram pictures, consecutive steps side by side.
private struct GuidePhaseGridNoteDiagrams: View {
    let drawing: DrillDrawing
    private let rule = Color(white: 0.78)
    private let soft = Color(white: 0.32)

    var body: some View {
        let count = max(1, drawing.steps.count)
        let height: CGFloat = count > 2 ? 58 : 68
        let natural = min(78, height * JournalPlayCourt.aspectRatio(drawing.court))
        let width = min(natural, max(36, 210 / CGFloat(count) - 4))
        HStack(alignment: .top, spacing: 4) {
            ForEach(Array(drawing.steps.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 1) {
                    JournalPlayDiagramView(diagram: step.diagram, court: drawing.court, compact: true)
                        .environment(\.playThemeOverride, .classic)
                        .frame(width: width, height: height)
                        .overlay { Rectangle().stroke(rule, lineWidth: 0.4) }
                    if count > 1 {
                        Text("\(index + 1)").font(.system(size: 7, weight: .semibold)).foregroundStyle(soft)
                    }
                }
            }
        }
    }
}
