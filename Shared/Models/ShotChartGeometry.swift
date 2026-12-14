import SwiftUI

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

enum ShotChartColour: String, CaseIterable {
    case bands, ownAverage
    func title(chinese: Bool) -> String {
        switch self {
        case .bands: chinese ? "命中率" : "By %"
        case .ownAverage: chinese ? "对比自身平均" : "Vs own average"
        }
    }
}

extension ShotChartColour {
    /// The bands — the system's own hues, cool to hot (both apps).
    static func band(_ v: Double) -> Color {
        switch v {
        case ..<0.25: Color(red: 0.31, green: 0.52, blue: 0.97)
        case ..<0.35: Color(red: 0.27, green: 0.76, blue: 0.80)
        case ..<0.45: Color(red: 1.00, green: 0.80, blue: 0.26)
        case ..<0.55: Color(red: 1.00, green: 0.58, blue: 0.20)
        default: Color(red: 0.97, green: 0.33, blue: 0.29)
        }
    }
}

struct ShotZoneValue: Hashable {
    var made: Double
    var attempted: Double
    var share: Double { attempted > 0 ? made / attempted : 0 }
}

enum ShotChartGeometry {
    static let width = 15.0, depth = 10.0
    static let rim = CGPoint(x: 0, y: 1.575)
    static let arc = 6.75, cornerX = 6.6
    static var cornerTop: Double { rim.y + (arc * arc - cornerX * cornerX).squareRoot() }
    static let rimZoneRadius = 2.5
    static var aspect: CGFloat { width / depth }

    /// Court metres → view points (basket at the bottom).
    static func transform(in rect: CGRect) -> CGAffineTransform {
        let s = min(rect.width / width, rect.height / depth)
        let ox = rect.midX - width * s / 2, oy = rect.midY - depth * s / 2
        return CGAffineTransform(a: s, b: 0, c: 0, d: -s, tx: ox + 7.5 * s, ty: oy + depth * s)
    }

    private static func sector(_ a0: Double, _ a1: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: rim)
        p.addLine(to: CGPoint(x: rim.x + 40 * cos(a0 * .pi / 180), y: rim.y + 40 * sin(a0 * .pi / 180)))
        p.addArc(center: rim, radius: 40, startAngle: a0 * .pi / 180, endAngle: a1 * .pi / 180, clockwise: false)
        p.closeSubpath()
        return p
    }

    static var court: CGPath { CGPath(rect: CGRect(x: -7.5, y: 0, width: width, height: depth), transform: nil) }

    static var threeInsideArea: CGPath { threeInside }

    private static var threeInside: CGPath {
        let p = CGMutablePath()
        let yc = cornerTop
        let start = atan2(yc - rim.y, -cornerX), end = atan2(yc - rim.y, cornerX)
        p.move(to: CGPoint(x: -cornerX, y: 0))
        p.addLine(to: CGPoint(x: -cornerX, y: yc))
        p.addArc(center: rim, radius: arc, startAngle: start, endAngle: end, clockwise: true)
        p.addLine(to: CGPoint(x: cornerX, y: 0))
        p.closeSubpath()
        return p
    }

    static var rimDisc: CGPath {
        CGPath(ellipseIn: CGRect(x: rim.x - rimZoneRadius, y: rim.y - rimZoneRadius,
                                 width: rimZoneRadius * 2, height: rimZoneRadius * 2), transform: nil)
            .intersection(court)
    }

    /// Everything outside the arc (the three-point area).
    static var outside: CGPath { court.subtracting(threeInside) }

    /// The ten zones in court metres.
    static let zones: [CGPath] = {
        let mid = threeInside.subtracting(rimDisc)
        let leftCornerBox = CGPath(rect: CGRect(x: -7.5, y: 0, width: 7.5 - cornerX, height: cornerTop), transform: nil)
        let rightCornerBox = CGPath(rect: CGRect(x: cornerX, y: 0, width: 7.5 - cornerX, height: cornerTop), transform: nil)
        let above = outside.subtracting(leftCornerBox).subtracting(rightCornerBox)
        return [
            rimDisc,
            mid.intersection(sector(135, 270)),      // left baseline
            mid.intersection(sector(90, 135)),       // left elbow
            mid.intersection(sector(45, 90)),        // right elbow
            mid.intersection(sector(-90, 45)),       // right baseline
            outside.intersection(leftCornerBox),
            above.intersection(sector(120, 270)),    // left wing
            above.intersection(sector(60, 120)),     // top
            above.intersection(sector(-90, 60)),     // right wing
            outside.intersection(rightCornerBox),
        ]
    }()

    /// 5-Spot Twos: five spots inside the arc — corner (baseline), wing, top
    /// — the rim's circle left out (it is no spot of the drill).
    static let twoZones: [CGPath] = {
        let inside = threeInside.subtracting(rimDisc)
        return [
            inside.intersection(sector(150, 270)),
            inside.intersection(sector(108, 150)),
            inside.intersection(sector(72, 108)),
            inside.intersection(sector(30, 72)),
            inside.intersection(sector(-90, 30)),
        ]
    }()

    /// Where each zone's number sits (metres), and its rotation.
    static let labels: [(CGPoint, Double)] = [
        (CGPoint(x: 0, y: 1.0), 0),
        (CGPoint(x: -4.7, y: 1.6), 0), (CGPoint(x: -2.4, y: 4.9), 0),
        (CGPoint(x: 2.4, y: 4.9), 0), (CGPoint(x: 4.7, y: 1.6), 0),
        (CGPoint(x: -7.05, y: 1.45), -90), (CGPoint(x: -6.1, y: 6.9), 0),
        (CGPoint(x: 0, y: 9.15), 0), (CGPoint(x: 6.1, y: 6.9), 0),
        (CGPoint(x: 7.05, y: 1.45), 90),
    ]

    static let twoLabels: [(CGPoint, Double)] = [
        (CGPoint(x: -4.9, y: 1.7), 0), (CGPoint(x: -3.6, y: 5.0), 0),
        (CGPoint(x: 0, y: 7.0), 0),
        (CGPoint(x: 3.6, y: 5.0), 0), (CGPoint(x: 4.9, y: 1.7), 0),
    ]

    /// The court's own lines, drawn over the zones.
    static var lines: CGPath {
        let p = CGMutablePath()
        p.addRect(CGRect(x: -2.45, y: 0, width: 4.9, height: 5.8))                   // lane
        p.addEllipse(in: CGRect(x: -1.8, y: 5.8 - 1.8, width: 3.6, height: 3.6))     // FT circle
        p.move(to: CGPoint(x: -0.9, y: 1.2)); p.addLine(to: CGPoint(x: 0.9, y: 1.2)) // backboard
        p.addEllipse(in: CGRect(x: -0.225, y: rim.y - 0.225, width: 0.45, height: 0.45))
        return p
    }
}

/// Which zones a map draws (11 Dec 2026): the ten-zone shot chart, or a
/// five-spot drill's own five — threes behind the arc, twos inside it — with
/// the rest of the floor drawn quiet behind them.
enum ShotChartLayout: String, Hashable {
    case full, twos, threes

    var count: Int { self == .full ? 10 : 5 }

    var zones: [CGPath] {
        switch self {
        case .full: ShotChartGeometry.zones
        case .threes: Array(ShotChartGeometry.zones[5...9])
        case .twos: ShotChartGeometry.twoZones
        }
    }

    var labels: [(CGPoint, Double)] {
        switch self {
        case .full: ShotChartGeometry.labels
        case .threes: Array(ShotChartGeometry.labels[5...9])
        case .twos: ShotChartGeometry.twoLabels
        }
    }

    /// The floor that is not this drill's: drawn quiet, never tapped.
    var backdrop: CGPath? {
        switch self {
        case .full: nil
        case .threes: ShotChartGeometry.threeInsideArea
        case .twos: ShotChartGeometry.outside.union(ShotChartGeometry.rimDisc)
        }
    }

    /// A corner zone: narrow, its number turned and without the counts.
    func isCorner(_ i: Int) -> Bool {
        switch self {
        case .full: i == 5 || i == 9
        case .threes: i == 0 || i == 4
        case .twos: false
        }
    }

    /// The drill whose spot names the zones carry.
    var drill: ShootingDrill {
        switch self {
        case .full: .shotChart
        case .twos: .twos
        case .threes: .threes
        }
    }

    func name(_ i: Int, chinese: Bool) -> String {
        guard self == .threes else { return drill.spotName(i, chinese: chinese) }
        return ShootingDrill.shotChart.spotName(5 + i, chinese: chinese)
    }
}
