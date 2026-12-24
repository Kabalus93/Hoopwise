import Foundation

// GAME HIGHLIGHTS (17 Dec 2026 — the game camera; Models/GameFilm.swift says
// how a game film knows its time). Pure: the session's games and the film's
// `game` section in, markers and highlight cuts out.
//
// THE RULES
// · Every stat logged on the live screen is a MARKER at `at − film start`.
// · Baskets, steals and blocks are HIGHLIGHTS. Rebounds, misses, turnovers
//   and fouls are markers only.
// · A clip runs from `lead` s before the tap to `tail` s after it. Highlights
//   of the same team one after another within `lead` s are ONE clip (a steal
//   then the basket it led to), at most 25 s, credited to everyone in it
//   (scorer, passer, stealer, blocker — never the player who lost the ball).
// · AUTO cuts keep a deterministic id (GameFilmKeys.cutId — the film and the
//   clip's first stat), so working them out again on any device agrees. A
//   cut the coach moved (`edited`) stays as he left it; a stat taken back
//   takes its clip out (unless edited).
// · CHECK THESE: stats moved earlier by hand, stats logged in a burst (three
//   or more within 6 s: catching up, so the later ones are late), and stats
//   that fall outside the film.

/// "It happened earlier" — the choices the live screen and the history offer.
enum GameFilmEarlier {
    static let choices = [10, 20, 30]
}

/// One logged stat, placed in a film.
struct GameFilmEvent: Hashable, Identifiable {
    /// The stat's key (its `basketId` — unique per logged stat).
    let key: String
    let gameId: UUID
    let gameNumber: Int
    let action: GameStatAction
    /// Seconds into the film (outside 0…duration when the camera missed it).
    let time: Double

    var id: String { key }
    var kind: GameStatAction.Kind { action.kind }
    var teamId: UUID { action.teamId }

    var isHighlight: Bool {
        switch action.kind {
        case .points, .steal, .block: return true
        default: return false
        }
    }

    /// Who it is credited to in a highlight.
    var credited: [UUID] {
        switch action.kind {
        case .points: return [action.playerId] + (action.assistId.map { [$0] } ?? [])
        case .steal, .block: return [action.playerId]
        default: return []
        }
    }

    /// Everyone it names (for filtering by athlete).
    var named: [UUID] {
        [action.playerId] + [action.assistId, action.counterpartId].compactMap { $0 }
    }
}

enum GameHighlights {
    /// A burst: this many stats within `burstWindow` seconds.
    static let burstCount = 3
    static let burstWindow = 6.0
    /// The session reel's length, in clips.
    static let reelLength = 12

    /// Why a stat is on the "check these" list.
    enum Check: Hashable {
        case movedEarlier(Int)
        case catchingUp
        case outsideFilm
    }

    /// A highlight as worked out: the clip and the stats in it.
    struct Planned: Hashable {
        let id: UUID
        let events: [GameFilmEvent]
        let start: Double
        let end: Double
        let players: [UUID]
        let score: Int
        let createdAt: Date
    }

    // MARK: Markers

    /// Every stat of the session's games, placed in the film, in time order.
    static func events(_ info: GameFilmInfo, games: [SessionGame]) -> [GameFilmEvent] {
        var out: [GameFilmEvent] = []
        for game in games {
            for action in game.events ?? [] {
                let second: Double
                if let sequence = info.sequence {
                    if let live = sequence.liveGame {
                        guard game.id == live, let t = sequence.position(of: action.at) else { continue }
                        second = t
                    } else {
                        guard let record = game.film, record.filmId == sequence.id else { continue }
                        second = FilmScoring.time(of: action, in: record)
                    }
                } else {
                    guard game.film?.continuousTimeline != true else { continue }
                    second = info.filmTime(of: action.at)
                }
                let event = GameFilmEvent(key: action.basketId.uuidString, gameId: game.id, gameNumber: game.gameNumber,
                                          action: action, time: second)
                out.append(event)
            }
        }
        out.sort { (a: GameFilmEvent, b: GameFilmEvent) -> Bool in
            a.time == b.time ? a.key < b.key : a.time < b.time
        }
        return out
    }

    static func inFilm(_ event: GameFilmEvent, duration: Double) -> Bool {
        event.time >= 0 && (duration <= 0 || event.time <= duration)
    }

    /// The stats to look at again, by key.
    static func checks(_ events: [GameFilmEvent], duration: Double) -> [String: Check] {
        var out: [String: Check] = [:]
        let byTime = events.sorted { (a: GameFilmEvent, b: GameFilmEvent) -> Bool in
            a.action.at == b.action.at ? a.key < b.key : a.action.at < b.action.at
        }
        for i in byTime.indices {
            let event = byTime[i]
            if !inFilm(event, duration: duration) { out[event.key] = .outsideFilm; continue }
            if let moved = event.action.movedEarlier, moved > 0 { out[event.key] = .movedEarlier(moved); continue }
            // The later stats of a burst were probably logged late.
            var before = 0
            for j in byTime.indices where j < i {
                let gap: TimeInterval = event.action.at.timeIntervalSince(byTime[j].action.at)
                if gap <= burstWindow { before += 1 }
            }
            if before + 1 >= burstCount { out[event.key] = .catchingUp }
        }
        return out
    }

    // MARK: Highlights

    static func plan(filmId: UUID, info: GameFilmInfo, duration: Double, games: [SessionGame]) -> [Planned] {
        let lead = max(0, info.settings.lead), tail = max(0, info.settings.tail)
        let highlights = events(info, games: games).filter { $0.isHighlight && inFilm($0, duration: duration) }
        let joins = info.sequence?.joins ?? []
        let closing = closingBaskets(games)
        var groups: [[GameFilmEvent]] = []
        for event in highlights {
            if let last = groups.last?.last, last.teamId == event.teamId, last.gameId == event.gameId,
               !joins.contains(where: { $0 > last.time && $0 <= event.time }),
               event.time - last.time <= lead {
                groups[groups.count - 1].append(event)
            } else {
                groups.append([event])
            }
        }
        return groups.compactMap { group in
            guard let first = group.first, let last = group.last else { return nil }
            var end = last.time + tail
            var start = first.time - lead
            if let prior = joins.last(where: { $0 <= first.time }) { start = max(start, prior) }
            if let next = joins.first(where: { $0 > last.time }) { end = min(end, next) }
            if end - start > GameFilmKeys.longest { start = end - GameFilmKeys.longest }
            start = max(0, start)
            if duration > 0 { end = min(duration, end) }
            guard end - start >= GameFilmKeys.shortest else { return nil }
            var seen = Set<UUID>()
            let players = group.flatMap(\.credited).filter { seen.insert($0).inserted }.sorted { $0.uuidString < $1.uuidString }
            return Planned(id: GameFilmKeys.cutId(film: filmId, event: first.key), events: group,
                           start: start, end: end, players: players,
                           score: score(group, closing: closing),
                           createdAt: info.effectiveStart.addingTimeInterval(first.time))
        }
    }

    /// How much a highlight is worth in the session reel.
    static func score(_ group: [GameFilmEvent], closing: Set<String>) -> Int {
        var total = 0
        var basket = false, defence = false
        for event in group {
            switch event.kind {
            case .points(let n):
                basket = true
                total += 2 + (n >= 3 ? 1 : 0) + (event.action.assistId != nil ? 1 : 0)
                if closing.contains(event.key) { total += 2 }
            case .steal, .block:
                defence = true
                total += 2
            default: break
            }
        }
        return total + (basket && defence ? 2 : 0)
    }

    /// The last basket of each game decided by a basket or less.
    static func closingBaskets(_ games: [SessionGame]) -> Set<String> {
        var out = Set<String>()
        for game in games {
            let scores = game.teamScores.values.sorted(by: >)
            guard scores.count >= 2, scores[0] - scores[1] <= max(1, game.basketValue),
                  let last = (game.events ?? []).last(where: { if case .points = $0.kind { return true } else { return false } })
            else { continue }
            out.insert(last.basketId.uuidString)
        }
        return out
    }

    /// The film's cuts with the highlights worked out again: new ones added,
    /// untouched ones following the stats, ones whose stat is gone removed;
    /// the coach's own cuts and the ones he moved stay. Nil = nothing changes.
    static func reconcile(_ film: StudyFilm, games: [SessionGame]) -> [FilmCut]? {
        guard let info = film.game else { return nil }
        let planned = plan(filmId: film.id, info: info, duration: film.duration, games: games)
        let existing = Dictionary(film.cuts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let own = film.cuts.filter { !$0.isAuto }
        var autos: [FilmCut] = film.cuts.filter { $0.isAuto && $0.edited == true }
        let kept = Set(autos.map(\.id))
        let hidden = Set(info.hidden ?? [])
        for p in planned where !kept.contains(p.id) && !hidden.contains(p.events.first?.key ?? "") {
            var cut = existing[p.id] ?? FilmCut(id: p.id, name: "", start: p.start, end: p.end, createdAt: p.createdAt,
                                                auto: true)
            cut.start = p.start
            cut.end = p.end
            cut.event = p.events.first?.key
            cut.players = p.players
            cut.auto = true
            cut.createdAt = p.createdAt
            autos.append(cut)
        }
        let out = own + autos.sorted { $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start < $1.start }
        return out == film.cuts ? nil : out
    }

    /// The session reel: the best highlights, in the order they happened.
    static func reelCuts(_ film: StudyFilm, games: [SessionGame], limit: Int = reelLength) -> [FilmCut] {
        guard let info = film.game else { return [] }
        let planned = plan(filmId: film.id, info: info, duration: film.duration, games: games)
        let score = Dictionary(planned.map { ($0.id, $0.score) }, uniquingKeysWith: { a, _ in a })
        let autos = film.cuts.filter(\.isAuto)
        let best = autos.sorted { (score[$0.id] ?? 1, $1.start) > (score[$1.id] ?? 1, $0.start) }.prefix(limit)
        return best.sorted { $0.start < $1.start }
    }

    /// An athlete's highlights in a film.
    static func cuts(of athlete: UUID, in film: StudyFilm) -> [FilmCut] {
        film.cuts.filter { $0.isAuto && ($0.players ?? []).contains(athlete) }.sorted { $0.start < $1.start }
    }

    // MARK: Words

    /// What a highlight shows: "Chén Lín 2 pts · ast Wú Hào → …".
    static func title(of cut: FilmCut, in film: StudyFilm, games: [SessionGame], chinese: Bool,
                      name: (UUID) -> String) -> String {
        if let own = cut.trimmedName { return own }
        guard let info = film.game else { return chinese ? "片段" : "Clip" }
        let all = plan(filmId: film.id, info: info, duration: film.duration, games: games)
        if let p = all.first(where: { $0.id == cut.id }) {
            return p.events.map { describe($0.action, chinese: chinese, name: name) }.joined(separator: " → ")
        }
        if let key = cut.event, let event = events(info, games: games).first(where: { $0.key == key }) {
            return describe(event.action, chinese: chinese, name: name)
        }
        return chinese ? "精彩片段" : "Highlight"
    }

    static func describe(_ action: GameStatAction, chinese: Bool, name: (UUID) -> String) -> String {
        let who = name(action.playerId)
        switch action.kind {
        case .points(let n):
            let assist = action.assistId.map { name($0) }
            if chinese { return "\(who) 得\(n)分" + (assist.map { "（\($0)助攻）" } ?? "") }
            return "\(who) \(n) pt\(n == 1 ? "" : "s")" + (assist.map { " · ast \($0)" } ?? "")
        case .steal: return chinese ? "\(who) 抢断" : "Steal \(who)"
        case .block: return chinese ? "\(who) 盖帽" : "Block \(who)"
        case .rebound: return chinese ? "\(who) 篮板" : "Rebound \(who)"
        case .miss: return chinese ? "\(who) 投篮未中" : "Miss \(who)"
        case .turnover: return chinese ? "\(who) 失误" : "Turnover \(who)"
        case .foul: return chinese ? "\(who) 犯规" : "Foul \(who)"
        }
    }

    static func checkText(_ check: Check, chinese: Bool) -> String {
        switch check {
        case .movedEarlier(let s): return chinese ? "已手动提前 \(s) 秒" : "Moved \(s) s earlier by hand"
        case .catchingUp: return chinese ? "连续记录，可能记晚了" : "Logged in a burst — maybe late"
        case .outsideFilm: return chinese ? "不在录像里" : "Not on the film"
        }
    }
}

extension SessionGame {
    /// Moves a logged stat back by `seconds` ("it happened earlier").
    mutating func moveEarlier(event key: String, seconds: Int) {
        guard seconds > 0, var list = events,
              let i = list.firstIndex(where: { $0.basketId.uuidString == key }) else { return }
        list[i].at = list[i].at.addingTimeInterval(-Double(seconds))
        list[i].movedEarlier = (list[i].movedEarlier ?? 0) + seconds
        events = list
    }
}

nonisolated enum HighlightKind: String, CaseIterable, Codable, Hashable, Sendable {
    case scoring, assists, steals, blocks, moves

    func title(_ zh: Bool) -> String {
        switch self {
        case .scoring: zh ? "得分" : "Scoring"
        case .assists: zh ? "助攻" : "Assists"
        case .steals: zh ? "抢断" : "Steals"
        case .blocks: zh ? "盖帽" : "Blocks"
        case .moves: zh ? "其他精彩动作" : "Other highlights"
        }
    }
}

/// A possession may include several actions. Classify each participant
/// separately, using the underlying events even when the coach renames a cut.
struct HighlightIndex {
    private var actionsByCut: [UUID: [GameStatAction]] = [:]
    private var roles: [UUID: [UUID: Set<HighlightKind>]] = [:]

    init(films: [StudyFilm], games: [SessionGame]) {
        for film in films {
            guard let info = film.game else { continue }
            let plans = GameHighlights.plan(filmId: film.id, info: info, duration: film.duration, games: games)
            let planned = Dictionary(plans.map { ($0.id, $0.events.map(\.action)) }, uniquingKeysWith: { first, _ in first })
            let unmatched = film.cuts.contains { $0.event != nil && planned[$0.id] == nil }
            let events = unmatched ? GameHighlights.events(info, games: games) : []
            let fallback = Dictionary(events.map { ($0.key, [$0.action]) }, uniquingKeysWith: { first, _ in first })
            for cut in film.cuts where cut.review == nil {
                let actions = planned[cut.id] ?? cut.event.flatMap { fallback[$0] } ?? []
                actionsByCut[cut.id] = actions
                roles[cut.id] = Self.credits(actions, manual: cut.credits ?? [])
            }
        }
    }

    func title(_ cut: FilmCut, chinese: Bool, name: (UUID) -> String) -> String {
        if let own = cut.trimmedName { return own }
        guard let actions = actionsByCut[cut.id], !actions.isEmpty else { return chinese ? "精彩片段" : "Highlight" }
        return actions.map { GameHighlights.describe($0, chinese: chinese, name: name) }.joined(separator: " → ")
    }

    static func credits(_ actions: [GameStatAction], manual: [FilmCredit]) -> [UUID: Set<HighlightKind>] {
        var result: [UUID: Set<HighlightKind>] = [:]
        for a in actions {
            switch a.kind {
            case .points:
                result[a.playerId, default: []].insert(.scoring)
                if let id = a.assistId { result[id, default: []].insert(.assists) }
            case .steal: result[a.playerId, default: []].insert(.steals)
            case .block: result[a.playerId, default: []].insert(.blocks)
            default: break
            }
        }
        for credit in manual {
            let kind: HighlightKind = switch credit.act {
            case .one, .two, .three: .scoring
            case .assist: .assists
            case .move: .moves
            }
            result[credit.player, default: []].insert(kind)
        }
        return result
    }

    func kinds(_ play: GamePlay, player: UUID?) -> Set<HighlightKind> {
        var result: Set<HighlightKind> = []
        for angle in play.angles {
            guard let map = roles[angle.cut.id] else { continue }
            if let player { result.formUnion(map[player] ?? []) }
            else { for set in map.values { result.formUnion(set) } }
        }
        return result.isEmpty ? [.moves] : result
    }
}
