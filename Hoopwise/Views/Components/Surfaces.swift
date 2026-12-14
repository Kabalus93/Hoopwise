import SwiftUI

// THE iPHONE AND iPAD'S SURFACES. The names come from the Mac Catalyst "film
// room" (Views/Mac/, retired 14 Dec 2026 — the native Mac app in HoopwiseMac/
// draws its own), where each of these switched to a pane of frosted glass.
// Here they are only what iPhone and iPad always drew, kept under the same
// names so the pages that use them are unchanged.

extension Color {
    /// A card's fill: the system's secondary grouped background.
    static var filmCard: Color { Color(.secondarySystemGroupedBackground) }

    /// Type and quiet fills drawn straight on the page: white in dark mode,
    /// black in light (used with an opacity).
    static var filmInk: Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
    }

    /// Type on a card that is a solid colour.
    static var heroInk: Color { .white }
}

extension View {
    /// The app's glass: the system's Liquid Glass.
    func filmGlass(_ glass: Glass = .regular, in shape: some Shape = Capsule()) -> some View {
        glassEffect(glass, in: shape)
    }

    /// A page's background: the system's grouped background.
    func filmRoomPage() -> some View {
        background(Color(.systemGroupedBackground).ignoresSafeArea())
    }

    /// A List row: the system's own row background.
    func filmRoomListRow() -> some View {
        listRowBackground(Optional<Color>.none)
    }

    /// A grouped List: its own background, as the system draws it.
    func filmRoomList() -> some View {
        scrollContentBackground(.automatic)
    }
}

extension ShapeStyle where Self == AnyShapeStyle {
    static var filmMaterial: AnyShapeStyle { AnyShapeStyle(Material.regular) }
    /// A bar's material.
    static var filmBar: AnyShapeStyle { AnyShapeStyle(.bar) }
    static var filmThinMaterial: AnyShapeStyle { AnyShapeStyle(Material.thin) }
    static var filmUltraThinMaterial: AnyShapeStyle { AnyShapeStyle(Material.ultraThin) }
}
