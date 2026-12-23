import RealityKit
import simd

/// A point on a surface as a function of two parameters. What the parameters mean
/// (height, distance along the car, ...) is up to the surface.
typealias Surface = (_ u: Float, _ v: Float) -> SIMD3<Float>

/// Raw triangle data, plus the handful of builders the car is made from.
struct SurfaceMesh: Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var indices: [UInt32] = []

    @MainActor
    func resource(named name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    // MARK: Combining

    mutating func append(_ other: SurfaceMesh) {
        let base = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        indices += other.indices.map { $0 + base }
    }

    /// The same surface seen from behind, moved `inset` metres inward.
    func backFace(inset: Float) -> SurfaceMesh {
        var copy = self
        copy.positions = zip(positions, normals).map { $0 - $1 * inset }
        copy.normals = normals.map { -$0 }
        for i in stride(from: 0, to: indices.count, by: 3) { copy.indices.swapAt(i, i + 1) }
        return copy
    }

    func translated(by offset: SIMD3<Float>) -> SurfaceMesh {
        var copy = self
        copy.positions = positions.map { $0 + offset }
        return copy
    }

    /// Replaces the normal of every vertex for which `normal` has a better answer.
    func refiningNormals(_ normal: (SIMD3<Float>) -> SIMD3<Float>?) -> SurfaceMesh {
        var copy = self
        copy.normals = zip(positions, normals).map { normal($0) ?? $1 }
        return copy
    }

    /// Adds a triangle, wound so that it faces the same way as its vertex normals.
    private mutating func addTriangle(_ a: Int, _ b: Int, _ c: Int) {
        let face = cross(positions[b] - positions[a], positions[c] - positions[a])
        guard length_squared(face) > 1e-14 else { return }
        let facesOut = dot(face, normals[a] + normals[b] + normals[c]) >= 0
        indices += (facesOut ? [a, b, c] : [a, c, b]).map(UInt32.init)
    }

    private mutating func addQuadStrip(rows: Int, columns: Int, base: Int = 0) {
        for r in 0..<(rows - 1) {
            for c in 0..<(columns - 1) {
                let i = base + r * columns + c
                addTriangle(i, i + 1, i + columns)
                addTriangle(i + 1, i + columns + 1, i + columns)
            }
        }
    }

    // MARK: Builders

    /// Smooth-shaded mesh from a grid of points. Points in the first and last row are
    /// assumed to lie on the car's centreline, so their normals get no sideways part.
    static func smoothGrid(_ grid: [[SIMD3<Float>]]) -> SurfaceMesh {
        var mesh = SurfaceMesh()
        let rows = grid.count, columns = grid[0].count
        mesh.positions = grid.flatMap { $0 }
        var sums = [SIMD3<Float>](repeating: .zero, count: mesh.positions.count)

        for r in 0..<(rows - 1) {
            for c in 0..<(columns - 1) {
                let i = r * columns + c
                for (a, b, d) in [(i, i + 1, i + columns), (i + 1, i + columns + 1, i + columns)] {
                    let p = mesh.positions[a]
                    var n = cross(mesh.positions[b] - p, mesh.positions[d] - p)
                    if dot(n, outward(from: p)) < 0 { n = -n }
                    sums[a] += n; sums[b] += n; sums[d] += n
                }
            }
        }
        for c in 0..<columns {
            sums[c].x = 0
            sums[(rows - 1) * columns + c].x = 0
        }
        mesh.normals = sums.enumerated().map { index, n in
            length_squared(n) > 1e-16 ? normalize(n) : normalize(outward(from: mesh.positions[index]))
        }
        mesh.addQuadStrip(rows: rows, columns: columns)
        return mesh
    }

    /// Rectangular (in parameter space) piece of a surface, lifted off it by `lift` metres.
    static func patch(
        _ surface: Surface, u: ClosedRange<Float>, v: ClosedRange<Float>,
        steps: (u: Int, v: Int), lift: Float
    ) -> SurfaceMesh {
        var mesh = SurfaceMesh()
        for i in 0...steps.u {
            for j in 0...steps.v {
                mesh.addPoint(
                    on: surface,
                    u: mix(u.lowerBound, u.upperBound, Float(i) / Float(steps.u)),
                    v: mix(v.lowerBound, v.upperBound, Float(j) / Float(steps.v)),
                    lift: lift
                )
            }
        }
        mesh.addQuadStrip(rows: steps.u + 1, columns: steps.v + 1)
        return mesh
    }

    /// Rounded polygon drawn on a surface. The outline must be star-shaped about its centre.
    static func decal(
        _ surface: Surface, outline: [SIMD2<Float>], cornerRadius: Float, lift: Float, rings: Int = 8
    ) -> SurfaceMesh {
        let edge = roundedOutline(outline, radius: cornerRadius)
        let centre = edge.reduce(.zero, +) / Float(edge.count)
        var mesh = SurfaceMesh()
        for ring in 0...rings {
            let t = Float(ring) / Float(rings)
            for point in edge + [edge[0]] {
                let uv = centre + (point - centre) * t
                mesh.addPoint(on: surface, u: uv.x, v: uv.y, lift: lift)
            }
        }
        mesh.addQuadStrip(rows: rings + 1, columns: edge.count + 1)
        return mesh
    }

    /// Constant-width strip that follows a path drawn on a surface, rounding its bends.
    static func ribbon(
        _ surface: Surface, path: [SIMD2<Float>], width: Float, lift: Float
    ) -> SurfaceMesh {
        let uvs = subdivided(softened(softened(path)), maxStep: 0.04)
        let points = uvs.map { surface($0.x, $0.y) }
        var mesh = SurfaceMesh()
        for i in uvs.indices {
            let normal = surfaceNormal(surface, uvs[i].x, uvs[i].y)
            let tangent = points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)]
            let side = normalize(cross(normal, tangent)) * width / 2
            let centre = points[i] + normal * lift
            mesh.positions += [centre - side, centre + side]
            mesh.normals += [normal, normal]
        }
        mesh.addQuadStrip(rows: uvs.count, columns: 2)
        return mesh
    }

    /// Profile of (radius, x) points spun around the X axis, listed from the outer face inward.
    static func lathe(_ profile: [SIMD2<Float>], segments: Int = 64) -> SurfaceMesh {
        var mesh = SurfaceMesh()
        for (p, q) in zip(profile, profile.dropFirst()) {
            let direction = q - p
            let flat = normalize(SIMD2(-direction.y, direction.x)) // (radial, axial)
            let base = mesh.positions.count
            for i in 0...segments {
                let angle = Float(i) / Float(segments) * 2 * .pi
                let radial = SIMD3<Float>(0, cos(angle), sin(angle))
                for point in [p, q] {
                    mesh.positions.append(radial * point.x + SIMD3(point.y, 0, 0))
                    mesh.normals.append(normalize(radial * flat.x + SIMD3(flat.y, 0, 0)))
                }
            }
            mesh.addQuadStrip(rows: segments + 1, columns: 2, base: base)
        }
        return mesh
    }

    /// Flat ring segment in the XY plane, facing +Z.
    static func arc(radius: Float, width: Float, from start: Float, to end: Float) -> SurfaceMesh {
        var mesh = SurfaceMesh()
        let steps = 16
        for i in 0...steps {
            let angle = mix(start, end, Float(i) / Float(steps))
            let direction = SIMD3<Float>(cos(angle), sin(angle), 0)
            mesh.positions += [direction * (radius - width / 2), direction * (radius + width / 2)]
            mesh.normals += [[0, 0, 1], [0, 0, 1]]
        }
        mesh.addQuadStrip(rows: steps + 1, columns: 2)
        return mesh
    }

    /// Flat-shaded solid with eight corners: four around the near end, then the matching four
    /// around the far end.
    static func hexahedron(_ corners: [SIMD3<Float>]) -> SurfaceMesh {
        let centre = corners.reduce(.zero, +) / 8
        var mesh = SurfaceMesh()
        let faces = [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        for face in faces {
            let points = face.map { corners[$0] }
            var normal = normalize(cross(points[1] - points[0], points[3] - points[0]))
            if dot(normal, points[0] - centre) < 0 { normal = -normal }
            let base = mesh.positions.count
            mesh.positions += points
            mesh.normals += [SIMD3<Float>](repeating: normal, count: 4)
            mesh.addTriangle(base, base + 1, base + 2)
            mesh.addTriangle(base, base + 2, base + 3)
        }
        return mesh
    }

    // MARK: Helpers

    private mutating func addPoint(on surface: Surface, u: Float, v: Float, lift: Float) {
        let normal = Self.surfaceNormal(surface, u, v)
        positions.append(surface(u, v) + normal * lift)
        normals.append(normal)
    }

    static func surfaceNormal(_ surface: Surface, _ u: Float, _ v: Float) -> SIMD3<Float> {
        let step: Float = 0.004
        let n = cross(
            surface(u + step, v) - surface(u - step, v),
            surface(u, v + step) - surface(u, v - step)
        )
        let out = outward(from: surface(u, v))
        guard length_squared(n) > 1e-16 else { return normalize(out) }
        return normalize(dot(n, out) < 0 ? -n : n)
    }

    /// Rough "away from the car" direction, used only to pick a normal's sign.
    private static func outward(from p: SIMD3<Float>) -> SIMD3<Float> {
        p - SIMD3(0, 0.6, simd_clamp(p.z, -1.5, 1.5))
    }

    /// Cuts the corners off a path, keeping its ends in place.
    private static func softened(_ path: [SIMD2<Float>]) -> [SIMD2<Float>] {
        guard path.count > 2 else { return path }
        let cuts = zip(path, path.dropFirst()).flatMap { a, b in [a + (b - a) * 0.25, a + (b - a) * 0.75] }
        return [path[0]] + cuts.dropFirst().dropLast() + [path[path.count - 1]]
    }

    private static func subdivided(_ path: [SIMD2<Float>], maxStep: Float) -> [SIMD2<Float>] {
        var result = [path[0]]
        for (a, b) in zip(path, path.dropFirst()) {
            let count = max(1, Int((distance(a, b) / maxStep).rounded(.up)))
            for i in 1...count { result.append(a + (b - a) * Float(i) / Float(count)) }
        }
        return result
    }

    private static func roundedOutline(_ corners: [SIMD2<Float>], radius: Float) -> [SIMD2<Float>] {
        var outline: [SIMD2<Float>] = []
        for i in corners.indices {
            let corner = corners[i]
            let previous = corners[(i + corners.count - 1) % corners.count]
            let next = corners[(i + 1) % corners.count]
            let r = min(radius, distance(corner, previous) * 0.45, distance(corner, next) * 0.45)
            let start = corner + normalize(previous - corner) * r
            let end = corner + normalize(next - corner) * r
            for step in 0...6 {
                let t = Float(step) / 6
                let a = start + (corner - start) * t, b = corner + (end - corner) * t
                outline.append(a + (b - a) * t)
            }
        }
        return subdivided(outline + [outline[0]], maxStep: 0.05).dropLast()
    }
}

func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
