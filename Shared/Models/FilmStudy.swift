import Foundation
import Observation

// FILM STUDY (10 Dec 2026, Luther: "change the Player study into Film study …
// where I go to cut and edit film be it for highlight or study. Then after
// cutting the film, I can associate it to a player that I'm studying … an
// athlete that I coach (then it would go into the athletes media vault) … a
// play or a drill … (then it goes and is saved into the play or drill's media
// slot)". Design agreed on the canvas claude.ai/artifact/Wnby2ntSjGAoDtoAoMNB8E).
//
// STEP 1: films and the cutting screen. A FILM is a video NAMED in the coach's
// Photos library (never copied — iCloud Photos carries it), with a title, a
// kind (game, player, practice, reference) and the CUTS made from it. A cut is
// an in and an out point, a name, the places it is FILED under (tags) and,
// optionally, a result. Filing happens as the cut is saved:
// · a play, a drill, a player you study → a LINKED clip: the same SessionClip
//   their pages already show (the film + this cut's trim), id = the cut's, so
//   changing the cut changes it there and removing the tag takes it out;
// · an athlete → a COPY: the cut exported as a new video in Photos ›
//   Hoopsidian › <athlete>, filed in their media vault. It stays as it was
//   made (the agreed "Copy · stays as sent"); removing the tag or the cut
//   leaves it in their media.
// The RESULT (make, miss, turnover, foul) is a tag for finding clips later —
// never linked to the box score.
//
// WHERE IT IS KEPT, with no schema change (rule 5): ONE SDDrillMedia row a
// film with no drill — `kindRaw` "studyFilm", the film as JSON in `caption`
// ("hoopwise-film:" + base64). The idiom of PlayerStudy and PlayFootage:
// media rows are only read through their drill, so no older screen lists it.

/// What a film is.
nonisolated enum FilmKind: String, Codable, CaseIterable, Sendable {
    case game, player, practice, reference

    func title(chinese: Bool) -> String {
        switch self {
        case .game: return chinese ? "比赛" : "Game"
        case .player: return chinese ? "球员" : "Player"
        case .practice: return chinese ? "训练" : "Practice"
        case .reference: return chinese ? "参考" : "Reference"
        }
    }
}

/// How a cut play ended — a tag for finding clips, not a stat.
nonisolated enum FilmResult: String, Codable, CaseIterable, Sendable {
    case make, miss, turnover, foul

    func title(chinese: Bool) -> String {
        switch self {
        case .make: return chinese ? "命中" : "Make"
        case .miss: return chinese ? "未中" : "Miss"
        case .turnover: return chinese ? "失误" : "TO"
        case .foul: return chinese ? "犯规" : "Foul"
        }
    }
}

/// What a player did in a clip of a game film (19 Dec 2026, Luther: the new
/// clip card shows "the players marked present … tapping on one of them
/// opens … attribute a basket (1, 2, 3), an assist or a highlight move").
/// A tag for the player's highlights — never written into the box score
/// (scoring from film does that).
nonisolated enum FilmCreditAct: String, Codable, CaseIterable, Sendable {
    case one, two, three, assist, move

    /// A basket's points (nil: an assist or a move).
    var points: Int? {
        switch self {
        case .one: return 1
        case .two: return 2
        case .three: return 3
        case .assist, .move: return nil
        }
    }

    /// The menu's words.
    func title(chinese: Bool) -> String {
        switch self {
        case .one: return chinese ? "罚球 1 分" : "Basket · 1 pt"
        case .two: return chinese ? "投篮 2 分" : "Basket · 2 pts"
        case .three: return chinese ? "三分 3 分" : "Basket · 3 pts"
        case .assist: return chinese ? "助攻" : "Assist"
        case .move: return chinese ? "精彩动作" : "Highlight move"
        }
    }

    /// The bubble's badge.
    var badge: String {
        switch self {
        case .one: return "1"
        case .two: return "2"
        case .three: return "3"
        case .assist: return "A"
        case .move: return "★"
        }
    }

    var symbol: String {
        switch self {
        case .one: return "1.circle"
        case .two: return "2.circle"
        case .three: return "3.circle"
        case .assist: return "arrow.turn.up.right"
        case .move: return "star"
        }
    }
}

/// One player's part in a clip.
nonisolated struct FilmCredit: Codable, Hashable, Sendable {
    var player: UUID
    var act: FilmCreditAct
}

/// A place a cut is filed under.
nonisolated struct FilmTag: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case play, athlete, drill, study
    }

    var kind: Kind
    /// The play's plan key; the athlete's, drill's or studied player's id.
    var ref: String
    /// The studied player's aspect the clip goes into.
    var aspect: UUID?
    /// The name when it was tagged — shown if the place is gone.
    var label: String
    /// An athlete's copy, once it is in their media.
    var copy: VaultPhoto?

    var id: String { kind.rawValue + "|" + ref + "|" + (aspect?.uuidString ?? "") }

    var uuid: UUID? { UUID(uuidString: ref) }

    /// The same place (a play's key matched within a millisecond).
    func sameTarget(as other: FilmTag) -> Bool {
        guard kind == other.kind, aspect == other.aspect else { return false }
        return kind == .play ? PlayFootage.sameKey(ref, other.ref) : ref == other.ref
    }

    /// Filed as a linked clip (plays, drills, studied players), not a copy.
    var isLinked: Bool { kind != .athlete }
}

/// One clip cut from a film.
nonisolated struct FilmCut: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String = ""
    /// In and out, seconds from the film's start.
    var start: Double
    var end: Double
    var tags: [FilmTag] = []
    var result: FilmResult?
    var createdAt = Date()
    /// GAME FILM (17 Dec 2026 — Models/GameFilm.swift): a highlight worked
    /// out from the stats logged during the game. `event` = the key of the
    /// first stat it shows, `players` = who it is credited to, `auto` = made
    /// by the app, `edited` = the coach moved it since (never redone).
    /// Optional keys, written only when set.
    var event: String?
    var players: [UUID]?
    var auto: Bool?
    var edited: Bool?
    /// MULTICAM (17 Dec 2026, GameAngles): the coach picked this angle for
    /// the play (nil = the app picks).
    var angleChosen: Bool?
    /// A cut by hand on a game film: who did what (FilmCredits). `players`
    /// follows it, so the clip is that player's highlight. Optional key.
    var credits: [FilmCredit]?
    /// A separate coaching cut references the same footage without scoring a play.
    var review: FilmReview?

    init(id: UUID = UUID(), name: String = "", start: Double, end: Double, tags: [FilmTag] = [],
         result: FilmResult? = nil, createdAt: Date = Date(), event: String? = nil, players: [UUID]? = nil,
         auto: Bool? = nil, edited: Bool? = nil) {
        self.id = id
        self.name = name
        self.start = start
        self.end = end
        self.tags = tags
        self.result = result
        self.createdAt = createdAt
        self.event = event
        self.players = players
        self.auto = auto
        self.edited = edited
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        start = (try? c.decodeIfPresent(Double.self, forKey: .start)) ?? 0
        end = (try? c.decodeIfPresent(Double.self, forKey: .end)) ?? 0
        tags = (try? c.decodeIfPresent([FilmTag].self, forKey: .tags)) ?? []
        result = try? c.decodeIfPresent(FilmResult.self, forKey: .result)
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date(timeIntervalSince1970: 0)
        event = try? c.decodeIfPresent(String.self, forKey: .event)
        players = try? c.decodeIfPresent([UUID].self, forKey: .players)
        auto = try? c.decodeIfPresent(Bool.self, forKey: .auto)
        edited = try? c.decodeIfPresent(Bool.self, forKey: .edited)
        angleChosen = try? c.decodeIfPresent(Bool.self, forKey: .angleChosen)
        review = try? c.decodeIfPresent(FilmReview.self, forKey: .review)
        credits = try? c.decodeIfPresent([FilmCredit].self, forKey: .credits)
    }

    var length: Double { max(0, end - start) }

    /// A highlight the app made from the game's stats.
    var isAuto: Bool { auto == true }

    var trimmedName: String? {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// The clip a play, a drill or a studied player keeps for this cut.
    func clip(of film: StudyFilm) -> SessionClip {
        SessionClip(id: id, media: film.media, note: trimmedName, moments: nil, trim: ClipTrim(start: start, end: end))
    }
}

/// A film the coach cuts clips from.
nonisolated struct StudyFilm: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var media: VaultPhoto
    var title: String = ""
    var kind: FilmKind = .game
    /// Seconds, read when it was added (the film's own length).
    var duration: Double = 0
    var cuts: [FilmCut] = []
    var createdAt = Date()
    /// A game camera's film: the session it filmed and when (GameFilm.swift).
    /// Optional key, written only when set.
    var game: GameFilmInfo?

    init(id: UUID = UUID(), media: VaultPhoto, title: String, kind: FilmKind = .game, duration: Double = 0,
         cuts: [FilmCut] = [], createdAt: Date = Date(), game: GameFilmInfo? = nil) {
        self.id = id
        self.media = media
        self.title = title
        self.kind = kind
        self.duration = duration
        self.cuts = cuts
        self.createdAt = createdAt
        self.game = game
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        media = try c.decode(VaultPhoto.self, forKey: .media)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        kind = (try? c.decodeIfPresent(FilmKind.self, forKey: .kind)) ?? .game
        duration = (try? c.decodeIfPresent(Double.self, forKey: .duration)) ?? 0
        cuts = (try? c.decodeIfPresent([FilmCut].self, forKey: .cuts)) ?? []
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date(timeIntervalSince1970: 0)
        game = try? c.decodeIfPresent(GameFilmInfo.self, forKey: .game)
    }

    func cut(_ id: UUID) -> FilmCut? { cuts.first { $0.id == id } }

    /// The cuts in the film's order.
    var cutsInOrder: [FilmCut] { cuts.sorted { $0.start == $1.start ? $0.createdAt < $1.createdAt : $0.start < $1.start } }
}

nonisolated enum FilmStudy {
    /// `SDDrillMedia.kindRaw` of a film's row.
    static let kind = "studyFilm"
    static let prefix = "hoopwise-film:"
    /// The shortest cut: two frames at 30 fps.
    static let shortest = 2.0 / 30

    static func caption(_ film: StudyFilm) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(film) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(caption: String?) -> StudyFilm? {
        guard let caption, caption.hasPrefix(prefix),
              let data = Data(base64Encoded: String(caption.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode(StudyFilm.self, from: data)
    }

    /// The records as listed: one a film (the first given of an id wins —
    /// pass the newest row first), the newest film first.
    static func listed(_ records: [StudyFilm]) -> [StudyFilm] {
        var seen = Set<UUID>()
        return records.filter { seen.insert($0.id).inserted }.sorted { $0.createdAt > $1.createdAt }
    }

    /// The title a new film starts with: its kind and the day it was shot.
    static func defaultTitle(kind: FilmKind, shot: Date?, chinese: Bool) -> String {
        let day = (shot ?? Date()).formatted(.dateTime.day().month(.abbreviated)
            .locale(Locale(identifier: chinese ? "zh_CN" : "en_GB")))
        return chinese ? "\(kind.title(chinese: true))录像 · \(day)" : "\(kind.title(chinese: false)) film · \(day)"
    }

    /// The name a new cut starts with ("Clip 4").
    static func defaultName(after cuts: [FilmCut], chinese: Bool) -> String {
        let n = cuts.count + 1
        return chinese ? "片段 \(n)" : "Clip \(n)"
    }

    /// In and out put in order and inside the film; nil when they leave less
    /// than two frames.
    static func cut(start: Double, end: Double, duration: Double) -> (start: Double, end: Double)? {
        guard start.isFinite, end.isFinite else { return nil }
        let top = duration > 0 ? duration : max(start, end)
        let a = min(max(0, min(start, end)), top)
        let b = min(max(0, max(start, end)), top)
        guard b - a >= shortest else { return nil }
        return (a, b)
    }

    /// The cut set in the film: added, or replacing the one with its id.
    static func setting(_ cut: FilmCut, in film: StudyFilm) -> StudyFilm {
        var out = film
        if let i = out.cuts.firstIndex(where: { $0.id == cut.id }) { out.cuts[i] = cut } else { out.cuts.append(cut) }
        return out
    }

    /// The tags of `new` that `old` did not have, and those it lost.
    static func changes(from old: [FilmTag], to new: [FilmTag]) -> (added: [FilmTag], removed: [FilmTag], kept: [FilmTag]) {
        let added = new.filter { tag in !old.contains { $0.sameTarget(as: tag) } }
        let removed = old.filter { tag in !new.contains { $0.sameTarget(as: tag) } }
        let kept = new.filter { tag in old.contains { $0.sameTarget(as: tag) } }
        return (added, removed, kept)
    }

    /// A tag added once; one for the same place already there is left alone.
    static func adding(_ tag: FilmTag, to tags: [FilmTag]) -> [FilmTag] {
        tags.contains { $0.sameTarget(as: tag) } ? tags : tags + [tag]
    }

    /// The cut's clip set in a list it is filed in: added at the end, or —
    /// when it is there — its trim and footage follow the cut, the moments
    /// marked there stay, and its note follows the cut's name unless it was
    /// written there.
    static func upsert(_ clip: SessionClip, previousName: String?, in clips: [SessionClip]) -> [SessionClip] {
        var out = clips
        guard let i = out.firstIndex(where: { $0.id == clip.id }) else {
            out.append(clip)
            return out
        }
        let current = out[i]
        out[i].media = clip.media
        out[i].trim = clip.trim
        if current.trimmedNote == nil || current.trimmedNote == previousName {
            out[i].note = clip.note
        }
        return out
    }

    /// The cut's clip taken out of a list.
    static func removing(cut id: UUID, from clips: [SessionClip]) -> [SessionClip] {
        clips.filter { $0.id != id }
    }

    /// Every cut filed under a place, newest first, with its film.
    static func cuts(filedUnder kind: FilmTag.Kind, in films: [StudyFilm]) -> [(film: StudyFilm, cut: FilmCut)] {
        films.flatMap { film in film.cuts.filter { $0.tags.contains { $0.kind == kind } }.map { (film, $0) } }
            .sorted { $0.cut.createdAt > $1.cut.createdAt }
    }

    /// How many cuts are filed under each place of a kind (by ref).
    static func counts(of kind: FilmTag.Kind, in films: [StudyFilm]) -> [String: Int] {
        var out: [String: Int] = [:]
        for film in films {
            for cut in film.cuts {
                for tag in cut.tags where tag.kind == kind { out[tag.ref, default: 0] += 1 }
            }
        }
        return out
    }

    /// The newest cuts across every film.
    static func recent(_ films: [StudyFilm], limit: Int = 6) -> [(film: StudyFilm, cut: FilmCut)] {
        Array(films.flatMap { film in film.cuts.map { (film, $0) } }
            .sorted { $0.cut.createdAt > $1.cut.createdAt }
            .prefix(limit))
    }

    /// "0:07.4" under a minute, "12:39.0" or "1:02:10" over.
    static func label(_ seconds: Double) -> String {
        let s = max(0, seconds.isFinite ? seconds : 0)
        if s >= 3600 {
            let total = Int(s)
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return ClipTime.label(s)
    }

    /// A film's length as a card shows it: "42:10".
    static func length(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.isFinite ? seconds : 0).rounded())
        if total >= 3600 { return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60) }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Every film as last read from the store, and the athletes' copies being
/// made — what the Film Study pages read.
@MainActor
@Observable
final class FilmStudyStore {
    static let shared = FilmStudyStore()
    private(set) var films: [StudyFilm] = []
    /// "<cut id>|<athlete id>" while that copy is being made.
    var copying: Set<String> = []
    /// Copies that could not be made, by the same key.
    var failed: Set<String> = []

    private(set) var mediaPlayers = Set<UUID>()
    private(set) var mediaSessions = Set<UUID>()

    func set(_ new: [StudyFilm]) {
        films = new
        var players = Set<UUID>()
        for film in new {
            for cut in film.cuts {
                players.formUnion(cut.players ?? [])
                if let review = cut.review { players.insert(review.player) }
                for tag in cut.tags where tag.kind == .athlete {
                    if let id = tag.uuid { players.insert(id) }
                }
            }
        }
        mediaPlayers = players
        mediaSessions = Set(new.compactMap { $0.game?.sessionId ?? $0.media.sessionId })
    }

    func film(_ id: UUID) -> StudyFilm? { films.first { $0.id == id } }

    static func copyKey(cut: UUID, athlete: String) -> String { cut.uuidString + "|" + athlete }
}

nonisolated struct FilmReview: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case improve, observation
        func title(_ zh: Bool) -> String {
            switch self {
            case .improve: zh ? "待改进" : "To improve"
            case .observation: zh ? "观察记录" : "Observation"
            }
        }
    }

    var player: UUID
    var kind: Kind
    var note: String
    var discussedAt: Date?
    // Older single-clip observations use the cut ID until another example is added.
    var topicID: UUID? = nil

    func cut(start: Double, end: Double, playerName: String, chinese: Bool, updating existing: FilmCut? = nil) -> FilmCut {
        var cut = FilmCut(start: start, end: end)
        if let existing, existing.review != nil { cut = existing }
        cut.name = playerName + " · " + kind.title(chinese)
        cut.start = start
        cut.end = end
        cut.review = self
        return cut
    }
}

nonisolated struct FilmEvidence: Identifiable {
    let film: StudyFilm
    let cut: FilmCut
    var id: UUID { cut.id }
    var date: Date { film.game?.start ?? film.createdAt }

    static func sessionClips(_ films: [StudyFilm]) -> [Self] {
        films.flatMap { film in
            film.cuts.filter { $0.review != nil || $0.isAuto || !($0.players ?? []).isEmpty }
                .map { Self(film: film, cut: $0) }
        }
    }
}

nonisolated struct ReviewTopic: Identifiable {
    let id: UUID
    let review: FilmReview
    var clips: [FilmEvidence]

    static func list(_ films: [StudyFilm], player: UUID? = nil, session: UUID? = nil) -> [Self] {
        var groups: [UUID: Self] = [:]
        for film in films where session == nil || film.game?.sessionId == session {
            for cut in film.cuts {
                guard let review = cut.review, player == nil || review.player == player else { continue }
                let id = review.topicID ?? cut.id
                let item = FilmEvidence(film: film, cut: cut)
                if var group = groups[id] {
                    guard group.review.player == review.player else { continue }
                    group.clips.append(item)
                    // Any new, undiscussed example brings the point back to the coach.
                    if group.review.discussedAt != nil && review.discussedAt == nil {
                        group = Self(id: id, review: review, clips: group.clips)
                    }
                    groups[id] = group
                } else {
                    groups[id] = Self(id: id, review: review, clips: [item])
                }
            }
        }
        return groups.values.map { group in
            var result = group
            result.clips.sort {
                if $0.date != $1.date { return $0.date > $1.date }
                if $0.cut.start != $1.cut.start { return $0.cut.start < $1.cut.start }
                return $0.id.uuidString < $1.id.uuidString
            }
            return result
        }.sorted {
            let a = $0.clips.first?.date ?? .distantPast, b = $1.clips.first?.date ?? .distantPast
            if a != b { return a > b }
            return ($0.clips.first?.cut.start ?? 0) < ($1.clips.first?.cut.start ?? 0)
        }
    }

    var attachment: FilmReview {
        var value = review
        value.topicID = id
        value.discussedAt = nil
        return value
    }
}
