import SwiftUI

/// Dates and times on the Mac: in the APP's language (the Mac's own may
/// differ — Chinese pages read "Friday, December 25") and on a 24-hour clock,
/// as the sidebar, the calendar's hours, Needs You and notifications write it
/// (pages used to say "5:00 PM" beside the sidebar's "17:00"). The Mac's
/// region and first day of the week are kept.
enum MacLocale {
    static var current: Locale {
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        var parts = Locale.Components(locale: .current)
        parts.languageComponents = Locale.Language.Components(identifier: chinese ? "zh-Hans" : "en")
        if chinese { parts.languageComponents.region = .chinaMainland }
        parts.hourCycle = .zeroToTwentyThree
        return Locale(components: parts)
    }
}

extension Date {
    /// `formatted`, as the Mac app writes it. Use this for anything on screen;
    /// file names keep `.formatted(.iso8601…)`.
    func shown(_ style: Date.FormatStyle) -> String { formatted(style.locale(MacLocale.current)) }

    func shown(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        shown(Date.FormatStyle(date: date, time: time))
    }
}

extension View {
    /// Date pickers, charts and `Text(_:format:)` in the app's language too.
    /// Set on each window's content, inside its `.id(language)`.
    func macLocale() -> some View { environment(\.locale, MacLocale.current) }
}
