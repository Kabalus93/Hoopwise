import SwiftUI

/// Court geometry for play diagrams, in metres (see `JournalCourtKind`), with room
/// around the lines for inbounders and labels.
enum JournalPlayCourt {
    static let margin = 1.3

    /// THE FULL COURT IS DRAWN UPRIGHT (17 Nov 2026, Luther: "full court
    /// should be vertical"): attacking UP, the basket we attack at the top
    /// like the half court's. Only the drawing turns — the stored metres keep
    /// x along the floor (0…28) and y across (0…15), so saved plays, the
    /// Claude connector's format, defense and playback are unchanged. Every
    /// court ↔ screen conversion goes through `point` / `courtPoint`.
    static func isUpright(_ kind: JournalCourtKind) -> Bool { kind == .full }

    /// The court's drawn size in metres (turned for an upright court).
    static func drawnSize(_ kind: JournalCourtKind) -> CGSize {
        let size = kind.size
        return isUpright(kind) ? CGSize(width: size.height, height: size.width) : CGSize(width: size.width, height: size.height)
    }

    /// Court metres → drawn metres (no margin): upright, x' = y, y' = 28 − x.
    static func turn(_ kind: JournalCourtKind) -> CGAffineTransform {
        isUpright(kind) ? CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: kind.size.width) : .identity
    }

    /// The drawing's size in metres, margins included.
    static func canvas(_ kind: JournalCourtKind) -> CGSize {
        let size = drawnSize(kind)
        return CGSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
    }

    static func aspectRatio(_ kind: JournalCourtKind) -> CGFloat {
        let c = canvas(kind)
        return c.width / c.height
    }

    /// Metres to points for a drawing `width` points wide.
    static func scale(_ kind: JournalCourtKind, width: CGFloat) -> CGFloat { width / canvas(kind).width }

    /// Court metres → points in a drawing at `scale`.
    static func point(_ p: JournalCourtPoint, scale: CGFloat, court: JournalCourtKind) -> CGPoint {
        let d = CGPoint(x: p.x, y: p.y).applying(turn(court))
        return CGPoint(x: (d.x + margin) * scale, y: (d.y + margin) * scale)
    }

    /// Points in a drawing at `scale` → court metres (the inverse of `point`).
    static func courtPoint(_ v: CGPoint, scale: CGFloat, court: JournalCourtKind) -> JournalCourtPoint {
        let d = CGPoint(x: v.x / scale - margin, y: v.y / scale - margin).applying(turn(court).inverted())
        return JournalCourtPoint(d.x, d.y)
    }

    // Sizes in metres, from the game plan's diagrams (20 units a metre).
    static let playerRadius = 0.55
    static let numberSize = 0.62
    static let defenderSize = 0.72
    static let noteSize = 0.56
    /// The action lines' blue on a printed sheet (a club sheet's navy).
    static let sheetLine = Color(red: 0.11, green: 0.17, blue: 0.70)
    /// A printed sheet's marks, measured from Luther's club sheet (7 Dec
    /// 2026, "make it a perfect match"), in metres of court.
    enum Sheet {
        static let courtLine = 0.035
        static let cutWidth = 0.1
        static let thinWidth = 0.085      // pass
        static let waveWidth = 0.075
        static let passDash = 0.27
        static let passGap = 0.12
        static let waveLength = 0.3
        static let waveAmplitude = 0.17
        static let arrowLength = 0.94
        static let arrowHalfWidth = 0.4
        static let arrowNotch = 0.25      // of the length
        static let numberSize = 0.9       // Helvetica Bold
        static let ringRadius = 0.64
        static let ringWidth = 0.065
        static let clearance = 0.6        // a hand-off's gap round each player
        static let numberClearance = 0.45 // a line leaves a bare number this close
        static let passReach = 0.32       // a pass's arrow tip this far from its receiver
        static let shotReach = 0.25       // a shot's arrow tip this far from the rim's centre
        static let shotHead = 0.6         // a shot's arrowhead, as a share of the others'
        static let smallestHead = 0.5     // a head on a short line shrinks this far, no further
        static let minimumTail = 0.45     // line showing behind every arrowhead
        static let screenBar = 0.75
        static let frame = 0.19
        static let handoffMark = 0.85
        static let handoffWidth = 0.045
    }
    static let lineWidth = 0.075
    static let courtLineWidth = 0.06
    static let arrowLength = 0.34
    static let screenBar = 0.9
    /// The hand-off "#", metres across.
    static let handoffMark = 0.62
    static let ballRadius = 0.2
    /// A cone's half width at the base.
    static let coneSize = 0.32
}

/// FIBA lines in the game plan's style: half court with the baseline at the
/// top, or the full floor attacking right.
struct JournalPlayCourtLines: Shape {
    let kind: JournalCourtKind

    func path(in rect: CGRect) -> Path {
        var p = Path()
        switch kind {
        case .half: half(&p)
        case .full: full(&p)
        }
        let s = rect.width / JournalPlayCourt.canvas(kind).width
        return p.applying(JournalPlayCourt.turn(kind)
            .concatenating(CGAffineTransform(translationX: JournalPlayCourt.margin, y: JournalPlayCourt.margin))
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }

    /// One end: lines, paint, free-throw half circle, three-point line,
    /// backboard and rim. `y` grows away from the baseline.
    private func half(_ p: inout Path) {
        p.addRect(CGRect(x: 0, y: 0, width: 15, height: 14))
        p.addRect(CGRect(x: 5.05, y: 0, width: 4.9, height: 5.8))
        p.move(to: CGPoint(x: 9.3, y: 5.8))
        p.addArc(center: CGPoint(x: 7.5, y: 5.8), radius: 1.8, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
        let basket = CGPoint(x: 7.5, y: 1.575)
        let corner = 2.99 - 1.575
        let start = atan2(corner, 6.6)
        p.move(to: CGPoint(x: 0.9, y: 0))
        p.addLine(to: CGPoint(x: 0.9, y: 2.99))
        p.addArc(center: basket, radius: 6.75, startAngle: .radians(.pi - start), endAngle: .radians(start), clockwise: true)
        p.addLine(to: CGPoint(x: 14.1, y: 0))
        p.move(to: CGPoint(x: 6.6, y: 1.2))
        p.addLine(to: CGPoint(x: 8.4, y: 1.2))
        p.addEllipse(in: CGRect(x: basket.x - 0.375, y: basket.y - 0.375, width: 0.75, height: 0.75))
    }

    /// The whole floor, attacking right: both ends mirrored about half court.
    private func full(_ p: inout Path) {
        p.addRect(CGRect(x: 0, y: 0, width: 28, height: 15))
        p.move(to: CGPoint(x: 14, y: 0))
        p.addLine(to: CGPoint(x: 14, y: 15))
        p.addEllipse(in: CGRect(x: 14 - 1.8, y: 7.5 - 1.8, width: 3.6, height: 3.6))
        for side in [false, true] {
            func x(_ v: Double) -> Double { side ? 28 - v : v }
            p.addRect(CGRect(x: min(x(0), x(5.8)), y: 5.05, width: 5.8, height: 4.9))
            // Free-throw half circle, towards half court.
            p.move(to: CGPoint(x: x(5.8), y: 5.7))
            p.addArc(center: CGPoint(x: x(5.8), y: 7.5), radius: 1.8, startAngle: .degrees(-90), endAngle: .degrees(90),
                     clockwise: side)
            let basket = CGPoint(x: x(1.575), y: 7.5)
            let corner = 2.99 - 1.575
            let a = atan2(6.6, corner)
            p.move(to: CGPoint(x: x(0), y: 0.9))
            p.addLine(to: CGPoint(x: x(2.99), y: 0.9))
            if side {
                p.addArc(center: basket, radius: 6.75, startAngle: .radians(-(.pi - a)), endAngle: .radians(.pi - a),
                         clockwise: true)
            } else {
                p.addArc(center: basket, radius: 6.75, startAngle: .radians(-a), endAngle: .radians(a), clockwise: false)
            }
            p.addLine(to: CGPoint(x: x(0), y: 14.1))
            p.move(to: CGPoint(x: x(1.2), y: 6.6))
            p.addLine(to: CGPoint(x: x(1.2), y: 8.4))
            p.addEllipse(in: CGRect(x: basket.x - 0.375, y: basket.y - 0.375, width: 0.75, height: 0.75))
        }
    }
}

/// The markings a printed sheet adds to the half court, as on a club's
/// sheet: the lane's hash marks, the no-charge arc, the dashed half of the
/// free-throw circle inside the lane, and the centre circle at half court.
/// `dashed` = only the dashed part (drawn apart, with a dash style).
struct JournalPlayCourtDetails: Shape {
    let kind: JournalCourtKind
    var dashed = false

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard kind == .half else { return p }
        let basket = CGPoint(x: 7.5, y: 1.575)
        if dashed {
            p.move(to: CGPoint(x: 9.3, y: 5.8))
            p.addArc(center: CGPoint(x: 7.5, y: 5.8), radius: 1.8, startAngle: .zero, endAngle: .degrees(180), clockwise: true)
            // No-charge semicircle, 1.25 m round the basket, facing the floor.
            p.move(to: CGPoint(x: basket.x + 1.25, y: basket.y))
            p.addArc(center: basket, radius: 1.25, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
        } else {
            // The inner lane lines a club sheet's court carries.
            p.move(to: CGPoint(x: 5.67, y: 0)); p.addLine(to: CGPoint(x: 5.67, y: 5.8))
            p.move(to: CGPoint(x: 9.33, y: 0)); p.addLine(to: CGPoint(x: 9.33, y: 5.8))
            // Lane hash marks, both sides.
            for y in [1.75, 2.6, 3.45, 4.3] {
                p.move(to: CGPoint(x: 5.05, y: y)); p.addLine(to: CGPoint(x: 4.85, y: y))
                p.move(to: CGPoint(x: 9.95, y: y)); p.addLine(to: CGPoint(x: 10.15, y: y))
            }
            // Sideline marks at 8.325 m from the baseline.
            p.move(to: CGPoint(x: 0, y: 8.325)); p.addLine(to: CGPoint(x: 0.3, y: 8.325))
            p.move(to: CGPoint(x: 15, y: 8.325)); p.addLine(to: CGPoint(x: 14.7, y: 8.325))
            // Centre circle, the half on this side of the line.
            p.move(to: CGPoint(x: 9.3, y: 14))
            p.addArc(center: CGPoint(x: 7.5, y: 14), radius: 1.8, startAngle: .zero, endAngle: .degrees(180), clockwise: true)
            p.move(to: CGPoint(x: 8.1, y: 14))
            p.addArc(center: CGPoint(x: 7.5, y: 14), radius: 0.6, startAngle: .zero, endAngle: .degrees(180), clockwise: true)
        }
        let s = rect.width / JournalPlayCourt.canvas(kind).width
        return p.applying(JournalPlayCourt.turn(kind)
            .concatenating(CGAffineTransform(translationX: JournalPlayCourt.margin, y: JournalPlayCourt.margin))
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

/// One step of a play, drawn like the game plan: the court, the actions in
/// ink, defenders as X (the one to read in amber), players as blue circles
/// and dashed circles where they end up. Pass `frame` to draw a moment of
/// the playback instead: players where they are, actions faint.
/// `compact` is for thumbnails: bigger marks, solid players, no numbers.
struct JournalPlayDiagramView: View {
    let diagram: JournalPlayDiagram
    let court: JournalCourtKind
    var frame: JournalPlayMath.PlayFrame?
    var compact = false
    /// The editor's Move tool: a dot on each bend point, to drag.
    var showsBends = false
    /// The editor's selection, haloed in the offense blue.
    var highlight: JournalPlayMath.PlayHit?
    /// Draw the step's kept annotations (off while the editor's own ink
    /// canvas shows them).
    var showsInk = true
    /// A team's faces in place of numbers, one player followed, defenders
    /// left off (PlayBubbles.swift).
    @Environment(\.playBubbles) private var bubbles
    @Environment(\.playFocus) private var focus
    @Environment(\.playHidesDefense) private var hidesDefense
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.playThemeOverride) private var themeOverride
    @Environment(\.playShowsAdvantage) private var showsAdvantage

    /// The Classic theme (PlayTheme.swift): a coaching sheet's look. Named
    /// `sheetStyle` because it began as the printed sheet's style.
    private var sheetStyle: Bool { (themeOverride ?? PlayThemeStore.shared.theme) == .classic }

    /// Marks grow in thumbnails and on a small court (the full court on a
    /// phone) so players and numbers stay readable. Classic keeps the
    /// sheet's proportions except in a thumbnail.
    private func markScale(_ s: CGFloat) -> CGFloat {
        compact ? 1.8 : (sheetStyle ? 1 : max(1, 17 / s))
    }

    var body: some View {
        // Read here so the court redraws when the device's theme changes.
        let classic = sheetStyle
        // Read here so the map comes and goes with the device's switch.
        let advantage = showsAdvantage && PlayAdvantageStore.shared.isOn && !compact && !hidesDefense
            && !diagram.defense.isEmpty
        Canvas { context, size in
            let s = JournalPlayCourt.scale(court, width: size.width)
            let lines = JournalPlayCourtLines(kind: court).path(in: CGRect(origin: .zero, size: size))
            // Classic's white paper first — it hid the areas and the map
            // when it was painted over them (10 Dec 2026).
            if classic { context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white)) }
            // Areas first: a wash on the floor, under the court's own lines.
            if !diagram.areas.isEmpty { drawAreas(in: &context, scale: s) }
            if advantage { drawAdvantage(in: &context, scale: s) }
            if classic {
                let w = max(0.4, JournalPlayCourt.Sheet.courtLine * s)
                let rect = CGRect(origin: .zero, size: size)
                context.stroke(lines, with: .color(.black), lineWidth: w)
                context.stroke(JournalPlayCourtDetails(kind: court).path(in: rect), with: .color(.black), lineWidth: w)
                context.stroke(JournalPlayCourtDetails(kind: court, dashed: true).path(in: rect), with: .color(.black),
                               style: StrokeStyle(lineWidth: w, dash: [0.22 * s, 0.16 * s]))
            } else {
                context.stroke(lines, with: .color(JPalette.courtLine),
                               lineWidth: max(0.6, JournalPlayCourt.courtLineWidth * s))
            }
            if classic {
                // The court's boundary drawn firm, as on the coaching sheet.
                let a = JournalPlayCourt.point(JournalCourtPoint(0, 0), scale: s, court: court)
                let far = court == .full ? JournalCourtPoint(28, 15) : JournalCourtPoint(15, 14)
                let b = JournalPlayCourt.point(far, scale: s, court: court)
                let frame = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
                context.stroke(Path(frame), with: .color(.black),
                               lineWidth: max(compact ? 0.8 : 1.2, JournalPlayCourt.Sheet.frame * s))
            }
            if diagram.lanes { drawLanes(in: &context, scale: s) }
            draw(in: &context, scale: s)
            if showsInk, let ink = diagram.ink,
               let image = PlayInkImages.image(ink, scale: s, size: size) {
                context.draw(Image(platformImage: image), in: CGRect(origin: .zero, size: size))
            }
        }
        // Classic is printed matter: its colours never follow dark mode.
        .environment(\.colorScheme, classic ? .light : colorScheme)
        .aspectRatio(JournalPlayCourt.aspectRatio(court), contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// AREAS (30 Nov 2026, Luther): the floor a player covers, as a wash in
    /// their colour — attackers the offense blue, defenders a muted red,
    /// nobody's a neutral grey. A soft radial fill, strongest where the
    /// player stands and fading toward the edge, and a hairline edge drawn
    /// as one smooth closed curve. Quiet on purpose: it sits under the court
    /// lines, it fades while the play moves, and following a player leaves
    /// only their area at full strength.
    private func drawAreas(in context: inout GraphicsContext, scale s: CGFloat) {
        for (i, area) in diagram.areas.enumerated() where area.outline.count >= 3 {
            let points = area.outline.map { JournalPlayCourt.point($0, scale: s, court: court) }
            let path = Self.closedCurve(points)
            let tint = Self.areaColor(owner: area.owner)
            let selected = highlight == .area(i)
            var layer = context
            var strength: Double = frame != nil ? 0.6 : 1
            if let focus, area.owner != focus { strength *= 0.35 }
            if area.owner.flatMap(JournalPlayDiagram.defenderIndex) != nil, hidesDefense { continue }
            layer.opacity = strength
            // Brightest at the owner (else the middle).
            let middle: CGPoint = {
                if let owner = area.owner, let at = diagram.start(of: owner) { return JournalPlayCourt.point(at, scale: s, court: court) }
                let c = JournalPlayMath.centroid(area.outline)
                return JournalPlayCourt.point(c, scale: s, court: court)
            }()
            let reach = points.map { hypot($0.x - middle.x, $0.y - middle.y) }.max() ?? 1
            // A dark court needs more of the colour to show the same wash.
            let lift: Double = colorScheme == .dark ? 1.9 : 1
            layer.fill(path, with: .radialGradient(
                Gradient(stops: [.init(color: tint.opacity((compact ? 0.20 : 0.17) * lift), location: 0),
                                 .init(color: tint.opacity((compact ? 0.10 : 0.06) * lift), location: 1)]),
                center: middle, startRadius: 0, endRadius: max(1, reach)))
            layer.stroke(path, with: .color(tint.opacity(selected ? 0.9 : min(0.7, 0.38 * lift))),
                         style: StrokeStyle(lineWidth: selected ? max(1.4, s * 0.06) : max(0.6, s * 0.03),
                                            lineJoin: .round, dash: selected ? [s * 0.3, s * 0.2] : []))
        }
    }

    /// THE ADVANTAGE MAP (JournalPlayAdvantage): warm where a catch would be
    /// open and worth taking, against where the defenders are at this moment.
    /// Soft (blurred cells) and under the court lines.
    private func drawAdvantage(in context: inout GraphicsContext, scale s: CGFloat) {
        let defense: [JournalCourtPoint] = {
            if let frame, frame.defense.count == diagram.defense.count { return frame.defense }
            return diagram.defense.map(\.at)
        }()
        let cell = 0.5
        let lift: Double = colorScheme == .dark && !sheetStyle ? 1.25 : 1
        // Kept inside the court's lines (the blur spread past them).
        let a0 = JournalPlayCourt.point(JournalCourtPoint(0, 0), scale: s, court: court)
        let a1 = JournalPlayCourt.point(court == .full ? JournalCourtPoint(28, 15) : JournalCourtPoint(15, 14), scale: s, court: court)
        var clipped = context
        clipped.clip(to: Path(CGRect(x: min(a0.x, a1.x), y: min(a0.y, a1.y), width: abs(a1.x - a0.x), height: abs(a1.y - a0.y))))
        clipped.drawLayer { layer in
            layer.addFilter(.blur(radius: max(2, CGFloat(cell) * s * 0.9)))
            for (at, value) in JournalPlayAdvantage.grid(defense: defense, court: court, cell: cell) where value > 0.3 {
                let t = (value - 0.3) / 0.7
                let color = Color(red: 0.98, green: 0.72 - 0.42 * t, blue: 0.18 - 0.05 * t)
                let a = JournalPlayCourt.point(JournalCourtPoint(at.x - cell / 2, at.y - cell / 2), scale: s, court: court)
                let b = JournalPlayCourt.point(JournalCourtPoint(at.x + cell / 2, at.y + cell / 2), scale: s, court: court)
                let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x) + 0.5, height: abs(b.y - a.y) + 0.5)
                layer.fill(Path(rect), with: .color(color.opacity(min(0.62, t * 0.55 * lift))))
            }
        }
    }

    /// A defender caught on a screen (JournalPlayDefenseMotion).
    static let caughtColor = Color(red: 0.98, green: 0.78, blue: 0.02)

    /// The colour of an area: who covers it.
    static func areaColor(owner: Int?) -> Color {
        guard let owner else { return JPalette.ink }
        return owner < 0 ? Color(red: 0.82, green: 0.30, blue: 0.27) : JPalette.play
    }

    /// One smooth closed curve through `points` (Catmull-Rom as Béziers).
    static func closedCurve(_ points: [CGPoint]) -> Path {
        var path = Path()
        let n = points.count
        guard n >= 3 else { return path }
        path.move(to: points[0])
        for i in 0..<n {
            let p0 = points[(i - 1 + n) % n], p1 = points[i], p2 = points[(i + 1) % n], p3 = points[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        path.closeSubpath()
        return path
    }

    /// The five lanes (19 Nov 2026, Luther): four dashed lines along the
    /// floor splitting its width into five equal lanes — two outside, two
    /// inside, the middle.
    private func drawLanes(in context: inout GraphicsContext, scale s: CGFloat) {
        var path = Path()
        for k in 1...4 {
            let a: JournalCourtPoint, b: JournalCourtPoint
            switch court {
            case .half:
                let x = 15.0 * Double(k) / 5
                (a, b) = (JournalCourtPoint(x, 0), JournalCourtPoint(x, 14))
            case .full:
                let y = 15.0 * Double(k) / 5
                (a, b) = (JournalCourtPoint(0, y), JournalCourtPoint(28, y))
            }
            path.move(to: JournalPlayCourt.point(a, scale: s, court: court))
            path.addLine(to: JournalPlayCourt.point(b, scale: s, court: court))
        }
        let width = max(0.8, JournalPlayCourt.courtLineWidth * s * 1.2)
        context.stroke(path, with: .color(JPalette.play.opacity(compact ? 0.35 : 0.45)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [s * 0.5, s * 0.4]))
    }

    /// The marks (no court lines), at `s` points a metre.
    func draw(in context: inout GraphicsContext, scale s: CGFloat) {
        // A printed sheet draws its action lines in the club sheet's blue.
        let ink = GraphicsContext.Shading.color(sheetStyle ? JournalPlayCourt.sheetLine : JPalette.ink)
        let anyHighlighted = diagram.actions.contains(where: \.isHighlighted)
        // A line's colour: on a sheet, the key actions blue and the rest black
        // once the coach has marked any (else all blue); in the app a
        // highlighted line is the offense blue.
        func lineShading(_ action: JournalPlayDiagram.Action) -> GraphicsContext.Shading {
            if sheetStyle {
                return .color(!anyHighlighted || action.isHighlighted ? JournalPlayCourt.sheetLine : .black)
            }
            return action.isHighlighted ? .color(JPalette.play) : ink
        }
        let k = markScale(s)
        let baseWidth = compact ? max(0.8, JournalPlayCourt.lineWidth * s * k) : max(1.2, JournalPlayCourt.lineWidth * s * min(k, 1.3))
        let width = sheetStyle ? max(1, JournalPlayCourt.Sheet.cutWidth * s * k) : baseWidth
        let r = sheetStyle ? JournalPlayCourt.Sheet.clearance * s : JournalPlayCourt.playerRadius * s * k

        // Cones on the floor, under everything that moves.
        for cone in diagram.cones {
            let c = JournalPlayCourt.point(cone, scale: s, court: court)
            let h = JournalPlayCourt.coneSize * s * (compact ? 1.6 : k)
            var tri = Path()
            tri.move(to: CGPoint(x: c.x, y: c.y - h * 1.15))
            tri.addLine(to: CGPoint(x: c.x + h, y: c.y + h * 0.75))
            tri.addLine(to: CGPoint(x: c.x - h, y: c.y + h * 0.75))
            tri.closeSubpath()
            context.fill(tri, with: .color(JPalette.cone))
            context.stroke(tri, with: .color(JPalette.background), lineWidth: max(0.6, width * 0.5))
        }

        // Actions under the players; faint while the play moves.
        var actionLayer = context
        if frame != nil { actionLayer.opacity = 0.22 }
        if case .action(let i)? = highlight, diagram.actions.indices.contains(i) {
            var halo = context
            halo.opacity = 0.35
            drawAction(diagram.actions[i], in: &halo, scale: s, k: k, shading: .color(JPalette.play),
                       width: width * 3.2, radius: r, keepsColor: true)
        }
        if let focus {
            // Following one player: everyone else's lines grey and faint,
            // theirs bold in the focus colour, a pass to them in it too.
            var others = context
            others.opacity = frame != nil ? 0.12 : 0.28
            var mine = context
            if frame != nil { mine.opacity = 0.55 }
            let tint = GraphicsContext.Shading.color(PlayFocusStyle.color)
            for action in diagram.actions where action.player != focus && action.receiver != focus {
                drawAction(action, in: &others, scale: s, k: k, shading: .color(.secondary), width: width,
                           radius: r, keepsColor: true, screenPart: .line)
            }
            for action in diagram.actions where action.receiver == focus && action.player != focus {
                drawAction(action, in: &mine, scale: s, k: k, shading: tint, width: width,
                           radius: r, keepsColor: true, screenPart: .line)
            }
            for action in diagram.actions where action.player == focus {
                drawAction(action, in: &mine, scale: s, k: k, shading: tint, width: width * 1.7,
                           radius: r, keepsColor: true, screenPart: .line)
            }
        } else {
            for action in diagram.actions {
                drawAction(action, in: &actionLayer, scale: s, k: k, shading: lineShading(action), width: width, radius: r,
                           screenPart: .line)
            }
        }
        if showsBends {
            let dot = max(4, r * 0.32)
            for action in diagram.actions {
                for bend in action.path.dropFirst().dropLast() {
                    let c = JournalPlayCourt.point(bend, scale: s, court: court)
                    let circle = Path(ellipseIn: CGRect(x: c.x - dot, y: c.y - dot, width: 2 * dot, height: 2 * dot))
                    context.fill(circle, with: .color(JPalette.background))
                    context.stroke(circle, with: .color(JPalette.play), lineWidth: max(1, width))
                }
            }
        }

        // Where players end up.
        if frame == nil && !sheetStyle {
            for spot in JournalPlayMath.endSpots(diagram) where focus == nil || spot.number == focus {
                let c = JournalPlayCourt.point(spot.at, scale: s, court: court)
                let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                context.stroke(ring, with: .color(JPalette.play),
                               style: StrokeStyle(lineWidth: max(compact ? 0.7 : 1, width * 0.85),
                                                  dash: compact ? [1.5, 1.5] : [3, 3]))
                if !compact {
                    context.draw(label("\(spot.number)", size: JournalPlayCourt.numberSize * s * k, weight: .regular)
                        .foregroundStyle(.secondary), at: c)
                }
            }
        }

        // Defenders.
        var defenseLayer = context
        if focus != nil { defenseLayer.opacity = 0.4 }
        for (i, defender) in diagram.defense.enumerated() where !hidesDefense {
            let at = frame.flatMap { i < $0.defense.count ? $0.defense[i] : nil } ?? defender.at
            let c = JournalPlayCourt.point(at, scale: s, court: court)
            let size = JournalPlayCourt.defenderSize * s * (compact ? 1.4 : k)
            let base = defender.isRead ? JPalette.read
                : (diagram.defenseColor.map { Color(hex: $0) } ?? (sheetStyle ? Color.black : Color.secondary))
            // Caught on a screen: yellow, with a soft halo, until he is back
            // in position.
            let caught = frame.flatMap { i < $0.caught.count ? $0.caught[i] : nil } ?? 0
            let tint = caught > 0.01 ? base.mix(with: Self.caughtColor, by: min(1, caught * 1.15)) : base
            if caught > 0.01 {
                let h = size * 0.78
                defenseLayer.fill(Path(ellipseIn: CGRect(x: c.x - h, y: c.y - h, width: 2 * h, height: 2 * h)),
                                  with: .radialGradient(Gradient(colors: [Self.caughtColor.opacity(0.42 * caught),
                                                                         Self.caughtColor.opacity(0)]),
                                                        center: c, startRadius: 0, endRadius: h))
            }
            defenseLayer.draw(Text(verbatim: "X").font(.system(size: size, weight: caught > 0.01 || sheetStyle ? .bold : .semibold)).foregroundStyle(tint), at: c)
            // Man-to-man: the man he guards, small beside the X (after a
            // switch, his new man).
            let current = frame.flatMap { i < $0.guards.count ? $0.guards[i] : nil } ?? defender.guards
            if !compact, diagram.defenseMode == .man, let man = current {
                defenseLayer.draw(Text(verbatim: "\(man)").font(.system(size: size * 0.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint), at: CGPoint(x: c.x + size * 0.48, y: c.y + size * 0.36))
            }
        }

        // Players and the ball.
        for player in diagram.offense {
            let at = frame?.players[player.number] ?? player.at
            let c = JournalPlayCourt.point(at, scale: s, court: court)
            let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            let followed = focus == player.number
            var layer = context
            if focus != nil && !followed { layer.opacity = 0.4 }
            let ring = followed ? PlayFocusStyle.color : (sheetStyle ? Color.black : JPalette.play)
            if compact {
                layer.fill(circle, with: .color(ring))
                continue
            }
            if let bubble = bubbles[player.number] {
                drawBubble(bubble, at: c, radius: r * 1.25, ring: ring, width: width * (followed ? 1.9 : 1.15),
                           numberSize: JournalPlayCourt.numberSize * s * k, in: &layer)
                continue
            }
            if sheetStyle {
                // As on a club's sheet: a bold number; the ball handler circled.
                let numberInk: Color = followed ? PlayFocusStyle.color : .black
                if frame == nil, diagram.balls.contains(player.number) {
                    let rr = JournalPlayCourt.Sheet.ringRadius * s
                    let ring = Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr))
                    layer.fill(ring, with: .color(.white))
                    layer.stroke(ring, with: .color(numberInk),
                                 lineWidth: JournalPlayCourt.Sheet.ringWidth * s * (followed ? 1.8 : 1))
                }
                layer.draw(Text(verbatim: "\(player.number)")
                    .font(.custom("Helvetica-Bold", fixedSize: JournalPlayCourt.Sheet.numberSize * s))
                    .foregroundStyle(numberInk), at: c)
                continue
            }
            layer.fill(circle, with: .color(JPalette.background))
            layer.fill(circle, with: .color(ring.opacity(0.14)))
            layer.stroke(circle, with: .color(ring), lineWidth: max(1.2, width * (followed ? 2 : 1.15)))
            layer.draw(label("\(player.number)", size: JournalPlayCourt.numberSize * s * k, weight: .semibold)
                .foregroundStyle(JPalette.ink), at: c)
        }
        // Every ball beside its holder (a second ball on the same player on
        // the other shoulder), or in flight.
        // Screens' T over the players (their lines went under).
        var screenLayer = context
        if frame != nil { screenLayer.opacity = 0.22 }
        for action in diagram.actions where action.kind == .screen {
            if let focus {
                var layer = context
                let mine = action.player == focus
                layer.opacity = mine ? (frame != nil ? 0.55 : 1) : (frame != nil ? 0.12 : 0.28)
                drawAction(action, in: &layer, scale: s, k: k,
                           shading: .color(mine ? PlayFocusStyle.color : .secondary),
                           width: mine ? width * 1.7 : width, radius: r, keepsColor: true, screenPart: .mark)
                continue
            }
            drawAction(action, in: &screenLayer, scale: s, k: k, shading: lineShading(action), width: width, radius: r,
                       screenPart: .mark)
        }

        // A ball IN FLIGHT (a pass, a shot) or resting at the rim is drawn ON
        // its line (18 Nov 2026, Luther: "the ball travels too far off the
        // drawn line") — only a held ball sits on its holder's shoulder.
        let ballsAt: [(at: CGPoint, held: Bool)] = {
            if let frame {
                let holders = frame.players.values.map { JournalPlayCourt.point($0, scale: s, court: court) }
                return frame.balls.map { ball in
                    let at = JournalPlayCourt.point(ball.at, scale: s, court: court)
                    let held = !ball.inFlight && holders.contains { hypot($0.x - at.x, $0.y - at.y) < r * 0.5 }
                    return (at, held)
                }
            }
            return diagram.balls.compactMap { diagram.player($0) }
                .map { (JournalPlayCourt.point($0.at, scale: s, court: court), true) }
        }()
        var drawnAt: [CGPoint] = []
        // Classic shows who has the ball by the ring round their number;
        // while the play moves the ball is drawn as usual.
        for (ball, held) in ballsAt where !(sheetStyle && held && frame == nil && !compact) {
            let br = JournalPlayCourt.ballRadius * s * k
            let shared = drawnAt.filter { hypot($0.x - ball.x, $0.y - ball.y) < 0.5 }.count
            drawnAt.append(ball)
            let side: CGFloat = shared % 2 == 0 ? 1 : -1
            let c = held ? CGPoint(x: ball.x + side * r * 0.78, y: ball.y - r * (0.78 - 0.9 * CGFloat(shared / 2))) : ball
            let dot = Path(ellipseIn: CGRect(x: c.x - br, y: c.y - br, width: 2 * br, height: 2 * br))
            context.fill(dot, with: .color(JCategory.court.color))
            context.stroke(dot, with: .color(JPalette.background), lineWidth: max(1, width * 0.7))
        }

        // The selected player or defender: a ring around it.
        let ringAt: CGPoint? = {
            switch highlight {
            case .player(let n)?: return diagram.player(n).map { JournalPlayCourt.point($0.at, scale: s, court: court) }
            case .defender(let i)? where diagram.defense.indices.contains(i):
                return JournalPlayCourt.point(diagram.defense[i].at, scale: s, court: court)
            case .cone(let i)? where diagram.cones.indices.contains(i):
                return JournalPlayCourt.point(diagram.cones[i], scale: s, court: court)
            default: return nil
            }
        }()
        if let c = ringAt {
            let rr = r * 1.4
            let ring = Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr))
            context.stroke(ring, with: .color(JPalette.play), lineWidth: max(1.5, width * 1.3))
        }

        // Notes on the court; a lone mark (①) in ink, like the game plan.
        for note in diagram.notes where frame == nil && !compact {
            let mark = note.text.count == 1
            context.draw(Text(verbatim: note.text)
                .font(.system(size: (mark ? JournalPlayCourt.defenderSize : JournalPlayCourt.noteSize) * s * k,
                              weight: mark ? .semibold : .regular))
                .foregroundStyle(mark || sheetStyle ? JPalette.ink : Color.secondary), at: JournalPlayCourt.point(note.at, scale: s, court: court))
        }
    }

    /// A person in place of a number: their photo (or initials) in a ring,
    /// the role number as a small badge at the lower right.
    private func drawBubble(_ bubble: PlayBubble, at c: CGPoint, radius rb: CGFloat, ring: Color, width: CGFloat,
                            numberSize: CGFloat, in context: inout GraphicsContext) {
        let rect = CGRect(x: c.x - rb, y: c.y - rb, width: 2 * rb, height: 2 * rb)
        let circle = Path(ellipseIn: rect)
        context.fill(circle, with: .color(bubble.backdrop ?? Color(white: 0.88)))
        if let image = bubble.image {
            var clipped = context
            clipped.clip(to: circle)
            let w = image.size.width, h = image.size.height
            let side = max(w, h) > 0 ? 2 * rb / min(w, h) : 1
            let drawn = CGSize(width: w * side, height: h * side)
            clipped.draw(Image(platformImage: image).resizable(),
                         in: CGRect(x: c.x - drawn.width / 2, y: c.y - drawn.height / 2, width: drawn.width, height: drawn.height))
        } else {
            context.draw(Text(verbatim: bubble.initials)
                .font(.system(size: rb * (bubble.initials.count > 1 ? 0.78 : 1.0), weight: .bold, design: .rounded))
                .foregroundStyle(Color(white: 0.2)), at: c)
        }
        context.stroke(circle, with: .color(ring), lineWidth: max(1.4, width))
        let br = max(rb * 0.42, numberSize * 0.62)
        let bc = CGPoint(x: c.x + rb * 0.74, y: c.y + rb * 0.74)
        let badge = Path(ellipseIn: CGRect(x: bc.x - br, y: bc.y - br, width: 2 * br, height: 2 * br))
        context.fill(badge, with: .color(ring))
        context.stroke(badge, with: .color(.white), lineWidth: max(0.8, width * 0.5))
        context.draw(Text(verbatim: "\(bubble.number)")
            .font(.system(size: br * 1.25, weight: .bold, design: .rounded)).monospacedDigit()
            .foregroundStyle(.white), at: bc)
    }

    private func label(_ text: String, size: CGFloat, weight: Font.Weight) -> Text {
        Text(verbatim: text).font(.system(size: size, weight: weight)).monospacedDigit()
    }

    // MARK: - Actions

    /// A screen's line goes under the players, its T over them, so a screen
    /// set against a teammate stays readable (18 Nov 2026).
    enum ScreenPart { case all, line, mark }

    private func drawAction(_ action: JournalPlayDiagram.Action, in context: inout GraphicsContext, scale s: CGFloat,
                            k: CGFloat, shading: GraphicsContext.Shading, width: CGFloat, radius r: CGFloat,
                            keepsColor: Bool = false, screenPart: ScreenPart = .all) {
        var points = action.path.map { JournalPlayCourt.point($0, scale: s, court: court) }
        guard points.count >= 2 else { return }
        if sheetStyle {
            // As on a club sheet: a line leaves the NUMBER (or the ball
            // handler's ring) close by, and its arrow points at the spot
            // the player goes to — nothing is drawn there to stop short of.
            // A pass stops short of its receiver's number.
            let holds = diagram.balls.contains(action.player)
            // A player who has already moved in this step (a cut to the rim,
            // then the shot) acts from a spot where no number is drawn: the
            // line starts there, with nothing to stand clear of.
            let standing = diagram.offense.first { $0.number == action.player }
                .map { hypot($0.at.x - action.path[0].x, $0.at.y - action.path[0].y) < 0.3 } ?? true
            // A photo in place of the number (a sheet with people on it) is a
            // wider circle: lines leave it, and a pass stops at its edge.
            let photo = (JournalPlayCourt.Sheet.clearance * 1.25 + 0.1) * s
            if standing {
                let start = bubbles[action.player] != nil ? photo
                    : (holds ? JournalPlayCourt.Sheet.ringRadius + 0.1 : JournalPlayCourt.Sheet.numberClearance) * s
                points[0] = Self.moved(points[0], toward: points[1], by: start)
            }
            let n = points.count - 1
            if action.kind == .pass || action.kind == .shot {
                var gap = action.kind == .pass ? JournalPlayCourt.Sheet.passReach * s : JournalPlayCourt.Sheet.shotReach * s
                if action.kind == .pass, let to = action.receiver, bubbles[to] != nil { gap = photo }
                points[n] = Self.moved(points[n], toward: points[n - 1], by: gap)
            }
        } else {
            // Leave the player's circle, and stop short of where it lands.
            points[0] = Self.moved(points[0], toward: points[1], by: r)
            if action.kind != .screen && action.kind != .handoff {
                let n = points.count - 1
                points[n] = Self.moved(points[n], toward: points[n - 1], by: r + width)
            }
        }
        var curve = action.isStraight ? Self.polyline(points) : Self.smooth(points)
        // A shot is red, and so is a dribble that finishes at the rim (a drive).
        let toRim = action.kind == .shot
            || (action.kind == .dribble && action.path.last.map(court.isAtBasket) == true)
        // (The selection halo keeps its blue.)
        let shading = toRim && !keepsColor ? GraphicsContext.Shading.color(JPalette.shot) : shading
        // An arrowed line stops at the arrow's BASE and the arrow points the
        // way the line arrives (Luther, November 2026: a dribble's last tooth
        // ran into the triangle's corner).
        // A printed sheet's head is notched: the line runs into the notch.
        // On a sheet an arrowhead never stands without its line (Luther, 8 Dec
        // 2026: a short shot at the rim was a red head and nothing else): a
        // shot's head is smaller, any head shrinks — to half at most — when
        // its line is short, and a line still too short is drawn back past
        // its start until a tail shows.
        var headScale: CGFloat = 1
        if sheetStyle, action.kind != .screen, action.kind != .handoff {
            let full = JournalPlayCourt.Sheet.arrowLength * (1 - JournalPlayCourt.Sheet.arrowNotch) * s * k
            let tail = JournalPlayCourt.Sheet.minimumTail * s * k
            if action.kind == .shot { headScale = JournalPlayCourt.Sheet.shotHead }
            let total = Self.length(of: curve)
            if total < full * headScale + tail {
                headScale = max(JournalPlayCourt.Sheet.smallestHead, min(headScale, (total - tail) / full))
            }
            let missing = full * headScale + tail - total
            if missing > 0.5, points.count >= 2 {
                points[0] = Self.moved(points[0], toward: points[1], by: -missing)
                curve = action.isStraight ? Self.polyline(points) : Self.smooth(points)
            }
        }
        let headLength = sheetStyle
            ? JournalPlayCourt.Sheet.arrowLength * (1 - JournalPlayCourt.Sheet.arrowNotch) * s * k * headScale
            : JournalPlayCourt.arrowLength * s * k
        let head = Self.arrowFit(curve, length: headLength)
        let line = head?.line ?? curve
        switch action.kind {
        case .cut, .shot:
            context.stroke(line, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            if let head { arrow(head, in: &context, scale: s, k: k, shading: shading, size: headScale) }
        case .pass where sheetStyle:
            context.stroke(line, with: shading,
                           style: StrokeStyle(lineWidth: max(0.8, JournalPlayCourt.Sheet.thinWidth * s * k), lineCap: .butt,
                                              dash: [JournalPlayCourt.Sheet.passDash * s * k, JournalPlayCourt.Sheet.passGap * s * k]))
            if let head { arrow(head, in: &context, scale: s, k: k, shading: shading, size: headScale) }
        case .dribble where sheetStyle:
            context.stroke(Self.wave(along: line, scale: s * k), with: shading,
                           style: StrokeStyle(lineWidth: max(0.8, JournalPlayCourt.Sheet.waveWidth * s * k), lineCap: .round, lineJoin: .round))
            if let head { arrow(head, in: &context, scale: s, k: k, shading: shading, size: headScale) }
        case .pass:
            context.stroke(line, with: shading,
                           style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [5 * width / 1.5, 4 * width / 1.5]))
            if let head { arrow(head, in: &context, scale: s, k: k, shading: shading, size: headScale) }
        case .dribble:
            context.stroke(Self.zigzag(along: line, scale: s * k), with: shading,
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            if let head { arrow(head, in: &context, scale: s, k: k, shading: shading, size: headScale) }
        case .handoff:
            // The hand-off mark — two bars struck through (Luther's reference) —
            // midway between the two circles, with a line from the giver
            // when they stand further apart.
            let raw = action.path.map { JournalPlayCourt.point($0, scale: s, court: court) }
            let a = raw[0], b = raw[raw.count - 1]
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max((dx * dx + dy * dy).squareRoot(), 0.001)
            let ux = dx / len, uy = dy / len
            let edgeA = CGPoint(x: a.x + ux * r, y: a.y + uy * r)
            let edgeB = CGPoint(x: b.x - ux * r, y: b.y - uy * r)
            let size = (sheetStyle ? JournalPlayCourt.Sheet.handoffMark : JournalPlayCourt.handoffMark) * s * k
            let between = max(0, len - 2 * r)
            // The mark sits next to the receiver, its middle a mark's length
            // from his circle (or midway when they are close).
            let back = min(size * 0.75, between / 2)
            let c = CGPoint(x: edgeB.x - ux * back, y: edgeB.y - uy * back)
            // Classic draws the mark alone, where the two meet (the coaching
            // sheet has no line to it — the giver's dribble brings him there).
            if !sheetStyle && between > size * 1.6 {
                var stem = Path()
                stem.move(to: edgeA)
                stem.addLine(to: CGPoint(x: c.x - ux * size / 2, y: c.y - uy * size / 2))
                context.stroke(stem, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            let h = size / 2, g = size * 0.22
            var mark = Path()
            // Classic stands the mark upright on the page, as a coaching
            // sheet does: two vertical bars, one level strike, a little wider.
            let mx: CGFloat = sheetStyle ? 1 : ux, my: CGFloat = sheetStyle ? 0 : uy
            let strike = sheetStyle ? size * 0.62 : h
            // Two bars across the line …
            for side in [-g, g] {
                let o = CGPoint(x: c.x + mx * side, y: c.y + my * side)
                mark.move(to: CGPoint(x: o.x - my * h, y: o.y + mx * h))
                mark.addLine(to: CGPoint(x: o.x + my * h, y: o.y - mx * h))
            }
            // … struck through by one along it (Luther: "two vertical bars
            // strikethrough by one").
            mark.move(to: CGPoint(x: c.x - mx * strike, y: c.y - my * strike))
            mark.addLine(to: CGPoint(x: c.x + mx * strike, y: c.y + my * strike))
            // Classic: the thin "‡" of a coaching sheet.
            let markWidth = sheetStyle ? max(0.7, JournalPlayCourt.Sheet.handoffWidth * s * k) : width * 1.15
            context.stroke(mark, with: shading, style: StrokeStyle(lineWidth: markWidth, lineCap: sheetStyle ? .butt : .round))
        case .screen:
            if screenPart != .mark {
                context.stroke(curve, with: shading, style: StrokeStyle(lineWidth: width * 1.15, lineCap: .round))
            }
            guard screenPart != .line else { break }
            let end = points[points.count - 1], before = points[points.count - 2]
            let dx = end.x - before.x, dy = end.y - before.y
            let len = max((dx * dx + dy * dy).squareRoot(), 0.001)
            let half = (sheetStyle ? JournalPlayCourt.Sheet.screenBar : JournalPlayCourt.screenBar) * s * k / 2
            // The bar stands just PAST the screener's circle where he ends
            // (18 Nov 2026, Luther: "the screener is literally over the
            // sign"), the stem running on to it, so the T stays visible.
            let ux = dx / len, uy = dy / len
            let reach = sheetStyle ? 0 : r + width * 2
            let foot = CGPoint(x: end.x + ux * reach, y: end.y + uy * reach)
            var stem = Path()
            stem.move(to: end)
            stem.addLine(to: foot)
            context.stroke(stem, with: shading, style: StrokeStyle(lineWidth: width * 1.15, lineCap: .round))
            var bar = Path()
            bar.move(to: CGPoint(x: foot.x - uy * half, y: foot.y + ux * half))
            bar.addLine(to: CGPoint(x: foot.x + uy * half, y: foot.y - ux * half))
            context.stroke(bar, with: shading, style: StrokeStyle(lineWidth: width * 1.15, lineCap: .round))
        }
    }

    /// Where an arrowhead of `length` sits on `curve`: its tip at the end,
    /// the direction the curve arrives from (over the head's own length, not
    /// the last drawn point, which a curve does not head straight from), and
    /// the curve trimmed to end at the head's base.
    struct ArrowFit {
        var line: Path
        var tip: CGPoint
        var ux: CGFloat
        var uy: CGFloat
    }

    static func arrowFit(_ curve: Path, length l: CGFloat) -> ArrowFit? {
        let points = sample(curve, step: max(l / 6, 0.5))
        guard points.count >= 2, let tip = points.last else { return nil }
        var total: CGFloat = 0
        for i in 1..<points.count { total += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) }
        guard total > 0.001 else { return nil }
        // The point one head-length back along the curve.
        var back = points[0], walked: CGFloat = 0
        for i in stride(from: points.count - 1, to: 0, by: -1) {
            walked += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
            back = points[i - 1]
            if walked >= l { break }
        }
        let dx = tip.x - back.x, dy = tip.y - back.y
        let len = max((dx * dx + dy * dy).squareRoot(), 0.001)
        let line = total > l * 1.2 ? curve.trimmedPath(from: 0, to: 1 - l / total) : curve
        return ArrowFit(line: line, tip: tip, ux: dx / len, uy: dy / len)
    }

    private func arrow(_ fit: ArrowFit, in context: inout GraphicsContext, scale s: CGFloat, k: CGFloat,
                       shading: GraphicsContext.Shading, size: CGFloat = 1) {
        let end = fit.tip, ux = fit.ux, uy = fit.uy
        if sheetStyle {
            // The club sheet's dart: a notched back.
            let l = JournalPlayCourt.Sheet.arrowLength * s * k * size
            let w = JournalPlayCourt.Sheet.arrowHalfWidth * s * k * size
            let n = l * (1 - JournalPlayCourt.Sheet.arrowNotch)
            var dart = Path()
            dart.move(to: end)
            dart.addLine(to: CGPoint(x: end.x - ux * l - uy * w, y: end.y - uy * l + ux * w))
            dart.addLine(to: CGPoint(x: end.x - ux * n, y: end.y - uy * n))
            dart.addLine(to: CGPoint(x: end.x - ux * l + uy * w, y: end.y - uy * l - ux * w))
            dart.closeSubpath()
            context.fill(dart, with: shading)
            return
        }
        let l = JournalPlayCourt.arrowLength * s * k, w = l * 0.55
        var head = Path()
        head.move(to: end)
        head.addLine(to: CGPoint(x: end.x - ux * l - uy * w, y: end.y - uy * l + ux * w))
        head.addLine(to: CGPoint(x: end.x - ux * l + uy * w, y: end.y - uy * l - ux * w))
        head.closeSubpath()
        context.fill(head, with: shading)
    }

    static func length(of curve: Path) -> CGFloat {
        let points = sample(curve, step: 1)
        var total: CGFloat = 0
        for i in points.indices.dropFirst() { total += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) }
        return total
    }

    static func moved(_ p: CGPoint, toward q: CGPoint, by distance: CGFloat) -> CGPoint {
        let dx = q.x - p.x, dy = q.y - p.y
        let len = (dx * dx + dy * dy).squareRoot()
        guard len > distance * 1.5 else { return p }
        return CGPoint(x: p.x + dx / len * distance, y: p.y + dy / len * distance)
    }

    /// Straight segments through the points, corners kept.
    static func polyline(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    /// Straight for two points, a curve through the middle points otherwise
    /// (Catmull-Rom), like the game plan's drawn curves.
    static func smooth(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.move(to: points[0])
        guard points.count > 2 else {
            path.addLine(to: points[1])
            return path
        }
        // CLEAN ARCS (7 Dec 2026, Luther: a one-bend cut "seems crooked" next
        // to a club sheet's single arc). Catmull-Rom with the end points
        // doubled ran straight off each end and kinked at the bend; the ends
        // now take the tangent of the parabola through their first three
        // points, so one bend draws one smooth arc through it.
        let n = points.count - 1
        func tangent(_ i: Int) -> CGPoint {
            if i == 0 {
                return CGPoint(x: -1.5 * points[0].x + 2 * points[1].x - 0.5 * points[2].x,
                               y: -1.5 * points[0].y + 2 * points[1].y - 0.5 * points[2].y)
            }
            if i == n {
                return CGPoint(x: 1.5 * points[n].x - 2 * points[n - 1].x + 0.5 * points[n - 2].x,
                               y: 1.5 * points[n].y - 2 * points[n - 1].y + 0.5 * points[n - 2].y)
            }
            return CGPoint(x: (points[i + 1].x - points[i - 1].x) / 2, y: (points[i + 1].y - points[i - 1].y) / 2)
        }
        for i in 0..<n {
            let p1 = points[i], p2 = points[i + 1], t1 = tangent(i), t2 = tangent(i + 1)
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + t1.x / 3, y: p1.y + t1.y / 3),
                          control2: CGPoint(x: p2.x - t2.x / 3, y: p2.y - t2.y / 3))
        }
        return path
    }

    /// The dribble's zigzag: half-metre teeth either side of the path (at
    /// least six on a short line, so a small one still reads as a zigzag
    /// rather than a bent stroke), back on the path for one straight tooth
    /// into the arrow's base.
    /// A printed sheet's dribble: a tight sine wave along the line, flat at
    /// both ends so it leaves the player and enters the arrow cleanly.
    static func wave(along curve: Path, scale s: CGFloat) -> Path {
        // Even points every ~0.02 m along the line (the curve's own samples
        // are too coarse for a 0.29 m wave).
        let coarse = sample(curve, step: 0.1)
        guard coarse.count > 1 else { return curve }
        var cum: [CGFloat] = [0]
        for i in 1..<coarse.count { cum.append(cum[i - 1] + hypot(coarse[i].x - coarse[i - 1].x, coarse[i].y - coarse[i - 1].y)) }
        let total = cum.last ?? 0
        guard total > 1 else { return curve }
        let ds = max(0.02 * s, 0.2)
        let count = max(8, Int((total / ds).rounded()))
        var pts: [CGPoint] = []
        var j = 1
        for i in 0...count {
            let d = total * CGFloat(i) / CGFloat(count)
            while j < coarse.count - 1 && cum[j] < d { j += 1 }
            let span = max(cum[j] - cum[j - 1], 0.0001)
            pts.append(lerp(coarse[j - 1], coarse[j], min(1, max(0, (d - cum[j - 1]) / span))))
        }
        let lambda = JournalPlayCourt.Sheet.waveLength * s
        let amp = JournalPlayCourt.Sheet.waveAmplitude * s
        // Whole waves, so the line ends on its axis.
        let cycles = max(1, (total / lambda).rounded())
        // The direction over a short window, so bends stay smooth.
        let w = max(1, Int((0.12 * s / (total / CGFloat(count))).rounded()))
        var path = Path()
        for i in 0...count {
            let a = pts[max(0, i - w)], b = pts[min(count, i + w)]
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max(hypot(dx, dy), 0.001)
            let off = amp * sin(2 * .pi * cycles * CGFloat(i) / CGFloat(count))
            let p = CGPoint(x: pts[i].x - dy / len * off, y: pts[i].y + dx / len * off)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }

    static func zigzag(along curve: Path, scale s: CGFloat) -> Path {
        let dense = sample(curve, step: max(0.05 * s, 0.5))
        var length: CGFloat = 0
        if dense.count > 1 {
            for i in 1..<dense.count { length += hypot(dense[i].x - dense[i - 1].x, dense[i].y - dense[i - 1].y) }
        }
        let step = min(0.5 * s, max(length / 7, 1))
        let samples = sample(curve, step: step)
        var zig = Path()
        guard let first = samples.first else { return curve }
        zig.move(to: first)
        let amplitude = min(0.25 * s, step * 0.6)
        for i in 1..<max(samples.count - 2, 1) {
            let a = samples[i - 1], b = samples[i]
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max((dx * dx + dy * dy).squareRoot(), 0.001)
            let o = (i % 2 == 0 ? 1 : -1) * amplitude
            zig.addLine(to: CGPoint(x: b.x - dy / len * o, y: b.y + dx / len * o))
        }
        if samples.count >= 3 { zig.addLine(to: samples[samples.count - 2]) }
        if let last = samples.last { zig.addLine(to: last) }
        return zig
    }

    /// Points every `step` along a path.
    static func sample(_ path: Path, step: CGFloat) -> [CGPoint] {
        var dense: [CGPoint] = []
        path.forEach { element in
            switch element {
            case .move(let p): dense.append(p)
            case .line(let p):
                if let a = dense.last { for k in 1...8 { dense.append(lerp(a, p, CGFloat(k) / 8)) } }
            case .curve(let p, let c1, let c2):
                if let a = dense.last {
                    for k in 1...16 {
                        let t = CGFloat(k) / 16, u = 1 - t
                        dense.append(CGPoint(
                            x: u * u * u * a.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p.x,
                            y: u * u * u * a.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p.y))
                    }
                }
            case .quadCurve(let p, let c):
                if let a = dense.last {
                    for k in 1...12 {
                        let t = CGFloat(k) / 12, u = 1 - t
                        dense.append(CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * p.x,
                                             y: u * u * a.y + 2 * u * t * c.y + t * t * p.y))
                    }
                }
            case .closeSubpath: break
            }
        }
        guard var last = dense.first else { return [] }
        var out = [last]
        var carried: CGFloat = 0
        for p in dense.dropFirst() {
            let d = hypot(p.x - last.x, p.y - last.y)
            carried += d
            if carried >= step {
                out.append(p)
                carried = 0
            }
            last = p
        }
        if let end = dense.last, out.last != end { out.append(end) }
        return out
    }

    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

/// The legend from the game plan: how to read every diagram.
struct JournalPlayLegend: View {
    private struct Item: Identifiable {
        let id: Int
        let title: JPString
        let diagram: JournalPlayDiagram
    }

    private static func item(_ id: Int, _ title: JPString, _ diagram: JournalPlayDiagram) -> Item {
        Item(id: id, title: title, diagram: diagram)
    }

    /// The game plan's legend, in its order, plus the ball.
    private static let items: [Item] = {
        typealias P = JournalCourtPoint
        let line = [P(-0.6, 1), P(2.8, 1)]
        return [
            item(0, "Offense", JournalPlayDiagram(offense: [.init(number: 1, at: P(1, 1))])),
            item(1, "Defender", JournalPlayDiagram(defense: [.init(at: P(1, 1))])),
            item(2, "Cut or run", JournalPlayDiagram(actions: [.init(kind: .cut, player: 0, path: line)])),
            item(3, "Pass", JournalPlayDiagram(actions: [.init(kind: .pass, player: 0, path: line)])),
            item(10, "Hand-off", JournalPlayDiagram(actions: [.init(kind: .handoff, player: 0, path: [P(-0.8, 1), P(2.4, 1)])])),
            item(9, "Shot (a drive to the basket is red too)",
                 JournalPlayDiagram(actions: [.init(kind: .shot, player: 0, path: line)])),
            item(4, "legend.dribble",
                 JournalPlayDiagram(actions: [.init(kind: .dribble, player: 0, path: line)])),
            item(5, "Screen", JournalPlayDiagram(actions: [.init(kind: .screen, player: 0, path: [P(-0.6, 1), P(2.2, 1)])])),
            item(6, "End spot", JournalPlayDiagram(offense: [.init(number: 1, at: P(-3, 1))],
                                            actions: [.init(kind: .cut, player: 1, path: [P(-3, 1), P(1, 1)])])),
            item(7, "Defender to read", JournalPlayDiagram(defense: [.init(at: P(1, 1), isRead: true)])),
            item(8, "Ball", JournalPlayDiagram(offense: [.init(number: 1, at: P(1, 1))], ball: 1)),
            item(11, "Key action", JournalPlayDiagram(actions: [.init(kind: .cut, player: 0, path: line, highlight: true)])),
        ]
    }()

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                  alignment: .leading, spacing: JSpacing.s) {
            // Classic draws no end-spot circle: the arrow points at the spot.
            let classic = PlayThemeStore.shared.theme == .classic
            ForEach(Self.items.filter { !(classic && $0.id == 6) }) { item in
                HStack(spacing: JSpacing.xs) {
                    JournalPlayMark(diagram: item.diagram)
                        .frame(width: 56, height: 28)
                    JText(item.title)
                        .font(.footnote)
                }
            }
        }
    }
}

/// A tiny drawing of a mark, no court: the legend and the editor's tools.
/// Draws a 4 × 2 m window around the point (1, 1).
struct JournalPlayMark: View {
    let diagram: JournalPlayDiagram
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Classic marks are ink on white paper, whatever the appearance.
        let classic = PlayThemeStore.shared.theme == .classic
        Canvas { context, size in
            if classic { context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(.white)) }
            // A 4 × 2 m window around (1, 1).
            let s = size.height / 2
            context.translateBy(x: size.width / 2 - (1 + JournalPlayCourt.margin) * s, y: size.height / 2 - (1 + JournalPlayCourt.margin) * s)
            JournalPlayDiagramView(diagram: diagram, court: .half).draw(in: &context, scale: s)
        }
        .environment(\.colorScheme, classic ? .light : scheme)
        .accessibilityHidden(true)
    }
}
