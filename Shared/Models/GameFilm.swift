import Foundation
import CryptoKit

// THE GAME CAMERA'S FILM (17 Dec 2026, Luther: "one recording on the xbotgo
// and the other one in the coach's hand to keep score and they sync time
// together later to know who scored and clip highlights").
//
// A game film is an ordinary Film Study film (StudyFilm, kind .game — a video
// NAMED in Photos, never copied) with a `game` section saying which session it
// filmed and WHEN ITS FIRST FRAME WAS TAKEN ON THE SCORER'S CLOCK. Every stat
// logged on the scorer's live screen carries the moment it was logged
// (GameStatAction.at, since 6 Dec 2026), so a stat's place in the film is
// `at − start`. From that the highlights are CUTS of the film (FilmCut):
// · a clip starts `lead` seconds before the tap and ends `tail` after it (the
//   coach taps late: he looks down, finds the player, makes sure);
// · a steal or block followed within the lead by a basket of the same team
//   is ONE clip, credited to everyone in it;
// · AUTO cuts have DETERMINISTIC ids (film + the first event's key), so any
//   device that works them out again agrees and nothing is duplicated; a cut
//   the coach moved (`edited`) is never worked out again.
// · An athlete's highlights are the auto cuts naming them (`players`) —
//   derived, not stored on the athlete (Linked clips, the default). In
//   Copies mode each of those cuts is also exported into the athlete's
//   media, through Film Study's own athlete filing.
//
// No schema change: all of it rides the film record's JSON (SDDrillMedia
// caption) and the games JSON.

/// How an athlete's game highlights are kept.
nonisolated enum GameHighlightsMode: String, Codable, CaseIterable, Sendable {
    /// One film in Photos; the clips point into it (a file only when shared).
    case linked
    /// Every clip also saved into Photos and the athlete's media.
    case copies
}

/// What the camera records.
nonisolated enum GameCameraScope: String, Codable, CaseIterable, Sendable {
    /// From the first game's live screen to the last game's end.
    case games
    /// The whole session.
    case session
}

/// The clip window and the highlights mode a film was cut with.
nonisolated struct GameFilmSettings: Codable, Hashable, Sendable {
    /// Seconds before a tap a clip starts.
    var lead: Double = 12
    /// Seconds after it ends.
    var tail: Double = 3
    var highlights: GameHighlightsMode = .linked

    init(lead: Double = 12, tail: Double = 3, highlights: GameHighlightsMode = .linked) {
        self.lead = lead
        self.tail = tail
        self.highlights = highlights
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lead = (try? c.decodeIfPresent(Double.self, forKey: .lead)) ?? 12
        tail = (try? c.decodeIfPresent(Double.self, forKey: .tail)) ?? 3
        highlights = (try? c.decodeIfPresent(GameHighlightsMode.self, forKey: .highlights)) ?? .linked
    }
}

/// What makes a film a game film.
nonisolated struct GameFilmInfo: Codable, Hashable, Sendable {
    var sessionId: UUID
    /// The film's first frame, on the SCORER's clock.
    var start: Date
    /// The device that filmed it.
    var cameraName: String = ""
    /// Scorer's clock minus the camera's, as measured when they connected
    /// (0 when the camera filmed alone).
    var clockOffset: Double = 0
    var settings = GameFilmSettings()
    /// The gimbal tracked the play.
    var tracked: Bool?
    /// Copies mode: the athletes' copies were made.
    var copiesMade: Bool?
    /// Highlights the coach took out (their first stat's key): never cut again.
    var hidden: [String]?
    /// MULTICAM (17 Dec 2026): where this camera stood. Nil = a film from
    /// before angles (read as the gimbal: it was the only camera).
    var angle: GameCameraAngle?
    /// Seconds added to `start` after it was worked out (lined up by sound or
    /// by hand against another angle). Nil = as the clock said.
    var alignment: Double?
    /// How the film is lined up with the game: "clock" · "sound" · "hand" ·
    /// "date" (only the video's own date — no clock was measured).
    var alignedBy: String?
    var sequence: FilmSequence?

    init(sessionId: UUID, start: Date, cameraName: String = "", clockOffset: Double = 0,
         settings: GameFilmSettings = GameFilmSettings(), tracked: Bool? = nil, copiesMade: Bool? = nil,
         angle: GameCameraAngle? = nil, alignedBy: String? = nil) {
        self.sessionId = sessionId
        self.start = start
        self.cameraName = cameraName
        self.clockOffset = clockOffset
        self.settings = settings
        self.tracked = tracked
        self.copiesMade = copiesMade
        self.angle = angle
        self.alignedBy = alignedBy
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try c.decode(UUID.self, forKey: .sessionId)
        start = try c.decode(Date.self, forKey: .start)
        cameraName = (try? c.decodeIfPresent(String.self, forKey: .cameraName)) ?? ""
        clockOffset = (try? c.decodeIfPresent(Double.self, forKey: .clockOffset)) ?? 0
        settings = (try? c.decodeIfPresent(GameFilmSettings.self, forKey: .settings)) ?? GameFilmSettings()
        tracked = try? c.decodeIfPresent(Bool.self, forKey: .tracked)
        copiesMade = try? c.decodeIfPresent(Bool.self, forKey: .copiesMade)
        hidden = try? c.decodeIfPresent([String].self, forKey: .hidden)
        angle = try? c.decodeIfPresent(GameCameraAngle.self, forKey: .angle)
        alignment = try? c.decodeIfPresent(Double.self, forKey: .alignment)
        sequence = try? c.decodeIfPresent(FilmSequence.self, forKey: .sequence)
        alignedBy = try? c.decodeIfPresent(String.self, forKey: .alignedBy)
    }

    /// The film's first frame on the scorer's clock, with any line-up applied.
    var effectiveStart: Date { start.addingTimeInterval(alignment ?? 0) }

    /// Where a moment on the scorer's clock falls in the film (seconds).
    func filmTime(of date: Date) -> Double { date.timeIntervalSince(effectiveStart) }

    /// The angle, a film from before angles counting as the gimbal.
    var cameraAngle: GameCameraAngle { angle ?? GameCameraAngle(mount: .gimbal) }

    /// The clock was never measured: only the video's own date placed it.
    var needsLineUp: Bool { alignedBy == "date" }
}

/// WHERE A CAMERA STANDS (17 Dec 2026, Luther: "for the location of the
/// second phone, let that be a quick setup when starting game recording. it
/// might even be handheld"). Asked on the camera phone when Game Camera opens;
/// the iPad can change it. It names the camera everywhere ("Gimbal",
/// "Corner", "Handheld · Mike") — `UIDevice.name` is just "iPhone".
nonisolated struct GameCameraAngle: Codable, Hashable, Sendable {
    enum Mount: String, Codable, CaseIterable, Sendable {
        /// On the Chameleon: follows the play.
        case gimbal
        case tripod
        case handheld
    }

    enum Place: String, Codable, CaseIterable, Sendable {
        case sideline
        case corner
        /// Behind the basket.
        case baseline
        case other
    }

    var mount: Mount = .tripod
    /// Where a tripod stands (nil = not said).
    var place: Place?
    /// The words for "Other".
    var note: String?
    /// Who is filming ("Filmed by Mike").
    var by: String?
    /// Answered on the phone or the iPad (false / nil = the camera's guess).
    var confirmed: Bool?

    init(mount: Mount = .tripod, place: Place? = nil, note: String? = nil, by: String? = nil, confirmed: Bool? = nil) {
        self.mount = mount
        self.place = place
        self.note = note
        self.by = by
        self.confirmed = confirmed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mount = (try? c.decodeIfPresent(Mount.self, forKey: .mount)) ?? .tripod
        place = try? c.decodeIfPresent(Place.self, forKey: .place)
        note = try? c.decodeIfPresent(String.self, forKey: .note)
        by = try? c.decodeIfPresent(String.self, forKey: .by)
        confirmed = try? c.decodeIfPresent(Bool.self, forKey: .confirmed)
    }

    /// Which angle a highlight plays from first: gimbal, then tripod, then
    /// handheld.
    var rank: Int {
        switch mount {
        case .gimbal: return 0
        case .tripod: return 1
        case .handheld: return 2
        }
    }

    var isAnswered: Bool { confirmed == true }

    func label(chinese: Bool) -> String {
        let base: String
        switch mount {
        case .gimbal: base = chinese ? "云台" : "Gimbal"
        case .handheld: base = chinese ? "手持" : "Handheld"
        case .tripod:
            switch place {
            case .sideline: base = chinese ? "边线" : "Sideline"
            case .corner: base = chinese ? "角落" : "Corner"
            case .baseline: base = chinese ? "篮下底线" : "Baseline"
            case .other:
                let words = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                base = words.isEmpty ? (chinese ? "三脚架" : "Tripod") : words
            case nil: base = chinese ? "三脚架" : "Tripod"
            }
        }
        let who = by?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return who.isEmpty ? base : base + " · " + who
    }

    /// The camera's guess before anyone answers.
    static func guess(gimbalConnected: Bool) -> GameCameraAngle {
        GameCameraAngle(mount: gimbalConnected ? .gimbal : .tripod)
    }

    private static let key = "gameCamera.angle"

    /// The last answer on this phone (asked again, preselected).
    static func remembered(_ defaults: UserDefaults = .standard) -> GameCameraAngle? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(GameCameraAngle.self, from: data)
    }

    func remember(_ defaults: UserDefaults = .standard) {
        var kept = self
        kept.confirmed = nil
        if let data = try? JSONEncoder().encode(kept) { defaults.set(data, forKey: Self.key) }
    }
}

nonisolated enum GameFilmKeys {
    /// The longest a highlight clip runs.
    static let longest = 25.0
    /// The shortest worth keeping.
    static let shortest = 2.0

    /// An auto cut's id: the same on every device for the same film and play.
    static func cutId(film: UUID, event: String) -> UUID {
        let digest = SHA256.hash(data: Data("gamefilm|\(film.uuidString)|\(event)".utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50   // version 5-style
        bytes[8] = (bytes[8] & 0x3F) | 0x80   // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// Only references are stored. No second movie is exported.
nonisolated struct FilmSourcePart: Codable, Hashable, Sendable {
    let source: UUID
    let media: VaultPhoto
    let duration: Double
}

nonisolated struct FilmSequence: Codable, Hashable, Sendable {
    struct Part: Codable, Hashable, Sendable {
        let source: UUID
        let date: Date
        let duration: Double
    }
    let id: UUID
    let parts: [Part]
    var liveGame: UUID?
    var correction: Double = 0

    var duration: Double { parts.reduce(0) { $0 + $1.duration } }
    var joins: [Double] {
        var offset = 0.0
        return parts.dropLast().map { offset += $0.duration; return offset }
    }

    /// Recording gaps have no corresponding frame. Never snap a missing play to a join.
    func position(of date: Date) -> Double? {
        var offset = 0.0
        for part in parts {
            let time = date.timeIntervalSince(part.date) + correction
            if time >= 0 && time < part.duration { return offset + time }
            offset += part.duration
        }
        return nil
    }

    /// An end exactly at a join belongs to the previous shot, a start to the next.
    func recordedDate(at position: Double, ending: Bool = false) -> Date? {
        var time = position
        for part in parts {
            if time >= 0 && (time < part.duration || (ending && time == part.duration)) {
                return part.date.addingTimeInterval(time)
            }
            time -= part.duration
        }
        return nil
    }

    func correction(for event: Date, at position: Double) -> Double? {
        var remaining = position
        for part in parts {
            if remaining >= 0 && remaining < part.duration {
                return remaining - event.timeIntervalSince(part.date)
            }
            remaining -= part.duration
        }
        return nil
    }
}
