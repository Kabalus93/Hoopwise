import SwiftUI

// THE GAMES DASHBOARD (14 November 2026, Luther: "the game page beside the
// record of games should have a ready dashboard … chemistry … well designed
// in the language of the app"). Beside the game list on iPad / Mac, under it
// on the phone. Reads GameStatsReport (per-game numbers) and GameChemistry
// (the basket logs): how baskets are made, who connects with whom, who sets
// the table. A scope switch reads this session or the whole program.
//
// REWORKED 28 Nov 2026 (Luther: "is this the best we can do in terms of
// insight?" → "build all 7, and rework the UI"). The page now reads RESULTS
// first (Services/GameImpact.swift): who makes their team win, which pairs
// win together, whether what was trained showed up in games, where the
// ratings and the games disagree, and what to watch — each saying how many
// games it stands on, and silent until there are enough. Counting (how they
// score, connections) comes after, and a connection needs to have happened
// at least twice ("100% of his assisted baskets" used to be one basket).
//
// STORY FIRST (28 Nov 2026, later; Luther: "still not convinced" — "just
// lists of numbers, too many cards, numbers hard to trust … story first, but
// give me a way to change that within the app, reorganize or choose styles").
// The page opens on up to three SENTENCES (Services/GameStory.swift), each
// with what it means and how many games it stands on; a tap opens its
// numbers. Everything else is ONE pane of folded rows. ⋯ → Customize picks
// the style (Story · Brief · Detailed) and reorders or hides the sections —
// kept on the device.

struct GameDashboardView: View {
    /// The program's sessions (coaches' lines already removed).
    let programSessions: [SessionEvent]
    let session: SessionEvent
    let roster: [UUID]
    let students: [Student]
    let excluding: Set<UUID>
    /// Which part to draw. On a wide page the Games tab puts the SUMMARY
    /// beside the game list and the RESULTS under both, across the whole
    /// width (28 Nov 2026, Luther, marking the empty half under a short game
    /// list: "use this space too … it feels packed, repetitive too").
    var part: Part = .all
    enum Part { case all, summary, results }
    /// The athlete whose ratings a disagreement asks to look at again.
    @State private var reevaluating: Student?
    /// The width the results have, to lay them out in one column or two.
    @State private var resultsWidth: CGFloat = 0
    @EnvironmentObject private var dataManager: DataManager
    /// The results reading of the whole program — worked out off the draw.
    @State private var analysis = GameImpact.Report()
    @State private var showAllImpact = false
    /// The whole program's counted numbers — what the story is told from.
    @State private var programCounted: Counted?
    @State private var programReport: GameStatsReport.Report?
    /// The takeaway whose numbers are open, and the folded rows that are.
    @State private var openTakeaway: String?
    @State private var openSections: Set<GameDashboardSection> = []
    @State private var customizing = false
    @AppStorage(GameDashboardLayout.styleKey) private var styleRaw = GameDashboardStyle.story.rawValue
    @AppStorage(GameDashboardLayout.orderKey) private var orderRaw = ""
    @AppStorage(GameDashboardLayout.hiddenKey) private var hiddenRaw = ""
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.analyticsWindow) private var inWindow

    private var style: GameDashboardStyle { GameDashboardStyle(rawValue: styleRaw) ?? .story }
    private var hidden: Set<GameDashboardSection> { GameDashboardLayout.hidden(from: hiddenRaw) }
    /// The coach's order, without what they hid.
    private var order: [GameDashboardSection] { GameDashboardLayout.order(from: orderRaw).filter { !hidden.contains($0) } }

    /// What is counted from the games in scope.
    struct Counted {
        let chem: GameChemistry.Summary
        let shooting: [GameStatsReport.ShootingLine]
    }

    /// nil = not chosen yet: this session when it has games, else the program.
    @State private var chosenScope: Scope?
    enum Scope: Hashable { case session, program }
    private var scope: Scope {
        chosenScope ?? (session.games.contains(where: GameStatsReport.played) ? .session : .program)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var hasOtherSessions: Bool { programSessions.contains { $0.id != session.id && !$0.games.isEmpty } }
    private var sessions: [SessionEvent] { scope == .session || !hasOtherSessions ? [session] : programSessions }

    var body: some View {
        // Only what this style and part read: the story's own pane reads
        // the program's numbers, worked out off the draw.
        let needsCounted = style == .detailed || (style == .story && part != .summary)
        let counted = Counted(chem: GameChemistry.summary(sessions: needsCounted ? sessions : [], excluding: excluding),
                              shooting: needsCounted ? GameStatsReport.shooting(sessions: sessions, excluding: excluding) : [])
        VStack(alignment: .leading, spacing: 14) {
            if style == .detailed {
                detailedBody(counted)
            } else {
                storyBody(counted)
            }
        }
        .sheet(item: $reevaluating) { student in
            NavigationStack {
                ScrollView {
                    AthleteSkillsEvaluationCard(student: student, startsEditing: true)
                        .padding(16)
                }
                .navigationTitle(student.primaryDisplayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isChinese ? "完成" : "Done") { reevaluating = nil }
                    }
                }
            }
            .environmentObject(dataManager)
        }
        .sheet(isPresented: $customizing) { GameDashboardCustomizeSheet() }
        .task(id: analysisKey) {
            analysis = makeAnalysis()
            programCounted = Counted(chem: GameChemistry.summary(sessions: programSessions, excluding: excluding),
                                     shooting: GameStatsReport.shooting(sessions: programSessions, excluding: excluding))
            programReport = GameStatsReport.make(sessions: programSessions, roster: roster, current: session, excluding: excluding)
        }
        .accessibilityIdentifier("games.dashboard")
    }

    // MARK: Story style

    @ViewBuilder
    private func storyBody(_ counted: Counted) -> some View {
        if part != .results {
            header(showsScope: false)
            summaryLine
            storyPane
        }
        if part != .summary, style == .story {
            let sections = order.filter { available($0, counted) }
            // The switch stays while the OTHER scope has numbers — a class
            // whose first game has just started must still reach the program's.
            let elsewhere = hasOtherSessions && (programCounted.map { c in order.contains { available($0, c) } } ?? false)
            if !sections.isEmpty || elsewhere {
                HStack(alignment: .firstTextBaseline) {
                    Text(isChinese ? "数字" : "THE NUMBERS").font(.caption.weight(.bold)).monospaced().foregroundStyle(.secondary)
                    Spacer()
                    scopePicker
                }
                .padding(.top, 8)
                if sections.isEmpty {
                    Text(isChinese ? "这节课还没有可统计的数据。" : "Nothing counted in this session yet.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityIdentifier("games.numbers.empty")
                }
                SwiftUI.Group {
                    if resultsWidth >= 700, sections.count >= 4 {
                        let half = (sections.count + 1) / 2
                        HStack(alignment: .top, spacing: 14) {
                            foldPane(Array(sections.prefix(half)), counted)
                            foldPane(Array(sections.dropFirst(half)), counted)
                        }
                    } else if !sections.isEmpty {
                        foldPane(sections, counted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { resultsWidth = $0 }
            }
        }
    }

    /// One quiet line where four tiles used to be.
    @ViewBuilder
    private var summaryLine: some View {
        if let report = programReport, report.games > 0 {
            let points = String(format: "%.1f", report.average[.points] ?? 0)
            let pass = programCounted.flatMap { $0.chem.isEmpty ? nil : "\(Int(($0.chem.assistedShare * 100).rounded()))%" }
            Text(isChinese
                 ? "\(report.games) 场比赛 · 场均 \(points) 分" + (pass.map { " · \($0) 的进球来自传球" } ?? "")
                 : "\(report.games) game\(report.games == 1 ? "" : "s") · \(points) points a game" + (pass.map { " · \($0) of baskets off a pass" } ?? ""))
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("games.story.summary")
        }
    }

    private var takeaways: [GameStory.Takeaway] {
        guard let programCounted else { return [] }
        return GameStory.lead(GameStory.takeaways(report: analysis, shooting: programCounted.shooting,
                                                  chemistry: programCounted.chem, hidden: hidden,
                                                  chinese: isChinese, name: name))
    }

    private var storyPane: some View {
        let lead = takeaways
        return VStack(alignment: .leading, spacing: 0) {
            if lead.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if analysis.hasResults {
                        // Enough games — nothing crosses a threshold, or the
                        // coach hid the sections that would speak.
                        Text(isChinese ? "目前没有特别突出的情况" : "Nothing stands out yet")
                            .font(sizeClass == .regular ? .title2.weight(.semibold) : .title3.weight(.semibold))
                        Text((isChinese
                              ? "两队对抗打了 \(analysis.games.count) 场：没有哪名队员、哪对组合或哪种习惯明显领先或落后。"
                              : "\(analysis.games.count) games between two teams: no player, pair or habit is clearly ahead or behind.")
                             + (hidden.isEmpty ? "" : (isChinese ? " 有些部分已被隐藏（右上角可改）。" : " Some sections are hidden (the sliders button brings them back).")))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(isChinese ? "还不够说出结论" : "Not enough games to say anything yet")
                            .font(sizeClass == .regular ? .title2.weight(.semibold) : .title3.weight(.semibold))
                        Text(isChinese
                             ? "两队对抗打满 \(GameImpact.minimumGames) 场后（目前 \(analysis.games.count) 场），这里会用几句话说出谁让球队赢球、哪些组合更好、练的东西有没有打出来。记分时把得分球员拖到传球的队友身上，还能看出谁和谁有默契。"
                             : "After \(GameImpact.minimumGames) games between two teams (\(analysis.games.count) so far) this says, in a few sentences, whose teams win, which pairs work and whether training is showing up. Drag from the scorer to the passer when you score a basket and it will also say who finds whom.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityIdentifier("games.story.waiting")
            } else {
                ForEach(Array(lead.enumerated()), id: \.element.id) { index, t in
                    if index > 0 { Divider().padding(.vertical, 14) }
                    takeawayRow(t)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .analyticsPane(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.story")
    }

    private func toneColor(_ tone: GameStory.Tone) -> Color {
        switch tone {
        case .good: .green
        case .concern: .orange
        case .neutral: .accentColor
        }
    }

    @ViewBuilder
    private func takeawayRow(_ t: GameStory.Takeaway) -> some View {
        let open = openTakeaway == t.id
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { openTakeaway = open ? nil : t.id }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Capsule().fill(toneColor(t.tone)).frame(width: 4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.headline)
                            .font(sizeClass == .regular ? .title2.weight(.semibold) : .title3.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if !t.meaning.isEmpty {
                            Text(t.meaning).font(.subheadline).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 8) {
                            if !t.players.isEmpty {
                                HStack(spacing: -8) {
                                    ForEach(t.players.prefix(3), id: \.self) { avatar($0, 22) }
                                }
                            }
                            trustMark(t.trust)
                            Text("\(t.trust.title(chinese: isChinese)) · \(t.basis)")
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .padding(.top, 6)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("games.story.takeaway")
            if open, let programCounted {
                sectionBody(t.section, programCounted)
                    .padding(.leading, 16)
            }
        }
    }

    /// Three dots: how far to trust it.
    private func trustMark(_ trust: GameStory.Trust) -> some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { i in
                Circle().fill(i <= trust.rawValue ? Color.primary.opacity(0.55) : Color.primary.opacity(0.15))
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    /// The sections as rows of one pane; a row opens its numbers.
    private func foldPane(_ sections: [GameDashboardSection], _ counted: Counted) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                if index > 0 { Divider() }
                let open = openSections.contains(section)
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        if open { openSections.remove(section) } else { openSections.insert(section) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: section.icon).font(.subheadline).foregroundStyle(.secondary).frame(width: 24)
                        Text(section.title(chinese: isChinese)).font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        Text(teaser(section, counted)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("games.fold.\(section.rawValue)")
                if open {
                    sectionBody(section, counted).padding(.bottom, 16)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .analyticsPane(radius: 16)
    }

    /// A few characters at the row's end saying what is inside.
    private func teaser(_ section: GameDashboardSection, _ counted: Counted) -> String {
        func people(_ n: Int) -> String { isChinese ? "\(n) 人" : "\(n) player\(n == 1 ? "" : "s")" }
        switch section {
        case .impact: return people(analysis.impact.count)
        case .pairs:
            let n = strongPairs.best.count + strongPairs.worst.count
            return isChinese ? "\(n) 组" : "\(n) pair\(n == 1 ? "" : "s")"
        case .transfer: return analysis.transfer.map { $0.axis.short(chinese: isChinese) }.joined(separator: " · ")
        case .mismatch: return people(analysis.mismatches.count)
        case .watch:
            let n = (analysis.watch.dependence == nil ? 0 : 1) + (analysis.watch.quiet.isEmpty ? 0 : 1)
            return isChinese ? "\(n) 项" : "\(n) thing\(n == 1 ? "" : "s")"
        case .scoring: return "\(Int((counted.chem.assistedShare * 100).rounded()))%"
        case .connections: return "×\(counted.chem.duos.filter { $0.count >= 2 }.count)"
        case .shooting:
            let made = counted.shooting.reduce(0) { $0 + $1.made }, attempts = counted.shooting.reduce(0) { $0 + $1.attempts }
            return "\(Int((Double(made) / Double(max(1, attempts)) * 100).rounded()))%"
        }
    }

    // MARK: Sections

    private var strongPairs: (best: [GameImpact.Pair], worst: [GameImpact.Pair]) {
        (Array(analysis.pairs.filter { $0.margin >= 0.75 }.prefix(3)),
         Array(analysis.pairs.reversed().filter { $0.margin <= -0.75 }.prefix(2)))
    }

    /// Whether a section has anything to show.
    private func available(_ section: GameDashboardSection, _ counted: Counted) -> Bool {
        switch section {
        case .impact: analysis.hasResults && !analysis.impact.isEmpty
        case .pairs: analysis.hasResults && !(strongPairs.best.isEmpty && strongPairs.worst.isEmpty)
        case .transfer: !analysis.transfer.isEmpty
        case .mismatch: !analysis.mismatches.isEmpty
        case .watch: !analysis.watch.isEmpty
        case .scoring: !counted.chem.isEmpty
        case .connections: counted.chem.duos.contains { $0.count >= 2 } || counted.chem.playmakers.contains { $0.assists >= 2 }
        case .shooting: !counted.shooting.isEmpty
        }
    }

    @ViewBuilder
    private func sectionBody(_ section: GameDashboardSection, _ counted: Counted) -> some View {
        switch section {
        case .impact: impactBody.accessibilityIdentifier("games.impact")
        case .pairs: pairsBody.accessibilityIdentifier("games.pairs")
        case .transfer: transferBody.accessibilityIdentifier("games.transfer")
        case .mismatch: mismatchBody.accessibilityIdentifier("games.mismatch")
        case .watch: watchBody.accessibilityIdentifier("games.watch")
        case .scoring: scoringBody(counted.chem)
        case .connections: connectionsBody(counted.chem)
        case .shooting: shootingBody(counted.shooting).accessibilityIdentifier("games.shooting")
        }
    }

    private func sectionCard(_ section: GameDashboardSection, _ counted: Counted) -> some View {
        card(section.title(chinese: isChinese).uppercased(), icon: section.icon) { sectionBody(section, counted) }
    }

    // MARK: Detailed style

    /// "After six games…" — not when the coach hid that section.
    private var showsWaiting: Bool { !analysis.hasResults && !hidden.contains(.impact) }

    @ViewBuilder
    private func detailedBody(_ counted: Counted) -> some View {
        // Wide: the counted sections beside the game list, the results under
        // both. Phone: everything in the coach's order.
        let shown = order.filter { available($0, counted) }
        if part != .results {
            header(showsScope: true)
            tiles(GameStatsReport.make(sessions: sessions, roster: roster, current: session, excluding: excluding), counted.chem)
            if counted.chem.isEmpty { emptyNote }
            ForEach(part == .all ? shown : shown.filter { !$0.isResult }) { sectionCard($0, counted) }
            if part == .all, showsWaiting { waitingNote }
        }
        if part == .results, !shown.filter(\.isResult).isEmpty || showsWaiting {
            let results = shown.filter(\.isResult)
            sectionTitle(isChinese ? "比赛结果说明什么" : "WHAT THE RESULTS SAY",
                         note: analysis.hasResults
                            ? (isChinese ? "来自两队对抗的 \(analysis.games.count) 场比赛" : "From \(analysis.games.count) games between two teams")
                            : nil)
            SwiftUI.Group {
                if resultsWidth >= 700, results.count >= 2 {
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 14) {
                            if showsWaiting { waitingNote }
                            ForEach(Array(results.enumerated()).filter { $0.offset % 2 == 0 }.map(\.element)) { sectionCard($0, counted) }
                        }
                        .frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(results.enumerated()).filter { $0.offset % 2 == 1 }.map(\.element)) { sectionCard($0, counted) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        if showsWaiting { waitingNote }
                        ForEach(results) { sectionCard($0, counted) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { resultsWidth = $0 }
        }
    }

    /// Changes when a game is added or scored anywhere in the program.
    private var analysisKey: Int {
        var hasher = Hasher()
        for s in programSessions {
            hasher.combine(s.id)
            hasher.combine(s.status)
            for g in s.games {
                hasher.combine(g.id); hasher.combine(g.teamScores); hasher.combine(g.baskets.count)
                for line in g.playerStats {
                    hasher.combine(line.playerId)
                    hasher.combine(line.points); hasher.combine(line.rebounds); hasher.combine(line.assists)
                    hasher.combine(line.steals); hasher.combine(line.blocks); hasher.combine(line.misses)
                }
            }
        }
        // A rating changed from the disagreement sheet must redo the reading.
        for player in dataManager.players {
            hasher.combine(player.studentId)
            for axis in DrillAttribute.allCases { hasher.combine(player.skills.rating(axis)) }
        }
        return hasher.finalize()
    }

    private func makeAnalysis() -> GameImpact.Report {
        var trained: [UUID: [DrillAttribute: Double]] = [:]
        for s in programSessions { trained[s.id] = PlanCoverage.minutes(of: s.curriculum, drills: dataManager.drills) }
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for player in dataManager.players { evaluations[player.studentId] = player.skills }
        return GameImpact.report(sessions: programSessions, trained: trained, evaluations: evaluations, excluding: excluding)
    }

    // MARK: Shooting (games that counted misses)

    private func shootingBody(_ lines: [GameStatsReport.ShootingLine]) -> some View {
        let made = lines.reduce(0) { $0 + $1.made }, attempts = lines.reduce(0) { $0 + $1.attempts }
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(Int((Double(made) / Double(max(1, attempts)) * 100).rounded()))%")
                    .font(.title.weight(.bold).monospacedDigit())
                Text(isChinese ? "全队 \(made)/\(attempts)" : "the group, \(made) of \(attempts)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(lines.prefix(8)) { line in
                HStack(spacing: 10) {
                    avatar(line.playerId, 26)
                    Text(name(line.playerId)).font(.subheadline).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule().fill(Color.accentColor).frame(width: max(2, proxy.size.width * line.share))
                        }
                    }
                    .frame(width: 70, height: 5)
                    Text("\(line.made)/\(line.attempts)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                    Text("\(Int((line.share * 100).rounded()))%").font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
    }

    private func sectionTitle(_ title: String, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.bold)).monospaced().foregroundStyle(.secondary)
            if let note { Text(note).font(.caption2).foregroundStyle(.tertiary) }
        }
        .padding(.top, 8)
    }

    // MARK: Who makes their team win

    private var impactBody: some View {
        let all = analysis.impact
        let shown = showAllImpact || all.count <= 6 ? all : Array(all.prefix(3)) + Array(all.suffix(2))
        let reach = max(1.0, all.map { abs($0.worth) }.max() ?? 1)
        return SwiftUI.Group {
            VStack(alignment: .leading, spacing: 10) {
                // One line a player: name, record, the bar, the number. (Each
                // row used to repeat a full sentence.)
                HStack {
                    Text(isChinese ? "胜–负 · 场" : "W–L · games").frame(maxWidth: .infinity, alignment: .leading)
                    Text(isChinese ? "每场净胜球" : "baskets a game")
                }
                .font(.caption2).foregroundStyle(.tertiary)
                ForEach(shown) { p in
                    HStack(spacing: 10) {
                        avatar(p.playerId, 28)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(name(p.playerId)).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text("\(p.wins)–\(p.losses) · \(p.games)")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                Spacer(minLength: 4)
                                Text(signed(p.worth))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(p.worth >= 0.15 ? Color.green : (p.worth <= -0.15 ? Color.orange : Color.secondary))
                            }
                            divergingBar(p.worth / reach)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("games.impact.row")
                }
                if all.count > 6 {
                    Button(showAllImpact ? (isChinese ? "收起" : "Show fewer") : (isChinese ? "显示全部 \(all.count) 人" : "Show all \(all.count)")) {
                        withAnimation(.snappy(duration: 0.25)) { showAllImpact.toggle() }
                    }
                    .font(.caption.weight(.semibold))
                }
                Text(isChinese ? "已考虑队友和对手是谁；比赛越多越准。"
                               : "Allows for who they played with and against. Firms up as games add up.")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A bar from the middle: right and green for positive, left and orange
    /// for negative. `value` is −1…1.
    private func divergingBar(_ value: Double) -> some View {
        GeometryReader { proxy in
            let half = proxy.size.width / 2
            let length = min(half, half * abs(value))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(value >= 0 ? Color.green : Color.orange)
                    .frame(width: max(2, length))
                    .offset(x: value >= 0 ? half : half - length)
                Rectangle().fill(Color.primary.opacity(0.35)).frame(width: 1).offset(x: half)
            }
        }
        .frame(height: 5)
    }

    // MARK: Pairs

    private var pairsBody: some View {
        let (best, worst) = strongPairs
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(best) { pairRow($0, good: true) }
            if !best.isEmpty, !worst.isEmpty { Divider() }
            ForEach(worst) { pairRow($0, good: false) }
        }
    }

    private func pairRow(_ pair: GameImpact.Pair, good: Bool) -> some View {
        HStack(spacing: 8) {
            avatar(pair.first, 28)
            avatar(pair.second, 28).padding(.leading, -12)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(name(pair.first)) + \(name(pair.second))")
                    .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(isChinese ? "同队 \(pair.games) 场，赢 \(pair.wins) 场"
                               : "\(pair.games) games together, \(pair.wins) won")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(signed(pair.margin)).font(.headline.monospacedDigit())
                    .foregroundStyle(good ? Color.green : Color.orange)
                Text(isChinese ? "球/场" : "a game").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Training → games

    private var transferBody: some View {
        SwiftUI.Group {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(analysis.transfer) { t in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Label(t.axis.title(chinese: isChinese), systemImage: t.axis.icon)
                                .font(.subheadline.weight(.semibold))
                            Spacer(minLength: 4)
                            Image(systemName: t.direction > 0 ? "arrow.up.right" : (t.direction < 0 ? "arrow.down.right" : "equal"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(t.direction > 0 ? Color.green : (t.direction < 0 ? Color.orange : Color.secondary))
                            Text("\(transferValue(t, t.before)) → \(transferValue(t, t.now))")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                        }
                        Text(isChinese
                             ? "最近 \(t.classes) 节课练了它（占计划时间 \(Int((t.share * 100).rounded()))%）。\(transferMetricName(t))：之前 → 之后。"
                             : "Trained in \(t.classes) recent class\(t.classes == 1 ? "" : "es") (\(Int((t.share * 100).rounded()))% of plan time). \(transferMetricName(t)): before → since.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func transferMetricName(_ t: GameImpact.Transfer) -> String {
        switch t.metric {
        case .offAPass: isChinese ? "接传球得分的比例" : "Baskets made off a pass"
        case .stocks: isChinese ? "每人每场抢断+盖帽" : "Steals + blocks a player a game"
        case .baskets: isChinese ? "每人每场进球" : "Baskets a player a game"
        }
    }

    private func transferValue(_ t: GameImpact.Transfer, _ v: Double) -> String {
        t.metric == .offAPass ? "\(Int((v * 100).rounded()))%" : String(format: "%.1f", v)
    }

    // MARK: Rating v games

    private var mismatchBody: some View {
        SwiftUI.Group {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(analysis.mismatches) { m in
                    Button {
                        reevaluating = student(m.playerId)
                    } label: {
                    HStack(alignment: .top, spacing: 10) {
                        avatar(m.playerId, 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name(m.playerId)).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(isChinese
                                 ? "\(m.axis.title(chinese: true))评 \(m.rating) 分，比赛里在 \(m.of) 人中排第 \(m.rank)。\(m.playsAbove ? "比赛表现高于评分。" : "评分高于比赛表现：技术还没带进比赛，或评分该再看看。")"
                                 : "\(m.axis.title(chinese: false)) rated \(m.rating) · \(ordinal(m.rank)) of \(m.of) in games. \(m.playsAbove ? "Plays above the rating." : "The rating is ahead of the games.")")
                                .font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "slider.horizontal.3").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("games.mismatch.row")
                }
            }
        }
    }

    // MARK: Watch

    private var watchBody: some View {
        SwiftUI.Group {
            VStack(alignment: .leading, spacing: 10) {
                if let d = analysis.watch.dependence {
                    Label {
                        Text(isChinese
                             ? "\(name(d.top)) 一人进了全队 \(Int((d.topShare * 100).rounded()))% 的球（前两名合计 \(Int((d.topTwoShare * 100).rounded()))%），共 \(d.games) 场。"
                             : "\(name(d.top)) makes \(Int((d.topShare * 100).rounded()))% of all baskets (the top two \(Int((d.topTwoShare * 100).rounded()))%), over \(d.games) games.")
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "chart.pie").foregroundStyle(.orange)
                    }
                }
                if !analysis.watch.quiet.isEmpty {
                    Label {
                        Text((isChinese ? "上场 3 场以上却没有任何数据：" : "Three games or more without a single stat: ")
                             + analysis.watch.quiet.prefix(5).map(name).joined(separator: isChinese ? "、" : ", ")
                             + (analysis.watch.quiet.count > 5 ? (isChinese ? " 等" : " and more") : ""))
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "person.crop.circle.badge.questionmark").foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private var waitingNote: some View {
        card(isChinese ? "谁让球队赢球" : "WHO MAKES THEIR TEAM WIN", icon: "trophy") {
            Text(isChinese
                 ? "两队对抗打满 \(GameImpact.minimumGames) 场后，这里会显示谁所在的队更常赢、哪些组合同队时更好（目前 \(analysis.games.count) 场）。"
                 : "After \(GameImpact.minimumGames) games between two teams this shows whose teams win more and which pairs do better together (\(analysis.games.count) so far).")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("games.impact.waiting")
    }

    private func signed(_ v: Double) -> String { (v >= 0 ? "+" : "−") + String(format: "%.1f", abs(v)) }
    private func ordinal(_ n: Int) -> String {
        let suffix = (11...13).contains(n % 100) ? "th" : (["th", "st", "nd", "rd"] + Array(repeating: "th", count: 6))[n % 10]
        return "\(n)\(suffix)"
    }

    // MARK: Header

    private func header(showsScope: Bool) -> some View {
        HStack(alignment: .center) {
            if inWindow {
                // The window's own title (29 Nov 2026): the analytics sit in
                // one window at the foot of the Games tab, under the leaderboard.
                Label {
                    Text(isChinese ? "分析" : "ANALYTICS").font(.caption.weight(.bold)).monospaced()
                } icon: {
                    Image(systemName: "sparkles").font(.caption)
                }
                .foregroundStyle(Color.accentColor)
            } else {
                Label {
                    Text(isChinese ? "比赛看板" : "GAME DASHBOARD").font(.caption2.weight(.bold)).monospaced()
                } icon: {
                    Image(systemName: "chart.xyaxis.line").font(.caption)
                }
                .foregroundStyle(.secondary)
            }
            Spacer()
            if showsScope { scopePicker }
            Button { customizing = true } label: {
                Image(systemName: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                    .frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel(isChinese ? "自定义看板" : "Customize dashboard")
            .accessibilityIdentifier("games.dashboard.customize")
        }
    }

    @ViewBuilder
    private var scopePicker: some View {
        if hasOtherSessions {
            Picker("", selection: Binding(get: { scope }, set: { chosenScope = $0 })) {
                Text(isChinese ? "本次课" : "This session").tag(Scope.session)
                Text(isChinese ? "整个项目" : "Program").tag(Scope.program)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("games.dashboard.scope")
        }
    }

    // MARK: Tiles

    private func tiles(_ report: GameStatsReport.Report, _ chem: GameChemistry.Summary) -> some View {
        let values = scope == .session || !hasOtherSessions ? (report.thisSession ?? report.average) : report.average
        let gamesCount = scope == .session || !hasOtherSessions ? session.games.filter(GameStatsReport.played).count : report.games
        return HStack(alignment: .top, spacing: 10) {
            tile("\(gamesCount)", isChinese ? "比赛" : "Games", icon: "sportscourt")
            tile(String(format: "%.1f", values[.points] ?? 0), isChinese ? "场均得分" : "Points / game", icon: "flame")
            tile(String(format: "%.1f", values[.rebounds] ?? 0), isChinese ? "场均篮板" : "Boards / game", icon: "arrow.down.to.line")
            tile(chem.isEmpty ? "—" : "\(Int((chem.assistedShare * 100).rounded()))%",
                 isChinese ? "助攻得分占比" : "Off a pass", icon: "arrow.triangle.branch")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ value: String, _ caption: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .analyticsPane(radius: 14)
    }

    // MARK: How they score

    private func scoringBody(_ chem: GameChemistry.Summary) -> some View {
        SwiftUI.Group {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(chem.creation.prefix(6)) { c in
                    HStack(spacing: 10) {
                        avatar(c.playerId, 28)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(name(c.playerId)).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(isChinese ? "\(c.baskets) 球" : "\(c.baskets) baskets")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            splitBar(assisted: c.assisted, own: c.own)
                        }
                    }
                }
                HStack(spacing: 14) {
                    legendDot(.accentColor, isChinese ? "接队友传球" : "Off a pass")
                    legendDot(.orange, isChinese ? "自己创造" : "Self-created")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            }
        }
    }

    private func splitBar(assisted: Int, own: Int) -> some View {
        GeometryReader { proxy in
            let total = max(1, assisted + own)
            HStack(spacing: 2) {
                if assisted > 0 {
                    Capsule().fill(Color.accentColor)
                        .frame(width: proxy.size.width * CGFloat(assisted) / CGFloat(total))
                }
                if own > 0 {
                    Capsule().fill(Color.orange)
                }
            }
        }
        .frame(height: 6)
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
        }
    }

    // MARK: Connections (a pass that found the same scorer at least twice)

    @ViewBuilder
    private func connectionsBody(_ chem: GameChemistry.Summary) -> some View {
        let duos = chem.duos.filter { $0.count >= 2 }
        let makers = chem.playmakers.filter { $0.assists >= 2 }
        if true {
            SwiftUI.Group {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(duos.prefix(4)) { duo in
                        HStack(spacing: 8) {
                            avatar(duo.passer, 28)
                            Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(Color.accentColor)
                            avatar(duo.scorer, 28)
                            Text("\(name(duo.passer)) → \(name(duo.scorer))")
                                .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            Text("×\(duo.count)").font(.headline.monospacedDigit()).foregroundStyle(Color.accentColor)
                        }
                    }
                    if !duos.isEmpty, !makers.isEmpty { Divider() }
                    ForEach(makers.prefix(3)) { p in
                        HStack(spacing: 10) {
                            avatar(p.playerId, 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(name(p.playerId)).font(.subheadline.weight(.semibold)).lineLimit(1)
                                if let fav = p.favourite, p.favouriteCount >= 2 {
                                    Text(isChinese ? "最常传给 \(name(fav))（\(p.favouriteCount) 次）"
                                                   : "Finds \(name(fav)) most (\(p.favouriteCount))")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 0) {
                                Text("\(p.assists)").font(.headline.monospacedDigit())
                                Text(isChinese ? "助攻" : "assists").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Empty

    private var emptyNote: some View {
        card(isChinese ? "如何得分 · 默契" : "HOW THEY SCORE · CHEMISTRY", icon: "basketball") {
            Text(isChinese
                 ? "记分时把得分球员拖到传球的队友身上，这里就会显示谁接传球得分、谁自己创造，以及谁和谁最有默契。"
                 : "Score a basket by dragging from the scorer to the teammate who passed, and this shows who scores off a pass, who creates their own shot, and who connects with whom.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Pieces

    private func card<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(title).font(.caption2.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: icon).font(.caption)
            }
            .foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .analyticsPane(radius: 16)
    }

    private func student(_ id: UUID) -> Student? { students.first { $0.id == id } }

    private func name(_ id: UUID) -> String {
        student(id)?.primaryDisplayName ?? (isChinese ? "队员" : "Player")
    }

    @ViewBuilder
    private func avatar(_ id: UUID, _ size: CGFloat) -> some View {
        if let s = student(id) {
            StudentAvatarView(student: s, size: size)
        } else {
            Circle().fill(Color.secondary.opacity(0.2)).frame(width: size, height: size)
        }
    }
}

// MARK: - Customize

/// Style, order and which sections show — the coach's own arrangement of the
/// games dashboard, kept on this device.
struct GameDashboardCustomizeSheet: View {
    @AppStorage(GameDashboardLayout.styleKey) private var styleRaw = GameDashboardStyle.story.rawValue
    @AppStorage(GameDashboardLayout.orderKey) private var orderRaw = ""
    @AppStorage(GameDashboardLayout.hiddenKey) private var hiddenRaw = ""
    @Environment(\.dismiss) private var dismiss

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var order: [GameDashboardSection] { GameDashboardLayout.order(from: orderRaw) }
    private var hidden: Set<GameDashboardSection> { GameDashboardLayout.hidden(from: hiddenRaw) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(GameDashboardStyle.allCases) { style in
                        Button {
                            styleRaw = style.rawValue
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.title(chinese: isChinese)).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                    Text(style.detail(chinese: isChinese)).font(.caption).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 4)
                                if styleRaw == style.rawValue {
                                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("games.customize.style.\(style.rawValue)")
                    }
                } header: {
                    Text(isChinese ? "样式" : "Style")
                }
                Section {
                    ForEach(order) { section in
                        let isHidden = hidden.contains(section)
                        HStack(spacing: 12) {
                            Button {
                                var now = hidden
                                if isHidden { now.remove(section) } else { now.insert(section) }
                                hiddenRaw = GameDashboardLayout.raw(now)
                            } label: {
                                Image(systemName: isHidden ? "eye.slash" : "eye")
                                    .foregroundStyle(isHidden ? Color.secondary : Color.accentColor)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isHidden ? (isChinese ? "显示" : "Show") : (isChinese ? "隐藏" : "Hide"))
                            .accessibilityIdentifier("games.customize.toggle.\(section.rawValue)")
                            Image(systemName: section.icon).foregroundStyle(.secondary).frame(width: 24)
                            Text(section.title(chinese: isChinese))
                                .foregroundStyle(isHidden ? .secondary : .primary)
                        }
                        .accessibilityIdentifier("games.customize.row.\(section.rawValue)")
                    }
                    .onMove { from, to in
                        var now = order
                        now.move(fromOffsets: from, toOffset: to)
                        orderRaw = GameDashboardLayout.raw(now)
                    }
                } header: {
                    Text(isChinese ? "内容和顺序" : "Sections and order")
                } footer: {
                    Text(isChinese ? "拖动调整顺序，点眼睛隐藏。隐藏的部分也不会出现在结论里。只保存在这台设备上。"
                                   : "Drag to reorder; the eye hides a section. A hidden section is left out of the story too. Kept on this device.")
                }
                Section {
                    Button(isChinese ? "恢复默认" : "Reset to default") {
                        styleRaw = GameDashboardStyle.story.rawValue
                        orderRaw = ""
                        hiddenRaw = ""
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("games.customize.reset")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(isChinese ? "自定义看板" : "Customize Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                        .accessibilityIdentifier("games.customize.done")
                }
            }
        }
    }
}


// MARK: - The analytics window (29 Nov 2026)

/// Inside the Games tab's ANALYTICS window the dashboard's panes and the
/// insights stop being glass panes of their own (a pane in a pane): they
/// become quiet inset blocks of the one window.
private struct AnalyticsWindowKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var analyticsWindow: Bool {
        get { self[AnalyticsWindowKey.self] }
        set { self[AnalyticsWindowKey.self] = newValue }
    }
}

private struct AnalyticsPane: ViewModifier {
    let radius: CGFloat
    @Environment(\.analyticsWindow) private var inWindow
    func body(content: Content) -> some View {
        if inWindow {
            content.background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.primary.opacity(0.045)))
        } else {
            content.filmGlass(.regular, in: .rect(cornerRadius: radius))
        }
    }
}

extension View {
    /// A pane of the games dashboard: glass on its own, an inset block in the analytics window.
    func analyticsPane(radius: CGFloat) -> some View { modifier(AnalyticsPane(radius: radius)) }
}
