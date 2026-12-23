import RealityKit
import UIKit

/// Everything the car is painted, glazed or lit with.
@MainActor
enum Materials {
    static let paint = surface(UIColor(red: 0.03, green: 0.33, blue: 0.78, alpha: 1), roughness: 0.32, metallic: 0.45, clearcoat: 1)
    static let glass = surface(UIColor(white: 0.015, alpha: 1), roughness: 0.06, clearcoat: 1)
    static let glossBlack = surface(UIColor(white: 0.02, alpha: 1), roughness: 0.22, clearcoat: 0.6)
    static let trim = surface(UIColor(white: 0.045, alpha: 1), roughness: 0.6)
    static let gap = surface(UIColor(white: 0.01, alpha: 1), roughness: 0.9)
    static let rubber = surface(UIColor(white: 0.03, alpha: 1), roughness: 0.85)
    static let alloy = surface(UIColor(white: 0.72, alpha: 1), roughness: 0.28, metallic: 0.9)
    static let steel = surface(UIColor(white: 0.35, alpha: 1), roughness: 0.4, metallic: 0.9)
    static let headlight = glowing(UIColor(red: 0.92, green: 0.96, blue: 1, alpha: 1), intensity: 1.6)
    static let taillight = glowing(UIColor(red: 0.85, green: 0.02, blue: 0.03, alpha: 1), intensity: 0.9)
    static let chargeRing = glowing(UIColor(red: 0.1, green: 0.75, blue: 1, alpha: 1), intensity: 1.6)
    static let copper = surface(UIColor(red: 0.8, green: 0.5, blue: 0.3, alpha: 1), roughness: 0.3, metallic: 1)

    private static func surface(
        _ color: UIColor, roughness: Float, metallic: Float = 0, clearcoat: Float = 0
    ) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        material.clearcoat = .init(floatLiteral: clearcoat)
        material.clearcoatRoughness = .init(floatLiteral: 0.05)
        return material
    }

    private static func glowing(_ color: UIColor, intensity: Float) -> PhysicallyBasedMaterial {
        var material = surface(color, roughness: 0.2)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        return material
    }
}
