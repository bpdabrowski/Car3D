import CoreGraphics
import Foundation
import RealityKit
import simd

/// The glare round each headlight, and the light they throw on the ground ahead of the car.
@MainActor
struct HeadlightGlow {
    private struct Halo {
        let entity: Entity
        /// The way the lamp points, in the car's own coordinates.
        let direction: SIMD3<Float>
    }

    private let halos: [Halo]
    private let pool: Entity

    /// The car must already have its "Headlights" part. Starts dark.
    init(on car: Entity, size: SIMD3<Float>) throws {
        guard let lamps = car.findEntity(named: "Headlights") else { throw Car.MissingPart(name: "Headlights") }
        let bounds = lamps.visualBounds(relativeTo: car)

        let glare = try Self.material(Self.glareImage(), strength: 0.85, overEverything: true)
        halos = [Float(1), -1].map { side in
            let halo = ModelEntity(mesh: .generatePlane(width: 1.5, height: 1.5), materials: [glare])
            halo.name = "Headlight glare"
            halo.position = [side * bounds.max.x * 0.82, bounds.center.y, bounds.center.z]
            halo.components.set(BillboardComponent())
            car.addChild(halo)
            return Halo(entity: halo, direction: normalize([side * 0.35, 0.1, 1]))
        }

        pool = ModelEntity(
            mesh: .generatePlane(width: 4.2, depth: 3.4),
            materials: [try Self.material(Self.poolImage(), strength: 0.16, overEverything: false)])
        pool.name = "Headlight pool"
        pool.position = [0, 0.004, size.z / 2 + 0.4]
        car.addChild(pool)
        update(brightness: 0, camera: .zero)
    }

    /// `brightness` runs from 0 to 1, and `camera` is the camera's position in the world.
    func update(brightness: Float, camera: SIMD3<Float>) {
        pool.components.set(OpacityComponent(opacity: brightness))
        for halo in halos {
            // A lamp only dazzles when it points toward you.
            let toCamera = normalize(camera - halo.entity.position(relativeTo: nil))
            let direction = halo.entity.parent?.convert(direction: halo.direction, to: nil) ?? halo.direction
            let facing = simd_smoothstep(0, 0.9, dot(direction, toCamera))
            halo.entity.components.set(OpacityComponent(opacity: brightness * facing))
        }
    }

    // MARK: Drawing

    /// Images use the full range of alpha and `strength` turns them down, which avoids grainy
    /// steps in the faint parts. `overEverything` is for glare, which spills over whatever is
    /// around the lamp.
    private static func material(_ image: CGImage, strength: Float, overEverything: Bool) throws -> UnlitMaterial {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(texture: .init(try TextureResource(image: image, options: .init(semantic: .color))))
        material.blending = .transparent(opacity: .init(scale: strength))
        material.readsDepth = !overEverything
        material.writesDepth = false
        return material
    }

    /// Cool white that fades to nothing at the rim. `alpha` takes the distance from the middle, 0 to 1.
    private static func gradient(_ alpha: (Double) -> Double) -> CGGradient {
        let distances = (0...40).map { Double($0) / 40 }
        let colors = distances.map { distance in
            let fade = (1 - distance) * (1 - distance)
            return CGColor(red: 0.88, green: 0.94, blue: 1, alpha: alpha(distance) * fade)
        }
        return CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: distances.map { CGFloat($0) })!
    }

    /// A small bright core with a wide, faint halo.
    private static func glareImage() throws -> CGImage {
        let glare = gradient { 0.45 * exp(-pow($0 / 0.09, 2)) + 0.55 * exp(-$0 / 0.17) }
        return try Studio.draw(width: 512, height: 512) { context in
            let centre = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(glare, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 256, options: [])
        }
    }

    /// Two overlapping beams, seen from above.
    private static func poolImage() throws -> CGImage {
        let beam = gradient { exp(-pow($0 / 0.43, 2)) }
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
