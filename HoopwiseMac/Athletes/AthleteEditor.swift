import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

// EDIT ATHLETE (LEDGER EDA-*; SPEC.md §4.5): the card's own fields, editable in
// place with ⌘L — photo, names, school grade, guardians, health, notes, the
// export switch — committed by Done as ONE undo step, Esc cancels. New Athlete
// (⇧⌘N) uses the same fields in a sheet. The same rules as the iPhone's form
// (AthleteNaming, Player.setSecondGuardianAndHealth, Student.setSchoolGrade).

/// The fields being edited, taken from the stored athlete.
struct AthleteDraft: Equatable {
    /// A NEW athlete's organization (two organizations only; nil = the one shown).
    var organization: UUID?
    var name = ""
    var chineseName = ""
    var grade: SchoolGrade?
    var photo: Data?
    var parentName = ""
    var relationship = "Parent"
    var parentPhone = ""
    var parentEmail = ""
    var parentWechat = ""
    var parent2Name = ""
    var parent2Phone = ""
    var medical = ""
    var coachNotes = ""
    var excludeFromExport = false
    /// The athlete's id (a new athlete's id is chosen now), so the automatic
    /// drawn face is the one they will have.
    var id = UUID()
    /// The coach's chosen drawn face (nil = the automatic one) and where it
    /// stands in for the photo (LEDGER EDA-005).
    var drawnFace: DrawnFace?
    var facePlaces: Set<DrawnFacePlace> = []

    init() {}

    @MainActor
    init(student: Student, player: Player?, excluded: Bool) {
        name = student.name
        chineseName = student.chineseName ?? ""
        grade = student.schoolGrade
        photo = student.profileImageData
        if let p = player {
            parentName = p.parentInfo.name
            relationship = p.parentInfo.relationship.isEmpty ? "Parent" : p.parentInfo.relationship
            parentPhone = p.parentInfo.phone
            parentEmail = p.parentInfo.email ?? ""
            parentWechat = p.parentInfo.wechatId ?? ""
            parent2Name = p.secondaryParentInfo?.name ?? ""
            parent2Phone = p.secondaryParentInfo?.phone ?? ""
            medical = p.medicalNotes ?? ""
            coachNotes = p.coachNotes ?? ""
        }
        excludeFromExport = excluded
        id = student.id
        drawnFace = student.mediaAssets.drawnFace
        facePlaces = student.drawnFacePlaces
    }

    /// The face the athlete shows: the chosen one, else the automatic one.
    var shownFace: DrawnFace { drawnFace ?? DrawnFace.automatic(seed: id) }

    /// A name or a Chinese name is enough (the Chinese name alone becomes pinyin).
    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty || !chineseName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    static let relationships = ["Parent", "Guardian", "Mother", "Father", "Other"]

    static func relationshipTitle(_ raw: String) -> String {
        switch raw {
        case "Parent": tr("Parent", "家长")
        case "Guardian": tr("Guardian", "监护人")
        case "Mother": tr("Mother", "母亲")
        case "Father": tr("Father", "父亲")
        case "Other": tr("Other", "其他")
        default: raw
        }
    }

    /// The guardian fields onto a player (the iPhone's rule: written when any
    /// is filled, else left as stored).
    func apply(to player: inout Player) {
        if !parentName.isEmpty || !parentPhone.isEmpty || !parentEmail.isEmpty || !parentWechat.isEmpty {
            player.parentInfo = ParentInfo(name: parentName.trimmingCharacters(in: .whitespaces),
                                           relationship: relationship,
                                           phone: parentPhone.trimmingCharacters(in: .whitespaces),
                                           email: parentEmail.isEmpty ? nil : parentEmail.trimmingCharacters(in: .whitespaces),
                                           wechatId: parentWechat.isEmpty ? nil : parentWechat.trimmingCharacters(in: .whitespaces))
        }
        player.setSecondGuardianAndHealth(name: parent2Name, phone: parent2Phone, medical: medical)
        let notes = coachNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        player.coachNotes = notes.isEmpty ? nil : notes
    }
}

extension DataManager {
    /// Saves an edited athlete (student + player + export switch) as one undo step.
    @MainActor
    func saveAthlete(_ draft: AthleteDraft, studentId: UUID, undoManager: UndoManager?) {
        guard let stored = students.first(where: { $0.id == studentId }) else { return }
        let oldPlayer = player(for: studentId)
        let oldExcluded = isExcludedFromExport(studentId: studentId)

        var student = stored
        student.name = draft.name.trimmingCharacters(in: .whitespaces)
        if student.name.isEmpty { student.name = AthleteNaming.finalName(name: "", chineseName: draft.chineseName) }
        let zh = draft.chineseName.trimmingCharacters(in: .whitespaces)
        student.chineseName = zh.isEmpty ? nil : zh
        if draft.grade != stored.schoolGrade { student.setSchoolGrade(draft.grade) }
        if draft.photo != stored.profileImageData {
            student.profileImageData = draft.photo
            student.thumbnailImageData = draft.photo.flatMap { makeProfileThumbnailData(from: $0) }
        }
        student.updatedAt = Date()
        updateStudent(student)

        if var p = oldPlayer {
            draft.apply(to: &p)
            p.updatedAt = Date()
            if p != oldPlayer { updatePlayer(p) }
        } else {
            var p = Player(id: UUID(), studentId: studentId)
            draft.apply(to: &p)
            if p.parentInfo.name != "" || p.parentInfo.phone != "" || p.secondaryParentInfo != nil
                || p.medicalNotes != nil || p.coachNotes != nil { addPlayer(p) }
        }
        if draft.excludeFromExport != oldExcluded { setExcludedFromExport(studentId: studentId, draft.excludeFromExport) }
        // The drawn face has writers of its own (a whole-athlete save keeps it).
        let oldFace = stored.mediaAssets.drawnFace, oldPlaces = stored.drawnFacePlaces
        if draft.drawnFace?.forChild != oldFace { setDrawnFace(studentId: studentId, draft.drawnFace) }
        if draft.facePlaces != oldPlaces { setDrawnFacePlaces(studentId: studentId, draft.facePlaces) }

        undoManager?.registerUndo(withTarget: self) { dm in
            dm.updateStudent(stored)
            dm.setDrawnFace(studentId: studentId, oldFace)
            dm.setDrawnFacePlaces(studentId: studentId, oldPlaces)
            if let oldPlayer { dm.updatePlayer(oldPlayer) }
            if dm.isExcludedFromExport(studentId: studentId) != oldExcluded {
                dm.setExcludedFromExport(studentId: studentId, oldExcluded)
            }
        }
        undoManager?.setActionName(tr("Edit Athlete", "编辑学员"))
    }

    /// Creates an athlete from a draft (New Athlete); ⌘Z deletes it again.
    @MainActor
    @discardableResult
    func createAthlete(_ draft: AthleteDraft, undoManager: UndoManager?) -> UUID {
        var student = Student(id: draft.id, name: "", avatarColor: AvatarColor.allCases.randomElement() ?? .blue)
        student.name = AthleteNaming.finalName(name: draft.name, chineseName: draft.chineseName)
        let zh = draft.chineseName.trimmingCharacters(in: .whitespaces)
        student.chineseName = zh.isEmpty ? nil : zh
        student.setSchoolGrade(draft.grade)
        student.createdByCoachId = loggedInCoachId
        student.organizationId = SwiftDataManager.storedOrganization(draft.organization ?? organizationForNewRecords)
        if let photo = draft.photo {
            student.profileImageData = photo
            student.thumbnailImageData = makeProfileThumbnailData(from: photo)
        }
        var player = Player(id: UUID(), studentId: student.id)
        draft.apply(to: &player)
        addStudent(student, player: player)
        if draft.excludeFromExport { setExcludedFromExport(studentId: student.id, true) }
        if let face = draft.drawnFace { setDrawnFace(studentId: student.id, face) }
        if !draft.facePlaces.isEmpty { setDrawnFacePlaces(studentId: student.id, draft.facePlaces) }
        let made = student
        undoManager?.registerUndo(withTarget: self) { dm in
            if let current = dm.students.first(where: { $0.id == made.id }) { dm.deleteStudent(current) }
        }
        undoManager?.setActionName(tr("New Athlete", "新建学员"))
        return student.id
    }
}

/// A photo from a file or Photos, ready to store: upright, at most 1200 px,
/// its background taken out on this Mac when Remove Photo Backgrounds is on
/// (Vision); HEIC with transparency for a cut-out, JPEG otherwise.
enum AthletePhotoImport {
    nonisolated static func prepare(_ data: Data, cutOut: Bool) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1200,
              ] as CFDictionary) else { return nil }
        if cutOut, !ProfilePhotoEncoding.isTransparent(image),
           let cut = ProfileBackgroundRemoval.cutOut(image),
           let clear = ProfileBackgroundRemoval.transparent(cut) {
            return ProfilePhotoEncoding.data(for: clear)
        }
        return ProfilePhotoEncoding.data(for: image)
    }

    /// Takes the background out of a photo already stored.
    nonisolated static func removeBackground(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let cut = ProfileBackgroundRemoval.cutOut(image),
              let clear = ProfileBackgroundRemoval.transparent(cut) else { return nil }
        return ProfilePhotoEncoding.data(for: clear)
    }
}

/// The editable fields, as a grouped form (in the card and in New Athlete).
struct AthleteFields: View {
    @Binding var draft: AthleteDraft
    var program: UUID? = nil
    @State private var importing = false
    @State private var photoItem: PhotosPickerItem?
    @State private var working = false
    @State private var photoFailed = false
    @State private var buildingFace = false
    @State private var showingPlaces = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    photoView
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Button(tr("Choose File…", "选择文件…")) { importing = true }
                            PhotosPicker(tr("Photos…", "照片…"), selection: $photoItem, matching: .images)
                            if draft.photo != nil {
                                Menu(tr("More", "更多")) {
                                    Button(tr("Remove Background", "去除背景")) { removeBackground() }
                                        .disabled(draft.photo.map(ProfilePhotoEncoding.isTransparent(data:)) ?? true)
                                    Button(tr("Remove Photo", "移除照片"), role: .destructive) { draft.photo = nil }
                                }
                                .fixedSize()
                            }
                        }
                        .disabled(working)
                        Text(ProfileBackgroundRemoval.isEnabled
                             ? tr("The background is taken out on this Mac.", "背景会在这台 Mac 上去除。")
                             : tr("Photos keep their background (Settings ▸ General).", "照片保留背景（设置 ▸ 通用）。"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                drawnFaceRow
                TextField(tr("Name", "姓名"), text: $draft.name, prompt: Text(tr("Pinyin or English", "拼音或英文名")))
                    .accessibilityIdentifier("athleteEdit.name")
                TextField(tr("Chinese Name", "中文名"), text: $draft.chineseName, prompt: Text(tr("Optional", "可不填")))
                    .accessibilityIdentifier("athleteEdit.chineseName")
                Picker(tr("School Grade", "年级"), selection: $draft.grade) {
                    Text(tr("None", "无")).tag(SchoolGrade?.none)
                    Section(tr("Kindergarten", "幼儿园")) { ForEach(SchoolGrade.kindergartenGrades, id: \.self) { Text($0.displayName).tag(Optional($0)) } }
                    Section(tr("Primary School", "小学")) { ForEach(SchoolGrade.primaryGrades, id: \.self) { Text($0.displayName).tag(Optional($0)) } }
                    Section(tr("Secondary School", "中学")) { ForEach(SchoolGrade.highschoolGrades, id: \.self) { Text($0.displayName).tag(Optional($0)) } }
                }
                .accessibilityIdentifier("athleteEdit.grade")
            } footer: {
                if draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !draft.chineseName.isEmpty {
                    Text(tr("The name will be the Chinese name's pinyin.", "姓名会使用中文名的拼音。")).font(.caption)
                }
            }

            Section(tr("Parent / Guardian", "家长 / 监护人")) {
                TextField(tr("Name", "姓名"), text: $draft.parentName)
                Picker(tr("Relationship", "关系"), selection: $draft.relationship) {
                    ForEach(AthleteDraft.relationships, id: \.self) { Text(AthleteDraft.relationshipTitle($0)).tag($0) }
                    if !AthleteDraft.relationships.contains(draft.relationship) { Text(draft.relationship).tag(draft.relationship) }
                }
                TextField(tr("Phone", "电话"), text: $draft.parentPhone)
                TextField(tr("Email", "邮箱"), text: $draft.parentEmail)
                TextField(tr("WeChat", "微信"), text: $draft.parentWechat)
            }
            Section(tr("Second Guardian", "第二监护人")) {
                TextField(tr("Name", "姓名"), text: $draft.parent2Name).accessibilityIdentifier("athleteEdit.parent2.name")
                TextField(tr("Phone", "电话"), text: $draft.parent2Phone)
            }
            Section {
                TextField(tr("Medical note", "健康提示"), text: $draft.medical, prompt: Text(tr("Allergies, conditions, what to do", "过敏、身体状况、应对方法")), axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("athleteEdit.medical")
            } header: {
                Text(tr("Health and Safety", "健康与安全"))
            } footer: {
                Text(tr("Shown in red on the roster and the card — never on anything shared.", "会以红色显示在名单和学员卡上——不会出现在任何分享内容里。")).font(.caption)
            }
            Section(tr("Coach's Notes", "教练笔记")) {
                TextField(tr("Notes", "笔记"), text: $draft.coachNotes, axis: .vertical).lineLimit(2...6)
            }
            Section {
                Toggle(tr("Leave out of organization exports", "不包含在机构导出中"), isOn: $draft.excludeFromExport)
            } footer: {
                Text(tr("A private athlete stays on this Mac's exports of the whole organization.", "私密学员不会出现在整个机构的导出文件中。")).font(.caption)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            let bytes = try? Data(contentsOf: url)
            if access { url.stopAccessingSecurityScopedResource() }
            if let bytes { load(bytes) }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let bytes = try? await item.loadTransferable(type: Data.self) { load(bytes) }
                photoItem = nil
            }
        }
        .alert(tr("That picture could not be used", "无法使用这张图片"), isPresented: $photoFailed) {
            Button(tr("OK", "好")) {}
        }
        .sheet(isPresented: $buildingFace) {
            DrawnFaceBuilderMac(chosen: draft.drawnFace, automatic: DrawnFace.automatic(seed: draft.id),
                                background: Color(hex: backdropHex)) { draft.drawnFace = $0 }
        }
        #if DEBUG
        // HOOPWISE_MAC_FACE=builder|places opens the face builder or the places (screenshots).
        .task {
            switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_FACE"] {
            case "builder": try? await Task.sleep(for: .seconds(1)); buildingFace = true
            case "places": try? await Task.sleep(for: .seconds(1)); showingPlaces = true
            default: break
            }
        }
        #endif
    }

    @EnvironmentObject private var data: DataManager

    private var backdropHex: String { data.photoBackdropHex(for: draft.id, program: program) }

    /// The drawn face (for an athlete without permission to publish their
    /// photo): the face, Edit…, and where it stands in for the photo.
    private var drawnFaceRow: some View {
        LabeledContent {
            HStack(spacing: 10) {
                DrawnFaceView(face: draft.shownFace, background: Color(hex: backdropHex))
                    .frame(width: 34, height: 34).clipShape(Circle())
                    .accessibilityIdentifier("editStudent.drawnFace.preview")
                Button(tr("Edit Face…", "编辑头像…")) { buildingFace = true }
                    .accessibilityIdentifier("editStudent.drawnFace")
                Button(placesSummary) { showingPlaces = true }
                    .help(tr("Where the drawn face stands in for the photo", "在哪些地方用绘制头像代替照片"))
                    .accessibilityIdentifier("editStudent.facePlaces")
                    .popover(isPresented: $showingPlaces, arrowEdge: .bottom) {
                        DrawnFacePlacesPopover(places: $draft.facePlaces)
                    }
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("Drawn face", "绘制头像"))
                Text(draft.drawnFace == nil ? tr("Automatic", "自动") : tr("Chosen by you", "你选的"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// "Use instead of the photo · Nowhere / Everywhere / Shared cards, Reports".
    private var placesSummary: String {
        let places = draft.facePlaces
        let words: String
        if places.isEmpty { words = tr("Nowhere", "都不用") }
        else if places.count == DrawnFacePlace.allCases.count { words = tr("Everywhere", "全部") }
        else { words = DrawnFacePlace.allCases.filter(places.contains).map { DrawnFacePlacesPopover.short($0) }.joined(separator: ", ") }
        return tr("Use instead of the photo: ", "代替照片：") + words
    }

    private var photoView: some View {
        ZStack {
            Circle().fill(Color.secondary.opacity(0.15))
            if let data = draft.photo, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle").font(.system(size: 34)).foregroundStyle(.secondary)
            }
            if working { ProgressView().controlSize(.small) }
        }
        .frame(width: 72, height: 72)
        .clipShape(Circle())
        .dropDestination(for: Data.self) { items, _ in
            guard let first = items.first else { return false }
            load(first)
            return true
        }
        .accessibilityLabel(tr("Photo", "照片"))
    }

    private func load(_ bytes: Data) {
        working = true
        let cut = ProfileBackgroundRemoval.isEnabled
        Task.detached {
            let prepared = AthletePhotoImport.prepare(bytes, cutOut: cut)
            await MainActor.run {
                working = false
                if let prepared { draft.photo = prepared } else { photoFailed = true }
            }
        }
    }

    private func removeBackground() {
        guard let bytes = draft.photo else { return }
        working = true
        Task.detached {
            let cut = AthletePhotoImport.removeBackground(bytes)
            await MainActor.run {
                working = false
                if let cut { draft.photo = cut } else { photoFailed = true }
            }
        }
    }
}

/// File ▸ New Athlete (⇧⌘N): the same fields in a sheet.
struct NewAthleteSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    var onCreated: (UUID) -> Void = { _ in }
    @State private var draft = AthleteDraft()

    var body: some View {
        VStack(spacing: 0) {
            AthleteFields(draft: $draft)
            Divider()
            HStack {
                Text(tr("Classes and contracts are added from the card.", "训练班和合同在学员卡上添加。"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                MacOrganizationPicker(organization: $draft.organization).fixedSize()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Add Athlete", "添加学员")) {
                    let id = data.createAthlete(draft, undoManager: undoManager)
                    onCreated(id)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave || !MacOrganizationPicker.isChosen(draft.organization))
            }
            .padding(14)
        }
        .frame(width: 520, height: 640)
        .onAppear { if draft.organization == nil { draft.organization = data.organizationForNewRecords } }
    }
}
