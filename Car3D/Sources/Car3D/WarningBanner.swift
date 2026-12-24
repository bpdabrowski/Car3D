import RealityKit
import UIKit

/// What a warning sign opens into when it is tapped: a sheet of dark glass with the title and the
/// details. It stays next to its sign while the car turns, and inside the view.
@MainActor
final class WarningBanner {
    let warning: CarWarning
    var isLeaving = false
    private(set) var presence = Spring<Float>(0)
    /// Which side of the sign it is on: -1 is above, 1 is below.
    private var side: Spring<Float>?
    private let entity = ModelEntity()
    /// Whether tapping it leads anywhere, which a chevron shows.
    private let opens: Bool
    /// Without the light around it, in points.
    private var size = CGSize.zero
    private var drawnWidth: CGFloat = 0
    /// Where its sign is in the view. Nil if that is out of sight, and so is the banner then.
    private var sign: CGPoint?
    /// Where it is in the view, for taps.
    private(set) var frame = CGRect.null

    private static let maxWidth: CGFloat = 320
    /// Room for the light around it.
    private static let halo: CGFloat = 22
    /// Between the middle of the sign and the edge of the banner.
    private static let gap: CGFloat = 26

    init(_ warning: CarWarning, opens: Bool, on car: Entity) {
        self.warning = warning
        self.opens = opens
        entity.name = "Warning banner"
        entity.isEnabled = false
        car.addChild(entity)
    }

    func remove() { entity.removeFromParent() }

    func move(smoothTime: Float, dt: Float) {
        presence.move(to: isLeaving || sign == nil ? 0 : 1, smoothTime: smoothTime, dt: dt)
        side?.move(to: targetSide, smoothTime: smoothTime, dt: dt)
    }

    private var targetSide: Float = -1

    /// `sign` is where the sign is in the view, and `depth` how far it is from the camera.
    func update(sign: CGPoint, depth: Float, camera: Entity, pointSize: Float, viewport: CGSize) {
        let isInView = depth > 0 && CGRect(origin: .zero, size: viewport).contains(sign)
        self.sign = isInView ? sign : nil
        let width = min(Self.maxWidth, viewport.width - 24)
        if width != drawnWidth { draw(width: width) }

        // Away from the middle of the view, where the car is, unless there is no room for it there.
        let reach = Self.gap + size.height
        let margin = CarView.edgeFade
        let fitsAbove = sign.y - reach >= margin, fitsBelow = sign.y + reach <= viewport.height - margin
        targetSide = (sign.y < viewport.height / 2 ? fitsAbove || !fitsBelow : fitsAbove && !fitsBelow) ? -1 : 1
        if side == nil { side = Spring(targetSide) }

        entity.isEnabled = presence.value > 0.01 && isInView
        guard entity.isEnabled else {
            frame = .null
            return
        }
        func clamped(_ value: CGFloat, half: CGFloat, to length: CGFloat, margin: CGFloat) -> CGFloat {
            max(half + margin, min(length - half - margin, value))
        }
        let open = CGPoint(
            x: clamped(sign.x, half: size.width / 2, to: viewport.width, margin: 12),
            y: clamped(
                sign.y + CGFloat(side?.value ?? -1) * (Self.gap + size.height / 2),
                half: size.height / 2, to: viewport.height, margin: margin))
        // It grows out of the sign.
        let growth = CGFloat(presence.value)
        let middle = CGPoint(x: sign.x + (open.x - sign.x) * growth, y: sign.y + (open.y - sign.y) * growth)
        frame = CGRect(x: open.x - size.width / 2, y: open.y - size.height / 2, width: size.width, height: size.height)

        // In front of all the signs. It is scaled to match, so it looks the same.
        let distance = depth * 0.1
        let scale = distance * pointSize
        let position = SIMD3<Float>(
            Float(middle.x - viewport.width / 2) * scale, Float(viewport.height / 2 - middle.y) * scale, -distance)
        entity.setPosition(camera.convert(position: position, to: nil), relativeTo: nil)
        entity.setOrientation(camera.orientation(relativeTo: nil), relativeTo: nil)
        entity.setScale(.init(repeating: scale * (0.3 + 0.7 * presence.value)), relativeTo: nil)
        entity.components.set(OpacityComponent(opacity: min(max(presence.value, 0), 1)))
    }

    // MARK: Drawing

    /// A banner that can't be drawn stays invisible rather than bringing the car down.
    private func draw(width: CGFloat) {
        drawnWidth = width
        func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: size * 1.3)
        }
        let text = NSMutableAttributedString(
            string: warning.title, attributes: [.font: font(15, .semibold), .foregroundColor: UIColor.white])
        if let detail = warning.detail {
            let paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacingBefore = 3
            text.append(NSAttributedString(
                string: "\n" + detail,
                attributes: [.font: font(13, .regular), .foregroundColor: UIColor(white: 1, alpha: 0.85), .paragraphStyle: paragraph]))
        }
        let padding = CGSize(width: 14, height: 11)
        let chevronWidth: CGFloat = opens ? 20 : 0
        let room = CGSize(width: width - 2 * padding.width - chevronWidth, height: .greatestFiniteMagnitude)
        let textSize = text.boundingRect(with: room, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size
        size = CGSize(
            width: ceil(textSize.width) + 2 * padding.width + chevronWidth, height: max(ceil(textSize.height) + 2 * padding.height, 44))

        let picture = CGSize(width: size.width + 2 * Self.halo, height: size.height + 2 * Self.halo)
        let box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let image = Glass.image(size: picture) { context in
            Glass.draw(
                UIBezierPath(roundedRect: box, cornerRadius: 12), tint: warning.severity.tint, rim: warning.severity.rim,
                shade: 0.9, strength: 0.14, halo: 14, glow: 0.45, rimWidth: 1.5, in: context)
            text.draw(
                with: CGRect(
                    x: box.minX + padding.width, y: -ceil(textSize.height) / 2,
                    width: ceil(textSize.width), height: ceil(textSize.height)),
                options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            if opens {
                let chevron = UIBezierPath()
                let tip = CGPoint(x: box.maxX - padding.width, y: 0)
                chevron.move(to: CGPoint(x: tip.x - 5, y: -5))
                chevron.addLine(to: tip)
                chevron.addLine(to: CGPoint(x: tip.x - 5, y: 5))
                chevron.lineWidth = 2
                chevron.lineCapStyle = .round
                chevron.lineJoinStyle = .round
                UIColor(white: 1, alpha: 0.7).setStroke()
                chevron.stroke()
            }
        }
        guard let image, let material = try? UnlitMaterial.glow(image, strength: 1, overEverything: true) else { return }
        // One unit to the point: `update` scales it.
        entity.model = ModelComponent(
            mesh: .generatePlane(width: Float(picture.width), height: Float(picture.height)), materials: [material])
    }
}

/// Coloured glass with a bright rim, and light spilling out around it.
@MainActor
enum Glass {
    /// A picture with the origin in the middle. Sizes are in points.
    static func image(size: CGSize, scale: CGFloat = 4, _ body: (CGContext) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            renderer.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            body(renderer.cgContext)
        }.cgImage
    }

    /// `shade` is how dark the glass is, which sets off white marks on white paint. `strength` is how
    /// much of the tint it has. The light around it reaches as far as `halo`, and `glow` is how bright
    /// it is, from 0 to 1.
    static func draw(
        _ shape: UIBezierPath, tint: UIColor, rim: UIColor, shade: CGFloat, strength: CGFloat, halo: CGFloat,
        glow: CGFloat = 1, rimWidth: CGFloat, in context: CGContext
    ) {
        shape.lineJoinStyle = .round
        shape.lineWidth = rimWidth
        func light(_ radius: CGFloat, _ alpha: CGFloat) {
            context.setShadow(offset: .zero, blur: radius, color: tint.withAlphaComponent(alpha).cgColor)
        }

        // The light outside comes from a solid shape, which is itself left out of the picture.
        context.saveGState()
        let outside = UIBezierPath(rect: shape.bounds.insetBy(dx: -2 * halo, dy: -2 * halo))
        outside.append(shape)
        outside.usesEvenOddFillRule = true
        outside.addClip()
        tint.setFill()
        for (radius, alpha) in [(halo, 1), (8, 0.55)] as [(CGFloat, CGFloat)] {
            light(radius, alpha * glow)
            shape.fill()
        }
        context.restoreGState()

        // The glass is brighter toward the rim.
        context.saveGState()
        shape.addClip()
        UIColor(white: 0, alpha: shade).setFill()
        shape.fill()
        tint.withAlphaComponent(strength).setFill()
        shape.fill()
        light(5, 0.5)
        tint.setStroke()
        shape.stroke()
        context.restoreGState()
        rim.setStroke()
        shape.stroke()
    }
}

extension CarWarning.Severity {
    var tint: UIColor {
        switch self {
        case .warning: UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1)
        case .critical: UIColor(red: 1, green: 0.16, blue: 0.1, alpha: 1)
        }
    }

    var rim: UIColor {
        switch self {
        case .warning: UIColor(red: 1, green: 0.9, blue: 0.42, alpha: 1)
        case .critical: UIColor(red: 1, green: 0.5, blue: 0.44, alpha: 1)
        }
    }
}
