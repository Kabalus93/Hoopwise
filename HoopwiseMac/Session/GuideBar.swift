import SwiftUI

// A Guide session's bar over its plan (LEDGER PLN-004, PLN-020): where the
// session sits in the pathway, the phase checks (in or out), and the coach's
// rating of the phase's team skills — the iPhone's three words, as a table.

struct GuideBar: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let session: SessionEvent
    let context: GuideSessionContext
    let canEdit: Bool
    @State private var rating = false
    @State private var sheet: ContractDocument?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var phase: Guide.Phase? { context.pathway.phases.first { $0.phase == context.ref.phase } }
    private var checkRungs: [GuideRung] { phase.map(GuideCheck.rungs(for:)) ?? [] }
    private var hasChecks: Bool { !(context.ref.checkAreas ?? []).isEmpty }
    private var ratingRungs: [GuideRung] { phase.map { GuideRatings.rungs(for: $0, age: context.age) } ?? [] }

    var body: some View {
        HStack(spacing: 12) {
            Label(context.headline(chinese: zh), systemImage: "map")
                .font(.mac(.callout))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help(context.headline(chinese: zh))
            if !context.empties.isEmpty {
                Text(tr("\(context.empties.count) not in the library yet", "\(context.empties.count) 项训练库中还没有"))
                    .font(.mac(.caption)).foregroundStyle(.orange)
                    .help(context.empties.compactMap { $0.rung.map { Guide.shared.rungLabel($0, age: context.age, chinese: zh) } }
                            .joined(separator: "\n"))
            }
            Spacer(minLength: 8)
            if canEdit, !checkRungs.isEmpty {
                Toggle(tr("Phase Checks", "阶段测试"), isOn: Binding(get: { hasChecks }, set: { setChecks($0) }))
                    .toggleStyle(.checkbox)
                    .help(hasChecks ? tr("Take the phase checks out of this session", "把阶段测试移出这节课")
                                    : tr("Put the phase checks in this session (a test day)", "把阶段测试加入这节课（测试日）"))
            }
            Button(tr("Phase Plan", "阶段计划")) {
                GuidePhaseGridWindow.open(GuidePhaseGridTarget(age: context.age, track: context.pathway.track,
                                                               phase: context.ref.phase, programId: context.programId))
            }
            .help(tr("This phase as a grid of every session and stage", "这个阶段每一节课、每一部分的计划表"))
            .accessibilityIdentifier("guide.phasePlan")
            Button(tr("Session Sheet…", "课程单…")) { openSessionSheet() }
                .help(tr("This session as printable A4 pages: the blocks at a glance, then a page for each activity", "这节课的 A4 课程单：先看三部分，再每个活动一页"))
                .accessibilityIdentifier("guide.sessionSheet")
            if !ratingRungs.isEmpty {
                Button(tr("Coach Rating…", "教练评分…")) { rating = true }
                    .help(tr("Rate each athlete on this phase's team skills", "按本阶段的团队技能给每位学员评分"))
            }
        }
        .sheet(item: $sheet) { ContractDocumentSheet(document: $0) }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_GUIDE_SHEET"] == "session" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { openSessionSheet() }
            }
        }
        #endif
        .sheet(isPresented: $rating) {
            GuideRatingTable(sessionId: session.id, rungs: ratingRungs, age: context.age, canEdit: canEdit)
                .environmentObject(data)
        }
    }

    private func openSessionSheet() {
        let facts = GuideSessionSheetFacts.make(session: session, plan: context.plan, pathway: context.pathway)
        if let url = GuideSheetFile.write(GuideSheetRenderer.sessionPages(facts), stem: facts.fileStem) {
            sheet = ContractDocument(url: url, title: tr("Session Sheet", "课程单"))
        }
    }

    private func setChecks(_ on: Bool) {
        data.setGuideChecks(sessionId: session.id, on: on)
        let id = session.id
        undoManager?.registerUndo(withTarget: data) { dm in dm.setGuideChecks(sessionId: id, on: !on) }
        undoManager?.setActionName(on ? tr("Add Phase Checks", "加入阶段测试") : tr("Remove Phase Checks", "移除阶段测试"))
    }
}

/// Each athlete (present once roll call started, else expected) against the
/// phase's team skills: Not yet · Sometimes · Most of the time, or not rated.
/// A change is written at once (setGuideRatings) and is one undo step.
struct GuideRatingTable: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID
    let rungs: [GuideRung]
    let age: String
    let canEdit: Bool

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }
    private var athletes: [Student] {
        guard let session else { return [] }
        return GuideRatings.athletes(of: session, programs: data.programs)
            .compactMap { id in data.students.first { $0.id == id } }
    }

    var body: some View {
        let ratings = session?.curriculum.guideRatings ?? []
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Coach Rating", "教练评分")).font(.headline)
                Text(tr("In the session's game, how often does each athlete do it? There is no pass mark; the words build the group's standing on each skill.",
                        "在这节课的比赛中，每位学员做到的频率如何？没有及格线；这些评价组成全组在每项技能上的情况。"))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            Divider()
            if athletes.isEmpty {
                ContentUnavailableView(tr("No Athletes", "没有学员"), systemImage: "person.2.slash")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                        GridRow {
                            Text(tr("Athlete", "学员")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(rungs, id: \.id) { rung in
                                Text(Guide.shared.rungLabel(rung, age: age, chinese: zh))
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                    .frame(width: 180, alignment: .leading)
                            }
                        }
                        Divider()
                        ForEach(athletes) { student in
                            GridRow {
                                HStack(spacing: 8) {
                                    AthleteAvatar(student: student, size: 24)
                                    Text(student.primaryDisplayName)
                                }
                                ForEach(rungs, id: \.id) { rung in
                                    Picker(Guide.shared.rungLabel(rung, age: age, chinese: zh), selection: Binding(
                                        get: { GuideRatings.value(ratings, athlete: student.id, rung: rung.id) },
                                        set: { set($0, athlete: student.id, rung: rung.id) })) {
                                        Text("—").tag(GuideRatingValue?.none)
                                        ForEach(GuideRatingValue.allCases, id: \.self) { v in
                                            Text(v.title(chinese: zh)).tag(Optional(v))
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 180)
                                    .disabled(!canEdit)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            Divider()
            HStack {
                let rated = Set(ratings.map(\.athleteId)).intersection(athletes.map(\.id)).count
                Text(tr("\(rated) of \(athletes.count) athletes rated", "已评 \(rated)/\(athletes.count) 名学员"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(minWidth: 560, idealWidth: 220 + CGFloat(rungs.count) * 196, minHeight: 420)
    }

    private func set(_ value: GuideRatingValue?, athlete: UUID, rung: String) {
        guard let before = session?.curriculum.guideRatings else { return }
        let next = GuideRatings.setting(value, athlete: athlete, rung: rung, in: before)
        data.setGuideRatings(sessionId: sessionId, ratings: next)
        let id = sessionId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setGuideRatings(sessionId: id, ratings: before) }
        undoManager?.setActionName(tr("Coach Rating", "教练评分"))
    }
}
