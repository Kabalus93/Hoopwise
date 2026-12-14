import SwiftUI

// THE STEP EDITOR on the Mac (SPEC.md §4.10 — Pixelmator / Motion: canvas
// first, a tool palette with single keys, an inspector that follows the
// selection, nothing modal, the steps and the scrub bar under the canvas).
// Shared by the play editor window, the Coach board and drill drawings; the
// host adds its own controls (`extras`) and keeps the drawing (the model's
// onChange). Keys while the court has focus: V C D P F H S X B A (O K in a
// drill) E for the tools, ⌫ deletes the selection, arrows nudge it (⇧ more),
// Esc drops it, Space plays.

struct StepEditorView<Extras: View>: View {
    @Bindable var model: StepEditorModel
    @ViewBuilder var extras: () -> Extras
    @Environment(\.undoManager) private var undoManager
    @FocusState private var courtFocused: Bool
    @State private var dragStart: CGPoint?
    @State private var hoveredTool: EditorTool?
    @State private var presetsOpen = false
    @State private var inkPoints: [CGPoint] = []

    var body: some View {
        HStack(spacing: 0) {
            palette
                .frame(width: 188)
            Divider()
            VStack(spacing: 10) {
                courtArea
                PlayScrubBar(durations: model.durations,
                             position: model.scrubSeconds ?? PlayScrub.start(of: model.current, model.durations),
                             onScrub: { model.scrub(to: $0) })
                    .padding(.horizontal, 8)
                playBar
                stepStrip
            }
            .padding(14)
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            StepEditorInspector(model: model, extras: extras)
                .frame(width: 320)
        }
        .onAppear {
            model.undoManager = undoManager
            courtFocused = true
        }
        .onChange(of: undoManager) { _, new in model.undoManager = new }
        .focusedSceneValue(\.stepEditor, model)
    }

    // MARK: - Tool palette

    private var palette: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(model.tools.enumerated()), id: \.offset) { i, group in
                    if let title = groupTitle(i) {
                        Text(title).font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                            .padding(.top, i == 0 ? 0 : 10).padding(.leading, 8).padding(.bottom, 2)
                    }
                    ForEach(group) { item in toolRow(item) }
                }
                Divider().padding(.vertical, 10)
                annotateControls
                Divider().padding(.vertical, 10)
                Text(model.annotating ? tr("Draw over the court. Keep annotations to save them with the step.", "在场地上画。打开“保留标注”才会随这一步保存。") : jp(model.tool.hint(drill: model.isDrill)))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("editor.hint")
                if model.tool.shapesLine {
                    Picker(tr("Lines", "线条"), selection: Binding(get: { model.lineShape }, set: { model.lineShape = $0 })) {
                        Text(tr("Straight", "直线")).tag(JournalPlayDiagram.PathShape.straight)
                        Text(tr("Curved", "曲线")).tag(JournalPlayDiagram.PathShape.curved)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(8)
                    .accessibilityIdentifier("editor.lineShape")
                }
            }
            .padding(10)
        }
        .background(.background.secondary)
        .accessibilityIdentifier("editor.palette")
    }

    @ViewBuilder
    private var annotateControls: some View {
        Toggle(isOn: $model.annotating) {
            Label(tr("Annotate", "标注"), systemImage: model.annotating ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.button)
        .tint(model.annotating ? Color.accentColor : nil)
        .padding(.horizontal, 4)
        .help(tr("Draw over the court with a pen or a highlighter", "用笔或荧光笔在场地上画"))
        .accessibilityIdentifier("editor.annotate")
        if model.annotating {
            Picker("", selection: $model.highlighter) {
                Text(tr("Pen", "笔")).tag(false)
                Text(tr("Highlighter", "荧光笔")).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 4)
            HStack(spacing: 6) {
                ForEach(model.highlighter ? StepEditorModel.highlighterColors : StepEditorModel.penColors, id: \.self) { name in
                    Button { model.inkColor = name } label: {
                        Circle().fill(Color(nsColor: StepEditorModel.nsColor(name)))
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 0.5))
                            .overlay(Circle().strokeBorder(model.inkColor == name ? Color.accentColor : .clear, lineWidth: 2).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                }
            }
            .padding(.horizontal, 6)
        }
        Toggle(tr("Keep annotations", "保留标注"), isOn: $model.keepsInk)
            .controlSize(.small)
            .padding(.horizontal, 6)
            .help(tr("Off: the ink is for now and is not saved with the step", "关闭时，标注只是临时的，不随这一步保存"))
            .accessibilityIdentifier("editor.keepAnnotations")
        Button(tr("Clear This Step's Annotations", "清除这一步的标注")) { model.clearInk() }
            .controlSize(.small)
            .disabled(model.diagram.ink == nil)
            .padding(.horizontal, 4)
    }

    private func groupTitle(_ i: Int) -> String? {
        switch i {
        case 1: tr("Lines", "线路")
        case 2: tr("On the court", "场上")
        default: nil
        }
    }

    private func toolRow(_ item: EditorTool) -> some View {
        let on = model.tool == item && !model.annotating
        return Button { model.annotating = false; model.tool = item; courtFocused = true } label: {
            HStack(spacing: 10) {
                EditorToolGlyph(tool: EditorGlyphKind(rawValue: item.rawValue) ?? .move, size: 18, colored: !on)
                    .frame(width: 22, height: 22)
                Text(jp(item.label)).lineLimit(1)
                Spacer(minLength: 4)
                Text(String(item.key).uppercased())
                    .font(.caption.monospaced())
                    .foregroundStyle(on ? Color.white.opacity(0.8) : Color.secondary)
                    .padding(.horizontal, 5)
                    .background(RoundedRectangle(cornerRadius: 4).stroke(on ? Color.white.opacity(0.5) : Color.secondary.opacity(0.4), lineWidth: 0.5))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.accentColor : (hoveredTool == item ? Color.secondary.opacity(0.12) : .clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredTool = $0 ? item : (hoveredTool == item ? nil : hoveredTool) }
        .help(jp(item.hint(drill: model.isDrill)))
        .accessibilityLabel(jp(item.label))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("editor.tool.\(item.rawValue)")
    }

    // MARK: - The court

    private var courtArea: some View {
        GeometryReader { geo in
            let ratio = JournalPlayCourt.aspectRatio(model.court)
            let width = min(geo.size.width, geo.size.height * ratio)
            let size = CGSize(width: width, height: width / ratio)
            court(size: size)
                .frame(width: size.width, height: size.height)
                .padding(6)
                .background(JPalette.courtTile, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(courtFocused ? Color.accentColor.opacity(0.5) : JPalette.courtLine,
                                                                          lineWidth: courtFocused ? 1.5 : 0.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.playShowsAdvantage, true)
    }

    @ViewBuilder
    private func court(size: CGSize) -> some View {
        if model.isPlaying {
            TimelineView(.animation) { timeline in
                if let (i, t) = model.playback(at: timeline.date), model.steps.indices.contains(i) {
                    let d = model.steps[i].diagram
                    JournalPlayDiagramView(diagram: d, court: model.court, frame: JournalPlayMath.frame(d, at: t, court: model.court))
                } else {
                    JournalPlayDiagramView(diagram: model.diagram, court: model.court)
                        .onAppear { model.playbackEnded() }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.stopPlaying() }
        } else {
            JournalPlayDiagramView(diagram: model.shown, court: model.court, frame: model.scrubFrame,
                                   showsBends: model.tool == .move && model.scrubSeconds == nil,
                                   highlight: model.scrubSeconds == nil ? model.selection?.hit : nil)
                .overlay(alignment: .topLeading) { if !model.annotating { hoverRing(size: size) } }
                .overlay { if model.annotating { liveInk } }
                .contentShape(Rectangle())
                .gesture(model.annotating ? inkInput(size: size) : nil)
                .gesture(model.annotating ? nil : input(size: size))
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let p): model.hover = metres(p, size)
                    case .ended: model.hover = nil
                    }
                }
                .focusable()
                .focused($courtFocused)
                .focusEffectDisabled()
                .onKeyPress(phases: .down) { press in key(press) }
                .accessibilityElement()
                .accessibilityLabel(Text(tr("Drawing of step \(model.current + 1)", "第 \(model.current + 1) 步的图")))
                .accessibilityHint(Text(jp(model.tool.hint(drill: model.isDrill))))
                .accessibilityIdentifier("editor.court")
        }
    }

    /// The stroke being drawn, in the pen's colour.
    private var liveInk: some View {
        Canvas { context, _ in
            guard inkPoints.count >= 2 else { return }
            var path = Path()
            path.addLines(inkPoints)
            let color = Color(nsColor: StepEditorModel.nsColor(model.inkColor))
            context.stroke(path, with: .color(model.highlighter ? color.opacity(0.55) : color),
                           style: StrokeStyle(lineWidth: model.highlighter ? 26 : 5, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false)
    }

    private func inkInput(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if let last = inkPoints.last, hypot(last.x - value.location.x, last.y - value.location.y) < 1.5 { return }
                inkPoints.append(value.location)
            }
            .onEnded { _ in
                model.addInk(inkPoints, width: size.width)
                inkPoints = []
            }
    }

    private func metres(_ p: CGPoint, _ size: CGSize) -> JournalCourtPoint {
        JournalPlayCourt.courtPoint(p, scale: JournalPlayCourt.scale(model.court, width: size.width), court: model.court)
    }

    private func input(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let point = metres(value.location, size)
                if dragStart == nil {
                    dragStart = value.startLocation
                    courtFocused = true
                    model.began(at: metres(value.startLocation, size), radius: model.radius(width: size.width))
                }
                if hypot(value.location.x - value.startLocation.x, value.location.y - value.startLocation.y) > 4 {
                    model.moved(to: point)
                }
            }
            .onEnded { value in
                let distance = hypot(value.location.x - value.startLocation.x, value.location.y - value.startLocation.y)
                model.ended(at: metres(value.location, size), isTap: distance <= 4, radius: model.radius(width: size.width))
                dragStart = nil
            }
    }

    /// A ring on what the pointer would use: the player a line starts from,
    /// or what Move, Erase, Ball or Defender would hit.
    @ViewBuilder
    private func hoverRing(size: CGSize) -> some View {
        if model.drag == nil, let hover = model.hover, let target = hoverTarget(hover, width: size.width) {
            let s = JournalPlayCourt.scale(model.court, width: size.width)
            let d = JournalPlayCourt.playerRadius * s * 2 + 10
            Circle()
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: model.tool.lineKind != nil ? [4, 3] : []))
                .frame(width: d, height: d)
                .position(JournalPlayCourt.point(target, scale: s, court: model.court))
                .allowsHitTesting(false)
        }
    }

    private func hoverTarget(_ point: JournalCourtPoint, width: CGFloat) -> JournalCourtPoint? {
        let r = model.radius(width: width)
        let d = model.diagram
        if let kind = model.tool.lineKind {
            guard let start = JournalPlayMath.lineStart(at: point, in: d, radius: r, defenders: kind == .cut),
                  StepEditorModel.mayStart(kind, by: start.player, in: d) else { return nil }
            return start.from
        }
        switch JournalPlayMath.hit(point, in: d, radius: r) {
        case .player(let n)?: return d.player(n)?.at
        case .defender(let i)? where [.move, .erase, .defender, .area].contains(model.tool): return d.defense[i].at
        default: return nil
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let step = press.modifiers.contains(.shift) ? 0.5 : 0.1
        switch press.key {
        case .delete, .deleteForward: model.deleteSelection(); return .handled
        case .escape:
            if model.isPlaying { model.stopPlaying() } else { model.selection = nil }
            return .handled
        case .leftArrow: model.nudgeOnScreen(-step, 0); return .handled
        case .rightArrow: model.nudgeOnScreen(step, 0); return .handled
        case .upArrow: model.nudgeOnScreen(0, -step); return .handled
        case .downArrow: model.nudgeOnScreen(0, step); return .handled
        case .space: model.togglePlay(); return .handled
        default: break
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
              let c = press.characters.lowercased().first,
              let tool = model.tools.flatMap({ $0 }).first(where: { $0.key == c }) else { return .ignored }
        model.annotating = false
        model.tool = tool
        return .handled
    }

    // MARK: - Play bar and steps

    private var playBar: some View {
        HStack(spacing: 12) {
            Button { model.show(model.current - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(model.current == 0)
                .help(tr("Previous step (⌥⌘←)", "上一步 (⌥⌘←)"))
            Text(tr("Step \(model.current + 1) of \(model.steps.count)", "第 \(model.current + 1) 步 / 共 \(model.steps.count) 步"))
                .monospacedDigit().frame(minWidth: 110)
            Button { model.show(model.current + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(model.current >= model.steps.count - 1)
                .help(tr("Next step (⌥⌘→)", "下一步 (⌥⌘→)"))
            Button { model.togglePlay() } label: {
                Label(model.isPlaying ? tr("Stop", "停止") : tr("Play", "播放"), systemImage: model.isPlaying ? "stop.fill" : "play.fill")
            }
            .buttonStyle(.borderedProminent)
            .help(tr("Play from this step (Space)", "从这一步播放 (空格)"))
            .accessibilityIdentifier("editor.play")
            Button { model.addStep() } label: { Label(tr("Add Step", "添加一步"), systemImage: "plus") }
                .help(tr("A step after this one, starting where it ends (⇧⌘=)", "在这一步后面加一步，从它结束的位置开始 (⇧⌘=)"))
                .accessibilityIdentifier("editor.addStep")
        }
        .controlSize(.regular)
    }

    private var stepStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(model.steps.enumerated()), id: \.element.id) { i, step in
                    VStack(spacing: 3) {
                        JournalPlayThumbnail(diagram: step.diagram, court: model.court, width: 84, height: 64)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(i == model.current ? Color.accentColor : .clear, lineWidth: 2))
                            .overlay(alignment: .topLeading) {
                                Text("\(i + 1)").font(.caption2.bold()).padding(3)
                            }
                        Text(step.caption.isEmpty ? tr("Step \(i + 1)", "第 \(i + 1) 步") : step.caption)
                            .font(.caption2).lineLimit(1).frame(width: 84)
                            .foregroundStyle(i == model.current ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { model.show(i) }
                    .contextMenu {
                        Button(tr("Add a Step After", "在后面添加一步")) { model.show(i); model.addStep() }
                        Button(tr("Move Earlier", "前移")) { model.show(i); model.moveStep(by: -1) }.disabled(i == 0)
                        Button(tr("Move Later", "后移")) { model.show(i); model.moveStep(by: 1) }.disabled(i == model.steps.count - 1)
                        Divider()
                        Button(tr("Delete Step", "删除这一步"), role: .destructive) { model.show(i); model.deleteStep() }
                            .disabled(model.steps.count == 1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(i == model.current ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("editor.step")
                }
            }
            .padding(.vertical, 2)
        }
        .frame(height: 88)
    }
}

// MARK: - Inspector

/// Follows the selection: this step's words, what is selected, the offense
/// sets, the defense, then the host's own controls.
struct StepEditorInspector<Extras: View>: View {
    @Bindable var model: StepEditorModel
    @ViewBuilder var extras: () -> Extras
    @State private var caption = ""
    @State private var words = ""
    @State private var loadedFor: UUID?
    @FocusState private var field: Int?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Form {
            extras()
            Section(tr("This step", "这一步")) {
                TextField(tr("Caption", "标题"), text: $caption, prompt: Text(tr("Caption", "标题")))
                    .labelsHidden()
                    .focused($field, equals: 0)
                    .onSubmit { model.setCaption(caption) }
                    .accessibilityIdentifier("editor.caption")
                TextField(tr("What happens", "怎么跑"), text: $words, prompt: Text(tr("What happens in this step", "这一步怎么跑")), axis: .vertical)
                    .labelsHidden()
                    .lineLimit(2...6)
                    .focused($field, equals: 1)
                    .accessibilityIdentifier("editor.words")
            }
            if let selection = model.selection { selectionSection(selection) }
            offenseSection
            defenseSection
        }
        .formStyle(.grouped)
        .onAppear(perform: load)
        .onChange(of: model.steps[model.current].id) { _, _ in commit(); load() }
        .onChange(of: model.caption) { _, new in if field != 0 { caption = new } }
        .onChange(of: model.text) { _, new in if field != 1 { words = new } }
        .onChange(of: field) { old, _ in if old != nil { commit() } }
        .onDisappear(perform: commit)
        .accessibilityIdentifier("editor.inspector")
    }

    private func load() {
        caption = model.caption
        words = model.text
        loadedFor = model.steps[model.current].id
    }

    private func commit() {
        guard loadedFor == model.steps[model.current].id else { return }
        model.setCaption(caption)
        model.setText(words)
    }

    // MARK: Selection

    @ViewBuilder
    private func selectionSection(_ selection: StepEditorModel.Selection) -> some View {
        let d = model.diagram
        switch selection {
        case .player(let n):
            Section(tr("Player \(n)", "\(n) 号球员")) {
                Toggle(tr("Has a ball", "持球"), isOn: Binding(get: { model.diagram.hasBall(n) }, set: { on in
                    model.edit(tr("Ball", "球")) { if on { $0.balls.append(n) } else { $0.balls.removeAll { $0 == n } } }
                }))
                if d.actions.contains(where: { $0.player == n }) {
                    Button(tr("Erase Their Lines", "擦掉他的线路"), role: .destructive) {
                        model.edit(tr("Erase Lines", "擦除线路")) { $0.actions.removeAll { $0.player == n } }
                    }
                }
                if model.isDrill { deleteButton }
            }
        case .cone:
            Section(tr("Cone", "标志桶")) { deleteButton }
        case .area(let i):
            if d.areas.indices.contains(i) {
                Section(tr("Area", "区域")) {
                    Picker(tr("Covered by", "负责人"), selection: Binding(
                        get: { model.diagram.areas.indices.contains(i) ? (model.diagram.areas[i].owner ?? 0) : 0 },
                        set: { owner in model.edit(tr("Area Owner", "区域负责人")) { if $0.areas.indices.contains(i) { $0.areas[i].owner = owner == 0 ? nil : owner } } })) {
                        Text(tr("Nobody", "无")).tag(0)
                        ForEach(d.offense.map(\.number), id: \.self) { n in Text(tr("Player \(n)", "\(n) 号")).tag(n) }
                        ForEach(d.defense.indices, id: \.self) { k in Text(tr("Defender \(k + 1)", "防守 \(k + 1)")).tag(JournalPlayDiagram.defenderActor(k)) }
                    }
                    deleteButton
                }
            }
        case .defender(let i):
            if d.defense.indices.contains(i) {
                Section(tr("Defender", "防守人")) {
                    Toggle(tr("The one to read", "需要读的人"), isOn: Binding(
                        get: { model.diagram.defense.indices.contains(i) && model.diagram.defense[i].isRead },
                        set: { on in model.edit(tr("Defender to Read", "读防守")) { if $0.defense.indices.contains(i) { $0.defense[i].isRead = on } } }))
                    deleteButton
                }
            }
        case .action(let i):
            if d.actions.indices.contains(i) { actionSection(i, d.actions[i]) }
        }
    }

    private func actionSection(_ i: Int, _ action: JournalPlayDiagram.Action) -> some View {
        let byDefender = JournalPlayDiagram.defenderIndex(action.player) != nil
        let title: String = byDefender ? tr("A defender's cut", "防守人的移动")
            : action.kind == .pass ? tr("Pass from \(action.player) to \(action.receiver ?? 0)", "\(action.player) 传给 \(action.receiver ?? 0)")
            : action.kind == .handoff ? tr("Hand-off from \(action.player) to \(action.receiver ?? 0)", "\(action.player) 手递手给 \(action.receiver ?? 0)")
            : action.kind == .shot ? tr("Shot by \(action.player)", "\(action.player) 投篮")
            : tr("Line by \(action.player)", "\(action.player) 的线路")
        return Section(title) {
            if action.kind.movesPlayer && !byDefender {
                Picker(tr("Kind", "类型"), selection: Binding(
                    get: { model.diagram.actions.indices.contains(i) ? model.diagram.actions[i].kind : .cut },
                    set: { kind in model.edit(tr("Line Kind", "线路类型")) { if $0.actions.indices.contains(i) { $0.actions[i].kind = kind } } })) {
                    Text(jp(EditorTool.cut.label)).tag(JournalPlayDiagram.ActionKind.cut)
                    Text(jp(EditorTool.dribble.label)).tag(JournalPlayDiagram.ActionKind.dribble)
                    Text(jp(EditorTool.screen.label)).tag(JournalPlayDiagram.ActionKind.screen)
                }
                .pickerStyle(.segmented)
                Picker(tr("Shape", "形状"), selection: Binding(
                    get: { model.diagram.actions.indices.contains(i) && model.diagram.actions[i].isStraight },
                    set: { straight in
                        guard model.diagram.actions.indices.contains(i), model.diagram.actions[i].isStraight != straight else { return }
                        model.edit(tr("Line Shape", "线条形状")) { $0 = JournalPlayMath.toggledShape(of: i, in: $0) }
                    })) {
                    Text(tr("Straight", "直线")).tag(true)
                    Text(tr("Curved", "曲线")).tag(false)
                }
                .pickerStyle(.segmented)
                if !action.isStraight {
                    Text(tr("Drag the dots on the line to shape it.", "拖动线上的点来调整形状。")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle(tr("Key action", "关键动作"), isOn: Binding(
                get: { model.diagram.actions.indices.contains(i) && model.diagram.actions[i].isHighlighted },
                set: { on in model.edit(tr("Key Action", "关键动作")) { if $0.actions.indices.contains(i) { $0.actions[i].highlight = on ? true : nil } } }))
                .accessibilityIdentifier("editor.highlight")
            Text(tr("Key actions print blue on a play sheet, the other lines black.", "关键动作在战术单上印成蓝色，其他线路为黑色。"))
                .font(.caption).foregroundStyle(.secondary)
            deleteButton
        }
    }

    private var deleteButton: some View {
        Button(tr("Delete", "删除"), role: .destructive) { model.deleteSelection() }
            .accessibilityIdentifier("editor.deleteSelection")
    }

    // MARK: Offense sets

    private var offenseSection: some View {
        Section {
            DisclosureGroup {
                ForEach([5, 4, 3, 2, 1], id: \.self) { n in
                    Text("\(n)v\(n)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(OffensePresets.with(players: n)) { preset in presetTile(preset) }
                    }
                }
            } label: {
                LabeledContent(tr("Offense set", "进攻站位"),
                               value: OffensePresets.matching(model.diagram, court: model.court)?.title(chinese: zh) ?? tr("Drawn", "自绘"))
            }
            .accessibilityIdentifier("editor.offense")
        }
    }

    private func presetTile(_ preset: OffensePreset) -> some View {
        let on = OffensePresets.matching(model.diagram, court: model.court)?.id == preset.id
        return Button { model.apply(preset) } label: {
            VStack(spacing: 3) {
                JournalPlayThumbnail(diagram: preset.diagram(court: model.court), court: model.court, width: 80, height: 60)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.accentColor : .clear, lineWidth: 2))
                Text(preset.title(chinese: zh)).font(.caption2).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .help(tr("Set this step to \(preset.title(chinese: false))", "把这一步设为\(preset.title(chinese: true))"))
        .accessibilityIdentifier("editor.preset.\(preset.id)")
    }

    // MARK: Defense

    private var defenseSection: some View {
        Section(tr("Defense", "防守")) {
            Picker(tr("Defense", "防守"), selection: Binding(
                get: { model.diagram.defenseMode?.rawValue ?? (model.diagram.defense.isEmpty ? "none" : "off") },
                set: { raw in if raw == "none" { model.removeDefense() } else { model.setDefense(JournalPlayDiagram.DefenseMode(rawValue: raw)) } })) {
                Text(tr("None", "无")).tag("none")
                Text(tr("By hand", "手动")).tag("off")
                Text(tr("Man", "人盯人")).tag(JournalPlayDiagram.DefenseMode.man.rawValue)
                if zonesOffered {
                    Text(verbatim: "2-3").tag(JournalPlayDiagram.DefenseMode.zone23.rawValue)
                    Text(verbatim: "3-2").tag(JournalPlayDiagram.DefenseMode.zone32.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("editor.defense")
            if !zonesOffered, let format = JournalPlayMath.format(model.diagram) {
                Text(format + " · " + jp("Zones need five attackers.")).font(.caption).foregroundStyle(.secondary)
            }
            Text(jp(defenseExplanation)).font(.caption).foregroundStyle(.secondary)
            if !model.diagram.defense.isEmpty { colourRow }
            if model.diagram.defenseMode == .man {
                schemePicker(tr("On the ball", "持球人"), model.scheme.onBall, { v in model.setScheme { $0.onBall = v } }) {
                    Text(jp("Contain")).tag(DefenseScheme.OnBall.contain)
                    Text(jp("No middle")).tag(DefenseScheme.OnBall.noMiddle)
                }
                schemePicker(tr("One pass away", "一传距离"), model.scheme.offBall, { v in model.setScheme { $0.offBall = v } }) {
                    Text(jp("Gap")).tag(DefenseScheme.OffBall.gap)
                    Text(jp("Deny")).tag(DefenseScheme.OffBall.deny)
                }
                Toggle(jp("Help and rotate on drives"), isOn: Binding(get: { model.scheme.helpRotate }, set: { v in model.setScheme { $0.helpRotate = v } }))
                schemePicker(tr("Ball screens", "持球掩护"), model.scheme.screens, { v in model.setScheme { $0.screens = v } }) {
                    Text(jp("Switch")).tag(DefenseScheme.Screens.switchAll)
                    Text(jp("Drop")).tag(DefenseScheme.Screens.drop)
                    Text(jp("Hedge")).tag(DefenseScheme.Screens.hedge)
                    Text(jp("Trap")).tag(DefenseScheme.Screens.trap)
                    Text(jp("Chase")).tag(DefenseScheme.Screens.chase)
                }
            }
            if model.diagram.defenseMode != nil {
                schemePicker(tr("Through screens", "过掩护"), model.scheme.screenFight, { v in model.setScheme { $0.screenFight = v } }) {
                    Text(jp("Fights through")).tag(DefenseScheme.ScreenFight.fights)
                    Text(jp("Average")).tag(DefenseScheme.ScreenFight.average)
                    Text(jp("Gets caught")).tag(DefenseScheme.ScreenFight.caught)
                }
            }
            if model.diagram.defenseMode == .man {
                schemePicker(tr("Situation", "情形"), model.scheme.situation, { v in model.setScheme { $0.situation = v } }) {
                    Text(jp("Auto")).tag(DefenseScheme.Situation.auto)
                    Text(jp("Live ball")).tag(DefenseScheme.Situation.live)
                    Text(jp("Inbound")).tag(DefenseScheme.Situation.inbound)
                }
                schemePicker(tr("Inbounder's defender", "发球人的防守"), model.scheme.inbounder, { v in model.setScheme { $0.inbounder = v } }) {
                    Text(jp("Pressure the pass")).tag(DefenseScheme.Inbounder.pressure)
                    Text(jp("Protect the rim")).tag(DefenseScheme.Inbounder.protectRim)
                }
            }
            if !model.diagram.defense.isEmpty {
                Toggle(tr("Advantage map", "优势图"), isOn: Binding(get: { PlayAdvantageStore.shared.isOn }, set: { PlayAdvantageStore.shared.isOn = $0 }))
                    .accessibilityIdentifier("editor.advantageMap")
            }
        }
    }

    private func schemePicker<V: Hashable, C: View>(_ title: String, _ value: V, _ set: @escaping (V) -> Void,
                                                    @ViewBuilder _ content: () -> C) -> some View {
        Picker(title, selection: Binding(get: { value }, set: set), content: content)
    }

    private var zonesOffered: Bool {
        JournalPlayMath.zonesFit(model.diagram) || model.diagram.defenseMode == .zone23 || model.diagram.defenseMode == .zone32
    }

    private var defenseExplanation: JPString {
        switch model.diagram.defenseMode {
        case nil where model.diagram.defense.isEmpty: "No defense: the court shows the offense alone. Pick Man or a zone to bring the defenders back."
        case nil: "By hand: defenders stay where you put them."
        case .man: "Man-to-man: on the ball an arm's length off; one pass away in the gap or denying; two passes away on the split line. Drag a defender to nudge him."
        case .zone23: "2-3 zone: the defenders slide with the ball as the chart says — top, wing, corner, high post, low post. Drag one to nudge him."
        case .zone32: "3-2 zone: the defenders slide with the ball as the chart says — top, wing, corner, high post, low post. Drag one to nudge him."
        }
    }


    private var colourRow: some View {
        LabeledContent(tr("Colour", "颜色")) {
            HStack(spacing: 6) {
                Button { model.setDefenseColor(nil) } label: {
                    Text("X").font(.system(size: 11, weight: .bold)).frame(width: 20, height: 20)
                        .background(Circle().fill(Color.secondary.opacity(0.15)))
                        .overlay(Circle().strokeBorder(model.diagram.defenseColor == nil ? Color.accentColor : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .help(tr("The style's own colour", "样式默认颜色"))
                ForEach(DefenseColours.all, id: \.self) { hex in
                    Button { model.setDefenseColor(hex) } label: {
                        Circle().fill(Color(hex: hex)).frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(model.diagram.defenseColor == hex ? Color.accentColor : .clear, lineWidth: 2).padding(-3))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

extension FocusedValues {
    @Entry var stepEditor: StepEditorModel?
}

enum DefenseColours {
    static let all = ["#E5484D", "#F5821F", "#F0B429", "#2FA58C", "#3D7BEB", "#8E7CE0", "#6B7785"]
}
