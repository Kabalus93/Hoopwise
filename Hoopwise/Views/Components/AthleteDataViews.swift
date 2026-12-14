import SwiftUI

// ALL THE DATA (8 Dec 2026, Luther: "I want every data collected in game,
// evaluation by coach and by the guide exposed"). One page an athlete, opened
// from "Why this graph", and one table a class, opened from the class's
// Insights. In the order the data flows:
//
//   1. GAME NUMBERS — what the live screen recorded, a game;
//   2. ADVANCED — the same events read as rates and shares (AdvancedStats),
//      each with the class's, what it stands on, and — where it crosses a
//      line — what to do about it;
//   3. WHO TOOK THE BALL — the steal log, by opponent;
//   4. YOUR EVALUATION — the eight ratings, since when, the change;
//   5. WHAT SPEAKS FOR THE GRAPH — every number from games, drills and the
//      Guide that the skill graph reads, and the skills it counts for;
//   6. THE GRAPH — You · Data · Weight · Graph · Class, a skill a row.
//
// Numbers before sentences; ONE accent colour marks the number that crossed a
// line; under a floor a row says what is missing, never a guess.

// MARK: - The athlete's page

struct AthleteDataSheet: View {
    let student: Student
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @State private var model = AthleteDataModel()

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var program: Program? { AthleteCardFacts.comparisonClass(of: student, in: dataManager.programs) }
    private var key: String {
        let ratings = dataManager.player(for: student.id)?.skills.axes.description ?? ""
        return "\(student.id)|\(program?.id.uuidString ?? "")|\(dataManager.sessionEvents.count)|\(ratings)|\(SkillBlend.Preset.current.rawValue)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if model.ready {
                        AthleteDataBody(model: model,
                                        scope: Binding(get: { AthleteDataScope(rawValue: scopeRaw) ?? .recent },
                                                       set: { scopeRaw = $0.rawValue }),
                                        isChinese: zh,
                                        name: { id in dataManager.students.first { $0.id == id }?.primaryDisplayName ?? "—" },
                                        drillName: { id in dataManager.drills.first { $0.id == id }?.localizedName })
                    } else {
                        ProgressView().padding(.top, 60)
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle(zh ? "\(student.primaryDisplayName) · 全部数据" : "\(student.primaryDisplayName) · All data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .task(id: key) {
                let coaches = Set(dataManager.staffCoaches.map(\.id))
                model = AthleteDataModel.make(student: student.id, program: program, players: dataManager.players,
                                              sessions: dataManager.sessionEvents, excluding: coaches)
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("athleteData.sheet")
    }
}

// MARK: - The class's table

struct ClassDataSheet: View {
    let program: Program
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("athleteData.scope") private var scopeRaw = AthleteDataScope.recent.rawValue
    @AppStorage("classData.sort") private var sortRaw = AdvancedStats.Metric.efficiency.rawValue
    @State private var numbers: [AthleteDataScope: [UUID: AdvancedStats.Numbers]] = [:]
    @State private var ready = false
    @State private var opened: Student?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var scope: AthleteDataScope { AthleteDataScope(rawValue: scopeRaw) ?? .recent }
    private var sort: AdvancedStats.Metric { AdvancedStats.Metric(rawValue: sortRaw) ?? .efficiency }
    private let columns = AdvancedStats.Metric.tabled
    private let cell: CGFloat = 62

    private var members: [UUID] {
        let current = numbers[scope] ?? [:]
        return program.enrolledStudentIds
            .filter { (current[$0]?.games ?? 0) > 0 }
            .sorted { a, b in
                let x = current[a]?.value(sort), y = current[b]?.value(sort)
                switch (x, y) {
                case let (x?, y?) where x != y: return x > y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.uuidString < b.uuidString
                }
            }
    }

    private func name(_ id: UUID) -> String { dataManager.students.first { $0.id == id }?.primaryDisplayName ?? "—" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("", selection: $scopeRaw) {
                        ForEach(AthleteDataScope.allCases) { Text($0.title(chinese: zh)).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 360)
                    .accessibilityIdentifier("classData.scope")
                    if !ready {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else if members.isEmpty {
                        Text(zh ? "这个训练班还没有打过比赛。" : "This class has not played a game yet.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        table
                        legend
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .filmRoomPage()
            .navigationTitle(zh ? "\(program.name) · 进阶数据" : "\(program.name) · Advanced stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .task(id: "\(program.id)|\(dataManager.sessionEvents.count)") {
                let coaches = Set(dataManager.staffCoaches.map(\.id))
                let lines = GameLedger.lines(sessions: dataManager.sessionEvents, excluding: coaches)
                var out: [AthleteDataScope: [UUID: AdvancedStats.Numbers]] = [:]
                for scope in AthleteDataScope.allCases {
                    for id in program.enrolledStudentIds {
                        let mine = lines[id] ?? []
                        out[scope, default: [:]][id] = AdvancedStats.numbers(scope == .recent ? GameLedger.recent(mine) : mine)
                    }
                }
                numbers = out
                ready = true
            }
            .sheet(item: $opened) { student in
                AthleteDataSheet(student: student).environmentObject(dataManager)
            }
        }
        .presentationSizing(.page)
        .accessibilityIdentifier("classData.sheet")
    }

    private var table: some View {
        let current = numbers[scope] ?? [:]
        let average = AdvancedStats.average(members.compactMap { current[$0] })
        return HStack(alignment: .top, spacing: 0) {
            // The names stay put; the numbers scroll beside them.
            VStack(alignment: .leading, spacing: 0) {
                Text(zh ? "学员" : "Athlete").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(height: 30, alignment: .leading)
                ForEach(members, id: \.self) { id in
                    Divider()
                    Button {
                        opened = dataManager.students.first { $0.id == id }
                    } label: {
                        Text(name(id)).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                            .frame(height: 36, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("classData.row")
                }
                Divider()
                Text(zh ? "全班平均" : "Class average").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(height: 36, alignment: .leading)
            }
            .frame(width: 132)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        head(zh ? "场次" : "GP", selected: false) {}
                        ForEach(columns) { metric in
                            head(metric.short(chinese: zh), selected: metric == sort) { sortRaw = metric.rawValue }
                                .accessibilityIdentifier("classData.sort.\(metric.rawValue)")
                        }
                    }
                    .frame(height: 30)
                    ForEach(members, id: \.self) { id in
                        Divider()
                        HStack(spacing: 0) {
                            value("\(current[id]?.games ?? 0)", dim: false)
                            ForEach(columns) { metric in
                                let v = current[id]?.value(metric)
                                value(v.map { AdvancedStats.text(metric, $0) } ?? "—", dim: v == nil, strong: metric == sort && v != nil)
                            }
                        }
                        .frame(height: 36)
                    }
                    Divider()
                    HStack(spacing: 0) {
                        value("", dim: true)
                        ForEach(columns) { metric in
                            value(average[metric].map { AdvancedStats.text(metric, $0) } ?? "—", dim: true)
                        }
                    }
                    .frame(height: 36)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("classData.table")
    }

    private func head(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 10, weight: selected ? .bold : .semibold))
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: cell, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func value(_ text: String, dim: Bool, strong: Bool = false) -> some View {
        Text(text).font(.subheadline.weight(strong ? .semibold : .regular)).monospacedDigit()
            .foregroundStyle(dim ? Color.secondary : Color.primary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: cell, alignment: .trailing)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(zh ? "点列名排序，点学员看全部数据。“—” = 样本还不够。" : "Tap a column to sort, an athlete for all their data. A dash = not enough of it yet.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(columns) { metric in
                Text("\(metric.short(chinese: zh)) — \(metric.title(chinese: zh)): \(metric.formula(chinese: zh))")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
