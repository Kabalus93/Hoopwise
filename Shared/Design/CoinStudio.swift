import SwiftUI
import SceneKit

/// A fixed camera and studio. Only the parent node rotates during a drag.
final class CoinStudio {
    let scene = SCNScene()
    let camera = SCNNode()
    private let coin = SCNNode()

    init(front: CoinFinish, back: CoinFinish, tier: BadgeTier?) {
        let lens = SCNCamera()
        lens.fieldOfView = 16.6
        lens.zNear = 2
        lens.zFar = 12
        camera.camera = lens
        camera.position = SCNVector3(0, 0, 7.1)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(coin)
        scene.background.contents = PlatformColor.clear
        scene.lightingEnvironment.contents = CoinFinish.environment
        scene.lightingEnvironment.intensity = 1.35
        // A broad key and two grazing lights reveal the shoulders and reeding.
        light(x: -0.36, y: -0.48, intensity: 720)
        light(x: 0.54, y: 1.05, intensity: 510)
        light(x: -0.7, y: 2.45, intensity: 780)
        for (index, maps) in [front, back].enumerated() {
            let plate = SCNPlane(width: 1.82, height: 1.82)
            plate.cornerRadius = 0.91
            plate.cornerSegmentCount = 80
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.metalness.contents = 0.94
            material.diffuse.contents = maps.color
            material.normal.contents = maps.normal
            material.roughness.contents = maps.roughness
            for property in [material.diffuse, material.normal, material.roughness] {
                property.mipFilter = .linear
                property.maxAnisotropy = 4
            }
            plate.materials = [material]
            let node = SCNNode(geometry: plate)
            node.simdPosition.z = index == 0 ? 0.055 : -0.055
            node.simdEulerAngles.y = index == 0 ? 0 : .pi
            coin.addChildNode(node)
        }
        let rim = SCNGeometry(sources: Self.rimShape.sources, elements: Self.rimShape.elements)
        let metal = CoinFinish.alloy(tier)
        let finish = SCNMaterial()
        finish.lightingModel = .physicallyBased
        finish.metalness.contents = 0.98
        finish.roughness.contents = 0.235
        finish.diffuse.contents = PlatformColor(red: CGFloat(metal.x), green: CGFloat(metal.y),
                                                blue: CGFloat(metal.z), alpha: 1)
        rim.materials = [finish]
        coin.addChildNode(SCNNode(geometry: rim))
    }

    private func light(x: Float, y: Float, intensity: CGFloat) {
        let node = SCNNode()
        let lamp = SCNLight()
        lamp.type = .directional
        lamp.intensity = intensity
        node.light = lamp
        node.simdEulerAngles = SIMD3(x, y, 0)
        scene.rootNode.addChildNode(node)
    }

    func rotate(_ degrees: Double) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        SCNTransaction.disableActions = true
        coin.simdOrientation = simd_quatf(angle: Float(degrees.truncatingRemainder(dividingBy: 360) * .pi / 180),
                                          axis: SIMD3(0, 1, 0))
        SCNTransaction.commit()
    }

    /// Revolve a stepped minting profile. Separate normals on each bevel give
    /// crisp specular breaks. The flutes have actual depth at grazing angles.
    private static let rimShape: SCNGeometry = {
        let lip: [SIMD2<Float>] = [
            .init(0.900, 0.052), .init(0.913, 0.060), .init(0.921, 0.062),
            .init(0.929, 0.054), .init(0.938, 0.054), .init(0.953, 0.071),
            .init(0.960, 0.074), .init(0.979, 0.074), .init(0.993, 0.066),
            .init(0.999, 0.055), .init(0.999, 0.045)
        ]
        let profile = lip + lip.reversed().map { SIMD2($0.x, -$0.y) }
        var points: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [UInt32] = []
        let reeds = 152
        for j in 1..<profile.count {
            let wall = abs(j - lip.count) <= 1
            let count = wall ? reeds * 8 : 320
            let a = profile[j - 1], b = profile[j]
            let normal = simd_normalize(SIMD2(a.y - b.y, b.x - a.x))
            let first = UInt32(points.count)
            for i in 0..<count {
                let theta = Float(i) * 2 * .pi / Float(count)
                let x = cos(theta), y = sin(theta)
                let phase = theta * Float(reeds)
                let groove: Float = wall ? 0.0032 * (cos(phase) - 1) : 0
                let slope: Float = wall ? 0.0032 * Float(reeds) * sin(phase) : 0
                let taper = (j == lip.count ? 0 : groove / (a.y - b.y)) * (j < lip.count ? 1 : -1)
                for p in [a, b] {
                    let cut = abs(p.y) < 0.05
                    let tangent = cut ? slope : 0
                    let outward = simd_normalize(SIMD3(normal.x * x - tangent * y, normal.x * y + tangent * x, normal.y + taper))
                    let r = p.x + (cut ? groove : 0)
                    points.append(SCNVector3(SIMD3(r * x, r * y, p.y)))
                    normals.append(SCNVector3(outward))
                }
                let start = first + UInt32(i * 2), next = first + UInt32((i + 1) % count * 2)
                indices += [start, start + 1, next, next, start + 1, next + 1]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }()
}

#if os(macOS)
private typealias CoinRepresentable = NSViewRepresentable
#else
private typealias CoinRepresentable = UIViewRepresentable
#endif

struct CoinStage: CoinRepresentable {
    let studio: CoinStudio
    let angle: Double

    private func makeView() -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        #if os(iOS)
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        #endif
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        return view
    }

    private func update(_ view: SCNView) {
        if view.scene !== studio.scene {
            view.scene = studio.scene
            view.pointOfView = studio.camera
        }
        studio.rotate(angle)
        #if os(macOS)
        view.needsDisplay = true
        #else
        view.setNeedsDisplay()
        #endif
    }

    #if os(macOS)
    func makeNSView(context: Context) -> SCNView { makeView() }
    func updateNSView(_ view: SCNView, context: Context) { update(view) }
    #else
    func makeUIView(context: Context) -> SCNView { makeView() }
    func updateUIView(_ view: SCNView, context: Context) { update(view) }
    #endif
}
