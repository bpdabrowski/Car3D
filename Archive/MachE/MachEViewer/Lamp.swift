import RealityKit
import UIKit

/// A headlight or taillight surface that can be switched on and off.
@MainActor
struct Lamp {
    private let entity: Entity
    private let lit: PhysicallyBasedMaterial
    private let unlit: PhysicallyBasedMaterial

    enum Kind { case head, tail }

    /// `entity` must have a mesh. It is off until told otherwise.
    init(_ entity: Entity, kind: Kind) {
        self.entity = entity
        switch kind {
        case .head:
            unlit = Self.material(UIColor(red: 0.62, green: 0.65, blue: 0.68, alpha: 1), glow: nil)
            lit = Self.material(.white, glow: UIColor(red: 0.93, green: 0.97, blue: 1, alpha: 1))
        case .tail:
            unlit = Self.material(UIColor(red: 0.30, green: 0.01, blue: 0.02, alpha: 1), glow: nil)
            lit = Self.material(UIColor(red: 0.9, green: 0.02, blue: 0.02, alpha: 1), glow: UIColor(red: 1, green: 0.03, blue: 0.02, alpha: 1))
        }
        set(on: false)
    }

    func set(on: Bool) {
        guard var model = entity.components[ModelComponent.self] else { return }
        model.materials = model.materials.map { _ in on ? lit : unlit }
        entity.components.set(model)
    }

    private static func material(_ color: UIColor, glow: UIColor?) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = 0.2
        material.faceCulling = .none
        // Set even when off: otherwise RealityKit keeps the glow of the material being replaced.
        material.emissiveColor = .init(color: glow ?? .black)
        material.emissiveIntensity = glow == nil ? 0 : 3
        return material
    }
}

// MARK: Finding the lamps

extension Lamp {
    /// Cars whose lamps are parts of their own, named "Headlights" and "Taillights".
    static func named(in car: Entity) throws -> [Lamp] {
        try [("Headlights", Kind.head), ("Taillights", .tail)].map { name, kind in
            guard let part = car.findEntity(named: name)?.firstWithMesh() else { throw Car.MissingPart(name: name) }
            return Lamp(part, kind: kind)
        }
    }

    /// The Ford GT has all its lamps in one mesh. Each surface is coloured by its own patch of the
    /// lamp texture, so the patches show which triangles are light strips and which are lenses.
    static func fordGT(in car: Entity) throws -> [Lamp] {
        let name = "Light_Geo_lodA"
        guard let housing = car.findEntity(named: name)?.firstWithMesh(),
              let mesh = housing.components[ModelComponent.self]?.mesh
        else { throw Car.MissingPart(name: name) }

        /// Strips of the headlights and rings of the taillights.
        func isStrip(_ uv: SIMD2<Float>) -> Bool { uv.x > 0.87 && (0.75...0.835).contains(uv.y) }
        /// Front faces of the headlight projectors.
        func isLens(_ uv: SIMD2<Float>) -> Bool { uv.x < 0.71 && (0.11...0.255).contains(uv.y) }
        /// Lower rear lamps and side markers.
        func isMarker(_ uv: SIMD2<Float>) -> Bool { (uv.x > 0.71 ? 0.21...0.73 : 0.57...0.73).contains(uv.y) }

        let front = try mesh.picking { position, uv in position.z > 0 && (isStrip(uv) || isLens(uv)) }
        let rear = try mesh.picking { position, uv in position.z < 0 && (isStrip(uv) || isMarker(uv)) }
        return try [(front, Kind.head), (rear, .tail)].map { mesh, kind in
            guard let mesh else { throw Car.MissingPart(name: "\(name) (\(kind))") }
            let overlay = ModelEntity(mesh: mesh, materials: [PhysicallyBasedMaterial()])
            overlay.name = kind == .head ? "Headlights" : "Taillights"
            housing.addChild(overlay)
            return Lamp(overlay, kind: kind)
        }
    }
}

private extension Entity {
    func firstWithMesh() -> Entity? {
        if components.has(ModelComponent.self) { return self }
        for child in children {
            if let found = child.firstWithMesh() { return found }
        }
        return nil
    }
}

@MainActor
private extension MeshResource {
    /// Copy of the triangles whose centre passes the test, lifted just clear of the original.
    /// Nil if there are none.
    func picking(_ isWanted: (_ position: SIMD3<Float>, _ uv: SIMD2<Float>) -> Bool) throws -> MeshResource? {
        let lift: Float = 0.0015
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], indices: [UInt32] = []
        for part in contents.models.flatMap(\.parts) {
            guard let triangles = part.triangleIndices?.elements, let uvs = part.textureCoordinates?.elements,
                  let partNormals = part.normals?.elements else { continue }
            let points = part.positions.elements
            for i in stride(from: 0, to: triangles.count - 2, by: 3) {
                let corners = triangles[i..<(i + 3)].map(Int.init)
                let centre = corners.reduce(SIMD3<Float>.zero) { $0 + points[$1] } / 3
                let uv = corners.reduce(SIMD2<Float>.zero) { $0 + uvs[$1] } / 3
                guard isWanted(centre, uv) else { continue }
                for corner in corners {
                    indices.append(UInt32(positions.count))
                    positions.append(points[corner] + partNormals[corner] * lift)
                    normals.append(partNormals[corner])
                }
            }
        }
        guard !indices.isEmpty else { return nil }
        var descriptor = MeshDescriptor(name: "Lamp")
        descriptor.positions = .init(positions)
        descriptor.normals = .init(normals)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }
}
