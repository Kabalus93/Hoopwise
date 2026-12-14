import SwiftUI

// THE GROUPS COLUMN (SPEC.md §4.5, Contacts' model): All · each class · each
// team · Private clients · each level · smart groups (no photo, no contract,
// not evaluated, low balance). A group is a filter over the athletes of the
// organization shown; nothing is stored for it.

enum AthleteGroup: Hashable, Codable {
    case all
    case privateClients
    case classGroup(UUID)
    case team(UUID)
    case level(Int)            // SkillTier raw value
    case noPhoto, noContract, notEvaluated, lowBalance

    var symbol: String {
        switch self {
        case .all: "person.2"
        case .privateClients: "person.crop.circle.badge.checkmark"
        case .classGroup: "rectangle.stack.person.crop"
        case .team: "tshirt"
        case .level: "circle.fill"
        case .noPhoto: "person.crop.circle.badge.questionmark"
        case .noContract: "doc.badge.ellipsis"
        case .notEvaluated: "slider.horizontal.below.square.and.square.filled"
        case .lowBalance: "exclamationmark.circle"
        }
    }

    /// Stored as a string for @SceneStorage (the window restores it).
    var stored: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    init?(stored: String) {
        guard let data = stored.data(using: .utf8),
              let value = try? JSONDecoder().decode(AthleteGroup.self, from: data) else { return nil }
        self = value
    }
}

extension DataManager {
    /// The athletes a group holds, among `students` (the organization shown).
    @MainActor
    func athletes(in group: AthleteGroup, among students: [Student]) -> [Student] {
        switch group {
        case .all:
            return students
        case .privateClients:
            let ids = Set(contracts.filter { $0.kind.isPrivate && $0.status == .active }.map(\.studentId))
            return students.filter { ids.contains($0.id) }
        case .classGroup(let id):
            let ids = Set(programs.first { $0.id == id }?.enrolledStudentIds ?? [])
            return students.filter { ids.contains($0.id) }
        case .team(let id):
            let ids = Set(teams.first { $0.id == id }?.playerIds ?? [])
            return students.filter { ids.contains($0.id) }
        case .level(let raw):
            return students.filter { skillTier(for: $0.id)?.rawValue == raw }
        case .noPhoto:
            return students.filter { $0.thumbnailData(for: .appPhotos) == nil && $0.profileImageData == nil }
        case .noContract:
            let ids = Set(contracts.map(\.studentId))
            return students.filter { !ids.contains($0.id) }
        case .notEvaluated:
            return students.filter { !(player(for: $0.id)?.skills.isEvaluated ?? false) }
        case .lowBalance:
            return students.filter { headlineLine(for: $0.id)?.needsRenewal ?? false }
        }
    }

    @MainActor
    func title(of group: AthleteGroup) -> String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        switch group {
        case .all: return tr("All Athletes", "全部学员")
        case .privateClients: return tr("Private Clients", "私教学员")
        case .classGroup(let id): return programs.first { $0.id == id }?.name ?? tr("Class", "训练班")
        case .team(let id): return teams.first { $0.id == id }?.name ?? tr("Team", "球队")
        case .level(let raw): return SkillTier(rawValue: raw)?.title(chinese: zh) ?? tr("Level", "水平")
        case .noPhoto: return tr("No Photo", "没有照片")
        case .noContract: return tr("No Contract", "没有合同")
        case .notEvaluated: return tr("Not Evaluated", "未评估")
        case .lowBalance: return tr("Low Balance", "课时不足")
        }
    }
}

/// The groups column: a source list with counts.
struct AthleteGroupsColumn: View {
    @EnvironmentObject private var data: DataManager
    let students: [Student]
    @Binding var group: AthleteGroup
    /// Athletes dragged onto a class or team join it.
    var dropped: (AthleteGroup, [UUID]) -> Void

    private var classes: [Program] {
        data.scoped.programs
            .filter { $0.status != .archived && !SessionPrivacy.isPrivate($0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var teams: [Team] {
        data.scoped.teams.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List(selection: Binding(get: { group }, set: { if let g = $0 { group = g } })) {
            row(.all)
            row(.privateClients)
            if !classes.isEmpty {
                Section(tr("Classes", "训练班")) { ForEach(classes) { row(.classGroup($0.id)) } }
            }
            if !teams.isEmpty {
                Section(tr("Teams", "球队")) { ForEach(teams) { row(.team($0.id)) } }
            }
            Section(tr("Levels", "水平")) {
                ForEach(SkillTier.allCases, id: \.rawValue) { tier in
                    let g = AthleteGroup.level(tier.rawValue)
                    if !data.athletes(in: g, among: students).isEmpty { row(g, tint: Color(hex: tier.hex)) }
                }
            }
            Section(tr("Smart Groups", "智能分组")) {
                row(.notEvaluated)
                row(.lowBalance)
                row(.noContract)
                row(.noPhoto)
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("athletes.groups")
    }

    private func row(_ g: AthleteGroup, tint: Color? = nil) -> some View {
        let count = data.athletes(in: g, among: students).count
        return Label {
            HStack {
                Text(data.title(of: g)).lineLimit(1)
                Spacer()
                Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: g.symbol).foregroundStyle(tint ?? .accentColor)
        }
        .tag(g)
        .dropDestination(for: String.self) { items, _ in
            let ids = items.compactMap(UUID.init(uuidString:))
            guard !ids.isEmpty, canDrop(on: g) else { return false }
            dropped(g, ids)
            return true
        }
        .accessibilityLabel("\(data.title(of: g)), \(count)")
    }

    private func canDrop(on g: AthleteGroup) -> Bool {
        switch g {
        case .classGroup, .team: true
        default: false
        }
    }
}

/// The groups as one menu (a narrow window).
struct AthleteGroupMenu: View {
    @EnvironmentObject private var data: DataManager
    let students: [Student]
    @Binding var group: AthleteGroup

    var body: some View {
        let classes = data.scoped.programs
            .filter { $0.status != .archived && !SessionPrivacy.isPrivate($0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        Picker(tr("Group", "分组"), selection: $group) {
            item(.all)
            item(.privateClients)
            if !classes.isEmpty { Section(tr("Classes", "训练班")) { ForEach(classes) { item(.classGroup($0.id)) } } }
            if !data.scoped.teams.isEmpty { Section(tr("Teams", "球队")) { ForEach(data.scoped.teams) { item(.team($0.id)) } } }
            Section(tr("Levels", "水平")) { ForEach(SkillTier.allCases, id: \.rawValue) { item(.level($0.rawValue)) } }
            Section(tr("Smart Groups", "智能分组")) {
                item(.notEvaluated); item(.lowBalance); item(.noContract); item(.noPhoto)
            }
        }
        .labelsHidden()
        .accessibilityIdentifier("athletes.groupMenu")
    }

    private func item(_ g: AthleteGroup) -> some View {
        Text("\(data.title(of: g))  \(data.athletes(in: g, among: students).count)").tag(g)
    }
}
