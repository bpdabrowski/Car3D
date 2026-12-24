import RealityKit
import simd

/// A triangle as seen by the tests that pick parts out of a mesh.
struct Triangle {
    /// Its middle and the way it faces, in the space the caller asked for.
    var centre: SIMD3<Float>
    var normal: SIMD3<Float>
}

extension Entity {
    /// Cuts the triangles that pass the test out of this entity's mesh, and returns them as a new
    /// part in the same place, with the same materials. The part becomes a child of `space`, whose
    /// coordinates the test uses. Nil if no triangle passes.
    func splitOff(named name: String, in space: Entity, where isWanted: (Triangle) -> Bool) throws -> ModelEntity? {
        guard var model = components[ModelComponent.self] else { return nil }
        let matrix = transformMatrix(relativeTo: space)
        guard let (picked, rest) = try model.mesh.split(matrix: matrix, where: isWanted) else { return nil }

        let part = ModelEntity(mesh: picked, materials: model.materials)
        part.name = name
        space.addChild(part)
        part.setTransformMatrix(matrix, relativeTo: space)
        if let rest {
            model.mesh = rest
            components.set(model)
        } else {
            components.remove(ModelComponent.self)
        }
        return part
    }
}

@MainActor
private extension MeshResource {
    func split(
        matrix: simd_float4x4, where isWanted: (Triangle) -> Bool
    ) throws -> (picked: MeshResource, rest: MeshResource?)? {
        func inSpace(_ v: SIMD3<Float>, _ w: Float) -> SIMD3<Float> {
            let moved = matrix * SIMD4(v, w)
            return [moved.x, moved.y, moved.z]
        }
        var picked: [Model] = [], rest: [Model] = []
        for model in contents.models {
            var pickedParts: [Part] = [], restParts: [Part] = []
            for part in model.parts {
                guard let indices = part.triangleIndices?.elements else { continue }
                let points = part.positions.elements, normals = part.normals?.elements
                var wanted: [UInt32] = [], unwanted: [UInt32] = []
                for i in stride(from: 0, to: indices.count - 2, by: 3) {
                    let corners = indices[i..<(i + 3)]
                    let p = corners.map { inSpace(points[Int($0)], 1) }
                    let facing = normals.map { n in corners.reduce(SIMD3<Float>.zero) { $0 + inSpace(n[Int($1)], 0) } }
                        ?? cross(p[1] - p[0], p[2] - p[0])
                    let triangle = Triangle(
                        centre: (p[0] + p[1] + p[2]) / 3,
                        normal: length_squared(facing) > 0 ? normalize(facing) : .zero)
                    if isWanted(triangle) { wanted += corners } else { unwanted += corners }
                }
                for (triangles, isPicked) in [(wanted, true), (unwanted, false)] where !triangles.isEmpty {
                    let copy = part.keeping(triangles)
                    if isPicked { pickedParts.append(copy) } else { restParts.append(copy) }
                }
            }
            if !pickedParts.isEmpty { picked.append(Model(id: model.id, parts: pickedParts)) }
            if !restParts.isEmpty { rest.append(Model(id: model.id, parts: restParts)) }
        }
        guard !picked.isEmpty else { return nil }
        func resource(_ models: [Model]) throws -> MeshResource {
            var copy = Contents()
            copy.models = MeshModelCollection(models)
            copy.instances = MeshInstanceCollection(contents.instances.filter { instance in
                models.contains { $0.id == instance.model }
            })
            return try .generate(from: copy)
        }
        return (try resource(picked), rest.isEmpty ? nil : try resource(rest))
    }
}

private extension MeshResource.Part {
    /// Copy with only these triangles and the vertices they use, so that its bounds fit it.
    func keeping(_ triangles: [UInt32]) -> MeshResource.Part {
        var newIndex: [UInt32: UInt32] = [:], used: [Int] = []
        let indices = triangles.map { old in
            if let known = newIndex[old] { return known }
            let index = UInt32(used.count)
            newIndex[old] = index
            used.append(Int(old))
            return index
        }
        func subset<T>(_ buffer: MeshBuffer<T>?) -> [T]? {
            guard let elements = buffer?.elements else { return nil }
            return used.map { elements[$0] }
        }
        var copy = MeshResource.Part(id: id, materialIndex: materialIndex)
        copy.positions = MeshBuffer(subset(positions)!)
        copy.normals = subset(normals).map { MeshBuffer($0) }
        copy.tangents = subset(tangents).map { MeshBuffer($0) }
        copy.bitangents = subset(bitangents).map { MeshBuffer($0) }
        copy.textureCoordinates = subset(textureCoordinates).map { MeshBuffer($0) }
        copy.triangleIndices = MeshBuffer(indices)
        return copy
    }
}
