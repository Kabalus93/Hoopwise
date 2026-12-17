import SwiftUI

// THE FILM DESK — Film Study as one screen (17 Dec 2026, Luther's mockup
// "HoopWise Film: visual guide and page wiring", Direction B). The picture
// fills the window; dark glass controls float over it and fade while it plays;
// one dock at the bottom centre; one strip under it. Step 1 of 7: the shell —
// picture, top bar, the dock (play, time, speed) and the strip as a whole-film
// scrubber. Cutting, cards, Find, game film and the reel come in later steps
// (docs: CLAUDE.md "Film desk").
//
// Platform-neutral on purpose: the iPad takes the same views in step 7.

/// The six colours, one job each (sheet B0).
enum FilmDeskInk {
    /// Here: the playhead, the open range, whatever is selected.
    static let here = Color(red: 1, green: 0.839, blue: 0.039)          // #FFD60A
    /// Do: an action that commits, Send, the tool in hand.
    static let act = Color(red: 0.145, green: 0.388, blue: 0.922)       // #2563EB
    /// A saved clip on the film strip (dashed = from the stat sheet).
    static let clip = Color(red: 0.216, green: 0.784, blue: 0.863)      // #37C8DC
    /// A freeze on the reel strip.
    static let freeze = Color(red: 0.706, green: 0.549, blue: 1)        // #B48CFF
    /// The voice-over line.
    static let voice = Color(red: 0.243, green: 0.827, blue: 0.420)     // #3ED36B
    /// Recording, delete.
    static let stop = Color(red: 1, green: 0.271, blue: 0.227)          // #FF453A
}

/// Whether the controls show. While the film plays and nothing moves for
/// `idle` seconds they fade (the strip thins to a progress line); any key,
/// click or pointer movement brings them back. Paused, they always show.
@MainActor
@Observable
final class FilmDeskChrome {
    static let idle: Double = 2
    private(set) var visible = true
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private var playing = false
    /// Something that must not fade is open (a card, a menu, Find).
    @ObservationIgnored var pinned = false { didSet { poke() } }

    /// Activity: show the controls and start the idle clock again.
    func poke() {
        if !visible { withAnimation(.easeOut(duration: 0.18)) { visible = true } }
        schedule()
    }

    /// The iPad: a tap on the picture shows or hides the controls (it does not
    /// play). A card that is open keeps them (pinned).
    func toggle() {
        if visible, !pinned {
            hideTask?.cancel()
            withAnimation(.easeInOut(duration: 0.25)) { visible = false }
        } else {
            poke()
        }
    }

    func setPlaying(_ value: Bool) {
        playing = value
        poke()
    }

    private func schedule() {
        hideTask?.cancel()
        guard playing, !pinned else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(FilmDeskChrome.idle))
            guard !Task.isCancelled, let self, self.playing, !self.pinned else { return }
            withAnimation(.easeInOut(duration: 0.45)) { self.visible = false }
        }
    }
}

extension View {
    /// The desk's dark glass: black-grey at 80 %, blurred, a faint white edge.
    /// Dark whatever the Mac's appearance, so it reads the same over film.
    func filmDeskGlass<S: InsettableShape>(_ shape: S, card: Bool = false) -> some View {
        self
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color(white: 0.09).opacity(card ? 0.86 : 0.8)))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    .shadow(color: .black.opacity(card ? 0.35 : 0.2), radius: card ? 18 : 8, y: card ? 6 : 2)
            }
            .environment(\.colorScheme, .dark)
    }
}

extension EnvironmentValues {
    /// An upright iPad: the desk's cards take the dock's full width (sheet B12).
    @Entry var filmDeskWideCards: Bool = false
}

private var deskChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private func deskTr(_ en: String, _ zh: String) -> String { deskChinese ? zh : en }

/// Film | Reel, dead centre of the top bar.
enum FilmDeskView: String, Codable, Hashable { case film, reel }

struct FilmDeskSwitch: View {
    let current: FilmDeskView
    /// Nil = that side cannot be opened from here yet (the button says why).
    var reel: (() -> Void)?
    var film: (() -> Void)?

    var body: some View {
        HStack(spacing: 2) {
            segment(deskTr("Film", "录像"), on: current == .film, action: film, id: "filmDesk.view.film")
            segment(deskTr("Reel", "剪辑"), on: current == .reel, action: reel, id: "filmDesk.view.reel")
        }
        .padding(3)
        .filmDeskGlass(Capsule())
    }

    private func segment(_ title: String, on: Bool, action: (() -> Void)?, id: String) -> some View {
        Button { if !on { action?() } } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? Color.black : Color.white.opacity(action == nil && !on ? 0.4 : 0.85))
                .padding(.horizontal, 16)
                .frame(height: 28)
                .background(on ? Color.white.opacity(0.92) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!on && action == nil)
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(action == nil && !on ? deskTr("No reel is attached to this film yet", "这段录像还没有关联剪辑") : "")
        .accessibilityIdentifier(id)
    }
}

/// The top bar: title and detail on the left, Film | Reel in the middle,
/// the view's own buttons on the right. 56 pt.
struct FilmDeskTopBar<Trailing: View>: View {
    let title: String
    let detail: String
    let view: FilmDeskView
    var leadingInset: CGFloat = 0
    var reel: (() -> Void)?
    var film: (() -> Void)?
    /// A click on the detail line (the clip count opens Find).
    var detailTap: (() -> Void)? = nil
    /// The iPad: back to the page the desk was opened from.
    var back: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ZStack {
            HStack(spacing: 12) {
                if let back {
                    FilmDeskRoundButton(symbol: "chevron.left", help: deskTr("Back", "返回"), id: "filmDesk.back", action: back)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        .accessibilityIdentifier("filmDesk.title")
                    if !detail.isEmpty {
                        Button { detailTap?() } label: {
                            Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .disabled(detailTap == nil)
                        .accessibilityIdentifier("filmDesk.detail")
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 6)
                Spacer(minLength: 0)
                HStack(spacing: 8) { trailing() }
            }
            .padding(.leading, leadingInset)
            FilmDeskSwitch(current: view, reel: reel, film: film)
        }
        .padding(.horizontal, 20)
        .frame(height: 56)
        .environment(\.colorScheme, .dark)
    }
}

/// A round glass button for the top bar.
struct FilmDeskRoundButton: View {
    let symbol: String
    let help: String
    var id: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .filmDeskGlass(Circle())
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }
}

/// The dock's pill: play, the time, the speed, then (from step 2) the one
/// action. 48 pt high, centred over the strip.
struct FilmDeskPill<Action: View>: View {
    let isPlaying: Bool
    let time: Double
    let duration: Double
    /// Nil: no speed control (a reel's clips each have their own).
    let speed: Double?
    let togglePlay: () -> Void
    var setSpeed: (Double) -> Void = { _ in }
    /// The iPad: In and Out flank Play, under the thumbs (sheet B12).
    var markIn: (() -> Void)? = nil
    var markOut: (() -> Void)? = nil
    @ViewBuilder var action: () -> Action

    static var speeds: [Double] { [0.125, 0.25, 0.5, 1, 1.5, 2] }
    static func speedLabel(_ s: Double) -> String {
        switch s {
        case 0.125: "⅛×"
        case 0.25: "¼×"
        case 0.5: "½×"
        default: "\(s.formatted())×"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            if let markIn { markButton(deskTr("In", "入点"), id: "filmDesk.in", action: markIn) }
            Button(action: togglePlay) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 36, height: 36)
                    .background(Color.white, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(isPlaying ? deskTr("Pause  Space", "暂停  空格") : deskTr("Play  Space", "播放  空格"))
            .accessibilityLabel(isPlaying ? deskTr("Pause", "暂停") : deskTr("Play", "播放"))
            .accessibilityIdentifier("filmDesk.play")
            if let markOut { markButton(deskTr("Out", "出点"), id: "filmDesk.out", action: markOut) }

            (Text(FilmStudy.label(time)).foregroundStyle(.white)
             + Text(" / " + FilmStudy.label(duration)).foregroundStyle(.white.opacity(0.5)))
                .font(.system(size: 17).monospacedDigit())
                .accessibilityIdentifier("filmDesk.time")

            if let speed { speedMenu(speed) }

            action()
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(height: 48)
        .filmDeskGlass(Capsule())
    }

    private func markButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 52, minHeight: 44)
                .background(Color.white.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func speedMenu(_ speed: Double) -> some View {
            Menu {
                ForEach(Self.speeds, id: \.self) { s in
                    Button { setSpeed(s) } label: {
                        if s == speed { Label(Self.speedLabel(s), systemImage: "checkmark") } else { Text(Self.speedLabel(s)) }
                    }
                }
            } label: {
                Text(Self.speedLabel(speed))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(speed == 1 ? Color.white.opacity(0.85) : FilmDeskInk.here)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(deskTr("Speed", "速度"))
            .accessibilityIdentifier("filmDesk.speed")
    }
}

/// A full-picture message (opening, missing, removed — sheet B11).
struct FilmDeskMessage: View {
    let title: String
    var detail: String = ""
    var symbol: String? = nil
    var busy = false

    var body: some View {
        VStack(spacing: 10) {
            if busy { ProgressView().controlSize(.regular) }
            if let symbol { Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(.white.opacity(0.7)) }
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            if !detail.isEmpty { Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)) }
        }
        .multilineTextAlignment(.center)
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("filmDesk.message")
    }
}
