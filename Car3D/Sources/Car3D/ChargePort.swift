import RealityKit
import UIKit

/// Charge port on the driver's front fender: a hinged door over a J1772/CCS inlet. The model has
/// none, so this is laid over the fender.
@MainActor
struct ChargePort {
    let entity = Entity()
    /// Where plugs go: its origin is the middle of the inlet, and +Z points straight out of the car.
    let socket = Entity()
    private let hinge = Entity()
    private let door: ModelEntity
    private let statusLight: ModelEntity

    /// Middle of the port on the car, as distance forward and height.
    nonisolated private static let centre = SIMD2<Float>(1.064, 0.921)
    /// Where the port sits on the car, for the camera to look at.
    nonisolated static let position = fender(centre.x, centre.y)

    /// The driver's front fender of `MachE.usdz` around the port: a smooth surface fitted to the
    /// model, good to about 1 mm for 10 cm around.
    nonisolated private static func fender(_ forward: Float, _ height: Float) -> SIMD3<Float> {
        let z = forward - centre.x, y = height - centre.y
        let level = 0.90634 + y * (-0.23381 + y * (-0.67771 + y * (-5.88463 - 50.96249 * y)))
        let slope = 0.04948 + y * (-0.24733 + y * (-4.33213 - 5.58958 * y))
        let bend = 0.0125 + y * (-0.00055 - 7.49393 * y)
        let twist = -0.07973 + 0.9377 * y
        return [level + z * (slope + z * (bend + z * twist)), height, forward]
    }

    /// `paint` is the paint of the car, for the door.
    init(paint: any Material) throws {
        let centre = Self.centre
        statusLight = ModelEntity(mesh: try Self.statusRing(), materials: [])
        func outline(halfSize: Float) -> [SIMD2<Float>] {
            [[-1, 1], [1, 1], [1, -1], [-1, -1]].map { centre + $0 * halfSize }
        }

        // The door swings on its front edge, so its mesh is stored relative to that point.
        hinge.position = Self.fender(centre.x + 0.084, centre.y) + [0.004, 0, 0]
        let panel = SurfaceMesh.decal(Self.fender, outline: outline(halfSize: 0.084), cornerRadius: 0.032, lift: 0.004)
            .translated(by: -hinge.position)
        door = ModelEntity(mesh: try panel.resource(named: "Door"), materials: [paint])
        hinge.addChild(door)
        hinge.addChild(ModelEntity(mesh: try panel.backFace(inset: 0.003).resource(named: "Door back"), materials: [Self.trim]))

        entity.name = "Charge port"
        entity.addChild(hinge)
        // The recess is slightly larger than the door, which leaves the shut line visible.
        let recess = SurfaceMesh.decal(Self.fender, outline: outline(halfSize: 0.0875), cornerRadius: 0.034, lift: 0.0025)
        entity.addChild(ModelEntity(mesh: try recess.resource(named: "Recess"), materials: [Self.gap]))

        let normal = SurfaceMesh.surfaceNormal(Self.fender, centre.x, centre.y)
        socket.position = Self.position + normal * 0.003
        socket.orientation = simd_quatf(from: [1, 0, 0], to: normal) * simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        entity.addChild(socket)
        buildInlet()
        setCharging(false)
        setOpen(0)
    }

    /// 0 is closed, 1 is fully open.
    func setOpen(_ amount: Float) {
        hinge.orientation = simd_quatf(angle: -amount * 1.95, axis: [0, 1, 0])
        // The inlet stands out further than the closed door, and would show through it.
        socket.isEnabled = amount > 0.1
    }

    func setPaint(_ paint: any Material) {
        door.model?.materials = [paint]
    }

    /// The status light is white when the port is open, and neon while the car charges.
    func setCharging(_ isCharging: Bool) {
        statusLight.model?.materials = [isCharging ? Self.neon : Self.white]
    }

    // MARK: Inlet

    private func buildInlet() {
        let connector = Entity()
        connector.scale = .init(repeating: 1.15)
        socket.addChild(connector)

        func disc(_ radius: Float, at x: Float, _ y: Float, depth: Float, _ material: any Material) {
            let part = ModelEntity(mesh: .generateCylinder(height: depth, radius: radius), materials: [material])
            part.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            part.position = [x, y, depth / 2]
            connector.addChild(part)
        }
        func pin(_ radius: Float, at x: Float, _ y: Float, on base: Float) {
            disc(radius, at: x, y, depth: base + 0.001, Self.gap)
            disc(radius * 0.6, at: x, y, depth: base + 0.002, Self.copper)
        }

        // AC connector: two power pins, ground, and two small signal pins.
        disc(0.028, at: 0, 0.020, depth: 0.007, Self.steel)
        disc(0.0255, at: 0, 0.020, depth: 0.008, Self.trim)
        pin(0.0062, at: -0.0095, 0.0275, on: 0.008)
        pin(0.0062, at: 0.0095, 0.0275, on: 0.008)
        pin(0.0055, at: 0, 0.0055, on: 0.008)
        pin(0.0035, at: -0.0155, 0.012, on: 0.008)
        pin(0.0035, at: 0.0155, 0.012, on: 0.008)

        // DC fast-charge pins underneath.
        let block = ModelEntity(
            mesh: .generateBox(size: [0.066, 0.031, 0.007], cornerRadius: 0.0034), materials: [Self.trim])
        block.position = [0, -0.030, 0.0035]
        connector.addChild(block)
        pin(0.0105, at: -0.0165, -0.030, on: 0.007)
        pin(0.0105, at: 0.0165, -0.030, on: 0.007)

        statusLight.position.z = 0.002
        socket.addChild(statusLight)
    }

    /// A ring in five segments.
    private static func statusRing() throws -> MeshResource {
        var ring = SurfaceMesh()
        for index in 0..<5 {
            let start = Float.pi / 2 + (Float(index) + 0.06) / 5 * 2 * .pi
            ring.append(.arc(radius: 0.071, width: 0.006, from: start, to: start + 0.88 / 5 * 2 * .pi))
        }
        return try ring.resource(named: "Status light")
    }

    // MARK: Materials

    private static let trim = surface(UIColor(white: 0.045, alpha: 1), roughness: 0.6)
    private static let gap = surface(UIColor(white: 0.01, alpha: 1), roughness: 0.9)
    private static let steel = surface(UIColor(white: 0.35, alpha: 1), roughness: 0.4, metallic: 0.9)
    private static let copper = surface(UIColor(red: 0.8, green: 0.5, blue: 0.3, alpha: 1), roughness: 0.3, metallic: 1)
    private static let white = glowing(UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1), intensity: 1.2)
    private static let neon = glowing(UIColor(red: 0.62, green: 1, blue: 0.02, alpha: 1), intensity: 2)

    private static func surface(_ color: UIColor, roughness: Float, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        return material
    }

    private static func glowing(_ color: UIColor, intensity: Float) -> PhysicallyBasedMaterial {
        var material = surface(color, roughness: 0.2)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        return material
    }
}
