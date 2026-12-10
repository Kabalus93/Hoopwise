import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - The organization's identity on the Organization page (4 Dec 2026)

/// The first section of the Organization page: the logo and names, or an
/// invitation to add them. A tap opens the editor.
struct OrganizationIdentitySection: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var editing = false

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// The organization being shown (the switch), else home.
    private var shownId: UUID { dataManager.organizationSelection.organization ?? OrganizationStore.recordId }

    var body: some View {
        let identity = OrganizationStore.identity(for: shownId)
        Section {
            Button { editing = true } label: {
                HStack(spacing: 14) {
                    OrganizationLogoTile(size: 64, logo: OrganizationStore.logo(for: shownId))
                    VStack(alignment: .leading, spacing: 3) {
                        if identity.isEmpty {
                            Text(isChinese ? "添加你的机构" : "Add your organization")
                                .font(.headline)
                            Text(isChinese ? "名称、标志和联系方式，用在球员卡、海报和报告上。"
                                           : "Name, logo and contact details — used on player cards, posters and reports.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text(identity.displayName(chinese: isChinese)).font(.title3.weight(.bold))
                            let other = isChinese ? identity.name : identity.chineseName
                            if !other.isEmpty, other != identity.displayName(chinese: isChinese) {
                                Text(other).font(.subheadline).foregroundStyle(.secondary)
                            }
                            if !identity.tagline.isEmpty {
                                Text(identity.tagline).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                            let place = [identity.city, identity.phone].filter { !$0.isEmpty }.joined(separator: " · ")
                            if !place.isEmpty {
                                Text(place).font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("organization.identity")
        } header: {
            Text(isChinese ? "你的机构" : "Your organization")
        }
        .sheet(isPresented: $editing) {
            OrganizationIdentitySheet(organizationId: shownId).environmentObject(dataManager)
        }
    }
}

/// The logo on a quiet tile (a dashed square with a building when there is
/// none).
struct OrganizationLogoTile: View {
    var size: CGFloat
    var logo: UIImage? = OrganizationStore.logo

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(Color(.tertiarySystemFill))
            if let logo {
                Image(uiImage: logo).resizable().interpolation(.high).scaledToFit().padding(size * 0.1)
            } else {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                Image(systemName: "building.2").font(.system(size: size * 0.36)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Edits a copy of the identity; Save writes it (and the logo) once.
struct OrganizationIdentitySheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    /// Which organization (home by default); nil = a NEW organization
    /// (11 Dec 2026, ORGANIZATIONS.md).
    let organizationId: UUID?
    @State private var draft: OrganizationIdentity
    @State private var logoData: Data?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var importingFile = false
    @State private var logoProblem: String?
    @State private var color: Color
    @State private var hasColor: Bool

    init(organizationId: UUID? = OrganizationStore.recordId) {
        self.organizationId = organizationId
        let entry = organizationId.map { OrganizationStore.entry(for: $0) }
        let identity = entry?.identity ?? OrganizationIdentity()
        _draft = State(initialValue: identity)
        _logoData = State(initialValue: entry?.logoData)
        _color = State(initialValue: identity.brandColor ?? .accentColor)
        _hasColor = State(initialValue: identity.brandColor != nil)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private func t(_ en: String, _ zh: String) -> String { isChinese ? zh : en }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        OrganizationLogoTile(size: 88, logo: logoData.flatMap { UIImage(data: $0) })
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $pickedPhoto, matching: .images, photoLibrary: .shared()) {
                                Label(logoData == nil ? t("Choose a logo", "选择标志") : t("Replace logo", "更换标志"),
                                      systemImage: "photo")
                            }
                            .accessibilityIdentifier("organization.logo.photos")
                            Button { importingFile = true } label: {
                                Label(t("From Files…", "从文件…"), systemImage: "folder")
                            }
                            .accessibilityIdentifier("organization.logo.files")
                            if logoData != nil {
                                Button(role: .destructive) { logoData = nil } label: {
                                    Label(t("Remove logo", "移除标志"), systemImage: "trash")
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                    if let logoProblem {
                        Text(logoProblem).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text(t("Logo", "标志"))
                } footer: {
                    Text(t("A PNG with a transparent background looks best on cards and posters. It is kept as a PNG and syncs to your other devices.",
                           "背景透明的 PNG 在球员卡和海报上效果最好。以 PNG 保存，并同步到你的其他设备。"))
                }

                Section(t("Name", "名称")) {
                    field(t("Name", "名称"), $draft.name, id: "name")
                    field(t("Chinese name", "中文名称"), $draft.chineseName, id: "chineseName")
                    field(t("Short name (e.g. KX)", "简称（如 KX）"), $draft.shortName, id: "shortName")
                    field(t("Tagline", "口号"), $draft.tagline, id: "tagline")
                }

                Section {
                    Toggle(t("Brand colour", "品牌色"), isOn: $hasColor)
                    if hasColor {
                        ColorPicker(t("Colour", "颜色"), selection: $color, supportsOpacity: false)
                    }
                } footer: {
                    Text(t("Kept with the organization for designs that use it.",
                           "与机构一起保存，供需要品牌色的设计使用。"))
                }

                Section(t("Contact", "联系方式")) {
                    field(t("Address", "地址"), $draft.address, id: "address")
                    field(t("City", "城市"), $draft.city, id: "city")
                    field(t("Phone", "电话"), $draft.phone, id: "phone", keyboard: .phonePad)
                    field(t("Email", "邮箱"), $draft.email, id: "email", keyboard: .emailAddress)
                    field(t("Website", "网站"), $draft.website, id: "website", keyboard: .URL)
                    field(t("WeChat", "微信"), $draft.wechat, id: "wechat")
                }

                Section(t("Notes", "备注")) {
                    TextField(t("Anything else worth keeping", "其他值得记录的信息"), text: $draft.notes, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .navigationTitle(organizationId == nil ? t("New organization", "新机构")
                             : (OrganizationStore.hasSeveral ? draft.displayName(chinese: isChinese) : t("Your organization", "你的机构")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Cancel", "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Save", "保存")) { save() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("organization.save")
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    accept(data)
                    pickedPhoto = nil
                }
            }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: [.png, .jpeg, .heic, .image]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                accept(try? Data(contentsOf: url))
            }
        }
    }

    private func field(_ title: String, _ text: Binding<String>, id: String,
                       keyboard: UIKeyboardType = .default) -> some View {
        TextField(title, text: text)
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .default ? .words : .never)
            .autocorrectionDisabled(keyboard != .default)
            .accessibilityIdentifier("organization.\(id)")
    }

    private func accept(_ data: Data?) {
        guard let data, let prepared = OrganizationIdentity.preparedLogo(from: data) else {
            logoProblem = t("That image could not be used as a logo.", "这张图片无法用作标志。")
            return
        }
        logoProblem = nil
        logoData = prepared
    }

    private func save() {
        var identity = draft
        identity.colorHex = hasColor ? color.organizationHex : ""
        for path in [\OrganizationIdentity.name, \.chineseName, \.shortName, \.tagline, \.address,
                     \.city, \.phone, \.email, \.website, \.wechat, \.notes] {
            identity[keyPath: path] = identity[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let organizationId {
            dataManager.saveOrganization(identity, logo: logoData, id: organizationId)
        } else {
            dataManager.addOrganization(identity, logo: logoData)
        }
        dismiss()
    }
}

private extension Color {
    /// "#RRGGBB" for the stored brand colour.
    var organizationHex: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}
