import Foundation

// THE GAME CAMERA'S CONVERSATION (17 Dec 2026). The iPhone on the gimbal is
// the CAMERA, the iPad in the coach's hand the SCORER; they talk over the
// local network (MultipeerConnectivity — Hoopwise/Services/GameCamera/
// GameCameraLink.swift). Pure: the messages, the settings and the clock maths.
//
// THE CLOCK. Every stat is stamped with the scorer's clock; the film's first
// frame with the camera's. On connecting, the scorer pings the camera eight
// times; each ping gives (sent, the camera's clock when it answered, back).
// The camera's clock is ahead of the scorer's by received − (sent + back) / 2;
// the fastest round trip gives the best figure (a few hundredths of a
// second over the local network).

/// The game camera's settings — on the scorer, sent with Start.
nonisolated struct GameCameraSettings: Codable, Hashable, Sendable {
    var scope: GameCameraScope = .games
    var highlights: GameHighlightsMode = .linked
    /// Seconds before and after a tap a highlight runs.
    var lead: Double = 12
    var tail: Double = 3
    /// 4K instead of 1080p.
    var fourK = false
    /// Connect the Chameleon when the camera screen opens.
    var autoGimbal = true

    var film: GameFilmSettings { GameFilmSettings(lead: lead, tail: tail, highlights: highlights) }

    static let leads: [Double] = [6, 8, 10, 12, 15, 20]
    static let tails: [Double] = [2, 3, 5]

    private static let key = "gameCamera.settings"

    static func load(_ defaults: UserDefaults = .standard) -> GameCameraSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(GameCameraSettings.self, from: data) else { return GameCameraSettings() }
        return settings
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scope = (try? c.decodeIfPresent(GameCameraScope.self, forKey: .scope)) ?? .games
        highlights = (try? c.decodeIfPresent(GameHighlightsMode.self, forKey: .highlights)) ?? .linked
        lead = (try? c.decodeIfPresent(Double.self, forKey: .lead)) ?? 12
        tail = (try? c.decodeIfPresent(Double.self, forKey: .tail)) ?? 3
        fourK = (try? c.decodeIfPresent(Bool.self, forKey: .fourK)) ?? false
        autoGimbal = (try? c.decodeIfPresent(Bool.self, forKey: .autoGimbal)) ?? true
    }
}

/// What the camera tells the scorer, about once a second.
nonisolated struct GameCameraStatus: Codable, Hashable, Sendable {
    var sessionId: UUID
    var deviceName: String
    var recording = false
    /// Seconds recorded so far.
    var elapsed: Double = 0
    /// Saving the film into Photos after Stop.
    var saving = false
    /// The phone's battery, percent.
    var battery: Int?
    /// Minutes of film the free storage holds at this quality.
    var freeMinutes: Int?
    /// off · searching · connecting · connected · tracking · unavailable
    var gimbal = "off"
    var gimbalBattery: Int?
    /// The film made from the last recording.
    var lastFilmId: UUID?
    /// Something the coach should know (storage, heat, battery).
    var warning: String?
}

nonisolated enum GameCameraMessage: Codable, Sendable, Equatable {
    case ping(id: UUID, sent: Date)
    case pong(id: UUID, sent: Date, received: Date)
    /// Record (and track). `offset` = the camera's clock minus the scorer's.
    case start(settings: GameCameraSettings, offset: Double)
    /// Stop. `games` = the session's games as the scorer has them (JSON of
    /// [SessionGame]), so the camera cuts the highlights without waiting for
    /// iCloud.
    case stop(games: Data?, offset: Double)
    /// The gimbal's own tracking on or off.
    case tracking(Bool)
    /// Aim by hand: "left" / "right" (the camera's), nil = stop turning.
    case aim(String?)
    case status(GameCameraStatus)

    /// Versioned envelope: a newer message an older build cannot read is
    /// dropped, not a crash.
    private struct Envelope: Codable {
        var v: Int
        var message: GameCameraMessage
    }

    static let version = 1

    func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(Envelope(v: Self.version, message: self))
    }

    static func decode(_ data: Data) -> GameCameraMessage? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let envelope = try? decoder.decode(Envelope.self, from: data), envelope.v <= version else { return nil }
        return envelope.message
    }
}

nonisolated enum ClockSync {
    /// One ping: when the scorer sent it, the camera's clock when it
    /// answered, and when the answer came back (scorer's clock).
    struct Sample: Equatable, Sendable {
        var sent: Date
        var received: Date
        var back: Date

        var roundTrip: Double { back.timeIntervalSince(sent) }
        /// The camera's clock minus the scorer's.
        var offset: Double { received.timeIntervalSince(sent) - roundTrip / 2 }
    }

    /// How many pings a measurement takes.
    static let pings = 8

    /// The offset from the fastest round trip (nil with none usable).
    static func offset(_ samples: [Sample]) -> (offset: Double, roundTrip: Double)? {
        guard let best = samples.filter({ $0.roundTrip >= 0 }).min(by: { $0.roundTrip < $1.roundTrip }) else { return nil }
        return (best.offset, best.roundTrip)
    }

    /// A moment on the camera's clock, on the scorer's.
    static func scorerTime(_ camera: Date, offset: Double) -> Date { camera.addingTimeInterval(-offset) }
}
