import RealityKit
import UIKit

/// A headlight or taillight surface that can be switched on and off.
@MainActor
struct Lamp {
    private let entity: Entity
    private let lit: PhysicallyBasedMaterial
    /// The materials the surface came with.
    private let unlit: [any Material]

    enum Kind { case head, tail }

    /// `entity` must have a mesh. It is off until told otherwise.
    init(_ entity: Entity, kind: Kind) {
        self.entity = entity
        var lit = PhysicallyBasedMaterial()
        lit.roughness = 0.2
        lit.faceCulling = .none
        switch kind {
        case .head:
            lit.emissiveColor = .init(color: UIColor(red: 0.93, green: 0.97, blue: 1, alpha: 1))
        case .tail:
            lit.baseColor = .init(tint: UIColor(red: 0.9, green: 0.02, blue: 0.02, alpha: 1))
            lit.emissiveColor = .init(color: UIColor(red: 1, green: 0.03, blue: 0.02, alpha: 1))
        }
        lit.emissiveIntensity = 3
        self.lit = lit
        unlit = (entity.components[ModelComponent.self]?.materials ?? []).map { material in
            // Set even when off: otherwise RealityKit keeps the glow of the material being replaced.
            guard var material = material as? PhysicallyBasedMaterial else { return material }
            material.emissiveColor = .init(color: .black)
            material.emissiveIntensity = 0
            return material
        }
        set(on: false)
    }

    func set(on: Bool) {
        guard var model = entity.components[ModelComponent.self] else { return }
        model.materials = on ? unlit.map { _ in lit } : unlit
        entity.components.set(model)
    }

    /// The Mach-E has all its lamps in one mesh, so cut out the surfaces that shine: at the front
    /// the two projectors and the slanted bars beside them, at the back everything but the number
    /// plate lamp. They become parts of the car named "Headlights" and "Taillights".
    static func machE(in car: Entity) throws -> [Lamp] {
        let name = "Light_Geo_lodA"
        func isHeadlight(_ triangle: Triangle) -> Bool {
            let p = SIMD3(abs(triangle.centre.x), triangle.centre.y, triangle.centre.z)
            guard triangle.normal.z > 0.1, p.y > 0.755, p.y < 0.86 else { return false }
            let isProjector = (0.578...0.691).contains(p.x) && (2.02...2.10).contains(p.z)
                || (0.718...0.829).contains(p.x) && (1.835...1.975).contains(p.z)
            let isBar = (0.546...0.587).contains(p.x) && (2.05...2.225).contains(p.z)
                || (0.684...0.726).contains(p.x) && (1.935...2.13).contains(p.z)
            return isProjector || isBar
        }
        func isTaillight(_ triangle: Triangle) -> Bool {
            triangle.centre.z < -1.8 && abs(triangle.centre.x) > 0.3
        }

        guard let housing = car.firstDescendant(where: { $0.hasAncestor(named: name) && $0.components.has(ModelComponent.self) }),
              let head = try housing.splitOff(named: "Headlights", in: car, where: isHeadlight),
              let tail = try housing.splitOff(named: "Taillights", in: car, where: isTaillight)
        else { throw Car.MissingPart(name: name) }
        return [Lamp(head, kind: .head), Lamp(tail, kind: .tail)]
    }
}
