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
enum CourtHaptics {
    static func play(_ style: HapticFeedback) {
        guard GameScoringSettings.haptics else { return }
        style.trigger()
    }
}

/// A stat on the island, dragged onto a player.
enum CourtChip: String, CaseIterable, Identifiable {
    case miss, rebound, block, turnover, foul

    var id: String { rawValue }

    var kind: GameStatAction.Kind {
        switch self {
        case .miss: .miss
        case .rebound: .rebound
        case .block: .block
        case .turnover: .turnover
        case .foul: .foul
        }
    }

    func label(chinese zh: Bool) -> String {
        switch self {
        case .miss: zh ? "不中" : "MISS"
        case .rebound: zh ? "篮板" : "REB"
        case .block: zh ? "盖帽" : "BLK"
        case .turnover: zh ? "失误" : "TO"
        case .foul: zh ? "犯规" : "FOUL"
        }
    }

    var color: Color {
        switch self {
        case .miss: .red
        case .rebound: .purple
        case .block: .teal
        case .turnover: .indigo
        case .foul: .pink
        }
    }

    /// The island for a scheme: MISS only in Classic (a tap is a miss otherwise).
    static func island(for scheme: GameScoringScheme) -> [CourtChip] {
        scheme == .classic ? [.miss, .rebound, .block, .turnover, .foul] : [.rebound, .block, .turnover, .foul]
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
        case miss
        case rebound
        case nothing
    }

    /// A press that moves more than this before the hold completes is a drag.
    static let dragThreshold: CGFloat = 10

    static func outcome(scheme: GameScoringScheme, moved: Bool, held: Bool, team: UUID,
                        target: (player: UUID, team: UUID)?, reboundOpen: Bool) -> Outcome {
        if moved {
            if let target {
                return target.team == team ? .bucket(assist: target.player) : .steal(by: target.player, team: target.team)
            }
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
@Observable final class CourtBoard {
    struct Line: Equatable { var from: CGPoint; var to: CGPoint }

    /// Team → player → the card's frame on screen.
    @ObservationIgnored var rows: [UUID: [UUID: CGRect]] = [:]
    /// A drag from a card (assist or steal), from where it started.
    var line: Line?
    /// The card under a drag (from a card or a chip), and whether it is the
    /// other team's (a steal).
    var target: UUID?
    var targetIsOpponent = false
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

    /// The card under a point on screen, and its team (not `excluding`).
    func card(at point: CGPoint, excluding: UUID? = nil) -> (player: UUID, team: UUID)? {
        for (team, frames) in rows {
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
            fill = [.white, Color(white: 0.97)]
            self.ink = ink
            edge = ink.opacity(0.85)
            glow = Color(red: 0.15, green: 0.25, blue: 0.55).opacity(0.14)
            ring = .white
        } else if luminance < 0.08 {
            fill = [Color(white: 0.16), Color(white: 0.08)]
            self.ink = .white
            edge = Color.white.opacity(0.35)
            glow = Color.white.opacity(0.18)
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
    let fx: CourtFX?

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

    private var photoWidth: CGFloat { compact ? height * 0.8 : height * 1.15 }
    /// A short card (an iPad mini on its side): smaller type so the name, the
    /// second name and the numbers fit inside it.
    private var tight: Bool { !compact && height < 86 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: style.fill, startPoint: .topLeading, endPoint: .bottomTrailing))
            HStack(spacing: 0) {
                if photoLeading { photo }
                content
                if !photoLeading { photo }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            if let edge = style.edge {
                RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(edge, lineWidth: 2.5)
            }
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
        .frame(height: height)
        // The hold ring traces the card, just outside it.
        .overlay {
            RoundedRectangle(cornerRadius: corner + 6, style: .continuous)
                .inset(by: -6)
                .trim(from: 0, to: reduceMotion ? 1 : ring)
                .stroke(style.ring, style: StrokeStyle(lineWidth: held ? 6 : 4, lineCap: .round))
                .opacity(holding || held ? (reduceMotion ? Double(ring) : 1) : 0)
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
        .opacity(lifted ? 0.9 : 1)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: pulse) { content, scale in
            content.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            SpringKeyframe(1.045, duration: 0.13)
            SpringKeyframe(0.99, duration: 0.12)
            SpringKeyframe(1, duration: 0.13)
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

    private func highlightColor(_ h: Highlight) -> Color {
        switch h {
        case .teammate: style.edge == nil ? .white : .accentColor
        case .opponent: .orange
        case .chip: .accentColor
        }
    }

    // MARK: Photo

    private var photo: some View {
        ZStack {
            RadialGradient(colors: [style.glow, style.glow.opacity(0)], center: UnitPoint(x: 0.5, y: 0.4),
                           startRadius: 2, endRadius: height * 0.75)
            CourtCardPhoto(student: student, ink: style.ink, size: CGSize(width: photoWidth, height: height))
        }
        .frame(width: photoWidth, height: height)
        .clipped()
    }

    // MARK: Words and numbers

    @ViewBuilder
    private var content: some View {
        if compact {
            VStack(alignment: .leading, spacing: 4) {
                points
                names(lines: 2)
                figures
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 10) {
                if !photoLeading { points }
                VStack(alignment: .leading, spacing: tight ? 1 : 3) {
                    names(lines: 1)
                    figures
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if photoLeading { points }
            }
            .padding(.leading, photoLeading ? 12 : 18)
            .padding(.trailing, photoLeading ? 18 : 12)
        }
    }

    private func names(lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(student.primaryDisplayName)
                .font(.system(size: compact ? 20 : (tight ? 19 : 24), weight: .heavy))
                .lineLimit(lines)
                .minimumScaleFactor(0.55)
            if let second = student.secondaryNameLine {
                Text(second)
                    .font(.system(size: tight ? 11 : 13, weight: .semibold))
                    .lineLimit(1)
                    .opacity(0.7)
            }
        }
        .foregroundStyle(style.ink)
    }

    private var points: some View {
        Text("\(stats?.points ?? 0)")
            .font(.system(size: compact ? 44 : (tight ? 38 : 46), weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(style.ink)
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier("live.points")
    }

    private var figures: some View {
        let items = CourtFigures.items(stats: stats, shooting: shooting, chinese: zh)
        return FlowLayout(spacing: 10) {
            ForEach(items, id: \.label) { item in
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(item.value).font(.system(size: tight ? 14 : 17, weight: .heavy, design: .rounded)).monospacedDigit()
                    Text(item.label).font(.system(size: 10, weight: .heavy)).tracking(0.6).opacity(item.warn == nil ? 0.62 : 1)
                }
                .foregroundStyle(item.warn.map { $0 == .out ? Color.red : Color.orange } ?? style.ink)
            }
        }
        .frame(minHeight: tight ? 14 : 18, alignment: .leading)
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

    static func items(stats: SessionPlayerStats?, shooting: (made: Int, attempts: Int)?, chinese zh: Bool) -> [Item] {
        var out: [Item] = []
        if let s = shooting, s.attempts > 0 { out.append(Item(value: "\(s.made)/\(s.attempts)", label: zh ? "投篮" : "FG")) }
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

/// The player's photo, as large as the card allows: a cut-out stands on the
/// team's glow, head at the top; an opaque photo fills the space; no photo,
/// their initials.
struct CourtCardPhoto: View {
    let student: Student
    let ink: Color
    let size: CGSize
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipped()
            } else {
                Text(student.initials)
                    .font(.system(size: size.height * 0.34, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink.opacity(0.55))
                    .frame(width: size.width, height: size.height)
            }
        }
        .task(id: student.id) { await load() }
        .onChange(of: student.thumbnailImageData) { _, _ in
            ImageCacheManager.shared.clearImage(for: cacheId)
            image = nil
            Task { await load() }
        }
    }

    private var cacheId: String { "court." + ImageCacheManager.studentImageId(student.id) }

    private func load() async {
        if let cached = ImageCacheManager.shared.image(for: cacheId) { image = cached; return }
        // The full photo (a card is far bigger than a list's thumbnail),
        // decoded off the main thread; the thumbnail first if there is one.
        if let thumb = student.thumbnailImageData, image == nil { image = UIImage(data: thumb) }
        guard let data = student.profileImageData ?? student.thumbnailImageData else { return }
        let decoded = await Task.detached(priority: .userInitiated) { decodedProfileImage(data) }.value
        if let decoded {
            image = decoded
            ImageCacheManager.shared.cacheInMemory(decoded, for: cacheId)
        }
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
                line(hint)
            }
        }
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

    private var hint: Text {
        let sep = Text("   ·   ").foregroundStyle(.tertiary)
        switch scheme {
        case .tapMiss:
            return Text(zh ? "点击" : "Tap").bold() + Text(zh ? " = 不中，再点篮板" : " = miss, then tap the rebounder") + sep
                + Text(zh ? "按住" : "Hold").bold() + Text(zh ? " = 进球" : " = basket") + sep
                + Text(zh ? "拖动" : "Drag").bold() + Text(zh ? " → 队友 = 助攻 · → 对手 = 抢断" : " → teammate = assist · → opponent = steal") + sep
                + Text(zh ? "点时钟" : "Clock").bold() + Text(zh ? " = 开始 / 暂停" : " = tap to play / pause")
        case .classic:
            return Text(zh ? "点击" : "Tap").bold() + Text(zh ? " = 进球" : " = basket") + sep
                + Text(zh ? "不中" : "MISS").bold() + Text(zh ? " 拖到投篮的人，再点篮板" : " onto the shooter, then tap the rebounder") + sep
                + Text(zh ? "拖动" : "Drag").bold() + Text(zh ? " → 队友 = 助攻 · → 对手 = 抢断" : " → teammate = assist · → opponent = steal")
        }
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
                Text(text)
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(running ? tint : tint.opacity(0.6))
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
                }
                .foregroundStyle(running ? Color.green : Color.orange)
            }
            // Never squeezed: the teams' names give way first (the clock
            // broke over two lines on an iPad mini on its side).
            .fixedSize()
            .padding(.horizontal, 22)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(running ? 0.04 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(running ? Color.clear : Color.orange.opacity(0.45), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
        .onChange(of: running, initial: true) { _, now in
            livePulse = false
            guard now, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { livePulse = true }
        }
        .accessibilityLabel((zh ? "比赛时钟 " : "Game clock ") + text + (running ? (zh ? "，进行中" : ", running") : (zh ? "，已暂停" : ", paused")))
        .accessibilityHint(running ? (zh ? "点击暂停" : "Tap to pause") : (zh ? "点击开始" : "Tap to start"))
        .accessibilityIdentifier("live.clock")
    }

    private var caption: String {
        if running { return zh ? "进行中 · 点击暂停" : "LIVE · TAP TO PAUSE" }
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
