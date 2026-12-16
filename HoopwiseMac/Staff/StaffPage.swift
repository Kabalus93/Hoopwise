import SwiftUI
import MapKit
import PhotosUI

// STAFF & VENUES (SPEC.md §4.9 — Contacts; LEDGER ORG-001…050, COA-001…026):
// groups (Your Organization · Coaches · Venues · Schools) | the group's list,
// searchable | the card — a coach's (names, tags, games by format, on the
// floor, classes, contact, notes), a venue's (map, courts, amenities), a
// school's — with Edit (a form sheet) and Delete. Every save undoable; deletes
// ask. Your organization opens its identity editor.

enum StaffGroup: String, CaseIterable, Identifiable {
    case coaches, venues, schools
    var id: String { rawValue }
    var title: String {
        switch self {
        case .coaches: tr("Coaches", "教练")
        case .venues: tr("Venues", "场馆")
        case .schools: tr("Schools", "学校")
        }
    }
    var icon: String {
        switch self {
        case .coaches: "person.2"
        case .venues: "mappin.and.ellipse"
        case .schools: "building.columns"
        }
    }
}

struct StaffPage: View {
    @EnvironmentObject private var data: DataManager
    let model: WindowModel
    @SceneStorage("staff.group") private var groupRaw = StaffGroup.coaches.rawValue
    @SceneStorage("staff.selected") private var selectedRaw = ""
    @State private var query = ""
    @State private var adding: StaffGroup?
    @State private var sharingBundle = false
    @State private var importingBundle = false
    @State private var editingIdentity = false

    private var group: StaffGroup { StaffGroup(rawValue: groupRaw) ?? .coaches }
    private var selected: UUID? { UUID(uuidString: selectedRaw) }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(spacing: 0) {
            groups.frame(width: 210)
            Divider()
            list.frame(width: 320)
            Divider()
            card.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .takingOpen(model) { route in
            guard case .coach(let id) = route else { return false }
            groupRaw = StaffGroup.coaches.rawValue
            selectedRaw = id.uuidString
            return true
        }
        .navigationTitle(tr("Staff & Venues", "教练与场馆"))
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search", "搜索")))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = group } label: { Label(tr("Add", "添加"), systemImage: "plus") }
                    .help(tr("Add a \(group.title.lowercased())", "添加"))
                    .accessibilityIdentifier("staff.add")
            }
        }
        .sheet(item: $adding) { g in
            switch g {
            case .coaches: CoachForm(coach: nil) { selectedRaw = $0.uuidString }
            case .venues: VenueForm(venue: nil) { selectedRaw = $0.uuidString }
            case .schools: SchoolForm(school: nil) { selectedRaw = $0.uuidString }
            }
        }
        .sheet(isPresented: $editingIdentity) { OrganizationIdentityEditor(organizationId: OrganizationStore.recordId) }
        .sheet(isPresented: $sharingBundle) { BundleShareSheet() }
        .sheet(isPresented: $importingBundle) { BundleImportSheet() }
        .onAppear {
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if let g = env["HOOPWISE_MAC_STAFF"], let sg = StaffGroup(rawValue: g) {
                groupRaw = sg.rawValue
                selectedRaw = firstId(sg)?.uuidString ?? ""
            }
            #endif
        }
    }

    private func firstId(_ g: StaffGroup) -> UUID? {
        switch g {
        case .coaches: data.scoped.staffCoaches.first?.id
        case .venues: data.scoped.locations.first?.id
        case .schools: data.schools.first?.id
        }
    }

    // MARK: - Groups

    private var groups: some View {
        List(selection: Binding(get: { groupRaw }, set: { if let v = $0 { groupRaw = v; selectedRaw = "" } })) {
            Section {
                Button { editingIdentity = true } label: {
                    HStack(spacing: 10) {
                        LogoTile(logo: OrganizationStore.logo, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(OrganizationStore.identity.isEmpty ? tr("Your Organization", "你的机构") : OrganizationStore.identity.displayName(chinese: zh))
                                .lineLimit(1)
                            Text(tr("Name, logo, contact", "名称、标志、联系方式")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("organization.identity")
            }
            Section {
                ForEach(StaffGroup.allCases) { g in
                    Label(g.title, systemImage: g.icon)
                        .badge(count(g))
                        .tag(g.rawValue)
                        .accessibilityIdentifier("staff.group.\(g.rawValue)")
                }
            }
            Section(tr("Share & Import", "共享与导入")) {
                Button { sharingBundle = true } label: { Label(tr("Share Organization Data…", "共享组织数据…"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bundle.share")
                Button { importingBundle = true } label: { Label(tr("Import from a File…", "从文件导入…"), systemImage: "square.and.arrow.down") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bundle.importStart")
            }
        }
        .listStyle(.sidebar)
    }

    private func count(_ g: StaffGroup) -> Int {
        switch g {
        case .coaches: data.scoped.staffCoaches.count
        case .venues: data.scoped.locations.count
        case .schools: data.schools.count
        }
    }

    // MARK: - List

    @ViewBuilder
    private var list: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        List(selection: Binding(get: { selected }, set: { selectedRaw = $0?.uuidString ?? "" })) {
            switch group {
            case .coaches:
                let me = data.myStaffCoach?.id
                let coaches = data.scoped.staffCoaches
                    .filter { q.isEmpty || $0.matchesSearch(q) }
                    .sorted { a, b in
                        if (a.id == me) != (b.id == me) { return a.id == me }
                        if (a.role == .head) != (b.role == .head) { return a.role == .head }
                        return a.name.localizedStandardCompare(b.name) == .orderedAscending
                    }
                ForEach(coaches) { c in
                    HStack(spacing: 10) {
                        CoachAvatar(coach: c, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(c.displayName(chinese: zh)).lineLimit(1)
                                if c.id == me { Text(tr("You", "你")).font(.caption2.weight(.bold)).foregroundStyle(Color.accentColor) }
                            }
                            Text(c.role.localizedName + (c.isActive ? "" : tr(" · Inactive", " · 停用"))).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tag(c.id)
                    .accessibilityIdentifier("staff.coach")
                }
            case .venues:
                ForEach(data.scoped.locations.filter { q.isEmpty || SearchText.matches($0.name, q) || SearchText.matches($0.address ?? "", q) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { v in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(v.name).lineLimit(1)
                        Text([v.address, tr(plural(v.courtCount, "court"), "\(v.courtCount) 个场地")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .opacity(v.isActive ? 1 : 0.5)
                    .tag(v.id)
                    .accessibilityIdentifier("staff.venue")
                }
            case .schools:
                ForEach(data.schools.filter { q.isEmpty || SearchText.matches($0.name, q) || SearchText.matches($0.chineseName ?? "", q) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { s in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(zh ? (s.chineseName ?? s.name) : s.name).lineLimit(1)
                        if let c = s.contactName, !c.isEmpty { Text(c).font(.caption).foregroundStyle(.secondary) }
                    }
                    .opacity(s.isActive ? 1 : 0.5)
                    .tag(s.id)
                    .accessibilityIdentifier("staff.school")
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if count(group) == 0 {
                ContentUnavailableView {
                    Label(tr("No \(group.title)", "还没有\(group.title)"), systemImage: group.icon)
                } actions: {
                    Button(tr("Add…", "添加…")) { adding = group }
                }
            }
        }
    }

    // MARK: - Card

    @ViewBuilder
    private var card: some View {
        if let id = selected {
            switch group {
            case .coaches:
                if let c = data.staffCoaches.first(where: { $0.id == id }) { CoachCard(coach: c, onDeleted: { selectedRaw = "" }).id(id) } else { none }
            case .venues:
                if let v = data.locations.first(where: { $0.id == id }) { VenueCard(venue: v, onDeleted: { selectedRaw = "" }).id(id) } else { none }
            case .schools:
                if let s = data.schools.first(where: { $0.id == id }) { SchoolCard(school: s, onDeleted: { selectedRaw = "" }).id(id) } else { none }
            }
        } else {
            none
        }
    }

    private var none: some View {
        ContentUnavailableView(tr("Choose from the List", "从列表中选择"), systemImage: group.icon)
    }
}

extension StaffCoach {
    func displayName(chinese zh: Bool) -> String {
        let cn = chineseName?.trimmingCharacters(in: .whitespaces) ?? ""
        return zh && !cn.isEmpty ? cn : name
    }
}

struct CoachAvatar: View {
    let coach: StaffCoach
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Circle().fill(Color.avatarColor(coach.avatarColor).opacity(0.9))
            if let data = coach.profileImageData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(coach.initials.isEmpty ? "?" : coach.initials).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - Cards

private struct CardShell<Content: View>: View {
    let title: String
    let edit: () -> Void
    let delete: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(24)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("Edit…", "编辑…"), action: edit)
                    Divider()
                    Button(tr("Delete…", "删除…"), role: .destructive, action: delete)
                } label: { Label(title, systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("staff.card.menu")
            }
        }
    }
}

private func fact(_ title: String, _ value: String?) -> some View {
    Group {
        if let value, !value.isEmpty {
            LabeledContent(title) { Text(value).textSelection(.enabled) }
        }
    }
}

struct CoachCard: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let coach: StaffCoach
    let onDeleted: () -> Void
    @State private var editing = false
    @State private var deleting = false
    @State private var formatChoice = 0

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let played = data.sessionsPlayed(byCoach: coach.id)
        let group = SquadStats.Group(lines: GameLedger.lines(sessions: played, now: Date()))
        let classes = data.programs.filter { $0.coachId == coach.id && $0.status != .archived }
        CardShell(title: tr("Coach", "教练"), edit: { editing = true }, delete: { deleting = true }) {
            HStack(spacing: 16) {
                CoachAvatar(coach: coach, size: 80)
                VStack(alignment: .leading, spacing: 4) {
                    Text(coach.displayName(chinese: zh)).font(.mac(.largeTitle)).textSelection(.enabled)
                    if let cn = coach.chineseName, !cn.isEmpty, cn != coach.name {
                        Text(zh ? coach.name : cn).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        tag(coach.role.localizedName, coach.role.color)
                        if let pos = coach.playerPosition { tag(pos.short, .secondary) }
                        if data.isMe(coach) { tag(tr("You", "你"), .accentColor) }
                        if !coach.isActive { tag(tr("Inactive", "停用"), .gray) }
                    }
                }
            }
            .accessibilityIdentifier("coach.header")
            if !group.formats(of: coach.id).isEmpty {
                Form {
                    CoachGameStatsSections(person: coach.asGuestPlayer(dataManager: data), group: group, choice: $formatChoice) { size in
                        CoachAvatar(coach: coach, size: size)
                    }
                }
                    .formStyle(.grouped)
                    .scrollDisabled(true)
                    .frame(minHeight: 380)
            }
            section(tr("On the Floor", "场上")) {
                fact(tr("Position", "位置"), coach.playerPosition?.name)
                if !coach.playerTendencies.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(coach.playerTendencies) { t in
                            Label(t.label, systemImage: t.icon).font(.caption.weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(t.tint.opacity(0.15), in: Capsule()).foregroundStyle(t.tint)
                        }
                    }
                }
                if let last = played.last(where: { $0.startTime <= Date() }) {
                    fact(tr("Last played", "上次打球"), last.startTime.formatted(date: .abbreviated, time: .omitted))
                }
                if coach.playerPosition == nil && coach.playerTendencies.isEmpty && played.isEmpty {
                    Text(tr("Add a position and tendencies to put them in a scrimmage.", "添加位置和特点，以便安排进对抗赛。")).foregroundStyle(.secondary)
                }
            }
            CoachTeamsSection(coachId: coach.id)
            section(tr("Coaching", "执教")) {
                if classes.isEmpty {
                    Text(tr("No classes assigned", "没有分配训练班")).foregroundStyle(.secondary)
                }
                ForEach(classes) { p in
                    LabeledContent(p.name) { Text(tr(plural(p.enrolledStudentIds.count, "athlete"), "\(p.enrolledStudentIds.count) 名学员")) }
                }
                fact(tr("Age groups", "年龄段"), coach.ageGroups.map(\.rawValue).joined(separator: ", "))
                fact(tr("Specialties", "专长"), coach.coachingSpecializations.joined(separator: ", "))
            }
            section(tr("Contact", "联系方式")) {
                if let phone = coach.phone, !phone.isEmpty, let url = URL(string: "tel:" + phone.filter { !$0.isWhitespace }) {
                    LabeledContent(tr("Phone", "电话")) { Link(phone, destination: url) }
                }
                if let email = coach.email, !email.isEmpty, let url = URL(string: "mailto:" + email) {
                    LabeledContent(tr("Email", "邮箱")) { Link(email, destination: url) }
                }
                fact(tr("Access", "权限"), coach.accessLevel.localizedName)
            }
            if let notes = coach.notes, !notes.isEmpty {
                section(tr("Notes", "备注")) { Text(notes).textSelection(.enabled) }
            }
        }
        .sheet(isPresented: $editing) { CoachForm(coach: coach) { _ in } }
        .confirmationDialog(tr("Delete this coach?", "删除这位教练？"), isPresented: $deleting, titleVisibility: .visible) {
            Button(tr("Delete Coach", "删除教练"), role: .destructive) {
                let before = coach
                data.deleteStaffCoach(coach)
                undoManager?.registerUndo(withTarget: data) { dm in dm.addStaffCoach(before) }
                undoManager?.setActionName(tr("Delete Coach", "删除教练"))
                onDeleted()
            }
        } message: {
            Text(tr("They leave every device. Their classes keep their sessions.", "将从所有设备删除。其训练班保留课程。"))
        }
    }

    private func tag(_ text: String, _ tint: Color) -> some View {
        Text(text).font(.caption.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 2)
            .background(tint.opacity(0.15), in: Capsule()).foregroundStyle(tint)
    }
}

private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title).font(.mac(.title3))
        VStack(alignment: .leading, spacing: 6) { content() }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct VenueCard: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let venue: Location
    let onDeleted: () -> Void
    @State private var editing = false
    @State private var deleting = false
    @State private var position: MapCameraPosition = .automatic
    @State private var coordinate: CLLocationCoordinate2D?

    var body: some View {
        CardShell(title: tr("Venue", "场馆"), edit: { editing = true }, delete: { deleting = true }) {
            Text(venue.name).font(.mac(.largeTitle)).textSelection(.enabled)
            Group {
                if let coordinate {
                    Map(position: $position) { Marker(venue.name, coordinate: coordinate) }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08))
                        Text(venue.address?.isEmpty == false ? tr("Finding the address…", "正在查找地址…") : tr("No address added", "没有地址"))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            section(tr("Details", "详情")) {
                fact(tr("Address", "地址"), venue.address)
                fact(tr("City", "城市"), venue.city)
                fact(tr("Courts", "场地数"), "\(venue.courtCount)")
                fact(tr("Type", "类型"), venue.courtType.rawValue)
                fact(tr("Capacity", "容量"), venue.maxCapacity.map(String.init))
                fact(tr("Phone", "电话"), venue.contactPhone)
                fact(tr("Amenities", "设施"), venue.amenities.joined(separator: ", "))
                fact(tr("Notes", "备注"), venue.notes)
                if !venue.isActive { Text(tr("Inactive", "停用")).foregroundStyle(.secondary) }
            }
        }
        .task(id: venue.address) { await locate() }
        .sheet(isPresented: $editing) { VenueForm(venue: venue) { _ in } }
        .confirmationDialog(tr("Delete this venue?", "删除这个场馆？"), isPresented: $deleting, titleVisibility: .visible) {
            Button(tr("Delete Venue", "删除场馆"), role: .destructive) {
                let before = venue
                data.deleteLocation(venue)
                undoManager?.registerUndo(withTarget: data) { dm in dm.addLocation(before) }
                undoManager?.setActionName(tr("Delete Venue", "删除场馆"))
                onDeleted()
            }
        }
    }

    private func locate() async {
        if let lat = venue.latitude, let lon = venue.longitude {
            set(CLLocationCoordinate2D(latitude: lat, longitude: lon)); return
        }
        guard let address = venue.address, !address.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = [address, venue.city].compactMap { $0 }.joined(separator: ", ")
        if let item = try? await MKLocalSearch(request: request).start().mapItems.first {
            set(item.location.coordinate)
        }
    }

    private func set(_ c: CLLocationCoordinate2D) {
        coordinate = c
        position = .region(MKCoordinateRegion(center: c, latitudinalMeters: 600, longitudinalMeters: 600))
    }
}

struct SchoolCard: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    let school: School
    let onDeleted: () -> Void
    @State private var editing = false
    @State private var deleting = false

    var body: some View {
        CardShell(title: tr("School", "学校"), edit: { editing = true }, delete: { deleting = true }) {
            Text(school.name).font(.mac(.largeTitle)).textSelection(.enabled)
            if let cn = school.chineseName, !cn.isEmpty { Text(cn).foregroundStyle(.secondary) }
            section(tr("Details", "详情")) {
                fact(tr("Contact", "联系人"), school.contactName)
                fact(tr("Phone", "电话"), school.contactPhone)
                fact(tr("Email", "邮箱"), school.contactEmail)
                fact(tr("Address", "地址"), school.address)
                fact(tr("Notes", "备注"), school.notes)
                if !school.isActive { Text(tr("Inactive", "停用")).foregroundStyle(.secondary) }
            }
        }
        .sheet(isPresented: $editing) { SchoolForm(school: school) { _ in } }
        .confirmationDialog(tr("Delete this school?", "删除这所学校？"), isPresented: $deleting, titleVisibility: .visible) {
            Button(tr("Delete School", "删除学校"), role: .destructive) {
                let before = school
                data.deleteSchool(school)
                undoManager?.registerUndo(withTarget: data) { dm in dm.addSchool(before) }
                undoManager?.setActionName(tr("Delete School", "删除学校"))
                onDeleted()
            }
        }
    }
}
