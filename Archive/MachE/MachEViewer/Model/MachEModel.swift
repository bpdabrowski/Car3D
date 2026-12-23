import RealityKit
import simd

/// Assembles the Mach-E from the surfaces in `MachEShape`.
@MainActor
struct MachEModel {
    let entity = Entity()
    let chargePort: ChargePort

    init() throws {
        entity.name = "Mustang Mach-E"
        chargePort = try ChargePort()

        let body = MachEShape.bodyMesh()
        try add("Body", body, Materials.paint)
        try add("Body lining", body.backFace(inset: 0.012), Materials.gap)
        try add("Cabin", MachEShape.cabinMesh(), Materials.paint)
        try add("Underbody", Self.underbody(), Materials.gap)
        try add("Glass", Self.glass(), Materials.glass)
        try add("Black panels", Self.blackPanels(), Materials.glossBlack)
        try add("Trim", MachEDetails.trim(), Materials.trim)
        try add("Panel gaps", MachEDetails.panelGaps(), Materials.gap)
        try add("Headlights", MachEDetails.headlights(), Materials.headlight)
        try add("Taillights", MachEDetails.taillights(), Materials.taillight)
        try addMirrors()
        try addWheels()
        entity.addChild(chargePort.entity)
    }

    private func add(_ name: String, _ mesh: SurfaceMesh, _ material: any Material, to parent: Entity? = nil) throws {
        let part = ModelEntity(mesh: try mesh.resource(named: name), materials: [material])
        part.name = name
        (parent ?? entity).addChild(part)
    }

    // MARK: Body details

    /// Fills the shell so nothing shows through the wheel arches.
    private static func underbody() -> SurfaceMesh {
        func box(x: Float, y: ClosedRange<Float>, z: ClosedRange<Float>) -> SurfaceMesh {
            .hexahedron([z.lowerBound, z.upperBound].flatMap { z in
                [[-x, y.lowerBound, z], [x, y.lowerBound, z], [x, y.upperBound, z], [-x, y.upperBound, z]] as [SIMD3<Float>]
            })
        }
        var mesh = box(x: 0.62, y: 0.25...0.82, z: -2.0...2.0)
        mesh.append(box(x: 0.86, y: 0.25...0.5, z: -1.03...1.03))
        return mesh
    }

    private static func glass() -> SurfaceMesh {
        let lift: Float = 0.004
        var mesh = SurfaceMesh()
        // Windshield, panoramic roof, rear window.
        mesh.append(.patch(MachEShape.cabin, u: 0.27...0.97, v: 1.75...4.25, steps: (24, 36), lift: lift))
        mesh.append(.patch(MachEShape.cabin, u: -1.42...0.24, v: 1.95...4.05, steps: (40, 36), lift: lift))
        mesh.append(.patch(MachEShape.cabin, u: -1.99 ... -1.46, v: 2.0...4.0, steps: (24, 36), lift: lift))

        // Side windows. The top edge follows the roof, then dives toward the tail.
        for side in [Float(1), -1] {
            let window: Surface = { z, t in
                let upper = 0.97 - 0.72 * pow(simd_clamp((-0.75 - z) / 0.95, 0, 1), 1.6)
                let q = mix(0.13, upper, t)
                return MachEShape.cabin(z, side > 0 ? q : 6 - q)
            }
            for span in [Float(-0.27)...0.70, -1.18 ... -0.32, -1.66 ... -1.205] {
                mesh.append(.patch(window, u: span, v: 0...1, steps: (24, 10), lift: lift))
            }
        }
        return mesh
    }

    /// Black band under the roof glass and pillars between the side windows.
    private static func blackPanels() -> SurfaceMesh {
        var mesh = MachEDetails.exteriorPanels()
        // Black band under the roof glass, so the seams between panes read as black.
        mesh.append(.patch(MachEShape.cabin, u: -2.01...0.99, v: 1.9...4.1, steps: (80, 36), lift: 0.002))
        for side in [Float(1), -1] {
            // Pillars between the side windows.
            let pillars: Surface = { z, t in
                let upper = 0.97 - 0.72 * pow(simd_clamp((-0.75 - z) / 0.95, 0, 1), 1.6)
                let q = mix(0.13, upper, t)
                return MachEShape.cabin(z, side > 0 ? q : 6 - q)
            }
            mesh.append(.patch(pillars, u: -1.665...0.71, v: -0.05...1.02, steps: (60, 10), lift: 0.002))
        }
        return mesh
    }

    // MARK: Mirrors and wheels

    private func addMirrors() throws {
        for side in [Float(1), -1] {
            let shell = ModelEntity(
                mesh: .generateBox(size: [0.23, 0.15, 0.12], cornerRadius: 0.052), materials: [Materials.paint])
            shell.name = "Mirror"
            shell.position = [side * 1.0, 1.125, 0.60]
            entity.addChild(shell)

            let glass = ModelEntity(
                mesh: .generateBox(size: [0.17, 0.095, 0.01], cornerRadius: 0.004), materials: [Materials.glass])
            glass.position = [side * 1.0, 1.125, 0.538]
            entity.addChild(glass)

            let arm = SurfaceMesh.hexahedron([
                [side * 0.80, 1.00, 0.57], [side * 0.80, 1.00, 0.67], [side * 0.80, 1.04, 0.67], [side * 0.80, 1.04, 0.57],
                [side * 0.97, 1.06, 0.58], [side * 0.97, 1.06, 0.63], [side * 0.97, 1.09, 0.63], [side * 0.97, 1.09, 0.58],
            ])
            try add("Mirror arm", arm, Materials.trim)
        }
    }

    private func addWheels() throws {
        let tire = SurfaceMesh.lathe([
            [0.240, 0.085], [0.262, 0.108], [0.300, 0.116], [0.335, 0.110], [0.355, 0.096], [0.365, 0.070],
            [0.365, -0.070], [0.355, -0.096], [0.300, -0.116], [0.240, -0.100],
        ])
        let barrel = SurfaceMesh.lathe([[0.232, 0.080], [0.222, -0.06], [0, -0.06]].map { $0 })
        let brake = SurfaceMesh.lathe([[0, 0.012], [0.165, 0.012], [0.165, -0.012]])
        var rim = SurfaceMesh.lathe([[0.226, 0.084], [0.230, 0.092], [0.246, 0.094], [0.250, 0.084]].reversed())
        rim.append(.lathe([[0, 0.080], [0.036, 0.078], [0.058, 0.066], [0.062, 0.03]]))
        for index in 0..<5 {
            for offset in [Float(-0.15), 0.15] {
                let hubAngle = Float(index) / 5 * 2 * .pi + offset * 0.9
                let rimAngle = Float(index) / 5 * 2 * .pi + offset * 1.35
                rim.append(MachEDetails.spoke(hubAngle: hubAngle, rimAngle: rimAngle))
            }
        }

        for z in [MachEShape.frontAxle, MachEShape.rearAxle] {
            for side in [Float(1), -1] {
                let wheel = Entity()
                wheel.name = "Wheel"
                wheel.position = [side * 0.790, MachEShape.axleHeight, z]
                wheel.orientation = simd_quatf(angle: side > 0 ? 0 : .pi, axis: [0, 1, 0])
                try add("Tire", tire, Materials.rubber, to: wheel)
                try add("Barrel", barrel, Materials.gap, to: wheel)
                try add("Brake", brake, Materials.steel, to: wheel)
                try add("Rim", rim, Materials.alloy, to: wheel)
                entity.addChild(wheel)
            }
        }
    }
}
