import Foundation
import simd

/// 19-inch gloss-black wheels: twenty thin spokes that branch from ten at the hub.
enum Wheels {
    static let parts = [
        wheel("Wheel_FrontLeft", side: 1, z: BodyShape.frontAxle),
        wheel("Wheel_FrontRight", side: -1, z: BodyShape.frontAxle),
        wheel("Wheel_RearLeft", side: 1, z: BodyShape.rearAxle),
        wheel("Wheel_RearRight", side: -1, z: BodyShape.rearAxle),
    ]

    private static let tire = SurfaceMesh.lathe([
        [0.256, 0.092], [0.262, 0.104], [0.275, 0.111], [0.292, 0.114], [0.294, 0.1165], [0.318, 0.1165], [0.320, 0.114],
        [0.335, 0.110], [0.347, 0.103], [0.356, 0.093], [0.362, 0.082], [0.365, 0.068], [0.365, 0.046], [0.357, 0.044],
        [0.357, 0.036], [0.365, 0.034], [0.365, 0.005], [0.357, 0.004], [0.357, -0.004], [0.365, -0.005], [0.365, -0.034],
        [0.357, -0.036], [0.357, -0.044], [0.365, -0.046], [0.365, -0.070], [0.355, -0.096], [0.300, -0.116], [0.250, -0.100],
    ], segments: 72)

    private static func polar(_ radius: Float, _ degrees: Float, _ x: Float) -> SIMD3<Float> {
        let a = degrees * .pi / 180
        return [x, radius * sin(a), radius * cos(a)]
    }

    private static let rim: SurfaceMesh = {
        var mesh = SurfaceMesh.lathe([[0.260, 0.092], [0.257, 0.101], [0.247, 0.100], [0.241, 0.090], [0.236, 0.040]], segments: 72)
        // Centre section the lug nuts sit in.
        mesh.append(.lathe([[0.030, 0.060], [0.052, 0.058], [0.074, 0.064], [0.080, 0.050], [0.080, 0.020]], segments: 40))
        let face = SIMD3<Float>(1, 0, 0)
        for unit in 0..<5 {
            let lug = 90 + Float(unit) * 72
            for sign in [Float(1), -1] {
                let hub = polar(0.066, lug + sign * 25, 0.066), fork = polar(0.138, lug + sign * 18, 0.078)
                mesh.append(Solids.bar(from: hub, to: fork, width: (0.022, 0.024), depth: 0.030, face: face))
                let inner = polar(0.244, lug + sign * 7.5, 0.094), outer = polar(0.244, lug + sign * 27, 0.094)
                let root = polar(0.128, lug + sign * 18.5, 0.0775)
                mesh.append(Solids.bar(from: root, to: inner, width: (0.015, 0.012), depth: 0.028, face: face))
                mesh.append(Solids.bar(from: root, to: outer, width: (0.015, 0.012), depth: 0.028, face: face))
                // Web between the two branches, set back from their faces.
                let back = face * 0.014
                let a = polar(0.150, lug + sign * 17.8, 0.079) - back
                mesh.append(.hexahedron([
                    a, inner - back, outer - back, a + [0, 0.0001, 0],
                    a - back, inner - 2 * back, outer - 2 * back, a - back + [0, 0.0001, 0],
                ]))
            }
        }
        return mesh
    }()

    private static let lugs: SurfaceMesh = {
        var mesh = SurfaceMesh()
        for unit in 0..<5 {
            mesh.append(SurfaceMesh.lathe([[0, 0.020], [0.007, 0.019], [0.0115, 0.013], [0.0115, 0]], segments: 6)
                .moved(to: polar(0.056, 90 + Float(unit) * 72, 0.058)))
        }
        return mesh
    }()

    /// The origin of each wheel is its hub, so it can be spun or steered.
    private static func wheel(_ name: String, side: Float, z: Float) -> Part {
        let barrel = SurfaceMesh.lathe([[0.241, 0.080], [0.228, -0.07], [0, -0.07]], segments: 48)
        let brake = SurfaceMesh.lathe([[0.075, 0.020], [0.085, 0.012], [0.172, 0.010], [0.176, 0.006], [0.176, -0.012]], segments: 56)
        let caliper = Solids.roundedBox([0.060, 0.17, 0.075], radius: 0.022)
            .turned(by: simd_quatf(angle: 0.3, axis: [1, 0, 0])).moved(to: [0.008, 0.045, side * -0.140])
        return Part(name: name, position: [side * 0.818, BodyShape.axleHeight, z], turn: side > 0 ? 0 : 180, children: [
            Part(name: "Tire", mesh: tire, material: Finish.rubber),
            Part(name: "Barrel", mesh: barrel, material: Finish.dark),
            Part(name: "BrakeDisc", mesh: brake, material: Finish.steel),
            Part(name: "BrakeCaliper", mesh: caliper, material: Finish.steel),
            Part(name: "Rim", mesh: rim, material: Finish.wheel),
            Part(name: "LugNuts", mesh: lugs, material: Finish.chrome),
            Part(name: "HubCap", mesh: .lathe([[0, 0.070], [0.026, 0.069], [0.031, 0.060]], segments: 40), material: Finish.gloss),
        ])
    }
}
