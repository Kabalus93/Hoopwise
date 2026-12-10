import SwiftUI
import AVFoundation
import Photos

// THE REEL EDITOR (Film Study step 2 — 10 Dec 2026, the agreed board "3 ·
// Editing the reel"). Wide (iPad, Mac): the picture with its transport —
// frame back / forward (held, they keep stepping), play, Split ⌘B,
// + Moment K, Loop — and the right panel for what is selected (the reel,
// a clip, a moment); under them the TIMELINE: Moments · Draw · Film · Voice,
// clips end to end (magnetic), a freeze a hatched block, the playhead white.
// The phone (Luther: "iPhone is simplified version with the bare minimum")
// gets ReelWatchScreen instead: watch, step frames, slow down, moments, cut
// a clip, send.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// What the right panel shows.
enum ReelSelection: Hashable {
    case none
    case clip(UUID)
    case freeze(UUID)
    case drawing(UUID)
    case moment(UUID)
    case voice
}

struct ReelScreen: View {
    let reelId: UUID
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        // Regular width (iPad, Mac) edits; compact (iPhone, a narrow Split
        // View) watches.
        if sizeClass == .regular {
            ReelEditorScreen(reelId: reelId)
        } else {
            ReelWatchScreen(reelId: reelId)
        }
    }
}

struct ReelEditorScreen: View {
    let reelId: UUID
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State var playback = ReelPlayback()
    @State var selection: ReelSelection = .none
    @State private var undo: [StudyReel] = []
    @State private var redo: [StudyReel] = []
    @State private var addingClips = false
    @State private var cutting: ReelCutTarget?
    @State private var namingMoment = false
    @State private var momentName = ""
    @State private var confirmDelete = false
    @State private var pixelsPerSecond: CGFloat = 0
    @State private var width: CGFloat = 0
    // Step 3: marking up and the voice-over.
    @State var tool: ReelDrawTool?
    @State var inkColor = ReelColors.yellow
    @State var arrowKind: ReelArrowKind = .cut
    @State private var textTarget: ReelDrawing?
    @State private var textDraft = ""
    @State var recorder = ReelVoiceRecorder()
    @State private var moveOrigin: ReelDrawing?
    @State private var micRefused = false
    @State private var sending = false
    @State private var exporting = false

    var reel: StudyReel? { dataManager.studyReel(reelId) }

    var body: some View {
        Group {
            if let reel {
                let timeline = ReelTimeline(reel)
                let side = width >= 1000
                VStack(spacing: 10) {
                    if side {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 8) {
                                picture(reel, timeline)
                                transport(reel, timeline)
                            }
                            .frame(maxWidth: .infinity)
                            rightPanel(reel, timeline)
                                .frame(width: 330)
                        }
                    } else {
                        // An iPad upright: the panel under the timeline.
                        picture(reel, timeline)
                        transport(reel, timeline)
                    }
                    ReelTimelineView(reel: reel, timeline: timeline, playback: playback, selection: $selection,
                                     pixelsPerSecond: $pixelsPerSecond,
                                     onTrim: { id, start, end in edit { r in
                                         if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].start = start; r.clips[i].end = end }
                                     } },
                                     onMoveDrawing: { id, start, end in edit { r in
                                         if let i = r.drawings.firstIndex(where: { $0.id == id }) { r.drawings[i].start = start; r.drawings[i].end = end }
                                     } })
                        .frame(height: 226)
                    if !side {
                        rightPanel(reel, timeline).frame(maxHeight: .infinity)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .task(id: reel) { await playback.load(reel, voice: voiceURL(reel)) }
            } else {
                ContentUnavailableView(isChinese ? "剪辑已删除" : "This reel was deleted", systemImage: "film.stack")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .filmRoomPage()
        .navigationTitle(reel?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $addingClips) {
            ReelAddClipsSheet(reelId: reelId) { target in
                addingClips = false
                cutting = target
            }
            .environmentObject(dataManager)
        }
        .navigationDestination(item: $cutting) { target in
            FilmCutScreen(filmId: target.filmId, reelId: reelId, startAt: target.at)
        }
        .alert(isChinese ? "标记" : "Moment", isPresented: $namingMoment) {
            TextField(isChinese ? "名称" : "Name", text: $momentName)
            Button(isChinese ? "添加" : "Add") { addMoment() }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
        } message: {
            Text(isChinese ? "在 \(FilmStudy.label(playback.time)) 处" : "At \(FilmStudy.label(playback.time))")
        }
        .confirmationDialog(isChinese ? "删除这个剪辑？" : "Delete this reel?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(isChinese ? "删除" : "Delete", role: .destructive) { dataManager.deleteReel(reelId); dismiss() }
        } message: {
            Text(isChinese ? "录像和已剪的片段都保留；已发送的副本留在原处。" : "The films and their clips stay; copies already sent stay where they went.")
        }
        .alert(isChinese ? "文字" : "Text", isPresented: Binding(get: { textTarget != nil }, set: { if !$0 { textTarget = nil } })) {
            TextField(isChinese ? "写什么" : "What it says", text: $textDraft)
            Button(isChinese ? "添加" : "Add") {
                if var d = textTarget, let reel {
                    let words = textDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !words.isEmpty { d.text = words; place(d, reel: reel, timeline: ReelTimeline(reel)) }
                }
                textTarget = nil
            }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) { textTarget = nil }
        }
        .sheet(isPresented: $sending) { ReelSendSheet(reelId: reelId).environmentObject(dataManager) }
        .sheet(isPresented: $exporting) { ReelExportSheet(reelId: reelId).environmentObject(dataManager) }
        .alert(isChinese ? "需要麦克风" : "Microphone needed", isPresented: $micRefused) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(isChinese ? "在“设置”里允许 HoopWise 使用麦克风后才能录旁白。" : "Allow HoopWise to use the microphone in Settings to record a voice-over.")
        }
        .onDisappear {
            if recorder.isRecording { _ = recorder.stop() }
            playback.stop()
        }
        .background { keys }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { stepUndo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(undo.isEmpty)
                .keyboardShortcut("z", modifiers: .command)
                .accessibilityLabel(isChinese ? "撤销" : "Undo")
            Button { stepRedo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(redo.isEmpty)
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .accessibilityLabel(isChinese ? "重做" : "Redo")
            Button { addingClips = true } label: { Label(isChinese ? "录像" : "Films", systemImage: "film") }
                .accessibilityIdentifier("reel.films")
            Button { exporting = true } label: { Label(isChinese ? "导出" : "Export", systemImage: "square.and.arrow.up") }
                .disabled(reel?.clips.isEmpty ?? true)
                .accessibilityIdentifier("reel.export")
            Button { sending = true } label: { Label(isChinese ? "发送剪辑…" : "Send reel…", systemImage: "paperplane") }
                .disabled(reel?.clips.isEmpty ?? true)
                .accessibilityIdentifier("reel.send")
            Menu {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(isChinese ? "删除剪辑" : "Delete reel", systemImage: "trash")
                }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityIdentifier("reel.more")
        }
    }

    // MARK: Picture and transport

    @ViewBuilder
    func picture(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        // Paused, every mark that shows here is drawn whole (and a held
        // freeze shows all its marks), so what was just drawn can be seen.
        let items = Reels.visible(at: playback.time, in: reel, timeline: timeline, editing: !playback.isPlaying)
        let zoom = Reels.zoom(at: playback.time, in: reel, timeline: timeline)
        GeometryReader { geo in
            ZStack {
                Color.black
                ZStack {
                    PlayerSurface(player: playback.player)
                    ReelDrawingOverlay(items: items.filter { $0.drawing.kind != .zoom || tool != nil }, selected: selectedDrawingId)
                }
                .modifier(ReelZoomModifier(box: tool == nil ? zoom : nil, size: geo.size))
                .contentShape(Rectangle())
                .onTapGesture { playback.toggle() }
                if let tool, !playback.isPlaying, !reel.clips.isEmpty {
                    ReelDrawingInput(tool: tool, color: inkColor, arrow: arrowKind,
                                     onDraw: { d in place(d, reel: reel, timeline: timeline) },
                                     onSelect: { p in
                                         if let hit = Reels.hit(p, in: items) { selection = .drawing(hit.id); applyPicked(hit) }
                                         else { selection = timeline.freeze(at: playback.time).map { .freeze($0.id) } ?? .none }
                                     },
                                     onMove: { p, dx, dy, done in moveDrawing(from: p, dx: dx, dy: dy, done: done, items: items) })
                }
                if playback.loading { ProgressView().tint(.white) }
            }
            .clipped()
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topLeading) { pictureBadges(reel, timeline).padding(10) }
        .overlay(alignment: .bottom) {
            if !playback.isPlaying, !reel.clips.isEmpty {
                ReelToolStrip(tool: $tool, color: $inkColor) { tool = nil }
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if recorder.isRecording {
                Label(isChinese ? "正在录音 · \(FilmStudy.label(playback.time - recorder.started))"
                                : "Recording · \(FilmStudy.label(playback.time - recorder.started))", systemImage: "mic.fill")
                    .font(.footnote.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(Color.red.opacity(0.85 + Double(recorder.level) * 0.15)))
                    .padding(12)
            }
        }
        .animation(.easeOut(duration: 0.2), value: playback.isPlaying)
        .overlay(alignment: .topTrailing) {
            Button { playback.setMuted(!playback.isMuted) } label: {
                Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.body.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Circle().fill(.black.opacity(0.5)))
            }
            .buttonStyle(.plain).padding(8)
        }
        .overlay {
            if reel.clips.isEmpty {
                VStack(spacing: 10) {
                    Text(isChinese ? "这个剪辑还是空的" : "This reel is empty").font(.headline).foregroundStyle(.white)
                    Button { addingClips = true } label: { Label(isChinese ? "添加片段" : "Add clips", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("reel.addClips.empty")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reel.picture")
    }

    var selectedDrawingId: UUID? {
        if case .drawing(let id) = selection { return id }
        return nil
    }

    @ViewBuilder
    private func pictureBadges(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        if let held = timeline.freeze(at: playback.time) {
            let hold = held.end - held.start
            Label((isChinese ? "定格 · " : "Frozen · ") + String(format: isChinese ? "%.1f / %.1f 秒" : "%.1f of %.1f s",
                                                                 playback.time - held.start, hold),
                  systemImage: "pause.fill")
                .font(.footnote.weight(.bold)).foregroundStyle(Color.yellow)
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(.black.opacity(0.85)))
        }
    }

    @ViewBuilder
    func transport(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        HStack(spacing: 8) {
            Text(FilmStudy.label(playback.time)).font(.subheadline.weight(.semibold).monospacedDigit())
            + Text(" / " + FilmStudy.label(playback.duration)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            RepeatStepButton(symbol: "backward.frame.fill", label: isChinese ? "后退一帧（按住连续）" : "Back one frame (hold to repeat)",
                             identifier: "reel.frameBack") { playback.step(-1) }
            Button { playback.toggle() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3).foregroundStyle(.white)
                    .frame(width: 58, height: 40)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playback.isPlaying ? (isChinese ? "暂停" : "Pause") : (isChinese ? "播放" : "Play"))
            .accessibilityIdentifier("reel.play")
            RepeatStepButton(symbol: "forward.frame.fill", label: isChinese ? "前进一帧（按住连续）" : "Forward one frame (hold to repeat)",
                             identifier: "reel.frameForward") { playback.step(1) }
            Spacer(minLength: 4)
            transportButton(isChinese ? "分割" : "Split", key: "⌘B", id: "reel.split") { split(reel, timeline) }
            transportButton(isChinese ? "+ 标记" : "+ Moment", key: "K", id: "reel.moment") { startMoment() }
            extraTransport(reel, timeline)
            transportButton(isChinese ? "循环" : "Loop", key: nil, id: "reel.loop", on: playback.loop != nil) {
                toggleLoop(reel, timeline)
            }
        }
    }

    /// Voice: record over the reel from the playhead; again to stop.
    @ViewBuilder
    func extraTransport(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        Button { toggleRecording(reel) } label: {
            Label(recorder.isRecording ? (isChinese ? "停止" : "Stop") : (isChinese ? "旁白" : "Voice"),
                  systemImage: recorder.isRecording ? "stop.fill" : "mic")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(recorder.isRecording ? Color.white : Color.primary)
                .padding(.horizontal, 10).frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(recorder.isRecording ? Color.red : Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .disabled(reel.clips.isEmpty)
        .accessibilityIdentifier("reel.voice")
    }

    func transportButton(_ title: String, key: String?, id: String, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).font(.footnote.weight(.semibold))
                if let key { Text(key).font(.caption2).foregroundStyle(.secondary) }
            }
            .foregroundStyle(on ? Color.white : Color.primary)
            .padding(.horizontal, 10).frame(minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: The right panel

    @ViewBuilder
    func rightPanel(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch selection {
                case .clip(let id):
                    if let index = reel.clips.firstIndex(where: { $0.id == id }) {
                        ReelClipPanel(reel: reel, index: index, playback: playback,
                                      edit: { change in edit(change) },
                                      onSplit: { split(reel, timeline) },
                                      onFreeze: { freezeHere(reel, timeline) },
                                      onMoment: { startMoment() },
                                      onRetrim: { clip in
                                          if let film = clip.filmId { cutting = ReelCutTarget(filmId: film, at: clip.start) }
                                      },
                                      onDelete: { selection = .none })
                    } else { summary(reel, timeline) }
                case .moment(let id):
                    if let moment = reel.moments.first(where: { $0.id == id }) {
                        ReelMomentPanel(moment: moment, edit: { change in edit(change) }, onDelete: { selection = .none })
                    } else { summary(reel, timeline) }
                default:
                    markupPanel(reel, timeline)
                }
            }
            .padding(16)
        }
        .frame(maxHeight: .infinity)
        .filmGlass(.regular, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reel.panel")
    }

    /// The freeze, drawing and voice panels.
    @ViewBuilder
    func markupPanel(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        switch selection {
        case .freeze(let id):
            if let freeze = Reels.freeze(id, in: reel) {
                ReelFreezePanel(freeze: freeze, selectedDrawing: nil, edit: { edit($0) },
                                onSelectDrawing: { selection = .drawing($0) }, onDelete: { selection = .none })
            } else { summary(reel, timeline) }
        case .drawing(let id):
            switch Reels.place(ofDrawing: id, in: reel) {
            case .freeze(let freezeId):
                if let freeze = Reels.freeze(freezeId, in: reel) {
                    ReelFreezePanel(freeze: freeze, selectedDrawing: id, edit: { edit($0) },
                                    onSelectDrawing: { selection = .drawing($0) }, onDelete: { selection = .none })
                    Button(role: .destructive) {
                        edit { $0 = Reels.removingDrawing(id, from: $0) }
                        selection = .freeze(freezeId)
                    } label: { Text(isChinese ? "删除这个标注" : "Delete this drawing").frame(maxWidth: .infinity, minHeight: 38) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("reel.drawing.delete")
                }
            case .timed:
                if let d = Reels.drawing(id, in: reel) {
                    ReelTimedDrawingPanel(drawing: d, playhead: playback.time, edit: { edit($0) }, onDelete: { selection = .none })
                }
            case nil:
                summary(reel, timeline)
            }
        case .voice:
            if let voice = reel.voice {
                ReelVoicePanel(voice: voice, recording: recorder.isRecording,
                               onRecordAgain: { playback.seek(to: voice.start); toggleRecording(reel) },
                               onDelete: { dataManager.setReelVoice(reelId, audio: nil, start: 0, length: 0); selection = .none })
            } else { summary(reel, timeline) }
        default:
            summary(reel, timeline)
        }
    }

    // MARK: Marking up

    /// A new mark: into the freeze being held, else over the moving film for
    /// two seconds from the playhead. A text mark asks for its words first.
    func place(_ drawing: ReelDrawing, reel: StudyReel, timeline: ReelTimeline) {
        if drawing.kind == .text, (drawing.text ?? "").isEmpty {
            textDraft = ""
            textTarget = drawing
            return
        }
        if let held = timeline.freeze(at: playback.time), drawing.kind != .zoom {
            edit { $0 = Reels.changingFreeze(held.id, in: $0) { $0.drawings.append(drawing) } }
        } else {
            var timed = drawing
            timed.start = playback.time
            timed.end = min(timeline.duration, playback.time + (drawing.kind == .zoom ? 2.5 : 2))
            edit { $0.drawings.append(timed) }
        }
        selection = .drawing(drawing.id)
    }

    /// The colour and arrow kind of a picked mark become the tools'.
    private func applyPicked(_ d: ReelDrawing) {
        inkColor = d.color
        if let a = d.arrow { arrowKind = a }
    }

    private func moveDrawing(from p: ReelPoint, dx: Double, dy: Double, done: Bool, items: [(drawing: ReelDrawing, progress: Double)]) {
        if moveOrigin == nil {
            guard let hit = Reels.hit(p, in: items) else { return }
            moveOrigin = hit
            selection = .drawing(hit.id)
        }
        guard let origin = moveOrigin else { return }
        if done {
            let moved = Reels.moved(origin, dx: dx, dy: dy)
            edit { $0 = Reels.changingDrawing(origin.id, in: $0) { $0.points = moved.points } }
            moveOrigin = nil
        }
    }

    // MARK: Voice-over

    private func toggleRecording(_ reel: StudyReel) {
        if recorder.isRecording {
            playback.pause()
            playback.setMuted(false)
            if let made = recorder.stop() {
                dataManager.setReelVoice(reelId, audio: made.data, start: recorder.started, length: made.length)
                selection = .voice
            }
            return
        }
        Task {
            guard await recorder.permitted() else { micRefused = true; return }
            playback.pause()
            if playback.time >= playback.duration - 0.2 { playback.seek(to: 0) }
            // The film's own sound off while recording, so it is not recorded twice.
            playback.setMuted(true)
            if recorder.start(at: playback.time) { playback.play() } else { playback.setMuted(false) }
        }
    }

    @ViewBuilder
    func summary(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isChinese ? "剪辑" : "REEL").font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Color.accentColor)
            ReelTitleField(reel: reel) { title in edit { $0.title = title } }
            Text(reelCounts(reel, timeline)).font(.footnote).foregroundStyle(.secondary)
            if playback.missing > 0 {
                Label(isChinese ? "有 \(playback.missing) 个片段的录像不在这台设备的“照片”里" : "\(playback.missing) clips' films are not in Photos on this device",
                      systemImage: "icloud.slash").font(.caption).foregroundStyle(.orange)
            }
            Button { addingClips = true } label: { Label(isChinese ? "添加片段" : "Add clips", systemImage: "plus") }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("reel.addClips")
            if !reel.moments.isEmpty {
                Text(isChinese ? "标记" : "MOMENTS").font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
                ForEach(reel.moments.sorted { $0.time < $1.time }) { moment in
                    Button { selection = .moment(moment.id); playback.pause(); playback.seek(to: moment.time) } label: {
                        HStack {
                            Text(FilmStudy.label(moment.time)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text(moment.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(isChinese ? "点时间线上的片段来修改它；拖动片段两端来剪短或放长。"
                           : "Tap a clip on the timeline to change it; drag its ends to trim it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reelCounts(_ reel: StudyReel, _ timeline: ReelTimeline) -> String {
        let films = Set(reel.clips.compactMap(\.filmId)).count
        if isChinese { return "\(reel.clips.count) 个片段 · \(films) 段录像 · \(FilmStudy.length(timeline.duration))" }
        return "\(reel.clips.count) \(reel.clips.count == 1 ? "clip" : "clips") · \(films) \(films == 1 ? "film" : "films") · \(FilmStudy.length(timeline.duration))"
    }

    // MARK: Keys

    private var keys: some View {
        Group {
            Button("") { playback.toggle() }.keyboardShortcut(.space, modifiers: [])
            Button("") { if let reel { split(reel, ReelTimeline(reel)) } }.keyboardShortcut("b", modifiers: .command)
            Button("") { startMoment() }.keyboardShortcut("k", modifiers: [])
            Button("") { playback.step(-1) }.keyboardShortcut(",", modifiers: [])
            Button("") { playback.step(1) }.keyboardShortcut(".", modifiers: [])
        }
        .opacity(0).accessibilityHidden(true).allowsHitTesting(false)
    }

    // MARK: Editing

    /// Every change goes through here: one undo step, THE writer.
    func edit(_ change: (inout StudyReel) -> Void) {
        guard let before = reel else { return }
        var after = before
        change(&after)
        guard after != before else { return }
        undo.append(before)
        if undo.count > 50 { undo.removeFirst() }
        redo.removeAll()
        dataManager.setReel(reelId) { $0 = after }
    }

    private func stepUndo() {
        guard let previous = undo.popLast(), let now = reel else { return }
        redo.append(now)
        dataManager.setReel(reelId) { $0 = previous }
    }

    private func stepRedo() {
        guard let next = redo.popLast(), let now = reel else { return }
        undo.append(now)
        dataManager.setReel(reelId) { $0 = next }
    }

    func split(_ reel: StudyReel, _ timeline: ReelTimeline) {
        guard let index = timeline.clipIndex(at: playback.time),
              let at = timeline.filmTime(at: playback.time, in: reel) else { return }
        let id = reel.clips[index].id
        edit { $0 = Reels.splitting(id, at: at, in: $0) }
    }

    func freezeHere(_ reel: StudyReel, _ timeline: ReelTimeline) {
        playback.pause()
        guard let index = timeline.clipIndex(at: playback.time),
              let at = timeline.filmTime(at: playback.time, in: reel) else { return }
        let id = reel.clips[index].id
        var made: UUID?
        edit { r in
            let result = Reels.addingFreeze(at: at, toClip: id, in: r)
            r = result.0
            made = result.1
        }
        if let made {
            selection = .freeze(made)
            if let range = ReelTimeline(dataManager.studyReel(reelId) ?? reel).range(ofFreeze: made) {
                playback.seek(to: range.lowerBound + 0.01)
            }
        }
    }

    private func startMoment() {
        playback.pause()
        momentName = ""
        namingMoment = true
    }

    private func addMoment() {
        let name = momentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let moment = ReelMoment(name: name.isEmpty ? (isChinese ? "标记" : "Moment") : name, time: playback.time)
        edit { $0.moments.append(moment) }
        selection = .moment(moment.id)
    }

    private func toggleLoop(_ reel: StudyReel, _ timeline: ReelTimeline) {
        if playback.loop != nil { playback.loop = nil; return }
        if case .clip(let id) = selection, let i = reel.clips.firstIndex(where: { $0.id == id }) {
            playback.loop = timeline.clipRanges[i]
        } else if let i = timeline.clipIndex(at: playback.time) {
            playback.loop = timeline.clipRanges[i]
        }
        if let loop = playback.loop { playback.seek(to: loop.lowerBound); playback.play() }
    }

    func voiceURL(_ reel: StudyReel) -> URL? {
        guard reel.voice != nil, dataManager.reelVoiceData(reel.id) != nil else { return nil }
        return ReelVoiceFiles.url(reel: reel.id)
    }
}

/// The picture zoomed into a zoom drawing's box while it shows.
struct ReelZoomModifier: ViewModifier {
    let box: CGRect?
    let size: CGSize

    func body(content: Content) -> some View {
        if let box, box.width > 0.02, box.height > 0.02 {
            let scale = min(4, max(1, min(1 / box.width, 1 / box.height)))
            let dx = (0.5 - box.midX) * size.width * scale
            let dy = (0.5 - box.midY) * size.height * scale
            content.scaleEffect(scale).offset(x: dx, y: dy).animation(.easeInOut(duration: 0.35), value: box)
        } else {
            content.animation(.easeInOut(duration: 0.35), value: box)
        }
    }
}

/// Where the cutting screen opens from a reel.
struct ReelCutTarget: Hashable, Identifiable {
    let filmId: UUID
    var at: Double?
    var id: String { filmId.uuidString + "\(at ?? -1)" }
}

/// The reel's name, written when the field is left or Return pressed.
struct ReelTitleField: View {
    let reel: StudyReel
    let commit: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(isChinese ? "剪辑名称" : "Reel name", text: $text)
            .font(.headline)
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .onSubmit { save() }
            .onChange(of: focused) { _, now in if !now { save() } }
            .onAppear { text = reel.title }
            .onChange(of: reel.title) { _, new in if !focused { text = new } }
            .accessibilityIdentifier("reel.title")
    }

    private func save() {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty, clean != reel.title { commit(clean) }
    }
}

// MARK: - A clip's panel

struct ReelClipPanel: View {
    let reel: StudyReel
    let index: Int
    let playback: ReelPlayback
    let edit: ((inout StudyReel) -> Void) -> Void
    let onSplit: () -> Void
    let onFreeze: () -> Void
    let onMoment: () -> Void
    let onRetrim: (ReelClip) -> Void
    let onDelete: () -> Void
    @EnvironmentObject var dataManager: DataManager
    @State private var name = ""

    private var clip: ReelClip { reel.clips[index] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isChinese ? "片段 \(index + 1) / \(reel.clips.count)" : "CLIP \(index + 1) OF \(reel.clips.count)")
                .font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Color.accentColor)
            TextField(isChinese ? "片段名称" : "Clip name", text: $name)
                .font(.headline).textFieldStyle(.roundedBorder)
                .onSubmit { saveName() }
                .accessibilityIdentifier("reel.clip.name")
            Text(sourceLine).font(.footnote).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "速度" : "Speed").font(.footnote).foregroundStyle(.secondary)
                Picker("", selection: Binding(get: { clip.speed }, set: { value in
                    let id = clip.id
                    edit { r in if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].speed = value } }
                })) {
                    ForEach(ReelClip.speeds, id: \.self) { Text(ClipPlayback.speedLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .accessibilityIdentifier("reel.clip.speed")
                Text(isChinese ? "在剪辑中占 \(FilmStudy.label(clip.reelLength))" : "Takes \(FilmStudy.label(clip.reelLength)) on the reel")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle(isChinese ? "录像原声" : "Film sound", isOn: Binding(get: { clip.sound }, set: { value in
                let id = clip.id
                edit { r in if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].sound = value } }
            }))
            .accessibilityIdentifier("reel.clip.sound")
            if let cut = sourceCut, !cut.tags.isEmpty || cut.result != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isChinese ? "归档在" : "Filed under").font(.footnote).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(cut.tags) { FilmTagChip(tag: $0) }
                        if let result = cut.result {
                            Text(result.title(chinese: isChinese)).font(.caption.weight(.bold))
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(Capsule().fill(Color.green.opacity(0.18)))
                        }
                    }
                }
            }
            Divider()
            action(isChinese ? "在播放头处分割" : "Split at the playhead", key: "⌘B", id: "reel.clip.split", run: onSplit)
            action(isChinese ? "在这里定格" : "Freeze here", key: "F", id: "reel.clip.freeze", run: onFreeze)
            action(isChinese ? "添加标记" : "Add a moment", key: "K", id: "reel.clip.moment", run: onMoment)
            if clip.filmId != nil {
                action(isChinese ? "在剪辑页面重新剪" : "Re-trim in the cutting screen", key: nil, id: "reel.clip.retrim") { onRetrim(clip) }
            }
            HStack(spacing: 8) {
                action(isChinese ? "前移" : "Move earlier", key: nil, id: "reel.clip.earlier") {
                    let id = clip.id; edit { $0 = Reels.moving(id, by: -1, in: $0) }
                }
                .disabled(index == 0)
                action(isChinese ? "后移" : "Move later", key: nil, id: "reel.clip.later") {
                    let id = clip.id; edit { $0 = Reels.moving(id, by: 1, in: $0) }
                }
                .disabled(index == reel.clips.count - 1)
            }
            Button(role: .destructive) {
                let id = clip.id
                edit { $0.clips.removeAll { $0.id == id } }
                onDelete()
            } label: {
                Text(isChinese ? "删除片段 · 空隙自动合上" : "Delete clip · the gap closes").frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("reel.clip.delete")
        }
        .onAppear { name = clip.name }
        .onChange(of: clip.id) { _, _ in name = clip.name }
    }

    private var sourceCut: FilmCut? {
        guard let film = clip.filmId, let cut = clip.cutId else { return nil }
        return dataManager.studyFilm(film)?.cut(cut)
    }

    private var sourceLine: String {
        let film = clip.filmId.flatMap { dataManager.studyFilm($0)?.title } ?? (isChinese ? "录像" : "Film")
        return "\(film) · \(FilmStudy.label(clip.start))–\(FilmStudy.label(clip.end))"
    }

    private func saveName() {
        let id = clip.id
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        edit { r in if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].name = clean } }
    }

    private func action(_ title: String, key: String?, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if let key { Text(key).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 12).frame(minHeight: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

// MARK: - A moment's panel

struct ReelMomentPanel: View {
    let moment: ReelMoment
    let edit: ((inout StudyReel) -> Void) -> Void
    let onDelete: () -> Void
    @State private var name = ""
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text((isChinese ? "标记 · " : "MOMENT · ") + FilmStudy.label(moment.time))
                .font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Color.accentColor)
            TextField(isChinese ? "名称" : "Name", text: $name).textFieldStyle(.roundedBorder).onSubmit { save() }
            TextField(isChinese ? "备注" : "Note", text: $note, axis: .vertical).textFieldStyle(.roundedBorder)
                .lineLimit(2...5).onSubmit { save() }
            Button(isChinese ? "保存" : "Save") { save() }.buttonStyle(.bordered)
            Button(role: .destructive) {
                let id = moment.id
                edit { $0.moments.removeAll { $0.id == id } }
                onDelete()
            } label: { Text(isChinese ? "删除标记" : "Delete moment") }
        }
        .onAppear { name = moment.name; note = moment.note ?? "" }
        .onChange(of: moment.id) { _, _ in name = moment.name; note = moment.note ?? "" }
    }

    private func save() {
        let id = moment.id
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
        edit { r in
            if let i = r.moments.firstIndex(where: { $0.id == id }) {
                if !n.isEmpty { r.moments[i].name = n }
                r.moments[i].note = t.isEmpty ? nil : t
            }
        }
    }
}

// MARK: - Adding clips

/// Films and the clips cut from them: tap a clip to put it at the end of the
/// reel; "Cut a new clip" opens the film's cutting screen.
struct ReelAddClipsSheet: View {
    let reelId: UUID
    let cut: (ReelCutTarget) -> Void
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let films = dataManager.studyFilms
                if films.isEmpty {
                    Text(isChinese ? "还没有录像。先在录像研究首页导入一段。" : "No films yet. Import one on the Film Study home first.")
                        .foregroundStyle(.secondary)
                }
                ForEach(films) { film in
                    Section(film.title) {
                        ForEach(film.cutsInOrder) { item in
                            let added = dataManager.studyReel(reelId)?.clips.contains { $0.cutId == item.id } ?? false
                            Button {
                                let clip = ReelClip(cut: item, of: film)
                                dataManager.setReel(reelId) { $0.clips.append(clip) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.trimmedName ?? (isChinese ? "片段" : "Clip")).foregroundStyle(.primary)
                                        Text("\(FilmStudy.label(item.start))–\(FilmStudy.label(item.end))")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                                        .foregroundStyle(added ? Color.green : Color.accentColor)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("reel.add.cut")
                        }
                        Button { cut(ReelCutTarget(filmId: film.id, at: nil)) } label: {
                            Label(isChinese ? "从这段录像剪一个新片段…" : "Cut a new clip from this film…", systemImage: "scissors")
                        }
                        .accessibilityIdentifier("reel.add.cutNew")
                    }
                }
            }
            .navigationTitle(isChinese ? "添加片段" : "Add clips")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
        }
        .presentationSizing(.page)
    }
}

// MARK: - The timeline

struct ReelTimelineView: View {
    let reel: StudyReel
    let timeline: ReelTimeline
    let playback: ReelPlayback
    @Binding var selection: ReelSelection
    @Binding var pixelsPerSecond: CGFloat
    let onTrim: (UUID, Double, Double) -> Void
    let onMoveDrawing: (UUID, Double, Double) -> Void
    @State private var trimDrag: (id: UUID, edge: Edge, start: Double, end: Double)?
    @State private var drawDrag: (id: UUID, start: Double, end: Double)?
    @State private var zoom: CGFloat = 1

    private enum Edge { case start, end }

    private let header: CGFloat = 84
    private let rows: (ruler: CGFloat, moments: CGFloat, draw: CGFloat, film: CGFloat, voice: CGFloat) = (22, 28, 60, 58, 32)

    var body: some View {
        GeometryReader { geo in
            let available = max(100, geo.size.width - header - 24)
            let fitted = available / CGFloat(max(1, timeline.duration))
            let pps = max(8, fitted * zoom)
            let width = max(available, CGFloat(timeline.duration) * pps + 24)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Button { zoom = max(1, zoom / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
                            .accessibilityLabel(isChinese ? "缩小时间线" : "Zoom out")
                        Button { zoom = min(12, zoom * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
                            .accessibilityLabel(isChinese ? "放大时间线" : "Zoom in")
                    }
                    .font(.caption).buttonStyle(.plain).foregroundStyle(.secondary)
                    .frame(height: rows.ruler)
                    rowTitle(isChinese ? "标记" : "MOMENTS", rows.moments)
                    rowTitle(isChinese ? "标注" : "DRAW", rows.draw)
                    rowTitle(isChinese ? "录像" : "FILM", rows.film)
                    rowTitle(isChinese ? "旁白" : "VOICE", rows.voice)
                }
                .frame(width: header)
                ScrollView(.horizontal, showsIndicators: true) {
                    lanes(pps: pps)
                        .frame(width: width, alignment: .leading)
                        .padding(.trailing, 12)
                }
                .scrollIndicators(.visible)
            }
            .onAppear { pixelsPerSecond = pps }
            .onChange(of: pps) { _, new in pixelsPerSecond = new }
        }
        .padding(.vertical, 8)
        .filmGlass(.regular, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reel.timeline")
    }

    private func rowTitle(_ text: String, _ height: CGFloat) -> some View {
        Text(text).font(.system(size: 10.5, weight: .bold)).tracking(0.8).foregroundStyle(.secondary)
            .frame(height: height, alignment: .center).padding(.leading, 14)
    }

    @ViewBuilder
    private func lanes(pps: CGFloat) -> some View {
        let x: (Double) -> CGFloat = { CGFloat($0) * pps }
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ruler(pps: pps)
                momentLane(pps: pps).frame(height: rows.moments)
                drawLane(pps: pps).frame(height: rows.draw)
                filmLane(pps: pps).frame(height: rows.film)
                voiceLane(pps: pps).frame(height: rows.voice)
            }
            // The playhead.
            Rectangle().fill(Color.primary).frame(width: 2)
                .frame(height: rows.ruler + rows.moments + rows.draw + rows.film + rows.voice)
                .offset(x: x(playback.time) - 1)
                .allowsHitTesting(false)
            RoundedRectangle(cornerRadius: 3).fill(Color.primary).frame(width: 14, height: 10)
                .offset(x: x(playback.time) - 7, y: 6)
                .allowsHitTesting(false)
        }
    }

    private func ruler(pps: CGFloat) -> some View {
        let step: Double = pps > 60 ? 1 : (pps > 20 ? 5 : (pps > 6 ? 15 : 60))
        let marks = Array(stride(from: 0.0, through: max(0, timeline.duration), by: step))
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(marks, id: \.self) { t in
                Text(FilmStudy.length(t)).font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
                    .offset(x: CGFloat(t) * pps, y: 4)
            }
        }
        .frame(height: rows.ruler)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            playback.pause()
            playback.seek(to: Double(value.location.x / pps))
        })
        .accessibilityLabel(isChinese ? "时间标尺" : "Time ruler")
    }

    private func momentLane(pps: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(reel.moments) { moment in
                Button {
                    selection = .moment(moment.id)
                    playback.pause()
                    playback.seek(to: moment.time)
                } label: {
                    Text(moment.name).font(.caption.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(RoundedRectangle(cornerRadius: 6).fill(selection == .moment(moment.id) ? Color.accentColor.opacity(0.35) : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .offset(x: CGFloat(moment.time) * pps, y: 3)
                .accessibilityIdentifier("reel.moment.chip")
            }
        }
    }

    private func drawLane(pps: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            // Freeze stops.
            ForEach(Array(reel.clips.enumerated()), id: \.element.id) { _, clip in
                ForEach(clip.freezes) { freeze in
                    if let range = timeline.range(ofFreeze: freeze.id) {
                        let on = selection == .freeze(freeze.id)
                        Button {
                            selection = .freeze(freeze.id)
                            playback.pause()
                            playback.seek(to: range.lowerBound + 0.01)
                        } label: {
                            HStack(spacing: 4) {
                                Text(isChinese ? "定格" : "Freeze").font(.caption2.weight(.bold))
                                Text(String(format: "%.1f s · %d", freeze.hold, freeze.drawings.count)).font(.caption2)
                            }
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(Color.black)
                            .frame(width: max(30, CGFloat(range.upperBound - range.lowerBound) * pps), height: 26)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.yellow))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.white : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .offset(x: CGFloat(range.lowerBound) * pps, y: 2)
                        .accessibilityIdentifier("reel.freeze.block")
                    }
                }
            }
            // Drawings over the moving film, on the lower row.
            ForEach(reel.drawings) { d in
                let start = drawDrag?.id == d.id ? drawDrag!.start : (d.start ?? 0)
                let end = drawDrag?.id == d.id ? drawDrag!.end : (d.end ?? start + 2)
                let on = selection == .drawing(d.id)
                let color = Color(hex: d.color)
                Text(d.title(chinese: isChinese)).font(.caption.weight(.bold)).lineLimit(1)
                    .foregroundStyle(color)
                    .padding(.horizontal, 6)
                    .frame(width: max(24, CGFloat(end - start) * pps), height: 26)
                    .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.2)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.white : color.opacity(0.45), lineWidth: on ? 2 : 1))
                    .offset(x: CGFloat(start) * pps, y: 31)
                    .onTapGesture { selection = .drawing(d.id); playback.pause(); playback.seek(to: start) }
                    .gesture(DragGesture(minimumDistance: 6).onChanged { value in
                        let shift = Double(value.translation.width / pps)
                        let length = (d.end ?? (d.start ?? 0) + 2) - (d.start ?? 0)
                        let s = min(max(0, (d.start ?? 0) + shift), max(0, timeline.duration - length))
                        drawDrag = (d.id, s, s + length)
                    }.onEnded { _ in
                        if let drag = drawDrag { onMoveDrawing(drag.id, drag.start, drag.end) }
                        drawDrag = nil
                    })
                    .accessibilityIdentifier("reel.drawing.block")
            }
        }
    }

    private func filmLane(pps: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(reel.clips.enumerated()), id: \.element.id) { index, clip in
                let range = timeline.clipRanges[index]
                let on = selection == .clip(clip.id)
                ReelClipBlock(clip: clip, width: max(8, CGFloat(range.upperBound - range.lowerBound) * pps - 2), selected: on)
                    .offset(x: CGFloat(range.lowerBound) * pps + 1, y: 2)
                    .onTapGesture {
                        selection = .clip(clip.id)
                        if !(playback.time >= range.lowerBound && playback.time < range.upperBound) {
                            playback.pause()
                            playback.seek(to: range.lowerBound)
                        }
                    }
                    .accessibilityIdentifier("reel.clip.block")
                // Freezes inside the clip, hatched.
                ForEach(clip.freezes) { freeze in
                    if let f = timeline.range(ofFreeze: freeze.id) {
                        Rectangle()
                            .fill(.linearGradient(colors: [Color.yellow.opacity(0.45), Color.black.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: max(4, CGFloat(f.upperBound - f.lowerBound) * pps), height: 54)
                            .overlay(Image(systemName: "pause.fill").font(.caption2).foregroundStyle(.white.opacity(0.8)))
                            .offset(x: CGFloat(f.lowerBound) * pps, y: 2)
                            .allowsHitTesting(false)
                    }
                }
                // Trim handles on the selected clip.
                if on {
                    trimHandle(clip: clip, edge: .start, pps: pps).offset(x: CGFloat(range.lowerBound) * pps - 6, y: 2)
                    trimHandle(clip: clip, edge: .end, pps: pps).offset(x: CGFloat(range.upperBound) * pps - 6, y: 2)
                }
            }
        }
    }

    private func trimHandle(clip: ReelClip, edge: Edge, pps: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Color.yellow)
            .frame(width: 12, height: 54)
            .overlay(Capsule().fill(Color.black.opacity(0.7)).frame(width: 2, height: 18))
            .contentShape(Rectangle().inset(by: -8))
            .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                let filmShift = Double(value.translation.width / pps) * clip.safeSpeed
                var s = clip.start, e = clip.end
                if edge == .start { s = min(max(0, clip.start + filmShift), clip.end - FilmStudy.shortest) }
                else {
                    let top = clip.filmId.flatMap { FilmStudyStore.shared.film($0)?.duration } ?? .greatestFiniteMagnitude
                    e = max(min(top > 0 ? top : .greatestFiniteMagnitude, clip.end + filmShift), clip.start + FilmStudy.shortest)
                }
                trimDrag = (clip.id, edge, s, e)
            }.onEnded { _ in
                if let drag = trimDrag { onTrim(drag.id, drag.start, drag.end) }
                trimDrag = nil
            })
            .accessibilityLabel(edge == .start ? (isChinese ? "片段开始" : "Clip start") : (isChinese ? "片段结束" : "Clip end"))
            .accessibilityIdentifier(edge == .start ? "reel.trim.start" : "reel.trim.end")
    }

    private func voiceLane(pps: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let voice = reel.voice {
                let on = selection == .voice
                HStack(spacing: 6) {
                    Text(isChinese ? "旁白" : "Voice-over").font(.caption2.weight(.bold)).foregroundStyle(Color.green)
                        .padding(.horizontal, 6)
                    Spacer(minLength: 0)
                }
                .frame(width: max(30, CGFloat(voice.length) * pps), height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.green.opacity(0.22)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? Color.white : Color.green.opacity(0.6), lineWidth: on ? 2 : 1))
                .offset(x: CGFloat(voice.start) * pps, y: 4)
                .onTapGesture { selection = .voice }
                .accessibilityIdentifier("reel.voice.block")
            }
        }
    }
}

/// A clip on the film lane: its picture, name, film time and speed.
private struct ReelClipBlock: View {
    let clip: ReelClip
    let width: CGFloat
    let selected: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.6, green: 0.42, blue: 0.25), Color(red: 0.5, green: 0.34, blue: 0.2)],
                           startPoint: .top, endPoint: .bottom)
            if let asset = PhotoVault.assets(for: [clip.media]).first?.asset {
                VaultThumbnail(asset: asset, side: 160).opacity(0.55)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(clip.name.isEmpty ? (isChinese ? "片段" : "Clip") : clip.name)
                    .font(.caption.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 0)
                Text(FilmStudy.label(clip.start)).font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.85))
            }
            .padding(6)
            if clip.speed != 1 {
                Text(ClipPlayback.speedLabel(clip.speed)).font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 4).background(RoundedRectangle(cornerRadius: 4).fill(.black.opacity(0.65)))
                    .padding(5)
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: width, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Color.yellow : .clear, lineWidth: 2.5))
        .contentShape(Rectangle())
    }
}

// MARK: - The phone: watch a reel

/// The bare minimum on the iPhone: watch, step frames, slow down, moments,
/// cut a clip from the film under the playhead, send.
struct ReelWatchScreen: View {
    let reelId: UUID
    @EnvironmentObject var dataManager: DataManager
    @State private var playback = ReelPlayback()
    @State private var cutting: ReelCutTarget?
    @State private var namingMoment = false
    @State private var momentName = ""
    @State private var rate: Float = 1
    @State private var sending = false

    private var reel: StudyReel? { dataManager.studyReel(reelId) }

    var body: some View {
        ScrollView {
            if let reel {
                let timeline = ReelTimeline(reel)
                VStack(alignment: .leading, spacing: 12) {
                    Text(watchCounts(reel, timeline)).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16)
                    ZStack {
                        Color.black
                        GeometryReader { geo in
                            ZStack {
                                PlayerSurface(player: playback.player)
                                ReelDrawingOverlay(items: Reels.visible(at: playback.time, in: reel, timeline: timeline).filter { $0.drawing.kind != .zoom })
                            }
                            .modifier(ReelZoomModifier(box: Reels.zoom(at: playback.time, in: reel, timeline: timeline), size: geo.size))
                        }
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture { playback.toggle() }
                    }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    ClipScrubBar(time: playback.time, duration: playback.duration, ticks: reel.moments.map(\.time)) { t in
                        playback.pause(); playback.seek(to: t)
                    }
                    .padding(.horizontal, 16)
                    HStack {
                        Text(FilmStudy.label(playback.time)).monospacedDigit()
                        Spacer()
                        Text(FilmStudy.label(playback.duration)).monospacedDigit()
                    }
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16)
                    HStack(spacing: 12) {
                        Menu {
                            ForEach([Float(0.25), 0.5, 1], id: \.self) { r in
                                Button(ClipPlayback.speedLabel(Double(r))) { rate = r; if playback.isPlaying { playback.player.rate = r } }
                            }
                        } label: {
                            Text(ClipPlayback.speedLabel(Double(rate))).font(.footnote.weight(.bold)).frame(width: 46, height: 40)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
                        }
                        RepeatStepButton(symbol: "backward.frame.fill", label: isChinese ? "后退一帧" : "Back one frame",
                                         identifier: "reel.watch.back") { playback.step(-1) }
                        Button {
                            playback.toggle()
                            if playback.isPlaying { playback.player.rate = rate }
                        } label: {
                            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").font(.title3).foregroundStyle(.white)
                                .frame(width: 64, height: 46).background(RoundedRectangle(cornerRadius: 13).fill(Color.accentColor))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.play")
                        RepeatStepButton(symbol: "forward.frame.fill", label: isChinese ? "前进一帧" : "Forward one frame",
                                         identifier: "reel.watch.forward") { playback.step(1) }
                        Button { toggleLoop(timeline) } label: {
                            Image(systemName: "repeat").frame(width: 44, height: 40)
                                .foregroundStyle(playback.loop != nil ? Color.white : Color.primary)
                                .background(RoundedRectangle(cornerRadius: 10).fill(playback.loop != nil ? Color.accentColor : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isChinese ? "循环这个片段" : "Loop this clip")
                    }
                    .frame(maxWidth: .infinity)
                    HStack(spacing: 8) {
                        Button { cutHere(reel, timeline) } label: {
                            Text(isChinese ? "在这里剪片段" : "Cut a clip here").font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(Color.yellow)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.yellow.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.cut")
                        Button { playback.pause(); momentName = ""; namingMoment = true } label: {
                            Text(isChinese ? "+ 标记" : "+ Moment").font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.moment")
                    }
                    .padding(.horizontal, 16)
                    if !reel.moments.isEmpty {
                        Text(isChinese ? "标记" : "MOMENTS").font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                        VStack(spacing: 0) {
                            ForEach(reel.moments.sorted { $0.time < $1.time }) { moment in
                                Button { playback.pause(); playback.seek(to: moment.time) } label: {
                                    HStack(spacing: 10) {
                                        Text(FilmStudy.label(moment.time)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                                            .frame(width: 58, alignment: .leading)
                                        Text(moment.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 12).frame(minHeight: 46)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .filmGlass(.regular, in: .rect(cornerRadius: 12))
                        .padding(.horizontal, 16)
                    }
                    Text(isChinese ? "在 iPhone 上：观看、逐帧、慢放、标记、剪片段并归档、发送。时间线、标注和旁白在 iPad 和 Mac 上。"
                                   : "On iPhone: watch, step frames, slow down, moments, cut a clip and file it, send. The timeline, drawing and voice-over are on iPad and Mac.")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)
                .task(id: reel) { await playback.load(reel, voice: voiceURL(reel)) }
            }
        }
        .filmRoomPage()
        .navigationTitle(reel?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $cutting) { target in
            FilmCutScreen(filmId: target.filmId, reelId: reelId, startAt: target.at)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { sending = true } label: { Text(isChinese ? "发送剪辑…" : "Send reel…") }
                    .disabled(reel?.clips.isEmpty ?? true)
                    .accessibilityIdentifier("reel.send")
            }
        }
        .sheet(isPresented: $sending) { ReelSendSheet(reelId: reelId).environmentObject(dataManager) }
        .alert(isChinese ? "标记" : "Moment", isPresented: $namingMoment) {
            TextField(isChinese ? "名称" : "Name", text: $momentName)
            Button(isChinese ? "添加" : "Add") {
                let name = momentName.trimmingCharacters(in: .whitespacesAndNewlines)
                let t = playback.time
                dataManager.setReel(reelId) { $0.moments.append(ReelMoment(name: name.isEmpty ? (isChinese ? "标记" : "Moment") : name, time: t)) }
            }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
        }
        .onDisappear { playback.stop() }
    }

    private func watchCounts(_ reel: StudyReel, _ timeline: ReelTimeline) -> String {
        isChinese ? "\(reel.clips.count) 个片段 · \(FilmStudy.length(timeline.duration))"
                  : "\(reel.clips.count) \(reel.clips.count == 1 ? "clip" : "clips") · \(FilmStudy.length(timeline.duration))"
    }

    private func toggleLoop(_ timeline: ReelTimeline) {
        if playback.loop != nil { playback.loop = nil; return }
        if let i = timeline.clipIndex(at: playback.time) { playback.loop = timeline.clipRanges[i] }
    }

    private func cutHere(_ reel: StudyReel, _ timeline: ReelTimeline) {
        playback.pause()
        guard let i = timeline.clipIndex(at: playback.time), let film = reel.clips[i].filmId else { return }
        cutting = ReelCutTarget(filmId: film, at: timeline.filmTime(at: playback.time, in: reel))
    }

    private func voiceURL(_ reel: StudyReel) -> URL? {
        guard reel.voice != nil, dataManager.reelVoiceData(reel.id) != nil else { return nil }
        return ReelVoiceFiles.url(reel: reel.id)
    }
}
