import SwiftUI
import AVFoundation

// THE FILM DESK'S REEL VIEW (Direction B step 5 — sheets B6, L1, L2, L3): a
// reel in the same window as its films. The picture with the reel's marks
// (drawn as the old editor draws them — marking up comes in step 6), the top
// bar (title, Film | Reel, undo, redo, More, Send), the pill (play, time,
// Loop; a "Frozen" readout while a stop holds; Add Clips on an empty reel),
// and the REEL STRIP. A clip selected opens its card: speed ⅛×–2×, film sound,
// Split ⌘B, Re-trim in Film, the bin. Every change goes through `edit` — one
// undo step, the reel's one writer — exactly as the old editor's.
// Keys: Space / K play, , . a frame, ⌘B split, ⌘Z ⇧⌘Z, ⌥← ⌥→ move the clip,
// [ ] trim it to the playhead, ⌘L loop, ↑ ↓ the clip before / after, ⌫ delete
// it, esc lets it go.

struct FilmDeskReel: View {
    let reelId: UUID
    let fullScreen: Bool
    /// Film | Reel → Film: the film under the playhead at that frame (nil when
    /// there is none — an empty reel).
    let showFilm: ((UUID, Double, UUID?) -> Void)?
    @Binding var undo: [StudyReel]
    @Binding var redo: [StudyReel]
    @EnvironmentObject var data: DataManager
    @Environment(\.dismiss) var dismiss

    @State var playback = ReelPlayback()
    @State var chrome = FilmDeskChrome()
    /// What is selected: a clip, a stop, a mark, a moment (step 6).
    @State var selection: ReelSelection = .none
    /// The clip selected, when it is one.
    var selected: UUID? {
        get { if case .clip(let id) = selection { return id } else { return nil } }
        nonmutating set { selection = newValue.map { .clip($0) } ?? .none }
    }
    // Marking up (step 6).
    @State var tool: ReelDrawTool?
    /// A follow running: how far it got (0…1).
    @State var following: Double?
    @State var followNote: String?
    @State var inkColor = ReelColors.yellow
    @State var arrowKind: ReelArrowKind = .cut
    @State var moveOrigin: ReelDrawing?
    /// Where a drag on the picture (off every mark) started scrubbing from.
    @State var scrubFrom: Double?
    @State var markText = ""
    @State var momentName = ""
    @State var momentNote = ""
    @FocusState var wordsFocused: Bool
    @State var drewDemo = false
    // The voice-over (step 7).
    @State var recorder = ReelVoiceRecorder()
    @State var micRefused = false
    @State var confirmRerecord = false
    @State var name = ""
    @State var addingClips = false
    @State var sending = false
    @State var exporting = false
    @State var renaming = false
    @State private var sideDock = false
    @State var confirmDelete = false
    @FocusState var focused: Bool
    @FocusState var nameFocused: Bool

    var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    var reel: StudyReel? { data.studyReel(reelId) }
    var selectedIndex: Int? { selected.flatMap { id in reel?.clips.firstIndex { $0.id == id } } }
    var cardOpen: Bool { selection != .none || renaming }
    var showing: Bool { chrome.visible || cardOpen || playback.loading }

    var body: some View {
        Group {
            if let reel {
                desk(reel, ReelTimeline(reel))
            } else {
                ZStack {
                    Color.black
                    FilmDeskMessage(title: tr("This Reel Was Deleted", "剪辑已删除"), symbol: "film.stack")
                }
            }
        }
        // The iPad: the on-screen keyboard still pushes the dock up.
        .ignoresSafeArea(FilmDeskPlatform.touch ? .container : .all)
        .frame(minWidth: FilmDeskPlatform.touch ? nil : 900, minHeight: FilmDeskPlatform.touch ? nil : 560)
        .navigationTitle(reel?.title ?? tr("Reel", "剪辑"))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onContinuousHover { _ in chrome.poke() }
        .onChange(of: cardOpen) { _, open in chrome.pinned = open }
        .onChange(of: selected) { _, _ in
            if let i = selectedIndex, let reel { name = reel.clips[i].name }
        }
        .onChange(of: selection) { old, new in selectionChanged(from: old, to: new) }
        .onChange(of: playback.isPlaying) { _, playing in if playing { tool = nil } }
        .background { shortcuts }
        .sheet(isPresented: $addingClips) {
            ReelAddClipsSheet(reelId: reelId) { target in
                addingClips = false
                // Cut a new clip from that film, in the Film view, onto this reel.
                showFilm?(target.filmId, target.at ?? 0, nil)
            }
            .environmentObject(data)
        }
        .sheet(isPresented: $sending) { ReelSendSheet(reelId: reelId).environmentObject(data) }
        .sheet(isPresented: $exporting) { ReelExportSheet(reelId: reelId).environmentObject(data) }
        .confirmationDialog(tr("Delete this reel?", "删除这个剪辑？"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete", "删除"), role: .destructive) {
                let store = data
                if let removed = store.removeReel(reelId) {
                    MediaUndoCenter.shared.offer(tr("Reel deleted", "剪辑已删除")) { store.restoreReel(removed) }
                }
                dismiss()
            }
        } message: {
            Text(tr("The films and their clips stay; copies already sent stay where they went. Undo brings it back.",
                    "录像和已剪的片段都保留；已发送的副本留在原处。撤销可恢复。"))
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 1120 } action: { sideDock = $0 }
        .onAppear { focused = true }
        .onDisappear {
            commitName()
            if recorder.isRecording { _ = recorder.stop() }
            playback.stop()
        }
        .confirmationDialog(tr("Replace the voice-over?", "替换旁白？"), isPresented: $confirmRerecord, titleVisibility: .visible) {
            Button(tr("Record Again", "重新录制"), role: .destructive) { if let reel { startRecording(reel) } }
        } message: {
            Text(tr("A reel has one voice-over; the new one replaces it.", "一个剪辑只有一段旁白，新的会替换它。"))
        }
        .focusedSceneValue(\.filmDesk, menuActions)
        .accessibilityIdentifier("filmDesk.reelView")
    }

    // MARK: - Layout

    func desk(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        ZStack {
            Color.black
            picture(reel, timeline)
            if showing {
                VStack(spacing: 0) {
                    topBar(reel, timeline).transition(.opacity).modifier(RecordingDim(on: recorder.isRecording))
                    Spacer(minLength: 0)
                }
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if showing {
                    VStack(spacing: 8) {
                        Group {
                            if renaming { renameCard(reel) }
                            else if let i = selectedIndex {
                                clipCard(reel, timeline, index: i)
                                    .frame(maxWidth: .infinity, alignment: sideDock ? .leading : .center)
                            }
                            else { markupCard(reel, timeline) }
                        }
                        .modifier(RecordingDim(on: recorder.isRecording))
                        if recorder.isRecording { recordingLine }
                        if micRefused { micMessage }
                        pill(reel, timeline)
                    }
                    .padding(.bottom, 104 - 32 - FilmDeskReelStrip.height)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
                }
                FilmDeskReelStrip(reel: reel, timeline: timeline, time: playback.time, selected: selected, thin: !showing,
                                  filmLength: { data.studyFilm($0)?.duration },
                                  seek: { t in playback.pause(); playback.seek(to: t); chrome.poke() },
                                  select: { id in commitName(); selected = id },
                                  trim: { id, s, e in edit { r in
                                      if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].start = s; r.clips[i].end = e }
                                  } },
                                  move: { id, to in edit { $0 = Reels.moving(id, to: to, in: $0) } },
                                  addClips: { addingClips = true },
                                  selectedOther: selectedOtherId,
                                  selectFreeze: { id in commitName(); selection = .freeze(id) },
                                  selectMoment: { id in
                                      commitName(); selection = .moment(id)
                                      if let m = reel.moments.first(where: { $0.id == id }) { playback.pause(); playback.seek(to: m.time) }
                                  },
                                  selectMark: { id in
                                      commitName(); selection = .drawing(id)
                                      if let s = Reels.drawing(id, in: reel)?.start { playback.pause(); playback.seek(to: s) }
                                  },
                                  voiceSelected: selection == .voice,
                                  selectVoice: { commitName(); selection = .voice },
                                  recording: recorder.isRecording ? recorder.started...max(recorder.started, playback.time) : nil,
                                  personKey: { clip in
                                      guard let f = clip.filmId, let c = clip.cutId, let cut = data.studyFilm(f)?.cut(c) else { return nil }
                                      return (cut.credits?.first?.player ?? cut.players?.first)?.uuidString
                                  })
                    .modifier(RecordingDim(on: recorder.isRecording))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
            }
        }
        .task(id: reel) {
            await playback.load(reel, voice: voiceURL(reel))
            #if DEBUG
            // HOOPWISE_FILM_REEL_AT=<s> seeks there; HOOPWISE_FILM_REEL_CLIP=<n> selects clip n.
            let env = ProcessInfo.processInfo.environment
            if let at = env["HOOPWISE_FILM_REEL_AT"].flatMap(Double.init) { playback.seek(to: at) }
            if let n = env["HOOPWISE_FILM_REEL_CLIP"].flatMap(Int.init), reel.clips.indices.contains(n - 1), selected == nil {
                selected = reel.clips[n - 1].id
            }
            // HOOPWISE_FILM_REEL_SELECT=freeze|mark|moment selects the first one;
            // HOOPWISE_FILM_REEL_TOOL=arrow|circle|… picks a tool;
            // HOOPWISE_FILM_REEL_DRAW=1 draws an arrow at the playhead (pause and draw).
            if selection == .none, let what = env["HOOPWISE_FILM_REEL_SELECT"] {
                switch what {
                case "freeze": if let f = reel.clips.flatMap(\.freezes).first { selection = .freeze(f.id) }
                case "mark": if let d = reel.clips.flatMap(\.freezes).flatMap(\.drawings).first ?? reel.drawings.first { selection = .drawing(d.id) }
                case "moment": if let m = reel.moments.first { selection = .moment(m.id) }
                default: break
                }
            }
            if tool == nil, let t = env["HOOPWISE_FILM_REEL_TOOL"].flatMap(ReelDrawTool.init(rawValue:)) { tool = t }
            if env["HOOPWISE_FILM_REEL_DRAW"] != nil, !drewDemo {
                drewDemo = true
                place(ReelDrawing(kind: .arrow, points: [ReelPoint(0.3, 0.7), ReelPoint(0.5, 0.45), ReelPoint(0.75, 0.3)],
                                  color: ReelColors.blue, arrow: .pass), reel: reel, timeline: ReelTimeline(reel))
            }
            #endif
        }
    }

    func picture(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        let items = Reels.visible(at: playback.time, in: reel, timeline: timeline, editing: !playback.isPlaying)
        let zoom = Reels.zoom(at: playback.time, in: reel, timeline: timeline)
        return GeometryReader { geo in
            ZStack {
                ZStack {
                    PlayerSurface(player: playback.player)
                    ReelDrawingOverlay(items: items.filter { $0.drawing.kind != .zoom || tool != nil }, selected: selectedDrawingId)
                }
                .modifier(ReelZoomModifier(box: tool == nil ? zoom : nil, size: geo.size))
                .clipped()
                // Paused: draw with the tool in hand; without one, a click on a
                // mark selects it, a drag moves it, a click elsewhere plays.
                if !playback.isPlaying, !reel.clips.isEmpty {
                    drawingInput(reel, timeline, items: items)
                }
            }
            .aspectRatio(playback.aspect, contentMode: .fit)
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { FilmDeskPlatform.toggleFullScreen() }
            .onTapGesture {
                // The iPad: a tap shows or hides the controls; the Mac plays.
                if FilmDeskPlatform.touch { chrome.toggle() } else { playback.toggle(); chrome.poke() }
                focused = true
            }
            // Playing, a sideways drag scrubs (DragScrub); paused, the
            // markup input above takes the drag and scrubs off the marks.
            .scrubsOnDrag(.reel(playback), allowed: { playback.isPlaying || reel.clips.isEmpty }) { chrome.poke() }
            .modifier(PictureMenu(on: !FilmDeskPlatform.touch) { pictureMenu(reel, timeline) })
        }
        .overlay(alignment: .top) { followBadge }
        .overlay(alignment: .trailing) {
            if !playback.isPlaying, !reel.clips.isEmpty, showing, !recorder.isRecording {
                toolRail.padding(.trailing, 20).transition(.opacity)
            }
        }
        .overlay {
            if reel.clips.isEmpty {
                FilmDeskMessage(title: tr("Add Clips", "添加片段"),
                                detail: tr("A reel is clips end to end, from any film.", "剪辑是首尾相连的片段，可以来自任何录像。"))
                    .allowsHitTesting(false)
            } else if playback.missing > 0 {
                FilmDeskMessage(title: FilmDeskPlatform.touch
                                    ? tr("\(playback.missing) clips' films are not on this iPad yet", "有 \(playback.missing) 个片段的录像还不在这台 iPad 上")
                                    : tr("\(playback.missing) clips' films are not in Photos on this Mac",
                                         "有 \(playback.missing) 个片段的录像不在这台 Mac 的照片中"),
                                symbol: "icloud.and.arrow.down")
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("filmDesk.reel.picture")
    }

    func topBar(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        let under = FilmDeskReelRules.filmUnder(playback.time, in: reel, timeline: timeline)
            ?? reel.clips.first.flatMap { c in c.filmId.map { ($0, c.start) } }
        return FilmDeskTopBar(title: reel.title,
                              detail: FilmDeskReelRules.detail(reel, duration: timeline.duration, chinese: zh),
                              view: .reel,
                              leadingInset: FilmDeskPlatform.touch || fullScreen ? 0 : 64,
                              film: under.flatMap { u in showFilm.map { show in { commitName(); playback.pause(); show(u.film, u.at, nil) } } },
                              detailTap: { renaming = true },
                              back: FilmDeskPlatform.touch ? { dismiss() } : nil) {
            FilmDeskRoundButton(symbol: "arrow.uturn.backward", help: tr("Undo  ⌘Z", "撤销  ⌘Z"), id: "filmDesk.reel.undo") { stepUndo() }
                .opacity(undo.isEmpty ? 0.4 : 1).disabled(undo.isEmpty)
            FilmDeskRoundButton(symbol: "arrow.uturn.forward", help: tr("Redo  ⇧⌘Z", "重做  ⇧⌘Z"), id: "filmDesk.reel.redo") { stepRedo() }
                .opacity(redo.isEmpty ? 0.4 : 1).disabled(redo.isEmpty)
            moreMenu
            Button { sending = true } label: {
                Text(tr("Send", "发送"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).frame(height: 32)
                    .background(FilmDeskInk.act, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(reel.clips.isEmpty)
            .accessibilityIdentifier("filmDesk.reel.send")
        }
        .background(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 96).allowsHitTesting(false)
        }
    }

    var moreMenu: some View {
        Menu {
            Button(tr("Add Clips…", "添加片段…")) { addingClips = true }
            Button(tr("Export…", "导出…")) { exporting = true }
            Button(tr("Rename Reel…", "重命名剪辑…")) { renaming = true }
            if FilmDeskPlatform.touch, let reel, !reel.clips.isEmpty {
                // No right-click or keys by touch: the picture's menu is here.
                Divider()
                let timeline = ReelTimeline(reel)
                Button(tr("Freeze Here", "在这里定格")) { freezeHere(reel, timeline) }
                Button(tr("Name This Moment", "标记这一刻")) { addMoment() }
                Button(tr("Line", "直线")) { playback.pause(); tool = .line }
                Button(tr("Zoom In Here", "在这里放大")) { playback.pause(); tool = .zoom }
            }
            Divider()
            Button(tr("Delete Reel…", "删除剪辑…"), role: .destructive) { confirmDelete = true }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .filmDeskGlass(Circle())
        .help(tr("More", "更多"))
        .accessibilityIdentifier("filmDesk.reel.more")
    }

    func pill(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        FilmDeskPill(isPlaying: playback.isPlaying, time: playback.time, duration: playback.duration, speed: nil,
                     togglePlay: { playback.toggle(); chrome.poke() }) {
            if recorder.isRecording {
                Button { stopRecording() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "stop.fill")
                        Text(tr("Stop", "停止"))
                        if !FilmDeskPlatform.touch { Text(tr("Space", "空格")).foregroundStyle(.white.opacity(0.6)) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 34)
                    .background(FilmDeskInk.stop, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("filmDesk.reel.stop")
            } else if reel.clips.isEmpty {
                FilmDeskActionButton(action: .addClip) { addingClips = true }
            } else {
                if let held = timeline.freeze(at: playback.time) {
                    Text(String(format: zh ? "定格 · %.1f 秒" : "Frozen · %.1f s", held.end - held.start))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(FilmDeskInk.freeze)
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(FilmDeskInk.freeze.opacity(0.16), in: Capsule())
                        .accessibilityIdentifier("filmDesk.reel.frozen")
                }
                Button { toggleLoop(reel, timeline) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "repeat")
                        Text(tr("Loop", "循环"))
                        if !FilmDeskPlatform.touch { Text("⌘L").foregroundStyle(.white.opacity(0.45)) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(playback.loop != nil ? Color.black : .white)
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(playback.loop != nil ? FilmDeskInk.here : Color.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("filmDesk.reel.loop")
                Button { record(reel) } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(FilmDeskInk.stop)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help(tr("Record a voice-over from the playhead  R", "从播放头录旁白  R"))
                .accessibilityLabel(tr("Record a voice-over", "录旁白"))
                .accessibilityIdentifier("filmDesk.reel.mic")
            }
        }
    }

    // MARK: - Cards

    func clipCard(_ reel: StudyReel, _ timeline: ReelTimeline, index: Int) -> some View {
        let clip = reel.clips[index]
        let source = clip.filmId.flatMap { data.studyFilm($0) }
        let sourceLine = (source.map { $0.game != nil ? data.sessionFilmTitle($0, chinese: zh) : $0.title } ?? tr("Film", "录像"))
            + " · " + FilmStudy.label(clip.start) + " – " + FilmStudy.label(clip.end)
        return FilmDeskCard(kicker: tr("Clip \(index + 1) of \(reel.clips.count)", "片段 \(index + 1) / \(reel.clips.count)"),
                            trailing: String(format: zh ? "剪辑中 %.1f 秒" : "%.1f s on the reel", clip.reelLength)) {
            TextField(tr("Clip name", "片段名称"), text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .focused($nameFocused)
                .onSubmit { commitName(); nameFocused = false; focused = true }
                .onKeyPress(.escape) { commitName(); nameFocused = false; focused = true; return .handled }
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("filmDesk.reel.clip.name")
            Text(sourceLine).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Speed", "速度")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 4) {
                    ForEach(ReelClip.speeds, id: \.self) { s in
                        let on = clip.speed == s
                        Button { let id = clip.id; edit { r in if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].speed = s } } } label: {
                            Text(ClipPlayback.speedLabel(s))
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(on ? Color.black : .white)
                                .frame(maxWidth: .infinity).frame(height: FilmDeskMetrics.control)
                                .background(on ? FilmDeskInk.here : Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("filmDesk.reel.clip.speed")
                    }
                }
            }
            HStack(spacing: 6) {
                Button { let id = clip.id; edit { r in if let i = r.clips.firstIndex(where: { $0.id == id }) { r.clips[i].sound.toggle() } } } label: {
                    Label(tr("Film sound", "录像原声"), systemImage: clip.sound ? "speaker.wave.2.fill" : "speaker.slash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(clip.sound ? Color.black : .white)
                        .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                        .background(clip.sound ? FilmDeskInk.here : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("filmDesk.reel.clip.sound")
                smallButton(tr("Split", "分割"), key: "⌘B", id: "filmDesk.reel.clip.split") { split(reel, timeline) }
                if let film = clip.filmId, showFilm != nil {
                    smallButton(tr("Re-trim in Film", "到录像里重剪"), key: nil, id: "filmDesk.reel.clip.retrim") {
                        commitName()
                        showFilm?(film, clip.start, clip.cutId)
                    }
                }
                Spacer(minLength: 0)
                Button { deleteSelected() } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(FilmDeskInk.stop)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(tr("Delete clip · the gap closes  ⌫", "删除片段 · 空隙自动合上  ⌫"))
                .accessibilityLabel(tr("Delete clip", "删除片段"))
                .accessibilityIdentifier("filmDesk.reel.clip.delete")
            }
        }
        .accessibilityIdentifier("filmDesk.reel.card")
    }

    func renameCard(_ reel: StudyReel) -> some View {
        FilmDeskCard(kicker: tr("Reel", "剪辑"), trailing: FilmStudy.label(ReelTimeline(reel).duration)) {
            TextField(tr("Title", "标题"), text: Binding(get: { reel.title }, set: { v in data.setReel(reelId) { $0.title = v } }))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .onSubmit { renaming = false; focused = true }
                .onKeyPress(.escape) { renaming = false; focused = true; return .handled }
                .accessibilityIdentifier("filmDesk.reel.title")
            HStack {
                Spacer()
                smallButton(tr("Done", "完成"), key: nil, id: "filmDesk.reel.title.done") { renaming = false; focused = true }
            }
        }
    }

    func smallButton(_ title: String, key: String?, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if let key, !FilmDeskPlatform.touch { Text(key).foregroundStyle(.white.opacity(0.45)) }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
            .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: - Editing (the old editor's rules)

    /// Every change goes through here: one undo step, THE writer.
    func edit(_ change: (inout StudyReel) -> Void) {
        guard let before = reel else { return }
        var after = before
        change(&after)
        guard after != before else { return }
        undo.append(before)
        if undo.count > 50 { undo.removeFirst() }
        redo.removeAll()
        data.setReel(reelId) { $0 = after }
    }

    func stepUndo() {
        guard let previous = undo.popLast(), let now = reel else { return }
        redo.append(now)
        data.setReel(reelId) { $0 = previous }
    }

    func stepRedo() {
        guard let next = redo.popLast(), let now = reel else { return }
        undo.append(now)
        data.setReel(reelId) { $0 = next }
    }

    func commitName() {
        guard let i = selectedIndex, let reel else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean != reel.clips[i].name else { return }
        let id = reel.clips[i].id
        edit { r in if let j = r.clips.firstIndex(where: { $0.id == id }) { r.clips[j].name = clean } }
    }

    func split(_ reel: StudyReel, _ timeline: ReelTimeline) {
        guard let index = timeline.clipIndex(at: playback.time),
              let at = timeline.filmTime(at: playback.time, in: reel) else { return }
        let id = reel.clips[index].id
        edit { $0 = Reels.splitting(id, at: at, in: $0) }
    }

    func deleteSelected() {
        guard let id = selected else { return }
        edit { $0.clips.removeAll { $0.id == id } }
        selected = nil
        focused = true
    }

    func toggleLoop(_ reel: StudyReel, _ timeline: ReelTimeline) {
        if playback.loop != nil { playback.loop = nil; return }
        if let i = selectedIndex, timeline.clipRanges.indices.contains(i) {
            playback.loop = timeline.clipRanges[i]
        } else if let i = timeline.clipIndex(at: playback.time) {
            playback.loop = timeline.clipRanges[i]
        }
        if let loop = playback.loop { playback.seek(to: loop.lowerBound); playback.play() }
    }

    func trimToPlayhead(start: Bool) {
        guard let reel, let i = selectedIndex else { return }
        let timeline = ReelTimeline(reel)
        guard timeline.clipIndex(at: playback.time) == i, let t = timeline.filmTime(at: playback.time, in: reel),
              let next = FilmDeskReelRules.trimmed(reel.clips[i], toFilm: t, start: start) else { return }
        let id = reel.clips[i].id
        edit { r in if let j = r.clips.firstIndex(where: { $0.id == id }) { r.clips[j].start = next.start; r.clips[j].end = next.end } }
    }

    func stepClip(forward: Bool) {
        guard let reel, !reel.clips.isEmpty else { return }
        let timeline = ReelTimeline(reel)
        let from = selectedIndex ?? timeline.clipIndex(at: playback.time) ?? (forward ? -1 : reel.clips.count)
        let to = forward ? from + 1 : from - 1
        guard reel.clips.indices.contains(to) else { return }
        commitName()
        selected = reel.clips[to].id
        playback.pause()
        playback.seek(to: timeline.clipRanges[to].lowerBound)
    }

    func voiceURL(_ reel: StudyReel) -> URL? {
        guard reel.voice != nil, data.reelVoiceData(reel.id) != nil else { return nil }
        return ReelVoiceFiles.url(reel: reel.id)
    }

    // MARK: - Keys

    var shortcuts: some View {
        Group {
            Button("") { if let reel { split(reel, ReelTimeline(reel)) } }.keyboardShortcut("b", modifiers: .command)
            Button("") { stepUndo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { stepRedo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { if let reel { toggleLoop(reel, ReelTimeline(reel)) } }.keyboardShortcut("l", modifiers: .command)
            Button("") { exporting = true }.keyboardShortcut("e", modifiers: .command)
            Button("") {
                guard let reel, let show = showFilm else { return }
                let timeline = ReelTimeline(reel)
                if let u = FilmDeskReelRules.filmUnder(playback.time, in: reel, timeline: timeline) {
                    commitName(); playback.pause(); show(u.film, u.at, nil)
                }
            }
            .keyboardShortcut("1", modifiers: [.command, .shift])
        }
        .opacity(0).accessibilityHidden(true).allowsHitTesting(false)
    }

    func key(_ press: KeyPress) -> KeyPress.Result {
        chrome.poke()
        guard !nameFocused, !renaming else { return .ignored }
        // While recording only Stop answers (Space, or R again).
        if recorder.isRecording {
            if press.characters == " " || press.characters == "r" || press.key == .escape { stopRecording(); return .handled }
            return .handled
        }
        let repeating = press.phase == .repeat
        if press.modifiers == .option {
            switch press.key {
            case .leftArrow: if let id = selected { edit { $0 = Reels.moving(id, by: -1, in: $0) } }; return .handled
            case .rightArrow: if let id = selected { edit { $0 = Reels.moving(id, by: 1, in: $0) } }; return .handled
            default: return .ignored
            }
        }
        guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        guard !wordsFocused else { return .ignored }
        switch press.key {
        case .escape:
            if tool != nil { tool = nil; return .handled }
            if selection != .none { commitName(); selection = .none; return .handled }
            return .ignored
        case .return:
            // ↩ on a moment's card goes to it.
            if case .moment(let id) = selection, let m = reel?.moments.first(where: { $0.id == id }) {
                playback.pause(); playback.seek(to: m.time); return .handled
            }
            return .ignored
        case .upArrow: stepClip(forward: false); return .handled
        case .downArrow: stepClip(forward: true); return .handled
        case .delete, .deleteForward:
            if selection != .none, !repeating { deleteSelection(); return .handled }
            return .ignored
        default: break
        }
        switch press.characters {
        case " ", "k":
            if !repeating { playback.toggle() }
        case ",": playback.pause(); playback.step(-1)
        case ".": playback.pause(); playback.step(1)
        case "a", "c", "p", "t", "s":
            guard !playback.isPlaying, reel?.clips.isEmpty == false else { return .ignored }
            let pick: ReelDrawTool = ["a": .arrow, "c": .circle, "p": .pen, "t": .text, "s": .spotlight][press.characters] ?? .arrow
            tool = tool == pick ? nil : pick
        case "1", "2", "3", "4":
            guard let id = selectedDrawingId, let reel, Reels.drawing(id, in: reel)?.kind == .arrow,
                  let n = Int(press.characters) else { return .ignored }
            setArrow(ReelArrowKind.allCases[n - 1], on: id)
        case "f": if !repeating, let reel { freezeHere(reel, ReelTimeline(reel)) }
        case "r": if !repeating, let reel, !reel.clips.isEmpty { record(reel) }
        case "m": if !repeating { addMoment() }
        case "[": trimToPlayhead(start: true)
        case "]": trimToPlayhead(start: false)
        default: return .ignored
        }
        return .handled
    }

    /// The Film menu's commands for this view.
    var menuActions: FilmDeskActions {
        let has = reel.map { !$0.clips.isEmpty } ?? false
        let timeline = reel.map(ReelTimeline.init)
        return FilmDeskActions(
            view: .reel,
            playPause: { if recorder.isRecording { stopRecording() } else { playback.toggle() } },
            showFilm: {
                guard let reel, let timeline, let show = showFilm,
                      let u = FilmDeskReelRules.filmUnder(playback.time, in: reel, timeline: timeline) else { return }
                commitName(); playback.pause(); show(u.film, u.at, nil)
            },
            showReel: nil,
            split: has ? { if let reel, let timeline { split(reel, timeline) } } : nil,
            freeze: has ? { if let reel, let timeline { freezeHere(reel, timeline) } } : nil,
            moment: has ? { addMoment() } : nil,
            record: has ? { if let reel { if recorder.isRecording { stopRecording() } else { record(reel) } } } : nil,
            loop: has ? { if let reel, let timeline { toggleLoop(reel, timeline) } } : nil,
            export: has ? { exporting = true } : nil,
            addClips: { addingClips = true },
            tool: has ? { t in playback.pause(); tool = t } : nil)
    }
}
