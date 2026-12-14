import SwiftUI

// THE EVIDENCE PAGES on the Mac (LEDGER CMP-052, CMP-053, CMP-055, CMP-056,
// CLS-020): the evidence behind one skill (You · Data · Weight · Graph ·
// Class, the ratings with their dates, every number with its count, the
// latest games; Re-rate), an athlete's All data page, and a class's advanced
// stats as a sortable Table. The pages' bodies are the iPhone's own
// (Shared/Design/EvidenceBodies.swift); only the windows around them differ.

/// A sheet with a title bar of its own and Done.
private struct EvidenceFrame<Content: View, Leading: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var width: CGFloat = 760
    var height: CGFloat = 780
    @ViewBuilder var leading: Leading
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title).font(.headline).lineLimit(1)
                Spacer()
                leading
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            content
        }
        .frame(width: width, height: height)
    }
}

extension EvidenceFrame where Leading == EmptyView {
    init(title: String, width: CGFloat = 760, height: CGFloat = 780, @ViewBuilder content: () -> Content) {
        self.title = title
        self.width = width
        self.height = height
        self.leading = EmptyView()
        self.content = content()
    }
}

// MARK: - One skill

/// The evidence behind one skill (CMP-053); Re-rate opens the evaluation.
struct SkillEvidenceMacSheet: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    let axis: DrillAttribute
    let className: String
    let skill: SkillBlend.Skill?
    let classAverage: Double?
    @State private var rerating = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let evaluation = data.player(for: student.id)?.skills
        EvidenceFrame(title: "\(student.primaryDisplayName) · \(axis.title(chinese: zh))", width: 700, height: 720) {
            Button(tr("Re-rate…", "重新评分…")) { rerating = true }
                .accessibilityIdentifier("evidence.rerate")
        } content: {
            ScrollView {
                SkillEvidenceBody(axis: axis, className: className, skill: skill, classAverage: classAverage,
                                  ratings: evaluation?.series(axis) ?? [], ratedOn: evaluation?.lastEvaluatedDate,
                                  games: SkillEvidenceBody.recentGames(of: student.id, sessions: data.sessionEvents),
                                  isChinese: zh, drillName: { id in data.drills.first { $0.id == id }?.localizedName })
                    .padding(24)
                    .textSelection(.enabled)
            }
        }
        .sheet(isPresented: $rerating) { EvaluateEveryoneSheet(students: [student]) }
        .accessibilityIdentifier("evidence.sheet")
    }
}

// MARK: - All the data

/// Every number behind an athlete on one page (CMP-055).
struct AthleteDataMacSheet: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @State private var model = AthleteDataModel()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: data.programs) }
    private var key: String {
        let ratings = data.player(for: student.id)?.skills.axes.description ?? ""
        return "\(student.id)|\(program?.id.uuidString ?? "")|\(data.sessionEvents.count)|\(ratings)|\(SkillBlend.Preset.current.rawValue)"
    }

    var body: some View {
        EvidenceFrame(title: tr("\(student.primaryDisplayName) · All Data", "\(student.primaryDisplayName) · 全部数据")) {
            ScrollView {
                Group {
                    if model.ready {
                        AthleteDataBody(model: model,
                                        scope: Binding(get: { AthleteDataScope(rawValue: scopeRaw) ?? .recent },
                                                       set: { scopeRaw = $0.rawValue }),
                                        isChinese: zh,
                                        name: { id in data.students.first { $0.id == id }?.primaryDisplayName ?? "—" },
                                        drillName: { id in data.drills.first { $0.id == id }?.localizedName })
                    } else {
                        ProgressView().padding(.top, 60).frame(maxWidth: .infinity)
                    }
                }
                .padding(24)
                .textSelection(.enabled)
            }
        }
        .task(id: key) {
            let coaches = Set(data.staffCoaches.map(\.id))
            model = AthleteDataModel.make(student: student.id, program: program, players: data.players,
                                          sessions: data.sessionEvents, excluding: coaches)
        }
        .accessibilityIdentifier("athleteData.sheet")
    }
}

// MARK: - A class's advanced stats

/// One row of the class table.
struct ClassStatRow: Identifiable, Equatable {
    let id: UUID
    let name: String
    let numbers: AdvancedStats.Numbers
    /// The class's average, drawn last whatever the order.
    var isAverage = false
    var average: [AdvancedStats.Metric: Double] = [:]

    func value(_ metric: AdvancedStats.Metric) -> Double? { isAverage ? average[metric] : numbers.value(metric) }
}

/// The table's one sort: by name, games or a metric; the average stays last.
struct ClassStatOrder: SortComparator, Hashable {
    /// "name", "games" or a metric's raw value.
    var key: String
    var order: SortOrder = .reverse

    func compare(_ a: ClassStatRow, _ b: ClassStatRow) -> ComparisonResult {
        if a.isAverage != b.isAverage { return a.isAverage ? .orderedDescending : .orderedAscending }
        let raw: ComparisonResult
        switch key {
        case "name":
            raw = a.name.localizedStandardCompare(b.name)
        case "games":
            raw = a.numbers.games == b.numbers.games ? .orderedSame : (a.numbers.games < b.numbers.games ? .orderedAscending : .orderedDescending)
        default:
            guard let metric = AdvancedStats.Metric(rawValue: key) else { return .orderedSame }
            switch (a.value(metric), b.value(metric)) {
            case let (x?, y?): raw = x == y ? .orderedSame : (x < y ? .orderedAscending : .orderedDescending)
            // A dash sorts after every number, whichever way the column goes.
            case (.some, nil): return .orderedAscending
            case (nil, .some): return .orderedDescending
            default: raw = .orderedSame
            }
        }
        if raw == .orderedSame { return a.id.uuidString < b.id.uuidString ? .orderedAscending : .orderedDescending }
        return order == .forward ? raw : (raw == .orderedAscending ? .orderedDescending : .orderedAscending)
    }
}

enum ClassStatTable {
    /// Every enrolled athlete with a game in the scope, and the class's average.
    static func rows(program: Program, scope: AthleteDataScope, students: [Student], staff: Set<UUID>,
                     sessions: [SessionEvent], now: Date = Date()) -> [ClassStatRow] {
        let lines = GameLedger.lines(sessions: sessions, now: now, excluding: staff)
        var rows: [ClassStatRow] = []
        for id in program.enrolledStudentIds {
            let mine = lines[id] ?? []
            let numbers = AdvancedStats.numbers(scope == .recent ? GameLedger.recent(mine, now: now) : mine)
            guard numbers.games > 0 else { continue }
            rows.append(ClassStatRow(id: id, name: students.first { $0.id == id }?.primaryDisplayName ?? "—", numbers: numbers))
        }
        if !rows.isEmpty {
            rows.append(ClassStatRow(id: program.id, name: tr("Class average", "全班平均"), numbers: AdvancedStats.Numbers(),
                                     isAverage: true, average: AdvancedStats.average(rows.map(\.numbers))))
        }
        return rows
    }
}

/// The class's advanced stats (CMP-056, from Insights ▸ Advanced Stats…):
/// athletes × PPS, USG, AST/TO, TO%, PASS, STK, STK/PF, OREB, DREB, EFF, +/−;
/// click a column to sort, double-click an athlete for all their data.
struct ClassAdvancedStatsSheet: View {
    @EnvironmentObject private var data: DataManager
    let program: Program
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @AppStorage("mac.classData.sort") private var sortRaw = AdvancedStats.Metric.efficiency.rawValue
    @State private var rows: [ClassStatRow] = []
    @State private var ready = false
    @State private var selection: UUID?
    @State private var opened: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var scope: AthleteDataScope { AthleteDataScope(rawValue: scopeRaw) ?? .recent }

    private var order: Binding<[ClassStatOrder]> {
        Binding(get: {
            let parts = sortRaw.split(separator: "|")
            let key = parts.first.map(String.init) ?? AdvancedStats.Metric.efficiency.rawValue
            return [ClassStatOrder(key: key, order: parts.dropFirst().first == "up" ? .forward : .reverse)]
        }, set: { new in
            guard let first = new.first else { return }
            sortRaw = first.key + (first.order == .forward ? "|up" : "")
        })
    }

    private var sorted: [ClassStatRow] { rows.sorted(using: order.wrappedValue) }

    var body: some View {
        EvidenceFrame(title: tr("\(program.name) · Advanced Stats", "\(program.name) · 进阶数据"), width: 1180, height: 640) {
            Picker("", selection: $scopeRaw) {
                ForEach(AthleteDataScope.allCases) { Text($0.title(chinese: zh)).tag($0.rawValue) }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            .accessibilityIdentifier("classData.scope")
        } content: {
            if !ready {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if rows.isEmpty {
                ContentUnavailableView(tr("No Games Yet", "还没有比赛"), systemImage: "sportscourt",
                                       description: Text(tr("This class has not played a game yet.", "这个训练班还没有打过比赛。")))
            } else {
                VStack(spacing: 0) {
                    table
                    Divider()
                    legend.padding(.horizontal, 20).padding(.vertical, 10)
                }
            }
        }
        .task(id: "\(program.id)|\(data.sessionEvents.count)|\(scopeRaw)") {
            rows = ClassStatTable.rows(program: program, scope: scope, students: data.students,
                                       staff: Set(data.staffCoaches.map(\.id)), sessions: data.sessionEvents)
            ready = true
        }
        .sheet(item: $opened) { s in AthleteDataMacSheet(student: s) }
        .accessibilityIdentifier("classData.sheet")
    }

    private var table: some View {
        Table(sorted, selection: $selection, sortOrder: order) {
            TableColumn(tr("Athlete", "学员"), sortUsing: ClassStatOrder(key: "name", order: .forward)) { row in
                Text(row.name).fontWeight(row.isAverage ? .semibold : .regular)
                    .foregroundStyle(row.isAverage ? .secondary : .primary)
            }
            .width(min: 120, ideal: 150)
            TableColumn(tr("GP", "场次"), sortUsing: ClassStatOrder(key: "games")) { row in
                Text(row.isAverage ? "" : "\(row.numbers.games)").monospacedDigit()
            }
            .width(40)
            TableColumnForEach(AdvancedStats.Metric.tabled) { metric in
                TableColumn(metric.short(chinese: zh), sortUsing: ClassStatOrder(key: metric.rawValue)) { row in
                    let v = row.value(metric)
                    Text(v.map { AdvancedStats.text(metric, $0) } ?? "—")
                        .monospacedDigit()
                        .foregroundStyle(v == nil || row.isAverage ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .help(metric.title(chinese: zh) + " — " + metric.formula(chinese: zh))
                }
                .width(min: 52, ideal: 64)
            }
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let s = data.students.first(where: { $0.id == id }) {
                Button(tr("All Data…", "全部数据…")) { opened = s }
            }
        } primaryAction: { ids in
            if let id = ids.first, let s = data.students.first(where: { $0.id == id }) { opened = s }
        }
        .accessibilityIdentifier("classData.table")
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tr("Click a column to sort, double-click an athlete for all their data. A dash = not enough of it yet.",
                    "点列名排序，双击学员看全部数据。“—” = 样本还不够。"))
                .font(.caption).foregroundStyle(.secondary)
            Text(AdvancedStats.Metric.tabled.map { "\($0.short(chinese: zh)) — \($0.title(chinese: zh))" }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
