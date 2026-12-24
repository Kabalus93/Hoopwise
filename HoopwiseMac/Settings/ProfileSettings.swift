import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// Settings ▸ Profile (LEDGER SET-005…007): the coach's own profile — photo,
// names, contact, about, experience and the three lists — and how much they
// coach. Edits are a draft: Revert and Save Changes appear once something
// differs; Save goes through saveCoachProfile, the writer the iPhone uses.

struct ProfileSettings: View {
    @EnvironmentObject private var data: DataManager
    @State private var draft = Draft()
    @State private var saved = Draft()
    @State private var photo: Data?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var importing = false
    @State private var dropTargeted = false
    @State private var photoProblem: String?

    struct Draft: Equatable {
        var name = "", chineseName = "", email = "", phone = "", about = ""
        var years = 0
        var certifications: [String] = [], specializations: [String] = [], achievements: [String] = []
    }

    private var changed: Bool { draft != saved || photo != nil }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(alignment: .center, spacing: 16) {
                        avatar
                            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: dropTargeted ? 3 : 0))
                            .dropDestination(for: Data.self) { items, _ in accept(items.first) } isTargeted: { dropTargeted = $0 }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(draft.name.isEmpty ? tr("Set up your profile", "设置你的资料") : draft.name)
                                .font(.title2.weight(.semibold))
                            if !draft.email.isEmpty { Text(draft.email).foregroundStyle(.secondary) }
                            HStack(spacing: 8) {
                                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                    Text(tr("Choose from Photos…", "从照片中选择…"))
                                }
                                Button(tr("Choose File…", "选择文件…")) { importing = true }
                            }
                            .controlSize(.small)
                            if let photoProblem { Text(photoProblem).font(.caption).foregroundStyle(.red) }
                        }
                        Spacer()
                    }
                    stats
                }

                Section(tr("Name and contact", "姓名与联系方式")) {
                    TextField(tr("Name", "姓名"), text: $draft.name)
                    TextField(tr("Chinese name", "中文名"), text: $draft.chineseName)
                    TextField(tr("Email", "邮箱"), text: $draft.email)
                    TextField(tr("Phone", "电话"), text: $draft.phone)
                }

                Section(tr("About", "简介")) {
                    TextField(tr("About", "简介"), text: $draft.about,
                              prompt: Text(tr("How you coach, in a few lines", "用几句话介绍你的执教")), axis: .vertical)
                        .lineLimit(3...8)
                        .labelsHidden()
                    Stepper(value: $draft.years, in: 0...60) {
                        LabeledContent(tr("Years of experience", "执教年限"), value: "\(draft.years)")
                    }
                }

                ListEditor(title: tr("Certifications", "证书"), placeholder: tr("Add a certification", "添加证书"),
                           items: $draft.certifications)
                ListEditor(title: tr("Specializations", "专长"), placeholder: tr("Add a specialization", "添加专长"),
                           items: $draft.specializations)
                ListEditor(title: tr("Achievements", "成就"), placeholder: tr("Add an achievement", "添加成就"),
                           items: $draft.achievements)
            }
            .formStyle(.grouped)

            if changed {
                Divider()
                HStack {
                    Text(tr("Unsaved changes", "有未保存的更改")).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("Revert", "还原")) { draft = saved; photo = nil }
                        .keyboardShortcut(.cancelAction)
                    Button(tr("Save Changes", "保存更改")) { save() }
                        .keyboardShortcut("s", modifiers: .command)
                        .buttonStyle(.borderedProminent)
                }
                .padding(12)
            }
        }
        .frame(height: 640)
        .onAppear(perform: load)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task { _ = accept(try? await item.loadTransferable(type: Data.self)); pickedPhoto = nil }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            _ = accept(try? Data(contentsOf: url))
        }
    }

    private var avatar: some View {
        let picture = (photo ?? data.coach.profileImageData ?? data.myPhotoData).flatMap { NSImage(data: $0) }
        return ZStack {
            Circle().fill(Color.accentColor.gradient)
            if let picture {
                Image(nsImage: picture).resizable().scaledToFill()
            } else {
                if data.coach.initials.isEmpty {
                    Image(systemName: "person.fill").font(.system(size: 30)).foregroundStyle(.white)
                } else {
                    Text(data.coach.initials).font(.title.weight(.semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(Circle())
        .help(tr("Drop a photo here to change it", "把照片拖到这里即可更换"))
        .accessibilityLabel(tr("Profile photo", "头像"))
    }

    private var stats: some View {
        let archived = Set(data.programs.filter { $0.status == .archived }.map(\.id))
        let sessions = data.sessionEvents.filter { $0.programId.map { !archived.contains($0) } ?? true }.count
        return HStack(spacing: 0) {
            stat("\(data.students.count)", tr("Athletes", "学员"))
            Divider().frame(height: 30)
            stat("\(data.programs.filter { $0.status != .archived }.count)", tr("Classes", "训练班"))
            Divider().frame(height: 30)
            stat("\(sessions)", tr("Sessions", "课程"))
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func accept(_ data: Data?) -> Bool {
        guard let data, let image = NSImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85) else {
            photoProblem = tr("That file is not a picture Hoopsidian can use.", "这个文件不是可用的图片。")
            return false
        }
        photoProblem = nil
        photo = jpeg
        return true
    }

    private func load() {
        let coach = data.coach
        let mine = data.myStaffCoach
        let current = Draft(
            name: coach.name,
            chineseName: data.myChineseName ?? "",
            email: coach.email.isEmpty ? (mine?.email ?? "") : coach.email,
            phone: coach.phone ?? mine?.phone ?? "",
            about: coach.introduction,
            years: coach.yearsOfExperience,
            certifications: coach.certifications,
            specializations: coach.specializations,
            achievements: coach.achievements)
        draft = current
        saved = current
    }

    private func save() {
        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        var coach = data.coach
        coach.name = clean(draft.name)
        coach.chineseName = clean(draft.chineseName).isEmpty ? nil : clean(draft.chineseName)
        coach.email = clean(draft.email)
        coach.phone = clean(draft.phone).isEmpty ? nil : clean(draft.phone)
        coach.introduction = clean(draft.about)
        coach.yearsOfExperience = draft.years
        coach.certifications = draft.certifications
        coach.specializations = draft.specializations
        coach.achievements = draft.achievements
        data.saveCoachProfile(coach, photo: photo)
        photo = nil
        load()
    }
}

/// A list of short lines: add with Return, remove from the row's context menu
/// or its − button.
private struct ListEditor: View {
    let title: String
    let placeholder: String
    @Binding var items: [String]
    @State private var newItem = ""

    var body: some View {
        Section(title) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text(item)
                    Spacer()
                    Button {
                        items.remove(at: index)
                    } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help(tr("Remove", "移除"))
                        .accessibilityLabel(tr("Remove \(item)", "移除\(item)"))
                }
                .contextMenu { Button(tr("Remove", "移除"), role: .destructive) { items.remove(at: index) } }
            }
            TextField(title, text: $newItem, prompt: Text(placeholder))
                .labelsHidden()
                .onSubmit {
                    let trimmed = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    items.append(trimmed)
                    newItem = ""
                }
        }
    }
}
