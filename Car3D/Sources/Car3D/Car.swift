import RealityKit
import simd

/// The car on show: in metres, standing on the origin, with its nose toward +Z and the driver's
/// side toward +X.
///
/// `MachE.reality` is made from `Models/MachE.usdz` by `Models/ExportReality.swift`, as RealityKit
/// loads it several times faster. The model is "2021 Ford Mustang Mach-E GT 4x" by Ddiaz Design,
/// licensed CC BY-NC-SA 4.0 (credit the author, no commercial use, share changes under the
/// same licence).
/// https://sketchfab.com/3d-models/2021-ford-mustang-mach-e-gt-4x-98c3a8f248b44670834a37761afbd12c
@MainActor
struct Car {
    static let title = "Mustang Mach-E GT"

    let entity: Entity
    /// Width, height and length.
    let size: SIMD3<Float>
    /// Headlights and taillights.
    let lamps: [Lamp]
    let glow: LampGlow
    let chargePort: ChargePort
    let frontWheels: FrontWheels
    let tires: TireIndicators
    let warnings: WarningMarkers
    private let body: Entity
    private let factoryPaint: PhysicallyBasedMaterial

    struct MissingPart: Error { let name: String }

    static func load() async throws -> Car {
        await UnlitMaterial.prepareGlow()
        // The file says it is only 4.7 cm long, so scale it to the length of the real car.
        let entity = Entity.standing(try await Entity(named: "MachE", in: .module), extent: 4.743, along: 2)
        let size = entity.visualBounds(relativeTo: entity).extents
        let lamps = try Lamp.machE(in: entity)
        let glow = try LampGlow(on: entity, size: size)
        let (body, paint) = try paintedBody(of: entity)
        let chargePort = try ChargePort(paint: paint)
        entity.addChild(chargePort.entity)
        let frontWheels = try FrontWheels(of: entity)
        return Car(
            entity: entity, size: size, lamps: lamps, glow: glow, chargePort: chargePort,
            frontWheels: frontWheels, tires: try TireIndicators(on: entity, frontWheels: frontWheels),
            warnings: try WarningMarkers(on: entity), body: body, factoryPaint: paint)
    }

    /// Paints the body, and the door of the charge port to match.
    func setPaint(_ color: PaintColor) {
        let paint = color.applied(to: factoryPaint)
        body.components[ModelComponent.self]?.materials = [paint]
        chargePort.setPaint(paint)
    }

    /// The painted panels. They are a single part of the model, with a material to themselves.
    private static func paintedBody(of car: Entity) throws -> (part: Entity, paint: PhysicallyBasedMaterial) {
        let name = "body_Paint_Geo_lodA"
        guard let body = car.firstDescendant(where: { $0.hasAncestor(named: name) && $0.components.has(ModelComponent.self) }),
              let paint = body.components[ModelComponent.self]?.materials.first as? PhysicallyBasedMaterial
        else { throw MissingPart(name: name) }
        return (body, paint)
    }
}

extension Entity {
    /// Wraps a model so that it measures `extent` metres along the given axis (0, 1 or 2 for x, y
    /// or z), and stands on the ground with its middle over the origin.
    static func standing(_ model: Entity, extent: Float, along axis: Int) -> Entity {
        let wrapper = Entity()
        wrapper.addChild(model)
        model.scale *= extent / model.visualBounds(relativeTo: wrapper).extents[axis]
        let bounds = model.visualBounds(relativeTo: wrapper)
        model.position -= [bounds.center.x, bounds.min.y, bounds.center.z]
        return wrapper
    }

    func firstDescendant(where matches: (Entity) -> Bool) -> Entity? {
        for child in children {
            if matches(child) { return child }
            if let found = child.firstDescendant(where: matches) { return found }
        }
        return nil
    }

    /// Whether this entity or one above it has a name starting with `prefix`.
    func hasAncestor(named prefix: String) -> Bool {
        name.hasPrefix(prefix) || (parent?.hasAncestor(named: prefix) ?? false)
    }
}
