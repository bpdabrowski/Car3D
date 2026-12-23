import Foundation
import simd

/// The Mach-E's outer skin, measured from photos of a 2026 Premium with the Sport Appearance
/// Package. Metres; the car faces +Z, up is +Y, and the driver's side is +X.
///
/// The skin has two parts that meet along the roof rails and hood edges:
/// - `side(s, y)`: the car's perimeter. `s` runs from 0 at the centre of the nose, round the
///   corner to 1, down the side, and round the rear corner to `perimeter` at the centre of the
///   tail. Positive is the driver's side, negative the passenger's.
/// - `top(u, z)`: hood, windshield, roof and rear window. `u` runs from -1 to 1 between the edges.
enum BodyShape {
    static let frontAxle: Float = 1.492
    static let rearAxle: Float = -1.492
    static let axleHeight: Float = 0.365
    static let archRadius: Float = 0.42

    /// Where the sides end and the rounded corners begin.
    static let cornerStart: Float = 1.93
    private static let metresPerUnit: Float = 0.65
    static let perimeter: Float = 2 + 2 * cornerStart / metresPerUnit
    private static let noseRoundness: Float = 2.5
    private static let tailRoundness: Float = 2.7

    // MARK: Profiles

    /// Height of the top edge of the sides: hood edge, windshield pillar, roof rail, tail.
    static let edgeHeight = Curve([
        (-2.31, 1.105), (-2.2, 1.138), (-2.05, 1.210), (-1.85, 1.316), (-1.65, 1.403), (-1.4, 1.467),
        (-1.0, 1.518), (-0.6, 1.541), (-0.3, 1.540), (0, 1.510), (0.2, 1.460), (0.4, 1.360), (0.6, 1.236),
        (0.76, 1.128), (0.84, 1.082), (0.95, 1.066), (1.1, 1.055), (1.4, 1.033), (1.68, 0.995), (1.976, 0.942),
        (2.15, 0.888), (2.32, 0.825),
    ])
    private static let crown = Curve([
        (-2.31, 0.012), (-2.05, 0.035), (-1.5, 0.050), (-0.5, 0.062), (0.2, 0.052), (0.8, 0.028), (1.1, 0.027),
        (1.7, 0.036), (2.1, 0.030), (2.32, 0.014),
    ])
    /// How far forward the centre of the windshield and cowl sit compared with their ends.
    private static let bow = Curve([(-0.25, 0), (0.2, 0.07), (0.84, 0.19), (1.3, 0.085), (1.7, 0)])
    private static let shoulderRadius = Curve([
        (-2.31, 0.022), (-2.1, 0.05), (-1.7, 0.075), (0.3, 0.070), (0.75, 0.055), (0.95, 0.075), (1.5, 0.10),
        (1.95, 0.085), (2.32, 0.035),
    ])
    private static let noseReach = Curve([
        (0.24, 2.262), (0.30, 2.285), (0.42, 2.300), (0.50, 2.325), (0.60, 2.330), (0.70, 2.325), (0.78, 2.312), (0.85, 2.290),
    ])
    private static let tailReach = Curve([
        (0.24, 2.17), (0.31, 2.26), (0.38, 2.335), (0.44, 2.345), (0.50, 2.312), (0.62, 2.285), (0.70, 2.298),
        (0.82, 2.312), (0.93, 2.338), (1.04, 2.335), (1.075, 2.318), (1.105, 2.335),
    ])
    private static let widthByHeight = Curve([
        (0.24, 0.888), (0.34, 0.912), (0.46, 0.926), (0.62, 0.936), (0.78, 0.941), (0.90, 0.937), (1.0, 0.922), (1.08, 0.900),
    ])

    static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = simd_clamp((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    }

    private static func bump(_ x: Float, _ centre: Float, _ spread: Float) -> Float {
        exp(-pow((x - centre) / spread, 2))
    }

    // MARK: Sides

    private static func shoulderInset(_ z: Float, _ y: Float, top: Float) -> Float {
        let r = shoulderRadius(z)
        let k = simd_clamp((r - (top - y)) / r, 0, 1)
        let wide = 1.15 + 0.85 * smooth(0.95, 0.5, z) * smooth(-2.0, -1.6, z)
        return r * wide * (1 - (1 - k * k).squareRoot())
    }

    private static func width(_ z: Float, _ y: Float, top: Float) -> Float {
        var x = widthByHeight(y)
        // Above the beltline the glass leans in, more so toward the tail.
        let h: Float = max(0, y - 1.08)
        let lean: Float = 0.36 * h + 0.30 * h * h
        let tailLean: Float = 0.11 * smooth(-0.5, -1.9, z) * smooth(0, 0.30, h)
        x -= lean + tailLean

        // Muscular rear haunch and front fender.
        let haunch: Float = 0.018 * bump(z, -1.50, 0.45) * bump(y, 0.92, 0.13)
        let fender: Float = 0.008 * bump(z, 1.45, 0.42) * bump(y, 0.90, 0.13)
        x += haunch + fender
        // Scallop where the shoulder line fades into the rear door.
        let fade: Float = smooth(-1.42, -1.05, z) * smooth(-0.05, -0.55, z)
        x -= 0.020 * fade * bump(y, 1.045, 0.045)
        // Scooped lower doors: easing in from above, then a crisp turn back out to the sill.
        let along: Float = smooth(-1.05, -0.35, z) * smooth(0.98, 0.45, z)
        let lower: Float = 0.40 + 0.05 * smooth(0.6, -1.0, z)
        let easeIn: Float = smooth(0.70, lower + 0.05, y)
        let turnOut: Float = smooth(lower - 0.045, lower + 0.03, y)
        x -= 0.050 * along * easeIn * turnOut
        x -= 0.016 * smooth(1.3, 1.93, z)
        return x - shoulderInset(z, y, top: top)
    }

    private struct Corner {
        let front: Bool
        var roundness: Float { front ? noseRoundness : tailRoundness }
        func half(_ y: Float, top: Float) -> SIMD2<Float> {
            let start = front ? cornerStart : -cornerStart
            let reach = front ? noseReach(y) : tailReach(y)
            return [width(start, y, top: top), reach - cornerStart - 0.5 * shoulderInset(front ? 2.2 : -2.2, y, top: top)]
        }
        /// Point on the corner at an angle from straight ahead: (across, along).
        func point(_ angle: Float, _ y: Float, top: Float) -> SIMD2<Float> {
            let half = half(y, top: top), n = roundness
            let c = max(0, cos(angle)), s = sin(angle)
            let r = pow(pow(s / half.x, n) + pow(c / half.y, n), -1 / n)
            return [r * s, r * c]
        }
        func across(along: Float, _ y: Float, top: Float) -> Float {
            let half = half(y, top: top), n = roundness
            return half.x * pow(max(0, 1 - pow(simd_clamp(along / half.y, 0, 1), n)), 1 / n)
        }
    }

    private static func cornerTop(_ corner: Corner, _ angle: Float) -> Float {
        let sign: Float = corner.front ? 1 : -1
        var top = edgeHeight(sign * cornerStart)
        for _ in 0..<7 { top = edgeHeight(sign * (cornerStart + corner.point(angle, top, top: top).y)) }
        return top
    }

    /// Height of the top edge at a point round the perimeter.
    static func top(at s: Float) -> Float {
        let a = abs(s)
        if a < 1 { return cornerTop(Corner(front: true), a * .pi / 2) }
        if a > perimeter - 1 { return cornerTop(Corner(front: false), (perimeter - a) * .pi / 2) }
        return edgeHeight(cornerStart - (a - 1) * metresPerUnit)
    }

    static func side(_ s: Float, _ y: Float) -> SIMD3<Float> {
        let a = abs(s), sign: Float = s < 0 ? -1 : 1
        if a < 1 {
            let corner = Corner(front: true), angle = a * .pi / 2
            let p = corner.point(angle, y, top: cornerTop(corner, angle))
            return [p.x * sign, y, cornerStart + p.y]
        }
        if a > perimeter - 1 {
            let corner = Corner(front: false), angle = max(0, perimeter - a) * .pi / 2
            let p = corner.point(angle, y, top: cornerTop(corner, angle))
            return [p.x * sign, y, -cornerStart - p.y]
        }
        let z = cornerStart - (a - 1) * metresPerUnit
        return [width(z, y, top: edgeHeight(z)) * sign, y, z]
    }

    /// The tail, addressed like `side` but counting `r` from the centre of the tail.
    static func tail(_ r: Float, _ y: Float) -> SIMD3<Float> {
        side((r < 0 ? -1 : 1) * (perimeter - abs(r)), y)
    }

    static func tailCoordinate(_ uv: SIMD2<Float>) -> SIMD2<Float> {
        [(uv.x < 0 ? -1 : 1) * (perimeter - abs(uv.x)), uv.y]
    }

    // MARK: Addresses

    /// `s` for a point on the driver's side at `z`.
    static func s(z: Float, y: Float) -> Float {
        if abs(z) <= cornerStart { return 1 + (cornerStart - z) / metresPerUnit }
        let corner = Corner(front: z > 0), along = abs(z) - cornerStart
        let x = corner.across(along: along, y, top: edgeHeight(z))
        let turn = atan2(x, along) / (.pi / 2)
        return z > 0 ? turn : perimeter - turn
    }

    /// Distance round the corner from the nose (or tail) for a point `x` off the centreline.
    static func turn(x: Float, y: Float, front: Bool) -> Float {
        let corner = Corner(front: front), n = corner.roundness
        let half = corner.half(y, top: 1.1)
        let along = half.y * pow(max(0, 1 - pow(min(1, abs(x) / half.x), n)), 1 / n)
        return atan2(x, along) / (.pi / 2)
    }

    /// The nose and tail addressed by (distance from the centreline, height).
    static func noseFace(_ x: Float, _ y: Float) -> SIMD3<Float> { side(turn(x: x, y: y, front: true), y) }
    static func tailFace(_ x: Float, _ y: Float) -> SIMD3<Float> { tail(turn(x: x, y: y, front: false), y) }

    // MARK: Top

    static func edgeX(_ z: Float) -> Float {
        let y = edgeHeight(z)
        if abs(z) <= cornerStart { return width(z, y, top: y) }
        return Corner(front: z > 0).across(along: abs(z) - cornerStart, y, top: y)
    }

    static func top(_ u: Float, _ z: Float) -> SIMD3<Float> { top(u, z, edge: edgeX(z)) }

    static func top(_ u: Float, _ z: Float, edge: Float) -> SIMD3<Float> {
        let x = u * edge, a = min(1, abs(u))
        var y = edgeHeight(z)
        // Flatten out toward the very ends, where the surface closes to a point.
        let end = simd_clamp((abs(z) - 2.0) / 0.32, 0, 1)
        y += crown(z) * (1 - pow(a, 2.3)) * (1 - 0.6 * end * end)
        // Power dome: a raised centre section that narrows toward the grille.
        let ridge: Float = mix(0.46, 0.27, simd_clamp((z - 0.9) / 1.1, 0, 1))
        let dome: Float = smooth(ridge + 0.06, ridge - 0.05, abs(x))
        let hood: Float = smooth(0.86, 1.0, z) * smooth(2.12, 1.55, z)
        y += 0.020 * dome * hood
        return [x, y, z + bow(z) * (1 - u * u)]
    }

    // MARK: Meshes

    struct Detail {
        var corner = 24, doors = 52, arch = 30, side = 52, shoulder = 7, across = 40
    }

    /// The whole skin, before openings are cut. `uv` holds each point's address on its surface.
    static func skins(_ detail: Detail = Detail()) -> (side: Skin, top: Skin) {
        // Slices from nose to tail: position round the perimeter, and the height of the lower edge.
        var slices: [SIMD2<Float>] = []
        let sill: Float = 0.245
        for i in 0..<detail.corner { slices.append([Float(i) / Float(detail.corner), sill]) }
        func add(_ z: Float, _ low: Float) { slices.append([s(z: z, y: 0.5), low]) }
        func arch(_ axle: Float) {
            add(axle + archRadius + 0.0005, sill)
            for i in 0...detail.arch {
                let angle = Float(i) / Float(detail.arch) * .pi
                add(axle + cos(angle) * archRadius, axleHeight + sin(angle) * archRadius)
            }
            add(axle - archRadius - 0.0005, sill)
        }
        add(cornerStart, sill)
        arch(frontAxle)
        let from = frontAxle - archRadius, to = rearAxle + archRadius
        for i in 1..<detail.doors { add(mix(from, to, Float(i) / Float(detail.doors)), sill) }
        arch(rearAxle)
        add(-cornerStart, sill)
        for i in (0..<detail.corner).reversed() { slices.append([perimeter - Float(i) / Float(detail.corner), sill]) }

        var rowsLeft: [[Skin.Vertex]] = [], rowsRight: [[Skin.Vertex]] = [], rowsTop: [[Skin.Vertex]] = []
        for slice in slices {
            let s = slice.x, high = top(at: s)
            let z = side(s, high).z, radius = shoulderRadius(z)
            var heights = (0..<detail.side).map { mix(slice.y, high - radius, Float($0) / Float(detail.side)) }
            heights += (0...detail.shoulder).map { high - radius * (1 - sin(Float($0) / Float(detail.shoulder) * .pi / 2)) }
            func column(_ sign: Float) -> [Skin.Vertex] {
                heights.map { y in
                    let sample = min(y, high - 0.003)
                    return Skin.Vertex(
                        position: side(sign * s, y), normal: SurfaceMesh.surfaceNormal(sideNearEdge, sign * s, sample),
                        uv: [sign * s, y])
                }
            }
            rowsLeft.append(column(1))
            rowsRight.append(column(-1))
            let edge = abs(side(s, high).x)
            rowsTop.append((0...detail.across).map { i in
                let u = 1 - 2 * Float(i) / Float(detail.across)
                return Skin.Vertex(position: top(u, z, edge: edge), normal: topNormal(u, z), uv: [u, z])
            })
        }
        var sides = Skin(grid: rowsLeft)
        sides.append(Skin(grid: rowsRight))
        return (sides, Skin(grid: rowsTop))
    }

    /// `side`, but safe to sample just past the top edge when working out normals.
    private static func sideNearEdge(_ s: Float, _ y: Float) -> SIMD3<Float> { side(s, min(y, top(at: s) - 0.0004)) }

    private static func topNormal(_ u: Float, _ z: Float) -> SIMD3<Float> {
        let z = simd_clamp(z, -2.295, 2.295), u = simd_clamp(u, -0.985, 0.985)
        return SurfaceMesh.surfaceNormal(top, u, z)
    }
}
