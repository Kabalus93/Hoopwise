import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// THE FORMS of Staff & Venues: a coach (photo, names, contact, role, access,
// active, on the floor — position and tendencies —, age groups, specialties,
// classes with Reassign, notes), a venue, a school. Each edits a draft of the
// stored record and saves it on Save, undoable.

struct CoachForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let coach: StaffCoach?
    let saved: (UUID) -> Void
    @State private var draft: StaffCoach
    @State private var picked: PhotosPickerItem?
    @State private var newSpecialty = ""

    init(coach: StaffCoach?, saved: @escaping (UUID) -> Void) {
        self.coach = coach
        self.saved = saved
        _draft = State(initialValue: coach ?? StaffCoach(name: ""))
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CoachAvatar(coach: draft, size: 64)
                        VStack(alignment: .leading) {
                            PhotosPicker(tr("Choose a Photo…", "选择照片…"), selection: $picked, matching: .images)
                            if draft.profileImageData != nil {
                                Button(tr("Remove Photo", "移除照片")) { draft.profileImageData = nil }
                            }
                        }
                        .controlSize(.small)
                    }
                    TextField(tr("English name", "英文名"), text: $draft.name).accessibilityIdentifier("coach.form.name")
                    TextField(tr("Chinese name", "中文名"), text: Binding(get: { draft.chineseName ?? "" }, set: { draft.chineseName = $0.isEmpty ? nil : $0 }))
                    TextField(tr("Phone", "电话"), text: Binding(get: { draft.phone ?? "" }, set: { draft.phone = $0.isEmpty ? nil : $0 }))
                    TextField(tr("Email", "邮箱"), text: Binding(get: { draft.email ?? "" }, set: { draft.email = $0.isEmpty ? nil : $0 }))
                }
                Section {
                    Picker(tr("Role", "角色"), selection: $draft.role) {
                        ForEach(CoachRole.allCases, id: \.self) { Text($0.localizedName).tag($0) }
                    }
                    Picker(tr("Access", "权限"), selection: $draft.accessLevel) {
                        ForEach(AccessLevel.allCases, id: \.self) { Text($0.localizedName).tag($0) }
                    }
                    Toggle(tr("Active", "在职"), isOn: $draft.isActive)
                } footer: {
                    Text(draft.accessLevel.localizedDescription).font(.caption).foregroundStyle(.secondary)
                }
                Section(tr("On the Floor", "场上")) {
                    Picker(tr("Position", "位置"), selection: Binding(get: { draft.playerPosition }, set: { draft.playerPosition = $0 })) {
                        Text(tr("None", "无")).tag(PlayerPosition?.none)
                        ForEach(PlayerPosition.allCases) { Text($0.short).tag(PlayerPosition?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("coach.form.position")
                    FlowChips(PlayerTendency.allCases.map(\.rawValue), selected: Set(draft.playerTendencies.map(\.rawValue))) { raw in
                        guard let t = PlayerTendency(rawValue: raw) else { return }
                        var list = draft.playerTendencies
                        if let i = list.firstIndex(of: t) { list.remove(at: i) } else { list.append(t) }
                        draft.playerTendencies = list
                    } label: { PlayerTendency(rawValue: $0)?.label ?? $0 }
                }
                Section(tr("Coaching", "执教")) {
                    FlowChips(AgeGroup.allCases.map(\.rawValue), selected: Set(draft.ageGroups.map(\.rawValue))) { raw in
                        guard let a = AgeGroup(rawValue: raw) else { return }
                        if let i = draft.ageGroups.firstIndex(of: a) { draft.ageGroups.remove(at: i) } else { draft.ageGroups.append(a) }
                    } label: { $0 }
                    ForEach(draft.coachingSpecializations, id: \.self) { s in
                        HStack {
                            Text(s)
                            Spacer()
                            Button { draft.coachingSpecializations = draft.coachingSpecializations.filter { $0 != s } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                        }
                    }
                    HStack {
                        TextField(tr("Add a specialty", "添加专长"), text: $newSpecialty).onSubmit(addSpecialty)
                        Button(tr("Add", "添加"), action: addSpecialty).disabled(newSpecialty.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if let coach {
                    let classes = data.programs.filter { $0.coachId == coach.id && $0.status != .archived }
                    if !classes.isEmpty {
                        Section(tr("Classes", "训练班")) {
                            ForEach(classes) { p in
                                HStack {
                                    Text(p.name)
                                    Spacer()
                                    Menu(tr("Reassign…", "重新分配…")) {
                                        ForEach(data.scoped.staffCoaches.filter { $0.id != coach.id && $0.isActive }) { other in
                                            Button(other.displayName(chinese: zh)) { reassign(p, to: other.id) }
                                        }
                                    }
                                    .fixedSize()
                                }
                            }
                        }
                    }
                }
                Section(tr("Notes", "备注")) {
                    TextField("", text: Binding(get: { draft.notes ?? "" }, set: { draft.notes = $0.isEmpty ? nil : $0 }), axis: .vertical)
                        .labelsHidden().lineLimit(2...6)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(coach == nil ? tr("Add", "添加") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("coach.form.save")
            }
            .padding(14)
        }
        .frame(width: 560, height: 720)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self), let image = NSImage(data: raw),
                   let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                   let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) {
                    draft.profileImageData = jpeg
                }
            }
        }
    }

    private func addSpecialty() {
        let s = newSpecialty.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !draft.coachingSpecializations.contains(s) else { return }
        draft.coachingSpecializations = draft.coachingSpecializations + [s]
        newSpecialty = ""
    }

    private func reassign(_ program: Program, to coachId: UUID) {
        let before = program
        var updated = program
        updated.coachId = coachId
        data.updateProgram(updated)
        undoManager?.registerUndo(withTarget: data) { dm in dm.updateProgram(before) }
        undoManager?.setActionName(tr("Reassign Class", "重新分配训练班"))
    }

    private func save() {
        var made = draft
        made.name = made.name.trimmingCharacters(in: .whitespaces)
        made.updatedAt = Date()
        if made.hireDate == nil { made.hireDate = Date() }
        if let coach {
            let before = data.staffCoaches.first { $0.id == coach.id } ?? coach
            let mine = data.isMe(made)
            data.updateStaffCoach(made)
            if mine { data.copyMyStaffRowToProfile(made) }
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateStaffCoach(before) }
            undoManager?.setActionName(tr("Edit Coach", "编辑教练"))
        } else {
            made.organizationId = SwiftDataManager.storedOrganization(data.organizationForNewRecords)
            data.addStaffCoach(made)
            let id = made.id
            undoManager?.registerUndo(withTarget: data) { dm in
                if let c = dm.staffCoaches.first(where: { $0.id == id }) { dm.deleteStaffCoach(c) }
            }
            undoManager?.setActionName(tr("Add Coach", "添加教练"))
        }
        saved(made.id)
        dismiss()
    }
}

struct VenueForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let venue: Location?
    let saved: (UUID) -> Void
    @State private var draft: Location
    @State private var newAmenity = ""

    init(venue: Location?, saved: @escaping (UUID) -> Void) {
        self.venue = venue
        self.saved = saved
        _draft = State(initialValue: venue ?? Location(name: ""))
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $draft.name).accessibilityIdentifier("venue.form.name")
                    TextField(tr("Address", "地址"), text: Binding(get: { draft.address ?? "" }, set: { draft.address = $0.isEmpty ? nil : $0; draft.latitude = nil; draft.longitude = nil }))
                    TextField(tr("City", "城市"), text: Binding(get: { draft.city ?? "" }, set: { draft.city = $0.isEmpty ? nil : $0 }))
                }
                Section {
                    Stepper(tr("\(draft.courtCount) courts", "\(draft.courtCount) 个场地"), value: $draft.courtCount, in: 1...10)
                    Picker(tr("Court type", "场地类型"), selection: $draft.courtType) {
                        ForEach(CourtType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField(tr("Max capacity", "最大容量"), value: Binding(get: { draft.maxCapacity }, set: { draft.maxCapacity = $0 }), format: .number)
                    TextField(tr("Contact phone", "联系电话"), text: Binding(get: { draft.contactPhone ?? "" }, set: { draft.contactPhone = $0.isEmpty ? nil : $0 }))
                    Toggle(tr("Active", "在用"), isOn: $draft.isActive)
                }
                Section(tr("Amenities", "设施")) {
                    ForEach(draft.amenities, id: \.self) { a in
                        HStack {
                            Text(a)
                            Spacer()
                            Button { draft.amenities.removeAll { $0 == a } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                        }
                    }
                    HStack {
                        TextField(tr("Add an amenity", "添加设施"), text: $newAmenity).onSubmit(addAmenity)
                        Button(tr("Add", "添加"), action: addAmenity).disabled(newAmenity.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section(tr("Notes", "备注")) {
                    TextField("", text: Binding(get: { draft.notes ?? "" }, set: { draft.notes = $0.isEmpty ? nil : $0 }), axis: .vertical)
                        .labelsHidden().lineLimit(2...5)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(venue == nil ? tr("Add", "添加") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("venue.form.save")
            }
            .padding(14)
        }
        .frame(width: 520, height: 620)
    }

    private func addAmenity() {
        let a = newAmenity.trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, !draft.amenities.contains(a) else { return }
        draft.amenities.append(a)
        newAmenity = ""
    }

    private func save() {
        var made = draft
        made.name = made.name.trimmingCharacters(in: .whitespaces)
        if let venue {
            let before = data.locations.first { $0.id == venue.id } ?? venue
            data.updateLocation(made)
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateLocation(before) }
            undoManager?.setActionName(tr("Edit Venue", "编辑场馆"))
        } else {
            made.organizationId = SwiftDataManager.storedOrganization(data.organizationForNewRecords)
            data.addLocation(made)
            let id = made.id
            undoManager?.registerUndo(withTarget: data) { dm in
                if let l = dm.locations.first(where: { $0.id == id }) { dm.deleteLocation(l) }
            }
            undoManager?.setActionName(tr("Add Venue", "添加场馆"))
        }
        saved(made.id)
        dismiss()
    }
}

struct SchoolForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let school: School?
    let saved: (UUID) -> Void
    @State private var draft: School

    init(school: School?, saved: @escaping (UUID) -> Void) {
        self.school = school
        self.saved = saved
        _draft = State(initialValue: school ?? School(name: ""))
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField(tr("Name", "名称"), text: $draft.name).accessibilityIdentifier("school.form.name")
                TextField(tr("Chinese name", "中文名"), text: Binding(get: { draft.chineseName ?? "" }, set: { draft.chineseName = $0.isEmpty ? nil : $0 }))
                TextField(tr("Contact name", "联系人"), text: Binding(get: { draft.contactName ?? "" }, set: { draft.contactName = $0.isEmpty ? nil : $0 }))
                TextField(tr("Phone", "电话"), text: Binding(get: { draft.contactPhone ?? "" }, set: { draft.contactPhone = $0.isEmpty ? nil : $0 }))
                TextField(tr("Email", "邮箱"), text: Binding(get: { draft.contactEmail ?? "" }, set: { draft.contactEmail = $0.isEmpty ? nil : $0 }))
                TextField(tr("Address", "地址"), text: Binding(get: { draft.address ?? "" }, set: { draft.address = $0.isEmpty ? nil : $0 }))
                TextField(tr("Notes", "备注"), text: Binding(get: { draft.notes ?? "" }, set: { draft.notes = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(2...5)
                Toggle(tr("Active", "在用"), isOn: $draft.isActive)
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(school == nil ? tr("Add", "添加") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("school.form.save")
            }
            .padding(14)
        }
        .frame(width: 480, height: 460)
    }

    private func save() {
        var made = draft
        made.name = made.name.trimmingCharacters(in: .whitespaces)
        made.updatedAt = Date()
        if let school {
            let before = data.schools.first { $0.id == school.id } ?? school
            data.updateSchool(made)
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateSchool(before) }
            undoManager?.setActionName(tr("Edit School", "编辑学校"))
        } else {
            data.addSchool(made)
            let id = made.id
            undoManager?.registerUndo(withTarget: data) { dm in
                if let s = dm.schools.first(where: { $0.id == id }) { dm.deleteSchool(s) }
            }
            undoManager?.setActionName(tr("Add School", "添加学校"))
        }
        saved(made.id)
        dismiss()
    }
}
