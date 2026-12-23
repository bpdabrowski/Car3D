import Foundation
import simd

/// Simple solids and swept shapes.
enum Solids {
    static func grid(
        rows: Int, columns: Int, _ vertex: (Int, Int) -> (SIMD3<Float>, SIMD3<Float>)
    ) -> SurfaceMesh {
        Skin(grid: (0..<rows).map { i in
            (0..<columns).map { j in
                let (p, n) = vertex(i, j)
                return Skin.Vertex(position: p, normal: n, uv: .zero)
            }
        }).mesh()
    }

    /// Skins a series of cross-sections. Each face between neighbouring profile points gets a hard
    /// edge; faces point away from `inside`, a point within the solid at each section.
    static func loft(_ sections: [[SIMD3<Float>]], inside: (Int) -> SIMD3<Float>) -> SurfaceMesh {
        var mesh = SurfaceMesh()
        let last = sections.count - 1
        for j in 0..<(sections[0].count - 1) {
            mesh.append(grid(rows: sections.count, columns: 2) { i, k in
                let along = sections[min(i + 1, last)][j] - sections[max(i - 1, 0)][j]
                let across = sections[i][j + 1] - sections[i][j]
                var normal = cross(along, across)
                normal = length_squared(normal) > 1e-14 ? normalize(normal) : [0, 1, 0]
                let middle = (sections[i][j] + sections[i][j + 1]) / 2
                if dot(normal, middle - inside(i)) < 0 { normal = -normal }
                return (sections[i][j + k], normal)
            })
        }
        return mesh
    }

    static func box(x: Float, y: ClosedRange<Float>, z: ClosedRange<Float>) -> SurfaceMesh {
        .hexahedron([z.lowerBound, z.upperBound].flatMap { z in
            [[-x, y.lowerBound, z], [x, y.lowerBound, z], [x, y.upperBound, z], [-x, y.upperBound, z]] as [SIMD3<Float>]
        })
    }

    static func roundedBox(_ size: SIMD3<Float>, radius: Float, steps: Int = 3) -> SurfaceMesh {
        let half = size / 2
        let r = min(radius, half.min() * 0.98)
        let core = half - SIMD3(repeating: r)
        // Sample each face at its rounded edges and nowhere else.
        let bend: [Float] = (0...steps).map { tan(Float($0) / Float(steps) * .pi / 4) }
        let samples = bend.reversed().map { (Float(-1), -$0) } + bend.map { (Float(1), $0) }
        var mesh = SurfaceMesh()
        for axis in 0..<3 {
            for sign in [Float(1), -1] {
                let u = (axis + 1) % 3, v = (axis + 2) % 3
                mesh.append(grid(rows: samples.count, columns: samples.count) { i, j in
                    var direction = SIMD3<Float>.zero, corner = SIMD3<Float>.zero
                    direction[axis] = sign
                    direction[u] = samples[i].1
                    direction[v] = samples[j].1
                    corner[axis] = sign * core[axis]
                    corner[u] = samples[i].0 * core[u]
                    corner[v] = samples[j].0 * core[v]
                    let normal = normalize(direction)
                    return (corner + normal * r, normal)
                })
            }
        }
        return mesh
    }

    /// Ring in the XY plane.
    static func torus(radius: Float, thickness: Float, segments: Int = 48) -> SurfaceMesh {
        grid(rows: segments + 1, columns: 11) { i, j in
            let a = Float(i) / Float(segments) * 2 * .pi, b = Float(j) / 10 * 2 * .pi
            let out = SIMD3<Float>(cos(a), sin(a), 0)
            let normal = out * cos(b) + [0, 0, sin(b)]
            return (out * radius + normal * thickness, normal)
        }
    }

    /// Tapered bar between two points, `width` across and `depth` deep, wider at the back.
    static func bar(
        from a: SIMD3<Float>, to b: SIMD3<Float>, width: (Float, Float), depth: Float, face: SIMD3<Float>
    ) -> SurfaceMesh {
        let across = normalize(cross(b - a, face))
        func end(_ p: SIMD3<Float>, _ width: Float) -> [SIMD3<Float>] {
            let w = across * width / 2, back = face * depth
            return [p - w * 1.25 - back, p + w * 1.25 - back, p + w * 0.8, p - w * 0.8]
        }
        return .hexahedron(end(a, width.0) + end(b, width.1))
    }
}

extension SurfaceMesh {
    func moved(to offset: SIMD3<Float>) -> SurfaceMesh { translated(by: offset) }

    func turned(by rotation: simd_quatf) -> SurfaceMesh {
        SurfaceMesh(positions: positions.map(rotation.act), normals: normals.map(rotation.act), indices: indices)
    }

    /// Leans the top toward the front of the car, in radians.
    func tilted(_ angle: Float) -> SurfaceMesh { turned(by: simd_quatf(angle: angle, axis: [1, 0, 0])) }

    func joined(with other: SurfaceMesh) -> SurfaceMesh {
        var copy = self
        copy.append(other)
        return copy
    }
}
