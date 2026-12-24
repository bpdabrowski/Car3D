import CoreGraphics
import Foundation
import RealityKit
import UIKit

/// A label beside each tire with its pressure, and an amber glow on the tires that are low.
@MainActor
struct TireIndicators {
    private let wheels: [Wheel]

    /// The wheels of `MachE.usdz`: how far out their faces are, and their middles from there.
    private static let face: Float = 0.95
    private static let radius: Float = 0.367
    private static let front: Float = 1.48
    private static let rear: Float = -1.505

    /// Shows nothing until it is given pressures.
    init(on car: Entity, frontWheels: FrontWheels) throws {
        let glow = try UnlitMaterial.glow(Self.ringImage(), strength: 0.9, overEverything: false)
        let pool = try UnlitMaterial.glow(Self.poolImage(), strength: 0.5, overEverything: false)
        func wheel(_ side: Float, _ z: Float, _ pressure: KeyPath<TirePressures, TirePressure>) -> Wheel {
            Wheel(on: car, at: [side * Self.face, Self.radius, z], pressure: pressure, glow: glow, pool: pool)
        }
        wheels = [
            wheel(1, Self.front, \.frontLeft), wheel(-1, Self.front, \.frontRight),
            wheel(1, Self.rear, \.rearLeft), wheel(-1, Self.rear, \.rearRight),
        ]
        // The ring turns with the tire.
        frontWheels.left.addChild(wheels[0].ring, preservingWorldTransform: true)
        frontWheels.right.addChild(wheels[1].ring, preservingWorldTransform: true)
    }

    /// Width of the widest label, in points.
    var labelWidth: Float { wheels.map(\.labelSize.x).max() ?? 0 }

    func show(_ pressures: TirePressures) throws {
        for wheel in wheels { try wheel.show(pressures[keyPath: wheel.pressure]) }
    }

    /// `presence` runs from 0 to 1. `pointSize` is how large a point on the screen is, in metres,
    /// one metre away from the camera. Labels keep their size on the screen however far away they are.
    func update(presence: Float, camera: Entity, pointSize: Float) {
        wheels.forEach { $0.update(presence: presence, camera: camera, pointSize: pointSize) }
    }

    // MARK: Drawing

    private static let amber = SIMD3<Double>(1, 0.6, 0.05)
    /// Width of the picture of the ring, in metres.
    private static let ringWidth: Float = 1.3

    /// A band of light over the tire, seen from the side. It stops at the ground.
    private static func ringImage() throws -> CGImage {
        let middle = Double(radius / (ringWidth / 2)) * 0.95
        let ground = 256 * CGFloat(1 - radius / (ringWidth / 2))
        return try radialImage(.glow(amber, fades: false) { exp(-pow(($0 - middle) / 0.13, 2)) }, above: ground)
    }

    /// Light on the ground under the wheel, which shows beside the car from above.
    private static func poolImage() throws -> CGImage {
        try radialImage(.glow(amber) { exp(-pow($0 / 0.6, 2)) })
    }

    private static func radialImage(_ gradient: CGGradient, above bottom: CGFloat = 0) throws -> CGImage {
        try Studio.draw(width: 512, height: 512) { context in
            context.clip(to: CGRect(x: 0, y: bottom, width: 512, height: 512 - bottom))
            let centre = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 256, options: [])
        }
    }

    // MARK: One wheel

    @MainActor
    private final class Wheel {
        let pressure: KeyPath<TirePressures, TirePressure>
        private let label = ModelEntity()
        /// In points.
        private(set) var labelSize = SIMD2<Float>.zero
        private let centre: SIMD3<Float>
        private let outward: SIMD3<Float>
        let ring: Entity
        private let pool: Entity
        /// Where the label can be seen from, besides its own side of the car. A little up, so that
        /// all four show from above, and toward the nearer end of the car, so that from the front or
        /// rear only two do.
        private let facing: SIMD3<Float>
        private var shown: TirePressure?

        init(
            on car: Entity, at centre: SIMD3<Float>, pressure: KeyPath<TirePressures, TirePressure>,
            glow: UnlitMaterial, pool: UnlitMaterial
        ) {
            self.pressure = pressure
            self.centre = centre
            let side: Float = centre.x > 0 ? 1 : -1
            outward = [side, 0, 0]
            facing = normalize([side, 0.8, centre.z > 0 ? 0.5 : -0.5])

            ring = ModelEntity(mesh: .generatePlane(width: ringWidth, height: ringWidth), materials: [glow])
            ring.position = centre
            ring.orientation = simd_quatf(angle: side * .pi / 2, axis: [0, 1, 0])
            self.pool = ModelEntity(mesh: .generatePlane(width: 1.7, depth: 1.7), materials: [pool])
            self.pool.position = [centre.x - side * 0.1, 0.006, centre.z]

            label.name = "Tire pressure"
            label.position = centre
            for part in [ring, self.pool, label] {
                part.isEnabled = false
                car.addChild(part)
            }
        }

        func show(_ pressure: TirePressure) throws {
            guard pressure != shown else { return }
            let image = Self.labelImage(pressure)
            guard let picture = image.cgImage else { throw Studio.DrawingError() }
            labelSize = [Float(image.size.width), Float(image.size.height)]
            label.model = ModelComponent(
                // One unit to the point: `update` scales it.
                mesh: .generatePlane(width: labelSize.x, height: labelSize.y),
                // Over everything, so that the car can't cut into it. `facing` hides the ones behind.
                materials: [try UnlitMaterial.glow(picture, strength: 1, overEverything: true)])
            shown = pressure
        }

        func update(presence: Float, camera: Entity, pointSize: Float) {
            guard let car = label.parent else { return }
            let eye = camera.position(relativeTo: car)
            let toCamera = normalize(eye - centre)
            // From the other side of the car, the ring would show underneath it.
            let ringLight = simd_smoothstep(-0.28, -0.16, dot(outward, toCamera))
            for (light, visible) in [(ring, ringLight), (pool, groundLight(at: pool.position, from: eye))] {
                light.isEnabled = presence > 0.01 && shown?.status == .low
                light.components.set(OpacityComponent(opacity: presence * visible))
            }
            let opacity = presence * max(
                simd_smoothstep(0.06, 0.12, dot(facing, toCamera)), simd_smoothstep(0.1, 0.18, dot(outward, toCamera)))
            label.isEnabled = opacity > 0.01
            guard label.isEnabled else { return }
            label.components.set(OpacityComponent(opacity: opacity))
            let depth = -camera.convert(position: centre, from: car).z
            let scale = max(depth, 0.1) * pointSize
            // Beside the car from above and from its ends, and below the tire from the side.
            let sideOn = max(dot(outward, toCamera), 0)
            label.position = centre + outward * (0.2 + labelSize.x / 2 * scale * (1 - sideOn))
            label.position.y -= (TireIndicators.radius + 0.05 + labelSize.y / 2 * scale) * sideOn
            // Bring it closer to the camera, so that it is drawn after the light in the charging cord.
            // It is scaled to match, so it looks the same.
            let nearness: Float = 0.4
            label.position = eye + (label.position - eye) * nearness
            label.setOrientation(camera.orientation(relativeTo: nil), relativeTo: nil)
            label.setScale(.init(repeating: scale * nearness), relativeTo: nil)
        }

        private static let green = UIColor(red: 0x1F / 255, green: 0xD6 / 255, blue: 0x99 / 255, alpha: 1)

        /// A dark box with green text, or an amber one with a warning sign if the tire is low. It is
        /// about square around a bare number.
        private static func labelImage(_ pressure: TirePressure) -> UIImage {
            let isLow = pressure.status == .low
            let font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
            let text = NSMutableAttributedString()
            if isLow, let sign = UIImage(systemName: "exclamationmark.triangle.fill", withConfiguration: UIImage.SymbolConfiguration(font: font, scale: .small)) {
                text.append(NSAttributedString(attachment: NSTextAttachment(image: sign.withTintColor(.black))))
                text.append(NSAttributedString(string: " "))
            }
            text.append(NSAttributedString(string: pressure.text))
            text.addAttributes([.font: font, .foregroundColor: isLow ? UIColor.black : green], range: NSRange(location: 0, length: text.length))

            let textSize = text.size()
            let box = CGRect(x: 2, y: 2, width: max(ceil(textSize.width) + 18, 38), height: ceil(textSize.height) + 20)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 4
            format.opaque = false
            format.preferredRange = .standard
            return UIGraphicsImageRenderer(size: box.insetBy(dx: -2, dy: -2).size, format: format).image { _ in
                let shape = UIBezierPath(roundedRect: box, cornerRadius: 7)
                (isLow ? UIColor(red: 1, green: 0.68, blue: 0.1, alpha: 1) : UIColor(white: 0.1, alpha: 0.97)).setFill()
                shape.fill()
                UIColor(white: 1, alpha: isLow ? 0 : 0.3).setStroke()
                shape.lineWidth = 1
                shape.stroke()
                text.draw(at: CGPoint(x: box.midX - textSize.width / 2, y: box.midY - textSize.height / 2))
            }
        }
    }
}
