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

    init(sessionId: UUID, start: Date, cameraName: String = "", clockOffset: Double = 0,
         settings: GameFilmSettings = GameFilmSettings(), tracked: Bool? = nil, copiesMade: Bool? = nil) {
        self.sessionId = sessionId
        self.start = start
        self.cameraName = cameraName
        self.clockOffset = clockOffset
        self.settings = settings
        self.tracked = tracked
        self.copiesMade = copiesMade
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
    }

    /// Where a moment on the scorer's clock falls in the film (seconds).
    func filmTime(of date: Date) -> Double { date.timeIntervalSince(start) }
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
