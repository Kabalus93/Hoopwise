import Accelerate
import CoreGraphics
import Foundation
import simd

/// Texture-space dimensions are fixed. Nothing in this file runs on a spin frame.
nonisolated struct CoinFinish: Sendable {
    static let side = 704
    let color: CGImage
    let normal: CGImage
    let roughness: CGImage

    // The two sides are struck in the same alloy. The exposed edge is polished.
    static func alloy(_ tier: BadgeTier?) -> SIMD3<Float> {
        switch tier {
        case .bronze: SIMD3(0.93, 0.61, 0.38)
        case .silver: SIMD3(0.89, 0.92, 0.96)
        case .gold: SIMD3(1, 0.80, 0.39)
        case .legendary: SIMD3(0.79, 0.61, 0.99)
        case nil: SIMD3(0.50, 0.52, 0.55)
        }
    }

    /// The alpha of the original artwork is the die. Two different rolls of
    /// the shoulder preserve fine lettering and round the larger raised areas.
    static func strike(_ die: CGImage, badge: RackBadge, tier: BadgeTier?, reverse: Bool) -> Self? {
        let n = side, count = n * n
        var mask = [UInt8](repeating: 0, count: count)
        let drawn = mask.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                                      bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let pixels = ctx.data else { return false }
            ctx.draw(die, in: CGRect(x: 0, y: 0, width: n, height: n))
            var src = vImage_Buffer(data: pixels, height: UInt(n), width: UInt(n), rowBytes: n * 4)
            var dst = vImage_Buffer(data: bytes.baseAddress, height: UInt(n), width: UInt(n), rowBytes: n)
            return vImageExtractChannel_ARGB8888(&src, &dst, 3, 0) == kvImageNoError
        }
        guard drawn, let narrow = blur(mask, width: reverse ? 3 : 5),
              let broad = blur(narrow, width: reverse ? 7 : 13) else { return nil }
        // Stable across launches and language changes. Swift's hashValue is randomized.
        let seed = badge.rawValue.utf8.reduce(UInt32(reverse ? 719 : 943)) { $0 &* 31 &+ UInt32($1) }
        var random = Grain(seed: seed)
        var height = wear(using: &random, strength: reverse ? 0.48 : 0.7)
        let depth: Float = reverse ? 2.1 : 4.2
        for i in height.indices {
            height[i] += (0.60 * Float(narrow[i]) + 0.40 * Float(broad[i])) * (depth / 255)
        }
        var albedo = [UInt8](repeating: 255, count: count * 4)
        var normals = albedo
        var rough = mask
        let metal = alloy(tier) * 255
        let half = Float(n) / 2
        for y in 1..<(n - 1) {
            if y.isMultiple(of: 32), Task.isCancelled { return nil }
            for x in 1..<(n - 1) {
                let i = y * n + x
                let dx = Float(x) - half, dy = Float(y) - half
                let radius = sqrt(dx * dx + dy * dy)
                if radius > half + 1 { continue }
                let raised = Float(mask[i]) / 255
                let shoulder = Float(broad[i]) / 255
                let slopeX = (height[i - 1] - height[i + 1]) * 0.5
                let slopeY = (height[i + n] - height[i - n]) * 0.5
                let grain = random.signed()
                // Concentric lathe lines, crossed by a much finer satin brush.
                let lathe = 0.022 * sin(radius * 2.13) + 0.014 * sin(radius * 0.73)
                let brush = 0.027 * sin(dy * 2.35 + dx * 0.38 + grain)
                let bevel = simd_normalize(SIMD3(slopeX + dx * (0.00026 + lathe / half) + grain * 0.014,
                                                slopeY - dy * (0.00026 + lathe / half) + brush, 1))
                let k = i * 4
                normals[k] = byte(127.5 + 127.5 * bevel.x)
                normals[k + 1] = byte(127.5 + 127.5 * bevel.y)
                normals[k + 2] = byte(127.5 + 127.5 * bevel.z)
                let scuff = min(1, abs(slopeX) + abs(slopeY))
                let occlusion = max(0, shoulder - raised)
                let patina = raised * (reverse ? Float(0.54) : 0.35)
                let tone = 0.96 - patina - 0.58 * occlusion + grain * 0.026 + lathe + scuff * 0.09
                albedo[k] = byte(metal.x * tone)
                albedo[k + 1] = byte(metal.y * tone)
                albedo[k + 2] = byte(metal.z * tone)
                rough[i] = byte(255 * (0.37 - 0.13 * raised - 0.09 * scuff + grain * 0.04 + brush))
            }
        }
        guard let color = image(albedo, width: n, height: n, space: CGColorSpace.sRGB),
              let normal = image(normals, width: n, height: n, space: CGColorSpace.linearSRGB),
              let roughness = image(rough, width: n, height: n, space: CGColorSpace.linearGray, gray: true) else { return nil }
        return Self(color: color, normal: normal, roughness: roughness)
    }

    private struct Grain {
        var seed: UInt32
        mutating func unit() -> Float {
            seed = seed &* 1664525 &+ 1013904223
            return Float(seed >> 8) / 16777216
        }
        mutating func signed() -> Float { unit() * 2 - 1 }
    }

    /// Shallow circular strikes and tapered hairlines go into the height field,
    /// never the colour map. Their bright/dark sides swap as the light moves.
    private static func wear(using random: inout Grain, strength: Float) -> [Float] {
        let n = side
        var h = [Float](repeating: 0, count: n * n)
        for _ in 0..<60 {
            let cx = Int(random.unit() * Float(n)), cy = Int(random.unit() * Float(n))
            let r = 2 + Int(random.unit() * 9)
            let depth = 0.10 + random.unit() * 0.46
            for y in max(0, cy - r)...min(n - 1, cy + r) {
                for x in max(0, cx - r)...min(n - 1, cx + r) {
                    let a = x - cx, b = y - cy
                    let d = max(0, 1 - Float(a * a + b * b) / Float(r * r))
                    h[y * n + x] -= d * d * depth * strength
                }
            }
        }
        for _ in 0..<170 {
            let x = random.unit() * Float(n), y = random.unit() * Float(n)
            let angle = random.unit() * .pi
            let dx = cos(angle), dy = sin(angle)
            let length = 5 + Int(random.unit() * 45)
            let depth = 0.06 + random.unit() * 0.23
            for j in 0..<length {
                let px = Int(x + dx * Float(j)), py = Int(y + dy * Float(j))
                guard (0..<n).contains(px), (0..<n).contains(py) else { break }
                h[py * n + px] -= depth * strength * sin(.pi * Float(j) / Float(length))
            }
        }
        return h
    }

    private static func blur(_ source: [UInt8], width: UInt32) -> [UInt8]? {
        let n = side
        var result = [UInt8](repeating: 0, count: n * n)
        let status = source.withUnsafeBytes { input in
            result.withUnsafeMutableBytes { output in
                var src = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: input.baseAddress),
                                        height: UInt(n), width: UInt(n), rowBytes: n)
                var dst = vImage_Buffer(data: output.baseAddress, height: UInt(n), width: UInt(n), rowBytes: n)
                return vImageBoxConvolve_Planar8(&src, &dst, nil, 0, 0, width, width, 0, vImage_Flags(kvImageEdgeExtend))
            }
        }
        return status == kvImageNoError ? result : nil
    }

    private static func byte(_ f: Float) -> UInt8 { UInt8(clamping: Int(f.rounded())) }

    private static func image(_ pixels: [UInt8], width: Int, height: Int, space: CFString, gray: Bool = false) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData), let colors = CGColorSpace(name: space) else { return nil }
        let components = gray ? 1 : 4
        let alpha: CGImageAlphaInfo = gray ? .none : .noneSkipLast
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: components * 8,
                       bytesPerRow: components * width, space: colors, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Latitude/longitude studio panorama. Bright diffusion panels, dark flags
    /// and a narrow strip light remain stationary while the metal rotates.
    static let environment: CGImage? = {
        let w = 512, h = w / 2
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            let latitude = .pi * (0.5 - Float(y) / Float(h))
            for x in 0..<w {
                let longitude = 2 * Float.pi * Float(x) / Float(w)
                let elevation = sin(latitude)
                let phase = longitude + elevation * 0.68
                let panel = pow(max(0, cos(phase * 3 + 0.75)), 6)
                let strip = pow(max(0, cos(phase * 5 - 1.1)), 28)
                let value = byte(78 + 55 * elevation + 154 * panel + 165 * strip + 60 * abs(elevation))
                let index = (y * w + x) * 4
                for k in 0..<3 { pixels[index + k] = value }
            }
        }
        return image(pixels, width: w, height: h, space: CGColorSpace.sRGB)
    }()
}
