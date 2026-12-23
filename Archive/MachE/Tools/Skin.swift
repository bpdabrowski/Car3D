import simd

/// A mesh that remembers where each vertex sits on its surface, so shapes can be cut out of it.
struct Skin {
    struct Vertex {
        var position: SIMD3<Float>
        var normal: SIMD3<Float>
        var uv: SIMD2<Float>
    }

    var vertices: [Vertex] = []
    var indices: [UInt32] = []

    init() {}

    init(grid: [[Vertex]]) {
        vertices = grid.flatMap { $0 }
        let columns = grid[0].count
        for r in 0..<(grid.count - 1) {
            for c in 0..<(columns - 1) {
                let i = r * columns + c
                let across = i + 1, down = i + columns, far = i + columns + 1
                // Split each quad along the flatter diagonal, so highlights keep a clean edge.
                if dot(vertices[i].normal, vertices[far].normal) > dot(vertices[across].normal, vertices[down].normal) {
                    addTriangle(i, across, far)
                    addTriangle(i, far, down)
                } else {
                    addTriangle(i, across, down)
                    addTriangle(across, far, down)
                }
            }
        }
    }

    private mutating func addTriangle(_ a: Int, _ b: Int, _ c: Int) {
        let p = vertices[a], q = vertices[b], r = vertices[c]
        let face = cross(q.position - p.position, r.position - p.position)
        guard length_squared(face) > 1e-14 else { return }
        let facesOut = dot(face, p.normal + q.normal + r.normal) >= 0
        indices += (facesOut ? [a, b, c] : [a, c, b]).map(UInt32.init)
    }

    mutating func append(_ other: Skin) {
        let base = UInt32(vertices.count)
        vertices += other.vertices
        indices += other.indices.map { $0 + base }
    }

    /// Cuts along a convex outline and returns the piece that was inside, leaving the rest here.
    /// `address` converts a vertex's `uv` to the outline's coordinates.
    mutating func cut(
        _ outline: [SIMD2<Float>], address: (SIMD2<Float>) -> SIMD2<Float> = { $0 }
    ) -> Skin {
        var low = outline[0], high = outline[0]
        for p in outline { low = simd_min(low, p); high = simd_max(high, p) }
        let edges = zip(outline, outline.dropFirst() + [outline[0]]).map { ($0, $1) }
        func inside(_ p: SIMD2<Float>, _ edge: (SIMD2<Float>, SIMD2<Float>)) -> Float {
            let along = edge.1 - edge.0, to = p - edge.0
            return along.x * to.y - along.y * to.x
        }

        var rest = Skin(), piece = Skin()
        var restIndex: [UInt32: UInt32] = [:]
        for i in stride(from: 0, to: indices.count, by: 3) {
            let corners = indices[i..<(i + 3)]
            var polygon = corners.map { index -> (Vertex, SIMD2<Float>) in
                let v = vertices[Int(index)]
                return (v, address(v.uv))
            }
            let a = simd_min(simd_min(polygon[0].1, polygon[1].1), polygon[2].1)
            let b = simd_max(simd_max(polygon[0].1, polygon[1].1), polygon[2].1)
            let apart = b.x <= low.x || a.x >= high.x || b.y <= low.y || a.y >= high.y || b.x - a.x > 4
                || edges.contains { edge in polygon.allSatisfy { inside($0.1, edge) <= 0 } }
            if apart {
                for index in corners {
                    if restIndex[index] == nil {
                        restIndex[index] = UInt32(rest.vertices.count)
                        rest.vertices.append(vertices[Int(index)])
                    }
                    rest.indices.append(restIndex[index]!)
                }
                continue
            }
            for edge in edges {
                var kept: [(Vertex, SIMD2<Float>)] = [], off: [(Vertex, SIMD2<Float>)] = []
                for j in polygon.indices {
                    let p = polygon[j], q = polygon[(j + 1) % polygon.count]
                    let dp = inside(p.1, edge), dq = inside(q.1, edge)
                    if dp >= 0 { kept.append(p) }
                    if dp <= 0 { off.append(p) }
                    if (dp > 0 && dq < 0) || (dp < 0 && dq > 0) {
                        let t = dp / (dp - dq)
                        let mixed = Vertex(
                            position: p.0.position + (q.0.position - p.0.position) * t,
                            normal: normalize(p.0.normal + (q.0.normal - p.0.normal) * t),
                            uv: p.0.uv + (q.0.uv - p.0.uv) * t)
                        let crossing = (mixed, p.1 + (q.1 - p.1) * t)
                        kept.append(crossing)
                        off.append(crossing)
                    }
                }
                rest.addFan(off.map(\.0))
                polygon = kept
                if polygon.count < 3 { break }
            }
            piece.addFan(polygon.map(\.0))
        }
        self = rest
        return piece
    }

    private mutating func addFan(_ polygon: [Vertex]) {
        guard polygon.count >= 3 else { return }
        let base = vertices.count
        vertices += polygon
        for i in 1..<(polygon.count - 1) { addTriangle(base, base + i, base + i + 1) }
    }

    /// Plain mesh, moved `lift` metres out along its normals.
    func mesh(lift: Float = 0) -> SurfaceMesh {
        SurfaceMesh(
            positions: vertices.map { $0.position + $0.normal * lift }, normals: vertices.map(\.normal), indices: indices)
    }
}

/// Outline helpers. Outlines for cutting must be convex and counter-clockwise, which `hull` ensures.
enum Outline {
    static func hull(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
            var chain: [SIMD2<Float>] = []
            for p in points {
                while chain.count >= 2 {
                    let a = chain[chain.count - 2], b = chain[chain.count - 1]
                    if (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) > 1e-9 { break }
                    chain.removeLast()
                }
                chain.append(p)
            }
            return Array(chain.dropLast())
        }
        return half(sorted) + half(sorted.reversed())
    }

    /// Convex outline with rounded corners.
    static func rounded(_ points: [SIMD2<Float>], _ radius: Float, steps: Int = 4) -> [SIMD2<Float>] {
        let corners = hull(points)
        var result: [SIMD2<Float>] = []
        for i in corners.indices {
            let c = corners[i], p = corners[(i + corners.count - 1) % corners.count], n = corners[(i + 1) % corners.count]
            let r = min(radius, distance(c, p) * 0.45, distance(c, n) * 0.45)
            let start = c + normalize(p - c) * r, end = c + normalize(n - c) * r
            for step in 0...steps {
                let t = Float(step) / Float(steps)
                result.append(simd_mix(simd_mix(start, c, [t, t]), simd_mix(c, end, [t, t]), [t, t]))
            }
        }
        return hull(result)
    }

    static func contains(_ outline: [SIMD2<Float>], _ p: SIMD2<Float>) -> Bool {
        zip(outline, outline.dropFirst() + [outline[0]]).allSatisfy { a, b in
            (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) >= 0
        }
    }

    static func mirrored(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] { hull(points.map { [-$0.x, $0.y] }) }
}
