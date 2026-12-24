import SwiftUI
import AVKit

// THE DRILL (LEDGER DRL-030…056): the hero in the block's colour over its
// court (routine, small games, compete, game — the session headers' family),
// then what the drill is: its drawings played step by step (the bundled
// diagram until the coach draws one; Add Drawing opens the editor in a window
// of its own), what it develops (octagon, Adjust), how the coach wants it in
// the plans (Use more … Never, with a reason), how it runs and the key points
// (edited in place), clips, its series, the source. ⌘L edits it all.

struct DrillPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let drillId: UUID
    var onDeleted: () -> Void = {}
    var onOpen: (UUID) -> Void = { _ in }

    @State private var editing = false
    @State private var adjusting = false
    @State private var confirmingDelete = false
    @State private var editingSteps = false
    @State private var editingPoints = false
    @State private var editingDescription = false
    @State private var stepsDraft: [String] = []
    @State private var pointsDraft: [String] = []
    @State private var descriptionDraft = ""
    @State private var drawingShown = 0
    @State private var managingVisuals = false
    @State private var drawingStep = 0
    @State private var drawingPlaying = false
    @State private var viewing: DrillMedia?

    private var drill: DrillItem? { data.drills.first { $0.id == drillId } }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Group {
            if let drill {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        hero(drill)
                        if drill.isMediaDrill || !data.clips(of: .drill(drill.id)).isEmpty {
                            card(tr("Clips", "视频片段")) { ClipsList(owner: .drill(drill.id), canEdit: true) }
                        }
                        if !ReelStore.shared.reels(sentTo: .drill, ref: drill.id.uuidString).isEmpty {
                            card(tr("Reels", "剪辑")) { ReelsSentList(kind: .drill, ref: drill.id.uuidString) }
                                .accessibilityIdentifier("reels.sent")
                        }
                        drawings(drill)
                        if !drill.localizedDescription.isEmpty || editingDescription { descriptionCard(drill) }
                        // Side by side when the skill graph keeps its room, else one over the other.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 18) {
                                developsCard(drill).frame(minWidth: 320, idealWidth: 320, maxWidth: .infinity)
                                preferenceCard(drill).frame(width: 300)
                            }
                            VStack(alignment: .leading, spacing: 18) {
                                developsCard(drill)
                                preferenceCard(drill)
                            }
                        }
                        if let tracking = drill.tracking { trackingCard(tracking) }
                        seriesCard(drill)
                        listCard(tr("How it runs", "怎么练"), lines: drill.localizedInstructions, original: drill.instructions, numbered: true,
                                 editing: $editingSteps, draft: $stepsDraft) { lines in save(drill) { $0.instructions = lines } }
                        listCard(tr("Key points", "要点"), lines: drill.localizedKeyPoints, original: drill.keyPoints, numbered: false,
                                 editing: $editingPoints, draft: $pointsDraft) { lines in save(drill) { $0.keyPoints = lines } }
                        photos(drill)
                        if !drill.equipmentNeeded.isEmpty { textCard(tr("Equipment", "器材"), drill.localizedEquipment.joined(separator: ", ")) }
                        if !drill.variations.isEmpty { textCard(tr("Variations", "变化"), drill.localizedVariations.map { "• " + $0 }.joined(separator: "\n")) }
                        sourceCard(drill)
                        tagsLine(drill)
                    }
                    .padding(22)
                    .frame(maxWidth: 980, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .toolbar { toolbar(drill) }
                .sheet(isPresented: $editing) { DrillForm(editing: drill) { _ in }.environmentObject(data) }
                .sheet(isPresented: $adjusting) { AdjustSkillsSheet(drill: drill).environmentObject(data) }
                .sheet(item: $viewing) { DrillMediaViewer(media: $0) }
                .sheet(isPresented: $managingVisuals) { DrillVisualsSheet(drillId: drill.id).environmentObject(data) }
                .confirmationDialog(tr("Delete this drill?", "删除这个训练？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button(tr("Delete Drill", "删除训练"), role: .destructive) { data.deleteDrill(drill); onDeleted() }
                } message: {
                    Text(tr("Its drawings and photos go with it. Sessions that planned it keep their plans.", "它的图和照片一起删除。已经排进课程的计划不变。"))
                }
                .focusedSceneValue(\.drillCommands, DrillCommands(
                    edit: { editing = true },
                    addDrawing: { openWindow(id: DrillDrawingWindow.id, value: DrillDrawingTarget(drill: drillId, media: nil)) },
                    favourite: { data.toggleDrillFavorite(drill) },
                    delete: canDelete(drill) ? { confirmingDelete = true } : nil))
            } else {
                ContentUnavailableView(tr("This Drill Is Gone", "这个训练已删除"), systemImage: "figure.basketball")
            }
        }
    }

    private func canDelete(_ d: DrillItem) -> Bool { !d.isLibraryDrill && d.trackedShooting == nil && d.guideCheck == nil }

    @ToolbarContentBuilder
    private func toolbar(_ drill: DrillItem) -> some ToolbarContent {
        ToolbarItemGroup {
            Button { data.toggleDrillFavorite(drill) } label: {
                Label(drill.isFavorite ? tr("Unfavourite", "取消收藏") : tr("Favourite", "收藏"), systemImage: drill.isFavorite ? "heart.fill" : "heart")
            }
            .help(tr("Favourite", "收藏"))
            .accessibilityIdentifier("drill.favourite")
            Button { openWindow(id: DrillDrawingWindow.id, value: DrillDrawingTarget(drill: drill.id, media: nil)) } label: {
                Label(tr("Add Drawing", "添加图"), systemImage: "pencil.and.scribble")
            }
            .help(tr("Draw this drill on the court, in the editor", "在编辑器里把这个训练画在场地上"))
            .accessibilityIdentifier("drill.addDrawing")
            Button { editing = true } label: { Label(tr("Edit", "编辑"), systemImage: "square.and.pencil") }
                .help(tr("Edit the drill (⌘L)", "编辑训练 (⌘L)"))
                .accessibilityIdentifier("drill.edit")
            if canDelete(drill) {
                Button { confirmingDelete = true } label: { Label(tr("Delete", "删除"), systemImage: "trash") }
                    .accessibilityIdentifier("drill.delete")
            }
        }
    }

    // MARK: - Hero

    private func hero(_ drill: DrillItem) -> some View {
        let entry = drill.libraryActivity
        let eyebrow: String = {
            if let e = entry { return "\(e.age.title) · \(e.block.title)".uppercased() }
            if drill.isMediaDrill { return tr("Media drill", "视频训练").uppercased() }
            return tr("Personal drill", "个人训练").uppercased()
        }()
        return VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow).font(.caption.weight(.semibold)).tracking(0.8).foregroundStyle(.white.opacity(0.8))
            Text(drill.localizedName).font(.largeTitle.weight(.bold)).foregroundStyle(.white).textSelection(.enabled)
            if zh == false, let other = drill.chineseDrillName, !other.isEmpty, other != drill.localizedName {
                Text(other).font(.title3).foregroundStyle(.white.opacity(0.8))
            } else if zh, drill.name != drill.localizedName {
                Text(drill.name).font(.title3).foregroundStyle(.white.opacity(0.8))
            }
            let kind = pill(entry?.type.icon ?? drill.category.icon, entry?.type.title ?? drill.localizedCategory)
            let time = pill("clock", drill.localizedDuration)
            let players = pill("person.2", drill.localizedPlayerRange)
            let level = entry == nil ? pill("chart.bar", drill.localizedDifficulty) : nil
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { kind; time; players; level }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) { kind; time }
                    HStack(spacing: 8) { players; level }
                }
            }
            .padding(.top, 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .bottomLeading)
        .background {
            ZStack {
                CardCourtBackground(color: heroColor(drill), style: heroCourt(drill))
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("drill.hero")
    }

    private func pill(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(.black.opacity(0.3)))
    }

    /// The block's colour — the iPhone's (DrillsLibraryView heroColor).
    private func heroColor(_ d: DrillItem) -> Color {
        switch d.libraryActivity?.block {
        case .routine: Color(hex: "#1F6F8B")
        case .smallGames: Color(hex: "#5B3FA8")
        case .compete: Color(hex: "#B4461C")
        case .game: Color(hex: "#1E7A45")
        case nil:
            switch d.category.color {
            case "orange": .orange
            case "blue": .blue
            case "red": .red
            case "green": .green
            case "yellow": .yellow
            case "cyan": .cyan
            default: .purple
            }
        }
    }

    private func heroCourt(_ d: DrillItem) -> CourtArtStyle {
        switch d.libraryActivity?.block {
        case .routine: .testSpots
        case .smallGames: .tacticsBoard
        case .game: .fullCourt
        default: .halfCourt
        }
    }

    // MARK: - Drawings

    @ViewBuilder
    private func drawings(_ drill: DrillItem) -> some View {
        let own = drill.media.sorted { $0.sortOrder < $1.sortOrder }.compactMap { m in DrillDrawingMedia.drawing(for: m).map { (m, $0) } }
        if !own.isEmpty {
            card(own.count > 1 ? tr("Drawings", "图") : tr("Drawing", "图")) {
                VStack(alignment: .leading, spacing: 10) {
                    if own.count > 1 {
                        Picker("", selection: $drawingShown) {
                            ForEach(Array(own.enumerated()), id: \.offset) { i, pair in
                                Text(pair.0.caption ?? tr("Drawing \(i + 1)", "图 \(i + 1)")).tag(i)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    let i = min(drawingShown, own.count - 1)
                    let (media, drawing) = own[i]
                    PlayPlayer(steps: drawing.steps.map { PlayPlayer.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) },
                               court: drawing.court, index: $drawingStep, playing: $drawingPlaying)
                        .frame(height: 460)
                        .id(media.id)
                    HStack {
                        Button(tr("Edit Drawing…", "编辑图…")) {
                            openWindow(id: DrillDrawingWindow.id, value: DrillDrawingTarget(drill: drill.id, media: media.id))
                        }
                        .accessibilityIdentifier("drill.drawing.edit")
                        Button(tr("Delete Drawing", "删除图"), role: .destructive) { data.deleteDrillMedia(media); drawingShown = 0 }
                        Spacer()
                        if drill.media.count > 1 {
                            Button(tr("Manage Visuals…", "管理图片与视频…")) { managingVisuals = true }
                                .accessibilityIdentifier("drill.visuals.manage")
                        }
                    }
                }
            }
        } else if let diagram = drill.libraryEntry?.diagram, !diagram.steps.isEmpty {
            card(tr("Diagram", "示意图")) {
                PlayPlayer(steps: diagram.steps.map { PlayPlayer.Step(diagram: $0.diagram, caption: $0.caption, text: $0.text) },
                           court: diagram.court, index: $drawingStep, playing: $drawingPlaying)
                    .frame(height: 440)
                    .accessibilityIdentifier("drill.libraryDiagram")
            }
        }
    }

    @ViewBuilder
    private func photos(_ drill: DrillItem) -> some View {
        let items = DrillDrawingMedia.viewerMedia(drill.media)
        if !items.isEmpty {
            card(tr("Photos and videos", "照片和视频")) {
                if drill.media.count > 1 {
                    Button(tr("Manage Visuals…", "管理图片与视频…")) { managingVisuals = true }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(items) { m in
                            Button { viewing = m } label: { DrillMediaThumb(media: m) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(tr("Open", "打开")) { viewing = m }
                                    Button(tr("Delete", "删除"), role: .destructive) { data.deleteDrillMedia(m) }
                                }
                        }
                    }
                }
            }
        }
    }

    // MARK: - What it develops / in my plans

    private func developsCard(_ drill: DrillItem) -> some View {
        let profile = drill.attributes
        let values = Dictionary(uniqueKeysWithValues: DrillAttribute.allCases.map { ($0, Double(profile[$0]) / 3) })
        return card(tr("What it develops", "训练能力")) {
            VStack(alignment: .leading, spacing: 8) {
                OctagonChart(values: values, target: nil, chinese: zh).frame(height: 200)
                let main = profile.main
                if !main.isEmpty {
                    Text(main.map { $0.title(chinese: zh) + " " + String(repeating: "●", count: profile[$0]) }.joined(separator: " · "))
                        .font(.callout)
                }
                let also = DrillAttribute.allCases.filter { profile[$0] == 1 }
                if !also.isEmpty {
                    Text(tr("Also: ", "也练：") + also.map { $0.title(chinese: zh) }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Text(sourceWords(drill.attributesSource)).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("Adjust…", "调整…")) { adjusting = true }.accessibilityIdentifier("drill.adjustSkills")
                }
            }
        }
        .accessibilityIdentifier("drill.develops")
    }

    private func sourceWords(_ s: DrillItem.AttributesSource) -> String {
        switch s {
        case .coach: tr("Adjusted by you", "由你调整")
        case .claude: tr("Rated by Claude", "由 Claude 评估")
        case .guess: tr("Estimated", "估计")
        }
    }

    private func preferenceCard(_ drill: DrillItem) -> some View {
        card(tr("In my plans", "在我的计划中")) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: Binding(get: { drill.preference }, set: { p in
                    data.setDrillPreference(drill.id, p, reason: p == .less || p == .never ? drill.preferenceReason : nil)
                })) {
                    ForEach(DrillPreference.allCases) { p in Label(p.title(chinese: zh), systemImage: p.icon).tag(p) }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .accessibilityIdentifier("drill.preference")
                if drill.preference == .less || drill.preference == .never {
                    Picker(tr("Why", "原因"), selection: Binding(get: { drill.preferenceReason }, set: { r in
                        data.setDrillPreference(drill.id, drill.preference, reason: r)
                    })) {
                        Text(tr("No reason", "不说原因")).tag(DrillPreferenceReason?.none)
                        ForEach(DrillPreferenceReason.allCases) { r in Text(r.title(chinese: zh)).tag(Optional(r)) }
                    }
                }
                Text(tr("Generate Plan uses it: more often, less, or never.", "生成计划会按这个多用、少用或不用。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func trackingCard(_ t: TrackDefinition) -> some View {
        card(tr("Tracked", "记录成绩")) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.kind == .other ? t.measure.title(chinese: zh) : t.kind.title(chinese: zh) + " · " + t.kind.measureTitle(t.measure, chinese: zh))
                    .font(.headline)
                let main = t.attributes.filter { !t.some.contains($0.rawValue) }
                if !main.isEmpty {
                    Text(tr("Counts for: ", "计入：") + main.map { $0.title(chinese: zh) }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("drill.tracking")
    }

    @ViewBuilder
    private func seriesCard(_ drill: DrillItem) -> some View {
        let memberships = DrillSeries.containing(drill.id, in: data.drills)
        ForEach(Array(memberships.enumerated()), id: \.offset) { _, m in
            card(tr("Series", "系列")) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.series.displayName).font(.headline)
                        Text(tr("Level \(m.level) of \(m.series.levels.count)", "第 \(m.level) 级 / 共 \(m.series.levels.count) 级"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tr("Previous Level", "上一级")) { onOpen(m.series.levels[m.level - 2]) }.disabled(m.level <= 1)
                    Button(tr("Next Level", "下一级")) { onOpen(m.series.levels[m.level]) }.disabled(m.level >= m.series.levels.count)
                }
            }
        }
    }

    // MARK: - Text edited in place

    private func descriptionCard(_ drill: DrillItem) -> some View {
        card(tr("About", "简介")) {
            if editingDescription {
                VStack(alignment: .trailing, spacing: 8) {
                    TextEditor(text: $descriptionDraft).frame(minHeight: 90).font(.body)
                    HStack {
                        Button(tr("Cancel", "取消")) { editingDescription = false }
                        Button(tr("Save", "保存")) {
                            save(drill) { $0.description = descriptionDraft.trimmingCharacters(in: .whitespacesAndNewlines) }
                            editingDescription = false
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            } else {
                Text(drill.localizedDescription).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { descriptionDraft = drill.description; editingDescription = true }
                    .help(tr("Double-click to edit", "双击编辑"))
            }
        }
    }

    private func listCard(_ title: String, lines: [String], original: [String], numbered: Bool, editing: Binding<Bool>, draft: Binding<[String]>,
                          save: @escaping ([String]) -> Void) -> some View {
        card(title, trailing: {
            if !editing.wrappedValue {
                Button(lines.isEmpty ? tr("Add", "添加") : tr("Edit", "编辑")) {
                    draft.wrappedValue = original.isEmpty ? [""] : original
                    editing.wrappedValue = true
                }
                .controlSize(.small)
            }
        }) {
            if editing.wrappedValue {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(draft.wrappedValue.indices, id: \.self) { i in
                        HStack {
                            Text(numbered ? "\(i + 1)." : "•").foregroundStyle(.secondary).monospacedDigit()
                            TextField("", text: Binding(get: { draft.wrappedValue.indices.contains(i) ? draft.wrappedValue[i] : "" },
                                                        set: { if draft.wrappedValue.indices.contains(i) { draft.wrappedValue[i] = $0 } }),
                                      axis: .vertical)
                                .onSubmit { draft.wrappedValue.insert("", at: i + 1) }
                            Button { draft.wrappedValue.remove(at: i) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Button(tr("Add a Line", "添加一行")) { draft.wrappedValue.append("") }
                        Spacer()
                        Button(tr("Cancel", "取消")) { editing.wrappedValue = false }
                        Button(tr("Save", "保存")) {
                            save(draft.wrappedValue.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
                            editing.wrappedValue = false
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            } else if lines.isEmpty {
                Text(tr("Nothing yet.", "还没有。")).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(numbered ? "\(i + 1)." : "•").foregroundStyle(.secondary).monospacedDigit()
                            Text(line).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    /// A change onto a copy of the stored drill (never a rebuilt record).
    private func save(_ drill: DrillItem, _ change: (inout DrillItem) -> Void) {
        var updated = data.drills.first { $0.id == drill.id } ?? drill
        change(&updated)
        updated.updatedAt = Date()
        data.updateDrill(updated)
    }

    // MARK: - Source and tags

    @ViewBuilder
    private func sourceCard(_ drill: DrillItem) -> some View {
        if let e = drill.libraryEntry {
            VStack(alignment: .leading, spacing: 4) {
                if let url = e.sourceUrl.flatMap(URL.init(string:)) {
                    Link(tr("Source: ", "来源：") + (e.sourceTitle ?? e.source), destination: url).font(.caption)
                } else {
                    Text(tr("Source: ", "来源：") + (e.sourceTitle ?? e.source)).font(.caption).foregroundStyle(.secondary)
                }
                if e.verification == "unverifiable" {
                    Label(tr("The source could not be checked.", "无法核实来源。"), systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                        .accessibilityIdentifier("drill.source.unverifiable")
                }
                if zh, e.zhReviewed != true {
                    Text("中文译文尚未审核").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("drill.zh.unreviewed")
                }
            }
        }
    }

    @ViewBuilder
    private func tagsLine(_ drill: DrillItem) -> some View {
        let shown = drill.tags.filter { !$0.hasPrefix("attr:") && !$0.hasPrefix("by:") && !$0.hasPrefix("library") && !$0.contains(":") }
        if !shown.isEmpty {
            Text(shown.map { "#" + $0 }.joined(separator: "  ")).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Pieces

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        card(title, trailing: { EmptyView() }, content: content)
    }

    private func card<Trailing: View, Content: View>(_ title: String, @ViewBuilder trailing: () -> Trailing,
                                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                trailing()
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func textCard(_ title: String, _ text: String) -> some View {
        card(title) { Text(text).textSelection(.enabled) }
    }
}

/// The eight skills rated None · Touched · Worked · Main; Save keeps them as
/// the coach's rating; "Go back to Claude's rating" removes the coach's.
struct AdjustSkillsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let drill: DrillItem
    @State private var profile = AttributeProfile()
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ForEach(DrillAttribute.allCases) { a in
                    Picker(a.title(chinese: zh), selection: Binding(get: { profile[a] }, set: { profile[a] = $0 })) {
                        Text(tr("None", "无")).tag(0)
                        Text(tr("Touched", "涉及")).tag(1)
                        Text(tr("Worked", "练到")).tag(2)
                        Text(tr("Main", "主要")).tag(3)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("adjust.\(a.rawValue)")
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if drill.attributesSource == .coach {
                    Button(tr("Go Back to Claude's Rating", "恢复 Claude 的评估")) {
                        var updated = drill
                        updated.tags = drill.tags.filter { !$0.hasPrefix(AttributeProfile.tagPrefix) }
                        data.updateDrill(updated)
                        dismiss()
                    }
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) {
                    var updated = drill
                    updated.tags = profile.replacing(in: drill.tags, byCoach: true)
                    data.updateDrill(updated)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 560, height: 480)
        .onAppear { profile = drill.attributes }
    }
}

private struct DrillClipPlayer: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if let player { FilmVideoPlayer(player: player) }
            else { ProgressView() }
        }
        .onAppear { if player == nil { player = AVPlayer(url: url) } }
        .onDisappear { player?.pause(); player = nil }
    }
}

/// A photo or video kept on a drill, small.
struct DrillMediaThumb: View {
    let media: DrillMedia

    var body: some View {
        ZStack {
            if let path = media.thumbnailPath ?? media.localPath,
               let absolute = DrillMediaStorage.shared.absolutePath(forRelative: path),
               let image = NSImage(contentsOfFile: absolute) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
                Image(systemName: media.kind == .videoClip ? "video" : "link").foregroundStyle(.secondary)
            }
            if media.kind == .videoClip { Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.white) }
        }
        .frame(width: 150, height: 100)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// A photo or video kept on a drill, large; a link opens in the browser.
struct DrillMediaViewer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let media: DrillMedia

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let path = media.localPath, let absolute = DrillMediaStorage.shared.absolutePath(forRelative: path) {
                    if media.kind == .videoClip {
                        DrillClipPlayer(url: URL(fileURLWithPath: absolute)).id(absolute)
                    } else if let image = NSImage(contentsOfFile: absolute) {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        ContentUnavailableView(tr("Not on This Mac", "不在这台 Mac 上"), systemImage: "photo")
                    }
                } else if let link = media.remoteURL.flatMap(URL.init(string:)) {
                    ContentUnavailableView {
                        Label(tr("A Link", "链接"), systemImage: "link")
                    } actions: {
                        Button(tr("Open in Browser", "在浏览器中打开")) { openURL(link) }
                    }
                } else {
                    ContentUnavailableView(tr("Not on This Mac", "不在这台 Mac 上"), systemImage: "photo")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                if let caption = media.caption { Text(caption).foregroundStyle(.secondary) }
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(minWidth: 720, minHeight: 540)
    }
}

struct DrillCommands {
    var edit: () -> Void
    var addDrawing: () -> Void
    var favourite: () -> Void
    var delete: (() -> Void)?
}

extension FocusedValues {
    @Entry var drillCommands: DrillCommands?
}

/// Menu bar ▸ Drill: enabled with a drill in the key window.
struct DrillMenu: Commands {
    @FocusedValue(\.drillCommands) private var drill

    var body: some Commands {
        CommandMenu(tr("Drill", "训练")) {
            Button(tr("Edit Drill…", "编辑训练…")) { drill?.edit() }
                .keyboardShortcut("l")
                .disabled(drill == nil)
            Button(tr("Add Drawing…", "添加图…")) { drill?.addDrawing() }.disabled(drill == nil)
            Button(tr("Favourite", "收藏")) { drill?.favourite() }.disabled(drill == nil)
            Divider()
            Button(tr("Delete Drill…", "删除训练…")) { drill?.delete?() }.disabled(drill?.delete == nil)
        }
    }
}
