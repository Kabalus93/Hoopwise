import Foundation
import CryptoKit

/// Where a link, a Spotlight result or a Siri request lands — one page of the
/// app named by its kind and a stable id (12 Dec 2026, Spotlight & Siri).
///
/// Three spellings of the same thing, all parsed here so they cannot drift:
/// - `hoopwise://<host>/<value>` — widgets, Shortcuts, any link;
/// - `<host>:<value>` — the Core Spotlight item's unique identifier;
/// - the App Intents' Open intents, which build the route directly.
///
/// The value is a UUID for records, a play's plan key ("starter:<key>" /
/// "created:<ms>" — JournalPlay has no stored id) and a lexicon entry's
/// `Lexicon.stableId`.
nonisolated enum AppRoute: Hashable, Sendable {
    case athlete(UUID)
    /// A private client's contract card (the contract's id).
    case privateClient(UUID)
    case session(UUID)
    /// A class — the code's Program.
    case program(UUID)
    case team(UUID)
    case coach(UUID)
    /// A play by its plan key.
    case play(String)
    case drill(UUID)
    case lexicon(String)
    case studyPlayer(UUID)
    case film(UUID)
    case reel(UUID)

    static let scheme = "hoopwise"

    /// The URL host / identifier prefix.
    var host: String {
        switch self {
        case .athlete: "athlete"
        case .privateClient: "client"
        case .session: "session"
        case .program: "class"
        case .team: "team"
        case .coach: "coach"
        case .play: "play"
        case .drill: "drill"
        case .lexicon: "lexicon"
        case .studyPlayer: "study"
        case .film: "film"
        case .reel: "reel"
        }
    }

    var value: String {
        switch self {
        case .athlete(let id), .privateClient(let id), .session(let id), .program(let id),
             .team(let id), .coach(let id), .drill(let id), .studyPlayer(let id),
             .film(let id), .reel(let id):
            id.uuidString
        case .play(let key), .lexicon(let key):
            key
        }
    }

    init?(host: String, value: String) {
        let value = value.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        let id = UUID(uuidString: value)
        switch host.lowercased() {
        case "athlete": guard let id else { return nil }; self = .athlete(id)
        case "client": guard let id else { return nil }; self = .privateClient(id)
        case "session": guard let id else { return nil }; self = .session(id)
        case "class", "program": guard let id else { return nil }; self = .program(id)
        case "team": guard let id else { return nil }; self = .team(id)
        case "coach": guard let id else { return nil }; self = .coach(id)
        case "drill": guard let id else { return nil }; self = .drill(id)
        case "study": guard let id else { return nil }; self = .studyPlayer(id)
        case "film": guard let id else { return nil }; self = .film(id)
        case "reel": guard let id else { return nil }; self = .reel(id)
        case "play": self = .play(value)
        case "lexicon": self = .lexicon(value)
        default: return nil
        }
    }

    // MARK: URL

    /// Characters a path segment may keep as they are (":" is kept — a play
    /// key reads "starter:spain"; "/" is always encoded).
    private static let segmentAllowed: CharacterSet = {
        var set = CharacterSet.urlPathAllowed
        set.remove(charactersIn: "/?#")
        return set
    }()

    var url: URL {
        let encoded = value.addingPercentEncoding(withAllowedCharacters: Self.segmentAllowed) ?? value
        return URL(string: "\(Self.scheme)://\(host)/\(encoded)")!
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host, !host.isEmpty else { return nil }
        // The raw path, so an encoded "/" inside a value is not split.
        let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? url.path
        let trimmed = raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
        guard let value = trimmed.removingPercentEncoding else { return nil }
        self.init(host: host, value: value)
    }

    // MARK: Spotlight identifier

    var spotlightIdentifier: String { host + ":" + value }

    init?(spotlightIdentifier: String) {
        guard let colon = spotlightIdentifier.firstIndex(of: ":") else { return nil }
        let host = String(spotlightIdentifier[..<colon])
        let value = String(spotlightIdentifier[spotlightIdentifier.index(after: colon)...])
        self.init(host: host, value: value)
    }
}

extension Lexicon {
    /// A short id for an entry that stays the same while its text does
    /// (`Located.id` holds the first forty characters of its definition —
    /// too long for a link).
    static func stableId(_ item: Located) -> String {
        let digest = SHA256.hash(data: Data(item.id.utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    func located(stableId: String) -> Located? {
        all.first { Lexicon.stableId($0) == stableId }
    }
}

extension Notification.Name {
    /// An AppRoute to open (object: the route). MainTabView answers.
    static let hoopwiseOpenRoute = Notification.Name("hoopwiseOpenRoute")
}

/// Hands a route to the app's navigation. A route that arrives before
/// MainTabView exists (a cold start from a link, a Spotlight tap or Siri)
/// waits in `pending`; MainTabView takes it once it appears.
@MainActor
enum AppRouter {
    static var pending: AppRoute?

    static func open(_ route: AppRoute) {
        pending = route
        NotificationCenter.default.post(name: .hoopwiseOpenRoute, object: route)
    }

    /// Takes the waiting route (nil when there is none).
    static func takePending() -> AppRoute? {
        defer { pending = nil }
        return pending
    }
}
