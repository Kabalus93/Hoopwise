import SwiftUI
import UniformTypeIdentifiers

// AGE CATEGORY editor (LEDGER GDE-002, GDE-003): name, short name, ages, ball
// size, rim height, mascot name, its icon image, its colour (the eight age
// colours and two spares; a colour another age wears says which), active,
// notes, Delete. Age categories are kept on this Mac (as on each iPhone), not
// synced. Every save and delete is one undo step.

struct AgeCategoryForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let category: CustomAgeCategory?
    let saved: (UUID) -> Void

    @State private var draft: CustomAgeCategory
    @State private var picking = false
    @State private var confirmDelete = false

    private static let colors: [String] = AgePalette.identity.map(\.hex) + ["#E94560", "#0EA5E9"]

    init(category: CustomAgeCategory?, saved: @escaping (UUID) -> Void) {
        self.category = category
        self.saved = saved
        _draft = State(initialValue: category ?? CustomAgeCategory(name: "", shortName: "", minAge: 5, maxAge: 7))
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.shortName.trimmingCharacters(in: .whitespaces).isEmpty
            && draft.minAge <= draft.maxAge
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: draft.colorHex)).frame(width: 52, height: 52)
                            if let d = draft.customIconData, let image = NSImage(data: d) {
                                Image(nsImage: image).resizable().scaledToFit().frame(width: 34, height: 34)
                            } else {
                                Text(draft.shortName.isEmpty ? "U?" : draft.shortName.uppercased())
                                    .font(.headline).foregroundStyle(Color(hex: draft.colorHex).isPale ? Color.black.opacity(0.78) : .white)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Button(draft.customIconData == nil ? tr("Choose an Icon Image…", "选择图标图片…") : tr("Change the Icon Image…", "更换图标图片…")) { picking = true }
                            if draft.customIconData != nil {
                                Button(tr("Remove the Image", "移除图片"), role: .destructive) { draft.customIconData = nil }
                            }
                        }
                    }
                    TextField(tr("Name", "名称"), text: $draft.name, prompt: Text(tr("Under 10", "10 岁以下")))
                        .accessibilityIdentifier("ageForm.name")
                    TextField(tr("Short name", "简称"), text: $draft.shortName, prompt: Text("U10"))
                        .accessibilityIdentifier("ageForm.short")
                    Stepper(tr("Youngest: \(draft.minAge)", "最小年龄：\(draft.minAge)"), value: $draft.minAge, in: 3...30)
                    Stepper(tr("Oldest: \(draft.maxAge)", "最大年龄：\(draft.maxAge)"), value: $draft.maxAge, in: 3...60)
                    if let twin = data.ageCategories.first(where: { $0.id != draft.id && $0.shortName.uppercased() == draft.shortName.trimmingCharacters(in: .whitespaces).uppercased() }) {
                        Text(tr("\(twin.name) already has this short name: adding replaces it.", "\(twin.name)已经用了这个简称：添加会替换它。"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                    if draft.minAge > draft.maxAge {
                        Text(tr("The youngest age is above the oldest.", "最小年龄大于最大年龄。")).font(.caption).foregroundStyle(.red)
                    }
                }
                Section(tr("Equipment", "器材")) {
                    Picker(tr("Ball", "球"), selection: $draft.ballSize) {
                        ForEach(BallSize.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Picker(tr("Rim height", "篮筐高度"), selection: $draft.rimHeight) {
                        ForEach(RimHeight.allCases, id: \.self) { Text("\($0.displayName) · \($0.centimeters) cm").tag($0) }
                    }
                }
                Section(tr("Colour", "颜色")) {
                    HStack(spacing: 10) {
                        ForEach(Self.colors, id: \.self) { hex in
                            let owner = AgePalette.owner(of: hex, in: data.ageCategories, except: draft.id)
                            Button { draft.colorHex = hex } label: {
                                VStack(spacing: 2) {
                                    Circle().fill(Color(hex: hex)).frame(width: 24, height: 24)
                                        .overlay(Circle().stroke(Color.primary, lineWidth: draft.colorHex.uppercased() == hex.uppercased() ? 2.5 : 0).padding(-3))
                                    Text(owner?.shortName ?? " ").font(.system(size: 9)).foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .help(owner.map { tr("\($0.name) wears this colour", "\($0.name)已在用这个颜色") } ?? hex)
                        }
                    }
                }
                Section {
                    TextField(tr("Mascot name", "吉祥物名称"), text: Binding(get: { draft.mascotNameOverride ?? "" },
                                                                         set: { draft.mascotNameOverride = $0.isEmpty ? nil : $0 }),
                              prompt: Text(draft.ageGroup?.mascotName ?? ""))
                    TextField(tr("Notes", "备注"), text: Binding(get: { draft.description ?? "" }, set: { draft.description = $0.isEmpty ? nil : $0 }),
                              axis: .vertical)
                        .lineLimit(2...5)
                    Toggle(tr("Active", "启用"), isOn: $draft.isActive)
                } footer: {
                    Text(tr("Age categories are kept on this Mac; each iPhone and iPad keeps its own.", "年龄组保存在这台 Mac 上；每台 iPhone、iPad 各自保存。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if category != nil {
                    Button(tr("Delete…", "删除…"), role: .destructive) { confirmDelete = true }
                        .accessibilityIdentifier("ageForm.delete")
                }
                Spacer()
                Button(tr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(category == nil ? tr("Add", "添加") : tr("Save", "保存")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
                    .accessibilityIdentifier("ageForm.save")
            }
            .padding(12)
        }
        .frame(width: 520, height: 640)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: url), let image = NSImage(data: d) { draft.customIconData = Self.icon(image) }
        }
        .confirmationDialog(tr("Delete \(draft.name)?", "删除\(draft.name)？"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete Age Category", "删除年龄组"), role: .destructive) {
                if let category { AgeCategoryEdits.delete(category, data: data, undo: undoManager) }
                dismiss()
            }
        } message: {
            Text(tr("Classes keep their age group; this only removes the category from this Mac.", "训练班的年龄组不变；只是从这台 Mac 上移除这个年龄组。"))
        }
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespaces)
        draft.shortName = draft.shortName.trimmingCharacters(in: .whitespaces)
        draft.updatedAt = Date()
        AgeCategoryEdits.save(draft, replacing: category, data: data, undo: undoManager)
        saved(draft.id)
        dismiss()
    }

    /// A PNG at most 256 px on its long side.
    private static func icon(_ image: NSImage) -> Data? {
        let side: CGFloat = 256
        let size = image.size
        let scale = min(1, side / max(size.width, size.height, 1))
        let target = NSSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: target))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

/// Undoable writes of age categories.
enum AgeCategoryEdits {
    @MainActor
    static func save(_ category: CustomAgeCategory, replacing old: CustomAgeCategory?, data: DataManager, undo: UndoManager?) {
        if let old {
            data.updateAgeCategory(category)
            undo?.registerUndo(withTarget: data) { dm in save(old, replacing: category, data: dm, undo: undo) }
            undo?.setActionName(tr("Edit Age Category", "编辑年龄组"))
        } else {
            data.addAgeCategory(category)
            undo?.registerUndo(withTarget: data) { dm in delete(category, data: dm, undo: undo) }
            undo?.setActionName(tr("Add Age Category", "添加年龄组"))
        }
    }

    @MainActor
    static func delete(_ category: CustomAgeCategory, data: DataManager, undo: UndoManager?) {
        data.deleteAgeCategory(category)
        undo?.registerUndo(withTarget: data) { dm in save(category, replacing: nil, data: dm, undo: undo) }
        undo?.setActionName(tr("Delete Age Category", "删除年龄组"))
    }
}
