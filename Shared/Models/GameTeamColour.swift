import SwiftUI

// Lifted from Hoopwise/Views/Coaching/LiveTeamPanel.swift (14 Dec 2026) so the
// native Mac game window draws team colours the same way. Unchanged.

// MARK: - Team colour on screen

extension GameTeam {
    /// The team's colour as the live screen draws it: a black team is light
    /// grey in dark mode and a white team mid-grey in light mode (November
    /// 2026 — the black team's rows, points and score vanished in dark mode).
    func displayColor(for scheme: ColorScheme) -> Color {
        let hex = colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        guard hex.count == 6, Scanner(string: hex).scanHexInt64(&value) else { return Color(hex: colorHex) }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if scheme == .dark && luminance < 0.18 { return Color(white: 0.78) }
        if scheme == .light && luminance > 0.85 { return Color(white: 0.45) }
        return Color(hex: colorHex)
    }
}
