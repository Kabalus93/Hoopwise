import SwiftUI

// ONE GLASS (25 Nov 2026, Luther, judging the first Mac build: some cards
// were solid navy, others see-through — "two apps"; then his references:
// panes of real frosted glass with a fine light edge, light type, quiet
// controls, and macOS's own dark widget panes).
//
// On the Mac the system's Liquid Glass (`.glassEffect`) cannot sample what is
// behind a transparent window, so it rendered as an opaque navy slab. Every
// pane in the app therefore goes through `.filmGlass(…)`: off the Mac it IS
// `.glassEffect(…)`, unchanged; on the Mac it is the film room's pane — a
// thin veil of white over the window's frost with a hairline edge that
// catches the light at the top-left.

enum FilmGlass {
    // IN FRONT, WHITE; BEHIND, GLASS (2 Dec 2026, Luther, showing macOS's
    // desktop widgets: "I want the main cards of the mac app to behave like
    // the calendar widget on mac. white background when in focus and
    // transparent when not"). The room follows the app's focus
    // (`MacFocus`): while Hoopwise is the app in front every window is LIGHT
    // — light frost, panes solid white, dark type; when another app is in
    // front it falls back to the dark frosted glass with see-through panes
    // and light type. Every colour below resolves by the trait it is drawn
    // in, so a pane follows by itself.
    private static func dynamic(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    /// The veil a pane lays over the window's frost (solid white in front).
    static let fill = dynamic(dark: UIColor.white.withAlphaComponent(0.07), light: .white)
    /// A pane under the pointer or pressed.
    static let fillActive = dynamic(dark: UIColor.white.withAlphaComponent(0.13), light: UIColor(white: 0.965, alpha: 1))
    /// The hairline: brighter where the light comes from (a soft grey line in front).
    static let edge = LinearGradient(colors: [dynamic(dark: UIColor.white.withAlphaComponent(0.26), light: UIColor.black.withAlphaComponent(0.09)),
                                              dynamic(dark: UIColor.white.withAlphaComponent(0.07), light: UIColor.black.withAlphaComponent(0.06)),
                                              dynamic(dark: UIColor.white.withAlphaComponent(0.03), light: UIColor.black.withAlphaComponent(0.06))],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Type and quiet fills drawn straight on the glass: white in the dark
    /// room, black in the light one (used with an opacity).
    static let ink = dynamic(dark: .white, light: .black)
    /// A white pane lifts off the light frost with a soft shadow; none in the dark.
    static let shadow = dynamic(dark: .clear, light: UIColor.black.withAlphaComponent(0.07))
}

extension Color {
    /// See `FilmGlass.ink`.
    static var filmInk: Color { FilmGlass.ink }
    /// Type on a card that is a solid colour on iPhone / iPad (white) but a
    /// pane on the Mac (the room's ink).
    static var heroInk: Color { FilmRoom.isOn ? FilmGlass.ink : .white }
}

/// The app's focus on the Mac drives the room's light (`FilmGlass`).
enum MacFocus {
    /// True while Hoopwise is the app in front.
    static private(set) var isActive = true
    static func set(active: Bool) {
        guard FilmRoom.isOn else { return }
        isActive = active
        let dark = !active
        if ThemeManager.shared.isDarkMode != dark { ThemeManager.shared.isDarkMode = dark }
    }
}

private struct FilmGlassPane<S: Shape>: ViewModifier {
    let glass: Glass
    let shape: S
    func body(content: Content) -> some View {
        if FilmRoom.isOn {
            content
                .background(shape.fill(FilmGlass.fill).shadow(color: FilmGlass.shadow, radius: 10, x: 0, y: 3))
                .overlay(shape.stroke(FilmGlass.edge, lineWidth: 1).allowsHitTesting(false))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }
}

extension View {
    /// The app's glass: the system's Liquid Glass on iPhone and iPad, the
    /// film room's pane on the Mac.
    func filmGlass(_ glass: Glass = .regular, in shape: some Shape = Capsule()) -> some View {
        modifier(FilmGlassPane(glass: glass, shape: shape))
    }
}

// MATERIALS. A SwiftUI Material blurs what is behind it INSIDE the window; a
// transparent Mac window has nothing there, so every material came out as an
// opaque black slab. On the Mac they are the pane's veil; elsewhere the
// system's materials, unchanged.
extension ShapeStyle where Self == AnyShapeStyle {
    static var filmMaterial: AnyShapeStyle {
        FilmRoom.isOn ? AnyShapeStyle(FilmGlass.fill) : AnyShapeStyle(Material.regular)
    }
    /// A bar's material (`.bar`) off the Mac, the pane's veil on it.
    static var filmBar: AnyShapeStyle {
        FilmRoom.isOn ? AnyShapeStyle(FilmGlass.fill) : AnyShapeStyle(.bar)
    }
    static var filmThinMaterial: AnyShapeStyle {
        FilmRoom.isOn ? AnyShapeStyle(FilmGlass.fill) : AnyShapeStyle(Material.thin)
    }
    static var filmUltraThinMaterial: AnyShapeStyle {
        FilmRoom.isOn ? AnyShapeStyle(FilmGlass.fill) : AnyShapeStyle(Material.ultraThin)
    }
}
