import SwiftUI

// ANYONE ON A NUMBER (8 Dec 2026, Luther: "assign any athlete or coach to a
// player on the court … navigating the list of students and athletes could be
// by either names, class, or coach. It would carry a search bar.")
//
// The export page's picker: every athlete and every active organization coach,
// arranged By name (A–Z), By class (each class's roster, private clients
// together, then the coaches) or By coach (each coach, then the athletes of the
// classes they run). The search finds a name however it is typed — hanzi,
// pinyin with or without tones and spaces, initials (NameIndex).

/// A person's photo, else their initials, as a small circle — drawn from the
/// same data the court's bubble uses.
struct PlayPersonFace: View {
    let person: TeamPlayCast.Person
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle().fill(person.backdropHex.map { Color(hex: $0) } ?? Color(white: 0.86))
            if let image = person.imageData.flatMap({ decodedProfileImage($0) }) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(verbatim: PlayBubble.initials(of: person.name))
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(white: 0.25))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct PlayPersonPicker: View {
    let number: Int
    /// Who stands at this number now.
    let current: UUID?
    /// Person → the number they already stand at on this sheet.
    let standing: [UUID: Int]
    /// The pick; nil = back to the plain number.
    let onPick: (UUID?) -> Void

    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @AppStorage("playPerson.arrangement") private var arrangementRaw = Arrangement.name.rawValue

    enum Arrangement: String, CaseIterable, Identifiable {
        case name, classes, coach
        var id: String { rawValue }
        func title(chinese: Bool) -> String {
            switch self {
            case .name: chinese ? "按姓名" : "By name"
            case .classes: chinese ? "按训练班" : "By class"
            case .coach: chinese ? "按教练" : "By coach"
            }
        }
    }

    struct Entry: Identifiable {
        let id: UUID
        /// The athlete, or the coach as a display value (never saved).
        let student: Student
        let isCoach: Bool
        let detail: String
    }

    struct Group: Identifiable {
        let id: String
        let title: String
        let entries: [Entry]
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var arrangement: Arrangement { Arrangement(rawValue: arrangementRaw) ?? .name }
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: - The people

    private var classes: [Program] {
        dataManager.programs.filter { $0.status != .archived }
            .sorted { $0.resolvedDisplayName(in: dataManager.programs).localizedStandardCompare($1.resolvedDisplayName(in: dataManager.programs)) == .orderedAscending }
    }

    private var coaches: [StaffCoach] {
        dataManager.staffCoaches.filter(\.isActive)
            .sorted { NameIndex.cached(name: $0.name, secondary: $0.chineseName).sortKey < NameIndex.cached(name: $1.name, secondary: $1.chineseName).sortKey }
    }

    private func sorted(_ students: [Student]) -> [Student] {
        students.sorted {
            NameIndex.cached(name: $0.name, secondary: $0.chineseName).sortKey
                < NameIndex.cached(name: $1.name, secondary: $1.chineseName).sortKey
        }
    }

    private func entry(_ student: Student, classNames: [UUID: [String]]) -> Entry {
        Entry(id: student.id, student: student, isCoach: false,
              detail: (classNames[student.id] ?? []).joined(separator: " · "))
    }

    private func entry(_ coach: StaffCoach) -> Entry {
        Entry(id: coach.id, student: coach.asGuestPlayer(dataManager: dataManager), isCoach: true,
              detail: isChinese ? "教练" : "Coach")
    }

    /// The groups for the arrangement on screen, filtered by the search.
    private var groups: [Group] {
        let roster = dataManager.programs
        let byId = Dictionary(dataManager.students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var classNames: [UUID: [String]] = [:]
        for program in classes where !SessionPrivacy.isPrivate(program) {
            for id in program.enrolledStudentIds {
                classNames[id, default: []].append(program.resolvedDisplayName(in: roster))
            }
        }
        let q = query
        func keep(_ entries: [Entry]) -> [Entry] {
            q.isEmpty ? entries : entries.filter { $0.student.matchesSearch(q) }
        }
        func athletes(_ ids: [UUID]) -> [Entry] {
            var seen = Set<UUID>()
            return sorted(ids.filter { seen.insert($0).inserted }.compactMap { byId[$0] }).map { entry($0, classNames: classNames) }
        }
        let coachEntries = coaches.map(entry)
        var out: [Group] = []

        switch arrangement {
        case .name:
            // A–Z by the name's initial (pinyin for hanzi), coaches among them.
            let everyone = sorted(dataManager.students).map { entry($0, classNames: classNames) } + coachEntries
            let keyed = keep(everyone).map { e in
                (NameIndex.cached(name: e.student.name, secondary: e.student.chineseName), e)
            }.sorted { $0.0.sortKey < $1.0.sortKey }
            for section in NameIndex.railSections {
                let rows = keyed.filter { $0.0.section == section }.map(\.1)
                if !rows.isEmpty { out.append(Group(id: "n.\(section)", title: section, entries: rows)) }
            }

        case .classes:
            var placed = Set<UUID>()
            var privateIds: [UUID] = []
            for program in classes {
                placed.formUnion(program.enrolledStudentIds)
                if SessionPrivacy.isPrivate(program) { privateIds += program.enrolledStudentIds; continue }
                let rows = keep(athletes(program.enrolledStudentIds))
                if !rows.isEmpty {
                    out.append(Group(id: "c.\(program.id)", title: program.resolvedDisplayName(in: roster), entries: rows))
                }
            }
            let privates = keep(athletes(privateIds))
            if !privates.isEmpty {
                out.append(Group(id: "c.private", title: isChinese ? "私教课" : "Private lessons", entries: privates))
            }
            let rest = keep(athletes(dataManager.students.map(\.id).filter { !placed.contains($0) }))
            if !rest.isEmpty {
                out.append(Group(id: "c.none", title: isChinese ? "未加入训练班" : "Not in a class", entries: rest))
            }
            let staff = keep(coachEntries)
            if !staff.isEmpty { out.append(Group(id: "c.coaches", title: isChinese ? "教练" : "Coaches", entries: staff)) }

        case .coach:
            var placed = Set<UUID>()
            for coach in coaches {
                let ids = classes.filter { $0.coachId == coach.id }.flatMap(\.enrolledStudentIds)
                placed.formUnion(ids)
                let rows = keep([entry(coach)] + athletes(ids))
                if !rows.isEmpty {
                    let name = isChinese ? (coach.chineseName?.isEmpty == false ? coach.chineseName! : coach.name) : coach.name
                    out.append(Group(id: "k.\(coach.id)", title: name, entries: rows))
                }
            }
            let rest = keep(athletes(dataManager.students.map(\.id).filter { !placed.contains($0) }))
            if !rest.isEmpty {
                out.append(Group(id: "k.none", title: isChinese ? "没有指定教练" : "No coach assigned", entries: rest))
            }
        }
        return out
    }

    // MARK: - Screen

    var body: some View {
        NavigationStack {
            let groups = groups
            List {
                Section {
                    Picker(isChinese ? "排列" : "Arrange", selection: $arrangementRaw) {
                        ForEach(Arrangement.allCases) { a in
                            Text(a.title(chinese: isChinese)).tag(a.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("playPerson.arrangement")
                    if current != nil {
                        Button(role: .destructive) {
                            onPick(nil)
                            dismiss()
                        } label: {
                            Label(isChinese ? "恢复为号码 \(number)" : "Back to the number \(number)", systemImage: "number.circle")
                        }
                        .accessibilityIdentifier("playPerson.clear")
                    }
                }
                if groups.isEmpty {
                    Section {
                        Text(query.isEmpty ? (isChinese ? "还没有学员或教练。" : "No athletes or coaches yet.")
                                           : (isChinese ? "没有找到“\(query)”。" : "No one found for “\(query)”."))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("playPerson.empty")
                    }
                }
                ForEach(groups) { group in
                    Section(group.title) {
                        ForEach(group.entries) { entry in
                            row(entry)
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: isChinese ? "搜索学员或教练" : "Search athletes and coaches")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle(isChinese ? "\(number) 号位" : "Player \(number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
            }
        }
        // A whole roster to look through: as tall as the window allows.
        .presentationDetents([.large])
    }

    private func row(_ entry: Entry) -> some View {
        Button {
            onPick(entry.id)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                StudentAvatarView(student: entry.student, size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: entry.student.primaryDisplayName).foregroundStyle(.primary)
                    // Under a class's own heading the class is not said again.
                    let detail = arrangement == .classes && !entry.isCoach ? "" : entry.detail
                    let second = [entry.student.secondaryNameLine, detail]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !second.isEmpty {
                        Text(verbatim: second).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if entry.id == current {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                } else if let at = standing[entry.id] {
                    // Picking them moves them here.
                    Text(isChinese ? "在 \(at) 号位" : "on \(at)")
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("playPerson.row")
    }
}
