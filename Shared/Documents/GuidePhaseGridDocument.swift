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

enum GuidePhaseGridRenderer {
    @MainActor
    static func pages(_ facts: GuidePhaseGridFacts) -> [AnyView] {
        let total = GuidePhaseGrid.sessionCount(age: facts.age, track: facts.track)
        let per = GuidePhaseGrid.columnsPerPage
        let pageCount = (total + per - 1) / per
        return (0..<pageCount).map { i in
            let start = i * per + 1
            let end = min(start + per - 1, total)
            return AnyView(GuidePhaseGridPage(facts: facts, sessions: Array(start...end),
                                              page: i + 1, pages: pageCount, showLead: i == 0))
        }
    }
}

private let gridInk = Color(red: 0.11, green: 0.12, blue: 0.14)
private let gridSoft = Color(red: 0.42, green: 0.44, blue: 0.48)
private let gridHair = Color(red: 0.80, green: 0.81, blue: 0.83)

struct GuidePhaseGridPage: View {
    let facts: GuidePhaseGridFacts
    let sessions: [Int]
    let page: Int
    let pages: Int
    let showLead: Bool

    private var z: Bool { facts.chineseFirst }
    private var size: CGSize { GuideSheetRenderer.landscapeSize }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if showLead { lead }
            grid
            Spacer(minLength: 0)
            footer
        }
        .padding(22)
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(Color.white)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(facts.academy).font(.system(size: 11, weight: .bold)).foregroundStyle(gridInk)
            Spacer()
            Text(facts.chineseFirst
                 ? "阶段计划 · Phase plan"
                 : "Phase plan · 阶段计划")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(gridSoft)
        }
    }

    private var lead: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titleLine).font(.system(size: 16, weight: .bold)).foregroundStyle(gridInk)
            if let name = facts.className {
                Text(name).font(.system(size: 10)).foregroundStyle(gridSoft)
            }
            if facts.draft {
                Text(facts.chineseFirst ? "草稿 · 尚未审定" : "Draft · not yet reviewed")
                    .font(.system(size: 8)).foregroundStyle(.orange)
            }
        }
    }

    private var titleLine: String {
        let level = Guide.shared.trackTitle(facts.track, chinese: facts.chineseFirst)
        if facts.chineseFirst {
            return "\(facts.age) · \(level) · 第 \(facts.phase) 阶段"
        }
        return "\(facts.age) · \(level) · Phase \(facts.phase)"
    }

    private var grid: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 78)
                ForEach(sessions, id: \.self) { n in
                    Text(facts.chineseFirst ? "第 \(n) 节" : "Session \(n)")
                        .font(.system(size: 9, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .background(Color(white: 0.95))
            ForEach(GuidePhaseGrid.stages, id: \.self) { stage in
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(GuidePhaseGrid.stageTitle(stage, chinese: facts.chineseFirst))
                            .font(.system(size: 9, weight: .bold))
                        Text(facts.chineseFirst
                             ? "\(GuidePhaseGrid.stageMinutes(stage)) 分钟"
                             : "\(GuidePhaseGrid.stageMinutes(stage)) min")
                            .font(.system(size: 7.5)).foregroundStyle(gridSoft)
                    }
                    .frame(width: 78, alignment: .leading)
                    .padding(6)
                    GeometryReader { geo in
                        let unit = geo.size.width / CGFloat(max(sessions.count, 1))
                        HStack(spacing: 0) {
                            ForEach(pageRuns(stage: stage), id: \.start) { run in
                                cell(session: run.start, stage: stage, columns: run.columns)
                                    .frame(width: unit * CGFloat(run.columns), alignment: .topLeading)
                            }
                        }
                    }
                    .frame(height: showLead ? 118 : 140)
                }
                .overlay(alignment: .bottom) { Rectangle().fill(gridHair).frame(height: 0.6) }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(gridHair).frame(height: 0.8) }
    }

    private struct PageRun: Hashable {
        var start: Int
        var columns: Int
    }

    private func pageRuns(stage: String) -> [PageRun] {
        var runs: [PageRun] = []
        var n = sessions.first ?? 1
        let last = sessions.last ?? n
        while n <= last {
            runs.append(PageRun(start: n, columns: 1))
            n += 1
        }
        return runs
    }

    @ViewBuilder
    private func cell(session: Int, stage: String, columns: Int) -> some View {
        let box = GuidePhaseGrid.box(facts.boxes, session: session, stage: stage)
        VStack(alignment: .leading, spacing: 2) {
            if let box, box.stillToFill {
                Text(facts.chineseFirst ? "待填写" : "Still to fill")
                    .font(.system(size: 8, weight: .medium)).foregroundStyle(.orange)
            } else if let box {
                ForEach(box.drills) { d in
                    bilingual(GuideLine(en: d.name, zh: d.nameZh), size: 8, weight: .medium)
                }
                if box.handChanged {
                    Text(facts.chineseFirst ? "这节课已改" : "Changed on the session")
                        .font(.system(size: 7)).foregroundStyle(.orange)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: showLead ? 118 : 140, alignment: .topLeading)
    }

    private var footer: some View {
        HStack {
            Text(facts.academy).font(.system(size: 8)).foregroundStyle(gridSoft)
            Spacer()
            Text("\(page)/\(pages)").font(.system(size: 8)).foregroundStyle(gridSoft)
        }
    }

    private func bilingual(_ line: GuideLine, size: CGFloat, weight: Font.Weight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(z ? (line.zh ?? line.en) : line.en)
                .font(.system(size: size, weight: weight)).foregroundStyle(gridInk)
            if let second = z ? (line.zh == nil || line.zh == line.en ? nil : line.en) : line.zh {
                Text(second).font(.system(size: max(size - 1.2, 6.5))).foregroundStyle(gridSoft)
            }
        }
    }
}
