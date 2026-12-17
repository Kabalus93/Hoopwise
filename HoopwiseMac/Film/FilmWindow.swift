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

    private enum LoadState { case opening, ready, missing }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var film: StudyFilm? { data.studyFilm(target.film) }
    private var duration: Double { playback.duration > 0 ? playback.duration : (film?.duration ?? 0) }
    private var showing: Bool { chrome.visible || state != .ready }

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
                    pill
                        .padding(.bottom, 104 - 32 - FilmDeskStrip.height)
                        .transition(.opacity)
                }
                FilmDeskStrip(duration: duration, time: playback.time, cuts: film?.cutsInOrder ?? [], thin: !showing,
                              name: { cut in clipName(cut) }) { t in
                    playback.pause()
                    playback.seek(to: t)
                    chrome.poke()
                }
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
            reel: target.reel.map { reel in { openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: reel)) } }
        ) {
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
            EmptyView()
        }
    }

    // MARK: - Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        chrome.poke()
        guard state == .ready, press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        let repeating = press.phase == .repeat
        switch press.characters {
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
        await playback.load(asset)
        playback.pause()
        if let cutId = target.cut, let cut = film?.cut(cutId) {
            playback.seek(to: cut.start)
        } else {
            // A paused player that was never seeked draws no frame: seek even to 0.
            playback.seek(to: target.startAt ?? 0)
        }
        withAnimation(.easeOut(duration: 0.2)) { state = .ready }
        #if DEBUG
        // HOOPWISE_FILM_DESK_PLAY=1 starts playing at once (the playing-idle look).
        if ProcessInfo.processInfo.environment["HOOPWISE_FILM_DESK_PLAY"] != nil { playback.play() }
        #endif
    }
}
