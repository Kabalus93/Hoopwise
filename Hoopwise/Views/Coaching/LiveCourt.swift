import SwiftUI
import UIKit

// MARK: - The court board (6 Dec 2026, Luther)
//
// The live game on an iPad or the Mac with two teams on court, redesigned
// "ergonomics first" from a mockup Luther iterated on:
// · CARDS, not rows: a big photo on each team's OUTER edge (Blue's on the
//   left, the other team's on the right), the name, the points, and the
//   non-zero stats as bold figures — "I sometimes struggle finding the
//   players during a game … their picture is too small".
// · GESTURES ON THE CARD ("Tap = miss", the default scheme): a TAP is a miss
//   and opens "Rebound?" for five seconds — the next player tapped, either
//   team, gets the rebound; empty space or time means nobody did. A HOLD
//   (0.3 s, Settings → Game scoring) is a basket. A DRAG onto a teammate is a
//   basket and an assist; onto an OPPONENT, the player lost the ball to them:
//   a steal and a turnover in one gesture. "Classic" keeps tap = basket.
// · NO BUTTONS BESIDE THE CARDS: REB · BLK · TO · FOUL (and MISS in Classic)
//   sit on one island between the teams, each dragged onto any player.
// · THE CLOCK IS PLAY / PAUSE: tap it.
// · FEEDBACK, all under 0.6 s and quieter with Reduce Motion: a ring traces
//   the card while holding; a basket springs the card, glows and "+2" rises;
//   a miss flashes red with ripples from the touch; the passer glows.
// The phone keeps its own screen (LiveTeamPanel's rows, one team at a time).

/// How a tap on a player is read.
enum GameScoringScheme: String, CaseIterable, Identifiable {
    /// Tap = miss, hold = basket (the court board's own scheme).
    case tapMiss
    /// Tap = basket; misses come from the MISS button.
    case classic

    var id: String { rawValue }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .tapMiss: zh ? "点击 = 不中" : "Tap = miss"
        case .classic: zh ? "经典" : "Classic"
        }
    }

    func detail(chinese zh: Bool) -> String {
        switch self {
        case .tapMiss:
            zh ? "点击球员 = 投篮不中（接着点抢到篮板的人）· 按住 = 进球 · 拖到队友 = 助攻 · 拖到对手 = 抢断"
               : "Tap a player = a miss (then tap who got the rebound) · hold = a basket · drag onto a teammate = assist · onto an opponent = steal"
        case .classic:
            zh ? "点击球员 = 进球 · 把「不中」拖到投篮的人 · 拖到队友 = 助攻 · 拖到对手 = 抢断"
               : "Tap a player = a basket · drag MISS onto the shooter · drag onto a teammate = assist · onto an opponent = steal"
        }
    }
}

/// Settings → Game scoring (device settings — they follow the coach's hand,
/// not the team).
enum GameScoringSettings {
    static let schemeKey = "game.scoring.scheme"
    static let holdKey = "game.scoring.hold"
    static let hapticsKey = "game.scoring.haptics"
    /// The ids of the first games shown with the hint line.
    static let hintKey = "game.scoring.hintGames"

    static let defaultHold = 0.3
    static let holdRange: ClosedRange<Double> = 0.2...0.6
    /// How long "Rebound?" waits after a miss.
    static let reboundSeconds = 5.0
    /// The hint line shows for the coach's first games on the board.
    static let hintGames = 3
    /// A player with this many fouls is out (FIBA); shown in red, not enforced.
    static let foulOut = 5
    /// From this many team fouls in a period the other team shoots (FIBA).
    static let teamFoulPenalty = 5

    static var scheme: GameScoringScheme {
        GameScoringScheme(rawValue: UserDefaults.standard.string(forKey: schemeKey) ?? "") ?? .tapMiss
    }
    static var hold: Double { clampHold(UserDefaults.standard.object(forKey: holdKey) as? Double ?? defaultHold) }
    static func clampHold(_ value: Double) -> Double { min(holdRange.upperBound, max(holdRange.lowerBound, value)) }
    static var haptics: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }

    /// Whether the hint line shows for this game: one of the coach's first
    /// three games on the board (the game is remembered on first sight).
    static func showsHint(gameId: UUID, defaults: UserDefaults = .standard) -> Bool {
        var seen = defaults.stringArray(forKey: hintKey) ?? []
        if seen.contains(gameId.uuidString) { return true }
        guard seen.count < hintGames else { return false }
        seen.append(gameId.uuidString)
        defaults.set(seen, forKey: hintKey)
        return true
    }
}

/// Haptics, when the coach has them on. (An iPad has no haptic motor: there
/// the light is the whole cue.)
@MainActor
enum CourtHaptics {
    // Prepared generators, kept: a generator made on the spot (HapticFeedback)
    // starts its engine first, which delays the tap's feel.
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)

    /// Wakes the engine (a finger just touched a card).
    static func prepare() {
        guard GameScoringSettings.haptics else { return }
        light.prepare(); medium.prepare(); heavy.prepare()
    }

    static func play(_ style: HapticFeedback) {
        guard GameScoringSettings.haptics else { return }
        switch style {
        case .light: light.impactOccurred(); light.prepare()
        case .medium: medium.impactOccurred(); medium.prepare()
        case .heavy: heavy.impactOccurred(); heavy.prepare()
        default: style.trigger()
        }
    }
}

/// A stat on the island, dragged onto a player.
enum CourtChip: String, CaseIterable, Identifiable {
    case miss, rebound, block, steal, turnover, foul

    var id: String { rawValue }

    var kind: GameStatAction.Kind {
        switch self {
        case .miss: .miss
        case .rebound: .rebound
        case .block: .block
        case .steal: .steal
        case .turnover: .turnover
        case .foul: .foul
        }
    }

    func label(chinese zh: Bool) -> String {
        switch self {
        case .miss: zh ? "不中" : "MISS"
        case .rebound: zh ? "篮板" : "REB"
        case .block: zh ? "盖帽" : "BLK"
        case .steal: zh ? "抢断" : "STL"
        case .turnover: zh ? "失误" : "TO"
        case .foul: zh ? "犯规" : "FOUL"
        }
    }

    var color: Color {
        switch self {
        case .miss: .red
        case .rebound: .purple
        case .block: .teal
        case .steal: .orange
        case .turnover: .indigo
        case .foul: .pink
        }
    }

    /// The island for a scheme: MISS only in Classic (a tap is a miss otherwise).
    static func island(for scheme: GameScoringScheme) -> [CourtChip] {
        scheme == .classic ? [.miss, .rebound, .block, .steal, .turnover, .foul] : [.rebound, .block, .steal, .turnover, .foul]
    }
}

/// One moment of feedback on a card.
struct CourtFX: Equatable {
    enum Kind: Equatable {
        case bucket(Int)
        case miss
        /// The passer of a basket.
        case assist
        case stat(CourtChip)
        /// Took the ball (a steal).
        case steal
        /// Lost the ball (the turnover of a steal).
        case lost
    }
    let kind: Kind
    let token: Int
    /// Where on the card it happened (0…1 each way) — the miss's ripple.
    var at: UnitPoint = .center
}

/// What a press on a card means. Pure, so it can be tested.
enum CourtGesture {
    enum Outcome: Equatable {
        case bucket(assist: UUID?)
        /// The player lost the ball to `by` (their steal, the player's turnover).
        case steal(by: UUID, team: UUID)
        /// The player lost the ball to a team with no players in the app (a
        /// Game Day opponent's score pad): their turnover, nobody's steal.
        case lost(to: UUID)
        case miss
        case rebound
        case nothing
    }

    /// A press that moves more than this before the hold completes is a drag.
    static let dragThreshold: CGFloat = 10

    static func outcome(scheme: GameScoringScheme, moved: Bool, held: Bool, team: UUID,
                        target: (player: UUID, team: UUID)?, reboundOpen: Bool,
                        pad: UUID? = nil) -> Outcome {
        if moved {
            if let target {
                return target.team == team ? .bucket(assist: target.player) : .steal(by: target.player, team: target.team)
            }
            if let pad, pad != team { return .lost(to: pad) }
            // Let go away from every card: a completed hold is still a basket.
            return scheme == .classic || held ? .bucket(assist: nil) : .nothing
        }
        if held { return .bucket(assist: nil) }
        if reboundOpen { return .rebound }
        return scheme == .classic ? .bucket(assist: nil) : .miss
    }
}

/// THE BOARD'S SHARED STATE, read by both teams' panels, the island and the
/// overlay: where every card is on screen, the drag in progress, the
/// rebound window, each card's latest feedback and a passing message.
@Observable nonisolated final class CourtBoard {
    struct Line: Equatable { var from: CGPoint; var to: CGPoint }

    /// Team → player → the card's frame on screen.
    @ObservationIgnored var rows: [UUID: [UUID: CGRect]] = [:]
    /// A drag from a card (assist or steal), from where it started.
    var line: Line?
    /// The card under a drag (from a card or a chip), and whether it is the
    /// other team's (a steal).
    var target: UUID?
    var targetIsOpponent = false
    /// The opponent's score pad under a drag (a team with no players).
    var padTarget: UUID?
    /// Team → its score pad's frame on screen (teams with no players).
    @ObservationIgnored var pads: [UUID: CGRect] = [:]
    /// The stat being dragged from the island, and where the finger is.
    var chip: CourtChip?
    var chipAt: CGPoint = .zero
    /// "Rebound?" is open (a new token each time it opens).
    var rebound: Int?
    var fx: [UUID: CourtFX] = [:]
    var message: String?
    var messageToken = 0
    @ObservationIgnored private var counter = 0

    private func next() -> Int { counter += 1; return counter }

    func emit(_ kind: CourtFX.Kind, on player: UUID, at point: UnitPoint = .center) {
        fx[player] = CourtFX(kind: kind, token: next(), at: point)
    }
    func openRebound() { rebound = next() }
    func closeRebound() { if rebound != nil { rebound = nil } }
    func say(_ text: String) { message = text; messageToken = next() }

    /// The teams on the court now. Only their cards can be under a finger:
    /// with three or more teams, a team that went to wait left its cards'
    /// frames behind, and a drag onto a teammate was matched to a waiting
    /// player whose card had stood in the same place — "Steal <someone not
    /// playing>" instead of an assist (6 Dec 2026, Luther's recording).
    @ObservationIgnored var onCourt: Set<UUID> = [] {
        didSet {
            if !onCourt.isEmpty {
                rows = rows.filter { onCourt.contains($0.key) }
                pads = pads.filter { onCourt.contains($0.key) }
            }
        }
    }

    /// The score pad under a point on screen (not `excluding`'s own team).
    func pad(at point: CGPoint, excluding team: UUID? = nil) -> UUID? {
        pads.first { $0.key != team && (onCourt.isEmpty || onCourt.contains($0.key)) && $0.value.contains(point) }?.key
    }

    /// The card under a point on screen, and its team (not `excluding`).
    func card(at point: CGPoint, excluding: UUID? = nil) -> (player: UUID, team: UUID)? {
        for (team, frames) in rows where onCourt.isEmpty || onCourt.contains(team) {
            for (player, frame) in frames where player != excluding && frame.insetBy(dx: -4, dy: -4).contains(point) {
                return (player, team)
            }
        }
        return nil
    }
}

// MARK: - Card colours

/// A card in its team's colour: white text on a strong colour, dark text on
/// a pale one; a white team's card is WHITE with a dark edge (not grey); a
/// black team's is near-black with a light edge so it reads on a dark screen.
struct CourtCardStyle {
    let fill: [Color]
    let ink: Color
    let edge: Color?
    /// Behind the photo.
    let glow: Color
    /// The hold ring, drawn just outside the card.
    let ring: Color

    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        let ok = clean.count == 6 && Scanner(string: clean).scanHexInt64(&value)
        let r = ok ? Double((value >> 16) & 0xFF) / 255 : 0.2
        let g = ok ? Double((value >> 8) & 0xFF) / 255 : 0.4
        let b = ok ? Double(value & 0xFF) / 255 : 0.9
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let ink = Color(red: 0.06, green: 0.09, blue: 0.16)
        if luminance > 0.85 {
            fill = [.white, Color(white: 0.975)]
            self.ink = ink
            // A hairline, not an outline: the card sits on a light page.
            edge = ink.opacity(0.16)
            glow = .clear
            ring = ink.opacity(0.7)
        } else if luminance < 0.08 {
            fill = [Color(white: 0.16), Color(white: 0.08)]
            self.ink = .white
            edge = Color.white.opacity(0.22)
            glow = Color.white.opacity(0.14)
            ring = Color(white: 0.85)
        } else {
            let light = Color(red: min(1, r + 0.08), green: min(1, g + 0.08), blue: min(1, b + 0.08))
            let dark = Color(red: r * 0.82, green: g * 0.82, blue: b * 0.82)
            fill = [light, dark]
            self.ink = luminance > 0.6 ? ink : .white
            edge = nil
            glow = Color.white.opacity(luminance > 0.6 ? 0.35 : 0.3)
            ring = luminance > 0.6 ? ink.opacity(0.7) : Color(red: min(1, r + 0.35), green: min(1, g + 0.35), blue: min(1, b + 0.35))
        }
    }
}

// MARK: - The card

struct CourtCard: View {
    enum Highlight { case teammate, opponent, chip }

    let student: Student
    let stats: SessionPlayerStats?
    let shooting: (made: Int, attempts: Int)?
    /// Three-pointers and free throws, shown once taken (13 Dec 2026).
    var threes: ShotTally? = nil
    var freeThrows: ShotTally? = nil
    let style: CourtCardStyle
    /// The photo on the card's leading edge (the left team), else trailing.
    let photoLeading: Bool
    /// A narrow card (an upright iPad): the points over the name.
    let compact: Bool
    let height: CGFloat
    /// The press on this card is building toward a hold.
    let holding: Bool
    /// The hold completed (a basket on release).
    let held: Bool
    let holdDuration: Double
    let highlight: Highlight?
    /// A drag started on this card.
    let lifted: Bool
    /// A finger is on the card (it sinks a little, at once).
    var pressed: Bool = false
    let fx: CourtFX?
    /// What letting go now records ("+2"), shown once the hold is full.
    var armedLabel: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let zh = LocalizationManager.shared.currentLanguage == .chinese
    private let corner: CGFloat = 18

    @State private var ring: CGFloat = 0
    @State private var glow: Double = 0
    @State private var glowColor: Color = .white
    @State private var flash: Double = 0
    @State private var pulse = 0
    @State private var labels: [RisingLabel.Item] = []
    @State private var ripples: [MissRipple.Item] = []

    static let holdRing = Color(red: 0.20, green: 0.78, blue: 0.35)   // system green

    private var photoWidth: CGFloat { compact ? height * 0.9 : height * 1.2 }
    /// A short card (an iPad mini on its side): smaller type so the name, the
    /// second name and the numbers fit inside it.
    private var tight: Bool { !compact && height < 86 }

    var body: some View {
        ZStack {
            // FROSTED GLASS (8 Dec 2026, Luther: "frosted glass that is see
            // through; the team colour sits under the glass and the light
            // comes from under the coloured sheet"): the hold light (in the
            // background, below) → the team's colour as a translucent sheet →
            // a frost with a sheen and a light edge → the words and photo.
            glassSheet
            // THE HOLD AS A TIMER (14 Dec 2026, Luther: "make the green light
            // visually time-able … if I release before it's full it'll be a
            // miss"): green fills the card from the photo's edge across, with
            // a bright front; full = the basket is armed.
            holdFill
            // The photo keeps its natural width (a cut-out's hair or
            // shoulders are not cut at the column's edge): it may run under
            // the words, which stay where the column puts them.
            ZStack(alignment: photoLeading ? .leading : .trailing) {
                Color.clear
                photo
            }
            content
                .padding(photoLeading ? .leading : .trailing, photoWidth)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.12), (style.edge ?? .white.opacity(0.18))],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .overlay {
            ZStack {
                // A miss: a red flash, then ripples from the touch.
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color.red.opacity(0.55 * flash))
                    .allowsHitTesting(false)
                GeometryReader { geo in
                    ForEach(ripples) { item in
                        MissRipple(item: item, reduceMotion: reduceMotion, ink: style.ink)
                            .position(x: item.at.x * geo.size.width, y: item.at.y * geo.size.height)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .allowsHitTesting(false)
            }
        }
        // ARMED: a green frame and "✓ +2" — letting go now is a basket.
        .overlay {
            if held {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Self.holdRing, lineWidth: 4)
                    .allowsHitTesting(false)
            }
        }
        // Over the photo's foot, clear of the name and the numbers.
        .overlay(alignment: photoLeading ? .bottomLeading : .bottomTrailing) {
            if held {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark").font(.system(size: compact ? 11 : 13, weight: .black))
                    Text(armedLabel ?? (zh ? "进球" : "Basket"))
                        .font(.system(size: compact ? 13 : 16, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Self.holdRing))
                .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
                .padding(8)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .allowsHitTesting(false)
                .accessibilityIdentifier("live.card.armed")
            }
        }
        .animation(.spring(duration: 0.18, bounce: 0.35), value: held)
        .frame(height: height)
        // THE HOLD LIGHT (8 Dec 2026, Luther: "a blurred light wrapping the
        // button around, lighting up from under the button — very noticeable
        // so it cannot be missed"): green light under the glass, growing with
        // the hold and blazing once it closes. One colour for every team
        // (system green, "a basket").
        .background {
            let level = reduceMotion ? (holding || held ? 1 : 0) : Double(ring)
            ZStack {
                RoundedRectangle(cornerRadius: corner + 8, style: .continuous)
                    .fill(Self.holdRing)
                    .padding(held ? -16 : -10)
                    .blur(radius: held ? 26 : 20)
                    .opacity((holding || held) ? (held ? 1 : 0.35 + 0.65 * level) : 0)
                RoundedRectangle(cornerRadius: corner + 2, style: .continuous)
                    .fill(Self.holdRing.opacity(0.9))
                    .padding(-4)
                    .blur(radius: 8)
                    .opacity((holding || held) ? (held ? 1 : level) : 0)
            }
            .allowsHitTesting(false)
        }
        // The card under a drag.
        .overlay {
            if let highlight {
                RoundedRectangle(cornerRadius: corner + 4, style: .continuous)
                    .inset(by: -4)
                    .strokeBorder(highlightColor(highlight), lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        // A glow after a basket, an assist, a stat.
        .background {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(glowColor)
                .blur(radius: 18)
                .opacity(glow)
                .padding(-6)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            ZStack {
                ForEach(labels) { item in RisingLabel(item: item, reduceMotion: reduceMotion) }
            }
            .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(style.edge == nil ? 0.10 : 0.06), radius: 6, y: 2)
        .opacity(lifted ? 0.9 : 1)
        .scaleEffect(pressed && !reduceMotion ? 0.975 : 1)
        .animation(.easeOut(duration: pressed ? 0.06 : 0.12), value: pressed)
        // Cubic keyframes end exactly at 1 (springs cut at their duration
        // could leave a card a little larger than its neighbours).
        .keyframeAnimator(initialValue: CGFloat(1), trigger: pulse) { content, scale in
            content.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(1.045, duration: 0.1)
            CubicKeyframe(0.992, duration: 0.11)
            CubicKeyframe(1, duration: 0.12)
        }
        .onChange(of: holding) { _, now in
            if now {
                ring = 0
                withAnimation(.linear(duration: holdDuration)) { ring = 1 }
            } else if !held {
                ring = 0
            }
        }
        .onChange(of: held) { _, now in if !now { ring = 0 } }
        .onChange(of: fx?.token) { _, _ in if let fx { play(fx) } }
    }

    /// The hold filling the card: from the photo's edge across, linear over
    /// the hold time, a bright front while it fills; full and steady once
    /// armed. Nothing while no hold is building.
    private var holdFill: some View {
        GeometryReader { geo in
            let progress: CGFloat = held ? 1 : (holding ? ring : 0)
            Rectangle()
                .fill(Self.holdRing.opacity(held ? 0.62 : 0.42))
                .frame(width: geo.size.width * progress)
                .overlay(alignment: photoLeading ? .trailing : .leading) {
                    if holding && !held && progress > 0.01 {
                        Rectangle().fill(.white.opacity(0.95)).frame(width: 3)
                            .shadow(color: .white.opacity(0.8), radius: 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: photoLeading ? .leading : .trailing)
        }
        .opacity(holding || held ? 1 : 0)
        .allowsHitTesting(false)
    }

    /// The team's colour as a translucent sheet under a frost: a sheen from
    /// the top left, a soft shade at the foot. The light below shows through.
    private var glassSheet: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(LinearGradient(colors: style.fill, startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(holding || held ? 0.72 : 0.86)
            shape.fill(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.06), .clear],
                                      startPoint: .topLeading, endPoint: .center))
            shape.fill(LinearGradient(colors: [.clear, .black.opacity(0.08)], startPoint: .center, endPoint: .bottom))
        }
        .animation(.easeOut(duration: 0.15), value: held)
    }

    private func highlightColor(_ h: Highlight) -> Color {
        switch h {
        case .teammate: style.edge == nil ? .white : .accentColor
        case .opponent: .orange
        case .chip: .accentColor
        }
    }

    // MARK: Photo

    /// The photo stands on the card's own colour — no glow, no panel of its
    /// own (8 Dec 2026, Luther: "one continuous uniform color"). A photo
    /// with its background still in it is cut out on the device; where that
    /// cannot be done (no subject found, the simulator) its inner edge fades
    /// into the card so there is no seam.
    private var photo: some View {
        CourtCardPhoto(student: student, ink: style.ink, size: CGSize(width: photoWidth, height: height),
                       fadeLeading: !photoLeading, natural: true)
    }

    // MARK: Words and numbers

    /// Laid out like a broadcast player card (8 Dec 2026, Luther, with an NBA
    /// card as the model): the name, the second name small under it, then
    /// PTS · REB · AST as big figures with their labels UNDER them, then
    /// STL · BLK (and FG, TO, PF once there are any) smaller. Zeros stay,
    /// dimmed, so every card reads the same way.
    private var content: some View {
        let lines = CourtFigures.lines(stats: stats, shooting: shooting, threes: threes, freeThrows: freeThrows, chinese: zh)
        return ViewThatFits(in: .vertical) {
            card(lines, secondName: true)
            card(lines, secondName: false)
            VStack(alignment: textAlign, spacing: 2) {
                names(secondName: false)
                statRow(lines.main + lines.more, size: smallSize, scales: true)
            }
        }
        .padding(.leading, photoLeading ? 6 : 16)
        .padding(.trailing, photoLeading ? 16 : 6)
        .padding(.vertical, tight ? 6 : 10)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: photoLeading ? .trailing : .leading)
    }

    /// The words sit against the card's inner edge: right-aligned on the
    /// left team's cards (photo on the left), left-aligned on the right
    /// team's — mirrored like the photos (8 Dec 2026, Luther).
    private var textAlign: HorizontalAlignment { photoLeading ? .trailing : .leading }

    /// Big figures: about a fifth of the card's height, as on the model.
    private var bigSize: CGFloat { min(42, max(20, height * 0.21)) }
    private var smallSize: CGFloat { (bigSize * 0.62).rounded() }

    private func card(_ lines: (main: [CourtFigures.Item], more: [CourtFigures.Item]), secondName: Bool) -> some View {
        VStack(alignment: textAlign, spacing: tight ? 2 : max(4, height * 0.035)) {
            names(secondName: secondName)
            statRow(lines.main, size: bigSize, scales: false)
            statRow(lines.more, size: smallSize, scales: true)
        }
    }

    private func names(secondName: Bool) -> some View {
        VStack(alignment: textAlign, spacing: 0) {
            Text(student.primaryDisplayName)
                .font(.system(size: tight ? 16 : min(22, max(16, height * 0.12)), weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            if secondName, let second = student.secondaryNameLine {
                Text(second)
                    .font(.system(size: tight ? 10 : 12, weight: .semibold))
                    .lineLimit(1)
                    .opacity(0.75)
            }
        }
        .foregroundStyle(style.ink)
    }

    /// One row of figures; a row too wide for the card shrinks rather than clips.
    private func statRow(_ items: [CourtFigures.Item], size: CGFloat, scales: Bool) -> some View {
        HStack(alignment: .top, spacing: size * 0.62) {
            ForEach(items, id: \.label) { item in
                VStack(alignment: textAlign, spacing: 0) {
                    Text(item.value)
                        .font(.system(size: size, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .accessibilityIdentifier(item.label == "PTS" || item.label == "得分" ? "live.points" : "")
                    Text(item.label)
                        .font(.system(size: max(8, size * 0.3), weight: .heavy))
                        .tracking(0.6)
                        .opacity(0.7)
                }
                .foregroundStyle(item.warn.map { $0 == .out ? Color.red : Color.orange } ?? style.ink)
                .opacity(item.value == "0" ? 0.45 : 1)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(scales ? 0.6 : 0.8)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: photoLeading ? .trailing : .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Feedback

    private func play(_ fx: CourtFX) {
        switch fx.kind {
        case .bucket(let n):
            pulse += 1
            glowing(style.ring)
            labels.append(.init(text: "+\(n)", color: style.ink == .white ? .white : style.ink))
        case .miss:
            flash = 1
            withAnimation(.easeOut(duration: 0.4)) { flash = 0 }
            ripples.append(.init(at: fx.at))
        case .assist:
            glowing(style.ring)
        case .stat(let chip):
            glowing(chip.color)
            labels.append(.init(text: chip == .foul ? "FOUL \(stats?.fouls ?? 0)" : "+\(chip.label(chinese: false))", color: chip.color))
        case .steal:
            glowing(.orange)
            labels.append(.init(text: "+STL", color: .orange))
        case .lost:
            labels.append(.init(text: "TO", color: .indigo))
        }
        // Each mark leaves once its animation has run.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if !labels.isEmpty { labels.removeFirst() }
            if !ripples.isEmpty && fx.kind == .miss { ripples.removeFirst() }
        }
    }

    private func glowing(_ color: Color) {
        glowColor = color
        glow = 0.95
        withAnimation(.easeOut(duration: 0.55)) { glow = 0 }
    }
}

/// The card's non-zero numbers, as figures with labels: FG first in a game
/// that counts misses; PF orange from four, red at five (out).
enum CourtFigures {
    enum Warn { case trouble, out }
    struct Item { let value: String; let label: String; var warn: Warn? = nil }

    /// The card's two rows: PTS · REB · AST always (big), then STL · BLK
    /// always and FG, TO, PF once there are any (small).
    static func lines(stats: SessionPlayerStats?, shooting: (made: Int, attempts: Int)?,
                      threes: ShotTally? = nil, freeThrows: ShotTally? = nil, chinese zh: Bool)
        -> (main: [Item], more: [Item]) {
        let s = stats
        let main = [Item(value: "\(s?.points ?? 0)", label: zh ? "得分" : "PTS"),
                    Item(value: "\(s?.rebounds ?? 0)", label: zh ? "篮板" : "REB"),
                    Item(value: "\(s?.assists ?? 0)", label: zh ? "助攻" : "AST")]
        var more = [Item(value: "\(s?.steals ?? 0)", label: zh ? "抢断" : "STL"),
                    Item(value: "\(s?.blocks ?? 0)", label: zh ? "盖帽" : "BLK")]
        let rest = items(stats: stats, shooting: shooting, threes: threes, freeThrows: freeThrows, chinese: zh)
        let extra: Set<String> = zh ? ["投篮", "三分", "罚球", "失误", "犯规"] : ["FG", "3PT", "FT", "TO", "PF"]
        more += rest.filter { extra.contains($0.label) }
        return (main, more)
    }

    static func items(stats: SessionPlayerStats?, shooting: (made: Int, attempts: Int)?,
                      threes: ShotTally? = nil, freeThrows: ShotTally? = nil, chinese zh: Bool) -> [Item] {
        var out: [Item] = []
        if let s = shooting, s.attempts > 0 { out.append(Item(value: "\(s.made)/\(s.attempts)", label: zh ? "投篮" : "FG")) }
        if let t = threes, t.attempts > 0 { out.append(Item(value: t.text, label: zh ? "三分" : "3PT")) }
        if let f = freeThrows, f.attempts > 0 { out.append(Item(value: f.text, label: zh ? "罚球" : "FT")) }
        guard let stats else { return out }
        func add(_ n: Int, _ en: String, _ cn: String) { if n > 0 { out.append(Item(value: "\(n)", label: zh ? cn : en)) } }
        add(stats.rebounds, "REB", "篮板")
        add(stats.assists, "AST", "助攻")
        add(stats.steals, "STL", "抢断")
        add(stats.blocks, "BLK", "盖帽")
        add(stats.turnovers, "TO", "失误")
        if stats.fouls > 0 {
            let warn: Warn? = stats.fouls >= GameScoringSettings.foulOut ? .out : (stats.fouls >= GameScoringSettings.foulOut - 1 ? .trouble : nil)
            out.append(Item(value: "\(stats.fouls)", label: zh ? "犯规" : "PF", warn: warn))
        }
        return out
    }
}

/// "+2", "+REB", "FOUL 3" rising from the top of a card and fading.
private struct RisingLabel: View {
    struct Item: Identifiable { let id = UUID(); let text: String; let color: Color }
    let item: Item
    let reduceMotion: Bool
    @State private var up = false
    @State private var gone = false

    var body: some View {
        Text(item.text)
            .font(.system(size: 30, weight: .heavy, design: .rounded))
            .foregroundStyle(item.color)
            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            .offset(y: reduceMotion ? -30 : (up ? -54 : -14))
            .opacity(gone ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.6)) { up = true }
                withAnimation(.easeIn(duration: 0.3).delay(0.3)) { gone = true }
            }
    }
}

/// Two red rings spreading from where the finger touched, and a ✕.
private struct MissRipple: View {
    struct Item: Identifiable { let id = UUID(); let at: UnitPoint }
    let item: Item
    let reduceMotion: Bool
    let ink: Color
    @State private var go = false

    var body: some View {
        ZStack {
            if !reduceMotion {
                Circle().stroke(Color.red, lineWidth: 5)
                    .frame(width: 190, height: 190)
                    .scaleEffect(go ? 1 : 0.02).opacity(go ? 0 : 0.9)
                Circle().stroke(Color.red.opacity(0.7), lineWidth: 4)
                    .frame(width: 150, height: 150)
                    .scaleEffect(go ? 1 : 0.02).opacity(go ? 0 : 0.8)
                    .animation(.easeOut(duration: 0.46).delay(0.1), value: go)
            }
            Image(systemName: "xmark")
                .font(.system(size: 30, weight: .black))
                .foregroundStyle(ink == .white ? .white : .red)
                .opacity(go ? 0 : 0.95)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.38)) { go = true } }
    }
}

/// The player's photo, framed the same way on every card (6 Dec 2026,
/// Luther: faces came out at every size — tight crops beside small cut-outs
/// floating in white): the face at about 40 % of the photo's height, centred,
/// eyes a little above the middle (Vision, on a device); a cut-out without a
/// face found, its head and shoulders (the drawn figure's top); an opaque photo
/// without one fills the space from the top. No photo: their initials.
struct CourtCardPhoto: View {
    let student: Student
    let ink: Color
    let size: CGSize
    /// Which edge faces the card's words (an opaque photo fades there).
    var fadeLeading = false
    /// An opaque photo fades at its foot instead (the recap's roster tiles).
    var fadesBottom = false
    /// A cut-out takes its own width (up to 1.8 × the area's): wide hair or
    /// shoulders are not cut at the area's edge (8 Dec 2026, Luther).
    var natural = false
    @State private var image: UIImage?
    @State private var opaque = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: shownWidth(image), height: size.height, alignment: .top)
                    .clipped()
                    .mask {
                        if opaque {
                            LinearGradient(stops: [.init(color: .black, location: 0),
                                                   .init(color: .black, location: 0.62),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: fadesBottom ? .top : (fadeLeading ? .trailing : .leading),
                                           endPoint: fadesBottom ? .bottom : (fadeLeading ? .leading : .trailing))
                        } else {
                            Rectangle()
                        }
                    }
            } else {
                Text(student.initials)
                    .font(.system(size: size.height * 0.34, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink.opacity(0.55))
                    .frame(width: size.width, height: size.height)
            }
        }
        .task(id: "\(student.id)-\(aspectKey)") { await load() }
        .onChange(of: student.thumbnailImageData) { _, _ in
            ImageCacheManager.shared.clearImage(for: cacheId)
            image = nil
            Task { await load() }
        }
    }

    private func shownWidth(_ image: UIImage) -> CGFloat {
        guard natural, !opaque, image.size.height > 0 else { return size.width }
        let w = size.height * image.size.width / image.size.height
        return min(max(size.width, w), size.width * 1.8)
    }

    /// Framing depends on the photo area's shape (narrow and wide cards).
    private var aspect: Double { size.height > 0 ? Double(size.width / size.height) : 1 }
    private var aspectKey: Int { Int((aspect * 10).rounded()) }
    private var cacheId: String {
        "court.cut.\(aspectKey)\(student.usesDrawnFace(.appPhotos) ? ".face" : "")." + ImageCacheManager.studentImageId(student.id)
    }

    private func load() async {
        if let cached = ImageCacheManager.shared.image(for: cacheId) {
            image = cached
            opaque = !Self.hasAlpha(cached)
            return
        }
        if let thumb = student.thumbnailData(for: .appPhotos), image == nil, let first = UIImage(data: thumb) {
            image = first
            opaque = !ProfilePhotoEncoding.isTransparent(data: thumb)
        }
        guard let data = student.photoData(for: .appPhotos) ?? student.thumbnailImageData else { return }
        let aspect = self.aspect
        let framed = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard var decoded = decodedProfileImage(data) else { return nil }
            // A photo with its background: cut the athlete out (Vision, on
            // the device; nothing leaves it). Kept only in memory.
            if let cg = decoded.cgImage, !ProfilePhotoEncoding.isTransparent(cg),
               let cut = ProfileBackgroundRemoval.cutOut(cg),
               let clear = ProfileBackgroundRemoval.transparent(cut) {
                decoded = UIImage(cgImage: clear)
            }
            return CourtPortrait.framed(decoded, aspect: aspect) ?? decoded
        }.value
        if let framed {
            image = framed
            opaque = !Self.hasAlpha(framed)
            ImageCacheManager.shared.cacheInMemory(framed, for: cacheId)
        }
    }

    private static func hasAlpha(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        return ProfilePhotoEncoding.isTransparent(cg)
    }
}

/// Crops a portrait to the card's photo area (pure apart from Vision).
nonisolated enum CourtPortrait {
    /// The face's height as a share of the photo area's height.
    /// 0.28: head AND both shoulders in the frame, as on a broadcast player
    /// card (8 Dec 2026, Luther: the shoulders were cut off at 0.42).
    static let faceShare = 0.28
    /// Where the face's middle sits, from the top.
    static let faceY = 0.36
    /// A cut-out's face is never bigger than this share of the height…
    static let maxFaceShare = 0.42
    /// …nor smaller (a full-body picture is cut at the chest).
    static let minFaceShare = 0.2
    /// Air over the hair, as a share of the figure's height.
    static let headroom = 0.03

    /// `face` (normalised, top-left) stands in for the face Vision finds on
    /// a device — the simulator finds none, so tests pass one.
    static func framed(_ image: UIImage, aspect: Double, face faceOverride: CGRect? = nil) -> UIImage? {
        guard let cg = image.cgImage, aspect > 0 else { return nil }
        let w = Double(cg.width), h = Double(cg.height)
        var crop: CGRect?
        let face: CGRect? = faceOverride ?? FaceIndex.athleteFace(in: cg)?.rect
        if ProfilePhotoEncoding.isTransparent(cg), let body = alphaBounds(cg) {
            // A CUT-OUT is framed by the figure itself: from a little air over
            // the hair down to where the figure ends, so it fills the card's
            // height. A profile photo ends at the shoulders — framing by the
            // face alone (the device finds one, the simulator does not) left
            // the lower half of the card empty and the child small (8 Dec
            // 2026, Luther: "the photos are strangely small" on his iPad).
            // 13 Dec 2026 (Luther, with a broadcast player card as the model):
            // the figure STARTS AT THE FOOT and its head ends a few pixels
            // under the top — a little air (3 %), never empty space under the
            // shoulders. The face cap only shortens a full-body picture (cut
            // at the chest); it never stretches the frame below the figure.
            let top = body.minY - body.height * headroom
            let figure = body.maxY - top
            var outH = figure
            if let face {
                outH = min(outH, face.height * h / minFaceShare)
            } else {
                outH = min(outH, body.width * 1.3)
            }
            outH = min(outH, figure)
            let midX = face.map { $0.midX * w } ?? body.midX
            let outW = outH * aspect
            crop = CGRect(x: midX - outW / 2, y: top, width: outW, height: outH)
        } else if let r = face {
            let fh = r.height * h
            let outH = fh / faceShare
            let outW = outH * aspect
            crop = CGRect(x: r.midX * w - outW / 2, y: r.midY * h - outH * faceY, width: outW, height: outH)
        }
        // A cut-out keeps its whole width — hair, shoulders — within 1.8 ×
        // the area's shape; the card shows it at its natural width.
        if var r = crop, ProfilePhotoEncoding.isTransparent(cg), let body = alphaBounds(cg) {
            let pad = body.width * 0.03
            let left = min(r.minX, body.minX - pad), right = max(r.maxX, body.maxX + pad)
            let widest = r.height * aspect * 1.8
            let width = min(right - left, widest)
            let mid = (left + right) / 2
            r.origin.x = width < right - left ? r.midX - width / 2 : mid - width / 2
            r.size.width = width
            crop = r
        }
        guard var rect = crop, rect.width > 4, rect.height > 4 else { return nil }
        // An opaque photo stays inside its own pixels (no empty margins).
        if !ProfilePhotoEncoding.isTransparent(cg) {
            if rect.width > w || rect.height > h {
                let k = min(w / rect.width, h / rect.height)
                rect = CGRect(x: rect.midX - rect.width * k / 2, y: rect.midY - rect.height * k / 2,
                              width: rect.width * k, height: rect.height * k)
            }
            rect.origin.x = min(max(0, rect.minX), w - rect.width)
            rect.origin.y = min(max(0, rect.minY), h - rect.height)
        }
        let scale = min(1, 700 / rect.width)
        let out = CGSize(width: rect.width * scale, height: rect.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let drawn = CGRect(x: -rect.minX * scale, y: -rect.minY * scale, width: w * scale, height: h * scale)
        let cutOut = ProfilePhotoEncoding.isTransparent(cg)
        return UIGraphicsImageRenderer(size: out, format: format).image { context in
            image.draw(in: drawn)
            if cutOut { softenEdges(of: drawn, in: CGRect(origin: .zero, size: out), context: context.cgContext) }
        }
    }

    /// A cut-out keeps the straight edge of the photo it came from — the
    /// profile camera saves a square, so a wide pair of shoulders ends in a
    /// vertical line. Where such an edge falls inside the frame, the picture
    /// melts away over a short eased ramp instead (8 Dec 2026, Luther: "soften
    /// the edge, elegantly"). Edges outside the frame are left alone.
    static func softenEdges(of drawn: CGRect, in frame: CGRect, context ctx: CGContext) {
        let side = frame.width * fadeShare
        let foot = frame.height * fadeShare * 0.8
        // Eased: most of the fade happens near the edge, none of it abrupt.
        let stops: [CGFloat] = stride(from: 0, through: 1, by: 0.125).map { CGFloat($0) }
        let alphas = stops.map { t -> CGFloat in let e = 1 - t; return e * e * (3 - 2 * e) }
        var components: [CGFloat] = []
        for a in alphas { components += [0, 0, 0, a] }
        guard let gradient = CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        colorComponents: components, locations: stops, count: stops.count) else { return }
        ctx.saveGState()
        ctx.setBlendMode(.destinationOut)
        func erase(from a: CGPoint, to b: CGPoint, clip: CGRect) {
            ctx.saveGState()
            ctx.clip(to: clip)
            ctx.drawLinearGradient(gradient, start: a, end: b, options: [])
            ctx.restoreGState()
        }
        if drawn.minX > frame.minX + 0.5 {
            erase(from: CGPoint(x: drawn.minX, y: 0), to: CGPoint(x: drawn.minX + side, y: 0),
                  clip: CGRect(x: drawn.minX, y: frame.minY, width: side, height: frame.height))
        }
        if drawn.maxX < frame.maxX - 0.5 {
            erase(from: CGPoint(x: drawn.maxX, y: 0), to: CGPoint(x: drawn.maxX - side, y: 0),
                  clip: CGRect(x: drawn.maxX - side, y: frame.minY, width: side, height: frame.height))
        }
        if drawn.maxY < frame.maxY - 0.5 {
            erase(from: CGPoint(x: 0, y: drawn.maxY), to: CGPoint(x: 0, y: drawn.maxY - foot),
                  clip: CGRect(x: frame.minX, y: drawn.maxY - foot, width: frame.width, height: foot))
        }
        ctx.restoreGState()
    }

    /// How far the softening reaches into the picture, as a share of its width.
    static let fadeShare: CGFloat = 0.14

    /// The drawn figure's bounds in a cut-out, in pixels (top-left origin).
    static func alphaBounds(_ image: CGImage) -> CGRect? {
        let w = image.width, h = image.height
        let side = 256
        let sw = max(1, w * side / max(w, h)), sh = max(1, h * side / max(w, h))
        var alpha = [UInt8](repeating: 0, count: sw * sh)
        guard let ctx = CGContext(data: &alpha, width: sw, height: sh, bitsPerComponent: 8, bytesPerRow: sw,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        var minX = sw, minY = sh, maxX = -1, maxY = -1
        for y in 0..<sh { for x in 0..<sw where alpha[y * sw + x] > 40 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= minX, maxY >= minY else { return nil }
        let k = Double(w) / Double(sw)
        return CGRect(x: Double(minX) * k, y: Double(minY) * k,
                      width: Double(maxX - minX + 1) * k, height: Double(maxY - minY + 1) * k)
    }
}

// MARK: - The island

/// REB · BLK · TO · FOUL (MISS in Classic) between the teams, each dragged
/// onto any player; a tap says so.
struct CourtStatIsland: View {
    let board: CourtBoard
    let chips: [CourtChip]
    let compact: Bool
    let onDrop: (CourtChip, UUID, UUID) -> Void
    private let zh = LocalizationManager.shared.currentLanguage == .chinese

    var body: some View {
        VStack(spacing: compact ? 6 : 4) {
            ForEach(chips) { chip in chipView(chip) }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [Color.primary.opacity(0.08), Color.primary.opacity(0.035)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.island")
    }

    private func chipView(_ chip: CourtChip) -> some View {
        let dragging = board.chip == chip
        return VStack(spacing: 6) {
            ZStack {
                Circle().fill(chip.color.opacity(0.17))
                Circle().strokeBorder(chip.color.opacity(0.4), lineWidth: 1)
                CourtChipIcon(chip: chip).frame(width: 24, height: 24)
            }
            .frame(width: compact ? 46 : 50, height: compact ? 46 : 50)
            Text(chip.label(chinese: zh))
                .font(.system(size: 10, weight: .heavy))
                .tracking(1)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .opacity(dragging ? 0.35 : 1)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    let moved = hypot(value.translation.width, value.translation.height)
                    guard moved > 8 || board.chip == chip else { return }
                    if board.chip != chip { board.chip = chip }
                    board.chipAt = value.location
                    let hit = board.card(at: value.location)
                    if board.target != hit?.player { board.target = hit?.player; board.targetIsOpponent = false }
                }
                .onEnded { value in
                    let wasDragging = board.chip == chip
                    let hit = board.card(at: value.location)
                    board.chip = nil
                    board.target = nil
                    if wasDragging, let hit {
                        onDrop(chip, hit.player, hit.team)
                    } else if !wasDragging {
                        board.say(zh ? "把「\(chip.label(chinese: true))」拖到球员身上" : "Drag \(chip.label(chinese: false)) onto a player")
                    }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chip.label(chinese: zh))
        .accessibilityHint(zh ? "拖到球员身上" : "Drag onto a player")
        .accessibilityIdentifier("live.chip.\(chip.rawValue)")
    }
}

/// A chip's icon (FOUL is a drawn whistle — there is no SF Symbol for one).
struct CourtChipIcon: View {
    let chip: CourtChip

    var body: some View {
        switch chip {
        case .foul: WhistleGlyph().stroke(chip.color, style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
        case .miss: Image(systemName: "xmark").font(.system(size: 18, weight: .heavy)).foregroundStyle(chip.color)
        case .rebound: Image(systemName: "arrow.down.to.line").font(.system(size: 18, weight: .heavy)).foregroundStyle(chip.color)
        case .block: Image(systemName: "hand.raised.slash.fill").font(.system(size: 18, weight: .heavy)).foregroundStyle(chip.color)
        case .steal: Image(systemName: "hand.raised.fill").font(.system(size: 18, weight: .heavy)).foregroundStyle(chip.color)
        case .turnover: Image(systemName: "arrow.uturn.left").font(.system(size: 18, weight: .heavy)).foregroundStyle(chip.color)
        }
    }
}

/// A referee's whistle, drawn in a 24-unit box.
struct WhistleGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        // Mouthpiece and the top of the chamber.
        path.move(to: p(2.5, 9.5))
        path.addLine(to: p(12.5, 9.5))
        path.addLine(to: p(15, 7))
        path.addLine(to: p(18.5, 7))
        path.addQuadCurve(to: p(21.5, 10), control: p(21.5, 7))
        path.addLine(to: p(21.5, 10.5))
        // The chamber.
        path.addEllipse(in: CGRect(origin: p(6.5, 9), size: CGSize(width: 11 * s, height: 11 * s)))
        // The pea.
        path.addEllipse(in: CGRect(origin: p(11, 13.5), size: CGSize(width: 2 * s, height: 2 * s)))
        return path
    }
}

// MARK: - The drag, drawn over both teams

/// The line of a drag from a card (red to a teammate, orange onto an
/// opponent) and the chip riding under the finger.
struct CourtDragOverlay: View {
    let board: CourtBoard

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            ZStack {
                if let line = board.line {
                    let from = CGPoint(x: line.from.x - origin.x, y: line.from.y - origin.y)
                    let to = CGPoint(x: line.to.x - origin.x, y: line.to.y - origin.y)
                    let color: Color = board.target != nil && board.targetIsOpponent ? .orange : .red
                    Path { path in
                        path.move(to: from)
                        path.addLine(to: LiveTeamPanel.moved(to, toward: from, by: 9))
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    LiveTeamPanel.arrowHead(at: to, from: from).fill(color)
                }
                if let chip = board.chip {
                    ZStack {
                        Circle().fill(.thickMaterial)
                        Circle().strokeBorder(chip.color.opacity(0.6), lineWidth: 2)
                        CourtChipIcon(chip: chip).frame(width: 30, height: 30)
                    }
                    .frame(width: 66, height: 66)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                    .position(x: board.chipAt.x - origin.x, y: board.chipAt.y - origin.y)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - The line under the board: "Rebound?", a message, the hint

struct CourtFooterLine: View {
    static let height: CGFloat = 44
    let board: CourtBoard
    let scheme: GameScoringScheme
    let showsHint: Bool
    private let zh = LocalizationManager.shared.currentLanguage == .chinese
    @State private var drain: CGFloat = 1

    var body: some View {
        Group {
            if let token = board.rebound {
                rebound
                    .id(token)
                    .onAppear {
                        drain = 1
                        withAnimation(.linear(duration: GameScoringSettings.reboundSeconds)) { drain = 0 }
                    }
            } else if let message = board.message {
                line(Text(message).foregroundStyle(.primary))
            } else if showsHint {
                hintLine
            } else {
                Color.clear
            }
        }
        // ONE height whatever it holds — the rebound stripe, a message, the
        // hint or nothing (6 Dec 2026, Luther: the stripe coming and going
        // squeezed the cards and let them go again).
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .animation(.snappy(duration: 0.2), value: board.rebound)
        .task(id: board.messageToken) {
            guard board.message != nil else { return }
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled { board.message = nil }
        }
    }

    private var rebound: some View {
        HStack(spacing: 12) {
            Text(zh ? "篮板？" : "REBOUND?").font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(.white)
            Text(zh ? "点抢到篮板的人（两队都可以）" : "tap whoever got it, either team")
                .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.18))
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: geo.size.width * drain) }
            }
            .frame(width: 110, height: 4)
            Text(zh ? "点空白处 = 没人抢到" : "empty space = nobody")
                .font(.footnote).foregroundStyle(.white.opacity(0.75))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 34)
        .background(Capsule().fill(Color.purple.opacity(0.85)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live.rebound")
    }

    /// The gestures as phrases that never break in the middle: all on one
    /// line when they fit, else the gestures on one and the clock on the next.
    private var hintParts: [Text] {
        switch scheme {
        case .tapMiss:
            return [Text(zh ? "点击" : "Tap").bold() + Text(zh ? " = 不中，再点篮板" : " = miss, then tap the rebounder"),
                    Text(zh ? "按住" : "Hold").bold() + Text(zh ? " = 进球" : " = basket"),
                    Text(zh ? "拖到队友" : "Drag to a teammate").bold() + Text(zh ? " = 助攻" : " = assist"),
                    Text(zh ? "拖到对手" : "to an opponent").bold() + Text(zh ? " = 抢断" : " = steal"),
                    Text(zh ? "点时钟" : "Tap the clock").bold() + Text(zh ? " = 开始 / 暂停" : " to play / pause")]
        case .classic:
            return [Text(zh ? "点击" : "Tap").bold() + Text(zh ? " = 进球" : " = basket"),
                    Text(zh ? "不中" : "MISS").bold() + Text(zh ? " 拖到投篮的人，再点篮板" : " onto the shooter, then tap the rebounder"),
                    Text(zh ? "拖到队友" : "Drag to a teammate").bold() + Text(zh ? " = 助攻" : " = assist"),
                    Text(zh ? "拖到对手" : "to an opponent").bold() + Text(zh ? " = 抢断" : " = steal")]
        }
    }

    private var hint: some View {
        let parts = hintParts
        func row(_ items: ArraySlice<Text>) -> some View {
            HStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, part in
                    if i > 0 { Text("·").foregroundStyle(.secondary) }
                    part.fixedSize()
                }
            }
        }
        // All on one line, else two, else three — each phrase whole; the last
        // resort wraps as text (never wider than the screen).
        let two = parts.count > 2 ? 2 : parts.count
        return ViewThatFits(in: .horizontal) {
            row(parts[...])
            VStack(spacing: 2) { row(parts[..<two]); row(parts[two...]) }
            VStack(spacing: 2) {
                row(parts[..<min(2, parts.count)])
                row(parts[min(2, parts.count)..<min(4, parts.count)])
                if parts.count > 4 { row(parts[4...]) }
            }
            parts.dropFirst().reduce(parts.first ?? Text("")) { $0 + Text("  ·  ") + $1 }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private var hintLine: some View {
        hint
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("live.hint")
    }

    private func line(_ text: Text) -> some View {
        text
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
            .accessibilityIdentifier("live.hint")
    }
}

// MARK: - The clock is the play / pause button

struct CourtClock: View {
    let text: String
    let tint: Color
    let running: Bool
    let started: Bool
    /// The quarter, when the game is played in quarters ("Q2", "Q2 · to 60").
    var period: String? = nil
    /// Between quarters (14 Dec 2026): the quarter a tap starts ("Q3") — the
    /// caption reads START Q3.
    var startsQuarter: String? = nil
    /// The quarter badge is a menu: a line saying how the quarter ends, then
    /// End Q2 now (when the coach may end it) and Stats by quarter.
    var periodNote: String? = nil
    var onEndQuarter: (() -> Void)? = nil
    var endQuarterTitle: String? = nil
    var onQuarterStats: (() -> Void)? = nil
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let zh = LocalizationManager.shared.currentLanguage == .chinese
    @State private var bump = 0
    @State private var livePulse = false

    var body: some View {
        Button {
            bump += 1
            action()
        } label: {
            VStack(spacing: 4) {
                Text(digits)
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(running ? digitTint : Color.primary.opacity(0.55))
                    .contentTransition(.numericText())
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: bump) { content, s in
                        content.scaleEffect(reduceMotion ? 1 : s)
                    } keyframes: { _ in
                        SpringKeyframe(1.08, duration: 0.12)
                        SpringKeyframe(1, duration: 0.2)
                    }
                HStack(spacing: 6) {
                    if running {
                        Circle().fill(Color.green).frame(width: 7, height: 7)
                            .shadow(color: .green, radius: 4)
                            .opacity(livePulse ? 0.35 : 1)
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .heavy))
                    }
                    Text(caption).font(.system(size: 10.5, weight: .heavy)).tracking(1.2).lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(running ? Color.green : Color.orange)
            }
            // One width whatever it says ("OT 00:11", "PAUSED · TAP TO
            // PLAY"), so the scores either side never move.
            .frame(width: 236)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(running ? 0.04 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(running ? Color.clear : Color.orange.opacity(0.45), lineWidth: 1))
            .overlay(alignment: .topLeading) {
                if overtime {
                    Text(zh ? "加时" : "OT")
                        .font(.system(size: 11, weight: .black)).tracking(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange))
                        .offset(x: 10, y: -8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
        // The clock's own name — on the button, so the badge over it keeps
        // its own (it was announced, and found, as the clock).
        .accessibilityLabel(spokenLabel)
        .accessibilityHint(spokenHint)
        .accessibilityIdentifier("live.clock")
        // The quarter badge sits OVER the clock, a menu of its own (a menu
        // inside the clock's button would start the clock instead).
        .overlay(alignment: .topTrailing) {
            if let period {
                Menu {
                    if let periodNote { Text(periodNote) }
                    if let onEndQuarter, let endQuarterTitle {
                        Button(action: onEndQuarter) { Label(endQuarterTitle, systemImage: "forward.end.fill") }
                            .accessibilityIdentifier("live.period.end")
                    }
                    if let onQuarterStats {
                        Button(action: onQuarterStats) {
                            Label(zh ? "分节数据" : "Stats by quarter", systemImage: "square.grid.3x2")
                        }
                        .accessibilityIdentifier("live.period.stats")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(period)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .black))
                    }
                    .font(.system(size: 12, weight: .black)).tracking(0.6)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.accentColor))
                    .contentShape(Capsule())
                }
                .offset(x: -10, y: -11)
                .accessibilityLabel(period)
                .accessibilityIdentifier("live.period")
            }
        }
        .onChange(of: running, initial: true) { _, now in
            livePulse = false
            guard now, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { livePulse = true }
        }
    }

    // Plain String properties: built inline in `body` these concatenations
    // took the type checker ~9.7 s (audit, build health).
    private var spokenLabel: String {
        let state: String = running ? (zh ? "，进行中" : ", running") : (zh ? "，已暂停" : ", paused")
        let lead: String = zh ? "比赛时钟 " : "Game clock "
        return lead + text + state
    }
    private var spokenHint: String {
        if running { return zh ? "点击暂停" : "Tap to pause" }
        return zh ? "点击开始" : "Tap to start"
    }

    /// Overtime is a badge, not a prefix — and never red: one warm colour
    /// (orange) says "look here", not three.
    private var overtime: Bool { text.hasPrefix("OT ") }
    private var digits: String { overtime ? String(text.dropFirst(3)) : text }
    private var digitTint: Color { tint == .red ? .primary : tint }

    private var caption: String {
        if running { return zh ? "进行中 · 点击暂停" : "LIVE · TAP TO PAUSE" }
        if let startsQuarter { return zh ? "点击开始\(startsQuarter)" : "TAP TO START \(startsQuarter)" }
        if !started { return zh ? "点击开始" : "TAP TO START" }
        return zh ? "已暂停 · 点击继续" : "PAUSED · TAP TO PLAY"
    }
}

// MARK: - Touches on a card

/// One finger on a card, as UIKit sees it: where (WINDOW space — the same as
/// SwiftUI's .global) and in which phase.
struct CourtTouch {
    enum Phase { case began, moved, ended, cancelled }
    let phase: Phase
    let location: CGPoint
}

/// A card's touch input. SwiftUI's DragGesture(minimumDistance: 0) reported
/// a finger held still on iPadOS about 0.75 s late (found 6 Dec 2026 with a
/// log: the first update arrived just before the release), so a hold never
/// showed its ring and came out as a miss. A UIKit view sees the touch the
/// moment it lands; it keeps the finger when it slides off the card (a drag
/// onto another player). Mouse and trackpad clicks on the Mac arrive as
/// touches too.
struct CourtTouchLayer: UIViewRepresentable {
    var onTouch: (CourtTouch) -> Void

    func makeUIView(context: Context) -> CourtTouchView {
        let view = CourtTouchView()
        view.onTouch = onTouch
        return view
    }

    func updateUIView(_ view: CourtTouchView, context: Context) {
        view.onTouch = onTouch
    }
}

final class CourtTouchView: UIView {
    var onTouch: ((CourtTouch) -> Void)?
    private var tracked: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func send(_ phase: CourtTouch.Phase, _ touch: UITouch) {
        onTouch?(CourtTouch(phase: phase, location: touch.location(in: nil)))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracked == nil, let touch = touches.first else { return }
        tracked = touch
        send(.began, touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = tracked, touches.contains(touch) else { return }
        send(.moved, touch)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = tracked, touches.contains(touch) else { return }
        tracked = nil
        send(.ended, touch)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = tracked, touches.contains(touch) else { return }
        tracked = nil
        send(.cancelled, touch)
    }
}
