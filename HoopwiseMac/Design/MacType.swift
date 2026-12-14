import SwiftUI

/// Settings ▸ General ▸ Text size (Q14): the app's content type sizes, scaled
/// at the source so layouts reflow (no window zoom). Chrome — menus, the
/// sidebar, toolbar, system controls — keeps the system's size, as in Mail.
enum MacTextSize: String, CaseIterable, Identifiable {
    case small, standard, large, larger, largest
    static let key = "mac.native.textSize"
    var id: String { rawValue }

    var scale: CGFloat {
        switch self {
        case .small: 0.9
        case .standard: 1
        case .large: 1.1
        case .larger: 1.2
        case .largest: 1.3
        }
    }

    var title: String {
        switch self {
        case .small: tr("Small", "小")
        case .standard: tr("Default", "默认")
        case .large: tr("Large", "大")
        case .larger: tr("Larger", "更大")
        case .largest: tr("Largest", "最大")
        }
    }

    static var current: MacTextSize {
        UserDefaults.standard.string(forKey: key).flatMap(MacTextSize.init(rawValue:)) ?? .standard
    }
}

/// The Mac's type ramp (SPEC.md §9), at the chosen text size. Content uses
/// these; figures add `.monospacedDigit()`.
extension Font {
    enum MacStyle {
        case largeTitle, title, title2, title3, headline, body, callout, subheadline, footnote, caption, figure, bigFigure
        var size: CGFloat {
            switch self {
            case .largeTitle: 26
            case .title: 22
            case .title2: 17
            case .title3: 15
            case .headline, .body: 13
            case .callout: 12
            case .subheadline: 11
            case .footnote, .caption: 10
            case .figure: 22
            case .bigFigure: 30
            }
        }
        var weight: Font.Weight {
            switch self {
            case .headline: .semibold
            case .figure, .bigFigure: .semibold
            case .largeTitle, .title: .bold
            default: .regular
            }
        }
    }

    @MainActor
    static func mac(_ style: MacStyle) -> Font {
        .system(size: style.size * MacTextSize.current.scale, weight: style.weight)
    }
}
