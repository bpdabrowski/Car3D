import RealityKit
import simd

/// The car on show: in metres, standing on the origin, with its nose toward +Z.
///
/// `FordGT.usdz` is "2017 Ford GT" by Ddiaz Design, licensed CC BY-NC-SA 4.0 (credit the author,
/// no commercial use, share changes under the same licence).
/// https://sketchfab.com/3d-models/2017-ford-gt-7eb9c5aca1e84d428898bf88fa9ab8b7
@MainActor
struct Car {
    static let title = "Ford GT"

    let entity: Entity
    /// Width, height and length.
    let size: SIMD3<Float>
    /// Headlights and taillights.
    let lamps: [Lamp]
    let glow: HeadlightGlow

    struct MissingPart: Error { let name: String }

    static func load() async throws -> Car {
        // The file says it is only 4.8 cm long, so scale it to the length of the real car.
        let entity = standing(try await Entity(named: "FordGT"), length: 4.779)
        let size = entity.visualBounds(relativeTo: entity).extents
        let lamps = try Lamp.fordGT(in: entity)
        return Car(entity: entity, size: size, lamps: lamps, glow: try HeadlightGlow(on: entity, size: size))
    }

    /// Scales a model to `length` metres, and centres it on the origin with its wheels on the ground.
    private static func standing(_ model: Entity, length: Float) -> Entity {
        let car = Entity()
        car.addChild(model)
        model.scale *= length / model.visualBounds(relativeTo: car).extents.z
        let bounds = model.visualBounds(relativeTo: car)
        model.position -= [bounds.center.x, bounds.min.y, bounds.center.z]
        return car
    }
}
