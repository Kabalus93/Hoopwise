import SwiftUI
import Observation

// THE ADVANTAGE MAP (10 Dec 2026, Luther: "an optional toggle that creates a
// sort of heat map of the floor to inform where there is an advantage. This
// goes for zone defenses too").
//
// For every spot of the floor: how good a catch there would be for the
// offense right now — how OPEN it is times what a shot or a finish from
// there is WORTH.
// · OPEN: the distance to the nearest defender, counted shorter when that
//   defender stands between the spot and the rim (he is in position) and
//   longer when he is beside or behind it (he has to turn and chase). Under
//   a metre is covered; four metres or more is wide open.
// · WORTH: at the rim the most; the short paint a lot; the corner three as
//   much as the rim, the rest of the arc a little less; the long two the
//   least; fading out well beyond the arc.
// It reads only where the defenders and the attacked rim are, so man,
// zones and hand-drawn defenders all get one — and during playback it moves
// with them (a caught defender opens the floor behind the screen).
// A view setting on this device (`plays.advantageMap`), off by default, shown
// on the editor's court and the play page — never on thumbnails or printed
// sheets.

nonisolated enum JournalPlayAdvantage {

    /// What a catch at `p` is worth (0…1), by where it is.
    static func worth(_ p: JournalCourtPoint, court: JournalCourtKind) -> Double {
        let g = JournalPlayMath.DefenseGeometry(court)
        let l = g.local(p)
        let r = hypot(l.s, l.o)
        if l.o < -0.6 { return 0 }                                     // behind the rim
        let corner = abs(l.s) >= 6.6 && l.o < 1.42
        if corner { return 1 }
        if r < 1.8 { return 1 }
        if r < 4 { return 1 - (r - 1.8) / 2.2 * 0.3 }                  // 1 → 0.7
        if r < 6.75 { return 0.7 - (r - 4) / 2.75 * 0.25 }             // 0.7 → 0.45
        if r < 8.2 { return 0.9 }                                      // the arc
        return max(0, 0.9 - (r - 8.2) / 3.5 * 0.85)                    // fading out
    }

    /// How open `p` is (0…1) against these defenders.
    static func openness(_ p: JournalCourtPoint, defense: [JournalCourtPoint], court: JournalCourtKind) -> Double {
        guard !defense.isEmpty else { return 1 }
        let rim = JournalPlayMath.defenseFrame(court).basket
        let toRim = (x: rim.x - p.x, y: rim.y - p.y)
        let lr = max(hypot(toRim.x, toRim.y), 0.01)
        var nearest = Double.infinity
        for d in defense {
            let dx = d.x - p.x, dy = d.y - p.y
            let dist = hypot(dx, dy)
            // In position: on the rim side of the spot.
            let inLine = dist < 0.01 ? 1 : (dx * toRim.x + dy * toRim.y) / (dist * lr)
            let effective = dist * (inLine > 0.3 ? 0.85 : (inLine > -0.3 ? 1.05 : 1.25))
            nearest = min(nearest, effective)
        }
        let x = min(max((nearest - 1.0) / 3.2, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// The advantage at `p`: open × worth.
    static func value(_ p: JournalCourtPoint, defense: [JournalCourtPoint], court: JournalCourtKind) -> Double {
        let w = worth(p, court: court)
        return w == 0 ? 0 : w * openness(p, defense: defense, court: court)
    }

    /// The floor in square cells of `cell` metres: centre and value.
    static func grid(defense: [JournalCourtPoint], court: JournalCourtKind,
                     cell: Double = 0.5) -> [(at: JournalCourtPoint, value: Double)] {
        let size: (w: Double, h: Double) = court == .full ? (28, 15) : (15, 14)
        var out: [(JournalCourtPoint, Double)] = []
        var y = cell / 2
        while y < size.h {
            var x = cell / 2
            while x < size.w {
                let p = JournalCourtPoint(x, y)
                out.append((p, value(p, defense: defense, court: court)))
                x += cell
            }
            y += cell
        }
        return out
    }
}

/// The device's advantage-map switch. Observable, so a court redraws when
/// it changes (not @AppStorage — see the Home redraw trap in CLAUDE.md).
@Observable
final class PlayAdvantageStore {
    static let shared = PlayAdvantageStore()
    static let key = "plays.advantageMap"

    var isOn: Bool {
        didSet { UserDefaults.standard.set(isOn, forKey: Self.key) }
    }

    private init() {
        isOn = UserDefaults.standard.bool(forKey: Self.key)
    }
}

extension EnvironmentValues {
    /// A court that may draw the advantage map (the editor and the play
    /// page set it; thumbnails and sheets never do).
    @Entry var playShowsAdvantage: Bool = false
}

/// "Advantage map" — the switch, with what it shows.
struct PlayAdvantageToggle: View {
    var body: some View {
        let store = PlayAdvantageStore.shared
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { store.isOn }, set: { store.isOn = $0 })) {
                Label { JText("Advantage map") } icon: { Image(systemName: "flame") }
            }
            .font(.subheadline)
            .accessibilityIdentifier("plays.advantageMap")
            JText("Warm where a catch would be open and worth taking — at the rim, the corners, the arc — against where the defenders are now.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
