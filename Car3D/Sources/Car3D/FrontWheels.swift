import RealityKit
import simd

/// The front wheels, which can be turned as if someone moved the steering wheel.
@MainActor
struct FrontWheels {
    /// The points the wheels turn about. Whatever is attached to them turns along.
    let left: Entity
    let right: Entity

    /// The middle of the tire, on the driver's side.
    private static let middle = SIMD3<Float>(0.8, 0.367, 1.48)

    init(of car: Entity) throws {
        // Each wheel is made of a few hundred small parts, and none belongs to two wheels.
        let name = "Wheel1A_3D"
        guard let wheels = car.findEntity(named: name) else { throw Car.MissingPart(name: name) }
        let front = wheels.descendants { $0.components.has(ModelComponent.self) }
            .map { (part: $0, centre: $0.visualBounds(relativeTo: car).center) }
            .filter { $0.centre.z > 0 }

        func pivot(_ side: Float) throws -> Entity {
            let parts = front.filter { $0.centre.x * side > 0 }
            guard !parts.isEmpty else { throw Car.MissingPart(name: "Front wheel") }
            let pivot = Entity()
            pivot.name = "Front wheel"
            pivot.position = Self.middle * [side, 1, 1]
            car.addChild(pivot)
            parts.forEach { pivot.addChild($0.part, preservingWorldTransform: true) }
            return pivot
        }
        left = try pivot(1)
        right = try pivot(-1)
    }

    /// The angle is in radians, and positive to the left.
    func turn(to angle: Float) {
        let rotation = simd_quatf(angle: angle, axis: [0, 1, 0])
        left.orientation = rotation
        right.orientation = rotation
    }
}

private extension Entity {
    func descendants(where matches: (Entity) -> Bool) -> [Entity] {
        children.flatMap { (matches($0) ? [$0] : []) + $0.descendants(where: matches) }
    }
}
