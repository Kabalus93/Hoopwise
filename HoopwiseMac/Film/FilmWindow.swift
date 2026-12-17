import SwiftUI
import AVFoundation
import AppKit

// THE FILM WINDOW (Direction B, 17 Dec 2026): Film Study as one window. Step 1
// of 7 — the shell: the picture edge to edge, the top bar, the dock's pill
// (play, time, speed) and the strip as a whole-film scrubber; the controls
// fade while it plays and come back on any key, click or pointer movement.
// Keys: Space or K play, J / L −5 s / +5 s, comma / full stop a frame (held:
// repeats), double-click the picture for full screen.
//
// Until the desk can cut (steps 2–3) it is the DEBUG way a film opens; a
// release build still opens FilmCutWindow. HOOPWISE_FILM_OLD=1 (or the
// More menu's "Open in the Cutting Window") opens the old window in DEBUG.
// The three old windows go in step 7.

/// What the window opens on. Later steps use the reel, cut and session.
struct FilmWindowTarget: Codable, Hashable {
    static let windowId = "filmDesk"
    var film: UUID
    var reel: UUID? = nil
    var cut: UUID? = nil
    var startAt: Double? = nil
}

enum FilmDeskRouting {
    /// Whether a film opens in the new one-window desk.
    static var opensDesk: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["HOOPWISE_FILM_OLD"] == nil
        #else
        return false
        #endif
    }
}

struct FilmWindow: View {
    static let id = FilmWindowTarget.windowId
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    let target: FilmWindowTarget

    @State private var playback = ClipPlayback()
    @State private var chrome = FilmDeskChrome()
    @State private var state: LoadState = .opening
    @State private var fullScreen = false
    @FocusState private var focused: Bool
    // The range being marked and the clip it will be (step 2).
    @State private var range = FilmDeskRange()
    @State private var name = ""
    @State private var tags: [FilmTag] = []
    @State private var result: FilmResult?
    @State private var choosingTags = false
    @FocusState private var nameFocused: Bool
    // A saved clip open on the card, Find, the film's details (step 3).
    @State private var editing: UUID?
    @State private var finding = false
    @State private var find = FilmDeskFind()
    @State private var findSelection: UUID?
    @State private var detailsOpen = false
    @State private var confirmingDelete = false
    @State private var confirmingRemoveFilm = false
    @State private var playOnceEnd: Double?
    @State private var notice: String?
    @State private var video: AVAsset?
    @State private var thumbs: [UUID: CGImage] = [:]

    private enum LoadState { case opening, ready, missing }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var film: StudyFilm? { data.studyFilm(target.film) }
    private var duration: Double { playback.duration > 0 ? playback.duration : (film?.duration ?? 0) }
    private var cardOpen: Bool { range.isClosed || finding || detailsOpen }
    private var showing: Bool { chrome.visible || state != .ready || cardOpen }
    private var openCut: FilmCut? { editing.flatMap { film?.cut($0) } }
    private var changed: Bool {
        guard let openCut else { return false }
        return FilmDeskCutting.isChanged(openCut, name: name, range: range.valid(duration: duration), tags: tags, result: result)
    }
    private var action: FilmDeskAction {
        FilmDeskAction.make(range: range, duration: duration, reelAttached: target.reel != nil,
                            editing: openCut != nil, changed: changed)
    }
    private var foundCuts: [FilmCut] { (film?.cutsInOrder ?? []).filter { find.matches($0, name: clipName($0)) } }

    var body: some View {
        ZStack {
            Color.black
            picture
            if showing {
                VStack(spacing: 0) {
                    topBar.transition(.opacity)
                    Spacer(minLength: 0)
                }
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if showing, state == .ready {
                    VStack(spacing: 8) {
                        if let notice {
                            Text(notice).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 12).frame(height: 28)
                                .filmDeskGlass(Capsule())
                                .transition(.opacity)
                                .accessibilityIdentifier("filmDesk.notice")
                        }
                        if finding {
                            findPanel.transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else {
                            if detailsOpen {
                                detailsCard.transition(.opacity.combined(with: .move(edge: .bottom)))
                            } else if range.isClosed {
                                clipCard.transition(.opacity.combined(with: .move(edge: .bottom)))
                            }
                            pill
                        }
                    }
                    .padding(.bottom, 104 - 32 - FilmDeskStrip.height)
                    .transition(.opacity)
                }
                FilmDeskStrip(duration: duration, time: playback.time, cuts: film?.cutsInOrder ?? [], range: range, thin: !showing,
                              name: { cut in clipName(cut) },
                              sweeps: { NSEvent.modifierFlags.contains(.option) },
                              seek: { t in
                                  playback.pause()
                                  playback.seek(to: t)
                                  chrome.poke()
                              },
                              setRange: { next in setRange(next) },
                              openCut: { cut in open(cut) },
                              openId: editing,
                              lit: finding && find.isFiltering ? Set(foundCuts.map(\.id)) : nil)
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .opacity(film == nil ? 0 : 1)
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 900, minHeight: 560)
        .navigationTitle(film?.title ?? tr("Film", "录像"))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onContinuousHover { _ in chrome.poke() }
        .onChange(of: playback.isPlaying) { _, playing in chrome.setPlaying(playing) }
        .onChange(of: cardOpen) { _, open in chrome.pinned = open }
        .onChange(of: playback.time) { _, t in
            // Play clip (↩): once, then stop at its end.
            if let end = playOnceEnd, t >= end - 0.01 { playback.pause(); playOnceEnd = nil }
        }
        .onChange(of: playback.isPlaying) { _, playing in if !playing { playOnceEnd = nil } }
        .confirmationDialog(tr("Delete this clip?", "删除这个片段？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Clip", "删除片段"), role: .destructive) { deleteOpenClip() }
        } message: {
            Text(tr("It leaves the places it was filed under; a copy already in an athlete's media stays.",
                    "它会从归档的地方移除；已复制到学员媒体中的保留。"))
        }
        .confirmationDialog(tr("Remove this film from Film?", "从录像中移除这段录像？"), isPresented: $confirmingRemoveFilm, titleVisibility: .visible) {
            Button(tr("Remove", "移除"), role: .destructive) { data.deleteFilm(target.film); dismiss() }
        } message: {
            Text(tr("The footage stays in Photos.", "视频仍留在照片中。"))
        }
        .sheet(isPresented: $choosingTags) { FilmTagPicker(tags: $tags) }
        .background {
            // ⌘↩ adds or saves the clip wherever the focus is (the name field
            // too); in Find it adds the selected clip to the window's reel.
            Button("") {
                if finding {
                    if let reel = target.reel, let cut = foundCuts.first(where: { $0.id == findSelection }) { add(cut, toReel: reel) }
                } else if action.commits { runAction() }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .opacity(0).allowsHitTesting(false)
            Button("") { toggleFind() }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0).allowsHitTesting(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in fullScreen = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in fullScreen = false }
        .task { await load() }
        .onAppear { focused = true }
        .onDisappear { playback.stop() }
        .accessibilityIdentifier("filmDesk")
    }

    // MARK: - Picture

    @ViewBuilder
    private var picture: some View {
        if film == nil {
            FilmDeskMessage(title: tr("This Film Was Removed", "这段录像已移除"), symbol: "film")
        } else {
            switch state {
            case .opening:
                FilmDeskMessage(title: tr("Opening the Film…", "正在打开录像…"), busy: true)
            case .missing:
                FilmDeskMessage(title: tr("Not in Photos on This Mac", "这台 Mac 的照片中没有它"),
                                detail: tr("iCloud Photos may still be bringing it.", "iCloud 照片可能还在同步。"),
                                symbol: "icloud.and.arrow.down")
            case .ready:
                PlayerSurfaceMac(player: playback.player)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { toggleFullScreen() }
                    .onTapGesture { playback.toggle(); chrome.poke(); focused = true }
                    .accessibilityIdentifier("filmDesk.picture")
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        FilmDeskTopBar(
            title: film?.title ?? tr("Film", "录像"),
            detail: detail,
            view: .film,
            // The window's own close / minimise / zoom buttons sit at the top left.
            leadingInset: fullScreen ? 0 : 64,
            reel: target.reel.map { reel in { openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: reel)) } },
            detailTap: { toggleFind() }
        ) {
            FilmDeskRoundButton(symbol: "magnifyingglass", help: tr("Find Clips  ⌘F", "查找片段  ⌘F"), id: "filmDesk.findButton") { toggleFind() }
            moreMenu
        }
        .background(alignment: .top) {
            // A soft shade so the words read over a bright frame.
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 96)
                .allowsHitTesting(false)
        }
    }

    private var detail: String {
        guard let film else { return "" }
        var bits = [film.kind.title(chinese: zh)]
        if duration > 0 { bits.append(FilmStudy.label(duration)) }
        let n = film.cuts.count
        bits.append(zh ? "\(n) 个片段" : (n == 1 ? "1 clip" : "\(n) clips"))
        return bits.joined(separator: " · ")
    }

    private func clipName(_ cut: FilmCut) -> String {
        guard let film else { return cut.name }
        return cut.trimmedName ?? data.highlightTitle(cut, in: film, chinese: zh) ?? FilmStudy.label(cut.start)
    }

    private var moreMenu: some View {
        Menu {
            Button(tr("Film Details…", "录像信息…")) { openDetails() }
            Picker(tr("Kind", "类型"), selection: Binding(get: { film?.kind ?? .game }, set: { v in data.setFilm(target.film) { $0.kind = v } })) {
                ForEach(FilmKind.allCases, id: \.self) { k in Text(k.title(chinese: zh)).tag(k) }
            }
            Button(tr("Find Clips…", "查找片段…")) { toggleFind() }
            // Sound has its key and Film menu entry in step 7; until then here.
            Button(playback.isMuted ? tr("Turn Sound On", "打开声音") : tr("Turn Sound Off", "关闭声音")) {
                playback.setMuted(!playback.isMuted)
            }
            Divider()
            Button(tr("Remove from Film…", "从录像中移除…"), role: .destructive) { confirmingRemoveFilm = true }
            Divider()
            #if DEBUG
            Button(tr("Open in the Cutting Window", "在剪切窗口中打开")) {
                openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: target.film, cut: target.cut, reel: target.reel, startAt: playback.time))
            }
            #endif
            Button(fullScreen ? tr("Exit Full Screen", "退出全屏") : tr("Enter Full Screen", "进入全屏")) { toggleFullScreen() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .filmDeskGlass(Circle())
        .help(tr("More", "更多"))
        .accessibilityIdentifier("filmDesk.more")
    }

    // MARK: - Dock

    private var pill: some View {
        FilmDeskPill(isPlaying: playback.isPlaying, time: playback.time, duration: duration, speed: playback.speed,
                     togglePlay: { playback.toggle(); chrome.poke() },
                     setSpeed: { playback.setSpeed($0); chrome.poke() }) {
            FilmDeskActionButton(action: action, run: runAction)
        }
    }

    @ViewBuilder
    private var clipCard: some View {
        let length = range.valid(duration: duration).map { $0.end - $0.start }
        let leave = { nameFocused = false; focused = true }
        if let cut = openCut, let film {
            let ordered = film.cutsInOrder
            let n = (ordered.firstIndex { $0.id == cut.id } ?? 0) + 1
            FilmClipCard(kicker: tr("Clip \(n) of \(ordered.count)", "片段 \(n) / \(ordered.count)"),
                         name: $name, tags: $tags, result: $result, length: length, focus: $nameFocused,
                         chooseTags: { choosingTags = true }, leaveField: leave) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(cut.tags.filter { $0.kind == .athlete }) { tag in
                        if let line = copyState(cut: cut, tag: tag) {
                            FilmDeskCopyLine(athlete: tag.label, state: line) {
                                data.retryCopy(cut: cut.id, athlete: tag.ref, in: target.film)
                            }
                        }
                    }
                    FilmDeskClipFooter(
                        attachedReel: target.reel.flatMap { id in data.studyReel(id).map { .init(id: id, title: $0.title) } },
                        recentReels: data.studyReels.sorted { $0.createdAt > $1.createdAt }.prefix(5).map { .init(id: $0.id, title: $0.title) },
                        addTo: { reel in add(cut, toReel: reel) },
                        play: { playOnce(cut) },
                        delete: { confirmingDelete = true })
                }
            }
        } else {
            FilmClipCard(name: $name, tags: $tags, result: $result, length: length, focus: $nameFocused,
                         chooseTags: { choosingTags = true }, leaveField: leave)
        }
    }

    private func copyState(cut: FilmCut, tag: FilmTag) -> FilmDeskCopyLine.State? {
        let key = FilmStudyStore.copyKey(cut: cut.id, athlete: tag.ref)
        if FilmStudyStore.shared.copying.contains(key) { return .copying }
        if FilmStudyStore.shared.failed.contains(key) { return .failed }
        return tag.copy != nil ? .copied : nil
    }

    private var findPanel: some View {
        FilmDeskFindPanel(find: $find, cuts: foundCuts, total: film?.cuts.count ?? 0,
                          name: { clipName($0) }, thumbnail: { thumbs[$0.id] },
                          canAddToReel: target.reel != nil, selected: $findSelection,
                          open: { cut in finding = false; open(cut) },
                          addToReel: { cut in if let reel = target.reel { add(cut, toReel: reel) } },
                          close: { closeFind() })
            .task(id: film?.cuts.count) { await makeThumbnails() }
    }

    private var detailsCard: some View {
        FilmDeskCard(kicker: tr("Film", "录像"), trailing: duration > 0 ? FilmStudy.label(duration) : "") {
            TextField(tr("Title", "标题"), text: Binding(get: { film?.title ?? "" }, set: { v in data.setFilm(target.film) { $0.title = v } }))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .onKeyPress(.escape) { detailsOpen = false; focused = true; return .handled }
                .accessibilityIdentifier("filmDesk.details.title")
            HStack(spacing: 4) {
                ForEach(FilmKind.allCases, id: \.self) { k in
                    let on = film?.kind == k
                    Button { data.setFilm(target.film) { $0.kind = k } } label: {
                        Text(k.title(chinese: zh))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(on ? Color.black : .white)
                            .frame(maxWidth: .infinity).frame(height: 28)
                            .background(on ? FilmDeskInk.here : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("filmDesk.details.kind.\(k.rawValue)")
                }
            }
            HStack {
                Button(tr("Remove from Film…", "从录像中移除…")) { confirmingRemoveFilm = true }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(FilmDeskInk.stop)
                Spacer()
                Button(tr("Done", "完成")) { detailsOpen = false; focused = true }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12).frame(height: 26)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .accessibilityIdentifier("filmDesk.details.done")
            }
        }
        .accessibilityIdentifier("filmDesk.details")
    }

    // MARK: - Cutting

    private func setRange(_ next: FilmDeskRange) {
        let opened = !range.isClosed && next.isClosed
        withAnimation(.easeOut(duration: 0.2)) { range = next }
        if opened { openCard() }
    }

    private func openCard() {
        playback.pause()
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = defaultName }
        // The name is selected for typing, so typing replaces it.
        DispatchQueue.main.async { nameFocused = true }
    }

    private var defaultName: String { FilmStudy.defaultName(after: film?.cuts ?? [], chinese: zh) }

    private func runAction() {
        switch action {
        case .markIn: startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }())
        case .markOut: setRange({ var r = range; r.markOut(at: playback.time); return r }())
        case .addClip, .addToReel: addClip()
        case .save: saveOpenClip()
        case .done: closeCard()
        case .tooShort: break
        }
        chrome.poke()
    }

    // MARK: - A saved clip

    /// Opens a saved clip on the card: the playhead to its start, its range in
    /// yellow with fat ends to re-trim (sheet B3).
    private func open(_ cut: FilmCut) {
        detailsOpen = false
        editing = cut.id
        withAnimation(.easeOut(duration: 0.2)) { range = FilmDeskRange(inPoint: cut.start, outPoint: cut.end) }
        name = cut.name
        tags = cut.tags
        result = cut.result
        playback.pause()
        playback.seek(to: cut.start)
        nameFocused = false
        focused = true
    }

    private func saveOpenClip() {
        guard let cut = openCut, let valid = range.valid(duration: duration) else { return }
        let saved = FilmDeskCutting.edited(cut, name: name, range: valid, tags: tags, result: result)
        data.saveCut(saved, in: target.film)
        // The stored places carry an athlete's copy once it is made.
        tags = data.studyFilm(target.film)?.cut(cut.id)?.tags ?? tags
        name = saved.name
    }

    /// Closes the card on a saved clip; the places stay for the next clip.
    private func closeCard() {
        editing = nil
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        name = defaultName
        result = nil
        nameFocused = false
        focused = true
    }

    /// I on an open clip starts a new range (the card of the clip closes).
    private func startNew() {
        guard editing != nil else { return }
        editing = nil
        range.clear()
        name = defaultName
        result = nil
    }

    private func deleteOpenClip() {
        guard let id = editing else { return }
        data.deleteCut(id, in: target.film)
        closeCard()
    }

    private func playOnce(_ cut: FilmCut) {
        nameFocused = false
        focused = true
        playback.seek(to: range.inPoint ?? cut.start)
        playOnceEnd = range.outPoint ?? cut.end
        playback.play()
    }

    private func step(forward: Bool) {
        guard let film, let next = FilmDeskCutting.neighbour(of: editing, at: playback.time, in: film.cuts, forward: forward) else { return }
        open(next)
    }

    /// A clip onto a reel (nil = a new reel); says so for a moment.
    private func add(_ cut: FilmCut, toReel reel: UUID?) {
        guard let film = data.studyFilm(target.film), let stored = film.cut(cut.id) else { return }
        var id = reel
        if id == nil {
            let new = StudyReel(title: Reels.defaultTitle(chinese: zh, count: data.studyReels.count))
            data.addReel(new)
            id = new.id
        }
        guard let id else { return }
        data.setReel(id) { $0.clips.append(ReelClip(cut: stored, of: film)) }
        let title = data.studyReel(id)?.title ?? ""
        say(tr("Added to \(title)", "已加入\(title)"))
    }

    private func say(_ words: String) {
        withAnimation { notice = words }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if notice == words { withAnimation { notice = nil } }
        }
    }

    // MARK: - Find and details

    private func toggleFind() {
        if finding { closeFind(); return }
        detailsOpen = false
        nameFocused = false
        withAnimation(.easeOut(duration: 0.2)) { finding = true }
    }

    private func closeFind() {
        withAnimation(.easeOut(duration: 0.2)) { finding = false }
        focused = true
    }

    private func openDetails() {
        finding = false
        if editing != nil { closeCard() } else { range.clear() }
        withAnimation(.easeOut(duration: 0.2)) { detailsOpen = true }
    }

    /// A small frame of each clip for Find's rows.
    private func makeThumbnails() async {
        guard let video, let film else { return }
        let generator = AVAssetImageGenerator(asset: video)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 160, height: 90)
        for cut in film.cuts where thumbs[cut.id] == nil {
            let at = CMTime(seconds: min(cut.end, cut.start + 0.5), preferredTimescale: 600)
            if let image = try? await generator.image(at: at).image { thumbs[cut.id] = image }
        }
    }

    /// Saved and filed as the old window does; the card closes, the places stay.
    private func addClip() {
        guard let valid = range.valid(duration: duration) else { return }
        let cut = FilmDeskCutting.newCut(name: name, range: valid, tags: tags, result: result)
        data.saveCut(cut, in: target.film)
        if let reel = target.reel, let stored = data.studyFilm(target.film), let saved = stored.cut(cut.id) {
            data.setReel(reel) { $0.clips.append(ReelClip(cut: saved, of: stored)) }
        }
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        result = nil
        name = defaultName
        nameFocused = false
        focused = true
    }

    private func dropRange() {
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        nameFocused = false
        focused = true
    }

    // MARK: - Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        chrome.poke()
        guard state == .ready, press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        if press.key == .escape {
            if nameFocused { nameFocused = false; focused = true; return .handled }
            if finding { closeFind(); return .handled }
            if detailsOpen { detailsOpen = false; return .handled }
            if editing != nil { closeCard(); return .handled }
            if !range.isEmpty { dropRange(); return .handled }
            return .ignored
        }
        // Letter keys only act when no text field is being typed in (sheet L3).
        guard !nameFocused, !finding, !detailsOpen else { return .ignored }
        let repeating = press.phase == .repeat
        switch press.key {
        case .upArrow: step(forward: false); return .handled
        case .downArrow: step(forward: true); return .handled
        case .return:
            if let cut = openCut { playOnce(cut); return .handled }
            return .ignored
        case .delete, .deleteForward:
            if editing != nil, !repeating { confirmingDelete = true; return .handled }
            return .ignored
        default: break
        }
        switch press.characters {
        case "i": if !repeating { startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }()) }
        case "o": if !repeating { setRange({ var r = range; r.markOut(at: playback.time); return r }()) }
        case "t" where range.isClosed: choosingTags = true
        case "1", "2", "3", "4":
            guard range.isClosed else { return .ignored }
            if let n = Int(press.characters), n >= 1, n <= FilmResult.allCases.count {
                let r = FilmResult.allCases[n - 1]
                result = result == r ? nil : r
            }
        case " ", "k":
            if repeating { return .handled }
            playback.toggle()
        case "j": jump(-5)
        case "l": jump(5)
        case ",": playback.pause(); playback.step(-1)
        case ".": playback.pause(); playback.step(1)
        default: return .ignored
        }
        return .handled
    }

    private func jump(_ seconds: Double) { playback.seek(to: ClipTime.clamped(playback.time + seconds, to: duration)) }

    private func toggleFullScreen() {
        (NSApp.keyWindow ?? NSApp.windows.first { $0.isVisible && $0.title == (film?.title ?? "") })?.toggleFullScreen(nil)
    }

    // MARK: - Loading

    private func load() async {
        guard let film else { return }
        #if DEBUG
        // The demo film (HOOPWISE_MAC_DEMO_FILM) is a file, never Photos.
        if let demo = ReelComposition.debugAssets[film.media.localId] {
            await open(demo)
            return
        }
        #endif
        guard await PhotoVault.requestAccess(),
              let asset = PhotoVault.assets(for: [film.media]).first?.asset,
              let av = await VideoPost.asset(for: asset) else {
            state = .missing
            return
        }
        await open(av)
        if film.duration <= 0, playback.duration > 0 {
            let length = playback.duration
            data.setFilm(target.film) { $0.duration = length }
        }
    }

    private func open(_ asset: AVAsset) async {
        video = asset
        await playback.load(asset)
        playback.pause()
        name = defaultName
        if let cutId = target.cut, let cut = film?.cut(cutId) {
            playback.seek(to: cut.start)
            DispatchQueue.main.async { open(cut) }
        } else {
            // A paused player that was never seeked draws no frame: seek even to 0.
            playback.seek(to: target.startAt ?? 0)
        }
        withAnimation(.easeOut(duration: 0.2)) { state = .ready }
        #if DEBUG
        // HOOPWISE_FILM_DESK_PLAY=1 starts playing at once (the playing-idle look).
        if ProcessInfo.processInfo.environment["HOOPWISE_FILM_DESK_PLAY"] != nil { playback.play() }
        // HOOPWISE_FILM_DESK_RANGE=<in>[,<out>] marks a range at launch (no out:
        // an open range at the playhead); HOOPWISE_FILM_DESK_ADD=1 then adds it
        // as a clip and prints the saved cut's JSON to stderr.
        let env = ProcessInfo.processInfo.environment
        // HOOPWISE_FILM_DESK_CLIP=<n> opens the n-th clip (1-based);
        // HOOPWISE_FILM_DESK_FIND=<query> (or "1") opens Find;
        // HOOPWISE_FILM_DESK_DETAILS=1 opens the film's details card.
        if let n = env["HOOPWISE_FILM_DESK_CLIP"].flatMap(Int.init), let cuts = film?.cutsInOrder, cuts.indices.contains(n - 1) {
            open(cuts[n - 1])
            if env["HOOPWISE_FILM_DESK_EDIT"] != nil { name += " (edited)" }
        }
        if let q = env["HOOPWISE_FILM_DESK_FIND"] {
            if q != "1" { find.query = q }
            finding = true
        }
        if env["HOOPWISE_FILM_DESK_DETAILS"] != nil { openDetails() }
        if let spec = env["HOOPWISE_FILM_DESK_RANGE"] {
            let bits = spec.split(separator: ",").compactMap { Double($0) }
            if let a = bits.first {
                playback.seek(to: a)
                setRange({ var r = range; r.markIn(at: a); return r }())
                if bits.count > 1 {
                    playback.seek(to: bits[1])
                    setRange({ var r = range; r.markOut(at: bits[1]); return r }())
                }
            }
            if env["HOOPWISE_FILM_DESK_ADD"] != nil {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    tags = [FilmTag(kind: .play, ref: "starter:horns", label: "Horns")]
                    result = .make
                    let before = Set(film?.cuts.map(\.id) ?? [])
                    runAction()
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = .sortedKeys
                    for cut in data.studyFilm(target.film)?.cuts ?? [] where !before.contains(cut.id) {
                        let json = (try? encoder.encode(cut)).flatMap { String(data: $0, encoding: .utf8) } ?? "?"
                        FileHandle.standardError.write(Data("filmDesk added \(json)\n".utf8))
                    }
                }
            }
        }
        #endif
    }
}
