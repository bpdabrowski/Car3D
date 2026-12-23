import CoreGraphics
import RealityKit
import UIKit

/// Lighting and floor for the car to sit in. Drawn in code, so the app ships no image files.
@MainActor
enum Studio {
    struct DrawingError: Error {}

    /// Image-based light that stays put while the car turns, so reflections slide over the paint.
    static func lighting(for car: Entity) async throws -> Entity {
        let environment = try await EnvironmentResource(equirectangular: try softboxes(), withName: "Studio")
        let light = Entity()
        light.components.set(ImageBasedLightComponent(source: .single(environment), intensityExponent: 2.6))
        car.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light))

        let key = DirectionalLight()
        key.light.intensity = 1800
        key.look(at: .zero, from: [2, 5, 4], relativeTo: nil)
        light.addChild(key)
        return light
    }

    /// Soft dark patch under the car.
    static func groundShadow(under size: SIMD3<Float>) throws -> Entity {
        let image = try draw(width: 256, height: 512) { context in
            context.scaleBy(x: 1, y: 2)
            let colors = [0.62, 0.55, 0.22, 0].map { CGColor(gray: 0, alpha: $0) }
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 0.5, 0.78, 1])!
            let centre = CGPoint(x: 128, y: 128)
            context.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 128, options: [])
        }
        let texture = try TextureResource(image: image, options: .init(semantic: .color))
        var material = UnlitMaterial()
        material.color = .init(texture: .init(texture))
        material.blending = .transparent(opacity: .init(scale: 1))
        let shadow = ModelEntity(mesh: .generatePlane(width: size.x * 1.27, depth: size.z * 1.22), materials: [material])
        shadow.name = "Ground shadow"
        shadow.position.y = 0.002
        return shadow
    }

    /// Panorama of a photo studio: dim walls and floor, so that the bright panels overhead and at
    /// the sides show up as crisp reflections, even in black paint.
    private static func softboxes() throws -> CGImage {
        try draw(width: 1024, height: 512) { context in
            // Bottom of the image is straight down, middle is the horizon.
            let colors = [0.10, 0.16, 0.24, 0.34, 0.30].map { CGColor(gray: $0, alpha: 1) }
            let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 0.46, 0.52, 0.72, 1])!
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 512), options: [])
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            for x in stride(from: 40, to: 1024, by: 256) {
                context.fill(CGRect(x: x, y: 340, width: 176, height: 44))
            }
            // Long low strip that draws a highlight along the shoulders of the car.
            let strip = CGGradient(
                colorsSpace: nil, colors: [0, 0.75, 0].map { CGColor(gray: 1, alpha: $0) } as CFArray, locations: [0, 0.5, 1])!
            context.drawLinearGradient(strip, start: CGPoint(x: 0, y: 272), end: CGPoint(x: 0, y: 316), options: [])
            context.fill(CGRect(x: 0, y: 462, width: 1024, height: 50))
        }
    }

    private static func draw(width: Int, height: Int, _ body: (CGContext) -> Void) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw DrawingError() }
        body(context)
        guard let image = context.makeImage() else { throw DrawingError() }
        return image
    }
}
