import Foundation
import simd

/// The painted body and everything fixed to it. Openings are cut out of one continuous skin, and
/// the pieces that come out become the windows, lamp covers, grille and charge port door.
struct Exterior {
    private(set) var parts: [Part] = []

    private var sides: Skin
    private var top: Skin
    private var glossPanels = SurfaceMesh()
    private var satinPanels = SurfaceMesh()
    private var gaps = SurfaceMesh()
    private var trim = SurfaceMesh()

    init() {
        (sides, top) = BodyShape.skins()
        let windows = cutWindows()
        let chargePort = cutChargePort()
        let nose = buildNose()
        let tail = buildTail()
        let markers = buildSides()
        buildShutLines()

        var paint = sides.mesh()
        paint.append(top.mesh())
        let body = Part(name: "Body", children: [
            Part(name: "Paint", mesh: paint, material: Finish.paint),
            Part(name: "Lining", mesh: Self.lining(), material: Finish.dark),
            Part(name: "Underbody", mesh: Self.underbody(), material: Finish.dark),
            Part(name: "GlossTrim", mesh: glossPanels, material: Finish.gloss),
            Part(name: "SatinTrim", mesh: satinPanels, material: Finish.satin),
            Part(name: "PlasticTrim", mesh: trim, material: Finish.plastic),
            Part(name: "PanelGaps", mesh: gaps, material: Finish.dark),
        ])
        parts = [body, windows, nose, tail, markers, chargePort, Self.mirror("Mirror_Left", side: 1), Self.mirror("Mirror_Right", side: -1)]
    }

    // MARK: Addresses on the skin

    private static func at(z: Float, _ y: Float) -> SIMD2<Float> { [BodyShape.s(z: z, y: y), y] }
    private static func nose(x: Float, _ y: Float) -> SIMD2<Float> { [BodyShape.turn(x: x, y: y, front: true), y] }
    private static func tail(x: Float, _ y: Float) -> SIMD2<Float> { [BodyShape.turn(x: x, y: y, front: false), y] }
    private static func tail(z: Float, _ y: Float) -> SIMD2<Float> { [BodyShape.perimeter - BodyShape.s(z: z, y: y), y] }

    private static func onSide(_ sign: Float) -> Surface { { z, y in BodyShape.side(sign * BodyShape.s(z: z, y: y), y) } }

    private static func flipped(_ points: [SIMD2<Float>], _ sign: Float) -> [SIMD2<Float>] {
        sign > 0 ? points : Outline.mirrored(points)
    }

    /// Floor and walls of a pocket left where `piece` was cut out.
    private static func pocket(
        _ piece: Skin, _ outline: [SIMD2<Float>], on surface: @escaping Surface, depth: Float
    ) -> SurfaceMesh {
        var edge: [SIMD2<Float>] = []
        for (a, b) in zip(outline, outline.dropFirst() + [outline[0]]) {
            let count = max(1, Int((distance(a, b) / 0.06).rounded(.up)))
            edge += (0..<count).map { a + (b - a) * Float($0) / Float(count) }
        }
        edge.append(edge[0])
        let middle = outline.reduce(.zero, +) / Float(outline.count)
        let centre = surface(middle.x, middle.y)
        var mesh = piece.mesh(lift: -depth)
        mesh.append(Solids.grid(rows: 2, columns: edge.count) { row, i in
            let p = surface(edge[i].x, edge[i].y), n = SurfaceMesh.surfaceNormal(surface, edge[i].x, edge[i].y)
            var inward = centre - p
            inward -= n * dot(inward, n)
            return (p - n * (row == 0 ? 0 : depth), normalize(inward))
        })
        return mesh
    }

    // MARK: Glass

    /// Outer edge of the black window surround, as (z, y).
    private static let windowSurround: [SIMD2<Float>] = [
        [0.755, 1.090], [0.470, 1.272], [0.275, 1.392], [0.100, 1.446], [-0.275, 1.467], [-0.762, 1.448], [-1.163, 1.382],
        [-1.525, 1.280], [-1.330, 1.205], [-0.905, 1.140], [-0.275, 1.106],
    ]
    private static let panes: [(name: String, outline: [SIMD2<Float>], corner: Float)] = [
        ("FrontWindow", [[0.645, 1.128], [0.440, 1.250], [0.255, 1.362], [0.085, 1.416], [-0.200, 1.434], [-0.250, 1.128]], 0.035),
        ("BackWindow", [[-0.425, 1.436], [-0.755, 1.417], [-1.090, 1.365], [-1.215, 1.222], [-0.900, 1.168], [-0.425, 1.140]], 0.045),
        ("QuarterWindow", [[-1.220, 1.350], [-1.470, 1.278], [-1.330, 1.222]], 0.015),
    ]
    private static let windshield: [SIMD2<Float>] = [[-0.93, 0.835], [0.93, 0.835], [0.90, 0.235], [-0.90, 0.235]]
    private static let roof: [SIMD2<Float>] = [[-0.90, 0.215], [0.90, 0.215], [0.90, -1.36], [-0.90, -1.36]]
    private static let rearWindow: [SIMD2<Float>] = [[-0.80, -1.62], [0.80, -1.62], [0.86, -2.02], [0.70, -2.125], [-0.70, -2.125], [-0.86, -2.02]]

    private static func paneOutline(_ index: Int, _ sign: Float) -> [SIMD2<Float>] {
        flipped(Outline.rounded(panes[index].outline.map { at(z: $0.x, $0.y) }, panes[index].corner), sign)
    }

    private mutating func cutWindows() -> Part {
        var children: [Part] = []
        for sign in [Float(1), -1] {
            let outline = Self.flipped(Outline.rounded(Self.windowSurround.map { Self.at(z: $0.x, $0.y) }, 0.02), sign)
            var surround = sides.cut(outline)
            for index in Self.panes.indices {
                let pane = surround.cut(Self.paneOutline(index, sign))
                children.append(Part(
                    name: "\(Self.panes[index].name)_\(sign > 0 ? "Left" : "Right")", mesh: pane.mesh(lift: -0.004),
                    material: index == 0 ? Finish.tint : Finish.privacy))
            }
            glossPanels.append(surround.mesh())
            glossPanels.append(surround.mesh().backFace(inset: 0.010))
            // Bright-edged moulding round the glass, and the post between the doors.
            let side = Self.onSide(sign)
            satinPanels.append(.ribbon(side, path: Self.windowSurround + [Self.windowSurround[0]], width: 0.010, lift: 0.003))
        }

        var screen = top.cut(Outline.rounded(Self.windshield, 0.05))
        let clear = screen.cut(Outline.rounded([[-0.87, 0.80], [0.87, 0.80], [0.84, 0.275], [-0.84, 0.275]], 0.06))
        glossPanels.append(screen.mesh())
        glossPanels.append(screen.mesh().backFace(inset: 0.006))
        children.append(Part(name: "Windshield", mesh: clear.mesh(), material: Finish.tint))

        let panorama = top.cut(Outline.rounded(Self.roof, 0.04)).mesh()
        children.append(Part(name: "Roof", mesh: panorama, material: Finish.roofGlass))
        children.append(Part(name: "Headliner", mesh: panorama.backFace(inset: 0.012), material: Finish.plastic))

        var back = top.cut(Outline.rounded(Self.rearWindow, 0.08))
        let clearBack = back.cut(Outline.rounded([[-0.73, -1.66], [0.73, -1.66], [0.77, -2.00], [0.62, -2.085], [-0.62, -2.085], [-0.77, -2.00]], 0.08))
        glossPanels.append(back.mesh())
        glossPanels.append(back.mesh().backFace(inset: 0.006))
        children.append(Part(name: "RearWindow", mesh: clearBack.mesh(), material: Finish.privacy))

        // Wipers.
        func wiper(_ path: [SIMD2<Float>], width: Float) {
            for (a, b) in zip(path, path.dropFirst()) {
                let p = BodyShape.top(a.x, a.y), q = BodyShape.top(b.x, b.y)
                let n = SurfaceMesh.surfaceNormal(BodyShape.top, (a.x + b.x) / 2, (a.y + b.y) / 2)
                trim.append(Solids.bar(from: p + n * 0.022, to: q + n * 0.018, width: (width, width * 0.7), depth: 0.014, face: n))
            }
        }
        wiper([[0.72, 0.845], [0.25, 0.80], [-0.02, 0.785]], width: 0.016)
        wiper([[-0.05, 0.850], [-0.45, 0.805], [-0.72, 0.785]], width: 0.016)
        wiper([[0.0, -2.135], [-0.02, -2.105]], width: 0.055)
        wiper([[0.0, -2.105], [-0.48, -2.070]], width: 0.018)
        return Part(name: "Glass", children: children)
    }

    // MARK: Nose

    private static let headlamp: [SIMD2<Float>] = [
        nose(x: 0.490, 0.797), nose(x: 0.620, 0.838), nose(x: 0.790, 0.880), at(z: 1.930, 0.915), at(z: 1.745, 0.938),
        at(z: 1.735, 0.922), at(z: 1.840, 0.868), at(z: 1.960, 0.825), nose(x: 0.800, 0.775), nose(x: 0.640, 0.755), nose(x: 0.560, 0.760),
    ]
    /// Position in the headlamp: `f` from the outer tip to the grille, `g` from top to bottom.
    private static func inHeadlamp(_ f: Float, _ g: Float) -> SIMD2<Float> {
        let upper = Curve([(0, 0.926), (0.35, 0.902), (0.7, 0.860), (1, 0.808)])(f)
        let lower = Curve([(0, 0.866), (0.25, 0.815), (0.55, 0.776), (1, 0.764)])(f)
        return [mix(at(z: 1.80, 0.9).x, nose(x: 0.555, 0.79).x, f), mix(upper, lower, g)]
    }

    private mutating func buildNose() -> Part {
        let surface: Surface = BodyShape.side
        var glow = SurfaceMesh(), amber = SurfaceMesh(), covers = SurfaceMesh(), projectors = SurfaceMesh(), bars = SurfaceMesh()

        for sign in [Float(1), -1] {
            let outline = Self.flipped(Outline.rounded(Self.headlamp, 0.012), sign)
            let cover = sides.cut(outline)
            glossPanels.append(Self.pocket(cover, outline, on: surface, depth: 0.034))
            covers.append(cover.mesh())

            func shape(_ corners: [SIMD2<Float>], lift: Float, radius: Float = 0.003) -> SurfaceMesh {
                .decal(surface, outline: corners.map { Self.inHeadlamp($0.x, $0.y) * [sign, 1] }, cornerRadius: radius, lift: lift, rings: 2)
            }
            // Three running-light strips along the top edge, each with a bar slanting down from it.
            for (start, end) in [(Float(0.10), Float(0.37)), (0.42, 0.67), (0.72, 0.97)] {
                glow.append(shape([[start, 0.08], [end, 0.08], [end + 0.03, 0.27], [start + 0.03, 0.27]], lift: -0.012))
            }
            for start in [Float(0.045), 0.375, 0.675] {
                glow.append(shape([[start, 0.30], [start + 0.035, 0.30], [start + 0.125, 0.92], [start + 0.085, 0.92]], lift: -0.012))
            }
            amber.append(shape([[0.015, 0.14], [0.075, 0.14], [0.085, 0.42], [0.025, 0.42]], lift: -0.010))
            for centre in [Float(0.27), 0.56] {
                projectors.append(shape([[centre - 0.075, 0.45], [centre + 0.075, 0.45], [centre + 0.09, 0.84], [centre - 0.06, 0.84]], lift: -0.026, radius: 0.008))
                glow.append(shape([[centre - 0.035, 0.54], [centre + 0.045, 0.54], [centre + 0.055, 0.72], [centre - 0.025, 0.72]], lift: -0.022, radius: 0.006))
            }

            // Side vents, with a blade across the top and an upright pod inside.
            let vent = Self.flipped(Outline.rounded([
                Self.nose(x: 0.80, 0.560), Self.at(z: 2.075, 0.545), Self.at(z: 2.060, 0.365), Self.at(z: 2.10, 0.335),
                Self.nose(x: 0.66, 0.325), Self.nose(x: 0.585, 0.350), Self.nose(x: 0.520, 0.455), Self.nose(x: 0.555, 0.480),
            ], 0.03), sign)
            let ventPiece = sides.cut(vent)
            satinPanels.append(Self.pocket(ventPiece, vent, on: surface, depth: 0.035))
            glossPanels.append(.decal(surface, outline: [
                Self.nose(x: 0.555, 0.478), Self.nose(x: 0.80, 0.505), Self.at(z: 2.08, 0.500), Self.at(z: 2.08, 0.472), Self.nose(x: 0.80, 0.468), Self.nose(x: 0.62, 0.450),
            ].map { $0 * [sign, 1] }, cornerRadius: 0.006, lift: -0.004, rings: 3))
            glossPanels.append(.decal(surface, outline: [
                Self.nose(x: 0.700, 0.462), Self.at(z: 2.10, 0.462), Self.at(z: 2.09, 0.350), Self.nose(x: 0.775, 0.345),
            ].map { $0 * [sign, 1] }, cornerRadius: 0.018, lift: -0.016, rings: 3))
        }

        // Grille: a shallow shield filled with rows of stretched hexagons.
        let shield = Outline.rounded([Float(1), -1].flatMap { sign in
            [Self.nose(x: 0.34, 0.838), Self.nose(x: 0.47, 0.808), Self.nose(x: 0.595, 0.730), Self.nose(x: 0.590, 0.690),
             Self.nose(x: 0.535, 0.555), Self.nose(x: 0.480, 0.512), Self.nose(x: 0.30, 0.500)].map { $0 * [sign, 1] }
        }, 0.03)
        let shieldPiece = sides.cut(shield)
        glossPanels.append(Self.pocket(shieldPiece, shield, on: surface, depth: 0.014))
        gaps.append(Self.rim(shield, on: surface, width: 0.008))

        func hexagons(
            in outline: [SIMD2<Float>], size: SIMD2<Float>, pitch: SIMD2<Float>, from low: SIMD2<Float>, to high: SIMD2<Float>, lift: Float
        ) -> SurfaceMesh {
            var mesh = SurfaceMesh()
            var y = low.y, row = 0
            while y <= high.y {
                let count = Int(high.x / pitch.x) + 1
                for i in -count...count {
                    let x = (Float(i) + (row % 2 == 0 ? 0 : 0.5)) * pitch.x
                    let hexagon = [[-0.5, 0], [-0.38, -0.5], [0.38, -0.5], [0.5, 0], [0.38, 0.5], [-0.38, 0.5]]
                        .map { (h: SIMD2<Float>) in SIMD2(x, y) + h * size }
                    let onSkin = hexagon.map { SIMD2(($0.x < 0 ? -1 : 1) * Self.nose(x: $0.x, $0.y).x, $0.y) }
                    guard onSkin.allSatisfy({ Outline.contains(outline, $0) }) else { continue }
                    let points = hexagon.map { p -> Skin.Vertex in
                        let n = SurfaceMesh.surfaceNormal(BodyShape.noseFace, p.x, p.y)
                        return Skin.Vertex(position: BodyShape.noseFace(p.x, p.y) + n * lift, normal: n, uv: p)
                    }
                    mesh.append(Skin(grid: [Array(points[0...2]), [points[5], points[4], points[3]]]).mesh())
                }
                y += pitch.y
                row += 1
            }
            return mesh
        }
        bars.append(hexagons(in: shield, size: [0.100, 0.0165], pitch: [0.108, 0.0235], from: [0, 0.518], to: [0.62, 0.79], lift: -0.008))
        // Camera slot in the top edge of the grille.
        trim.append(.decal(BodyShape.noseFace, outline: [[-0.20, 0.826], [0.20, 0.826], [0.165, 0.800], [-0.165, 0.800]], cornerRadius: 0.01, lift: -0.004))

        // Lower intake.
        let intake = Outline.rounded([Float(1), -1].flatMap { sign in
            [Self.nose(x: 0.475, 0.430), Self.nose(x: 0.575, 0.325), Self.nose(x: 0.30, 0.318)].map { $0 * [sign, 1] }
        }, 0.02)
        let intakePiece = sides.cut(intake)
        trim.append(Self.pocket(intakePiece, intake, on: surface, depth: 0.030))
        bars.append(hexagons(in: intake, size: [0.046, 0.0065], pitch: [0.052, 0.0125], from: [0, 0.330], to: [0.56, 0.424], lift: -0.020))
        for sign in [Float(1), -1] {
            let circle = (0..<14).map { i -> SIMD2<Float> in
                let a = Float(i) / 14 * 2 * .pi
                return SIMD2(sign * 0.40 + cos(a) * 0.021, 0.392 + sin(a) * 0.021)
            }
            glossPanels.append(.decal(BodyShape.noseFace, outline: circle, cornerRadius: 0.004, lift: -0.012, rings: 1))
        }

        // Splitter: sticks out furthest at the corners, where it turns up slightly.
        let steps = 48
        let base = (0...steps).map { mix(-1.03, 1.03, Float($0) / Float(steps)) }
        func lip(_ s: Float, _ y: Float, _ out: Float) -> SIMD3<Float> {
            var n = SurfaceMesh.surfaceNormal(surface, s, 0.30)
            n.y = 0
            let corner = BodyShape.smooth(0.35, 0.75, abs(s))
            return BodyShape.side(s, max(y, 0.245)) * [1, 0, 1] + [0, y + 0.012 * corner, 0] + normalize(n) * out * (0.9 + 0.35 * corner)
        }
        glossPanels.append(Solids.loft(base.map { s in
            [lip(s, 0.315, 0), lip(s, 0.300, 0.018), lip(s, 0.272, 0.058), lip(s, 0.258, 0.062), lip(s, 0.236, 0.046), lip(s, 0.228, -0.10)]
        }, inside: { lip(base[$0], 0.265, 0.0) }))

        return Part(name: "Nose", children: [
            Part(name: "Headlights", mesh: glow, material: Finish.headlight),
            Part(name: "TurnSignals", mesh: amber, material: Finish.amber),
            Part(name: "Projectors", mesh: projectors, material: Finish.chrome),
            Part(name: "HeadlightLenses", mesh: covers, material: Finish.lens),
            Part(name: "GrilleBars", mesh: bars, material: Finish.mesh),
        ])
    }

    /// Thin line round the edge of an opening.
    private static func rim(_ outline: [SIMD2<Float>], on surface: @escaping Surface, width: Float) -> SurfaceMesh {
        .ribbon(surface, path: outline + [outline[0]], width: width, lift: 0.0012)
    }

    // MARK: Tail

    /// Position in the tail lamp: `f` from the innermost bar outward.
    private static func inTailLamp(_ f: Float, _ y: Float) -> SIMD2<Float> {
        [mix(tail(x: 0.675, y).x, tail(z: -2.115, y).x, f), y]
    }

    private mutating func buildTail() -> Part {
        let surface: Surface = BodyShape.tail
        var red = SurfaceMesh(), reflectors = SurfaceMesh()
        for sign in [Float(1), -1] {
            // The lamp itself, and the thin blade that runs in toward the middle of the tailgate.
            let strip = Self.flipped(Outline.rounded([
                Self.tail(x: 0.70, 1.036), Self.tail(x: 0.335, 1.028), Self.tail(x: 0.385, 0.982), Self.tail(x: 0.70, 0.962),
            ], 0.008), sign)
            let lamp = Self.flipped(Outline.rounded([
                Self.tail(x: 0.655, 1.066), Self.tail(z: -2.11, 1.060), Self.tail(z: -2.085, 1.020), Self.tail(z: -2.110, 0.925), Self.tail(z: -2.17, 0.890), Self.tail(x: 0.675, 0.882),
            ], 0.018), sign)
            for outline in [lamp, strip] {
                let piece = sides.cut(outline, address: BodyShape.tailCoordinate)
                glossPanels.append(Self.pocket(piece, outline, on: surface, depth: 0.012))
            }
            // Three bars, each kinked where the blade line crosses it.
            for start in [Float(0.035), 0.375, 0.690] {
                let wide: Float = 0.185
                let upper = [Self.inTailLamp(start, 1.054), Self.inTailLamp(start + wide, 1.052), Self.inTailLamp(start + wide + 0.055, 1.000), Self.inTailLamp(start + 0.055, 1.002)]
                let lower = [Self.inTailLamp(start + 0.050, 0.991), Self.inTailLamp(start + wide + 0.035, 0.989), Self.inTailLamp(start + wide - 0.055, 0.900), Self.inTailLamp(start - 0.020, 0.900)]
                for shape in [upper, lower] {
                    red.append(.decal(surface, outline: shape.map { $0 * [sign, 1] }, cornerRadius: 0.005, lift: -0.003, rings: 3))
                }
            }
            red.append(.decal(surface, outline: [
                Self.tail(x: 0.655, 1.008), Self.tail(x: 0.400, 1.010), Self.tail(x: 0.405, 1.000), Self.tail(x: 0.655, 0.990),
            ].map { $0 * [sign, 1] }, cornerRadius: 0.002, lift: -0.004, rings: 2))

            // Scooped panels low on the corners.
            let scoop = Self.flipped(Outline.rounded([
                Self.tail(x: 0.500, 0.628), Self.tail(x: 0.585, 0.540), Self.tail(x: 0.70, 0.495), Self.tail(z: -2.20, 0.490),
                Self.tail(z: -2.13, 0.515), Self.tail(z: -2.13, 0.560), Self.tail(z: -2.20, 0.620), Self.tail(x: 0.76, 0.642),
            ], 0.03), sign)
            let scoopPiece = sides.cut(scoop, address: BodyShape.tailCoordinate)
            satinPanels.append(Self.pocket(scoopPiece, scoop, on: surface, depth: 0.014))

            reflectors.append(.decal(surface, outline: [
                Self.tail(x: 0.665, 0.462), Self.tail(z: -2.13, 0.468), Self.tail(z: -2.115, 0.425), Self.tail(x: 0.735, 0.424),
            ].map { $0 * [sign, 1] }, cornerRadius: 0.006, lift: 0.004))
        }

        // Licence plate recess and a blank plate.
        let recess = Outline.rounded([Float(1), -1].flatMap { sign in
            [Self.tail(x: 0.335, 0.640), Self.tail(x: 0.520, 0.478)].map { $0 * [sign, 1] }
        }, 0.02)
        let recessPiece = sides.cut(recess, address: BodyShape.tailCoordinate)
        satinPanels.append(Self.pocket(recessPiece, recess, on: surface, depth: 0.028))
        let plateAt = BodyShape.tailFace(0, 0.560) + [0, 0, 0.018]
        let plate = Solids.roundedBox([0.310, 0.155, 0.010], radius: 0.004, steps: 1).moved(to: plateAt)

        // Lower bumper: a black apron with a slim centre lamp.
        let steps = 44
        let along = (0...steps).map { mix(-1.0, 1.0, Float($0) / Float(steps)) }
        func apron(_ r: Float, _ y: Float, _ out: Float) -> SIMD3<Float> {
            var n = SurfaceMesh.surfaceNormal(surface, r, 0.33)
            n.y = 0
            return BodyShape.tail(r, max(y, 0.245)) * [1, 0, 1] + [0, y, 0] + normalize(n) * out
        }
        glossPanels.append(Solids.loft(along.map { r in
            [apron(r, 0.378, 0), apron(r, 0.366, 0.016), apron(r, 0.336, 0.020), apron(r, 0.326, 0.004), apron(r, 0.312, 0.006),
             apron(r, 0.302, 0.030), apron(r, 0.268, 0.034), apron(r, 0.240, 0.010), apron(r, 0.232, -0.12)]
        }, inside: { apron(along[$0], 0.30, -0.06) }))
        reflectors.append(Solids.roundedBox([0.32, 0.022, 0.012], radius: 0.005, steps: 1).moved(to: apron(0, 0.285, 0.032)))

        buildSpoiler(&red)

        return Part(name: "Tail", children: [
            Part(name: "Taillights", mesh: red, material: Finish.taillight),
            Part(name: "Reflectors", mesh: reflectors, material: Finish.reflector),
            Part(name: "Plate", mesh: plate, material: Finish.plate),
        ])
    }

    private mutating func buildSpoiler(_ red: inout SurfaceMesh) {
        // Upper face runs on from the roof; lower face tucks back in to the rear window.
        func root(_ u: Float) -> SIMD3<Float> { BodyShape.top(u * 0.97, -1.42) + [0, 0.002, 0] }
        func tip(_ u: Float) -> SIMD3<Float> {
            [u * 0.605, 1.480 - 0.045 * u * u, -1.825 + 0.085 * u * u]
        }
        func under(_ u: Float) -> SIMD3<Float> { BodyShape.top(u * 0.97, -1.72) - [0, 0.004, 0] }
        let columns = 25
        func across(_ i: Int) -> Float { 1 - 2 * Float(i) / Float(columns - 1) }
        let rise: Surface = { u, t in
            let a = root(u), b = tip(u)
            return simd_mix(a, b, [t, t, t]) + [0, 0.012 * sin(t * .pi), 0]
        }
        let upper = Solids.grid(rows: 9, columns: columns) { i, j in
            let u = across(j), t = Float(i) / 8
            let n = cross(rise(u + 0.01, t) - rise(u - 0.01, t), rise(u, t + 0.01) - rise(u, t - 0.01))
            return (rise(u, t), normalize(n.y < 0 ? -n : n))
        }
        let thickness = SIMD3<Float>(0, -0.022, 0.006)
        var lower = Solids.grid(rows: 2, columns: columns) { i, j in
            let u = across(j)
            return (i == 0 ? tip(u) + thickness : under(u), normalize([0, -1, -0.5]))
        }
        lower.append(Solids.grid(rows: 2, columns: columns) { i, j in
            (tip(across(j)) + (i == 0 ? .zero : thickness), [0, 0, -1])
        })
        for u in [Float(1), -1] {
            let edge = [root(u), rise(u, 0.33), rise(u, 0.66), tip(u)]
            let hem = [root(u), BodyShape.top(u * 0.97, -1.52), BodyShape.top(u * 0.97, -1.62), under(u)]
            lower.append(Solids.grid(rows: 2, columns: 4) { i, j in (i == 0 ? edge[j] : hem[j], normalize([u, 0.15, 0])) })
        }
        glossPanels.append(upper)
        glossPanels.append(lower)
        red.append(Solids.box(x: 0.13, y: 0...0.008, z: 0...0.004).moved(to: tip(0) + [0, -0.015, -0.003]))

        // Antenna fin.
        let y = BodyShape.top(0, -1.16).y - 0.006
        glossPanels.append(.hexahedron([
            [-0.030, y, -1.05], [0.030, y, -1.05], [0.028, y - 0.004, -1.27], [-0.028, y - 0.004, -1.27],
            [-0.006, y + 0.052, -1.19], [0.006, y + 0.052, -1.19], [0.006, y + 0.054, -1.265], [-0.006, y + 0.054, -1.265],
        ]))
    }

    // MARK: Sides

    private mutating func buildSides() -> Part {
        var amber = SurfaceMesh(), red = SurfaceMesh()
        for sign in [Float(1), -1] {
            let side = Self.onSide(sign)
            func point(_ z: Float, _ y: Float, _ lift: Float) -> SIMD3<Float> {
                side(z, y) + SurfaceMesh.surfaceNormal(side, z, y) * lift
            }
            // Gloss-black wheel-arch mouldings.
            for axle in [BodyShape.frontAxle, BodyShape.rearAxle] {
                let angles = (0...44).map { mix(-14, 194, Float($0) / 44) * Float.pi / 180 }
                func ring(_ angle: Float, _ radius: Float, _ lift: Float) -> SIMD3<Float> {
                    point(axle + cos(angle) * radius, max(0.246, BodyShape.axleHeight + sin(angle) * radius), lift)
                }
                glossPanels.append(Solids.loft(angles.map { a in
                    [ring(a, 0.488, 0), ring(a, 0.484, 0.010), ring(a, 0.470, 0.015), ring(a, 0.425, 0.018), ring(a, 0.415, 0.012), ring(a, 0.413, -0.05)]
                }, inside: { ring(angles[$0], 0.452, -0.03) }))
            }
            // Rocker panel.
            let stations = (0...30).map { mix(1.035, -1.035, Float($0) / 30) }
            glossPanels.append(Solids.loft(stations.map { z in
                [point(z, 0.375, 0), point(z, 0.366, 0.012), point(z, 0.322, 0.020), point(z, 0.312, 0.010), point(z, 0.262, 0.012), point(z, 0.246, 0.002),
                 point(z, 0.246, 0) * [0.9, 1, 1]]
            }, inside: { point(stations[$0], 0.31, -0.05) }))

            // Side markers.
            amber.append(.decal(side, outline: [[1.985, 0.545], [1.955, 0.548], [1.945, 0.40], [1.970, 0.40]], cornerRadius: 0.004, lift: 0.003))
            red.append(.decal(side, outline: [[-1.985, 0.610], [-1.935, 0.630], [-1.975, 0.485], [-2.005, 0.485]], cornerRadius: 0.004, lift: 0.003))

            // Door releases: small winglets at the foot of each rear window edge.
            for (z, y) in [(Float(-0.335), Float(1.122)), (-1.265, 1.208)] {
                let p = point(z, y, 0.010)
                glossPanels.append(Solids.roundedBox([0.030, 0.016, 0.085], radius: 0.007, steps: 2).moved(to: p))
            }
        }
        return Part(name: "SideMarkers", children: [
            Part(name: "FrontMarkers", mesh: amber, material: Finish.amber),
            Part(name: "RearMarkers", mesh: red, material: Finish.reflector),
        ])
    }

    private mutating func buildShutLines() {
        let width: Float = 0.006, lift: Float = 0.0012
        for sign in [Float(1), -1] {
            let side = Self.onSide(sign)
            let doors: [[SIMD2<Float>]] = [
                [[0.852, 1.050], [0.895, 0.98], [0.905, 0.85], [0.880, 0.55], [0.860, 0.372]],
                [[-0.300, 1.104], [-0.290, 0.90], [-0.280, 0.372]],
                [[-1.335, 1.205], [-1.395, 1.10], [-1.400, 0.95], [-1.385, 0.858]],
            ]
            for line in doors { gaps.append(.ribbon(side, path: line, width: width, lift: lift)) }
            // Hood edges, then down to the headlamp.
            gaps.append(.ribbon(BodyShape.top, path: [[0.925, 0.86], [0.945, 1.2], [0.955, 1.6], [0.93, 1.95], [0.80, 2.12]].map { $0 * [sign, 1] }, width: width, lift: lift))
            // Tailgate.
            gaps.append(.ribbon(BodyShape.tailFace, path: [[0.79, 0.876], [0.79, 0.84], [0.785, 0.74], [0.66, 0.665], [0.30, 0.652], [0, 0.650]].map { $0 * [sign, 1] }, width: width, lift: lift))
        }
        gaps.append(.ribbon(BodyShape.top, path: [[-0.80, 2.12], [-0.4, 2.19], [0, 2.21], [0.4, 2.19], [0.80, 2.12]], width: width, lift: lift))
        gaps.append(.ribbon(BodyShape.top, path: [[-0.96, -1.40], [0.96, -1.40]], width: width, lift: lift))
    }

    // MARK: Hidden structure

    /// Dark inner skin seen through the windows and wheel arches.
    private static func lining() -> SurfaceMesh {
        var (sides, top) = BodyShape.skins(BodyShape.Detail(corner: 8, doors: 16, arch: 12, side: 14, shoulder: 3, across: 10))
        for sign in [Float(1), -1] {
            for index in panes.indices { _ = sides.cut(paneOutline(index, sign)) }
        }
        _ = sides.cut(portOutline)
        _ = top.cut(Outline.rounded(windshield, 0.05))
        _ = top.cut(Outline.rounded(rearWindow, 0.08))
        _ = top.cut(Outline.rounded(roof, 0.04))
        // Tight behind the window frames; further in lower down, clear of the recessed panels.
        var mesh = sides.mesh()
        for i in mesh.positions.indices {
            mesh.positions[i] -= mesh.normals[i] * mix(0.045, 0, BodyShape.smooth(1.0, 1.09, mesh.positions[i].y))
        }
        // The coarse hood would cut through the raised ridges of the painted one.
        var roof = top.mesh()
        for i in roof.positions.indices where roof.positions[i].z > 0.6 { roof.positions[i].y -= 0.03 }
        return mesh.joined(with: roof).backFace(inset: 0.012)
    }

    private static func underbody() -> SurfaceMesh {
        var mesh = Solids.box(x: 0.86, y: 0.236...0.27, z: -1.06...1.06)
        mesh.append(Solids.box(x: 0.58, y: 0.236...0.85, z: 1.0...2.05))
        mesh.append(Solids.box(x: 0.58, y: 0.236...0.85, z: -2.05 ... -1.3))
        // Wheel-well liners.
        for axle in [BodyShape.frontAxle, BodyShape.rearAxle] {
            for sign in [Float(1), -1] {
                mesh.append(Solids.grid(rows: 19, columns: 2) { i, j in
                    let a = mix(-0.25, .pi + 0.25, Float(i) / 18)
                    let out = SIMD3<Float>(0, sin(a), cos(a))
                    return (SIMD3(sign * (j == 0 ? 0.56 : 0.915), BodyShape.axleHeight, axle) + out * 0.424, -out)
                })
            }
        }
        return mesh
    }

    // MARK: Charge port

    private static let portCentre = SIMD2<Float>(1.165, 0.880)
    private static let portHinge: Float = 1.302
    private static func portShape(inset: Float) -> [SIMD2<Float>] {
        let front: Float = 1.300 - inset, back: Float = 1.030 + inset
        let high: Float = 0.970 - inset, low: Float = 0.785 + inset
        let corners: [SIMD2<Float>] = [[front, high], [back, high], [back, low], [1.215 - inset, low], [front, 0.862 + inset]]
        return Outline.rounded(corners.map { at(z: $0.x, $0.y) }, 0.075, steps: 7)
    }
    private static let portOutline = portShape(inset: 0)

    private mutating func cutChargePort() -> Part {
        let surface: Surface = BodyShape.side
        var piece = sides.cut(Self.portOutline)
        let centre = Self.onSide(1)(Self.portCentre.x, Self.portCentre.y)
        let normal = SurfaceMesh.surfaceNormal(Self.onSide(1), Self.portCentre.x, Self.portCentre.y)
        let depth: Float = 0.042
        // The part's own origin is the middle of the port, so the app knows what to look at.
        let recess = Self.pocket(piece, Self.portOutline, on: surface, depth: depth).moved(to: -centre)
        let skin = piece.cut(Self.portShape(inset: 0.0035)).mesh()

        // Inlet parts are turned from the X axis, so they are laid out as (depth, y, z).
        func seated(_ mesh: SurfaceMesh) -> SurfaceMesh {
            mesh.turned(by: simd_quatf(from: [1, 0, 0], to: normal)).moved(to: -normal * depth)
        }
        var housing = SurfaceMesh(), pins = SurfaceMesh(), sockets = SurfaceMesh()
        let scale: Float = 1.2
        func post(_ mesh: inout SurfaceMesh, _ radius: Float, _ z: Float, _ y: Float, height: Float) {
            let r = radius * scale
            mesh.append(SurfaceMesh.lathe([[0, height], [r * 0.92, height], [r, height - 0.0015], [r, 0]], segments: 28)
                .moved(to: [0, y * scale, z * scale]))
        }
        post(&housing, 0.028, 0, 0.020, height: 0.026)
        housing.append(Solids.roundedBox([0.026, 0.031 * scale, 0.066 * scale], radius: 0.010).moved(to: [0.013, -0.030 * scale, 0]))
        let contacts: [(radius: Float, z: Float, y: Float)] = [
            (0.0062, -0.0095, 0.0275), (0.0062, 0.0095, 0.0275), (0.0055, 0, 0.0055),
            (0.0035, -0.0155, 0.012), (0.0035, 0.0155, 0.012), (0.0105, -0.0165, -0.030), (0.0105, 0.0165, -0.030),
        ]
        for contact in contacts {
            post(&sockets, contact.radius, contact.z, contact.y, height: 0.0268)
            post(&pins, contact.radius * 0.6, contact.z, contact.y, height: 0.0276)
        }
        var ring = SurfaceMesh()
        for index in 0..<5 {
            let start = Float.pi / 2 + (Float(index) + 0.06) / 5 * 2 * .pi
            ring.append(.arc(radius: 0.071, width: 0.006, from: start, to: start + 0.88 / 5 * 2 * .pi))
        }
        let light = ring.turned(by: simd_quatf(angle: .pi / 2, axis: [0, 1, 0])).moved(to: [0.004, 0, 0])

        // The door's origin is its hinge, on the edge nearest the headlamp.
        let hinge = Self.onSide(1)(Self.portHinge, Self.portCentre.y) - normal * 0.002
        let door = skin.moved(to: -hinge)
        return Part(name: "ChargePort", position: centre, children: [
            Part(name: "Recess", mesh: recess, material: Finish.plastic),
            Part(name: "Inlet", mesh: seated(housing), material: Finish.steel),
            Part(name: "Sockets", mesh: seated(sockets), material: Finish.gloss),
            Part(name: "Pins", mesh: seated(pins), material: Finish.copper),
            Part(name: "StatusLight", mesh: seated(light), material: Finish.chargeLight),
            Part(name: "ChargePortDoor", position: hinge - centre, children: [
                Part(name: "DoorSkin", mesh: door, material: Finish.paint),
                Part(name: "DoorBack", mesh: door.backFace(inset: 0.005), material: Finish.plastic),
            ]),
        ])
    }

    // MARK: Mirrors

    private static func mirror(_ name: String, side: Float) -> Part {
        // A rounded shell that narrows toward the front, with the glass set in its flat back.
        let half = SIMD3<Float>(0.098, 0.066, 0.115)
        let shell = Solids.grid(rows: 19, columns: 33) { i, j in
            let v = Float(i) / 18 * .pi / 2, a = Float(j) / 32 * 2 * .pi
            func point(_ v: Float, _ a: Float) -> SIMD3<Float> {
                let c = cos(a), s = sin(a)
                let ring = SIMD2(copysign(pow(abs(c), 0.72), c), copysign(pow(abs(s), 0.72), s)) * pow(max(0, cos(v)), 0.55)
                return SIMD3(ring.x, ring.y - 0.12 * sin(v), sin(v) * 1.5 - 0.5) * half
            }
            let p = point(v, a)
            let n = cross(point(v, a + 0.02) - point(v, a - 0.02), point(min(v + 0.02, .pi / 2), a) - point(max(v - 0.02, 0), a))
            let out = SIMD3(p.x, p.y, max(0, p.z + 0.03))
            guard length_squared(n) > 1e-14 else { return (p, [0, 0, 1]) }
            return (p, normalize(dot(n, out) < 0 ? -n : n))
        }
        let back = SurfaceMesh.decal({ x, y in [x, y, -half.z * 0.5] }, outline: (0..<24).map { i in
            let a = Float(i) / 24 * 2 * .pi, c = cos(a), s = sin(a)
            return [copysign(pow(abs(c), 0.72), c) * half.x, copysign(pow(abs(s), 0.72), s) * half.y]
        }, cornerRadius: 0.004, lift: 0, rings: 2)
        let glass = back.positions.map { SIMD3($0.x * 0.88, $0.y * 0.86, $0.z - 0.002) }
        let backward = [SIMD3<Float>](repeating: [0, 0, -1], count: glass.count)
        func facingBack(_ positions: [SIMD3<Float>]) -> SurfaceMesh {
            Solids.grid(rows: 3, columns: positions.count / 3) { i, j in (positions[i * (positions.count / 3) + j], backward[0]) }
        }
        let arm = SurfaceMesh.hexahedron([
            [side * -0.165, -0.095, -0.045], [side * -0.165, -0.095, 0.085], [side * -0.165, -0.060, 0.085], [side * -0.165, -0.060, -0.045],
            [side * -0.02, -0.066, -0.040], [side * -0.02, -0.066, 0.045], [side * -0.02, -0.030, 0.045], [side * -0.02, -0.030, -0.040],
        ])
        return Part(name: name, position: [side * 0.965, 1.160, 0.610], children: [
            Part(name: "Shell", mesh: shell, material: Finish.gloss),
            Part(name: "Bezel", mesh: facingBack(back.positions), material: Finish.plastic),
            Part(name: "MirrorGlass", mesh: facingBack(glass), material: Finish.chrome),
            Part(name: "Arm", mesh: arm, material: Finish.gloss),
        ])
    }
}
