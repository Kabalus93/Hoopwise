import SwiftUI
import UIKit

/// The Hub's icons (8 Dec 2026, Luther: the old ones were "absolutely
/// tasteless" — "icon quality should be top notch, try inspiring from the
/// Notion pack"). Drawn on a 24-point grid with ONE thin stroke (1.6 of 24),
/// round caps and joins, no fills; each glyph in its own colour (Notion's
/// palette, a lighter shade in the dark) on a soft tint of that colour.
/// What each one is: a play (an O, its cut, an X), the coach board, a
/// training cone, a book with its ribbon (Glossary), a path to a flag
/// (Guide), a jersey, the club house (Staff & venues), a session pass
/// (Private lessons), a player in a viewfinder (Player Study — 9 Dec 2026,
/// in the pack's grey, the one colour of it the others had left).
struct HubGlyph: View {
    enum Kind: CaseIterable { case plays, board, drills, glossary, guide, study, teams, staff, privateLessons }

    let kind: Kind
    /// nil = the kind's own colour.
    var tint: Color? = nil
    var size: CGFloat = 26

    var body: some View {
        Canvas { context, canvas in
            let s = min(canvas.width, canvas.height) / 24
            let ink = GraphicsContext.Shading.color(tint ?? kind.color)
            let stroke = StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: (x - r) * s, y: (y - r) * s, width: 2 * r * s, height: 2 * r * s))
            }
            func line(_ points: [(CGFloat, CGFloat)]) -> Path {
                var path = Path()
                path.addLines(points.map { p($0.0, $0.1) })
                return path
            }
            func draw(_ path: Path) { context.stroke(path, with: ink, style: stroke) }

            switch kind {
            case .plays:
                draw(circle(6, 17.5, 2.4))
                var cut = Path()
                cut.move(to: p(7.6, 15.4))
                cut.addCurve(to: p(15.6, 6), control1: p(8.8, 10.6), control2: p(11.6, 7.3))
                draw(cut)
                draw(line([(13, 4.9), (15.9, 5.9), (14.9, 8.8)]))
                draw(line([(15.5, 15.5), (19.5, 19.5)]))
                draw(line([(19.5, 15.5), (15.5, 19.5)]))

            case .board:
                draw(Path(roundedRect: CGRect(x: 5 * s, y: 4.5 * s, width: 14 * s, height: 16.5 * s),
                          cornerRadius: 3 * s, style: .continuous))
                var clip = Path()
                clip.move(to: p(9, 4.5)); clip.addLine(to: p(9, 3.8))
                clip.addQuadCurve(to: p(9.8, 3), control: p(9, 3))
                clip.addLine(to: p(14.2, 3))
                clip.addQuadCurve(to: p(15, 3.8), control: p(15, 3))
                clip.addLine(to: p(15, 4.5))
                draw(clip)
                draw(line([(9.5, 9), (14.5, 9)]))
                draw(line([(9.5, 12), (12.5, 12)]))
                draw(line([(9.5, 21), (9.5, 17.4), (14.5, 17.4), (14.5, 21)]))

            case .drills:
                var cone = line([(10.3, 4.5), (13.7, 4.5), (17.4, 18), (6.6, 18)])
                cone.closeSubpath()
                draw(cone)
                draw(line([(8.5, 11), (15.5, 11)]))
                draw(Path(roundedRect: CGRect(x: 4 * s, y: 18 * s, width: 16 * s, height: 2.5 * s),
                          cornerRadius: 1 * s, style: .continuous))

            case .glossary:
                var cover = Path()
                cover.move(to: p(5.5, 19.5)); cover.addLine(to: p(5.5, 6))
                cover.addQuadCurve(to: p(7, 4.5), control: p(5.5, 4.5))
                cover.addLine(to: p(18.5, 4.5)); cover.addLine(to: p(18.5, 17.5))
                draw(cover)
                var pages = Path()
                pages.move(to: p(18.5, 17.5)); pages.addLine(to: p(7.5, 17.5))
                pages.addCurve(to: p(5.5, 19.5), control1: p(6.4, 17.5), control2: p(5.5, 18.4))
                pages.addCurve(to: p(7.5, 21.5), control1: p(5.5, 20.6), control2: p(6.4, 21.5))
                pages.addLine(to: p(18.5, 21.5))
                draw(pages)
                draw(line([(12.5, 4.5), (12.5, 11), (14.25, 9.7), (16, 11), (16, 4.5)]))

            case .guide:
                draw(circle(6, 18, 2))
                let k: CGFloat = 1.517   // a quarter circle of radius 2.75
                var path = Path()
                path.move(to: p(8, 18)); path.addLine(to: p(15, 18))
                path.addCurve(to: p(17.75, 15.25), control1: p(15 + k, 18), control2: p(17.75, 15.25 + k))
                path.addCurve(to: p(15, 12.5), control1: p(17.75, 15.25 - k), control2: p(15 + k, 12.5))
                path.addLine(to: p(9, 12.5))
                path.addCurve(to: p(6.25, 9.75), control1: p(9 - k, 12.5), control2: p(6.25, 9.75 + k))
                path.addCurve(to: p(9, 7), control1: p(6.25, 9.75 - k), control2: p(9 - k, 7))
                path.addLine(to: p(14, 7))
                draw(path)
                draw(line([(17.5, 10), (17.5, 3.5), (20.5, 5.1), (17.5, 6.7)]))

            case .study:
                // Film Study (10 Dec 2026): a strip of film with its
                // perforations and a play mark.
                draw(Path(roundedRect: CGRect(x: 3.5 * s, y: 5.5 * s, width: 17 * s, height: 13 * s),
                          cornerRadius: 2 * s, style: .continuous))
                for x: CGFloat in [6.6, 10.2, 13.8, 17.4] {
                    context.fill(circle(x, 7.7, 0.8), with: ink)
                    context.fill(circle(x, 16.3, 0.8), with: ink)
                }
                var mark = Path()
                mark.move(to: p(10.4, 9.9)); mark.addLine(to: p(10.4, 14.1)); mark.addLine(to: p(14.2, 12))
                mark.closeSubpath()
                draw(mark)

            case .teams:
                draw(line([(9, 4), (5.2, 5.8), (3.5, 10), (6.3, 11.1), (6.3, 20),
                           (17.7, 20), (17.7, 11.1), (20.5, 10), (18.8, 5.8), (15, 4)]))
                var neck = Path()
                neck.move(to: p(9, 4))
                neck.addCurve(to: p(12, 6.3), control1: p(9.6, 5.5), control2: p(10.6, 6.3))
                neck.addCurve(to: p(15, 4), control1: p(13.4, 6.3), control2: p(14.4, 5.5))
                draw(neck)

            case .staff:
                draw(line([(3.5, 20.5), (20.5, 20.5)]))
                draw(line([(5.5, 20.5), (5.5, 9.2), (12, 5), (18.5, 9.2), (18.5, 20.5)]))
                draw(line([(10, 20.5), (10, 16), (14, 16), (14, 20.5)]))
                context.fill(circle(9.5, 11.5, 1.1), with: ink)
                context.fill(circle(14.5, 11.5, 1.1), with: ink)

            case .privateLessons:
                var pass = Path()
                pass.move(to: p(4.5, 6.5)); pass.addLine(to: p(19.5, 6.5))
                pass.addQuadCurve(to: p(20.5, 7.5), control: p(20.5, 6.5))
                pass.addLine(to: p(20.5, 10))
                pass.addCurve(to: p(18.5, 12), control1: p(19.4, 10), control2: p(18.5, 10.9))
                pass.addCurve(to: p(20.5, 14), control1: p(18.5, 13.1), control2: p(19.4, 14))
                pass.addLine(to: p(20.5, 16.5))
                pass.addQuadCurve(to: p(19.5, 17.5), control: p(20.5, 17.5))
                pass.addLine(to: p(4.5, 17.5))
                pass.addQuadCurve(to: p(3.5, 16.5), control: p(3.5, 17.5))
                pass.addLine(to: p(3.5, 14))
                pass.addCurve(to: p(5.5, 12), control1: p(4.6, 14), control2: p(5.5, 13.1))
                pass.addCurve(to: p(3.5, 10), control1: p(5.5, 10.9), control2: p(4.6, 10))
                pass.addLine(to: p(3.5, 7.5))
                pass.addQuadCurve(to: p(4.5, 6.5), control: p(3.5, 6.5))
                pass.closeSubpath()
                draw(pass)
                context.stroke(line([(15, 6.5), (15, 17.5)]), with: ink,
                               style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, dash: [1.4 * s, 2.2 * s]))
                draw(line([(7.5, 10.5), (11.5, 10.5)]))
                draw(line([(7.5, 13.5), (10, 13.5)]))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension HubGlyph.Kind {
    /// Notion's colours: the darker shade in the light, the lighter in the dark.
    var color: Color {
        let (light, dark): (String, String) = {
            switch self {
            case .plays:          return ("#337EA9", "#529CCA")   // blue
            case .board:          return ("#448361", "#4DAB9A")   // green
            case .drills:         return ("#D9730D", "#FFA344")   // orange
            case .glossary:       return ("#9F6B53", "#C29A84")   // brown
            case .guide:          return ("#C14C8A", "#E255A1")   // pink
            case .study:          return ("#787774", "#9B9A97")   // grey
            case .teams:          return ("#D44C47", "#FF7369")   // red
            case .staff:          return ("#9065B0", "#A982E0")   // purple
            case .privateLessons: return ("#CB912F", "#FFDC49")   // yellow
            }
        }()
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

/// The glyph on a soft tint of its colour, the corner a quarter-ish of the side.
struct HubGlyphTile: View {
    let kind: HubGlyph.Kind
    var size: CGFloat = 42

    var body: some View {
        HubGlyph(kind: kind, size: size * 0.62)
            .frame(width: size, height: size)
            .background(kind.color.opacity(0.17),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}
