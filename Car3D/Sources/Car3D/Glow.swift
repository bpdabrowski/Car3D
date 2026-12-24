import CoreGraphics
import Metal
import RealityKit
import simd

extension UnlitMaterial {
    /// Made once, before anything else loads, and shared by every `CarView`. When several views appear
    /// on screen together, RealityKit (seen in the iOS 27.3 simulator) may draw all the light in
    /// white. This prevents it with two views, but with four it still happens at some launches.
    @MainActor private static let glowProgramLoading = Task {
        var descriptor = Program.Descriptor()
        descriptor.applyPostProcessToneMap = false
        descriptor.blendMode = .alpha
        return await Program(descriptor: descriptor)
    }
    @MainActor private static var glowProgram: Program?

    /// Must finish before the first call to `glow`.
    @MainActor
    static func prepareGlow() async {
        glowProgram = await glowProgramLoading.value
    }

    /// For painted-on light. Images use the full range of alpha and `strength` turns them down,
    /// which avoids grainy steps in the faint parts. `overEverything` is for glare, which spills
    /// over whatever is around its source. Pass `opacity` as a grey image if `image` has no alpha.
    @MainActor
    static func glow(_ image: CGImage, opacity: CGImage? = nil, strength: Float, overEverything: Bool) throws -> UnlitMaterial {
        let sampler = MTLSamplerDescriptor()
        sampler.minFilter = .linear
        sampler.magFilter = .linear
        sampler.mipFilter = .linear
        sampler.sAddressMode = .repeat
        sampler.tAddressMode = .clampToEdge

        guard let glowProgram else { throw Studio.DrawingError() }
        var material = UnlitMaterial(program: glowProgram)
        let texture = try TextureResource(image: image, options: .init(semantic: .color))
        material.color = .init(texture: .init(texture, sampler: .init(sampler)))
        if let opacity {
            let texture = try TextureResource(image: opacity, options: .init(semantic: .raw))
            material.blending = .transparent(opacity: .init(scale: strength, texture: .init(texture, sampler: .init(sampler))))
        } else {
            material.blending = .transparent(opacity: .init(scale: strength))
        }
        material.readsDepth = !overEverything
        material.writesDepth = false
        material.faceCulling = .none
        return material
    }
}

extension CGGradient {
    /// A colour whose `alpha` depends on the distance from the middle, 0 to 1. It also fades to
    /// nothing at the rim, unless told that `alpha` does that itself.
    static func glow(_ color: SIMD3<Double>, fades: Bool = true, _ alpha: (Double) -> Double) -> CGGradient {
        let distances = (0...40).map { Double($0) / 40 }
        let colors = distances.map { distance in
            let fade = fades ? (1 - distance) * (1 - distance) : 1
            return CGColor(red: color.x, green: color.y, blue: color.z, alpha: alpha(distance) * fade)
        }
        return CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: distances.map { CGFloat($0) })!
    }
}

/// How much of the light on the ground at `position` to show, from 0 to 1. It fades out as the camera
/// gets level with the ground, where a pool of light would shrink to a hard line.
func groundLight(at position: SIMD3<Float>, from camera: SIMD3<Float>) -> Float {
    simd_smoothstep(0.03, 0.15, normalize(camera - position).y)
}

/// Glare round a light: a picture that always faces the camera, and fades as the light turns away.
@MainActor
struct Halo {
    private let entity: Entity
    /// The way the light points, in its parent's coordinates.
    private let direction: SIMD3<Float>

    init(_ glare: any Material, size: Float, on parent: Entity, at position: SIMD3<Float>, facing direction: SIMD3<Float>) {
        self.direction = normalize(direction)
        entity = ModelEntity(mesh: .generatePlane(width: size, height: size), materials: [glare])
        entity.name = "Glare"
        entity.position = position
        entity.components.set(BillboardComponent())
        parent.addChild(entity)
    }

    /// `brightness` runs from 0 to 1, and `camera` is the camera's position in the world.
    func update(brightness: Float, camera: SIMD3<Float>) {
        let toCamera = normalize(camera - entity.position(relativeTo: nil))
        let facing = entity.parent?.convert(direction: direction, to: nil) ?? direction
        entity.components.set(OpacityComponent(opacity: brightness * simd_smoothstep(0, 0.9, dot(facing, toCamera))))
    }
}
