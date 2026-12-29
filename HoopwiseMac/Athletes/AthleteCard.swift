import SwiftUI

// THE ATHLETE CARD (SPEC.md §4.5; LEDGER ATH-*): header (photo, names, class,
// level, badge, grade, focus), the health note, a Stocks-style row of figures,
// then Contracts · Skills · Games · Attendance · Reminders · Contact with the
// family · Guardians · Notes · About. ⌘L turns the card's own fields editable
// in place (AthleteFields); Done commits one undo step, Esc cancels.

struct AthleteCard: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    let studentId: UUID
    @Binding var editing: Bool
    /// The commands the card answers (the Athlete menu, the list's menu).
    @Binding var sheet: AthleteSheet?

    @State private var draft = AthleteDraft()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        if let student = data.students.first(where: { $0.id == studentId }) {
            if editing {
                editor(student)
            } else {
                GeometryReader { bounds in
                    ScrollViewReader { proxy in
                        ScrollView {
                            profile(student, sideBySide: bounds.size.width >= 1080)
                        }
                        #if DEBUG
                        // HOOPWISE_MAC_ATHLETE_SCROLL=<section id> (screenshots).
                        .task {
                            if let to = ProcessInfo.processInfo.environment["HOOPWISE_MAC_ATHLETE_SCROLL"] {
                                try? await Task.sleep(for: .seconds(1.5))
                                proxy.scrollTo(to, anchor: .top)
                            }
                        }
                        #endif
                    }
                }
            }
        } else {
            ContentUnavailableView(tr("No Athlete", "没有学员"), systemImage: "person.crop.circle.badge.questionmark",
                                   description: Text(tr("This athlete was deleted.", "这名学员已被删除。")))
        }
    }

    private func profile(_ student: Student, sideBySide: Bool) -> some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 22) {
                AthleteHeader(student: student, sheet: $sheet)
                if !sideBySide {
                    DisclosureGroup {
                        playerCard(student).padding(.top, 12)
                            .frame(maxWidth: .infinity)
                    } label: {
                        Label(tr("Player card", "球员卡"), systemImage: "person.text.rectangle")
                            .font(.headline)
                    }
                    .accessibilityIdentifier("athlete.playerCard.disclosure")
                }
                EarnedBadgeRow(studentId: student.id)
                if let note = data.medicalNote(for: student.id) {
                    Label(note, systemImage: "cross.case.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityIdentifier("athlete.medical")
                }
                AthleteFigures(student: student)
                CoachingReviews(player: student.id)
                AthleteContractsSection(student: student)
                AthleteSkillsSection(student: student, sheet: $sheet)
                AthleteWhySection(student: student)
                AthleteShootingSection(student: student)
                AthleteGameShootingSection(student: student)
                AthleteTrackedSection(student: student)
                AthleteGamesSection(student: student)
                AthleteAttendanceSection(student: student)
                TeamPracticesRecordRow(memberId: student.id)
                AthleteGuideRatingsSection(student: student)
                AthleteMediaSection(student: student)
                AthleteTeamWorkoutSection(student: student)
                AthleteRemindersSection(student: student)
                AthleteFamilySection(student: student, sheet: $sheet)
                AthleteAboutSection(student: student, sheet: $sheet)
            }
            .frame(maxWidth: 812, alignment: .leading)

            if sideBySide {
                playerCard(student)
                    .frame(width: AthleteCardLayout.size.width)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private func playerCard(_ student: Student) -> some View {
        VStack(spacing: 12) {
            AthleteCardFlip(student: student)
                .id(student.id)
                .help(tr("Click to flip the player card", "点击翻转球员卡"))
            Label(tr("Click the card to flip", "点击卡片翻面"), systemImage: "arrow.triangle.2.circlepath")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: AthleteCardLayout.size.width)
    }

    private func editor(_ student: Student) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Editing \(student.primaryDisplayName)", "正在编辑 \(student.primaryDisplayName)")).font(.headline)
                Spacer()
                if OrganizationStore.hasSeveral {
                    Button(tr("Move to Another Organization…", "移到另一个机构…")) { sheet = .moveOrganization(student.id) }
                        .accessibilityIdentifier("athlete.moveOrganization")
                }
                Button(tr("Delete Athlete…", "删除学员…"), role: .destructive) { sheet = .delete(student.id) }
                    .accessibilityIdentifier("athlete.delete")
                Button(tr("Cancel", "取消")) { editing = false }
                    .keyboardShortcut(.cancelAction)
                Button(tr("Done", "完成")) {
                    data.saveAthlete(draft, studentId: student.id, undoManager: undoManager)
                    editing = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave)
                .accessibilityIdentifier("athleteEdit.done")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            AthleteFields(draft: $draft)
        }
        .onAppear {
            draft = AthleteDraft(student: student, player: data.player(for: student.id),
                                 excluded: data.isExcludedFromExport(studentId: student.id))
        }
        .onExitCommand { editing = false }
    }
}

/// What the card or list asks to show over the window.
enum AthleteSheet: Identifiable, Equatable {
    case evaluate(UUID), logContact(UUID), versions(UUID), level(UUID), delete(UUID), deleteMany([UUID])
    case playerCard(UUID), report(UUID), post(UUID), moveOrganization(UUID)
    var id: String {
        switch self {
        case .moveOrganization(let id): "move.\(id)"
        case .playerCard(let id): "card.\(id)"
        case .report(let id): "report.\(id)"
        case .post(let id): "post.\(id)"
        case .evaluate(let id): "evaluate.\(id)"
        case .logContact(let id): "contact.\(id)"
        case .versions(let id): "versions.\(id)"
        case .level(let id): "level.\(id)"
        case .delete(let id): "delete.\(id)"
        case .deleteMany(let ids): "deleteMany.\(ids.count)"
        }
    }
}

// MARK: - Header

struct AthleteHeader: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @Binding var sheet: AthleteSheet?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            AthleteAvatar(student: student, size: 88)
            VStack(alignment: .leading, spacing: 6) {
                Text(student.primaryDisplayName).font(.mac(.largeTitle)).textSelection(.enabled)
                if let second = student.secondaryNameLine {
                    Text(second).font(.title3).foregroundStyle(.secondary).textSelection(.enabled)
                }
                if !subtitle.isEmpty { Text(subtitle).foregroundStyle(.secondary) }
                // One line when it fits; the focus drops under it in a narrow window.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { levelButton; badgeMenu; focusLabel.fixedSize() }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) { levelButton; badgeMenu }
                        focusLabel
                    }
                    VStack(alignment: .leading, spacing: 6) { levelButton; badgeMenu; focusLabel }
                }
                .padding(.top, 2)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            shareMenu
        }
    }

    private var levelButton: some View {
        Button { sheet = .level(student.id) } label: {
            if let tier = data.skillTier(for: student.id) {
                pill(Color(hex: tier.hex), tier.title(chinese: zh))
            } else {
                pill(Color.secondary.opacity(0.5), tr("No level yet", "暂无水平"))
            }
        }
        .buttonStyle(.plain)
        .help(tr("Level in the class — for you, never on anything shared. Click for the path to the next level.",
                 "在班里的水平——只给教练看，不会出现在分享内容里。点击查看如何升到下一级。"))
        .accessibilityIdentifier("athlete.levelMark")
    }

    @ViewBuilder
    private var focusLabel: some View {
        let focus = data.athleteFocus(student.id)
        if !focus.isEmpty {
            Label(focus.map { $0.title(chinese: zh) }.joined(separator: ", "), systemImage: "scope")
                .font(.callout).foregroundStyle(.orange).lineLimit(1)
                .accessibilityIdentifier("athlete.focus")
        }
    }

    private var shareMenu: some View {
        Menu {
            Button(tr("Player Card…", "球员卡…")) { sheet = .playerCard(student.id) }
            Button(tr("Progress Report…", "成长报告…")) { sheet = .report(student.id) }
            Button(tr("Make a Post…", "制作图片…")) { sheet = .post(student.id) }
        } label: {
            Label(tr("Share", "分享"), systemImage: "square.and.arrow.up")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(tr("Their player card, a progress report for the family, or a post", "球员卡、给家长的成长报告，或一张图片"))
        .accessibilityIdentifier("athlete.share")
    }

    private var subtitle: String {
        var parts = data.programs.filter { $0.enrolledStudentIds.contains(student.id) && $0.status != .archived }.map(\.name)
        if parts.isEmpty, let id = student.programId, let p = data.programs.first(where: { $0.id == id }) { parts.append(p.name) }
        if let grade = student.currentSchoolGrade() { parts.append(grade.shortName(chinese: zh)) }
        return parts.joined(separator: " · ")
    }

    private func pill(_ colour: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(colour).frame(width: 8, height: 8)
            Text(text).font(.callout).lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }

    private var badgeMenu: some View {
        let current = data.badge(for: student.id)
        let picked = data.player(for: student.id)?.skills.badge != nil
        return Menu {
            Section(tr("Earned badges", "已获得的徽章")) {
                ForEach(data.badgeShelves[student.id]?.collection ?? []) { badge in
                    Text(badge.title(zh))
                }
            }
            Section(tr("Team split role", "分队角色")) {
            ForEach(PlayerArchetype.allCases) { a in
                Button {
                    data.setAthleteBadge(a, for: student.id)
                } label: {
                    if data.player(for: student.id)?.skills.badge == a.rawValue { Label("\(a.animal(chinese: zh)) · \(a.title(chinese: zh))", systemImage: "checkmark") }
                    else { Text("\(a.animal(chinese: zh)) · \(a.title(chinese: zh))") }
                }
            }
            Divider()
            Button(tr("Back to Automatic", "恢复自动")) { data.setAthleteBadge(nil, for: student.id) }.disabled(!picked)
            }
        } label: {
            HStack(spacing: 6) {
                if let current {
                    Image(current.artName).renderingMode(.template).resizable().scaledToFit()
                        .frame(width: 16, height: 16)
                    Text("\(current.animal(chinese: zh)) · \(current.title(chinese: zh))").font(.callout)
                } else {
                    Text(tr("No badge yet", "暂无徽章")).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .help(current.map { $0.why(chinese: zh) } ?? tr("Meet a skill or game target to earn a badge.", "达成技能或比赛目标可获得徽章。"))
        .accessibilityIdentifier("athlete.badge")
    }
}

// MARK: - Figures (Stocks)

struct AthleteFigures: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    var body: some View {
        let entries = AthleteAttendance.entries(for: student.id, sessions: data.sessionEvents, programs: data.programs)
        let totals = AthleteAttendance.totals(entries)
        let report = GameStatsReport.player(student.id, sessions: data.sessionEvents)
        let line = data.headlineLine(for: student.id)
        let games = report.recent.reversed().prefix(10)
        // One row when every label is readable, else the averages under the rest.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                recordFigures(totals, line)
                divider
                gameFigures(report, Array(games))
                divider
                summaryFigures(report)
            }
            .frame(minWidth: 560)
            VStack(spacing: 12) {
                HStack(spacing: 0) { recordFigures(totals, line); divider; summaryFigures(report) }
                HStack(spacing: 0) { gameFigures(report, Array(games)) }
            }
        }
        .padding(.vertical, 12)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athlete.figures")
    }

    @ViewBuilder
    private func recordFigures(_ totals: AthleteAttendance.Totals, _ line: ContractStanding.Line?) -> some View {
        figure(tr("Attendance", "出勤"), totals.rate.map { "\($0)%" } ?? "—", id: "attendance")
        divider
        figure(tr("Sessions Left", "剩余课时"), left(line), tint: (line?.needsRenewal ?? false) ? .orange : nil, id: "left")
    }

    @ViewBuilder
    private func summaryFigures(_ report: GameStatsReport.PlayerReport) -> some View {
        figure(tr("Games", "比赛"), report.games > 0 ? "\(report.games)" : "—", id: "games")
        divider
        figure(tr("Rating", "评分"), data.player(for: student.id)?.skills.ratedAverage.map { String(format: "%.1f", $0) } ?? "—", id: "rating")
    }

    @ViewBuilder
    private func gameFigures(_ report: GameStatsReport.PlayerReport, _ games: [GameStatsReport.PlayerGame]) -> some View {
        figure("PPG", per(report, .points), spark: games.map { Double($0.line.points) }, id: "ppg")
        divider
        figure("RPG", per(report, .rebounds), spark: games.map { Double($0.line.rebounds) }, id: "rpg")
        divider
        figure("APG", per(report, .assists), spark: games.map { Double($0.line.assists) }, id: "apg")
    }

    private var divider: some View { Divider().frame(height: 44) }

    private func left(_ line: ContractStanding.Line?) -> String {
        guard let line else { return "—" }
        if let left = line.left { return "\(left)" }
        return line.state == .open ? "∞" : "—"
    }

    private func per(_ r: GameStatsReport.PlayerReport, _ m: GameStatsReport.Metric) -> String {
        guard r.games > 0, let v = r.average[m] else { return "—" }
        return String(format: "%.1f", v)
    }

    private func figure(_ title: String, _ value: String, tint: Color? = nil, spark: [Double] = [], id: String) -> some View {
        VStack(spacing: 4) {
            Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.mac(.figure)).monospacedDigit().foregroundStyle(tint ?? .primary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Sparkline(values: spark).frame(maxWidth: 54).frame(height: 12).opacity(spark.count >= 2 ? 1 : 0)
        }
        .padding(.horizontal, 5)
        .frame(minWidth: 0, maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("athlete.figure.\(id)")
    }
}

/// A small line over a few values (oldest first).
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2, let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, 1)
            var path = Path()
            for (i, v) in values.enumerated() {
                let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                let y = size.height * (1 - CGFloat((v - lo) / span))
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(path, with: .color(.accentColor), lineWidth: 1.4)
        }
        .accessibilityHidden(true)
    }
}

/// A titled block of the card.
struct CardSection<Content: View, Trailing: View>: View {
    let title: String
    var id: String = ""
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.mac(.title3))
                Spacer()
                trailing
            }
            content
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
        .id(id)
    }
}

extension CardSection where Trailing == EmptyView {
    init(title: String, id: String = "", @ViewBuilder content: () -> Content) {
        self.title = title
        self.id = id
        self.trailing = EmptyView()
        self.content = content()
    }
}

// MARK: - Contracts

struct AthleteContractsSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    @State private var opened: ContractStanding.Line?
    @State private var adding: ContractKind?

    var body: some View {
        let lines = data.contractLines(for: student.id)
        CardSection(title: tr("Contracts", "合同"), id: "athlete.contracts") {
            Menu {
                ForEach(ContractKind.allCases, id: \.self) { k in
                    Button(zh ? k.displayNameChinese : k.displayName) { adding = k }
                }
            } label: {
                Label(tr("Add Contract", "添加合同"), systemImage: "plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityIdentifier("contracts.add")
        } content: {
            if lines.isEmpty {
                Text(tr("No contract or class enrolment.", "没有合同或训练班报名。")).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(lines) { line in
                        Button { opened = line } label: { row(line).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .help(tr("Open the contract", "打开合同"))
                        if line.id != lines.last?.id { Divider() }
                    }
                }
                .padding(.horizontal, 12)
                .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .sheet(item: $opened) { line in
            VStack(spacing: 0) {
                ContractPane(line: line)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { opened = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 620, height: 720)
        }
        .sheet(item: $adding) { kind in
            ContractTermsSheet(studentId: student.id, existing: nil, kind: kind)
        }
    }

    private func row(_ line: ContractStanding.Line) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if let b = line.balance, b.total > 0 {
                    Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                    Circle().trim(from: 0, to: CGFloat(b.left) / CGFloat(b.total))
                        .stroke(line.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(b.left)").font(.caption.weight(.semibold)).monospacedDigit()
                } else {
                    Image(systemName: line.isPrivate ? "person.fill" : "person.3.fill").foregroundStyle(.secondary)
                }
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(line.title(chinese: zh)).font(.headline)
                    if line.isExpired {
                        Text(tr("Expired", "已过期")).font(.caption.weight(.semibold)).foregroundStyle(.red)
                    }
                }
                Text(line.detail(chinese: zh, currencySymbol: data.appSettings.currency.symbol))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Text(line.headline(chinese: zh)).foregroundStyle(line.needsRenewal ? Color.orange : Color.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("contract.row")
    }
}

// MARK: - Skills

struct AthleteSkillsSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @Binding var sheet: AthleteSheet?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let skills = data.player(for: student.id)?.skills
        let growth = Dictionary(uniqueKeysWithValues: (skills.map(SkillGrowthRow.rows) ?? []).map { ($0.axis, $0) })
        CardSection(title: tr("Skills", "技能"), id: "athlete.skills") {
            HStack(spacing: 8) {
                focusMenu(skills)
                Button(skills?.isEvaluated == true ? tr("Evaluate…", "评估…") : tr("Evaluate…", "评估…")) {
                    sheet = .evaluate(student.id)
                }
                .accessibilityIdentifier("athlete.evaluate")
            }
            .controlSize(.small)
        } content: {
            if let skills, skills.isEvaluated {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
                    ForEach(DrillAttribute.allCases) { axis in
                        GridRow {
                            Text(axis.title(chinese: zh)).lineLimit(1).frame(minWidth: 110, alignment: .leading)
                            if let value = skills.rating(axis) {
                                bar(value, first: growth[axis]?.first)
                                Text("\(value)").monospacedDigit().frame(width: 22, alignment: .trailing)
                                change(growth[axis]?.change)
                            } else {
                                Text("—").foregroundStyle(.tertiary)
                                Color.clear.frame(width: 1, height: 1)
                                Color.clear.frame(width: 1, height: 1)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if let last = skills.history.last?.date {
                    Text(tr("\(skills.history.count) evaluations · latest \(last.shown(date: .abbreviated, time: .omitted))",
                            "共 \(skills.history.count) 次评估 · 最近 \(last.shown(date: .abbreviated, time: .omitted))"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(tr("Not evaluated yet. Evaluate… rates the eight skills (1–10).", "尚未评估。点“评估…”为八项技能打分（1–10）。"))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func bar(_ value: Int, first: Int?) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.15))
                Capsule().fill(Color.accentColor).frame(width: geo.size.width * CGFloat(value) / 10)
                if let first {
                    Rectangle().fill(Color.primary.opacity(0.55)).frame(width: 2, height: 10)
                        .offset(x: geo.size.width * CGFloat(first) / 10 - 1)
                        .help(tr("Where it started: \(first)", "起点：\(first)"))
                }
            }
        }
        .frame(minWidth: 80, maxWidth: 300).frame(height: 7)
    }

    @ViewBuilder
    private func change(_ delta: Int?) -> some View {
        if let delta, delta != 0 {
            Text(delta > 0 ? "+\(delta)" : "\(delta)").font(.callout).monospacedDigit()
                .foregroundStyle(delta > 0 ? Color.green : Color.secondary)
        } else {
            Text("").frame(width: 1)
        }
    }

    private func focusMenu(_ skills: SkillsEvaluation?) -> some View {
        let picked = Set((skills?.focus ?? []).compactMap(DrillAttribute.init(rawValue:)))
        return Menu(tr("Focus", "练习重点")) {
            ForEach(DrillAttribute.allCases) { axis in
                Button {
                    var next = picked
                    if next.contains(axis) { next.remove(axis) } else if next.count < AthleteFocus.most { next.insert(axis) }
                    data.setAthleteFocus(DrillAttribute.allCases.filter(next.contains), for: student.id)
                } label: {
                    if picked.contains(axis) { Label(axis.title(chinese: zh), systemImage: "checkmark") }
                    else { Text(axis.title(chinese: zh)) }
                }
                .disabled(!picked.contains(axis) && picked.count >= AthleteFocus.most)
            }
            Divider()
            Button(tr("Automatic (from the skill graph)", "自动（来自技能图）")) {
                data.setAthleteFocus([], for: student.id)
            }
            .disabled(picked.isEmpty)
        }
        .fixedSize()
        .accessibilityIdentifier("athlete.focusMenu")
    }
}

// MARK: - Games

private struct AthleteGamesSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    var body: some View {
        let report = GameStatsReport.player(student.id, sessions: data.sessionEvents)
        if report.games > 0 {
            CardSection(title: tr("Games", "比赛"), id: "athlete.games") {
                Text(tr("\(report.games) games · \(report.record.won)–\(report.record.lost)",
                        "\(report.games) 场 · \(report.record.won) 胜 \(report.record.lost) 负"))
                    .foregroundStyle(.secondary)
            } content: {
                Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text(tr("Date", "日期")).gridColumnAlignment(.leading)
                        Text(tr("Result", "结果")).gridColumnAlignment(.leading)
                        Text("PTS"); Text("REB"); Text("AST"); Text("STL"); Text("BLK")
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(report.recent.prefix(10)) { g in
                        GridRow {
                            Text(g.date.shown(.dateTime.day().month(.abbreviated))) + Text(" · G\(g.game.gameNumber)").foregroundStyle(.secondary)
                            Text(g.won.map { $0 ? tr("Won", "胜") : tr("Lost", "负") } ?? "—")
                                .foregroundStyle(g.won == true ? Color.green : Color.secondary)
                            Text("\(g.line.points)"); Text("\(g.line.rebounds)"); Text("\(g.line.assists)")
                            Text("\(g.line.steals)"); Text("\(g.line.blocks)")
                        }
                        .monospacedDigit()
                    }
                }
            }
        }
    }
}

// MARK: - Attendance

private struct AthleteAttendanceSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.undoManager) private var undoManager
    let student: Student
    @State private var showAll = false
    /// Months back (0 = all time) and which marks show (LEDGER CON-012).
    @AppStorage("mac.athlete.attendance.months") private var months = 0
    @State private var only: AttendanceMark?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let since = months == 0 ? nil : Calendar.current.date(byAdding: .month, value: -months, to: Date())
        let all = AthleteAttendance.entries(for: student.id, sessions: data.sessionEvents, programs: data.programs, since: since)
        let totals = AthleteAttendance.totals(all)
        let entries = only.map { m in all.filter { $0.mark == m } } ?? all
        CardSection(title: tr("Attendance", "出勤"), id: "athlete.attendance") {
            HStack(spacing: 8) {
                Picker(tr("Period", "时间"), selection: $months) {
                    Text(tr("All time", "全部")).tag(0)
                    Text(tr("Last month", "最近一个月")).tag(1)
                    Text(tr("Last 3 months", "最近三个月")).tag(3)
                    Text(tr("Last 12 months", "最近一年")).tag(12)
                }
                .labelsHidden().fixedSize()
                .accessibilityIdentifier("attendance.range")
                Picker(tr("Show", "显示"), selection: $only) {
                    Text(tr("Every mark", "全部记录")).tag(AttendanceMark?.none)
                    Text(tr("Present", "出席")).tag(Optional(AttendanceMark.present))
                    Text(tr("Excused", "请假")).tag(Optional(AttendanceMark.excused))
                    Text(tr("Absent", "缺席")).tag(Optional(AttendanceMark.absent))
                    Text(tr("Not marked", "未记录")).tag(Optional(AttendanceMark.unmarked))
                }
                .labelsHidden().fixedSize()
                .accessibilityIdentifier("attendance.show")
                if entries.count > 12 {
                    Button(showAll ? tr("Show Latest", "只看最近") : tr("Show All \(entries.count)", "显示全部 \(entries.count) 条")) {
                        showAll.toggle()
                    }
                    .accessibilityIdentifier("athlete.attendance.showAll")
                }
            }
            .controlSize(.small)
        } content: {
            Text(tr("\(totals.present) present · \(totals.excused) excused · \(totals.absent) absent · \(totals.notMarked) not marked",
                    "到场 \(totals.present) · 请假 \(totals.excused) · 缺席 \(totals.absent) · 未记录 \(totals.notMarked)")
                 + (totals.rate.map { "  ·  \($0)%" } ?? ""))
                .monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("attendance.summary")
            if entries.isEmpty {
                Text(all.isEmpty ? tr("No sessions in this period.", "这段时间没有课程。") : tr("None with this mark.", "没有这类记录。"))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(showAll ? entries : Array(entries.prefix(12))) { entry in
                        row(entry)
                        Divider()
                    }
                }
            }
        }
    }

    private func row(_ entry: AthleteAttendance.Entry) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.mark.icon).foregroundStyle(entry.mark.tint).frame(width: 18)
            Text(entry.session.startTime.shown(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                .monospacedDigit().lineLimit(1).frame(width: 130, alignment: .leading)
            Text(entry.session.title).lineLimit(1)
            if entry.session.curriculum.bonus == true {
                Text(tr("Bonus", "赠送")).font(.caption.weight(.semibold)).foregroundStyle(.pink)
            }
            Spacer()
            Picker("", selection: Binding(get: { entry.recorded }, set: { mark(entry, $0) })) {
                Text(tr("Present", "出席")).tag(AttendanceMark.present)
                Text(tr("Excused", "请假")).tag(AttendanceMark.excused)
                Text(entry.isInferred ? tr("— (absent)", "—（缺席）") : "—").tag(AttendanceMark.unmarked)
                if entry.recorded == .absent { Text(tr("Absent", "缺席")).tag(AttendanceMark.absent) }
            }
            .labelsHidden()
            .fixedSize()
            .controlSize(.small)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { openWindow(value: MacRoute.session(entry.session.id)) }
        .contextMenu {
            Button(tr("Open Session", "打开课程")) { openWindow(value: MacRoute.session(entry.session.id)) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("attendance.row")
    }

    private func mark(_ entry: AthleteAttendance.Entry, _ mark: AttendanceMark) {
        let before = entry.recorded
        guard mark != before else { return }
        data.setStudentAttendanceState(sessionId: entry.session.id, studentId: student.id, state: mark.triState)
        let sessionId = entry.session.id, studentId = student.id
        undoManager?.registerUndo(withTarget: data) { dm in
            dm.setStudentAttendanceState(sessionId: sessionId, studentId: studentId, state: before.triState)
        }
        undoManager?.setActionName(tr("Mark Attendance", "记录考勤"))
    }
}

// MARK: - Reminders

struct AthleteRemindersSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @State private var text = ""

    var body: some View {
        let reminders = data.openReminders(taggedWith: student.id)
        CardSection(title: tr("Reminders", "提醒"), id: "athlete.reminders") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(reminders) { r in
                    HStack(spacing: 8) {
                        Button { data.toggleReminderCompletion(r) } label: {
                            Image(systemName: r.isCompleted ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Done", "完成"))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.title)
                            Text(r.dueDate.shown(date: .abbreviated, time: .shortened)
                                 + (data.reminderSource(r).map { " · \($0)" } ?? ""))
                                .font(.caption)
                                .foregroundStyle(r.dueDate < Date() ? Color.red : Color.secondary)
                        }
                        Spacer()
                    }
                    .contextMenu {
                        Button(tr("Mark Done", "标为完成")) { data.toggleReminderCompletion(r) }
                        Button(tr("Delete", "删除"), role: .destructive) { data.deleteReminder(r) }
                    }
                }
                TextField(tr("Add a reminder — due tomorrow 9:00", "添加提醒——明天 9:00 到期"), text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                    .accessibilityIdentifier("athlete.reminders.add")
            }
        }
    }

    private func add() {
        let title = text.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        let due = cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        data.addReminder(Reminder(title: title, dueDate: due, taggedStudentIds: [student.id]))
        text = ""
    }
}

// MARK: - Family

struct AthleteFamilySection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @Binding var sheet: AthleteSheet?
    @State private var showAll = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let player = data.player(for: student.id)
        let contacts = student.parentalTouchpoints.sorted { $0.date > $1.date }
        CardSection(title: tr("Contact with the Family", "与家长的联系"), id: "contact.card") {
            Button(tr("Log Contact…", "记录联系…")) { sheet = .logContact(student.id) }
                .controlSize(.small)
                .accessibilityIdentifier("contact.log")
        } content: {
            if let p = player, !(p.parentInfo.name.isEmpty && p.parentInfo.phone.isEmpty) {
                guardian(p.parentInfo, title: AthleteDraft.relationshipTitle(p.parentInfo.relationship))
            }
            if let second = player?.secondaryParentInfo, !(second.name.isEmpty && second.phone.isEmpty) {
                guardian(second, title: tr("Second guardian", "第二监护人"))
                    .accessibilityIdentifier("athlete.secondGuardian")
            }
            if contacts.isEmpty {
                Text(tr("No contact logged yet.", "还没有联系记录。")).foregroundStyle(.secondary)
            } else {
                ForEach(showAll ? contacts : Array(contacts.prefix(3))) { c in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: c.type.icon).foregroundStyle(.secondary).frame(width: 18)
                        Text(c.type.title(chinese: zh)).frame(width: 130, alignment: .leading)
                        Text(c.notes ?? "").foregroundStyle(.secondary).lineLimit(2)
                        Spacer()
                        Text(c.date.shown(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if contacts.count > 3 {
                    Button(showAll ? tr("Show Fewer", "收起") : tr("Show All \(contacts.count)", "显示全部 \(contacts.count) 条")) { showAll.toggle() }
                        .buttonStyle(.link)
                }
            }
            if let notes = player?.coachNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Coach's notes", "教练笔记")).font(.headline)
                    Text(notes).textSelection(.enabled)
                }
                .padding(.top, 6)
            }
        }
    }

    private func guardian(_ info: ParentInfo, title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).foregroundStyle(.secondary).frame(width: 130, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                if !info.name.isEmpty { Text(info.name) }
                HStack(spacing: 12) {
                    if !info.phone.isEmpty { Label(info.phone, systemImage: "phone") }
                    if let wechat = info.wechatId, !wechat.isEmpty { Label(wechat, systemImage: "message") }
                    if let email = info.email, !email.isEmpty { Label(email, systemImage: "envelope") }
                }
                .font(.callout).foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
            Spacer()
        }
    }
}

// MARK: - About

struct AthleteAboutSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @Binding var sheet: AthleteSheet?

    var body: some View {
        let provenance = data.studentProvenance(for: student.id)
        let versions = data.studentRevisionSummaries(for: student.id).count
        CardSection(title: tr("About", "关于"), id: "athlete.about") {
            VStack(alignment: .leading, spacing: 4) {
                if let p = provenance {
                    Text(tr("Added \(p.createdAt.shown(date: .abbreviated, time: .omitted))", "添加于 \(p.createdAt.shown(date: .abbreviated, time: .omitted))")
                         + (p.createdByCoachName.map { tr(" by \($0)", "，由 \($0)") } ?? ""))
                    if let changed = p.lastModifiedAt {
                        Text(tr("Changed \(changed.shown(date: .abbreviated, time: .shortened))", "修改于 \(changed.shown(date: .abbreviated, time: .shortened))"))
                    }
                }
                if data.isExcludedFromExport(studentId: student.id) {
                    Label(tr("Left out of organization exports", "不包含在机构导出中"), systemImage: "eye.slash")
                }
                Button(tr("Version History (\(versions))…", "版本历史（\(versions)）…")) { sheet = .versions(student.id) }
                    .buttonStyle(.link)
                    .disabled(versions == 0)
                    .accessibilityIdentifier("athlete.versions")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
    }
}
