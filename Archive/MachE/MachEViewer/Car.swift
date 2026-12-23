import RealityKit
import simd

/// The cars the app can show.
enum CarSource {
    /// `FordGT.usdz`: "2017 Ford GT" by Ddiaz Design, licensed CC BY-NC-SA 4.0 (credit the author,
    /// no commercial use, share changes under the same licence).
    /// https://sketchfab.com/3d-models/2017-ford-gt-7eb9c5aca1e84d428898bf88fa9ab8b7
    case fordGT
    /// `MachE.usdz`, made by `Tools/export-usdz.sh`.
    case machE
    /// The simpler Mach-E built in Swift by `MachEModel`.
    case machEInCode

    var title: String {
        switch self {
        case .fordGT: "Ford GT"
        case .machE, .machEInCode: "Mustang Mach-E"
        }
    }

    /// The GT runs on gasoline.
    var hasChargePort: Bool { self != .fordGT }
}

/// A car ready to put in the scene: in metres, standing on the origin, with its nose toward +Z.
@MainActor
struct Car {
    let entity: Entity
    /// Width, height and length.
    let size: SIMD3<Float>
    let chargePort: Port?
    /// Headlights and taillights.
    let lamps: [Lamp]

    struct Port {
        /// Centre of the port, in the car's own coordinates.
        let position: SIMD3<Float>
        /// Moves the door: 0 is closed, 1 is fully open.
        let setOpen: (Float) -> Void
    }

    struct MissingPart: Error { let name: String }

    private init(entity: Entity, chargePort: Port?, lamps: [Lamp]) {
        self.entity = entity
        self.lamps = lamps
        self.chargePort = chargePort
        size = entity.visualBounds(relativeTo: entity).extents
    }

    static func load(from source: CarSource) async throws -> Car {
        switch source {
        case .fordGT:
            // The file says it is only 4.8 cm long, so scale it to the length of the real car.
            let entity = standing(try await Entity(named: "FordGT"), length: 4.779)
            return Car(entity: entity, chargePort: nil, lamps: try Lamp.fordGT(in: entity))
        case .machE:
            let entity = try await Entity(named: "MachE")
            // The port's origin is its centre.
            guard let port = entity.findEntity(named: "ChargePort") else {
                throw MissingPart(name: "ChargePort")
            }
            // The door's origin is its hinge, so turning the part swings it open.
            guard let door = entity.findEntity(named: "ChargePortDoor") else {
                throw MissingPart(name: "ChargePortDoor")
            }
            let chargePort = Port(position: port.position(relativeTo: entity)) { amount in
                door.orientation = simd_quatf(angle: -amount * 1.95, axis: [0, 1, 0])
            }
            return Car(entity: entity, chargePort: chargePort, lamps: try Lamp.named(in: entity))
        case .machEInCode:
            let model = try MachEModel()
            let chargePort = Port(position: ChargePort.position, setOpen: model.chargePort.setOpen)
            return Car(entity: model.entity, chargePort: chargePort, lamps: try Lamp.named(in: model.entity))
        }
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
