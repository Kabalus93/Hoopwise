import SwiftUI

/// The drawn-face builder (step 3, 8 Dec 2026): a large preview on the
/// athlete's level colour, a row of parts and, for the part chosen, every
/// variant drawn small on this face — tap one to use it. Shuffle draws a new
/// face by the automatic rules; "Use the automatic face" goes back to the one
/// from their id. Hands back nil for the automatic face, else the choice.
/// Opened from Edit Athlete; the page stores it on Save, like its other edits.
struct DrawnFaceBuilder: View {
    let automatic: DrawnFace
    let background: Color
    let onDone: (DrawnFace?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var face: DrawnFace
    @State private var part = "hair"

    init(chosen: DrawnFace?, automatic: DrawnFace, background: Color, onDone: @escaping (DrawnFace?) -> Void) {
        self.automatic = automatic
        self.background = background
        self.onDone = onDone
        _face = State(initialValue: (chosen ?? automatic).forChild)
    }

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var isAutomatic: Bool { face == automatic.forChild }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    preview
                    actions
                    partPicker
                    choices
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .tint(AppTheme.accentColor)
            .navigationTitle(chinese ? "绘制头像" : "Drawn Face")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(chinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(chinese ? "完成" : "Done") {
                        onDone(isAutomatic ? nil : face)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("faceBuilder.done")
                }
            }
        }
        .presentationSizing(.page)
    }

    // MARK: Parts

    private var preview: some View {
        VStack(spacing: 8) {
            DrawnFaceView(face: face, background: background)
                .frame(width: 200, height: 200)
                .clipShape(Circle())
                .accessibilityIdentifier("faceBuilder.preview")
            Text(isAutomatic
                 ? (chinese ? "自动头像：每台设备上都一样" : "Automatic face — the same on every device")
                 : (chinese ? "你选的头像" : "Chosen by you"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                face = DrawnFace.automatic(seed: UUID())
            } label: {
                Label(chinese ? "随机" : "Shuffle", systemImage: "shuffle")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("faceBuilder.shuffle")

            Button {
                face = automatic.forChild
            } label: {
                Label(chinese ? "使用自动头像" : "Use the automatic face", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .disabled(isAutomatic)
            .accessibilityIdentifier("faceBuilder.automatic")
        }
    }

    private var partPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DrawnFace.builderParts, id: \.self) { name in
                    Button { part = name } label: {
                        Text(Self.title(name, chinese: chinese))
                            .font(.subheadline.weight(part == name ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(part == name ? AppTheme.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(part == name ? (AppTheme.isDark ? Color.black : Color.white) : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("faceBuilder.part.\(name)")
                }
            }
        }
    }

    private var choices: some View {
        let options: [String?] = (DrawnFace.optionalParts.contains(part) ? [nil] : []) + DrawnFace.choices(part).map { $0 }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 10) {
            ForEach(options, id: \.self) { variant in
                let selected = face.parts[part] == variant
                Button {
                    face.parts[part] = variant
                } label: {
                    tile(variant)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(selected ? AppTheme.accentColor : Color.secondary.opacity(0.2), lineWidth: selected ? 3 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("faceBuilder.choice.\(variant ?? "none")")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func sample(_ variant: String?) -> DrawnFace {
        var copy = face
        copy.parts[part] = variant
        return copy
    }

    private func tile(_ variant: String?) -> some View {
        ZStack {
            DrawnFaceView(face: sample(variant), framing: Self.framing(part), background: background.opacity(0.35))
            if variant == nil {
                Text(chinese ? "无" : "None").font(.caption.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.thinMaterial, in: Capsule())
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    /// Small parts are shown zoomed on the face.
    static func framing(_ part: String) -> DrawnFace.Framing {
        switch part {
        case "hair": return .portrait
        case "clothes": return .whole
        default: return .face
        }
    }

    static func title(_ part: String, chinese: Bool) -> String {
        switch part {
        case "hair": return chinese ? "发型" : "Hair"
        case "eyebrows": return chinese ? "眉毛" : "Brows"
        case "eyes": return chinese ? "眼睛" : "Eyes"
        case "glasses": return chinese ? "眼镜" : "Glasses"
        case "nose": return chinese ? "鼻子" : "Nose"
        case "mouth": return chinese ? "嘴巴" : "Mouth"
        case "clothes": return chinese ? "衣服" : "Clothes"
        default: return part
        }
    }
}
