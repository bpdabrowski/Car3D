import CoreGraphics
import RealityKit
import UIKit

/// The cord from the charger to the plug. It bends to follow the plug, and carries pulses of neon
/// light toward the car while electricity flows.
@MainActor
final class ChargingCord {
    let entity = Entity()

    private let outlet: SIMD3<Float>
    private let loop: [SIMD3<Float>]
    private let tube: DynamicMesh, light: DynamicMesh
    private let lightEntity: ModelEntity
    /// The light the cord casts on the ground.
    private let pool: ModelEntity
    private var tail = SIMD3<Float>.zero
    private var points: [SIMD3<Float>] = []
    private var length: Float = 0
    /// How far the pulses have moved, in pulses.
    private var phase: Float = 0

    private static let radius: Float = 0.015
    private static let steps = 120, sides = 12
    /// Metres between pulses, and metres they move per second.
    private static let spacing: Float = 0.62, speed: Float = 0.85

    /// `outlet` is where the cord leaves the charger. `loop` are the points that pull it into a loop
    /// while the plug is in its holder.
    init(outlet: SIMD3<Float>, loop: [SIMD3<Float>]) throws {
        self.outlet = outlet
        self.loop = loop
        tube = try DynamicMesh(rows: Self.steps + 1, columns: Self.sides + 1)
        light = try DynamicMesh(rows: Self.steps + 1, columns: 2)

        var rubber = PhysicallyBasedMaterial()
        rubber.baseColor = .init(tint: UIColor(white: 0.03, alpha: 1))
        rubber.roughness = 0.5
        rubber.faceCulling = .none
        lightEntity = ModelEntity(mesh: try light.resource(), materials: [try Self.lightMaterial()])
        pool = ModelEntity(
            mesh: .generatePlane(width: 1.7, depth: 2.7),
            materials: [try UnlitMaterial.glow(Self.poolImage(), strength: 0.13, overEverything: false)])
        entity.name = "Cord"
        entity.addChild(ModelEntity(mesh: try tube.resource(), materials: [rubber]))
        entity.addChild(pool)
        entity.addChild(lightEntity)
    }

    /// `tail` is the back of the plug, and `direction` the way the cord leaves it. `carried` runs from
    /// 0 with the plug in its holder to 1 with it at the car. `camera` is in the coordinates of the
    /// cord. Returns how brightly a pulse is arriving at the plug.
    func update(
        tail: SIMD3<Float>, direction: SIMD3<Float>, carried: Float, flow: Float, elapsed: Float, camera: SIMD3<Float>
    ) -> Float {
        if points.isEmpty || distance(tail, self.tail) > 0.0002 {
            self.tail = tail
            layCord(direction: direction, carried: carried)
        }
        for part in [lightEntity, pool] {
            part.isEnabled = flow > 0.01
            let visible = part == pool ? groundLight(at: pool.position, from: camera) : 1
            part.components.set(OpacityComponent(opacity: flow * visible))
        }
        guard flow > 0.01 else { return 0 }
        phase = (phase + elapsed * Self.speed / Self.spacing).truncatingRemainder(dividingBy: 1)
        drawLight(camera: camera)
        return Float(Self.pulse(at: Double(length / Self.spacing - phase)))
    }

    // MARK: Shape

    private func layCord(direction: SIMD3<Float>, carried: Float) {
        // In its holder, the plug hangs from the end of a loop. At the car, the cord drops from the
        // charger, rests on the ground beside the car, and rises to the plug. The curve would dip
        // below the ground, where it is flattened out instead.
        let hanging = [outlet] + loop + [tail + direction * 0.25 + [0, -0.35, 0], tail]
        let lying = [
            outlet, outlet + [0, -0.12, -0.22], [outlet.x + 0.1, -0.75, outlet.z - 0.45],
            [tail.x + 1.0, -0.95, tail.z + 0.15], tail + direction * 0.55 + [0, -0.1, 0], tail,
        ]
        let fine = (0...400).map { step -> SIMD3<Float> in
            let t = Float(step) / 400
            var p = simd_mix(bezier(hanging, at: t), bezier(lying, at: t), .init(repeating: carried))
            let above = p.y - Self.radius
            p.y = Self.radius + (above + (above * above + 0.012).squareRoot()) / 2
            return p
        }
        var travelled: [Float] = [0]
        for (a, b) in zip(fine, fine.dropFirst()) { travelled.append(travelled.last! + distance(a, b)) }
        length = travelled.last!
        var i = 0
        points = (0...Self.steps).map { step in
            let goal = length * Float(step) / Float(Self.steps)
            while i < fine.count - 2, travelled[i + 1] < goal { i += 1 }
            return fine[i] + (fine[i + 1] - fine[i]) * ((goal - travelled[i]) / max(travelled[i + 1] - travelled[i], 1e-6))
        }

        let resting = points.filter { $0.y < 0.2 }
        if !resting.isEmpty { pool.position = resting.reduce(.zero, +) / Float(resting.count) }
        pool.position.y = 0.005

        var side = normalize(cross(tangent(0), [0, 0, 1]))
        tube.write { vertices in
            for row in points.indices {
                let along = tangent(row)
                side = normalize(side - along * dot(side, along))
                let up = cross(along, side)
                for column in 0...Self.sides {
                    let angle = Float(column) / Float(Self.sides) * 2 * .pi
                    let normal = side * cos(angle) + up * sin(angle)
                    vertices[row * (Self.sides + 1) + column] = .init(
                        position: points[row] + normal * Self.radius, normal: normal, uv: .zero)
                }
            }
        }
    }

    private func tangent(_ i: Int) -> SIMD3<Float> {
        normalize(points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)])
    }

    // MARK: Light

    /// Lays a strip along the cord that faces the camera.
    private func drawLight(camera: SIMD3<Float>) {
        light.write { vertices in
            for row in points.indices {
                let along = tangent(row)
                let side = normalize(cross(along, camera - points[row]))
                // On the side of the cord toward the camera, so that the cord itself seems to shine.
                let centre = points[row] + cross(side, along) * (Self.radius + 0.006)
                let u = length * Float(row) / Float(Self.steps) / Self.spacing - phase
                vertices[row * 2] = .init(position: centre - side * 0.13, normal: [0, 1, 0], uv: [u, 0])
                vertices[row * 2 + 1] = .init(position: centre + side * 0.13, normal: [0, 1, 0], uv: [u, 1])
            }
        }
    }

    /// Brightness along the cord, for a position in pulses: a sharp head with a long fading tail.
    nonisolated private static func pulse(at position: Double) -> Double {
        let t = position - position.rounded(.down)
        return t < 0.8 ? exp((t - 0.8) / 0.2) : exp(-pow((t - 0.8) / 0.05, 2))
    }

    /// Paints one pulse, from left to right, with a bright core along the middle of the cord and a
    /// haze round it.
    private static func lightMaterial() throws -> UnlitMaterial {
        let neon = ChargingStation.neon, hot = SIMD3<Double>(0.98, 1, 0.8)
        func core(_ d: Double) -> Double { exp(-pow(d / 0.15, 2)) }
        let color = try image { along, d in neon + (hot - neon) * 0.8 * core(d) * pulse(at: along) }
        let opacity = try image { along, d in
            let haze = exp(-d / 0.24) * pow(1 - d, 2) * (0.14 + 0.7 * pulse(at: along))
            // The noise hides the steps between the faintest shades, which show on black.
            let noise = d < 0.98 ? Double.random(in: -0.5...0.5) / 255 : 0
            return SIMD3(repeating: min(1, core(d) * (0.62 + 0.38 * pulse(at: along)) + haze + noise))
        }
        return try .glow(color, opacity: opacity, strength: 1, overEverything: false)
    }

    /// The closure takes the position along the pulse and the distance from the middle of the cord,
    /// both from 0 to 1.
    private static func image(_ color: (Double, Double) -> SIMD3<Double>) throws -> CGImage {
        let width = 256, height = 128
        return try Studio.draw(width: width, height: height) { context in
            for x in 0..<width {
                for y in 0..<height {
                    let distance = abs((Double(y) + 0.5) / Double(height) * 2 - 1)
                    let c = color((Double(x) + 0.5) / Double(width), distance)
                    context.setFillColor(red: c.x, green: c.y, blue: c.z, alpha: 1)
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }

    private static func poolImage() throws -> CGImage {
        let glow = CGGradient.glow(ChargingStation.neon) { exp(-pow($0 / 0.45, 2)) }
        return try Studio.draw(width: 256, height: 256) { context in
            let centre = CGPoint(x: 128, y: 128)
            context.drawRadialGradient(glow, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 128, options: [])
        }
    }
}

/// The point at `t`, from 0 to 1, on the curve that starts at the first point, ends at the last, and
/// is pulled toward the ones between.
func bezier(_ points: [SIMD3<Float>], at t: Float) -> SIMD3<Float> {
    var p = points
    while p.count > 1 { p = zip(p, p.dropFirst()).map { $0 + ($1 - $0) * t } }
    return p[0]
}

/// A grid of vertices that can be moved every frame.
@MainActor
private struct DynamicMesh {
    struct Vertex {
        var position: SIMD3<Float>
        var normal: SIMD3<Float>
        var uv: SIMD2<Float>
    }

    private let mesh: LowLevelMesh
    private let vertexCount: Int

    init(rows: Int, columns: Int) throws {
        vertexCount = rows * columns
        let indices: [UInt32] = (0..<(rows - 1)).flatMap { r in
            (0..<(columns - 1)).flatMap { c -> [UInt32] in
                let i = UInt32(r * columns + c), below = i + UInt32(columns)
                return [i, i + 1, below, i + 1, below + 1, below]
            }
        }
        mesh = try LowLevelMesh(descriptor: .init(
            vertexCapacity: vertexCount,
            vertexAttributes: [
                .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position)!),
                .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal)!),
                .init(semantic: .uv0, format: .float2, offset: MemoryLayout<Vertex>.offset(of: \.uv)!),
            ],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)],
            indexCapacity: indices.count, indexType: .uint32))
        mesh.withUnsafeMutableIndices { _ = $0.bindMemory(to: UInt32.self).update(fromContentsOf: indices) }
        // Generous bounds, so that they hold wherever the cord goes.
        let bounds = BoundingBox(min: [-1, -1, -1], max: [4, 3, 5])
        mesh.parts.replaceAll([.init(indexCount: indices.count, topology: .triangle, bounds: bounds)])
    }

    func resource() throws -> MeshResource { try MeshResource(from: mesh) }

    /// The closure must fill in every vertex.
    func write(_ body: (UnsafeMutableBufferPointer<Vertex>) -> Void) {
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { body($0.bindMemory(to: Vertex.self)) }
    }
}
