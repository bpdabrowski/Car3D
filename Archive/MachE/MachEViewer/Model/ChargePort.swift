import RealityKit
import simd

/// Charge port on the driver's front fender: a hinged door over a J1772/CCS inlet.
@MainActor
struct ChargePort {
    let entity = Entity()
    private let hinge = Entity()
    private let inlet = Entity()

    /// Where the port sits on the car, for the camera to look at.
    nonisolated static let position = MachEShape.side(1)(MachEShape.chargePort.x, MachEShape.chargePort.y)

    init() throws {
        entity.name = "Charge port"
        let centre = MachEShape.chargePort
        let surface = MachEShape.side(1)
        func outline(halfSize: Float) -> [SIMD2<Float>] {
            [[-1, 1], [1, 1], [1, -1], [-1, -1]].map { centre + $0 * halfSize }
        }

        // The recess is slightly larger than the door, which leaves the shut line visible.
        let recess = SurfaceMesh.decal(surface, outline: outline(halfSize: 0.094), cornerRadius: 0.034, lift: 0.003)
        entity.addChild(ModelEntity(mesh: try recess.resource(named: "Recess"), materials: [Materials.gap]))

        // The door swings on its front edge, so its mesh is stored relative to that point.
        hinge.position = surface(centre.x + 0.088, centre.y) + [0.005, 0, 0]
        let door = SurfaceMesh.decal(surface, outline: outline(halfSize: 0.088), cornerRadius: 0.030, lift: 0.005)
            .translated(by: -hinge.position)
        hinge.addChild(ModelEntity(mesh: try door.resource(named: "Door"), materials: [Materials.paint]))
        hinge.addChild(ModelEntity(mesh: try door.backFace(inset: 0.003).resource(named: "Door back"), materials: [Materials.trim]))
        entity.addChild(hinge)

        // Inlet parts face local +Z, which points straight out of the fender.
        let normal = SurfaceMesh.surfaceNormal(surface, centre.x, centre.y)
        inlet.position = Self.position + normal * 0.004
        inlet.orientation = simd_quatf(from: [1, 0, 0], to: normal) * simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        entity.addChild(inlet)
        try buildInlet()
        setOpen(0)
    }

    /// 0 is closed, 1 is fully open.
    func setOpen(_ amount: Float) {
        hinge.orientation = simd_quatf(angle: -amount * 1.95, axis: [0, 1, 0])
        inlet.isEnabled = amount > 0.01
    }

    private func buildInlet() throws {
        let connector = Entity()
        connector.scale = .init(repeating: 1.25)
        inlet.addChild(connector)

        func disc(_ radius: Float, at x: Float, _ y: Float, depth: Float, _ material: any Material) {
            let part = ModelEntity(mesh: .generateCylinder(height: depth, radius: radius), materials: [material])
            part.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            part.position = [x, y, depth / 2]
            connector.addChild(part)
        }
        func pin(_ radius: Float, at x: Float, _ y: Float, on base: Float) {
            disc(radius, at: x, y, depth: base + 0.001, Materials.glossBlack)
            disc(radius * 0.6, at: x, y, depth: base + 0.002, Materials.copper)
        }

        // AC connector: two power pins, ground, and two small signal pins.
        disc(0.028, at: 0, 0.020, depth: 0.007, Materials.steel)
        disc(0.0255, at: 0, 0.020, depth: 0.008, Materials.trim)
        pin(0.0062, at: -0.0095, 0.0275, on: 0.008)
        pin(0.0062, at: 0.0095, 0.0275, on: 0.008)
        pin(0.0055, at: 0, 0.0055, on: 0.008)
        pin(0.0035, at: -0.0155, 0.012, on: 0.008)
        pin(0.0035, at: 0.0155, 0.012, on: 0.008)

        // DC fast-charge pins underneath.
        let block = ModelEntity(
            mesh: .generateBox(size: [0.066, 0.031, 0.007], cornerRadius: 0.0034), materials: [Materials.trim])
        block.position = [0, -0.030, 0.0035]
        connector.addChild(block)
        pin(0.0105, at: -0.0165, -0.030, on: 0.007)
        pin(0.0105, at: 0.0165, -0.030, on: 0.007)

        // Charge-status light: a ring in five segments.
        var ring = SurfaceMesh()
        for index in 0..<5 {
            let start = Float.pi / 2 + (Float(index) + 0.06) / 5 * 2 * .pi
            ring.append(.arc(radius: 0.074, width: 0.006, from: start, to: start + 0.88 / 5 * 2 * .pi))
        }
        let light = ModelEntity(mesh: try ring.resource(named: "Status light"), materials: [Materials.chargeRing])
        light.position.z = 0.002
        inlet.addChild(light)
    }
}
