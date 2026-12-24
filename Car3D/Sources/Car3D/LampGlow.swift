import CoreGraphics
import Foundation
import RealityKit
import simd

/// The glare round the headlights and taillights, and the light they throw on the ground.
@MainActor
struct LampGlow {
    private let halos: [Halo]
    private let pools: [Entity]

    /// The car must already have its "Headlights" and "Taillights" parts. Starts dark.
    init(on car: Entity, size: SIMD3<Float>) throws {
        func bounds(of name: String) throws -> BoundingBox {
            guard let lamps = car.findEntity(named: name) else { throw Car.MissingPart(name: name) }
            return lamps.visualBounds(relativeTo: car)
        }
        let head = try bounds(of: "Headlights")
        let tail = try bounds(of: "Taillights")

        let headGlare = try UnlitMaterial.glow(Self.headGlareImage(), strength: 0.85, overEverything: true)
        let tailGlare = try UnlitMaterial.glow(Self.tailGlareImage(), strength: 0.9, overEverything: true)
        halos = [Float(1), -1].flatMap { side in
            [
                Halo(
                    headGlare, size: 1.5, on: car, at: [side * head.max.x * 0.82, head.center.y, head.center.z],
                    facing: [side * 0.35, 0.1, 1]),
                // Centred on the three bars. The part also has the reflectors lower down in the bumper.
                Halo(
                    tailGlare, size: 1.5, on: car, at: [side * tail.max.x * 0.72, tail.max.y - 0.09, tail.min.z + 0.15],
                    facing: [side * 0.35, 0.1, -1]),
            ]
        }

        pools = [
            try Self.pool(Self.coolWhite, beams: [186, 326], strength: 0.16, width: 4.2, depth: 3.4, z: size.z / 2 + 0.4),
            try Self.pool(Self.red, beams: [256], strength: 0.06, width: 3.8, depth: 2.6, z: -size.z / 2 - 0.1),
        ]
        pools.forEach { car.addChild($0) }
        update(brightness: 0, camera: .zero)
    }

    /// `brightness` runs from 0 to 1, and `camera` is the camera's position in the world.
    func update(brightness: Float, camera: SIMD3<Float>) {
        // Not faded by `groundLight`: from the low three-quarter view the pools are meant to show as
        // thin lines of light.
        pools.forEach { $0.components.set(OpacityComponent(opacity: brightness)) }
        halos.forEach { $0.update(brightness: brightness, camera: camera) }
    }

    // MARK: Drawing

    private static let coolWhite = SIMD3<Double>(0.88, 0.94, 1)
    private static let red = SIMD3<Double>(1, 0.05, 0.03)

    /// A small bright core with a wide, faint halo.
    private static func headGlareImage() throws -> CGImage {
        try glareImage(.glow(coolWhite) { 0.45 * exp(-pow($0 / 0.09, 2)) + 0.55 * exp(-$0 / 0.17) })
    }

    /// Softer and without a core, as the light comes from a whole cluster rather than one point.
    private static func tailGlareImage() throws -> CGImage {
        try glareImage(.glow(red) { 0.6 * exp(-pow($0 / 0.27, 2)) + 0.15 * exp(-$0 / 0.35) })
    }

    private static func glareImage(_ glare: CGGradient) throws -> CGImage {
        try Studio.draw(width: 512, height: 512) { context in
            let centre = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(glare, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 256, options: [])
        }
    }

    /// Light on the ground, seen from above, with its middle at `z`. `beams` are the middles of the
    /// overlapping beams, across an image 512 wide.
    private static func pool(
        _ color: SIMD3<Double>, beams: [CGFloat], strength: Float, width: Float, depth: Float, z: Float
    ) throws -> Entity {
        let beam = CGGradient.glow(color) { exp(-pow($0 / 0.43, 2)) }
        let image = try Studio.draw(width: 512, height: 512) { context in
            for x in beams {
                context.saveGState()
                context.translateBy(x: x, y: 256)
                context.scaleBy(x: 0.72, y: 1)
                context.drawRadialGradient(beam, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 254, options: [])
                context.restoreGState()
            }
        }
        let pool = ModelEntity(
            mesh: .generatePlane(width: width, depth: depth),
            materials: [try UnlitMaterial.glow(image, strength: strength, overEverything: false)])
        pool.name = "Lamp pool"
        pool.position = [0, 0.004, z]
        return pool
    }
}
