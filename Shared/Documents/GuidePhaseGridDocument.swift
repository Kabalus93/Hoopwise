import SwiftUI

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

    var fileStem: String {
        let who = className.map { $0.replacingOccurrences(of: " ", with: "") + "_" } ?? ""
        return "PhasePlan_\(who)\(age)\(track)_P\(phase)"
    }

    @MainActor
    static func guide(age: String, track: String, phase: Int, chineseFirst: Bool) -> GuidePhaseGridFacts? {
        guard let pathway = Guide.shared.pathway(age: age, track: track),
              let p = GuidePhaseGrid.phaseModel(pathway: pathway, phase: phase) else { return nil }
        let org = OrganizationStore.homeIdentity
        return GuidePhaseGridFacts(
            academy: org.name.isEmpty ? (org.chineseName.isEmpty ? "HoopWise" : org.chineseName) : org.name,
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
            academy: org.name.isEmpty ? (org.chineseName.isEmpty ? "HoopWise" : org.chineseName) : org.name,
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
}

enum GuidePhaseGridRenderer {
    @MainActor
    static func pages(_ facts: GuidePhaseGridFacts) -> [AnyView] {
        let total = facts.boxes.map(\.session).max() ?? 0
        let per = GuidePhaseGrid.columnsPerPage
        var sheets: [([Int], [PhasePrintBand], Int)] = []
        for start in stride(from: 1, through: total, by: per) {
            let sessions = Array(start...min(total,start + per - 1))
            var bands: [PhasePrintBand] = []
            var available = 8
            var part = 1
            for stage in GuidePhaseGrid.stages {
                let places = GuidePhaseGrid.lanePlaces(boxes: facts.boxes, stage: stage, sessions: sessions)
                let count = (places.map(\.lane).max() ?? 0) + 1
                var lower = 0
                while lower < count {
                    if available == 0 || (count <= 8 && count > available) {
                        sheets.append((sessions,bands,part))
                        part += 1
                        bands = []
                        available = 8
                    }
                    let length = min(count - lower, available)
                    bands.append(.init(stage: stage, lanes: lower..<(lower + length), places: places))
                    lower += length
                    available -= length
                }
            }
            if !bands.isEmpty { sheets.append((sessions,bands,part)) }
        }
        return sheets.enumerated().map { index, sheet in
            AnyView(GuidePhaseGridPage(facts: facts, sessions: sheet.0, bands: sheet.1,
                                       part: sheet.2, page: index + 1, pages: sheets.count))
        }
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
    private let gutter: CGFloat = 88
    private var unit: CGFloat { (794 - gutter) / CGFloat(sessions.count) }
    private var first: Int { sessions.first ?? 1 }
    private var last: Int { sessions.last ?? first }
    private var strideHeight: CGFloat { (406 - CGFloat(bands.count) * 16) / CGFloat(max(1,bands.reduce(0) { $0 + $1.lanes.count })) }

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
        let h = strideHeight * CGFloat(b.lanes.count) + 16
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                VStack(spacing: 3) {
                    Text(GuidePhaseGrid.stageTitle(b.stage, chinese: z)).font(.system(size: 11,weight: .bold))
                    Text(GuidePhaseGrid.stageTitle(b.stage, chinese: !z)).font(.system(size: 9))
                    Text("\(GuidePhaseGrid.stageMinutes(b.stage)) " + (z ? "分钟" : "min")).font(.system(size: 9,weight: .semibold))
                }.frame(width: gutter,height: h).background(Color(white: 0.94))
                ForEach(sessions,id: \.self) { n in
                    let empty = !b.places.contains { $0.spanStart <= n && n <= $0.spanEnd }
                    Text(empty ? (z ? "待填写" : "Still to fill") : "")
                        .font(.system(size: 9)).foregroundStyle(soft)
                        .frame(width: unit,height: h)
                        .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 0.5) }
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
