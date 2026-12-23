import simd

/// Exterior details drawn on the body surfaces. Pure geometry, shared by the in-app model and
/// the USDZ exporter in `Tools`.
enum MachEDetails {
    static func exteriorPanels() -> SurfaceMesh {
        var mesh = SurfaceMesh()
        // Closed grille.
        mesh.append(.decal(MachEShape.front, outline: [[-0.50, 0.735], [0.50, 0.735], [0.43, 0.54], [-0.43, 0.54]], cornerRadius: 0.05, lift: 0.004))
        for side in [Float(1), -1] {
            // Headlight housings.
            mesh.append(.decal(MachEShape.front, outline: headlightOutline.map { $0 * [side, 1] }, cornerRadius: 0.025, lift: 0.004))
            // Taillight housings.
            mesh.append(.decal(MachEShape.rear, outline: [[0.42, 0.93], [0.88, 0.95], [0.90, 0.83], [0.47, 0.79]].map { $0 * [side, 1] }, cornerRadius: 0.03, lift: 0.004))
            // Touch buttons that take the place of door handles.
            for z in [Float(-0.24), -1.10] {
                let centre = SIMD2<Float>(z, 0.955)
                let circle = (0..<12).map { i -> SIMD2<Float> in
                    let angle = Float(i) / 12 * 2 * .pi
                    return centre + SIMD2(cos(angle), sin(angle)) * 0.017
                }
                mesh.append(.decal(MachEShape.side(side), outline: circle, cornerRadius: 0.004, lift: 0.004, rings: 1))
            }
        }
        return mesh
    }

    private static let headlightOutline: [SIMD2<Float>] = [[0.56, 0.755], [0.87, 0.80], [0.90, 0.735], [0.86, 0.685], [0.58, 0.675]]

    static func trim() -> SurfaceMesh {
        var mesh = SurfaceMesh()
        // Lower intake and rear diffuser.
        mesh.append(.decal(MachEShape.front, outline: [[-0.62, 0.42], [0.62, 0.42], [0.78, 0.25], [-0.78, 0.25]], cornerRadius: 0.03, lift: 0.004))
        mesh.append(.decal(MachEShape.rear, outline: [[-0.80, 0.46], [0.80, 0.46], [0.78, 0.245], [-0.78, 0.245]], cornerRadius: 0.03, lift: 0.009))
        for side in [Float(1), -1] {
            let surface = MachEShape.side(side)
            // Sill.
            mesh.append(.patch(surface, u: -1.03...1.03, v: 0.237...0.335, steps: (40, 4), lift: 0.005))
            // Wheel-arch cladding.
            for axle in [MachEShape.frontAxle, MachEShape.rearAxle] {
                let radius = MachEShape.archRadius + 0.021
                var path: [SIMD2<Float>] = [[axle + radius, 0.24]]
                path += (0...40).map { i in
                    let angle = Float(i) / 40 * .pi
                    return [axle + cos(angle) * radius, MachEShape.axleHeight + sin(angle) * radius]
                }
                path.append([axle - radius, 0.24])
                mesh.append(.ribbon(surface, path: path, width: 0.048, lift: 0.006))
            }
        }
        return mesh
    }

    static func panelGaps() -> SurfaceMesh {
        var mesh = SurfaceMesh()
        let width: Float = 0.007, lift: Float = 0.003
        for side in [Float(1), -1] {
            let surface = MachEShape.side(side)
            let doorLines: [[SIMD2<Float>]] = [
                [[0.70, 0.985], [0.745, 0.80], [0.745, 0.45], [0.70, 0.34]],
                [[-0.295, 0.985], [-0.30, 0.34]],
                [[-1.26, 0.99], [-1.21, 0.86], [-1.05, 0.68], [-0.985, 0.50], [-0.96, 0.34]],
            ]
            for line in doorLines {
                mesh.append(.ribbon(surface, path: line, width: width, lift: lift))
            }
            // Hood sides and tailgate sides.
            mesh.append(.ribbon(MachEShape.hood, path: [[0.70 * side, 1.02], [0.72 * side, 1.5], [0.66 * side, 1.93], [0.55 * side, 2.07]], width: width, lift: lift))
            mesh.append(.ribbon(MachEShape.rear, path: [[0.72 * side, 1.0], [0.70 * side, 0.70], [0.62 * side, 0.60]], width: width, lift: lift))
        }
        mesh.append(.ribbon(MachEShape.hood, path: [[-0.55, 2.07], [0, 2.13], [0.55, 2.07]], width: width, lift: lift))
        mesh.append(.ribbon(MachEShape.rear, path: [[-0.62, 0.60], [0.62, 0.60]], width: width, lift: lift))
        // Licence plate recess.
        mesh.append(.decal(MachEShape.rear, outline: [[-0.29, 0.755], [0.29, 0.755], [0.27, 0.625], [-0.27, 0.625]], cornerRadius: 0.02, lift: 0.004))
        return mesh
    }

    // MARK: Lights

    static func headlights() -> SurfaceMesh {
        var mesh = SurfaceMesh()
        for side in [Float(1), -1] {
            // Three slanted bars.
            for a in [Float(0.60), 0.685, 0.77] {
                let bar: [SIMD2<Float>] = [[a, 0.744 + (a - 0.60) * 0.14], [a + 0.030, 0.748 + (a - 0.60) * 0.14], [a + 0.052, 0.69], [a + 0.022, 0.69]]
                mesh.append(.decal(MachEShape.front, outline: bar.map { $0 * [side, 1] }, cornerRadius: 0.006, lift: 0.007, rings: 2))
            }
        }
        return mesh
    }

    static func taillights() -> SurfaceMesh {
        var mesh = SurfaceMesh()
        for side in [Float(1), -1] {
            // The Mustang's three vertical bars.
            for a in [Float(0.51), 0.63, 0.75] {
                let bar: [SIMD2<Float>] = [[a - 0.022, 0.92], [a + 0.05, 0.925], [a + 0.075, 0.825], [a + 0.005, 0.818]]
                mesh.append(.decal(MachEShape.rear, outline: bar.map { $0 * [side, 1] }, cornerRadius: 0.012, lift: 0.007, rings: 2))
            }
        }
        return mesh
    }

    static func spoke(hubAngle: Float, rimAngle: Float) -> SurfaceMesh {
        func end(radius: Float, angle: Float, halfWidth: Float, x: ClosedRange<Float>) -> [SIMD3<Float>] {
            let out = SIMD3<Float>(0, cos(angle), sin(angle))
            let across = SIMD3<Float>(0, -sin(angle), cos(angle)) * halfWidth
            let centre = out * radius
            return [
                centre - across + [x.lowerBound, 0, 0], centre + across + [x.lowerBound, 0, 0],
                centre + across * 0.8 + [x.upperBound, 0, 0], centre - across * 0.8 + [x.upperBound, 0, 0],
            ]
        }
        return .hexahedron(
            end(radius: 0.045, angle: hubAngle, halfWidth: 0.012, x: 0.035...0.072)
                + end(radius: 0.232, angle: rimAngle, halfWidth: 0.017, x: 0.050...0.088)
        )
    }
}
