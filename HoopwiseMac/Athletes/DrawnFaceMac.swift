import SwiftUI

// DRAWN FACES on the Mac (LEDGER CMP-135, CMP-136, EDA-005): for a child the
// family has not cleared for photos, a drawn face (Notionists, CC0) stands in
// for the photo in the places the coach picks. The builder: a large preview
// on the level colour, Shuffle, Use the Automatic Face, the parts as a
// segmented row and every variant of the part drawn small on this face (←/→
// moves between parts). The places popover: a switch per place, All / None.
// Both edit the athlete's draft; Done in Edit Athlete stores them (one undo
// step with the rest of the edit).

struct DrawnFaceBuilderMac: View {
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

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var isAutomatic: Bool { face == automatic.forChild }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 12) {
                    DrawnFaceView(face: face, background: background)
                        .frame(width: 220, height: 220)
                        .clipShape(Circle())
                        .accessibilityIdentifier("faceBuilder.preview")
                    Text(isAutomatic ? tr("Automatic face — the same on every device", "自动头像：每台设备上都一样")
                                     : tr("Chosen by you", "你选的头像"))
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button { face = DrawnFace.automatic(seed: UUID()).forChild } label: {
                        Label(tr("Shuffle", "随机"), systemImage: "shuffle").frame(maxWidth: .infinity)
                    }
                    .keyboardShortcut("r", modifiers: .command)
                    .help(tr("Shuffle (⌘R)", "随机（⌘R）"))
                    .accessibilityIdentifier("faceBuilder.shuffle")
                    Button { face = automatic.forChild } label: {
                        Label(tr("Use the Automatic Face", "使用自动头像"), systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                    }
                    .disabled(isAutomatic)
                    .accessibilityIdentifier("faceBuilder.automatic")
                    Text(tr("Drawings: Notionists by Zoish, CC0", "插画：Zoish 的 Notionists，CC0"))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                .frame(width: 230)

                VStack(alignment: .leading, spacing: 12) {
                    Picker("", selection: $part) {
                        ForEach(DrawnFace.builderParts, id: \.self) { name in
                            Text(Self.title(name)).tag(name)
                        }
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    .accessibilityIdentifier("faceBuilder.part")
                    ScrollView {
                        choices.padding(2)
                    }
                }
            }
            .padding(20)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Done", "完成")) { onDone(isAutomatic ? nil : face); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("faceBuilder.done")
            }
            .padding(12)
        }
        .frame(width: 820, height: 560)
        .onKeyPress(.leftArrow) { move(-1); return .handled }
        .onKeyPress(.rightArrow) { move(1); return .handled }
    }

    private func move(_ by: Int) {
        let parts = DrawnFace.builderParts
        guard let i = parts.firstIndex(of: part) else { return }
        part = parts[(i + by + parts.count) % parts.count]
    }

    private var choices: some View {
        let options: [String?] = (DrawnFace.optionalParts.contains(part) ? [nil] : []) + DrawnFace.choices(part).map { $0 }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
            ForEach(options, id: \.self) { variant in
                let selected = face.parts[part] == variant
                Button { face.parts[part] = variant } label: {
                    ZStack {
                        DrawnFaceView(face: sample(variant), framing: Self.framing(part), background: background.opacity(0.35))
                        if variant == nil {
                            Text(tr("None", "无")).font(.caption.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.thinMaterial, in: Capsule())
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 3 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(variant ?? tr("None", "无"))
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

    /// Small parts are shown zoomed on the face.
    static func framing(_ part: String) -> DrawnFace.Framing {
        switch part {
        case "hair": .portrait
        case "clothes": .whole
        default: .face
        }
    }

    static func title(_ part: String) -> String {
        switch part {
        case "hair": tr("Hair", "发型")
        case "eyebrows": tr("Brows", "眉毛")
        case "eyes": tr("Eyes", "眼睛")
        case "glasses": tr("Glasses", "眼镜")
        case "nose": tr("Nose", "鼻子")
        case "mouth": tr("Mouth", "嘴巴")
        case "clothes": tr("Clothes", "衣服")
        default: part
        }
    }
}

/// Where the drawn face replaces the photo: what leaves the app, and what is
/// only seen in it; All / None.
struct DrawnFacePlacesPopover: View {
    @Binding var chosen: Set<DrawnFacePlace>
    /// Its own copy, handed back at every change: a binding into a popover
    /// shown from a sheet does not always redraw the popover.
    @State private var places: Set<DrawnFacePlace>

    init(places: Binding<Set<DrawnFacePlace>>) {
        _chosen = places
        _places = State(initialValue: places.wrappedValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            group(tr("Shared and printed", "分享和打印"), DrawnFacePlace.outward)
            group(tr("Only in the app", "只在应用里"), DrawnFacePlace.inApp)
            HStack {
                Button(tr("All", "全部")) { places = Set(DrawnFacePlace.allCases) }
                    .accessibilityIdentifier("facePlaces.all")
                Spacer()
                Button(tr("None", "都不用")) { places = [] }
                    .accessibilityIdentifier("facePlaces.none")
            }
            Text(tr("Saved with Done.", "点“完成”后保存。")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(width: 380)
        .onChange(of: places) { _, new in chosen = new }
    }

    private func group(_ title: String, _ items: [DrawnFacePlace]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(items, id: \.self) { place in
                Toggle(isOn: Binding(get: { places.contains(place) },
                                     set: { on in if on { places.insert(place) } else { places.remove(place) } })) {
                    Text(place.title(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.switch)
                .accessibilityIdentifier("facePlaces.\(place.rawValue)")
            }
        }
    }

    /// A place in two or three words, for the row's summary.
    static func short(_ place: DrawnFacePlace) -> String {
        switch place {
        case .cardShared: tr("Shared cards", "分享的球员卡")
        case .report: tr("Reports", "成长报告")
        case .plays: tr("Plays", "战术")
        case .widgets: tr("Widgets", "小组件")
        case .cardInApp: tr("Card in the app", "应用里的卡")
        case .appPhotos: tr("Photos in the app", "应用里的头像")
        }
    }
}
