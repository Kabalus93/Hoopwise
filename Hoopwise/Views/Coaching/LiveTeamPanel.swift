import SwiftUI

// MARK: - Live game stat entry (October 2026, Luther — field use)
//
// One team at a time, every player on screen with no scrolling. The player's
// ROW is the points target: tap = a basket at the selected value; press and
// DRAG to a teammate's row = the basket plus that teammate's assist (a line
// follows the finger; letting go anywhere else = the basket alone). Rebound,
// steal and block are fixed, colour-coded buttons on the right of the row.
// Mistakes are fixed with Undo (the last action, whatever it was) — a hold on
// the row would collide with starting a drag. REB/STL/BLK still remove one on
// a hold (StatPressButton).
//
// STEALS AND TURNOVERS (5 Dec 2026, Luther: "when recording a steal, drag a line
// to the player who lost the ball, the same way assists work. That gives the
// defender a steal and the ball-handler a turnover. Make it skippable for loose
// balls and deflections … add a separate TO button"). With both teams on
// screen (iPad, Mac): press STL and DRAG onto the opponent who lost the ball —
// an orange line follows the finger; a tap, or a drag let go anywhere else, is
// the steal alone. On a phone (one team on screen) a steal is followed for a
// few seconds by "Taken from?" with the other team's players; ignoring it is
// the steal alone. TO is a turnover on their own.

/// One logged stat, so Undo can reverse exactly what was done.
struct GameStatAction: Hashable, Codable {
    enum Kind: Hashable, Codable {
        case points(Int)
        case rebound, steal, block
        /// A missed shot (only in a game that counts them).
        case miss
        /// The ball lost.
        case turnover
        /// A personal foul (the court board's island).
        case foul
    }
    let playerId: UUID
    let teamId: UUID
    let kind: Kind
    /// The passer credited with an assist on a basket.
    var assistId: UUID? = nil
    /// The basket's entry in the game's log (points only), so Undo removes
    /// exactly the one it added.
    var basketId = UUID()
    /// THE OTHER PLAYER OF A STEAL, and their team. On a `.steal`: who lost
    /// the ball (their turnover is counted with it). On a `.turnover`: who
    /// took it — their steal is ALREADY counted (the phone asks "taken
    /// from?" after the steal), so this adds the turnover and the link only.
    var counterpartId: UUID? = nil
    var counterpartTeamId: UUID? = nil
    /// A miss's value — the value selected on the strip (1 = a free throw in
    /// a game whose standard basket is 2 or 3). Nil on everything else.
    var shotValue: Int? = nil
    /// The steal's entry in the game's log, so Undo removes exactly it.
    var stealId = UUID()
    /// When it was logged, and the game clock then (the history's times).
    var at = Date()
    var clock: Int? = nil
    /// The quarter it was logged in (14 Dec 2026; games with quarters only)
    /// — what splits a player's stats by quarter (GameQuarters).
    var period: Int? = nil

    private var stat: StatType {
        switch kind {
        case .points(let n): return .points(n)
        case .rebound: return .rebound
        case .steal: return .steal
        case .block: return .block
        case .miss: return .miss
        case .turnover: return .turnover
        case .foul: return .foul
        }
    }

    /// The steal this action links, when it names both players.
    private var steal: GameSteal? {
        guard let other = counterpartId, let otherTeam = counterpartTeamId else { return nil }
        switch kind {
        case .steal: return GameSteal(id: stealId, stealerId: playerId, loserId: other, teamId: teamId, loserTeamId: otherTeam)
        case .turnover: return GameSteal(id: stealId, stealerId: other, loserId: playerId, teamId: otherTeam, loserTeamId: teamId)
        default: return nil
        }
    }

    func apply(to game: inout SessionGame) {
        if let steal {
            if kind == .steal { game.addSteal(steal) } else { game.attributeSteal(steal) }
            return
        }
        game.addStat(stat, for: playerId, teamId: teamId)
        if kind == .miss, let shotValue { game.noteMissValue(shotValue, for: playerId, delta: 1) }
        if let assistId { game.addStat(.assist, for: assistId, teamId: teamId) }
        if case .points(let n) = kind {
            game.baskets.append(GameBasket(id: basketId, scorerId: playerId, assisterId: assistId,
                                           points: n, teamId: teamId))
        }
    }

    func undo(on game: inout SessionGame) {
        if let steal {
            let logged = game.stealLog?.contains { $0.id == steal.id } == true
            if kind == .steal {
                // Still linked: the steal and the turnover go together. The
                // link already taken back by hand: the steal alone.
                if logged { game.removeSteal(id: steal.id) } else { game.removeStat(.steal, for: playerId, teamId: teamId) }
            } else if logged {
                game.removeAttribution(id: steal.id)
            }
            return
        }
        if kind == .miss { game.noteMissValue(shotValue ?? game.basketValue, for: playerId, delta: -1) }
        game.removeStat(stat, for: playerId, teamId: teamId)
        if let assistId { game.removeStat(.assist, for: assistId, teamId: teamId) }
        game.baskets.removeAll { $0.id == basketId }
    }
}

/// THE STEAL BEING DRAWN, shared by every team panel on screen: where each
/// floor row is ON SCREEN, the line following the finger, and the row it is
/// over. A plain object the panels write and the line's overlay reads — a
/// drag redraws the line and the one row under it, not the panels.
@Observable final class StealBoard {
    struct Line: Equatable { var from: CGPoint; var to: CGPoint }
    /// Team → player → the row's frame on screen.
    @ObservationIgnored var rows: [UUID: [UUID: CGRect]] = [:]
    var line: Line?
    var target: UUID?
}

/// Where a drag from a STL button ended. Pure, so it can be tested.
enum StealDrop {
    /// The opponent who lost the ball: the player of ANOTHER team whose row
    /// is under `end` (a row reaches across its stat buttons too). Nil = a
    /// steal with nobody named — a loose ball, a deflection.
    static func loser(stealerTeam: UUID, end: CGPoint, rows: [UUID: [UUID: CGRect]],
                      reach: CGFloat = 150) -> (player: UUID, team: UUID)? {
        for (team, frames) in rows where team != stealerTeam {
            for (player, frame) in frames {
                let hit = CGRect(x: frame.minX, y: frame.minY - 4, width: frame.width + reach, height: frame.height + 8)
                if hit.contains(end) { return (player, team) }
            }
        }
        return nil
    }
}

/// The steal line, drawn over BOTH panels (it starts on one team's STL
/// button and ends on the other team's player).
struct StealLineOverlay: View {
    let board: StealBoard

    var body: some View {
        GeometryReader { geo in
            if let line = board.line {
                let origin = geo.frame(in: .global).origin
                let from = CGPoint(x: line.from.x - origin.x, y: line.from.y - origin.y)
                let to = CGPoint(x: line.to.x - origin.x, y: line.to.y - origin.y)
                ZStack {
                    Path { path in
                        path.move(to: from)
                        path.addLine(to: LiveTeamPanel.moved(to, toward: from, by: 9))
                    }
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    LiveTeamPanel.arrowHead(at: to, from: from).fill(Color.orange)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Where a drag from the scorer's row ended. Pure, so it can be tested.
enum AssistDrop {
    /// A press that moved less than this is a tap, not a drag.
    static let dragThreshold: CGFloat = 14

    /// The teammate credited with the assist: the row under `end`, if it is
    /// not the scorer's own. Nil = basket only.
    static func passer(scorer: UUID, travelled: CGFloat, end: CGPoint,
                       rows: [UUID: CGRect]) -> UUID? {
        guard travelled >= dragThreshold else { return nil }
        guard let hit = rows.first(where: { $0.value.contains(end) })?.key, hit != scorer else { return nil }
        return hit
    }
}

private struct RowFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// The rows' frames ON SCREEN, for a steal dragged in from the other panel.
private struct RowScreenFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// The selected team's players, each a full-width row sized so they all fit.
struct LiveTeamPanel: View {
    @Binding var game: SessionGame
    let team: GameTeam
    let students: [Student]
    /// The basket value a row tap scores (the strip above: +2 default).
    let pointValue: Int
    let onAction: (GameStatAction) -> Void
    /// A team game's planned subs for THIS team (GamePlan.subs), the period
    /// being played and its clock — the panel prompts them above the bench.
    var plannedSubs: [PlannedSub] = []
    var period: Int = 1
    var elapsedSeconds: Int = 0
    /// Both teams are on screen (iPad, Mac): a steal can be DRAGGED onto the
    /// player who lost the ball. Nil on a phone, where a steal asks instead.
    var stealBoard: StealBoard? = nil
    /// THE COURT BOARD (6 Dec 2026, iPad / Mac with two teams): the players
    /// as cards with gestures (LiveCourt.swift) instead of rows with buttons.
    var court: CourtBoard? = nil
    /// The photo on the card's leading edge (the left-hand team).
    var photoLeading = true
    var scheme: GameScoringScheme = .tapMiss
    var holdSeconds: Double = GameScoringSettings.defaultHold

    /// A press on a card: where it started, whether it moved (a drag) or
    /// completed the hold (a basket), where on the card (the miss's ripple).
    static let holdGrace = 0.05

    private struct CourtPress: Equatable {
        let player: UUID
        let start: CGPoint
        let token: Int
        var at: UnitPoint
        var began = Date()
        var movedAt: Date?
        var moved = false
        var held = false
    }
    @State private var press: CourtPress?
    @State private var pressToken = 0

    /// The phone's "Taken from?" after a steal: who stole, and a token so
    /// each steal gets its own few seconds.
    @State private var stealAsk: (stealer: UUID, token: Int)?
    @State private var stealAskToken = 0

    @State private var rowFrames: [UUID: CGRect] = [:]
    @State private var dragFrom: (id: UUID, start: CGPoint)?
    @State private var dragTo: CGPoint?
    @State private var basketTick = 0
    @Environment(\.colorScheme) private var colorScheme

    private static let space = "liveTeamPanel"
    private var teamColor: Color { team.displayColor(for: colorScheme) }
    /// ON THE FLOOR (20 Nov 2026, Luther: "only the starters, with subs
    /// coming from the bench, seamless"): the team's first `starters`
    /// players; a game set up before starters existed has everyone on.
    private var players: [Student] {
        Array(team.playerIds.prefix(onCourtCount)).compactMap { id in students.first { $0.id == id } }
    }
    /// The team's own bench — or, with a common bench, everyone waiting
    /// (they can come on for any team).
    private var bench: [Student] {
        let ids = game.commonBench ?? Array(team.playerIds.dropFirst(onCourtCount))
        return ids.compactMap { id in students.first { $0.id == id } }
    }
    /// The floor in the order shown: most likely to get a stat on top.
    private var orderedPlayers: [Student] {
        let count = onCourtCount
        let order = (slotOrder.count == count && Set(slotOrder) == Set(0..<count))
            ? slotOrder : computedOrder()
        return order.compactMap { i in
            team.playerIds.indices.contains(i) ? students.first { $0.id == team.playerIds[i] } : nil
        }
    }

    /// Decide the order from who stands in each slot now — as the game's
    /// choice says: the lineup, busiest first from past games, or (dynamic)
    /// past games and this one.
    private func fixOrder() { slotOrder = computedOrder() }

    private func computedOrder() -> [Int] {
        let ids = Array(team.playerIds.prefix(onCourtCount))
        switch FloorOrder(game: game) {
        case .lineup:  return Array(ids.indices)
        case .fixed:   return CourtOrder.order(ids, activity: activity)
        case .dynamic: return CourtOrder.order(ids, activity: CourtOrder.dynamic(history: activity, game: game))
        }
    }

    /// A finger is on this team's floor (a hold, a drag, a sub, a chip from
    /// the island): a dynamic floor never moves then.
    private var touching: Bool {
        press != nil || dragFrom != nil || subDrag != nil || court?.line != nil || court?.chip != nil
    }

    /// What has been recorded for this team's floor so far — a dynamic floor
    /// re-orders when it changes.
    private var liveSignature: Double {
        guard FloorOrder(game: game) == .dynamic else { return 0 }
        let now = CourtOrder.live(game)
        return team.playerIds.prefix(onCourtCount).reduce(0) { $0 + (now[$1] ?? 0) }
    }

    /// DYNAMIC: once the coach has stopped tapping for a moment, and no
    /// finger is on the floor, the cards glide into the new order.
    private func reorderWhenStill() async {
        guard FloorOrder(game: game) == .dynamic, liveSignature > 0 else { return }
        try? await Task.sleep(nanoseconds: 1_800_000_000)
        while !Task.isCancelled && touching {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        guard !Task.isCancelled else { return }
        let next = computedOrder()
        if next != slotOrder { withAnimation(.spring(duration: 0.45, bounce: 0.15)) { slotOrder = next } }
    }

    private var onCourtCount: Int {
        min(team.starters ?? team.playerIds.count, team.playerIds.count)
    }

    /// A bench player being dragged toward the floor.
    @State private var subDrag: (id: UUID, at: CGPoint)?
    /// The bench player whose "in for whom?" popover is open.
    @State private var subChoosing: UUID?
    @State private var subTick = 0

    /// The team's colour behind its players' photos (display only).
    @AppStorage(GameTeamBackdrop.key) private var teamBackdrop = true
    /// One tick a player each time they score — their row lights up.
    @State private var basketTicks: [UUID: Int] = [:]
    /// The opponent's score being typed.
    @State private var typingScore = false
    @State private var typedScore = NumberPadEntry(text: "")
    /// Who writes a typed score (the live screen, so it is not counted as
    /// points scored while the floor was on). nil = written here.
    var onTypedScore: ((UUID, Int) -> Void)? = nil
    /// Expected stats a game per player (CourtOrder): the floor is shown
    /// from the busiest to the quietest (14 Dec 2026).
    var activity: [UUID: Double] = [:]
    /// The floor's slots in the order shown, decided when the team appears
    /// and kept for the game — a sub takes the slot of the player going off.
    @State private var slotOrder: [Int] = []

    var body: some View {
        if team.playerIds.isEmpty {
            opponentPad
        } else {
            floor
                .environment(\.photoBackdropOverride, GameTeamBackdrop.hex(for: team, on: teamBackdrop))
        }
    }

    /// THE OPPONENT (23 Nov 2026 — a team's game, GamePlan.swift): a team
    /// with no players in the app. Its points are added to its score here;
    /// −1 takes one back.
    private var opponentPad: some View {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        let score = game.score(for: team.id)
        return VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(team.name).font(.title3.weight(.semibold)).foregroundStyle(teamColor).lineLimit(1)
                // TYPE THEIR SCORE (13 Dec 2026, Luther: "give me the option
                // to simply write their score if I fill this post game"): a
                // tap on the number opens the number pad.
                Button {
                    typedScore = NumberPadEntry(text: "", maximum: 999)
                    typedScore.reset(to: Double(score))
                    typingScore = true
                } label: {
                    Text("\(score)")
                        .font(.system(size: 64, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(score)))
                        .padding(.horizontal, 18)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(typingScore ? Color.accentColor.opacity(0.15) : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("live.opponent.score")
                .accessibilityHint(isChinese ? "输入对手的比分" : "Type their score")
                .popover(isPresented: $typingScore, arrowEdge: .top) {
                    VStack(spacing: 10) {
                        Text(isChinese ? "\(team.name) 的比分" : "\(team.name)'s score")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text(typedScore.text.isEmpty ? "0" : typedScore.text)
                            .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.horizontal, 14)
                            .accessibilityIdentifier("live.opponent.typed")
                        FloatingNumberPad(onKey: { k in
                            if k == "✓" {
                                setOpponentScore(Int(typedScore.value))
                                typingScore = false
                            } else if k == "⌫" {
                                typedScore.delete()
                            } else {
                                typedScore.press(k)
                            }
                        }, confirmKey: true, keyHeight: 48, identifier: "live.opponent.pad", chrome: false)
                    }
                    .padding(12)
                    .frame(width: 300)
                    .presentationCompactAdaptation(.popover)
                }
                Text(isChinese ? "对手得分 · 点数字可直接输入" : "Their points · tap the number to type it")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                ForEach([1, 2, 3], id: \.self) { n in
                    Button { addOpponent(n) } label: {
                        Text("+\(n)")
                            .font(.title2.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(teamColor.opacity(n == pointValue ? 0.28 : 0.14)))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(teamColor.opacity(0.4), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("live.opponent.add.\(n)")
                }
            }
            Button { addOpponent(-1) } label: {
                Label(isChinese ? "减 1 分" : "Take 1 back", systemImage: "minus.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .disabled(score == 0)
            .accessibilityIdentifier("live.opponent.minus")
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // A player dragged here from the other side lost the ball to them
        // (13 Dec 2026, Luther: "make it so dragging to the opposite team
        // gives a steal") — the pad is a drop target on the board.
        .background {
            if let court {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.orange.opacity(court.padTarget == team.id ? 0.12 : 0))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.orange.opacity(court.padTarget == team.id ? 0.9 : 0), lineWidth: 3))
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { court.pads[team.id] = $0 }
                    .onDisappear { court.pads[team.id] = nil }
                    .animation(.snappy(duration: 0.15), value: court.padTarget)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: score)
    }

    /// Their score typed in: written as it is, and not read as points scored
    /// against the players on the floor (no plus-minus).
    private func setOpponentScore(_ value: Int) {
        if let onTypedScore {
            onTypedScore(team.id, max(0, value))
            return
        }
        var g = game
        g.teamScores[team.id] = max(0, value)
        g.updatedAt = Date()
        withAnimation(.snappy) { game = g }
    }

    private func addOpponent(_ points: Int) {
        var g = game
        g.teamScores[team.id] = max(0, g.score(for: team.id) + points)
        g.updatedAt = Date()
        withAnimation(.snappy) { game = g }
    }

    private var floor: some View {
        GeometryReader { proxy in
            let count = max(players.count, 5)
            let spacing: CGFloat = 8
            let prompts = pendingSubs
            let asking = stealAsk != nil && !opposingFloor.isEmpty
            let benchHeight: CGFloat = (bench.isEmpty ? 0 : 84) + (prompts.isEmpty ? 0 : 60) + (asking ? 62 : 0)
            // Tall enough for a thumb, never a slab (an iPad's height / 5).
            // The Mac's window is taller: rows grow to fill it (type grows too).
            let cap: CGFloat = court != nil ? (FilmRoom.isOn ? 260 : 190) : (FilmRoom.isOn ? 300 : 150)
            let rowHeight = min(cap, max(56, (proxy.size.height - benchHeight - spacing * CGFloat(count - 1)) / CGFloat(count)))
            VStack(spacing: spacing) {
                ForEach(orderedPlayers) { student in
                    if court != nil {
                        courtCard(student, height: rowHeight, compact: proxy.size.width < 430)
                    } else {
                        row(student, height: rowHeight)
                    }
                }
                Spacer(minLength: 0)
                if asking { stealAskStrip }
                if !prompts.isEmpty { plannedStrip(prompts) }
                if !bench.isEmpty { benchStrip }
            }
            .overlay { assistLine }
            .overlay { subGhost }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(RowFrameKey.self) { frames in
            rowFrames = frames
            #if DEBUG
            // HOOPWISE_LIVE_ASSIST_DEMO=1: a pass held from the second row
            // onto the first, frozen, for screenshots of the assist line.
            if ProcessInfo.processInfo.environment["HOOPWISE_LIVE_ASSIST_DEMO"] == "1",
               dragFrom == nil, players.count >= 2,
               let a = frames[players[1].id], let b = frames[players[0].id] {
                dragFrom = (players[1].id, CGPoint(x: a.minX + 40, y: a.midY))
                dragTo = CGPoint(x: b.minX + 120, y: b.midY)
            }
            #endif
        }
        .onPreferenceChange(RowScreenFrameKey.self) { frames in
            stealBoard?.rows[team.id] = frames
            court?.rows[team.id] = frames
        }
        .onDisappear { stealBoard?.rows[team.id] = nil; court?.rows[team.id] = nil }
        .onAppear { fixOrder() }
        .onChange(of: onCourtCount) { _, _ in fixOrder() }
        // The prediction arrives a moment after the screen: it may still
        // place the floor while nothing has been recorded.
        .onChange(of: activity) { _, _ in
            if !(game.events ?? []).contains(where: { $0.teamId == team.id }) { fixOrder() }
        }
        .task(id: liveSignature) { await reorderWhenStill() }
        // The same panel can be handed another team (who is up, the next
        // game): the old team's frames must not stay behind.
        .onChange(of: team.id) { old, _ in
            stealBoard?.rows[old] = nil
            court?.rows[old] = nil
            fixOrder()
        }
        .task(id: stealAsk?.token) {
            // "Taken from?" stays a few seconds; ignoring it is the answer
            // "nobody" — a loose ball, a deflection.
            guard stealAsk != nil else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled { withAnimation(.snappy) { stealAsk = nil } }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: basketTick)
        .sensoryFeedback(.success, trigger: subTick)
        .sensoryFeedback(.warning, trigger: dueCount)
    }

    // MARK: Taken from? — the phone's steal attribution (5 Dec 2026)

    /// The other teams' players on the floor, in their teams' order.
    private var opposingFloor: [(student: Student, team: UUID)] {
        let floor = game.floorPlayers
        return game.teams.filter { $0.id != team.id }.flatMap { other in
            other.playerIds.filter { floor[$0] == other.id }.compactMap { id in
                students.first { $0.id == id }.map { ($0, other.id) }
            }
        }
    }

    private var stealAskStrip: some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        return HStack(spacing: 8) {
            Text(zh ? "从谁手里？" : "Taken\nfrom?")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Color.orange)
                .multilineTextAlignment(.leading)
                .fixedSize()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(opposingFloor, id: \.student.id) { item in
                        Button {
                            guard let stealer = stealAsk?.stealer else { return }
                            withAnimation(.snappy) { stealAsk = nil }
                            onAction(GameStatAction(playerId: item.student.id, teamId: item.team, kind: .turnover,
                                                    counterpartId: stealer, counterpartTeamId: team.id))
                        } label: {
                            VStack(spacing: 2) {
                                StudentAvatarView(student: item.student, size: 32)
                                Text(item.student.primaryDisplayName.components(separatedBy: " ").first ?? item.student.primaryDisplayName)
                                    .font(.system(size: 10, weight: .semibold)).lineLimit(1)
                                    .frame(maxWidth: 58)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.student.primaryDisplayName)
                        .accessibilityIdentifier("live.steal.from")
                    }
                }
            }
            Button { withAnimation(.snappy) { stealAsk = nil } } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 32, height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(zh ? "没有人：无主球" : "Nobody: a loose ball")
            .accessibilityIdentifier("live.steal.skip")
        }
        .padding(.horizontal, 10)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.orange.opacity(0.4), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.steal.ask")
    }

    // MARK: Planned subs — the prompt (24 Nov 2026)

    private var pendingSubs: [PlannedSub] {
        guard !plannedSubs.isEmpty else { return [] }
        return PlannedSubPrompts.pending(plannedSubs, done: game.plannedSubsDone ?? [],
                                         floor: players.map(\.id), bench: bench.map(\.id),
                                         period: period, elapsedSeconds: elapsedSeconds)
    }
    /// How many are called for now — a change buzzes.
    private var dueCount: Int {
        pendingSubs.filter { $0.isDue(period: period, elapsedSeconds: elapsedSeconds) }.count
    }

    private func plannedStrip(_ subs: [PlannedSub]) -> some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(subs) { sub in
                    plannedChip(sub, zh: zh)
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(height: 52)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.planned")
    }

    private func plannedChip(_ sub: PlannedSub, zh: Bool) -> some View {
        let due = sub.isDue(period: period, elapsedSeconds: elapsedSeconds)
        let incoming = students.first { $0.id == sub.playerIn }
        // Coming in for a named player only while that player is on the floor.
        let outgoing = sub.playerOut.flatMap { id in players.first { $0.id == id } }
        let first = { (s: Student?) in s?.primaryDisplayName.components(separatedBy: " ").first ?? "" }
        let detail = sub.when.isEmpty ? (sub.promptLabel ?? (zh ? "计划换人" : "Planned")) : sub.when
        // The words as plain String values first: built inline in the view
        // they took the type checker ~3 s (audit, build health).
        let inName: String = first(incoming), outName: String = first(outgoing)
        let title: String
        if outgoing == nil { title = zh ? "\(inName) 上场" : "\(inName) in" }
        else { title = zh ? "\(inName) 换 \(outName)" : "\(inName) for \(outName)" }
        let now: String = zh ? "现在" : "NOW"
        let subtitle: String = due ? now + " · " + detail : detail
        let inFull: String = incoming?.primaryDisplayName ?? ""
        let outFull: String = outgoing?.primaryDisplayName ?? ""
        var spoken: String = zh ? "计划换人：" : "Planned sub: "
        spoken += outgoing == nil ? inFull : inFull + " for " + outFull
        if due { spoken += zh ? "，现在" : ", now" }
        return HStack(spacing: 8) {
            Button {
                if let outgoing { substitute(in: sub.playerIn, out: outgoing.id) } else { subChoosing = sub.playerIn }
            } label: {
                HStack(spacing: 8) {
                    if let incoming { StudentAvatarView(student: incoming, size: 30) }
                    Image(systemName: "arrow.right").font(.caption2.weight(.heavy))
                        .foregroundStyle(due ? Color.white : Color.green)
                    if let outgoing { StudentAvatarView(student: outgoing, size: 30) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title)
                            .font(.footnote.weight(.bold)).lineLimit(1)
                        Text(subtitle)
                            .font(.caption2.weight(due ? .heavy : .regular)).lineLimit(1)
                            .foregroundStyle(due ? Color.white.opacity(0.9) : Color.secondary)
                    }
                }
                .foregroundStyle(due ? Color.white : Color.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("live.planned.sub")
            Button { skip(sub) } label: {
                Image(systemName: "xmark").font(.caption2.weight(.bold))
                    .foregroundStyle(due ? Color.white.opacity(0.85) : Color.secondary)
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(zh ? "跳过这次换人" : "Skip this sub")
            .accessibilityIdentifier("live.planned.skip")
        }
        .padding(.leading, 8).padding(.trailing, 2)
        .frame(height: 46)
        .background(Capsule().fill(due ? Color.orange : Color(.tertiarySystemFill)))
        .overlay(Capsule().strokeBorder(due ? Color.clear : teamColor.opacity(0.35), lineWidth: 1))
    }

    private func skip(_ sub: PlannedSub) {
        withAnimation(.snappy) {
            game.plannedSubsDone = (game.plannedSubsDone ?? []) + [sub.id]
            game.updatedAt = Date()
        }
    }

    // MARK: Bench — subs

    private var benchStrip: some View {
        // The strip never grows past the panel (8 Dec 2026, Luther's iPad
        // screenshot: six on the bench made it wider than its half of the
        // screen — the left team ran under the stat island and the right
        // team off the edge). Photos shrink to fit instead.
        GeometryReader { proxy in
            let spacing: CGFloat = bench.count > 5 ? 6 : 10
            let label: CGFloat = 44
            let room = proxy.size.width - 20 - label - spacing * CGFloat(bench.count)
            let chip = max(30, min(54, room / CGFloat(max(1, bench.count))))
            HStack(spacing: spacing) {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption.weight(.bold))
                    Text(LocalizationManager.shared.currentLanguage == .chinese ? "替补" : "BENCH")
                        .font(.system(size: 10, weight: .heavy))
                }
                .foregroundStyle(.secondary)
                .frame(width: label)
                ForEach(bench) { student in
                    benchChip(student, width: chip)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(height: court == nil ? 76 : 66)
        // On the court board both benches wear the same quiet edge (a pale
        // team colour made one faint and the other grey).
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(court == nil ? teamColor.opacity(0.35) : Color.primary.opacity(0.14),
                          style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.bench")
    }

    /// The short name under a bench photo: the given name for a pinyin name
    /// (family name first — two "Wú" on one bench told nobody apart), the
    /// first word otherwise.
    private func benchName(_ student: Student) -> String {
        let name = student.primaryDisplayName
        let parts = name.split(separator: " ").map(String.init)
        guard parts.count > 1 else { return name }
        let pinyin = !(student.chineseName ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        return pinyin ? parts.dropFirst().joined(separator: " ") : parts[0]
    }

    private func benchChip(_ student: Student, width: CGFloat = 54) -> some View {
        let avatar = min(44, width - 8)
        let dragging = subDrag?.id == student.id
        let benchPoints = game.stats(for: student.id)?.points ?? 0
        return VStack(spacing: 3) {
            StudentAvatarView(student: student, size: avatar)
                .overlay(Circle().strokeBorder(teamColor, style: StrokeStyle(lineWidth: 2, dash: [3, 2])).padding(-2))
                // Their points so far, so the cards plus the bench add up to
                // the team's score (court board).
                .overlay(alignment: .topTrailing) {
                    if court != nil, benchPoints > 0 {
                        Text("\(benchPoints)")
                            .font(.system(size: 11, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Color.primary.opacity(0.75)))
                            .offset(x: 6, y: -4)
                            .accessibilityLabel("\(benchPoints) points")
                    }
                }
            Text(benchName(student))
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width)
        }
        .opacity(dragging ? 0.35 : 1)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    let moved = hypot(value.translation.width, value.translation.height)
                    if moved >= AssistDrop.dragThreshold { subDrag = (student.id, value.location) }
                }
                .onEnded { value in
                    let moved = hypot(value.translation.width, value.translation.height)
                    if moved < AssistDrop.dragThreshold {
                        subChoosing = student.id
                    } else if let out = subTarget(at: value.location) {
                        substitute(in: student.id, out: out)
                    }
                    subDrag = nil
                }
        )
        .popover(isPresented: Binding(get: { subChoosing == student.id },
                                      set: { if !$0 { subChoosing = nil } })) {
            subChooser(for: student)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live.bench.player")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { subChoosing = student.id }
    }

    /// The floor player a bench drag is over — anywhere across his row's
    /// height (the stat buttons too), so the drop is easy to hit.
    private func subTarget(at point: CGPoint) -> UUID? {
        rowFrames.first { id, frame in
            players.contains { $0.id == id } && point.y >= frame.minY - 4 && point.y <= frame.maxY + 4
        }?.key
    }

    /// Tap on a bench player: who does he come in for?
    private func subChooser(for student: Student) -> some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        return VStack(alignment: .leading, spacing: 0) {
            Text(zh ? "\(student.primaryDisplayName) 换下谁？" : "\(student.primaryDisplayName) in for…")
                .font(.headline)
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
            ForEach(players) { out in
                Button {
                    subChoosing = nil
                    substitute(in: student.id, out: out.id)
                } label: {
                    HStack(spacing: 10) {
                        StudentAvatarView(student: out, size: 32)
                        Text(out.primaryDisplayName).foregroundStyle(.primary)
                        Spacer()
                        Text("\(game.stats(for: out.id)?.points ?? 0)")
                            .font(.subheadline.weight(.bold)).monospacedDigit()
                            .foregroundStyle(teamColor)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("live.sub.out")
            }
        }
        .padding(.bottom, 8)
        .frame(minWidth: 260)
        .presentationCompactAdaptation(.popover)
    }

    /// The bench player takes the floor player's place; he goes to the
    /// bench in the other's spot. Stats stay with each player.
    private func substitute(in incoming: UUID, out outgoing: UUID) {
        guard let t = game.teams.firstIndex(where: { $0.id == team.id }),
              let b = game.teams[t].playerIds.firstIndex(of: outgoing) else { return }
        let fromCommon = game.commonBench?.firstIndex(of: incoming)
        let a = game.teams[t].playerIds.firstIndex(of: incoming)
        guard fromCommon != nil || a != nil else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            if game.teams[t].starters == nil { game.teams[t].starters = onCourtCount }
            if let fromCommon {
                // COMMON BENCH: he takes the place on THIS team; the player
                // he replaces goes back to the bench everyone shares, and is
                // remembered as having played for this team.
                game.teams[t].playerIds[b] = incoming
                game.commonBench?[fromCommon] = outgoing
                var last = game.benchTeams ?? [:]
                last[outgoing] = team.id
                last[incoming] = nil
                game.benchTeams = last
            } else if let a {
                game.teams[t].playerIds.swapAt(a, b)
            }
            // Once the game is under way both have stepped on the floor —
            // they played. Before it starts it is only a lineup change.
            if game.startedAt != nil || game.status == .inProgress || game.status == .paused {
                for p in [incoming, outgoing] where !game.subbedIds.contains(p) { game.subbedIds.append(p) }
            }
            // Coming on answers this player's planned subs, however it was done.
            let answered = plannedSubs.filter { $0.playerIn == incoming && $0.shows(inPeriod: period) }.map(\.id)
                .filter { !(game.plannedSubsDone ?? []).contains($0) }
            if !answered.isEmpty { game.plannedSubsDone = (game.plannedSubsDone ?? []) + answered }
            game.updatedAt = Date()
        }
        subTick += 1
    }

    /// The bench player following the finger while dragged.
    @ViewBuilder
    private var subGhost: some View {
        if let drag = subDrag, let s = students.first(where: { $0.id == drag.id }) {
            StudentAvatarView(student: s, size: 52)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 3))
                .shadow(radius: 6)
                .position(drag.at)
                .allowsHitTesting(false)
        }
    }

    // MARK: Card (the court board)

    /// DEBUG HOOPWISE_LIVE_HOLD_DEMO=1: the second floor player of each team
    /// shows the hold light as if held (a screenshot cannot catch a hold).
    static func demoHeld(_ id: UUID, in players: [Student]) -> Bool {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["HOOPWISE_LIVE_HOLD_DEMO"] == "1", players.count > 1 else { return false }
        return players[1].id == id
        #else
        return false
        #endif
    }

    private func courtCard(_ student: Student, height: CGFloat, compact: Bool) -> some View {
        let mine = press?.player == student.id ? press : nil
        let subTargeted = subDrag.map { subTarget(at: $0.at) == student.id } ?? false
        let highlight: CourtCard.Highlight? = {
            if subTargeted { return .chip }
            guard let court, court.target == student.id else { return nil }
            if court.chip != nil { return .chip }
            return court.targetIsOpponent ? .opponent : .teammate
        }()
        return CourtCard(student: student, stats: game.stats(for: student.id),
                         shooting: game.shooting(for: student.id),
                         threes: game.threes(for: student.id), freeThrows: game.freeThrows(for: student.id),
                         style: CourtCardStyle(hex: team.colorHex),
                         photoLeading: photoLeading, compact: compact, height: height,
                         holding: scheme == .tapMiss && mine != nil && mine?.moved == false,
                         held: mine?.held == true || Self.demoHeld(student.id, in: players), holdDuration: holdSeconds,
                         highlight: highlight, lifted: mine?.moved == true,
                         pressed: mine != nil && mine?.moved == false,
                         fx: court?.fx[student.id], armedLabel: "+\(pointValue)")
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .background(GeometryReader { geo in
                Color.clear.preference(key: RowFrameKey.self,
                                       value: [student.id: geo.frame(in: .named(Self.space))])
                    .preference(key: RowScreenFrameKey.self, value: [student.id: geo.frame(in: .global)])
            })
            .overlay {
                CourtTouchLayer { handleTouch($0, on: student) }
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("live.card")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(LocalizationManager.shared.currentLanguage == .chinese ? "进球" : "Basket")) {
                perform(.bucket(assist: nil), on: student, at: .center)
            }
            .accessibilityAction(named: Text(LocalizationManager.shared.currentLanguage == .chinese ? "不中" : "Miss")) {
                perform(.miss, on: student, at: .center)
            }
            .accessibilityAction(named: Text(LocalizationManager.shared.currentLanguage == .chinese ? "篮板" : "Rebound")) {
                perform(.rebound, on: student, at: .center)
            }
    }

    /// A finger on a card (CourtTouchLayer — UIKit, so a hold is seen the
    /// moment it starts): a tap, a hold or a drag onto another card.
    private func handleTouch(_ touch: CourtTouch, on student: Student) {
        guard let court else { return }
        switch touch.phase {
        case .began:
            pressToken += 1
            let frame = court.rows[team.id]?[student.id] ?? .zero
            let at = frame.width > 0
                ? UnitPoint(x: (touch.location.x - frame.minX) / frame.width,
                            y: (touch.location.y - frame.minY) / frame.height)
                : .center
            press = CourtPress(player: student.id, start: touch.location, token: pressToken, at: at)
            CourtHaptics.prepare()
            if scheme == .tapMiss { startHold(token: pressToken) }
        case .moved:
            guard var p = press, p.player == student.id else { return }
            if !p.moved && hypot(touch.location.x - p.start.x, touch.location.y - p.start.y) > CourtGesture.dragThreshold {
                p.moved = true
                p.movedAt = Date()
                press = p
            }
            if p.moved {
                court.line = CourtBoard.Line(from: p.start, to: touch.location)
                let hit = court.card(at: touch.location, excluding: student.id)
                let pad = hit == nil ? court.pad(at: touch.location, excluding: team.id) : nil
                if court.target != hit?.player || court.padTarget != pad {
                    court.target = hit?.player
                    court.padTarget = pad
                    court.targetIsOpponent = hit.map { $0.team != team.id } ?? (pad != nil)
                }
            }
        case .ended:
            guard let p = press, p.player == student.id else { press = nil; return }
            let hit = p.moved ? court.card(at: touch.location, excluding: student.id) : nil
            let pad = p.moved && hit == nil ? court.pad(at: touch.location, excluding: team.id) : nil
            court.line = nil
            court.target = nil
            court.padTarget = nil
            press = nil
            // The hold is decided by how long the finger was down before it
            // moved (the timer only draws the tick).
            // A small grace past the hold time: a basket only once the card
            // could have shown itself full (14 Dec 2026 — baskets were being
            // recorded on releases the coach meant as misses).
            let held = p.held || (scheme == .tapMiss
                                  && (p.movedAt ?? Date()).timeIntervalSince(p.began) >= holdSeconds + Self.holdGrace)
            let outcome = CourtGesture.outcome(scheme: scheme, moved: p.moved, held: held, team: team.id,
                                               target: hit, reboundOpen: court.rebound != nil, pad: pad)
            perform(outcome, on: student, at: p.at)
        case .cancelled:
            if press?.player == student.id { press = nil }
            court.line = nil
            court.target = nil
            court.padTarget = nil
        }
    }

    /// After the hold time, a press that has not moved is a basket on release
    /// (the ring closes, a tick).
    private func startHold(token: Int) {
        let seconds = holdSeconds
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard var p = press, p.token == token, !p.moved else { return }
            p.held = true
            press = p
            CourtHaptics.play(.medium)
        }
    }

    /// The feel comes first (the haptic and the card's animation), then the
    /// record — the record never holds the animation back.
    private func perform(_ outcome: CourtGesture.Outcome, on student: Student, at point: UnitPoint) {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        switch outcome {
        case .bucket(let assist):
            CourtHaptics.play(.heavy)
            court?.closeRebound()
            court?.emit(.bucket(pointValue), on: student.id)
            if let assist { court?.emit(.assist, on: assist) }
            onAction(GameStatAction(playerId: student.id, teamId: team.id, kind: .points(pointValue), assistId: assist))
        case .steal(let by, let byTeam):
            CourtHaptics.play(.medium)
            court?.closeRebound()
            court?.emit(.steal, on: by)
            court?.emit(.lost, on: student.id)
            onAction(GameStatAction(playerId: by, teamId: byTeam, kind: .steal,
                                    counterpartId: student.id, counterpartTeamId: team.id))
        case .lost(let to):
            CourtHaptics.play(.medium)
            court?.closeRebound()
            court?.emit(.lost, on: student.id)
            let other = game.teams.first { $0.id == to }.map { GameTeam.localizedColorName($0.name) } ?? ""
            court?.say(zh ? "\(student.primaryDisplayName) 被\(other)抢断 · 失误"
                          : "\(student.primaryDisplayName) lost the ball to \(other) · TO")
            onAction(GameStatAction(playerId: student.id, teamId: team.id, kind: .turnover,
                                    counterpartTeamId: to))
        case .miss:
            CourtHaptics.play(.light)
            court?.emit(.miss, on: student.id, at: point)
            court?.openRebound()
            onAction(GameStatAction(playerId: student.id, teamId: team.id, kind: .miss))
        case .rebound:
            CourtHaptics.play(.medium)
            court?.closeRebound()
            court?.emit(.stat(.rebound), on: student.id)
            onAction(GameStatAction(playerId: student.id, teamId: team.id, kind: .rebound))
        case .nothing:
            court?.say(zh ? "没有松手在球员上 · 未记录" : "Let go away from a player · nothing recorded")
        }
    }

    // MARK: Row

    private func row(_ student: Student, height: CGFloat) -> some View {
        let stats = game.stats(for: student.id)
        let isSource = dragFrom?.id == student.id
        let isTarget = (dragTo.map { point in
            rowFrames[student.id]?.contains(point) == true && dragFrom?.id != student.id
        } ?? false) || (subDrag.map { subTarget(at: $0.at) == student.id } ?? false)
        // A steal being dragged in from the other team's panel is over this row.
        let isStealTarget = stealBoard?.target == student.id
        // On the Mac the row's photo and type follow its height (a tall
        // window made 16 pt names on 190 pt rows).
        let big = FilmRoom.isOn ? max(1, min(1.9, height / 110)) : 1
        let avatar = min(56 * big, height - 16)
        return HStack(spacing: 8) {
            // POINTS target — the whole left part of the row.
            HStack(spacing: 10) {
                StudentAvatarView(student: student, size: avatar)
                VStack(alignment: .leading, spacing: 1) {
                    // Pinyin/English AND Chinese, Chinese first in Chinese.
                    Text(student.primaryDisplayName)
                        .font(.system(size: 16 * big, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if let secondary = student.secondaryNameLine {
                        Text(secondary)
                            .font(.system(size: 14 * big, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    statLine(stats)
                }
                Spacer(minLength: 4)
                Text("\(stats?.points ?? 0)")
                    .font(.system(size: 26 * big, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(teamColor)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("live.points")
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(teamColor.opacity(isSource ? 0.2 : 0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isStealTarget ? Color.orange : (isTarget ? Color.accentColor : teamColor.opacity(0.22)),
                                  lineWidth: isTarget || isStealTarget ? 2 : 0.75)
            )
            .hitGlow(trigger: basketTicks[student.id] ?? 0, color: teamColor, cornerRadius: 14)
            .scaleEffect(isTarget || isStealTarget ? 1.015 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isTarget || isStealTarget)
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .background(GeometryReader { geo in
                Color.clear.preference(key: RowFrameKey.self,
                                       value: [student.id: geo.frame(in: .named(Self.space))])
                    .preference(key: RowScreenFrameKey.self, value: [student.id: geo.frame(in: .global)])
            })
            .gesture(scoreGesture(for: student))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("live.row")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                score(student, assist: nil)
            }

            // Rebound is the most frequent, so it is the big one. With misses
            // counted, MISS sits beside it — a made shot is still the row.
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    statButton(.rebound, student)
                    if game.tracksShots == true { statButton(.miss, student) }
                }
                    .frame(height: (height - 4) * 0.58)
                HStack(spacing: 4) {
                    statButton(.steal, student)
                    statButton(.block, student)
                    statButton(.turnover, student)
                }
            }
            .frame(width: FilmRoom.isOn ? max(128, min(220, height * 0.95)) : 128, height: height)
        }
    }

    private func statLine(_ stats: SessionPlayerStats?) -> some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        var parts: [(String, Int)] = [
            (zh ? "板" : "REB", stats?.rebounds ?? 0), (zh ? "助" : "AST", stats?.assists ?? 0),
            (zh ? "断" : "STL", stats?.steals ?? 0), (zh ? "帽" : "BLK", stats?.blocks ?? 0)]
        // Turnovers join the line once there is one (the line stays short).
        if let turnovers = stats?.turnovers, turnovers > 0 { parts.append((zh ? "失" : "TO", turnovers)) }
        let item = { (part: (String, Int)) in "\(part.1) \(part.0)" }
        // With misses counted: "FG 3/7 · 43%" leads the line.
        let shooting: String? = stats.flatMap { line -> String? in
            var parts: [String] = []
            if let s = game.shooting(for: line.playerId), s.attempts > 0 {
                parts.append("\(zh ? "投" : "FG") \(s.made)/\(s.attempts) · \(Int((Double(s.made) / Double(s.attempts) * 100).rounded()))%")
            }
            // By kind of shot, once taken (13 Dec 2026).
            if let t = game.threes(for: line.playerId), t.attempts > 0 { parts.append("\(zh ? "三分" : "3PT") \(t.text)") }
            if let f = game.freeThrows(for: line.playerId), f.attempts > 0 { parts.append("\(zh ? "罚球" : "FT") \(f.text)") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        // One line when it fits, else two even lines (REB · AST / STL · BLK)
        // — never cut off (Luther, November 2026: the iPad mini's narrower
        // rows showed "0 REB · 1 AST · 0 ST…").
        return VStack(alignment: .leading, spacing: 1) {
            if let shooting {
                Text(shooting).fixedSize().foregroundStyle(.primary.opacity(0.8))
                    .accessibilityIdentifier("live.shooting")
            }
            ViewThatFits(in: .horizontal) {
                Text(parts.map(item).joined(separator: " · "))
                    .fixedSize()
                if parts.count > 4 {
                    // With turnovers: three and two, when that fits.
                    VStack(alignment: .leading, spacing: 1) {
                        Text(parts.prefix(3).map(item).joined(separator: " · ")).fixedSize()
                        Text(parts.dropFirst(3).map(item).joined(separator: " · ")).fixedSize()
                    }
                }
                // Two a line always fits — the row never grows wider than
                // its panel (a longer last line pushed the panel off screen).
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(stride(from: 0, to: parts.count, by: 2)), id: \.self) { start in
                        Text(parts[start..<min(start + 2, parts.count)].map(item).joined(separator: " · ")).fixedSize()
                    }
                }
            }
        }
        .font(.system(size: 11, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private func statButton(_ kind: GameStatAction.Kind, _ student: Student) -> some View {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        let (label, color, icon): (String, Color, String) = {
            switch kind {
            case .rebound: return (zh ? "篮板" : "REB", .purple, "arrow.down.to.line")
            case .steal: return (zh ? "抢断" : "STL", .orange, "hand.raised.fill")
            case .block: return (zh ? "盖帽" : "BLK", .teal, "hand.raised.slash.fill")
            case .miss: return (zh ? "不中" : "MISS", .red, "xmark")
            case .turnover: return (zh ? "失误" : "TO", .indigo, "arrow.uturn.left")
            case .foul: return (zh ? "犯规" : "FOUL", .pink, "exclamationmark.octagon.fill")
            case .points: return ("", .clear, "")
            }
        }()
        let action = GameStatAction(playerId: student.id, teamId: team.id, kind: kind)
        // STL can be dragged onto the opponent who lost the ball (both teams
        // on screen); let go anywhere else and it is the steal alone.
        var drag: StatPressButton.Drag?
        if kind == .steal, let board = stealBoard {
            drag = StatPressButton.Drag(
                changed: { from, to in
                    board.line = StealBoard.Line(from: from, to: to)
                    let over = StealDrop.loser(stealerTeam: team.id, end: to, rows: board.rows)?.player
                    if board.target != over { board.target = over }
                },
                ended: { _, to in
                    let loser = StealDrop.loser(stealerTeam: team.id, end: to, rows: board.rows)
                    board.line = nil
                    board.target = nil
                    onAction(GameStatAction(playerId: student.id, teamId: team.id, kind: .steal,
                                            counterpartId: loser?.player, counterpartTeamId: loser?.team))
                })
        }
        return StatPressButton(label: label, color: color,
                               add: {
                                   onAction(action)
                                   // One team on screen: ask who it was taken from.
                                   if kind == .steal, stealBoard == nil, !opposingFloor.isEmpty {
                                       stealAskToken += 1
                                       withAnimation(.snappy) { stealAsk = (student.id, stealAskToken) }
                                   }
                               },
                               remove: {
                                   action.undo(on: &game)
                                   // A steal or a turnover taken back by hand: the
                                   // log of who lost the ball follows the counts.
                                   if kind == .steal || kind == .turnover { game.reconcileStealLog() }
                               },
                               fillsHeight: true,
                               font: .system(size: kind == .rebound ? 15 : 12, weight: .bold),
                               icon: icon,
                               drag: drag)
    }

    // MARK: Score / assist gesture

    private func scoreGesture(for student: Student) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if dragFrom == nil { dragFrom = (student.id, value.startLocation) }
                let moved = hypot(value.translation.width, value.translation.height)
                dragTo = moved >= AssistDrop.dragThreshold ? value.location : nil
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height)
                let passer = AssistDrop.passer(scorer: student.id, travelled: moved,
                                               end: value.location, rows: rowFrames)
                // A drag that ends back on its own row is a cancelled assist,
                // not a cancelled basket: the basket counts either way.
                score(student, assist: passer)
                dragFrom = nil
                dragTo = nil
            }
    }

    private func score(_ student: Student, assist: UUID?) {
        basketTick += 1
        basketTicks[student.id, default: 0] += 1
        onAction(GameStatAction(playerId: student.id, teamId: team.id,
                                kind: .points(pointValue), assistId: assist))
    }

    /// The pass being drawn: one red line with an arrowhead, from where
    /// the finger went down to where it is now (Luther, November 2026 — a
    /// line that jumped to photos did not follow the hand).
    @ViewBuilder
    private var assistLine: some View {
        if let from = dragFrom, let to = dragTo {
            ZStack {
                Path { path in
                    path.move(to: from.start)
                    // The line stops where the arrowhead's base begins.
                    path.addLine(to: Self.moved(to, toward: from.start, by: 9))
                }
                .stroke(Color.red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Self.arrowHead(at: to, from: from.start)
                    .fill(Color.red)
            }
            .allowsHitTesting(false)
        }
    }

    static func moved(_ p: CGPoint, toward q: CGPoint, by d: CGFloat) -> CGPoint {
        let dx = q.x - p.x, dy = q.y - p.y
        let length = hypot(dx, dy)
        guard length > d else { return p }
        return CGPoint(x: p.x + dx / length * d, y: p.y + dy / length * d)
    }

    static func arrowHead(at tip: CGPoint, from control: CGPoint) -> Path {
        let dx = tip.x - control.x, dy = tip.y - control.y
        let length = max(hypot(dx, dy), 0.001)
        let ux = dx / length, uy = dy / length
        let l: CGFloat = 12, w: CGFloat = 6.5
        var path = Path()
        path.move(to: tip)
        path.addLine(to: CGPoint(x: tip.x - ux * l - uy * w, y: tip.y - uy * l + ux * w))
        path.addLine(to: CGPoint(x: tip.x - ux * l + uy * w, y: tip.y - uy * l - ux * w))
        path.closeSubpath()
        return path
    }
}

// MARK: - Team colour on screen

extension GameTeam {
    /// The team's colour as the live screen draws it: a black team is light
    /// grey in dark mode and a white team mid-grey in light mode (November
    /// 2026 — the black team's rows, points and score vanished in dark mode).
    func displayColor(for scheme: ColorScheme) -> Color {
        let hex = colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        guard hex.count == 6, Scanner(string: hex).scanHexInt64(&value) else { return Color(hex: colorHex) }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if scheme == .dark && luminance < 0.18 { return Color(white: 0.78) }
        if scheme == .light && luminance > 0.85 { return Color(white: 0.45) }
        return Color(hex: colorHex)
    }
}
