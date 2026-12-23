import CoreGraphics
import Foundation
import RealityKit
import simd

/// The glare round each headlight, and the light they throw on the ground ahead of the car.
@MainActor
struct HeadlightGlow {
    private let halos: [Halo]
    private let pool: Entity

    /// The car must already have its "Headlights" part. Starts dark.
    init(on car: Entity, size: SIMD3<Float>) throws {
        guard let lamps = car.findEntity(named: "Headlights") else { throw Car.MissingPart(name: "Headlights") }
        let bounds = lamps.visualBounds(relativeTo: car)

        let glare = try UnlitMaterial.glow(Self.glareImage(), strength: 0.85, overEverything: true)
        halos = [Float(1), -1].map { side in
            Halo(
                glare, size: 1.5, on: car, at: [side * bounds.max.x * 0.82, bounds.center.y, bounds.center.z],
                facing: [side * 0.35, 0.1, 1])
        }

        pool = ModelEntity(
            mesh: .generatePlane(width: 4.2, depth: 3.4),
            materials: [try UnlitMaterial.glow(Self.poolImage(), strength: 0.16, overEverything: false)])
        pool.name = "Headlight pool"
        pool.position = [0, 0.004, size.z / 2 + 0.4]
        car.addChild(pool)
        update(brightness: 0, camera: .zero)
    }

    /// `brightness` runs from 0 to 1, and `camera` is the camera's position in the world.
    func update(brightness: Float, camera: SIMD3<Float>) {
        pool.components.set(OpacityComponent(opacity: brightness))
        halos.forEach { $0.update(brightness: brightness, camera: camera) }
    }

    // MARK: Drawing

    private static let coolWhite = SIMD3<Double>(0.88, 0.94, 1)

    /// A small bright core with a wide, faint halo.
    private static func glareImage() throws -> CGImage {
        let glare = CGGradient.glow(coolWhite) { 0.45 * exp(-pow($0 / 0.09, 2)) + 0.55 * exp(-$0 / 0.17) }
        return try Studio.draw(width: 512, height: 512) { context in
            let centre = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(glare, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 256, options: [])
        }
    }

    /// Two overlapping beams, seen from above.
    private static func poolImage() throws -> CGImage {
        let beam = CGGradient.glow(coolWhite) { exp(-pow($0 / 0.43, 2)) }
        return try Studio.draw(width: 512, height: 512) { context in
            for x in [CGFloat(186), 326] {
                context.saveGState()
                context.translateBy(x: x, y: 256)
                context.scaleBy(x: 0.72, y: 1)
                context.drawRadialGradient(beam, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 254, options: [])
                context.restoreGState()
            }
        }
    }
}
