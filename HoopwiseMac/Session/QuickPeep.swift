import SwiftUI

/// QUICK PEEP (LEDGER ATT-005, CMP-033 … CMP-037; Space on a roster row): the
/// athlete at a glance without leaving the session — the athlete card's own
/// sections, condensed: who they are (level, badge, class, grade), the health
/// note, the figures, the eight ratings with Evaluate… and the focus, Why this
/// graph, shooting, tracked drills, COACH INSIGHTS (the iPhone's: chemistry,
/// Player of the Session ×N, scoring rank, attendance, evaluation due), the
/// coach's notes, reminders, contracts, media, contact with the family, about.
/// Edit… opens the athlete's fields (⌘L); Open in Window shows the whole card;
/// Done, Space or Esc closes.
struct QuickPeepPanel: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    let student: Student
    var program: UUID? = nil

    @State private var sheet: AthleteSheet?
    @State private var editing = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// The stored athlete (an edit shows at once).
    private var current: Student { data.students.first { $0.id == student.id } ?? student }

    var body: some View {
        let student = current
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(tr("Quick Peep", "快速查看")).font(.headline)
                Spacer()
                Button { editing = true } label: { Label(tr("Edit…", "编辑…"), systemImage: "pencil") }
                    .keyboardShortcut("l")
                    .help(tr("Edit the athlete (⌘L)", "编辑学员（⌘L）"))
                    .accessibilityIdentifier("peep.edit")
                Button(tr("Open in Window", "在窗口中打开")) { openWindow(value: MacRoute.athlete(student.id)) }
                    .accessibilityIdentifier("peep.open")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("peep.done")
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(student)
                    EarnedBadgeRow(studentId: student.id)
                    if let note = data.medicalNote(for: student.id) {
                        Label(note, systemImage: "cross.case.fill")
                            .foregroundStyle(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityIdentifier("peep.medical")
                    }
                    AthleteFigures(student: student)
                    AthleteSkillsSection(student: student, sheet: $sheet)
                    AthleteWhySection(student: student)
                    AthleteShootingSection(student: student)
                    AthleteTrackedSection(student: student)
                    CoachInsightsSection(student: student)
                    if let notes = data.player(for: student.id)?.coachNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                        CardSection(title: tr("Coach's Notes", "教练笔记"), id: "peep.notes") {
                            Text(notes).textSelection(.enabled).foregroundStyle(.secondary)
                        }
                    }
                    AthleteRemindersSection(student: student)
                    AthleteContractsSection(student: student)
                    AthleteMediaSection(student: student, compact: true)
                    AthleteFamilySection(student: student, sheet: $sheet)
                    AthleteAboutSection(student: student, sheet: $sheet)
                }
                .padding(20)
            }
        }
        .frame(width: 720, height: 780)
        .onKeyPress(.space) { dismiss(); return .handled }
        .sheet(item: Binding(get: { sheet.flatMap { $0.isDialog ? nil : $0 } }, set: { sheet = $0 })) { s in
            switch s {
            case .evaluate(let id):
                if let st = data.students.first(where: { $0.id == id }) { EvaluateEveryoneSheet(students: [st]) }
            case .logContact(let id): LogContactSheet(studentId: id)
            case .versions(let id): StudentVersionsSheet(studentId: id)
            case .level(let id): LevelPathSheet(studentId: id)
            case .playerCard(let id): PlayerCardSheet(studentId: id)
            case .report(let id): ProgressReportExportSheet(studentId: id)
            case .post(let id): AthletePostSheet(studentId: id)
            case .moveOrganization(let id):
            if let st = data.students.first(where: { $0.id == id }) {
                MacOrganizationMoveSheet(title: st.primaryDisplayName, current: data.organizationScope.of(st),
                                         plan: { _ in data.organizationMovePlan(forStudent: st) })
            }
            default: EmptyView()
            }
        }
        .sheet(isPresented: $editing) { AthleteEditSheet(studentId: student.id) }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_PEEP_EDIT"] == "1" {
                try? await Task.sleep(for: .seconds(1)); editing = true
            }
        }
        #endif
        .accessibilityIdentifier("peep.panel")
    }

    private func header(_ student: Student) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AthleteAvatar(student: student, program: program, size: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(student.primaryDisplayName).font(.title2.weight(.semibold)).textSelection(.enabled)
                if let second = student.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
                Text(subtitle(student)).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Button { sheet = .level(student.id) } label: {
                        HStack(spacing: 6) {
                            if let tier = data.skillTier(for: student.id, program: program) {
                                Circle().fill(Color(hex: tier.hex)).frame(width: 8, height: 8)
                                Text(tier.title(chinese: zh))
                            } else {
                                Text(tr("No level yet", "暂无水平")).foregroundStyle(.secondary)
                            }
                        }
                        .font(.callout)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(tr("Level in the class — for you only. Click for the path to the next level.", "在班里的水平——只给教练看。点击查看如何升到下一级。"))
                    .accessibilityIdentifier("peep.level")
                    if let badge = data.badge(for: student.id) {
                        HStack(spacing: 5) {
                            Image(badge.artName).renderingMode(.template).resizable().scaledToFit().frame(width: 15, height: 15)
                            Text("\(badge.animal(chinese: zh)) · \(badge.title(chinese: zh))")
                        }
                        .font(.callout)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                        .help(badge.why(chinese: zh))
                        .accessibilityIdentifier("peep.badge")
                    }
                }
            }
            Spacer()
        }
    }

    private func subtitle(_ student: Student) -> String {
        var parts: [String] = []
        if let id = program ?? student.programId, let p = data.programs.first(where: { $0.id == id }) { parts.append(p.name) }
        if let grade = student.currentSchoolGrade() { parts.append(grade.shortName(chinese: zh)) }
        return parts.joined(separator: " · ")
    }
}

/// The iPhone's COACH INSIGHTS (LEDGER CMP-037): the insight engine's lines
/// (scoring rank in the class, court vision, boards, defense, attendance,
/// evaluation due), the chemistry readings, and Player of the Session ×N —
/// the four that matter most first.
struct CoachInsightsSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @State private var insights: [StudentInsight] = []

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var key: String { "\(student.id)|\(data.sessionEvents.count)|\(data.player(for: student.id)?.skills.axes.description ?? "")" }

    static func insights(for student: Student, in data: DataManager) -> [StudentInsight] {
        let sessions = data.sessionEvents
        let records = AttendanceRecord.marked(for: student.id, in: sessions)
        let rate = AttendanceMath.rate(for: student.id, in: sessions)
        let program = data.programs.first { $0.enrolledStudentIds.contains(student.id) }
        let evidence = SkillEvidence.lines(for: student.id, peers: program?.enrolledStudentIds ?? [], sessions: sessions)
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        return (StudentInsightEngine.generateInsights(
            student: student,
            trainingStats: TrainingSessionStats.calculate(for: student.id, from: sessions),
            skills: data.player(for: student.id)?.skills ?? SkillsEvaluation(),
            attendanceRate: rate.of > 0 ? Double(rate.percent) / 100 : 0,
            recentAttendance: Array(records.suffix(5).reversed()),
            contract: data.headlineContract(for: student.id),
            scoringRank: evidence[.shooting].map { ($0.rank, $0.of) })
            + StudentInsightEngine.chemistry(for: student.id, sessions: sessions, excluding: Set(data.staffCoaches.map(\.id)),
                                             name: { id in data.students.first { $0.id == id }?.primaryDisplayName ?? (chinese ? "队友" : "a teammate") })
            + StudentInsightEngine.sessionPicks(for: student.id, sessions: sessions))
            .sorted { $0.priority > $1.priority }
    }

    var body: some View {
        CardSection(title: tr("Coach Insights", "教练洞察"), id: "peep.insights") {
            if insights.isEmpty {
                Text(tr("Not enough data to generate insights", "暂无足够数据生成洞察")).foregroundStyle(.secondary).italic()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(insights) { insight in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: insight.icon).foregroundStyle(insight.color).frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(zh ? insight.titleChinese : insight.title).fontWeight(.semibold)
                                Text(zh ? insight.descriptionChinese : insight.description)
                                    .font(.callout).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("peep.insight")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.yellow.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .task(id: key) { insights = Self.insights(for: student, in: data) }
    }
}

/// The athlete's fields in a sheet (the Quick Peep's Edit…): the same form as
/// the card's ⌘L; Done commits one undo step, Cancel or Esc leaves it.
struct AthleteEditSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let studentId: UUID
    @State private var draft = AthleteDraft()
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            if loaded { AthleteFields(draft: $draft) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Done", "完成")) {
                    data.saveAthlete(draft, studentId: studentId, undoManager: undoManager)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave)
                .accessibilityIdentifier("peep.edit.done")
            }
            .padding(14)
        }
        .frame(width: 560, height: 680)
        .onAppear {
            guard !loaded, let s = data.students.first(where: { $0.id == studentId }) else { return }
            draft = AthleteDraft(student: s, player: data.player(for: s.id), excluded: data.isExcludedFromExport(studentId: s.id))
            loaded = true
        }
    }
}
