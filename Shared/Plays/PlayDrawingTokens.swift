import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// The play drawings' tokens (moved from Hoopwise/Views/Plays/
// JournalPlaysDesign.swift, 14 Dec 2026, so the native Mac draws a court with
// the same colours as the iPhone and iPad). HoopWise Journal's values,
// unchanged; on iOS every expression is the one it was.

enum JSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let screen: CGFloat = 16
}

enum JRadius {
    static let card: CGFloat = 16
    static let tile: CGFloat = 12
}

enum JTouchTarget {
    static let standard: CGFloat = 44
}

enum JPalette {
    #if canImport(UIKit)
    static var background: Color { FilmRoom.isOn ? .clear : Color(.systemBackground) }
    static let ink = Color(.label)
    static let card = Color(.secondarySystemBackground)
    static let fill = Color(.tertiarySystemFill)
    #else
    static var background: Color { Color(nsColor: .windowBackgroundColor) }
    static let ink = Color(nsColor: .labelColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let fill = Color(nsColor: .quaternaryLabelColor)
    #endif
    /// The tile directly behind a court: white paper in the Classic theme,
    /// the page's own background otherwise. Read in a view's body, so the
    /// tile follows a theme change.
    static var courtTile: Color { PlayThemeStore.shared.theme == .classic ? .white : background }
    // Courts and play diagrams: thin warm-grey lines, offense in blue, the
    // defender to read in amber.
    static let courtLine = Color(PlatformColor.jAdaptive(light: 0xC3C2B7, dark: 0x4A4945))
    static let play = Color(PlatformColor.jAdaptive(light: 0x2A78D6, dark: 0x3987E5))
    static let read = Color(PlatformColor.jAdaptive(light: 0xB27200, dark: 0xFAB219))
    /// Shots, and dribbles that finish at the rim.
    static let shot = Color(PlatformColor.jAdaptive(light: 0xD8342C, dark: 0xFF5A4F))
    /// Training cones (drill drawings): safety orange.
    static let cone = Color(PlatformColor.jAdaptive(light: 0xF06A00, dark: 0xFF8A2A))
}

enum JMotion {
    static let expand = Animation.spring(response: 0.35, dampingFraction: 0.8)
}

extension PlatformColor {
    convenience init(jHex hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func jAdaptive(light: UInt32, dark: UInt32) -> PlatformColor {
        #if canImport(UIKit)
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(jHex: dark) : UIColor(jHex: light) }
        #else
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(jHex: dark) : NSColor(jHex: light)
        }
        #endif
    }
}

/// The Journal's category colours (only `court` and `neutral` are used here).
enum JCategory: Sendable {
    case court
    case neutral

    #if canImport(UIKit)
    var uiColor: UIColor {
        switch self {
        case .court: .jAdaptive(light: 0xE07A2E, dark: 0xFF9548)
        case .neutral: .label
        }
    }

    var iconUIColor: UIColor {
        switch self {
        case .court: .jAdaptive(light: 0xB4541A, dark: 0xFFAE6E)
        case .neutral: .label
        }
    }

    var tileUIColor: UIColor {
        switch self {
        case .neutral: .tertiarySystemFill
        default:
            UIColor { traits in
                self.uiColor.resolvedColor(with: traits)
                    .withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.22 : 0.15)
            }
        }
    }

    var color: Color { Color(uiColor: uiColor) }
    var iconColor: Color { Color(uiColor: iconUIColor) }
    var tile: Color { Color(uiColor: tileUIColor) }
    #else
    var color: Color {
        switch self {
        case .court: Color(NSColor.jAdaptive(light: 0xE07A2E, dark: 0xFF9548))
        case .neutral: Color(nsColor: .labelColor)
        }
    }

    var iconColor: Color {
        switch self {
        case .court: Color(NSColor.jAdaptive(light: 0xB4541A, dark: 0xFFAE6E))
        case .neutral: Color(nsColor: .labelColor)
        }
    }

    var tile: Color {
        switch self {
        case .neutral: Color(nsColor: .quaternaryLabelColor)
        case .court: color.opacity(0.18)
        }
    }
    #endif
}
