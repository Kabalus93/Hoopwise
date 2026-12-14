import SwiftUI

// A numbered player drawn as a person on a court, and the environment the
// court reads (moved from Hoopwise/Views/Plays/PlayBubbles.swift, 14 Dec 2026,
// with the court renderer, so the native Mac draws plays with the same view).

/// One numbered player shown as a person.
struct PlayBubble: Equatable {
    var number: Int
    var personId: UUID?
    var name: String
    var initials: String
    var image: PlatformImage?
    /// Painted behind a cut-out photo (the skill-level colour).
    var backdrop: Color?

    static func == (a: PlayBubble, b: PlayBubble) -> Bool {
        a.number == b.number && a.personId == b.personId && a.name == b.name
            && a.initials == b.initials && (a.image === b.image) && a.backdrop == b.backdrop
    }

    /// Initials for a bubble without a photo: the last two characters of a
    /// Chinese name (the given name), else the first letters of two words.
    static func initials(of name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) {
            let chars = trimmed.filter { !$0.isWhitespace }
            return String(chars.suffix(chars.count >= 3 ? 2 : chars.count))
        }
        let words = trimmed.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

extension EnvironmentValues {
    /// Number → person; empty draws numbers, as always.
    @Entry var playBubbles: [Int: PlayBubble] = [:]
    /// The one player to follow: their lines bold and in colour, the rest grey.
    @Entry var playFocus: Int? = nil
    /// Leave the defenders off (a printed sheet when the coach says so).
    @Entry var playHidesDefense: Bool = false
    /// The drawing theme for these courts instead of the device's
    /// (PlayTheme.swift) — a printed sheet chooses its own.
    @Entry var playThemeOverride: PlayTheme? = nil
}

/// The colour that marks the followed player — orange, apart from the
/// offense blue and the shot red.
enum PlayFocusStyle {
    static let color = Color(red: 0.95, green: 0.50, blue: 0.08)
}

