import SwiftUI

/// The small menu of places an athlete's drawn face replaces their photo
/// (Edit Athlete → Drawn face → "Use instead of the photo"). A switch per
/// place, in two groups: what leaves the app, and what is only seen in it.
/// Edits the page's draft; the page stores it on Save.
struct DrawnFacePlacesMenu: View {
    @Binding var chosen: Set<DrawnFacePlace>
    /// Its own copy: a binding into a popover presented from a sheet does
    /// not redraw the popover, so the switches looked dead. Every change is
    /// handed back to the page at once.
    @State private var places: Set<DrawnFacePlace>

    init(places: Binding<Set<DrawnFacePlace>>) {
        _chosen = places
        _places = State(initialValue: places.wrappedValue)
    }

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            group(chinese ? "分享和打印" : "Shared and printed", DrawnFacePlace.outward)
            group(chinese ? "只在应用里" : "Only in the app", DrawnFacePlace.inApp)
            HStack {
                Button(chinese ? "全部" : "All") { places = Set(DrawnFacePlace.allCases) }
                    .accessibilityIdentifier("facePlaces.all")
                Spacer()
                Button(chinese ? "都不用" : "None") { places = [] }
                    .accessibilityIdentifier("facePlaces.none")
            }
            .font(.subheadline.weight(.medium))
            .tint(AppTheme.accentColor)
        }
        .padding(18)
        .frame(width: 380)
        .onChange(of: places) { _, new in chosen = new }
    }

    private func group(_ title: String, _ items: [DrawnFacePlace]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(items, id: \.self) { place in
                Toggle(isOn: Binding(
                    get: { places.contains(place) },
                    set: { on in if on { places.insert(place) } else { places.remove(place) } }
                )) {
                    Text(place.title(chinese: chinese))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .tint(AppTheme.accentColor)
                .accessibilityIdentifier("facePlaces.\(place.rawValue)")
            }
        }
    }

    /// A place in two or three words, for the row's summary.
    static func short(_ place: DrawnFacePlace, chinese: Bool) -> String {
        switch place {
        case .cardShared: return chinese ? "分享的球员卡" : "Shared cards"
        case .report: return chinese ? "成长报告" : "Reports"
        case .plays: return chinese ? "战术" : "Plays"
        case .widgets: return chinese ? "小组件" : "Widgets"
        case .cardInApp: return chinese ? "应用里的卡" : "Card in the app"
        case .appPhotos: return chinese ? "应用里的头像" : "Photos in the app"
        }
    }
}
