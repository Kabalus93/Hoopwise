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
    /// MULTICAM (17 Dec 2026). Where the camera stands (optional keys — an
    /// older build's status still reads).
    var angle: GameCameraAngle?
    /// Someone else's phone: its film comes to the scorer over the link.
    var guest: Bool?
    /// A guest sending its film: 0…1.
    var sending: Double?
    /// A guest's films recorded and not yet with the coach.
    var unsent: Int?
}

/// A guest's finished recording, told to the scorer the moment it stops (so
/// the scorer can still file the film if it arrives later another way —
/// AirDrop into Photos).
nonisolated struct GuestFilmOffer: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var sessionId: UUID
    /// The first frame, on the GUEST's clock.
    var start: Date
    var duration: Double
    var bytes: Int64
    var angle: GameCameraAngle
    /// The guest's clock minus the scorer's, as given with Start.
    var offset: Double

    /// The first frame on the scorer's clock.
    var scorerStart: Date { ClockSync.scorerTime(start, offset: offset) }

    /// The name the file travels under.
    var fileName: String { id.uuidString + ".mov" }
}

/// The link a guest's phone opens (scanned from the iPad's QR code):
/// `hoopwise://camera/join?s=<session>&k=<one-time key>`. Nothing else rides
/// it — no names, no data.
nonisolated struct GuestJoin: Codable, Hashable, Sendable, Identifiable {
    var sessionId: UUID
    var key: String

    var id: String { sessionId.uuidString + "|" + key }

    var url: URL {
        var c = URLComponents()
        c.scheme = "hoopwise"
        c.host = "camera"
        c.path = "/join"
        c.queryItems = [URLQueryItem(name: "s", value: sessionId.uuidString), URLQueryItem(name: "k", value: key)]
        return c.url!
    }

    init(sessionId: UUID, key: String) {
        self.sessionId = sessionId
        self.key = key
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == "hoopwise", url.host?.lowercased() == "camera",
              url.path.lowercased().hasPrefix("/join"),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let s = items.first(where: { $0.name == "s" })?.value, let session = UUID(uuidString: s),
              let k = items.first(where: { $0.name == "k" })?.value, Self.isKey(k) else { return nil }
        self.init(sessionId: session, key: k)
    }

    /// A one-time key: 10 letters and digits (no look-alikes).
    static func newKey() -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        return String((0..<10).map { _ in alphabet.randomElement()! })
    }

    static func isKey(_ text: String) -> Bool {
        text.count >= 6 && text.count <= 32 && text.allSatisfy { $0.isLetter || $0.isNumber }
    }

    /// What the scorer sends when it invites this guest (and the guest checks).
    var invitation: Data { Data((sessionId.uuidString + "|" + key).utf8) }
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
    /// MULTICAM. Where a camera stands: from the camera (its answer) or from
    /// the scorer (the coach changed it). An older build drops these.
    case angle(GameCameraAngle)
    /// Scorer → guest: who it films for ("Coach Luther").
    case hello(coach: String)
    /// Guest → scorer: a recording stopped; its file follows over the link.
    case filmOffer(GuestFilmOffer)
    /// Scorer → guest: the film is filed — the guest may delete its copy.
    case received(UUID)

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
