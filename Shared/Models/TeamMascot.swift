import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// A game team's ANIMAL (8 Dec 2026, Luther: "each team color should be
/// associated to a ferocious animal that chinese would love … with a logo …
/// in the same Notion style"). A team that still wears a preset colour's
/// name ("Red") is shown as its animal ("Red Dragons" / 红龙队) with its
/// logo; a team the coach named himself keeps its name and has no animal.
/// Display only — the stored name stays the colour, so nothing changes in
/// the games JSON and older builds read the same data.
enum TeamMascot: String, CaseIterable {
    case wolves, tigers, lions, dragons, sharks, pythons, phoenix, qilin, panthers, eagles

    /// The preset colour name (GameTeam.presetColors) → its animal.
    init?(colorName: String) {
        switch colorName.trimmingCharacters(in: .whitespaces).lowercased() {
        case "black", "黑队": self = .wolves
        case "white", "白队": self = .tigers
        case "yellow", "黄队": self = .lions
        case "red", "红队": self = .dragons
        case "blue", "蓝队": self = .sharks
        case "green", "绿队": self = .pythons
        case "orange", "橙队": self = .phoenix
        case "purple", "紫队": self = .qilin
        case "pink", "粉队": self = .panthers
        case "cyan", "青队": self = .eagles
        default: return nil
        }
    }

    /// "Red Dragons" / 红龙队.
    func name(chinese: Bool) -> String {
        switch self {
        case .wolves:   return chinese ? "黑狼队" : "Black Wolves"
        case .tigers:   return chinese ? "白虎队" : "White Tigers"
        case .lions:    return chinese ? "金狮队" : "Golden Lions"
        case .dragons:  return chinese ? "红龙队" : "Red Dragons"
        case .sharks:   return chinese ? "蓝鲨队" : "Blue Sharks"
        case .pythons:  return chinese ? "绿蟒队" : "Green Pythons"
        case .phoenix:  return chinese ? "火凤队" : "Fire Phoenix"
        case .qilin:    return chinese ? "紫麒麟队" : "Purple Qilin"
        case .panthers: return chinese ? "粉豹队" : "Pink Panthers"
        case .eagles:   return chinese ? "青鹰队" : "Cyan Eagles"
        }
    }

    /// Notion's colours, the darker shade in the light, the lighter in the dark.
    /// The drawn logo in the asset catalog (Mascots/), nil while an animal has none yet.
    var artName: String? {
        switch self {
        case .wolves: "mascot-black-wolves"
        case .tigers: "mascot-white-tigers"
        case .lions: "mascot-golden-lions"
        case .dragons: "mascot-red-dragons"
        case .sharks: "mascot-blue-sharks"
        case .pythons: "mascot-green-pythons"
        case .phoenix: "mascot-fire-phoenix"
        case .qilin: "mascot-purple-qilin"
        case .panthers: "mascot-pink-panthers"
        case .eagles: "mascot-cyan-eagles"
        }
    }

    var color: Color {
        let (light, dark): (String, String) = {
            switch self {
            case .wolves:   return ("#37352F", "#D4D4D4")
            case .tigers:   return ("#787774", "#B4B4B0")
            case .lions:    return ("#CB912F", "#FFDC49")
            case .dragons:  return ("#D44C47", "#FF7369")
            case .sharks:   return ("#337EA9", "#529CCA")
            case .pythons:  return ("#448361", "#4DAB9A")
            case .phoenix:  return ("#D9730D", "#FFA344")
            case .qilin:    return ("#9065B0", "#A982E0")
            case .panthers: return ("#C14C8A", "#E255A1")
            case .eagles:   return ("#2D9CB5", "#56C3D9")
            }
        }()
        #if canImport(UIKit)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
        #else
        return Color(NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(Color(hex: dark)) : NSColor(Color(hex: light)) })
        #endif
    }

    /// The logo on the 24-point grid: SVG path data (absolute M L Q C Z) and
    /// whether the part is filled (eyes, noses) or stroked.
    var parts: [(String, Bool)] {
        switch self {
        case .wolves: return [
            ("M4.5 3.5 L9.2 8 Q12 7.2 14.8 8 L19.5 3.5 L19.2 11 Q19.4 14.6 15.6 17.2 L12 20.8 L8.4 17.2 Q4.6 14.6 4.8 11 Z", false),
            ("M7.3 6.2 L8.2 9.4", false),
            ("M16.7 6.2 L15.8 9.4", false),
            ("M8.2 12.2 L10.4 13", false),
            ("M15.8 12.2 L13.6 13", false),
            ("M10.9 17.6 L13.1 17.6 L12 18.9 Z", true),
            ("M12 14 L12 17.6", false),
        ]
        case .tigers: return [
            ("M5 11 Q5 5 12 5 Q19 5 19 11 L19 13 Q19 20.2 12 20.6 Q5 20.2 5 13 Z", false),
            ("M6 8.2 Q4.6 4.6 8.6 5.4", false),
            ("M18 8.2 Q19.4 4.6 15.4 5.4", false),
            ("M10 7.6 L14 7.6 M10.4 9.3 L13.6 9.3 M10 11 L14 11 M12 7.6 L12 11", false),
            ("M9.75 13.3 C9.75 13.714225 9.414225 14.05 9 14.05 C8.585775 14.05 8.25 13.714225 8.25 13.3 C8.25 12.885775 8.585775 12.55 9 12.55 C9.414225 12.55 9.75 12.885775 9.75 13.3 Z", true),
            ("M15.75 13.3 C15.75 13.714225 15.414225 14.05 15 14.05 C14.585775 14.05 14.25 13.714225 14.25 13.3 C14.25 12.885775 14.585775 12.55 15 12.55 C15.414225 12.55 15.75 12.885775 15.75 13.3 Z", true),
            ("M11 15.6 L13 15.6 L12 16.8 Z", true),
            ("M12 16.8 Q11 18.4 9.8 17.6 M12 16.8 Q13 18.4 14.2 17.6", false),
            ("M5 14.6 L7.2 15 M19 14.6 L16.8 15", false),
        ]
        case .lions: return [
            ("M20.40 12.00 Q21.66 14.59 19.27 16.20 Q19.07 19.07 16.20 19.27 Q14.59 21.66 12.00 20.40 Q9.41 21.66 7.80 19.27 Q4.93 19.07 4.73 16.20 Q2.34 14.59 3.60 12.00 Q2.34 9.41 4.73 7.80 Q4.93 4.93 7.80 4.73 Q9.41 2.34 12.00 3.60 Q14.59 2.34 16.20 4.73 Q19.07 4.93 19.27 7.80 Q21.66 9.41 20.40 12.00 Z", false),
            ("M16.8 12.6 C16.8 15.25104 14.65104 17.4 12 17.4 C9.34896 17.4 7.2 15.25104 7.2 12.6 C7.2 9.94896 9.34896 7.8 12 7.8 C14.65104 7.8 16.8 9.94896 16.8 12.6 Z", false),
            ("M11.100000000000001 11.6 C11.100000000000001 12.04184 10.74184 12.4 10.3 12.4 C9.858160000000002 12.4 9.5 12.04184 9.5 11.6 C9.5 11.158159999999999 9.858160000000002 10.799999999999999 10.3 10.799999999999999 C10.74184 10.799999999999999 11.100000000000001 11.158159999999999 11.100000000000001 11.6 Z", true),
            ("M14.5 11.6 C14.5 12.04184 14.141839999999998 12.4 13.7 12.4 C13.25816 12.4 12.899999999999999 12.04184 12.899999999999999 11.6 C12.899999999999999 11.158159999999999 13.25816 10.799999999999999 13.7 10.799999999999999 C14.141839999999998 10.799999999999999 14.5 11.158159999999999 14.5 11.6 Z", true),
            ("M11.1 13.8 L12.9 13.8 L12 14.9 Z", true),
            ("M12 14.9 Q11.1 16.2 10.2 15.6 M12 14.9 Q12.9 16.2 13.8 15.6", false),
        ]
        case .dragons: return [
            ("M5.2 18.4 Q4 11.6 8 8.6 Q11 6.6 14.6 7.4 L19.4 8.6 Q20.8 9 20.4 10.4 L19.8 11.8 L14.4 11.8 L19.4 13.4 Q20 15 18.6 15.2 L13.4 15 Q10.6 15.2 9.6 18.4", false),
            ("M8.6 8.3 Q6.2 5.2 2.8 4.6", false),
            ("M10.8 7.2 Q9.8 4 7.2 2.4", false),
            ("M11.2 8.4 L13.8 8.8", false),
            ("M13.35 9.9 C13.35 10.314225 13.014225 10.65 12.6 10.65 C12.185775 10.65 11.85 10.314225 11.85 9.9 C11.85 9.485775 12.185775 9.15 12.6 9.15 C13.014225 9.15 13.35 9.485775 13.35 9.9 Z", true),
            ("M18.95 9.8 C18.95 10.103765000000001 18.703764999999997 10.350000000000001 18.4 10.350000000000001 C18.096235 10.350000000000001 17.849999999999998 10.103765000000001 17.849999999999998 9.8 C17.849999999999998 9.496235 18.096235 9.25 18.4 9.25 C18.703764999999997 9.25 18.95 9.496235 18.95 9.8 Z", true),
            ("M19.4 8.6 Q22 6.6 20.6 4.4", false),
            ("M6.2 11.4 L3.6 10.6 L5.4 13 L3.4 13.8 L5.6 15.4", false),
        ]
        case .sharks: return [
            ("M2.5 13.2 Q7 9 13.2 9 L15.6 5 L17 9.4 Q19.4 10.2 21.5 8 L20.4 13.2 L21.5 18.2 Q19.4 16 17.2 16.6 Q10 18.6 2.5 13.2 Z", false),
            ("M4.6 14.4 Q6 15.2 7.6 14.8", false),
            ("M7.0 11.7 C7.0 12.141839999999998 6.64184 12.5 6.2 12.5 C5.75816 12.5 5.4 12.141839999999998 5.4 11.7 C5.4 11.25816 5.75816 10.899999999999999 6.2 10.899999999999999 C6.64184 10.899999999999999 7.0 11.25816 7.0 11.7 Z", true),
            ("M10.2 11.4 Q9.7 13 10.2 14.6 M11.8 11.2 Q11.3 13 11.8 14.8", false),
            ("M12.6 17.3 L11 20.2 L15 17", false),
        ]
        case .pythons: return [
            ("M20 20 L8.5 20 Q4.5 20 4.5 17 Q4.5 14 8.5 14 L15 14 Q18.6 14 18.6 11 Q18.6 8.6 15.4 8", false),
            ("M15.4 8 Q14.6 9.4 12.2 9.4 Q8.8 9.4 8.8 6.9 Q8.8 4.4 12.2 4.4 Q15 4.4 15.6 6 Q16 7.2 15.4 8 Z", false),
            ("M12.1 6.4 C12.1 6.731380000000001 11.83138 7.0 11.5 7.0 C11.16862 7.0 10.9 6.731380000000001 10.9 6.4 C10.9 6.06862 11.16862 5.800000000000001 11.5 5.800000000000001 C11.83138 5.800000000000001 12.1 6.06862 12.1 6.4 Z", true),
            ("M8.8 7 L6.8 7 L5.6 5.9 M6.8 7 L5.6 8.1", false),
        ]
        case .phoenix: return [
            ("M17.5 6 C17.5 7.1046 16.6046 8 15.5 8 C14.3954 8 13.5 7.1046 13.5 6 C13.5 4.8954 14.3954 4 15.5 4 C16.6046 4 17.5 4.8954 17.5 6 Z", false),
            ("M17.4 5.6 L19.8 6.4 L17.3 7.1", false),
            ("M16.45 5.7 C16.45 6.0037650000000005 16.203765 6.25 15.9 6.25 C15.596235 6.25 15.35 6.0037650000000005 15.35 5.7 C15.35 5.396235 15.596235 5.15 15.9 5.15 C16.203765 5.15 16.45 5.396235 16.45 5.7 Z", true),
            ("M14.2 4.3 Q13 2.4 11.4 2.8 M15.6 4 Q15.6 2 14.2 1.4", false),
            ("M13.9 7.6 Q10 9.6 10.4 13.2 Q10.8 15.8 14 15.6 Q17 15.4 17.4 12.6", false),
            ("M12.2 11.2 Q15.2 8.8 19.4 10.4 Q17 12.2 14.2 12.8", false),
            ("M11 15.2 Q5.6 15.6 4.6 19.4 Q4.3 21 5.8 20.5", false),
            ("M12.4 15.8 Q10.2 19 11.4 21.2 Q12.4 22 12.8 20.8", false),
            ("M10.6 13.8 Q5.8 12 3.6 14.6 Q3 16 4.3 15.9", false),
        ]
        case .qilin: return [
            ("M7.2 20.6 L7.6 14 Q7.2 9 9.8 6.6 L13 4.8 Q15.4 4.4 16.8 6.6 L20 11.4 Q20.8 13 19.2 13.6 L17.4 13.8 Q15 13.8 14.2 15.6 L13.4 20.6", false),
            ("M13.8 4.9 Q14.4 2.6 17 1.8", false),
            ("M11.6 5.6 L10.6 2.6 L13 4.6", false),
            ("M15.35 8.2 C15.35 8.614225 15.014225 8.95 14.6 8.95 C14.185775 8.95 13.85 8.614225 13.85 8.2 C13.85 7.785774999999999 14.185775 7.449999999999999 14.6 7.449999999999999 C15.014225 7.449999999999999 15.35 7.785774999999999 15.35 8.2 Z", true),
            ("M19.4 11.6 C19.4 11.876149999999999 19.17615 12.1 18.9 12.1 C18.623849999999997 12.1 18.4 11.876149999999999 18.4 11.6 C18.4 11.32385 18.623849999999997 11.1 18.9 11.1 C19.17615 11.1 19.4 11.32385 19.4 11.6 Z", true),
            ("M9.4 7 Q6.2 7.2 6.6 9.8", false),
            ("M7.6 11.2 Q4.6 11.4 5 14.2", false),
            ("M7.5 15.6 Q4.8 16 5.2 18.6", false),
            ("M16 13.9 Q15.6 16.4 17.2 17.4", false),
        ]
        case .panthers: return [
            ("M5.4 11 L5.8 4.6 L10 7.6 Q12 7.1 14 7.6 L18.2 4.6 L18.6 11 Q18.6 18.6 12 19.6 Q5.4 18.6 5.4 11 Z", false),
            ("M7.8 11 L10.8 12.2 Q9.2 13.2 7.8 11 Z", true),
            ("M16.2 11 L13.2 12.2 Q14.8 13.2 16.2 11 Z", true),
            ("M11 14.4 L13 14.4 L12 15.5 Z", true),
            ("M12 15.5 L12 16.3 M9.8 16.6 Q12 18 14.2 16.6 M10.8 17.2 L11 18.4 M13.2 17.2 L13 18.4", false),
            ("M7.6 15.2 L3.6 14.6 M16.4 15.2 L20.4 14.6", false),
        ]
        case .eagles: return [
            ("M6 21 Q5.4 14 8 9.6 Q10.6 5.2 15 5.2 Q18.6 5.2 20.2 8.2 Q21.6 11 20.3 13.6 Q19.8 11.9 18.2 11.7 L15.6 12 Q13.4 12.6 13 15.2 Q12.7 17.8 14.4 21", false),
            ("M15.8 8.5 Q18 8 20.2 8.3", false),
            ("M14.600000000000001 8.6 C14.600000000000001 9.04184 14.24184 9.4 13.8 9.4 C13.358160000000002 9.4 13.0 9.04184 13.0 8.6 C13.0 8.158159999999999 13.358160000000002 7.8 13.8 7.8 C14.24184 7.8 14.600000000000001 8.158159999999999 14.600000000000001 8.6 Z", true),
            ("M11.8 7.6 L15.2 8.2", false),
            ("M8.6 16.8 L10.6 15.2 M8.2 19.4 L10.4 17.6", false),
        ]
        }
    }
}

extension GameTeam {
    /// The team's animal while it wears a preset colour's name.
    var mascot: TeamMascot? { TeamMascot(colorName: name) }
}

/// The animal drawn like the Hub's icons: one 1.6-of-24 stroke, round caps
/// and joins, in the animal's colour.
struct TeamMascotGlyph: View {
    let mascot: TeamMascot
    var size: CGFloat = 26

    var body: some View {
        Canvas { context, canvas in
            let s = min(canvas.width, canvas.height) / 24
            let ink = GraphicsContext.Shading.color(mascot.color)
            let stroke = StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round)
            for (data, filled) in mascot.parts {
                let path = MascotPath.parse(data, scale: s)
                if filled { context.fill(path, with: ink) }
                context.stroke(path, with: ink, style: stroke)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The logo on a soft tint of its colour (as HubGlyphTile).
struct TeamMascotBadge: View {
    let mascot: TeamMascot
    var size: CGFloat = 32
    /// On a coloured background (the recap's hero): a white tile under the tint.
    var solid = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        if let art = mascot.artName {
            // The logo stands on its own (it has its own outline); on a coloured
            // hero a soft white disc keeps it off the colour.
            Image(art)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                // The artwork carries ~8 % empty margin on each side.
                .scaleEffect(solid ? 1 : 1.12)
                .padding(solid ? size * 0.06 : 0)
                .frame(width: size, height: size)
                .background(solid ? Color.white.opacity(0.92) : Color.clear, in: Circle())
                .accessibilityLabel(mascot.name(chinese: false))
        } else {
            glyph(shape)
        }
    }

    private func glyph(_ shape: RoundedRectangle) -> some View {
        TeamMascotGlyph(mascot: mascot, size: size * 0.74)
            .environment(\.colorScheme, solid ? .light : colorSchemeFromEnvironment)
            .frame(width: size, height: size)
            .background(mascot.color.opacity(0.17), in: shape)
            .background(solid ? Color.white : Color.clear, in: shape)
    }

    @Environment(\.colorScheme) private var colorSchemeFromEnvironment
}

/// A team's mark beside its name: the animal's badge, else its colour dot.
struct TeamMark: View {
    let team: GameTeam
    var size: CGFloat = 28

    var body: some View {
        if let mascot = team.mascot {
            TeamMascotBadge(mascot: mascot, size: size)
        } else {
            Circle().fill(Color(hex: team.colorHex)).frame(width: size * 0.5, height: size * 0.5)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
        }
    }
}

/// Reads the logos' path data (absolute M, L, Q, C, Z only).
enum MascotPath {
    static func parse(_ data: String, scale s: CGFloat) -> Path {
        var path = Path()
        var command: Character = "M"
        var numbers: [CGFloat] = []
        func flush() {
            func pt(_ i: Int) -> CGPoint { CGPoint(x: numbers[i] * s, y: numbers[i + 1] * s) }
            switch command {
            case "M": if numbers.count >= 2 { path.move(to: pt(0)) }
            case "L": if numbers.count >= 2 { path.addLine(to: pt(0)) }
            case "Q": if numbers.count >= 4 { path.addQuadCurve(to: pt(2), control: pt(0)) }
            case "C": if numbers.count >= 6 { path.addCurve(to: pt(4), control1: pt(0), control2: pt(2)) }
            case "Z": path.closeSubpath()
            default: break
            }
            numbers = []
        }
        var token = ""
        for ch in data + " " {
            if ch.isLetter {
                if !token.isEmpty, let v = Double(token) { numbers.append(CGFloat(v)) }
                token = ""
                flush()
                command = ch
                if ch == "Z" { flush(); command = " " }
            } else if ch == " " || ch == "," {
                if !token.isEmpty, let v = Double(token) { numbers.append(CGFloat(v)) }
                token = ""
            } else {
                token.append(ch)
            }
        }
        if !token.isEmpty, let v = Double(token) { numbers.append(CGFloat(v)) }
        flush()
        return path
    }
}
