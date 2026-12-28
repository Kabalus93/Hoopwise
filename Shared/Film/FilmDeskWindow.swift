import SwiftUI
import AVFoundation
#if canImport(AppKit) && !canImport(UIKit)
import AppKit
#endif

// THE FILM WINDOW (Direction B, 17 Dec 2026 — Luther's mockup "Hoopsidian Film:
// visual guide and page wiring"): Film Study as ONE window on the Mac. Film
// view here (watch, cut, open a clip, Find, a game film's cameras and
// highlights); the Reel view is FilmDeskReel. The picture edge to edge, glass
// controls that stay while it plays, one dock, one strip, a card for what is
// selected. It replaced FilmCutWindow, ReelEditorWindow and GameFilmWindow
// (deleted in step 7). CLAUDE.md "The film desk" has the whole record.

/// What the window opens on. Later steps use the reel, cut and session.
struct FilmWindowTarget: Codable, Hashable {
    static let windowId = "filmDesk"
    var film: UUID
    var reel: UUID? = nil
    var cut: UUID? = nil
    var startAt: Double? = nil
    /// Opens on Reel (a reel opened from the library) — else Film.
    var view: FilmDeskView? = nil
    var destination: FilmTag? = nil
}


struct FilmWindow: View {
    static let id = FilmWindowTarget.windowId
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let target: FilmWindowTarget
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.verticalSizeClass) private var vertical
    private var compactDesk: Bool { horizontal == .compact || vertical == .compact }
    #else
    private var compactDesk: Bool { false }
    #endif

    @State private var playback = ClipPlayback()
    @State private var deskHeight: CGFloat = 0
    @State private var trackHeight: CGFloat = 0
    @State private var trackRemoval: FilmCut?
    @State private var chrome = FilmDeskChrome()
    @State private var state: LoadState = .opening
    @State private var fullScreen = false
    @FocusState private var focused: Bool
    // The range being marked and the clip it will be (step 2).
    @State private var range = FilmDeskRange()
    @State private var name = ""
    @State private var tags: [FilmTag] = []
    @State private var result: FilmResult?
    /// A game film: who did what in the clip (FilmCredits), and the name the
    /// credits gave it (replaced as they change until the coach types one).
    @State private var credits: [FilmCredit] = []
    @State private var reviewDraft: FilmReviewDraft?
    @State private var saidName: String?
    @State private var choosingTags = false
    @FocusState private var nameFocused: Bool
    // A saved clip open on the card, Find, the film's details (step 3).
    @State private var editing: UUID?
    @State private var finding = false
    @State private var find = FilmDeskFind()
    @State private var findSelection: UUID?
    @State private var detailsOpen = false
    /// Every change this view makes to its films, one step each (19 Dec
    /// 2026, Luther: "undo stuff should be built in at every step"). The
    /// state is every camera of the game (a highlight moves on all of them).
    @State private var history = UndoHistory<[StudyFilm]>()
    @State private var confirmingRemoveFilm = false
    @State private var playOnceEnd: Double?
    @State private var notice: String?
    @State private var video: AVAsset?
    @State private var thumbs: [UUID: CGImage] = [:]
    // Game film: the cameras (step 4).
    @State private var angleId: UUID?
    @State private var footage = AngleFootage()
    @State private var sync = AngleSyncPlayback()
    @State private var sideBySide = true
    @State private var pendingTime: Double?
    @State private var keepPlaying = false
    @State private var openedTarget = false
    // The reel (step 5): which view, the reel attached, its undo.
    @State private var viewChoice: FilmDeskView?
    @State private var chosenReel: UUID?
    @State private var reelUndo: [StudyReel] = []
    @State private var reelRedo: [StudyReel] = []
    @State private var pendingCut: UUID?
    @State private var choosingReel = false
    @State private var upright = false
    @State private var sideDock = false

    private enum LoadState { case opening, ready, missing }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// The film on screen: the one opened, or another camera of its game.
    private var filmId: UUID { angleId ?? target.film }
    private var film: StudyFilm? { data.studyFilm(filmId) }
    /// Every camera that filmed this film's game, best first (none: not a game film).
    private var angles: [StudyFilm] {
        guard let film, let info = film.game else { return [] }
        if info.sequence != nil { return [film] }
        return data.gameAngles(ofSession: info.sessionId).filter { other in
            guard let camera = other.game, camera.sequence == nil else { return false }
            let delta = camera.effectiveStart.timeIntervalSince(info.effectiveStart)
            return other.id == film.id || (delta < film.duration && delta + other.duration > 0)
        }
    }
    private var games: [SessionGame] { film.map { data.games(of: $0) } ?? [] }
    /// The open clip's play across every angle, when it is a highlight.
    private var openPlay: GamePlay? {
        guard let cut = openCut, cut.isAuto else { return nil }
        return GameAngles.plays(angles).first { $0.angle(in: filmId)?.cut.id == cut.id }
    }
    /// Every logged stat inside this film, as a tick on the strip.
    private var ticks: [Double] {
        guard let film, let info = film.game else { return [] }
        return GameHighlights.events(info, games: games).filter { GameHighlights.inFilm($0, duration: film.duration) }.map(\.time)
    }
    private var duration: Double { playback.duration > 0 ? playback.duration : (film?.duration ?? 0) }
    private var cardOpen: Bool { range.isClosed || finding || detailsOpen || choosingReel }
    private var showing: Bool { chrome.visible || state != .ready || cardOpen }
    private var deskView: FilmDeskView { viewChoice ?? target.view ?? .film }
    private var attachedReel: UUID? { chosenReel ?? target.reel }

    private var openCut: FilmCut? { editing.flatMap { film?.cut($0) } }
    private var changed: Bool {
        guard let openCut else { return false }
        return FilmDeskCutting.isChanged(openCut, name: name, range: range.valid(duration: duration), tags: tags, result: result)
            || (creditsShown && credits != (openCut.credits ?? []))
    }
    /// A game film's clips are credited to the session's players (not a
    /// highlight the app made: its stats say who).
    private var creditsShown: Bool { film?.game != nil && openCut?.isAuto != true && openCut?.review == nil }
    /// The bubbles: the session's players who were there.
    private var people: [FilmDeskPerson] {
        guard let info = film?.game,
              let session = data.sessionEvents.first(where: { $0.id == info.sessionId }) else { return [] }
        let ids = FilmCredits.people(present: session.actualAttendeeIds,
                                     expected: AttendanceMath.expectedIds(of: session, programs: data.programs),
                                     onTeams: session.games.flatMap { $0.teams.flatMap(\.playerIds) })
        return ids.map { id in
            let photo: Data? = data.students.first(where: { $0.id == id })?.thumbnailData(for: .appPhotos)
                ?? data.staffCoaches.first(where: { $0.id == id })?.profileImageData
            return FilmDeskPerson(id: id, name: data.shortName(id), photo: FilmDeskFaces.image(photo, key: id))
        }.filter { $0.name != "—" }
    }
    private var creditBinding: Binding<[FilmCredit]>? {
        guard creditsShown else { return nil }
        return Binding(get: { credits }, set: { setCredits($0) })
    }
    private var action: FilmDeskAction {
        FilmDeskAction.make(range: range, duration: duration, reelAttached: attachedReel != nil,
                            editing: openCut != nil, changed: changed, highlight: openCut?.isAuto == true)
    }
    private var foundCuts: [FilmCut] { (film?.cutsInOrder ?? []).filter { find.matches($0, name: clipName($0)) } }

    var body: some View {
        desk
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { deskHeight = $0 }
            .onGeometryChange(for: Bool.self) { $0.size.width < $0.size.height } action: { upright = $0 }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 1120 } action: { sideDock = $0 }
            .environment(\.filmDeskWideCards, FilmDeskPlatform.touch && (upright || compactDesk))
            .modifier(FilmDeskStatusBar())
            #if os(macOS)
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
                Task { await checkExternalDrive() }
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
                if let film, state == .missing, FilmFiles.hasLinkedSource(film.media) { retryExternal() }
            }
            #endif
    }

    @ViewBuilder
    private var desk: some View {
        if deskView == .reel, let reel = attachedReel {
            #if os(iOS)
            if compactDesk {
                NavigationStack {
                    ReelWatchScreen(reelId: reel)
                        .navigationTitle(data.studyReel(reel)?.title ?? "")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(tr("Done", "完成")) { dismiss() }
                            }
                            ToolbarItem(placement: .primaryAction) {
                                Button(tr("Film", "录像")) { viewChoice = .film }
                            }
                        }
                }
            } else { reelEditor(reel) }
            #else
            reelEditor(reel)
            #endif
        } else {
            filmDesk
        }
    }

    private func reelEditor(_ reel: UUID) -> some View {
        FilmDeskReel(reelId: reel, fullScreen: fullScreen,
                     showFilm: { film, at, cut in showFilm(film, at: at, cut: cut) },
                     undo: $reelUndo, redo: $reelRedo)
            .modifier(FullScreenWatch(fullScreen: $fullScreen))
    }

    private var wideDesk: some View {
        ZStack {
            Color.black
            HStack(spacing: 0) {
                picture
                if sideBySide, angles.count > 1, state == .ready {
                    followerColumn.frame(width: 320)
                }
            }
            .padding(.bottom, trackHeight > FilmDeskStrip.height ? trackHeight + 40 : 0)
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
                                .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                                .filmDeskGlass(Capsule())
                                .transition(.opacity)
                                .accessibilityIdentifier("filmDesk.notice")
                        }
                        if choosingReel {
                            reelChooser.frame(maxWidth: .infinity, alignment: sideDock ? .leading : .center).transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else if finding {
                            findPanel.transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else {
                            if detailsOpen {
                                detailsCard.transition(.opacity.combined(with: .move(edge: .bottom)))
                            } else if range.isClosed && !(playback.isPlaying && openCut?.review != nil) {
                                clipCard.frame(maxWidth: .infinity, alignment: sideDock ? .leading : .center).transition(.opacity.combined(with: .move(edge: .bottom)))
                            }
                            pill
                        }
                    }
                    .padding(.bottom, 104 - 32 - FilmDeskStrip.height)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
                }
                gameTimeline
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { trackHeight = $0 }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .opacity(film == nil ? 0 : 1)
            }
        }
        // The iPad: the on-screen keyboard still pushes the dock up.
        .ignoresSafeArea(FilmDeskPlatform.touch ? .container : .all)
    }

    #if os(iOS)
    private var compactTools: some View {
        HStack(spacing: 8) {
            Button { playback.toggle() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
            }.accessibilityLabel(playback.isPlaying ? tr("Pause", "暂停") : tr("Play", "播放"))
            Text(FilmStudy.label(playback.time)).font(.footnote.monospacedDigit())
            Menu {
                ForEach([Double(0.25), 0.5, 1, 2], id: \.self) { rate in
                    Button(String(format: "%g×", Double(rate))) { playback.setSpeed(rate) }
                }
                Button(tr("Back one frame", "后退一帧")) { playback.step(-1) }
                Button(tr("Forward one frame", "前进一帧")) { playback.step(1) }
            } label: { Text(String(format: "%g×", Double(playback.speed))).frame(minWidth: 40, minHeight: 44) }
            Spacer(minLength: 0)
            if !range.isEmpty {
                Button { closeCard() } label: { Image(systemName: "xmark.circle").frame(width: 36, height: 44) }
                    .accessibilityLabel(tr("Clear selection", "取消选择"))
            }
            FilmDeskActionButton(action: action, run: runAction)
                .lineLimit(1).minimumScaleFactor(0.72)
        }.padding(.horizontal, 8)
    }

    private var phoneDesk: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Button(tr("Done", "完成")) { dismiss() }.frame(minHeight: 44)
                Text(film.map { data.sessionFilmTitle($0, chinese: zh) } ?? tr("Film", "录像"))
                    .font(.subheadline.bold()).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if angles.count > 1 { cameraChips }
                Button { toggleFind() } label: { Image(systemName: "magnifyingglass").frame(width: 36, height: 44) }
                    .accessibilityLabel(tr("Find clips", "查找片段"))
                moreMenu
            }.padding(.horizontal, 12)
            let panel = finding || detailsOpen || (range.isClosed && !playback.isPlaying)
            let layout = vertical == .compact ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 6))
            layout {
                picture.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(height: panel && vertical != .compact ? max(90, min(240, deskHeight * 0.30)) : nil)
                if panel {
                    ScrollView {
                        if finding { findPanel }
                        else if detailsOpen { detailsCard }
                        else { clipCard }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .padding(.horizontal, 8)
                }
            }
            if state == .ready {
                if let notice { Text(notice).font(.caption).lineLimit(2) }
                strip.padding(.horizontal, 14)
                compactTools
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .background(Color.black.ignoresSafeArea())
    }
    #endif

    private var filmDesk: some View {
        Group {
            #if os(iOS)
            if compactDesk { phoneDesk } else { wideDesk }
            #else
            wideDesk
            #endif
        }
        .frame(minWidth: FilmDeskPlatform.touch ? nil : 900, minHeight: FilmDeskPlatform.touch ? nil : 560)
        .navigationTitle(film?.title ?? tr("Film", "录像"))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onContinuousHover { _ in chrome.poke() }
        .onChange(of: cardOpen) { _, open in chrome.pinned = open }
        .onChange(of: playback.time) { _, t in
            // Play clip (↩): once, then stop at its end.
            if let end = playOnceEnd, t >= end - 0.01 { playback.pause(); playOnceEnd = nil }
        }
        .onChange(of: playback.isPlaying) { _, playing in if !playing { playOnceEnd = nil } }
        .confirmationDialog(tr("Remove this film from Film?", "从录像中移除这段录像？"), isPresented: $confirmingRemoveFilm, titleVisibility: .visible) {
            Button(tr("Remove", "移除"), role: .destructive) { removeThisFilm() }
        } message: {
            Text(tr("The original video is kept. Undo restores the film and its clips.", "原录像会保留。撤销可连同片段一起恢复。"))
        }
        .sheet(item: $reviewDraft) { draft in
            FilmReviewEditor(draft: draft, players: reviewRoster, timing: rangeLabel, save: saveReview)
        }
        .sheet(isPresented: $choosingTags) { FilmTagPicker(tags: $tags) }
        .background {
            // ⌘↩ adds or saves the clip wherever the focus is (the name field
            // too); in Find it adds the selected clip to the window's reel.
            Button("") {
                if finding {
                    if let reel = attachedReel, let cut = foundCuts.first(where: { $0.id == findSelection }) { add(cut, toReel: reel) }
                } else if action.commits { runAction() }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .opacity(0).allowsHitTesting(false)
            // ⌘Z ⇧⌘Z step through the film's changes (not while a name is typed).
            Button("") { if !nameFocused { stepUndo() } }
                .keyboardShortcut("z", modifiers: .command)
                .opacity(0).allowsHitTesting(false)
            Button("") { if !nameFocused { stepRedo() } }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .opacity(0).allowsHitTesting(false)
            Button("") { toggleFind() }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0).allowsHitTesting(false)
            Button("") { if attachedReel != nil { showReel() } else { choosingReel = true } }
                .keyboardShortcut("2", modifiers: [.command, .shift])
                .opacity(0).allowsHitTesting(false)
        }
        .modifier(FullScreenWatch(fullScreen: $fullScreen))
        .task(id: filmId) {
            if let destination = target.destination, editing == nil { tags = [destination] }
            await load()
        }
        .task(id: "\(compactDesk)|\(sideBySide)|\(filmId)|\(state == .ready)|\(angles.count)") { await followOthers() }
        .task(id: film?.game?.sessionId) {
            // Cameras filed by their date only are lined up by their sound.
            guard let session = film?.game?.sessionId, angles.count > 1 else { return }
            let said = await data.lineUpBySound(session: session)
            if !said.isEmpty { say(said.joined(separator: " · ")) }
        }
        .onAppear { focused = true }
        .onDisappear { commitHighlightName(); playback.stop(); sync.stop() }
        .focusedSceneValue(\.filmDesk, menuActions)
        .accessibilityIdentifier("filmDesk")
    }

    /// The Film menu's commands for this view.
    private var menuActions: FilmDeskActions {
        let ready = state == .ready
        return FilmDeskActions(
            view: .film,
            playPause: { playback.toggle() },
            showFilm: nil,
            showReel: { if attachedReel != nil { showReel() } else { choosingReel = true } },
            markIn: ready ? { startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }()) } : nil,
            markOut: ready ? { setRange({ var r = range; r.markOut(at: playback.time); return r }()) } : nil,
            clearRange: range.isEmpty ? nil : { if editing != nil { closeCard() } else { dropRange() } },
            commit: action.commits ? { runAction() } : nil,
            commitTitle: action.commits ? action.title(chinese: zh) : nil,
            find: { toggleFind() },
            previousClip: ready ? { step(forward: false) } : nil,
            nextClip: ready ? { step(forward: true) } : nil,
            back5: ready ? { jump(-5) } : nil,
            forward5: ready ? { jump(5) } : nil,
            fileUnder: range.isClosed && openCut?.review == nil ? { choosingTags = true } : nil)
    }

    @ViewBuilder
    private var gameTimeline: some View {
        if let film, film.game != nil {
            FilmTracks(film: film, games: games, playback: playback,
                       suspended: !showing || state != .ready || !range.isEmpty || cardOpen,
                       availableHeight: deskHeight, seek: { start, end in
                playback.jump(to: start)
                playOnceEnd = end
                if end != nil { playback.play() }
                focused = true
                chrome.poke()
            }, perform: trackAction) { strip }
            .id(film.id)
            .confirmationDialog(tr("Remove this clip?", "移除此片段？"),
                                isPresented: Binding(get: { trackRemoval != nil }, set: { if !$0 { trackRemoval = nil } }),
                                titleVisibility: .visible, presenting: trackRemoval) { cut in
                Button(tr("Remove clip", "移除片段"), role: .destructive) {
                    guard film.cut(cut.id) != nil else { return }
                    record()
                    if cut.isAuto, let play = GameAngles.plays(angles).first(where: { $0.angle(in: filmId)?.cut.id == cut.id }) {
                        data.hide(play: play)
                    } else { data.deleteCut(cut.id, in: filmId) }
                    say(tr("Clip removed · Undo to restore", "已移除片段，可撤销"))
                }
            } message: { _ in
                Text(tr("This removes the clip for all tagged players. The recording and stats stay intact.",
                        "将从所有相关球员中移除此片段，保留原录像和统计。"))
            }
        } else { strip }
    }

    private func trackAction(_ action: FilmTrackAction, item: FilmActionMark) {
        let cut = item.cutID.flatMap { film?.cut($0) }
        playback.pause()
        switch action {
        case .add(let reel):
            if let cut { add(cut, toReel: reel) }
        case .remove: trackRemoval = cut
        case .edit, .review:
            playback.jump(to: item.span.lowerBound)
            if case .edit = action, let cut { open(cut); return }
            startNew()
            range = FilmDeskRange(inPoint: item.span.lowerBound, outPoint: item.span.upperBound)
            name = defaultName
            if case .review = action { beginReview(item.players.first) }
            else { openCard() }
        }
    }

    private var strip: some View {
        let lit: Set<UUID>? = finding && find.isFiltering ? Set(foundCuts.map(\.id)) : nil
        return FilmDeskStrip(duration: duration, time: playback.time, cuts: film?.cutsInOrder ?? [], range: range, thin: !compactDesk && !showing,
                             name: { cut in clipName(cut) },
                             sweeps: { FilmDeskPlatform.optionHeld },
                             seek: { t in
                                 playback.pause()
                                 playback.seek(to: t)
                                 chrome.poke()
                             },
                             setRange: { next in setRange(next) },
                             openCut: { cut in open(cut) },
                             openId: editing,
                             lit: lit,
                             ticks: ticks,
                             endsMovable: true,
                             holdToSweep: FilmDeskPlatform.touch)
    }

    #if os(macOS)
    @State private var relinkSource: FilmSourcePart?
    @State private var pickingLink = false
    @State private var relinkError: String?

    private func externalMessage(_ film: StudyFilm) -> some View {
        let sources = film.media.parts?.filter { FilmFiles.linked($0.media) }
            ?? [FilmSourcePart(source: film.id, media: film.media, duration: film.duration)]
        return VStack(spacing: 16) {
            FilmDeskMessage(title: tr("Connect external drive", "请连接外接硬盘"),
                            detail: relinkError ?? tr("Reconnect the drive or locate the original recording on this Mac. Your cuts are saved.",
                                                       "请重新连接硬盘，或在这台 Mac 上重新选择原录像。已剪辑的片段会保留。"),
                            symbol: "externaldrive.badge.exclamationmark")
            HStack {
                Button(tr("Retry", "重试")) { retryExternal() }
                if sources.count == 1, let source = sources.first {
                    Button(tr("Relink…", "重新关联…")) { relinkSource = source; pickingLink = true }
                } else {
                    Menu(tr("Relink…", "重新关联…")) {
                        ForEach(sources, id: \.source) { source in
                            Button(data.studyFilm(source.source)?.title ?? FilmStudy.length(source.duration)) {
                                relinkSource = source
                                pickingLink = true
                            }
                        }
                    }.fixedSize()
                }
            }.buttonStyle(.bordered)
        }
        .environment(\.colorScheme, .dark)
        .fileImporter(isPresented: $pickingLink, allowedContentTypes: FilmFiles.types) { result in
            guard case let .success(url) = result, let source = relinkSource else { return }
            Task {
                do {
                    _ = try await FilmFiles.link(url, sessionId: source.media.sessionId,
                                                 replacing: source.media, expectedDuration: source.duration)
                    FilmPreviews.schedule(data)
                    if film.id == filmId { retryExternal() }
                } catch {
                    if film.id == filmId { relinkError = error.localizedDescription }
                }
            }
        }
    }

    private func retryExternal() {
        relinkError = nil
        state = .opening
        Task { await load() }
    }

    private func checkExternalDrive() async {
        guard let film, FilmFiles.hasLinkedSource(film.media), state == .ready else { return }
        let media = film.media
        let unavailable = await Task.detached {
            let sources = media.parts?.map(\.media) ?? [media]
            return sources.contains { FilmFiles.linked($0) && FilmFiles.localAsset($0) == nil }
        }.value
        guard unavailable, filmId == film.id, state == .ready else { return }
        pendingTime = playback.time
        playback.stop()
        sync.stop()
        video = nil
        footage = AngleFootage()
        state = .missing
    }
    #endif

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
                if let film, FilmFiles.hasLinkedSource(film.media) {
                    #if os(macOS)
                    externalMessage(film)
                    #else
                    FilmDeskMessage(title: tr("Original on external drive", "原录像在外接硬盘上"),
                                    detail: tr("Open the full recording on your Mac. Synced highlights are available separately.",
                                               "请在 Mac 上打开完整录像。已同步的精彩片段可单独播放。"), symbol: "externaldrive")
                    #endif
                } else {
                    FilmDeskMessage(title: FilmDeskPlatform.touch ? tr("Not on This iPad Yet", "这台 iPad 上还没有它")
                                                                     : tr("Not in Photos on This Mac", "这台 Mac 的照片中没有它"),
                                    detail: angles.count > 1
                                        ? tr("iCloud may still be bringing it. Try another camera from the camera menu.", "iCloud 可能还在同步。可以从机位菜单换一个机位。")
                                        : tr("iCloud may still be bringing it.", "iCloud 可能还在同步。"),
                                    symbol: "icloud.and.arrow.down")
                }
            case .ready:
                PlayerSurface(player: playback.player)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { toggleFullScreen() }
                    .onTapGesture {
                        // The iPad: a tap shows or hides the controls; the Mac plays.
                        if FilmDeskPlatform.touch && !compactDesk { chrome.toggle() } else { playback.toggle(); chrome.poke() }
                        focused = true
                    }
                    // A sideways drag scrubs, the controls showing the time.
                    .scrubsOnDrag(.clip(playback), began: { chrome.poke() })
                    .accessibilityIdentifier("filmDesk.picture")
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        FilmDeskTopBar(
            title: film.map { $0.game != nil ? data.sessionFilmTitle($0, chinese: zh) : $0.title } ?? tr("Film", "录像"),
            detail: detail,
            view: .film,
            // The window's own close / minimise / zoom buttons sit at the top left.
            leadingInset: FilmDeskPlatform.touch || fullScreen ? 0 : 64,
            reel: { if attachedReel != nil { showReel() } else { closeCard(); finding = false; choosingReel = true } },
            detailTap: { toggleFind() },
            back: FilmDeskPlatform.touch ? { dismiss() } : nil
        ) {
            if angles.count > 1 { cameraChips }
            FilmDeskRoundButton(symbol: "arrow.uturn.backward", help: tr("Undo  ⌘Z", "撤销  ⌘Z"), id: "filmDesk.undo") { stepUndo() }
                .opacity(history.canUndo ? 1 : 0.4).disabled(!history.canUndo)
            FilmDeskRoundButton(symbol: "arrow.uturn.forward", help: tr("Redo  ⇧⌘Z", "重做  ⇧⌘Z"), id: "filmDesk.redo") { stepRedo() }
                .opacity(history.canRedo ? 1 : 0.4).disabled(!history.canRedo)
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
        if film.game != nil {
            if angles.count > 1 { bits.append(zh ? "\(angles.count) 个机位" : "\(angles.count) cameras") }
            // A clip credited to players is a highlight too (FilmCredits).
            let h = film.cuts.filter { $0.isAuto || GameAngles.isCredited($0) }.count, own = film.cuts.count - h
            bits.append(zh ? "\(h) 个精彩片段" : (h == 1 ? "1 highlight" : "\(h) highlights"))
            if own > 0 { bits.append(zh ? "\(own) 个片段" : (own == 1 ? "1 clip" : "\(own) clips")) }
        } else {
            let n = film.cuts.count
            bits.append(zh ? "\(n) 个片段" : (n == 1 ? "1 clip" : "\(n) clips"))
        }
        return bits.joined(separator: " · ")
    }

    private func clipName(_ cut: FilmCut) -> String {
        guard let film else { return cut.name }
        return cut.trimmedName ?? data.highlightTitle(cut, in: film, chinese: zh) ?? FilmStudy.label(cut.start)
    }

    private var moreMenu: some View {
        Menu {
            if compactDesk {
                Button(tr("Undo", "撤销")) { stepUndo() }.disabled(!history.canUndo)
                Button(tr("Redo", "重做")) { stepRedo() }.disabled(!history.canRedo)
            }
            Button(tr("Film Details…", "录像信息…")) { openDetails() }
            Picker(tr("Kind", "类型"), selection: Binding(get: { film?.kind ?? .game }, set: { v in record("kind"); data.setFilm(filmId) { $0.kind = v } })) {
                ForEach(FilmKind.allCases, id: \.self) { k in Text(k.title(chinese: zh)).tag(k) }
            }
            Button(tr("Find Clips…", "查找片段…")) { toggleFind() }
            if let session = film?.game?.sessionId {
                Divider()
                Button(tr("Session Highlights Reel", "本节精彩集锦")) { sessionReel(session, replays: true) }
                if angles.count > 1 {
                    Button(tr("Reel Without Replays", "集锦（不加回放）")) { sessionReel(session, replays: false) }
                    if !compactDesk { Toggle(tr("Side by Side", "并排看"), isOn: $sideBySide) }
                }
            }
            // Sound has its key and Film menu entry in step 7; until then here.
            Button(playback.isMuted ? tr("Turn Sound On", "打开声音") : tr("Turn Sound Off", "关闭声音")) {
                playback.setMuted(!playback.isMuted)
            }
            Divider()
            Button(tr("Remove from Film…", "从录像中移除…"), role: .destructive) { confirmingRemoveFilm = true }
            Divider()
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
        let touch = FilmDeskPlatform.touch
        return FilmDeskPill(isPlaying: playback.isPlaying, time: playback.time, duration: duration, speed: playback.speed,
                            togglePlay: { playback.toggle(); chrome.poke() },
                            setSpeed: { playback.setSpeed($0); chrome.poke() },
                            markIn: touch ? { startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }()) } : nil,
                            markOut: touch ? { setRange({ var r = range; r.markOut(at: playback.time); return r }()) } : nil) {
            // By touch, In and Out are their own buttons: the action shows
            // only what commits (Add Clip, Save, Done, Next, Too short).
            if !(touch && (action == .markIn || action == .markOut)) {
                FilmDeskActionButton(action: action, run: runAction)
            }
        }
    }

    @ViewBuilder
    private var clipCard: some View {
        let length = range.valid(duration: duration).map { $0.end - $0.start }
        let leave = { nameFocused = false; focused = true }
        if let cut = openCut, let review = cut.review {
            FilmDeskCard(kicker: review.kind.title(zh), trailing: rangeLabel) {
                Text(data.shortName(review.player)).font(.headline)
                Text(review.note).lineLimit(4)
                HStack {
                    Button { playOnce(cut) } label: { Label(tr("Play clip", "播放片段"), systemImage: "play.fill") }
                    Button(tr("Edit review", "编辑复盘")) { beginReview(review.player) }
                    Spacer()
                    Button(role: .destructive) { deleteOpenClip() } label: { Image(systemName: "trash") }
                        .accessibilityLabel(tr("Delete review", "删除复盘"))
                }.buttonStyle(.bordered)
            }
        } else if let cut = openCut, let play = openPlay {
            highlightCard(cut, play: play, length: length)
        } else if let cut = openCut, let film {
            let ordered = film.cutsInOrder
            let n = (ordered.firstIndex { $0.id == cut.id } ?? 0) + 1
            FilmClipCard(kicker: tr("Clip \(n) of \(ordered.count)", "片段 \(n) / \(ordered.count)"),
                         name: $name, tags: $tags, result: $result, length: length, focus: $nameFocused,
                         chooseTags: { choosingTags = true }, leaveField: leave,
                         credits: creditBinding, people: people, reviewPlayer: beginReview) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(cut.tags.filter { $0.kind == .athlete }) { tag in
                        if let line = copyState(cut: cut, tag: tag) {
                            FilmDeskCopyLine(athlete: tag.label, state: line) {
                                data.retryCopy(cut: cut.id, athlete: tag.ref, in: filmId)
                            }
                        }
                    }
                    FilmDeskClipFooter(
                        attachedReel: attachedReel.flatMap { id in data.studyReel(id).map { .init(id: id, title: $0.title) } },
                        recentReels: data.studyReels.filter { !$0.clips.isEmpty }.sorted { $0.createdAt > $1.createdAt }.prefix(5).map { .init(id: $0.id, title: $0.title) },
                        addTo: { reel in add(cut, toReel: reel) },
                        play: { playOnce(cut) },
                        delete: { deleteOpenClip() })
                }
            }
        } else {
            FilmClipCard(kicker: rangeLabel, name: $name, tags: $tags, result: $result, length: length, focus: $nameFocused,
                         chooseTags: { choosingTags = true }, leaveField: leave,
                         credits: creditBinding, people: people, reviewPlayer: beginReview)
        }
    }

    private var reviewRoster: [Student] {
        let session = data.sessionEvents.first { $0.id == film?.game?.sessionId }
        let roster: Set<UUID> = session.map { SessionRoster.ids(of: $0, programs: data.programs) } ?? []
        var ids = roster
        ids.formUnion(people.map(\.id))
        ids.formUnion(openCut?.players ?? [])
        if let player = openCut?.review?.player { ids.insert(player) }
        let list = data.students.filter { ids.contains($0.id) }
        return (list.isEmpty ? data.students : list).sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    private func beginReview(_ player: UUID?) {
        guard range.valid(duration: duration) != nil else { return }
        playback.pause()
        nameFocused = false
        let existing = openCut?.review
        let ids = credits.isEmpty ? (openCut?.players ?? []) : credits.map(\.player)
        let selected = player ?? existing?.player ?? (ids.count == 1 ? ids.first : nil)
        let typed = name == defaultName || name == saidName || openCut != nil ? "" : name
        reviewDraft = FilmReviewDraft(player: selected, existing: existing, note: existing?.note ?? typed)
    }

    private func saveReview(_ review: FilmReview) {
        guard let valid = range.valid(duration: duration) else { return }
        let cut = review.cut(start: valid.start, end: valid.end, playerName: data.shortName(review.player),
                             chinese: zh, updating: openCut)
        record()
        guard data.saveEvidence(cut, in: filmId) else {
            say(tr("Could not save review", "复盘保存失败"))
            return
        }
        if openCut?.review != nil || (editing == nil && credits.isEmpty && tags.isEmpty) { closeCard() }
        say(tr("Saved for review", "已保存复盘") + " · " + data.shortName(review.player))
    }

    private var rangeLabel: String {
        guard let valid = range.valid(duration: duration) else { return tr("New clip", "新片段") }
        return FilmStudy.label(valid.start) + " – " + FilmStudy.label(valid.end)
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
                          canAddToReel: attachedReel != nil, people: findPeople, selected: $findSelection,
                          open: { cut in finding = false; open(cut) },
                          addToReel: { cut in if let reel = attachedReel { add(cut, toReel: reel) } },
                          close: { closeFind() })
            .task(id: film?.cuts.count) { await makeThumbnails() }
    }

    private var detailsCard: some View {
        FilmDeskCard(kicker: tr("Film", "录像"), trailing: duration > 0 ? FilmStudy.label(duration) : "") {
            TextField(tr("Title", "标题"), text: Binding(get: { film?.title ?? "" }, set: { v in record("title"); data.setFilm(filmId) { $0.title = v } }))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .onKeyPress(.escape) { detailsOpen = false; focused = true; return .handled }
                .accessibilityIdentifier("filmDesk.details.title")
            HStack(spacing: 4) {
                ForEach(FilmKind.allCases, id: \.self) { k in
                    let on = film?.kind == k
                    Button { record("kind"); data.setFilm(filmId) { $0.kind = k } } label: {
                        Text(k.title(chinese: zh))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(on ? Color.black : .white)
                            .frame(maxWidth: .infinity).frame(height: FilmDeskMetrics.control)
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
        // (By touch the keyboard would cover the dock: the name is tapped to type.)
        if !FilmDeskPlatform.touch && !creditsShown { DispatchQueue.main.async { nameFocused = true } }
    }

    private var defaultName: String { FilmStudy.defaultName(after: film?.cuts ?? [], chinese: zh) }

    private func runAction() {
        switch action {
        case .markIn: startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }())
        case .markOut: setRange({ var r = range; r.markOut(at: playback.time); return r }())
        case .addClip, .addToReel: addClip()
        case .save: saveOpenClip()
        case .done: closeCard()
        case .next: step(forward: true)
        case .tooShort: break
        }
        chrome.poke()
    }

    // MARK: - A saved clip

    /// Opens a saved clip on the card: the playhead to its start, its range in
    /// yellow with fat ends to re-trim (sheet B3).
    private func open(_ cut: FilmCut) {
        commitHighlightName()
        detailsOpen = false
        editing = cut.id
        withAnimation(.easeOut(duration: 0.2)) { range = FilmDeskRange(inPoint: cut.start, outPoint: cut.end) }
        name = cut.name
        tags = cut.tags
        result = cut.result
        credits = cut.credits ?? []
        saidName = credits.isEmpty ? nil : FilmCredits.name(credits, chinese: zh, name: data.shortName)
        playback.pause()
        playback.seek(to: cut.start)
        nameFocused = false
        focused = true
    }

    private func saveOpenClip() {
        guard let cut = openCut, let valid = range.valid(duration: duration) else { return }
        var saved = FilmDeskCutting.edited(cut, name: name, range: valid, tags: tags, result: result)
        if cut.isAuto, cut.start != saved.start || cut.end != saved.end {
            saved.edited = true
            saved.angleChosen = true
        }
        if creditsShown { saved = FilmCredits.applied(credits, to: saved) }
        record()
        data.saveCut(saved, in: filmId)
        if cut.isAuto, (cut.start != saved.start || cut.end != saved.end), let play = openPlay {
            data.chooseAngle(play: play, film: filmId)
        }
        // The stored places carry an athlete's copy once it is made.
        tags = data.studyFilm(filmId)?.cut(cut.id)?.tags ?? tags
        name = saved.name
    }

    /// Avoid filing new cuts under a previously inspected clip's destinations.
    private func closeCard() {
        commitHighlightName()
        if editing != nil { tags = target.destination.map { [$0] } ?? [] }
        editing = nil
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        name = defaultName
        result = nil
        clearCredits()
        nameFocused = false
        focused = true
    }

    /// I on an open clip starts a new range (the card of the clip closes).
    private func startNew() {
        guard editing != nil else { return }
        tags = target.destination.map { [$0] } ?? []
        editing = nil
        range.clear()
        name = defaultName
        result = nil
        clearCredits()
    }

    /// No question first: Undo (⌘Z, the top bar) puts it back, filed
    /// where it was.
    private func deleteOpenClip() {
        guard let id = editing else { return }
        record()
        data.deleteCut(id, in: filmId)
        closeCard()
        say(tr("Clip deleted — Undo puts it back", "片段已删除，撤销可恢复"))
    }

    // MARK: - Undo

    /// The films this view changes: every camera of a game, else the film.
    private var touched: [StudyFilm] { angles.isEmpty ? (film.map { [$0] } ?? []) : angles }

    /// Before a change. A `key` folds a run of the same edit into one step.
    private func record(_ key: String? = nil) {
        let now = touched
        guard !now.isEmpty else { return }
        history.record(now, key: key)
    }

    private func stepUndo() {
        let now = touched
        guard let back = history.undo(from: now) else { return }
        for f in back { data.restoreFilm(f) }
        reloadOpenCard()
        say(tr("Undone", "已撤销"))
    }

    private func stepRedo() {
        let now = touched
        guard let next = history.redo(from: now) else { return }
        for f in next { data.restoreFilm(f) }
        reloadOpenCard()
        say(tr("Redone", "已重做"))
    }

    /// After an undo or redo the card shows the clip as stored (or closes if
    /// the clip is gone) — nothing typed is saved over it.
    private func reloadOpenCard() {
        guard let id = editing else { return }
        guard let cut = film?.cut(id) else {
            editing = nil
            withAnimation(.easeOut(duration: 0.2)) { range.clear() }
            name = defaultName
            result = nil
            clearCredits()
            return
        }
        range = FilmDeskRange(inPoint: cut.start, outPoint: cut.end)
        name = cut.name
        tags = cut.tags
        result = cut.result
        credits = cut.credits ?? []
        saidName = credits.isEmpty ? nil : FilmCredits.name(credits, chinese: zh, name: data.shortName)
    }

    /// Takes the film out of Hoopsidian (never out of Photos); the page it
    /// returns to offers Undo, which brings back the film and every clip.
    private func removeThisFilm() {
        let store = data
        guard let removed = store.removeFilm(filmId) else { return }
        MediaUndoCenter.shared.offer(tr("Film removed — original video kept", "已移除录像，原文件已保留")) {
            store.restoreFilm(removed)
        }
        dismiss()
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
        guard let film = data.studyFilm(filmId), let stored = film.cut(cut.id) else { return }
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

    // MARK: - Game film

    /// Each camera's name; two of the same kind are numbered ("Gimbal 1",
    /// "Gimbal 2"), with the phone that filmed it when there is one.
    private func cameraName(_ angle: StudyFilm) -> String {
        let label = angle.game?.cameraAngle.label(chinese: zh) ?? tr("Camera", "机位")
        let same = angles.filter { ($0.game?.cameraAngle.label(chinese: zh) ?? "") == label }
        guard same.count > 1, let i = same.firstIndex(where: { $0.id == angle.id }) else { return label }
        return "\(label) \(i + 1)"
    }

    /// ONE button for the cameras (19 Dec 2026, Luther: the chips were bare
    /// icons upright and "Gi…" / "Sid el…" on its side — "fix this"): the
    /// camera on screen by name, a menu of every camera, side by side.
    private var cameraChips: some View {
        let current = angles.first { $0.id == filmId }
        return Menu {
            Section(tr("Main picture", "主画面")) {
                ForEach(angles) { angle in
                    Button { show(angle) } label: {
                        let on = angle.id == filmId
                        let device = angle.game?.cameraName ?? ""
                        Label {
                            Text(cameraName(angle) + (angle.game?.needsLineUp == true ? tr(" · to line up", " · 待对齐") : ""))
                            if !device.isEmpty { Text(device) }
                        } icon: {
                            Image(systemName: on ? "checkmark" : "video")
                        }
                    }
                    .accessibilityIdentifier("filmDesk.camera")
                }
            }
            Divider()
            if !compactDesk {
                Button { sideBySide.toggle() } label: {
                    Label(sideBySide ? tr("Hide the Other Cameras", "隐藏其他机位") : tr("Show Cameras Side by Side", "并排显示所有机位"),
                          systemImage: "rectangle.split.2x1")
                }
                .accessibilityIdentifier("filmDesk.sideBySide")
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "video.fill").font(.system(size: 11))
                Text(current.map(cameraName) ?? tr("Camera", "机位"))
                    .lineLimit(1)
                    .fixedSize()
                Text("\(angles.count)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                if angles.contains(where: { $0.game?.needsLineUp == true }) {
                    Circle().fill(.orange).frame(width: 6, height: 6)
                }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: FilmDeskMetrics.control)
            .contentShape(Capsule())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize()
        .filmDeskGlass(Capsule())
        .help(tr("Cameras", "机位"))
        .accessibilityLabel(tr("Camera: ", "机位：") + (current.map(cameraName) ?? ""))
        .accessibilityIdentifier("filmDesk.cameras")
    }

    /// The other cameras beside the main picture, following it; a tile swaps
    /// itself in; each says how it was lined up and can be nudged.
    private var followerColumn: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(sync.followers) { follower in followerTile(follower) }
            }
            .padding(.top, 72)
            .padding(.bottom, 150)
            .padding(.horizontal, 12)
        }
        .scrollIndicators(.never)
    }

    private func followerTile(_ follower: AngleSyncPlayback.Follower) -> some View {
        let other = angles.first { $0.id == follower.filmId }
        let covers = other.map { GameAngles.covers($0, at: playback.time + follower.delta) } ?? false
        let info = other?.game
        return VStack(alignment: .leading, spacing: 8) {
            PlayerSurface(player: follower.playback.player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if !covers {
                        Text(tr("Not rolling at this moment", "这时还没开拍"))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).frame(height: 24)
                            .filmDeskGlass(Capsule())
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
                .onTapGesture { if let other { show(other) } }
                .help(tr("Make this the main picture", "设为主画面"))
            HStack(spacing: 4) {
                Text(info?.cameraAngle.label(chinese: zh) ?? "").font(.system(size: 12, weight: .semibold))
                Text(lineUpWords(info)).font(.system(size: 11))
                    .foregroundStyle(info?.needsLineUp == true ? Color.orange : .white.opacity(0.55))
                    .lineLimit(1)
            }
            HStack(spacing: 4) {
                ForEach([-1.0, -0.1, 0.1, 1.0], id: \.self) { step in
                    Button {
                        guard let other else { return }
                        record()
                        data.lineUp(film: other.id, by: -step)
                        Task { await followOthers() }
                    } label: {
                        Text(step.magnitude >= 1 ? String(format: "%+.0f s", step) : String(format: "%+.1f", step))
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .frame(maxWidth: .infinity).frame(height: 24)
                            .background(Color.white.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("filmDesk.lineUp")
                }
            }
        }
        .padding(10)
        .filmDeskGlass(RoundedRectangle(cornerRadius: 14), card: true)
        .foregroundStyle(.white)
        .accessibilityIdentifier("filmDesk.follower")
    }

    private func lineUpWords(_ info: GameFilmInfo?) -> String {
        switch info?.alignedBy {
        case "sound": tr("lined up by sound", "按声音对齐")
        case "hand": tr("lined up by hand", "手动对齐")
        case "date": tr("by the video's date only", "只按视频时间")
        default: tr("lined up by the clock", "按时钟对齐")
        }
    }

    private func followOthers() async {
        guard !compactDesk, sideBySide, state == .ready, let current = film, angles.count > 1 else { sync.stop(); return }
        var list: [(filmId: UUID, asset: AVAsset, delta: Double)] = []
        for other in angles where other.id != current.id {
            guard let asset = await footage.load(other) else { continue }
            list.append((other.id, asset, GameAngles.time(0, from: current, to: other)))
        }
        await sync.follow(playback, angles: list)
    }

    /// Another camera becomes the main picture at the same moment.
    private func show(_ other: StudyFilm) {
        guard let current = film, other.id != current.id else { return }
        closeCard()
        finding = false
        pendingTime = GameAngles.time(playback.time, from: current, to: other)
        keepPlaying = playback.isPlaying
        angleId = other.id
    }

    /// The highlight card (sheets B4, L2): its name from the stat sheet until
    /// one is typed, the camera the reel uses, −1 s / +1 s / Start here, take out.
    private func highlightCard(_ cut: FilmCut, play: GamePlay, length: Double?) -> some View {
        let statTitle = film.map { GameHighlights.title(of: cut, in: $0, games: games, chinese: zh, name: data.shortName) } ?? ""
        return FilmDeskCard(kicker: rangeLabel,
                            trailing: length.map { String(format: zh ? "%.1f 秒" : "%.1f s", $0) } ?? "") {
            TextField("", text: $name, prompt: Text(statTitle).foregroundStyle(.white.opacity(0.6)))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .focused($nameFocused)
                .onKeyPress(.escape) { nameFocused = false; focused = true; return .handled }
                .onSubmit { commitHighlightName(); nameFocused = false; focused = true }
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("filmDesk.highlight.name")
            Button { beginReview(nil) } label: {
                Label(tr("Coaching review", "教练复盘"), systemImage: "text.bubble")
            }.buttonStyle(.bordered).disabled(length == nil)
            FilmDeskTagRow(tags: $tags, add: { choosingTags = true })
            if play.angles.count > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Shown from", "使用机位")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    HStack(spacing: 4) {
                        ForEach(play.angles, id: \.filmId) { angle in
                            let on = angle.filmId == play.chosen.filmId
                            Button { record(); data.chooseAngle(play: play, film: on && play.picked ? nil : angle.filmId) } label: {
                                Text(angle.angle.label(chinese: zh))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(on ? Color.black : .white)
                                    .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                                    .background(on ? FilmDeskInk.here : Color.white.opacity(0.08), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .accessibilityIdentifier("filmDesk.highlight.angle")
                        }
                        if !play.picked {
                            Text(tr("automatic", "自动")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                smallButton(tr("−1 s", "−1 秒"), id: "filmDesk.highlight.earlier") { nudge(play, by: -1) }
                smallButton(tr("+1 s", "+1 秒"), id: "filmDesk.highlight.later") { nudge(play, by: 1) }
                smallButton(tr("Align event", "对齐事件"), id: "filmDesk.highlight.here") {
                    record()
                    data.place(play: play, inFilm: filmId, at: playback.time)
                    followMove(cut.id)
                }
                Spacer(minLength: 0)
                Button { takeOut(play) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(FilmDeskInk.stop)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(tr("Take this highlight out", "删掉这个精彩片段"))
                .accessibilityLabel(tr("Take this highlight out", "删掉这个精彩片段"))
                .accessibilityIdentifier("filmDesk.highlight.takeOut")
            }
        }
        .accessibilityIdentifier("filmDesk.card.highlight")
    }

    private func smallButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func nudge(_ play: GamePlay, by seconds: Double) {
        record()
        data.nudge(play: play, by: seconds)
        if let id = editing { followMove(id) }
    }

    /// The open highlight moved: its range and the playhead follow.
    private func followMove(_ id: UUID) {
        guard let cut = film?.cut(id) else { return }
        range = FilmDeskRange(inPoint: cut.start, outPoint: cut.end)
        playback.seek(to: cut.start)
    }

    /// Takes the highlight out of every camera; the next one opens.
    private func takeOut(_ play: GamePlay) {
        let next = film.flatMap { FilmDeskCutting.neighbour(of: editing, at: playback.time, in: $0.cuts, forward: true) }
        name = ""   // nothing to keep
        editing = nil
        record()
        data.hide(play: play)
        say(tr("Highlight taken out — Undo puts it back", "精彩片段已移出，撤销可恢复"))
        if let next, let again = film?.cut(next.id) { open(again) } else { closeCard() }
    }

    /// A name typed on a highlight is kept (the box turns solid); emptied, the
    /// stat sheet's comes back.
    private func commitHighlightName() {
        guard let cut = openCut, cut.isAuto else { return }
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed != cut.name else { return }
        record()
        data.saveCut(FilmDeskCutting.edited(cut, name: typed, range: (cut.start, cut.end), tags: cut.tags, result: cut.result), in: filmId)
    }

    private func sessionReel(_ session: UUID, replays: Bool) {
        if let id = data.makeSessionReel(session: session, replays: replays, chinese: zh) {
            chosenReel = id
            showReel()
        }
    }

    /// The athletes credited in this film's highlights, for Find.
    private var findPeople: [(UUID, String)] {
        guard film?.game != nil else { return [] }
        let ids = Set((film?.cuts ?? []).flatMap { cut in
            (cut.players ?? []) + [cut.review?.player].compactMap { $0 }
        })
        return ids.map { ($0, data.shortName($0)) }.sorted { $0.1 < $1.1 }
    }

    // MARK: - Film | Reel

    private func showReel() {
        commitHighlightName()
        playback.pause()
        choosingReel = false
        viewChoice = .reel
    }

    /// Reel → Film: that film at that frame (and a clip to open: Re-trim).
    private func showFilm(_ id: UUID, at: Double, cut: UUID?) {
        viewChoice = .film
        if id == filmId, state == .ready {
            playback.seek(to: at)
            if let cut, let found = film?.cut(cut) { open(found) }
        } else {
            pendingTime = at
            pendingCut = cut
            keepPlaying = false
            angleId = id
        }
    }

    /// Film → Reel with no reel attached: which one (sheet B11).
    private var reelChooser: some View {
        let sources = Set(angles.map(\.id) + [filmId])
        let recent = data.studyReels.filter { reel in
            reel.clips.contains { clip in clip.filmId.map { sources.contains($0) } ?? false }
        }.sorted { $0.createdAt > $1.createdAt }.prefix(4)
        return FilmDeskCard(kicker: tr("Reels from this footage", "相关集锦")) {
            if let session = film?.game?.sessionId {
                let plays = GameAngles.plays(angles)
                if !plays.isEmpty {
                    HStack {
                        Button(tr("Session highlights", "本节集锦")) { sessionReel(session, replays: angles.count > 1) }
                        Spacer()
                        Menu(tr("Player highlights", "球员集锦")) {
                            ForEach(data.students.filter { student in plays.contains { $0.players.contains(student.id) } }) { student in
                                Button(student.primaryDisplayName) {
                                    if let id = data.makeAthleteReel(athlete: student, session: session, chinese: zh) {
                                        chosenReel = id
                                        showReel()
                                    }
                                }
                            }
                        }.fixedSize()
                    }.buttonStyle(.bordered)
                }
            }
            if recent.isEmpty {
                Text(tr("No saved reels for this footage.", "暂无相关集锦。")).font(.caption).foregroundStyle(.secondary)
            }
            VStack(spacing: 2) {
                ForEach(Array(recent)) { reel in
                    Button { chosenReel = reel.id; showReel() } label: {
                        HStack {
                            Image(systemName: "film.stack").foregroundStyle(.white.opacity(0.55))
                            Text(reel.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Spacer()
                            Text(FilmStudy.label(reel.duration)).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(.horizontal, 8).frame(height: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("filmDesk.chooser.reel")
                }
            }
            HStack {
                Button(tr("Cancel", "取消")) { choosingReel = false; focused = true }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    let new = StudyReel(title: Reels.defaultTitle(chinese: zh, count: data.studyReels.count))
                    data.addReel(new)
                    chosenReel = new.id
                    showReel()
                } label: {
                    Text(tr("New Reel", "新剪辑")).font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                        .background(FilmDeskInk.act, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("filmDesk.chooser.new")
            }
        }
        .accessibilityIdentifier("filmDesk.chooser")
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
        var cut = FilmDeskCutting.newCut(name: name, range: valid, tags: tags, result: result)
        if creditsShown { cut = FilmCredits.applied(credits, to: cut) }
        record()
        data.saveCut(cut, in: filmId)
        say(tr("Saved", "已保存") + " · " + cut.name + " · " + rangeLabel)
        if let reel = attachedReel, let stored = data.studyFilm(filmId), let saved = stored.cut(cut.id) {
            data.setReel(reel) { $0.clips.append(ReelClip(cut: saved, of: stored)) }
        }
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        result = nil
        clearCredits()
        name = defaultName
        nameFocused = false
        focused = true
    }

    /// The bubbles changed: the name follows while it is the one they gave
    /// (or still the counted default), and a basket makes it a make.
    private func setCredits(_ next: [FilmCredit]) {
        credits = next
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let said = next.isEmpty ? nil : FilmCredits.name(next, chinese: zh, name: data.shortName)
        if typed.isEmpty || typed == saidName || typed == defaultName { name = said ?? defaultName }
        saidName = said
        result = FilmCredits.result(next)
    }

    private func clearCredits() {
        credits = []
        saidName = nil
    }

    private func dropRange() {
        withAnimation(.easeOut(duration: 0.2)) { range.clear() }
        nameFocused = false
        focused = true
    }

    // MARK: - Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        chrome.poke()
        guard reviewDraft == nil, state == .ready, press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        if press.key == .escape {
            if nameFocused { nameFocused = false; focused = true; return .handled }
            if choosingReel { choosingReel = false; return .handled }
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
            if action.commits { runAction(); return .handled }
            if let cut = openCut { playOnce(cut); return .handled }
            return .ignored
        case .delete, .deleteForward:
            if editing != nil, !repeating { deleteOpenClip(); return .handled }
            return .ignored
        default: break
        }
        switch press.characters {
        case "i": if !repeating { startNew(); setRange({ var r = range; r.markIn(at: playback.time); return r }()) }
        case "o": if !repeating { setRange({ var r = range; r.markOut(at: playback.time); return r }()) }
        case "t" where range.isClosed && openCut?.review == nil: choosingTags = true
        case "1", "2", "3", "4":
            guard range.isClosed, openCut?.review == nil else { return .ignored }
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
        FilmDeskPlatform.toggleFullScreen()
    }

    // MARK: - Loading

    private func load() async {
        guard let film else { return }
        // Photos (or, in DEBUG, a demo film made as a file); every camera of
        // a game through the same loader.
        let loaded = await footage.load(film)
        guard !Task.isCancelled, film.id == filmId else { return }
        guard let av = loaded else {
            state = .missing
            return
        }
        thumbs = [:]
        await open(av)
        if film.duration <= 0, playback.duration > 0 {
            let length = playback.duration
            data.setFilm(filmId) { $0.duration = length }
        }
    }

    private func open(_ asset: AVAsset) async {
        if let film { FilmPreviews.sourceOpened(film.media, asset: asset) }
        video = asset
        await playback.load(asset)
        playback.pause()
        name = defaultName
        // Another camera of the game: the same moment, still playing if it was.
        if let at = pendingTime {
            pendingTime = nil
            if let film, film.game == nil || GameAngles.covers(film, at: at) { playback.seek(to: at) } else { playback.seek(to: 0) }
            if keepPlaying { playback.play() }
            keepPlaying = false
            withAnimation(.easeOut(duration: 0.2)) { state = .ready }
            if let id = pendingCut, let cut = film?.cut(id) { pendingCut = nil; open(cut) }
            return
        }
        guard !openedTarget else { playback.seek(to: 0); state = .ready; return }
        openedTarget = true
        if let cutId = target.cut, let cut = film?.cut(cutId) {
            playback.seek(to: cut.start)
            DispatchQueue.main.async {
                open(cut)
                if cut.review != nil { playOnce(cut) }
            }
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
                    for cut in data.studyFilm(filmId)?.cuts ?? [] where !before.contains(cut.id) {
                        let json = (try? encoder.encode(cut)).flatMap { String(data: $0, encoding: .utf8) } ?? "?"
                        FileHandle.standardError.write(Data("filmDesk added \(json)\n".utf8))
                    }
                }
            }
        }
        #endif
    }
}
