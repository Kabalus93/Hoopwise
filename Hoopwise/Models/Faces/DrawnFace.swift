import CoreGraphics
import Foundation

// DRAWN FACES (8 Dec 2026, Luther: a face for children whose photo may not be
// published — "something like Notion Faces"). Steps 1–3: the parts, the
// renderer, the stored face and the builder (Views/Faces/DrawnFaceBuilder.swift).
//
// The drawings are "Notionists" by Zoish (CC0 1.0), from DiceBear's
// definition files, converted by tools/faces/gen.py into
// Resources/DrawnFaces.json — regenerate, never hand-edit. Every part there
// is already placed on the style's square canvas and written with absolute
// M / L / C / Z only, so this file builds CGPaths with a few lines.
//
// A face is a STYLE and one variant name per part ("hair": "variant12"); a
// part left out is not drawn. `automatic(seed:)` gives every athlete a
// stable face from their id with the grown-up parts left out. A face the
// coach chose is stored in the athlete's synced media JSON
// (`MediaAssetStatus.drawnFace`, writer `setDrawnFace`).

/// The two drawing styles in the resource.
nonisolated enum DrawnFaceStyle: String, Codable, CaseIterable, Sendable {
    /// Head and shoulders — cards and posts.
    case full = "notionists"
    /// The face alone — small avatars.
    case neutral
}

nonisolated struct DrawnFace: Codable, Hashable, Sendable {
    var style: DrawnFaceStyle
    /// part → variant name ("hair" → "variant12"). Missing = not drawn.
    var parts: [String: String]

    /// What part of the canvas to show.
    enum Framing: Sendable {
        /// The whole canvas (gestures reach its edges).
        case whole
        /// Head and shoulders, the head a little above the middle — a photo's
        /// framing, for avatar circles and the player card.
        case portrait
        /// The face alone, zoomed (eyes, brows, nose, mouth, glasses in the
        /// builder's tiles).
        case face
    }
}

// MARK: - Children's faces

nonisolated extension DrawnFace {
    /// The parts a builder offers, in its order (the head has one variant).
    static let builderParts = ["hair", "eyebrows", "eyes", "glasses", "nose", "mouth", "clothes"]
    /// Parts that may be left off a face.
    static let optionalParts: Set<String> = ["glasses"]

    /// Never on a child's face, not even by hand: beards, the hand gestures
    /// (several hold a phone) and the nurse-style cap (hair 14).
    static let neverParts: Set<String> = ["beard", "gesture"]
    static let neverVariants: [String: Set<String>] = ["hair": ["variant14"]]

    /// Left out of AUTOMATIC faces only — the coach can still pick them:
    /// the cap, the mohawk, the head-wrap and the two headscarves (a family's
    /// choice, not chance), the blazers and the tie, sunglasses (they hide
    /// the eyes), grumpy / tongue-out / kissing mouths and the worried brows.
    /// Reviewed against a contact sheet of every part, 8 Dec 2026.
    static let notAutomatic: [String: Set<String>] = [
        "hair": ["hat", "variant51", "variant61", "variant62", "variant63"],
        "clothes": ["variant05", "variant06", "variant13", "variant20"],
        "glasses": ["variant01", "variant02", "variant04", "variant05", "variant06", "variant07", "variant09", "variant10"],
        "mouth": ["variant02", "variant09", "variant10", "variant11", "variant12", "variant15", "variant16",
                  "variant18", "variant19", "variant24", "variant26", "variant28", "variant29"],
        "eyebrows": ["variant13"],
    ]
    /// Share of automatic faces with (clear) glasses.
    static let glassesShare = 0.15

    /// The variants a builder offers for a part.
    static func choices(_ part: String, style: DrawnFaceStyle = .full) -> [String] {
        guard !neverParts.contains(part),
              let component = DrawnFaceLibrary.style(style)?.components[part] else { return [] }
        return component.variants.filter { !(neverVariants[part]?.contains($0) ?? false) }
    }

    /// This face without anything a child's face never shows.
    var forChild: DrawnFace {
        var copy = self
        for part in Self.neverParts { copy.parts[part] = nil }
        for (part, variants) in Self.neverVariants where copy.parts[part].map(variants.contains) == true {
            copy.parts[part] = nil
        }
        if style == .full, copy.parts["head"] == nil { copy.parts["head"] = "variant01" }
        return copy
    }

    /// A stable face from an id: the same athlete always gets the same face,
    /// on every device, without anything stored.
    static func automatic(seed: UUID, style: DrawnFaceStyle = .full) -> DrawnFace {
        var rng = SeededGenerator(seed)
        var parts: [String: String] = [:]
        guard let def = DrawnFaceLibrary.style(style) else { return DrawnFace(style: style, parts: [:]) }
        for name in def.layers where def.components[name] != nil {
            // Drawn every time so a rule change for one part leaves the
            // others' picks where they were.
            let roll = rng.nextUnit()
            let pick = rng.next()
            guard !neverParts.contains(name) else { continue }
            if name == "glasses", roll >= glassesShare { continue }
            let allowed = choices(name, style: style).filter { !(notAutomatic[name]?.contains($0) ?? false) }
            guard !allowed.isEmpty else { continue }
            parts[name] = allowed[Int(pick % UInt64(allowed.count))]
        }
        return DrawnFace(style: style, parts: parts)
    }

    /// The same parts in the other style (the face-only style has no hair,
    /// clothes or head).
    func inStyle(_ other: DrawnFaceStyle) -> DrawnFace {
        guard other != style, let def = DrawnFaceLibrary.style(other) else { return self }
        var copy = DrawnFace(style: other, parts: parts.filter { def.components[$0.key]?.variants.contains($0.value) == true })
        if other == .full, copy.parts["head"] == nil { copy = copy.forChild }
        return copy
    }
}

extension Student {
    /// The face drawn in place of their photo: the coach's choice, else the
    /// automatic one from their id.
    var drawnFace: DrawnFace { mediaAssets.drawnFace ?? .automatic(seed: id) }
}

/// SplitMix64 over a UUID's bytes — deterministic everywhere, unlike Hasher.
nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(_ uuid: UUID) {
        let u = uuid.uuid
        let a = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        let b = [u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        state = a ^ (b &* 0x9E37_79B9_7F4A_7C15)
    }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

// MARK: - The library (the resource, decoded once)

nonisolated enum DrawnFaceLibrary {
    struct Shape: @unchecked Sendable {
        enum Paint { case fill(white: Bool, evenOdd: Bool), stroke(white: Bool, width: CGFloat) }
        let paint: Paint
        let path: CGPath
    }
    struct Component: Sendable {
        let variants: [String]
        let shapes: [[Shape]]
        func shapes(for variant: String) -> [Shape] {
            variants.firstIndex(of: variant).map { shapes[$0] } ?? []
        }
    }
    struct Style: Sendable {
        let size: CGFloat
        let layers: [String]
        let components: [String: Component]
    }

    static func style(_ style: DrawnFaceStyle) -> Style? { styles[style] }

    private static let styles: [DrawnFaceStyle: Style] = load()

    private struct RawFile: Decodable {
        struct RawStyle: Decodable {
            let size: CGFloat
            let layers: [String]
            let components: [String: RawComponent]
        }
        struct RawComponent: Decodable {
            let variants: [String]
            let shapes: [[[String]]]
        }
        let styles: [String: RawStyle]
    }

    private static func load(bundle: Bundle = .main) -> [DrawnFaceStyle: Style] {
        guard let url = bundle.url(forResource: "DrawnFaces", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(RawFile.self, from: data) else { return [:] }
        var out: [DrawnFaceStyle: Style] = [:]
        for (key, style) in raw.styles {
            guard let which = DrawnFaceStyle(rawValue: key) else { continue }
            var components: [String: Component] = [:]
            for (name, c) in style.components {
                components[name] = Component(variants: c.variants, shapes: c.shapes.map { $0.compactMap(shape) })
            }
            out[which] = Style(size: style.size, layers: style.layers, components: components)
        }
        return out
    }

    /// ["f0e", "M1 2L3 4C…Z"] → a Shape.
    private static func shape(_ pair: [String]) -> Shape? {
        guard pair.count == 2, let path = path(pair[1]) else { return nil }
        let p = pair[0]
        let white = p.dropFirst().first == "1"
        if p.hasPrefix("s") {
            let width = Double(p.split(separator: ":").last ?? "") ?? 1
            return Shape(paint: .stroke(white: white, width: width), path: path)
        }
        return Shape(paint: .fill(white: white, evenOdd: p.hasSuffix("e")), path: path)
    }

    /// Absolute M / L / C / Z only (what gen.py writes).
    static func path(_ d: String) -> CGPath? {
        let path = CGMutablePath()
        var numbers: [CGFloat] = []
        var command: UInt8 = 0
        var token = ""
        func flushNumber() {
            if !token.isEmpty, let v = Double(token) { numbers.append(v) }
            token = ""
        }
        func apply() {
            switch command {
            case UInt8(ascii: "M") where numbers.count >= 2:
                path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case UInt8(ascii: "L") where numbers.count >= 2:
                path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case UInt8(ascii: "C") where numbers.count >= 6:
                path.addCurve(to: CGPoint(x: numbers[4], y: numbers[5]),
                              control1: CGPoint(x: numbers[0], y: numbers[1]),
                              control2: CGPoint(x: numbers[2], y: numbers[3]))
            case UInt8(ascii: "Z"):
                path.closeSubpath()
            default: break
            }
            numbers.removeAll(keepingCapacity: true)
        }
        for byte in d.utf8 {
            switch byte {
            case UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "C"), UInt8(ascii: "Z"):
                flushNumber()
                if command != 0 { apply() }
                command = byte
            case UInt8(ascii: " "), UInt8(ascii: ","):
                flushNumber()
            case UInt8(ascii: "-") where !token.isEmpty && !token.hasSuffix("e"):
                flushNumber(); token = "-"
            default:
                token.append(Character(UnicodeScalar(byte)))
            }
        }
        flushNumber()
        if command != 0 { apply() }
        return path.isEmpty ? nil : path
    }
}

// MARK: - Drawing

nonisolated extension DrawnFace {
    /// The canvas rectangle a framing shows (in the style's own units).
    func sourceRect(_ framing: Framing) -> CGRect {
        let size = DrawnFaceLibrary.style(style)?.size ?? 1
        switch (framing, style) {
        case (.whole, _), (_, .neutral):
            return CGRect(x: 0, y: 0, width: size, height: size)
        case (.portrait, .full):
            // The head stands at x 532–1117, the hair from y ≈ 220 (buns and
            // spikes higher); this square keeps the hair with room above it
            // and the top of the shoulders.
            return CGRect(x: 270, y: 110, width: 1200, height: 1200)
        case (.face, .full):
            // Brows at y ≈ 657, mouth to ≈ 1030, glasses x 610–1120.
            return CGRect(x: 545, y: 470, width: 650, height: 650)
        }
    }

    /// Draws the face into `rect` of a y-down context (UIKit, SwiftUI's
    /// Canvas). The background is left clear.
    func draw(in ctx: CGContext, rect: CGRect, framing: Framing = .portrait,
              ink: CGColor = CGColor(gray: 0, alpha: 1), paper: CGColor = CGColor(gray: 1, alpha: 1)) {
        guard let def = DrawnFaceLibrary.style(style) else { return }
        let source = sourceRect(framing)
        let scale = min(rect.width / source.width, rect.height / source.height)
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: rect.midX - source.midX * scale, y: rect.midY - source.midY * scale)
        ctx.scaleBy(x: scale, y: scale)
        for layer in def.layers {
            guard let variant = parts[layer], let component = def.components[layer] else { continue }
            for shape in component.shapes(for: variant) {
                ctx.addPath(shape.path)
                switch shape.paint {
                case let .fill(white, evenOdd):
                    ctx.setFillColor(white ? paper : ink)
                    ctx.fillPath(using: evenOdd ? .evenOdd : .winding)
                case let .stroke(white, width):
                    ctx.setStrokeColor(white ? paper : ink)
                    ctx.setLineWidth(width)
                    ctx.strokePath()
                }
            }
        }
        ctx.restoreGState()
    }
}
