import SwiftUI

// HOW A REEL DRAWING LOOKS (Film Study, 10 Dec 2026). One description of
// every mark, used by the editor's picture (a SwiftUI Canvas) and by the
// export (the same paths as CAShapeLayers), so what the coach drew is what
// the video shows. Arrows follow the play editor's line kinds: a cut is
// solid, a pass dashed, a dribble a zigzag, a screen ends in a T.

enum ReelDrawingRenderer {
    /// The stroke width for a picture of this size.
    static func lineWidth(in size: CGSize) -> CGFloat { max(3, size.width * 0.0045) }

    /// The drawn path of a mark (whole — trim it for drawing on).
    static func path(_ d: ReelDrawing, in size: CGSize) -> Path {
        let pts = d.points.map { $0.point(in: size) }
        switch d.kind {
        case .pen:
            return smooth(pts)
        case .line:
            guard let a = pts.first, let b = pts.last else { return Path() }
            var p = Path(); p.move(to: a); p.addLine(to: b); return p
        case .arrow:
            let base = curve(pts)
            if d.arrow == .dribble { return zigzag(base, amplitude: lineWidth(in: size) * 1.8) }
            return base
        case .circle, .spotlight, .zoom:
            let box = d.box
            return Path(ellipseIn: CGRect(x: box.minX * size.width, y: box.minY * size.height,
                                          width: max(2, box.width * size.width), height: max(2, box.height * size.height)))
        case .text:
            return Path()
        }
    }

    /// The arrowhead (or a screen's T) at the end of an arrow.
    static func head(_ d: ReelDrawing, in size: CGSize) -> Path? {
        guard d.kind == .arrow else { return nil }
        let pts = d.points.map { $0.point(in: size) }
        guard pts.count >= 2, let end = pts.last else { return nil }
        // The direction it arrives from, over the last stretch of the curve.
        let from = pts.count > 2 ? pts[pts.count - 2] : pts[0]
        let angle = atan2(end.y - from.y, end.x - from.x)
        let w = lineWidth(in: size)
        var p = Path()
        if d.arrow == .screen {
            let half: CGFloat = w * 3.2
            let nx: CGFloat = -sin(angle) * half
            let ny: CGFloat = cos(angle) * half
            p.move(to: CGPoint(x: end.x + nx, y: end.y + ny))
            p.addLine(to: CGPoint(x: end.x - nx, y: end.y - ny))
            return p
        }
        let length: CGFloat = w * 4.2
        let spread: CGFloat = 0.45
        let leftAngle: CGFloat = angle - spread
        let rightAngle: CGFloat = angle + spread
        let left = CGPoint(x: end.x - length * cos(leftAngle), y: end.y - length * sin(leftAngle))
        let right = CGPoint(x: end.x - length * cos(rightAngle), y: end.y - length * sin(rightAngle))
        p.move(to: end)
        p.addLine(to: left)
        p.addLine(to: right)
        p.closeSubpath()
        return p
    }

    /// Grows a shape about its own centre.
    static func scaledAbout(_ box: CGRect, _ k: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: box.midX, y: box.midY).scaledBy(x: k, y: k).translatedBy(x: -box.midX, y: -box.midY)
    }

    static func dash(_ d: ReelDrawing, in size: CGSize) -> [CGFloat] {
        d.kind == .arrow && d.arrow == .pass ? [lineWidth(in: size) * 3, lineWidth(in: size) * 2.2] : []
    }

    /// Draws the visible marks into a Canvas context.
    static func draw(_ items: [(drawing: ReelDrawing, progress: Double)], in context: inout GraphicsContext, size: CGSize,
                     selected: UUID? = nil) {
        let w = lineWidth(in: size)
        for (d, progress) in items {
            let color = Color(hex: d.color)
            let p = min(1, max(0, progress))
            switch d.kind {
            case .spotlight where d.track != nil:
                // A FOLLOWED athlete: the rest of the picture dims, a soft
                // light and a ring stay on them as they move.
                let ring = path(d, in: size)
                var dim = Path(CGRect(origin: .zero, size: size))
                dim.addPath(ring.applying(scaledAbout(ring.boundingRect, 1.25)))
                context.fill(dim, with: .color(.black.opacity(0.42 * p)), style: FillStyle(eoFill: true))
                let box = ring.boundingRect
                context.fill(ring.applying(scaledAbout(box, 1.25)),
                             with: .radialGradient(Gradient(colors: [color.opacity(0.22 * p), .clear]),
                                                   center: CGPoint(x: box.midX, y: box.midY), startRadius: 0,
                                                   endRadius: max(box.width, box.height) * 0.7))
                context.stroke(ring, with: .color(color.opacity(p)), lineWidth: w * 0.9)
            case .spotlight:
                let box = path(d, in: size).boundingRect
                let centre = CGPoint(x: box.midX, y: box.midY)
                let r = max(box.width, box.height) / 2 + w * 4
                context.fill(path(d, in: size).applying(.identity),
                             with: .radialGradient(Gradient(colors: [color.opacity(0.45 * p), color.opacity(0.05 * p)]),
                                                   center: centre, startRadius: 0, endRadius: r))
                context.stroke(path(d, in: size), with: .color(color.opacity(p)), lineWidth: w)
            case .text:
                guard let at = d.points.first?.point(in: size) else { continue }
                let label = (d.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !label.isEmpty else { continue }
                let font = Font.system(size: max(14, size.width * 0.022), weight: .bold)
                let text = context.resolve(Text(label).font(font).foregroundStyle(color))
                let measured = text.measure(in: CGSize(width: size.width * 0.45, height: size.height))
                let box = CGRect(x: at.x, y: at.y, width: measured.width + w * 5, height: measured.height + w * 3)
                context.opacity = p
                context.fill(Path(roundedRect: box, cornerRadius: w * 2.5), with: .color(.black.opacity(0.82)))
                context.draw(text, in: box.insetBy(dx: w * 2.5, dy: w * 1.5))
                context.opacity = 1
            case .zoom:
                if d.id == selected {
                    context.stroke(path(d, in: size), with: .color(color), style: StrokeStyle(lineWidth: w * 0.6, dash: [w * 2, w * 2]))
                }
            default:
                let full = path(d, in: size)
                let shown = p < 1 ? full.trimmedPath(from: 0, to: p) : full
                context.stroke(shown, with: .color(color),
                               style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash(d, in: size)))
                if p >= 0.98, let head = head(d, in: size) {
                    if d.arrow == .screen {
                        context.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: w * 1.2, lineCap: .round))
                    } else {
                        context.fill(head, with: .color(color))
                    }
                }
            }
            if d.id == selected, d.kind != .zoom {
                let box = (d.kind == .text ? CGRect(origin: d.points.first?.point(in: size) ?? .zero, size: CGSize(width: 60, height: 30))
                                           : path(d, in: size).boundingRect).insetBy(dx: -w * 2, dy: -w * 2)
                context.stroke(Path(roundedRect: box, cornerRadius: 6), with: .color(.white.opacity(0.85)),
                               style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
    }

    // MARK: Curves

    /// A smooth line through the points (Catmull-Rom).
    static func smooth(_ pts: [CGPoint]) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        guard pts.count > 2 else {
            if let last = pts.last { p.addLine(to: last) }
            return p
        }
        for i in 0..<(pts.count - 1) {
            let p0 = pts[max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(pts.count - 1, i + 2)]
            let c1x: CGFloat = p1.x + (p2.x - p0.x) / 6
            let c1y: CGFloat = p1.y + (p2.y - p0.y) / 6
            let c2x: CGFloat = p2.x - (p3.x - p1.x) / 6
            let c2y: CGFloat = p2.y - (p3.y - p1.y) / 6
            let c1 = CGPoint(x: c1x, y: c1y)
            let c2 = CGPoint(x: c2x, y: c2y)
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
        return p
    }

    /// An arrow's line: straight with two points, else one smooth bend
    /// through the middle of what was drawn.
    static func curve(_ pts: [CGPoint]) -> Path {
        guard let a = pts.first, let b = pts.last else { return Path() }
        var p = Path()
        p.move(to: a)
        if pts.count < 3 { p.addLine(to: b); return p }
        let mid = pts[pts.count / 2]
        // The control point that makes the curve pass through `mid`.
        let control = CGPoint(x: 2 * mid.x - (a.x + b.x) / 2, y: 2 * mid.y - (a.y + b.y) / 2)
        p.addQuadCurve(to: b, control: control)
        return p
    }

    /// A zigzag along a path (a dribble), ending in a straight piece for the head.
    static func zigzag(_ base: Path, amplitude: CGFloat) -> Path {
        let samples = 60
        var points: [CGPoint] = []
        for i in 0...samples {
            let t = CGFloat(i) / CGFloat(samples)
            if let point = base.trimmedPath(from: 0, to: max(0.001, t)).currentPoint { points.append(point) }
        }
        guard points.count > 3 else { return base }
        var out = Path()
        out.move(to: points[0])
        let teeth = max(6, points.count / 5)
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            let angle = atan2(b.y - a.y, b.x - a.x)
            let side: CGFloat = (i / max(1, points.count / teeth)) % 2 == 0 ? 1 : -1
            let tail = i >= points.count - 4
            let offset = tail ? 0 : amplitude * side
            out.addLine(to: CGPoint(x: b.x - sin(angle) * offset, y: b.y + cos(angle) * offset))
        }
        return out
    }
}

/// The marks over the picture at a reel second.
struct ReelDrawingOverlay: View {
    let items: [(drawing: ReelDrawing, progress: Double)]
    var selected: UUID?

    var body: some View {
        Canvas { context, size in
            ReelDrawingRenderer.draw(items, in: &context, size: size, selected: selected)
        }
        .allowsHitTesting(false)
    }
}
