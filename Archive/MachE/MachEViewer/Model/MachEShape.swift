import Foundation
import simd

/// The Mach-E's body as mathematical surfaces, in metres.
///
/// The car faces +Z, up is +Y, and the driver's side (left-hand drive) is +X.
/// Overall size follows the real car: about 4.71 long, 1.88 wide, 1.62 tall, 2.98 wheelbase.
enum MachEShape {
    static let frontAxle: Float = 1.49
    static let rearAxle: Float = -1.49
    static let axleHeight: Float = 0.365
    static let archRadius: Float = 0.415
    static let sillHeight: Float = 0.235

    /// Centre of the charge port as (z, y) on the driver's front fender.
    static let chargePort = SIMD2<Float>(0.905, 0.80)

    // MARK: Profile curves

    /// Height of the body's top edge: hood, beltline, rear deck.
    static let beltline = Curve([
        (-2.35, 1.07), (-2.1, 1.10), (-1.6, 1.095), (-1.0, 1.05), (0, 1.01),
        (0.9, 1.01), (1.3, 0.995), (1.7, 0.96), (2.1, 0.90), (2.35, 0.845),
    ])
    /// How far forward the nose reaches at each height.
    private static let nose = Curve([
        (0.2, 2.20), (0.35, 2.29), (0.5, 2.335), (0.65, 2.355), (0.78, 2.335), (0.86, 2.30),
    ])
    /// How far back the tail reaches at each height.
    private static let tail = Curve([
        (0.2, -2.16), (0.35, -2.27), (0.5, -2.345), (0.62, -2.355), (0.72, -2.31), (0.95, -2.27), (1.06, -2.28),
    ])
    private static let widthByHeight = Curve([
        (0.2, 0.885), (0.32, 0.912), (0.5, 0.920), (0.72, 0.934), (0.85, 0.925), (1.0, 0.895), (1.1, 0.87),
    ])
    private static let hoodCrown = Curve([(-2.3, 0.02), (-1, 0.03), (0.9, 0.055), (1.6, 0.06), (2.35, 0.035)])

    private static let roofline = Curve([
        (-2.10, 1.13), (-1.9, 1.29), (-1.6, 1.42), (-1.1, 1.535), (-0.5, 1.580), (-0.1, 1.562),
        (0.2, 1.490), (0.6, 1.280), (1.05, 0.99),
    ])
    private static let cabinWidth = Curve([(-2.10, 0.70), (-1.8, 0.755), (-1.0, 0.81), (0, 0.825), (0.6, 0.81), (1.05, 0.765)])
    private static let cabinBow = Curve([(-2.10, -0.13), (-1.5, -0.05), (-0.5, 0), (0.2, 0.06), (1.05, 0.17)])

    // MARK: Lower body

    private static let frontCorner = (start: Float(1.2), exponent: Float(4.0))
    private static let rearCorner = (start: Float(-1.2), exponent: Float(4.4))
    private static let shoulder: Float = 0.085

    /// How far the shoulder has rounded inward at `y`, for a body whose top edge is at `top`.
    private static func shoulderInset(_ y: Float, top: Float) -> Float {
        let k = simd_clamp((shoulder - (top - y)) / shoulder, 0, 1)
        return shoulder * (1 - (1 - k * k).squareRoot())
    }

    private static func width(_ z: Float, _ y: Float, top: Float) -> Float {
        func bump(_ value: Float, _ centre: Float, _ spread: Float) -> Float {
            exp(-pow((value - centre) / spread, 2))
        }
        var width = widthByHeight(y)
        width += 0.020 * bump(z, rearAxle, 0.42) * bump(y, 0.84, 0.16)    // rear haunch
        width += 0.012 * bump(z, frontAxle, 0.40) * bump(y, 0.82, 0.14)   // front fender
        width -= 0.026 * bump(z, -0.1, 0.75) * bump(y, 0.50, 0.12)        // scooped lower doors
        return width - shoulderInset(y, top: top)
    }

    private static func noseZ(_ y: Float, top: Float) -> Float { nose(y) - shoulderInset(y, top: top) }
    private static func tailZ(_ y: Float, top: Float) -> Float { tail(y) + shoulderInset(y, top: top) * 0.5 }

    /// The driver's side: distance from the centreline at a given position along the car.
    private static func sideX(_ z: Float, _ y: Float) -> Float {
        let top = beltline(z)
        var narrowing: Float = 1
        if z > frontCorner.start {
            let t = (z - frontCorner.start) / (noseZ(y, top: top) - frontCorner.start)
            narrowing = pow(max(0, 1 - pow(t, frontCorner.exponent)), 1 / frontCorner.exponent)
        } else if z < rearCorner.start {
            let t = (z - rearCorner.start) / (tailZ(y, top: top) - rearCorner.start)
            narrowing = pow(max(0, 1 - pow(t, rearCorner.exponent)), 1 / rearCorner.exponent)
        }
        return width(z, y, top: top) * narrowing
    }

    /// Side of the body, addressed by (z, y). `side` is +1 for driver, -1 for passenger.
    static func side(_ side: Float) -> Surface {
        { z, y in [sideX(z, y) * side, y, z] }
    }

    /// Nose, addressed by (a, y) where `a` runs from -1 to 1 across the car.
    static func front(_ a: Float, _ y: Float) -> SIMD3<Float> {
        end(a, y, start: frontCorner.start, exponent: frontCorner.exponent, reach: noseZ)
    }

    /// Tail, addressed like `front`.
    static func rear(_ a: Float, _ y: Float) -> SIMD3<Float> {
        end(a, y, start: rearCorner.start, exponent: rearCorner.exponent, reach: tailZ)
    }

    private static func end(
        _ a: Float, _ y: Float, start: Float, exponent n: Float, reach: (Float, Float) -> Float
    ) -> SIMD3<Float> {
        let along = pow(max(0, 1 - pow(abs(a), n)), 1 / n)
        let top = endTop(along, start: start, reach: reach)
        let z = start + along * (reach(y, top) - start)
        return [a * width(z, y, top: top), y, z]
    }

    /// Height of the top edge partway round a corner. The edge's height depends on how far out it
    /// reaches and vice versa, so settle the two against each other.
    private static func endTop(_ along: Float, start: Float, reach: (Float, Float) -> Float) -> Float {
        var top = beltline(start)
        for _ in 0..<5 { top = beltline(start + along * (reach(top, top) - start)) }
        return top
    }

    private static let noseTip = front(0, endTop(1, start: frontCorner.start, reach: noseZ)).z
    private static let tailTip = rear(0, endTop(1, start: rearCorner.start, reach: tailZ)).z

    /// Hood and deck, addressed by (x, z).
    static func hood(_ x: Float, _ z: Float) -> SIMD3<Float> {
        [x, topHeight(x, z, edge: sideX(z, beltline(z)), top: beltline(z)), z]
    }

    private static func topHeight(_ x: Float, _ z: Float, edge: Float, top: Float) -> Float {
        let u = min(1, abs(x) / max(edge, 0.001))
        // Flatten the crown toward the nose and tail so the hood runs out smoothly.
        let start = z > 0 ? frontCorner.start : rearCorner.start
        let tip = z > 0 ? noseTip : tailTip
        let t = simd_clamp((z - start) / (tip - start), 0, 1)
        return top + hoodCrown(z) * (1 - t * t) * (1 - pow(u, 2.2))
    }

    /// How many slices the body's outline is cut into: side, rounded shoulder, and across the top.
    typealias Detail = (side: Int, shoulder: Int, top: Int)

    /// Painted lower body with open wheel arches.
    static func bodyMesh(detail: Detail = (18, 8, 24)) -> SurfaceMesh {
        // Stations between the corners: (z, height of the lower edge).
        let limit: Float = 1.95
        var stations: [SIMD2<Float>] = []
        func addRun(from a: Float, to b: Float, count: Int) {
            for i in 0...count { stations.append([mix(a, b, Float(i) / Float(count)), sillHeight]) }
        }
        func addArch(at axle: Float) {
            for i in 0...28 {
                let angle = Float(i) / 28 * .pi
                stations.append([axle + cos(angle) * archRadius, axleHeight + sin(angle) * archRadius])
            }
        }
        addRun(from: limit, to: frontAxle + archRadius + 0.001, count: 1)
        addArch(at: frontAxle)
        addRun(from: frontAxle - archRadius - 0.001, to: rearAxle + archRadius + 0.001, count: 40)
        addArch(at: rearAxle)
        addRun(from: rearAxle - archRadius - 0.001, to: -limit, count: 1)

        var grid: [[SIMD3<Float>]] = []
        let cornerSteps = 30

        // From the centre of the nose, round the corner to the first station.
        func addCorner(
            start: Float, exponent n: Float, reach: (Float, Float) -> Float, surface: Surface, reversed: Bool
        ) {
            let joinZ = start > 0 ? limit : -limit
            let joinTop = beltline(joinZ)
            /// Position across the car a fraction `t` of the way to the first station, at height `y`
            /// on that station, so the surfaces join exactly.
            func across(_ t: Float, _ y: Float) -> Float {
                let joinA = sideX(joinZ, y) / width(joinZ, y, top: joinTop)
                return pow(sin(t * asin(pow(joinA, n / 2))), 2 / n)
            }
            for i in 0..<cornerSteps {
                let step = reversed ? cornerSteps - 1 - i : i
                let t = Float(step) / Float(cornerSteps)
                let topAlong = pow(max(0, 1 - pow(across(t, joinTop), n)), 1 / n)
                let top = endTop(topAlong, start: start, reach: reach)
                grid.append(section(detail) { v in
                    surface(across(t, v(sillHeight, joinTop)), v(sillHeight, top))
                })
            }
        }
        addCorner(start: frontCorner.start, exponent: frontCorner.exponent, reach: noseZ, surface: front, reversed: false)
        for station in stations {
            grid.append(section(detail) { v in
                let y = v(station.y, beltline(station.x))
                return [sideX(station.x, y), y, station.x]
            })
        }
        addCorner(start: rearCorner.start, exponent: rearCorner.exponent, reach: tailZ, surface: rear, reversed: true)

        // The arches skew the grid, so between the corners take normals from the surfaces themselves.
        return SurfaceMesh.smoothGrid(grid).refiningNormals { p in
            guard abs(p.z) <= limit + 0.01 else { return nil }
            let top = beltline(p.z)
            if p.y < top - 0.006 { return SurfaceMesh.surfaceNormal(side(p.x < 0 ? -1 : 1), p.z, p.y) }
            if abs(p.x) < sideX(p.z, top) - 0.01 { return SurfaceMesh.surfaceNormal(hood, p.x, p.z) }
            return nil
        }
    }

    /// One slice through the body: up the driver's side, over the top, down the passenger's side.
    /// `point` is given a function that picks a height between a lower and an upper edge.
    private static func section(
        _ detail: Detail, _ point: ((Float, Float) -> Float) -> SIMD3<Float>
    ) -> [SIMD3<Float>] {
        var half: [SIMD3<Float>] = []
        let (flatRows, roundRows, topRows) = detail
        for i in 0..<flatRows {
            let t = Float(i) / Float(flatRows)
            half.append(point { low, top in mix(low, top - shoulder, t) })
        }
        for i in 0...roundRows {
            let t = Float(i) / Float(roundRows)
            half.append(point { _, top in top - shoulder * (1 - sin(t * .pi / 2)) })
        }
        let edge = half[half.count - 1]
        let across = (1..<topRows).map { i -> SIMD3<Float> in
            let x = edge.x * (1 - 2 * Float(i) / Float(topRows))
            return [x, topHeight(x, edge.z, edge: edge.x, top: edge.y), edge.z]
        }
        return half + across + half.reversed().map { $0 * [-1, 1, 1] }
    }

    // MARK: Cabin

    /// Cabin, addressed by (z, q). `q` runs from 0 at the driver's beltline, to 1 at the top of the
    /// side glass, 2 at the roof edge, 3 on the centreline, and on to 6 at the passenger's beltline.
    static func cabin(_ z: Float, _ q: Float) -> SIMD3<Float> {
        let side: Float = q <= 3 ? 1 : -1
        let q = q <= 3 ? q : 6 - q
        let base = beltline(z) - 0.03
        let height = max(roofline(z) - base, 0.004)
        let corner = min(0.10, height * 0.45)
        func wall(_ h: Float) -> Float { cabinWidth(z) - 0.36 * h - 0.16 * h * h }

        let glassTop = SIMD2(wall(height - corner), height - corner)
        let bend = SIMD2(wall(height), height)
        let roofEdge = SIMD2(bend.x - corner * 1.1, height)
        var p: SIMD2<Float>
        if q <= 1 {
            let h = max(q, -0.1) * (height - corner)
            p = [wall(h), h]
        } else if q <= 2 {
            let t = q - 1
            p = simd_mix(simd_mix(glassTop, bend, .init(repeating: t)), simd_mix(bend, roofEdge, .init(repeating: t)), .init(repeating: t))
        } else {
            let u = 3 - q
            p = [roofEdge.x * u, height + 0.045 * min(1, height / 0.45) * (1 - u * u)]
        }
        let across = p.x / cabinWidth(z)
        return [p.x * side, base + p.y, z + cabinBow(z) * (1 - across * across)]
    }

    static func cabinMesh() -> SurfaceMesh {
        .patch(cabin, u: -2.10...1.05, v: 0...6, steps: (90, 72), lift: 0)
    }
}
