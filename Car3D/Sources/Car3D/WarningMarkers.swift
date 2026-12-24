import RealityKit
import UIKit

/// Glowing signs around the car for its warnings, which the car shows through. They keep their size on the screen, face the camera, and
/// are never hidden by the car: a sign on the far side is only dimmed.
@MainActor
final class WarningMarkers {
    private let car: Entity
    private let materials: [CarWarning.Severity: UnlitMaterial]
    /// Includes the ones that are on their way out.
    private var markers: [Marker] = []
    /// The banner of the sign that was tapped, and any that are on their way out.
    private var banner: WarningBanner?
    private var oldBanners: [WarningBanner] = []
    /// Whether banners lead anywhere when they are tapped.
    var bannersOpen = false {
        didSet { if bannersOpen != oldValue, let banner { showBanner(for: banner.warning) } }
    }

    /// Width of a sign and the gap to the next one in its zone, in points.
    private static let signSize: Float = 34
    private static let gap: Float = 4
    /// How far from the middle of a sign a tap still counts, in points.
    private static let tapRadius: CGFloat = 25

    /// Shows nothing until it is given warnings.
    init(on car: Entity) throws {
        self.car = car
        materials = [
            .warning: try UnlitMaterial.glow(Self.warningImage(), strength: 1, overEverything: true),
            .critical: try UnlitMaterial.glow(Self.criticalImage(), strength: 1, overEverything: true),
        ]
    }

    /// Adds signs for the new warnings and takes away those that are gone. The others stay as they are.
    func show(_ warnings: [CarWarning]) {
        var old = markers
        var current: [Marker] = []
        for warning in warnings {
            if let index = old.firstIndex(where: { $0.warning == warning }) {
                current.append(old.remove(at: index))
            } else {
                current.append(Marker(warning, material: materials[warning.severity]!, size: Self.pictureSize, on: car))
            }
        }
        old.forEach { $0.isLeaving = true }
        for (_, group) in Dictionary(grouping: current, by: \.warning.zone) {
            for (index, marker) in group.enumerated() {
                marker.place(inSlot: Float(index) - Float(group.count - 1) / 2)
            }
        }
        markers = current + old
        // If the text of the open warning changes, so does its banner.
        if let banner, !warnings.contains(banner.warning) {
            showBanner(for: warnings.first { $0.id == banner.warning.id })
        }
    }

    // MARK: Taps

    /// Opens the banner of a sign, or closes it. Returns the warning if it was the banner that was
    /// tapped. `point` is in the view, in points.
    func tap(at point: CGPoint) -> CarWarning? {
        if let banner, banner.frame.contains(point) { return banner.warning }
        let signs = markers.compactMap { marker -> (marker: Marker, distance: CGFloat)? in
            guard !marker.isLeaving, let sign = marker.screenPosition else { return nil }
            return (marker, hypot(sign.x - point.x, sign.y - point.y))
        }
        let tapped = signs.min { $0.distance < $1.distance }.flatMap { $0.distance <= Self.tapRadius ? $0.marker.warning : nil }
        showBanner(for: tapped == banner?.warning ? nil : tapped)
        return nil
    }

    /// Signs step back while the banner of another is open, and don't show through its text.
    private func emphasis(of marker: Marker) -> Float {
        guard let banner, banner.warning != marker.warning else { return 1 }
        let isCovered = marker.screenPosition.map { banner.frame.insetBy(dx: -8, dy: -8).contains($0) } ?? false
        return isCovered ? 0 : 0.4
    }

    private func showBanner(for warning: CarWarning?) {
        if let banner {
            banner.isLeaving = true
            oldBanners.append(banner)
        }
        banner = warning.map { WarningBanner($0, opens: bannersOpen, on: car) }
    }

    // MARK: Moving

    /// Skips to the end of every animation.
    func settle() { move(smoothTime: 0, dt: 0) }

    func move(smoothTime: Float, dt: Float) {
        for marker in markers {
            marker.emphasis = emphasis(of: marker)
            marker.move(smoothTime: smoothTime, dt: dt)
        }
        markers.removeAll { marker in
            guard marker.isLeaving, marker.presence.value < 0.01 else { return false }
            marker.entity.removeFromParent()
            return true
        }
        banner?.move(smoothTime: smoothTime, dt: dt)
        oldBanners.forEach { $0.move(smoothTime: smoothTime, dt: dt) }
        oldBanners.removeAll { banner in
            guard banner.presence.value < 0.01 else { return false }
            banner.remove()
            return true
        }
    }

    /// `pointSize` is how large a point on the screen is, in metres, one metre away from the camera.
    func update(camera: Entity, pointSize: Float, viewport: CGSize) {
        for marker in markers {
            marker.update(camera: camera, pointSize: pointSize, size: Self.signSize, spacing: Self.signSize + Self.gap, viewport: viewport)
        }
        for banner in oldBanners + [banner].compactMap(\.self) {
            guard let marker = markers.first(where: { $0.warning == banner.warning }), let sign = marker.screenPosition else { continue }
            banner.update(sign: sign, depth: marker.depth, camera: camera, pointSize: pointSize, viewport: viewport)
        }
    }

    /// How much room the signs need in a view of this size, in points. Nil if there are none.
    func room(in viewport: CGSize) -> SignRoom? {
        let current = markers.filter { !$0.isLeaving }
        guard !current.isEmpty else { return nil }
        let anchors = current.map(\.warning.zone.anchor)
        let widest = Dictionary(grouping: current, by: \.warning.zone).values.map(\.count).max() ?? 1
        return SignRoom(
            side: anchors.map { abs($0.x) }.max() ?? 0, length: anchors.map { abs($0.z) }.max() ?? 0,
            widthShare: Float(widest) * (Self.signSize + Self.gap) / Float(max(viewport.width, 1)),
            heightShare: (Self.signSize + 2 * Float(CarView.edgeFade)) / Float(max(viewport.height, 1)))
    }

    // MARK: Drawing

    /// Width of the picture of a sign, in points. The light around the sign takes up the rest.
    private static let pictureSize: Float = 78

    private static func warningImage() throws -> CGImage {
        try signImage(UIBezierPath(ovalIn: CGRect(x: -12.5, y: -12.5, width: 25, height: 25)), .warning, markMiddle: 0)
    }

    private static func criticalImage() throws -> CGImage {
        let triangle = UIBezierPath()
        triangle.move(to: CGPoint(x: 0, y: -12.5))
        triangle.addLine(to: CGPoint(x: 13.5, y: 11))
        triangle.addLine(to: CGPoint(x: -13.5, y: 11))
        triangle.close()
        return try signImage(triangle, .critical, markMiddle: 2.5)
    }

    /// A shape around the origin, with an exclamation mark.
    private static func signImage(_ shape: UIBezierPath, _ severity: CarWarning.Severity, markMiddle: CGFloat) throws -> CGImage {
        let size = CGFloat(pictureSize)
        let image = Glass.image(size: CGSize(width: size, height: size), scale: 6) { context in
            Glass.draw(
                shape, tint: severity.tint, rim: severity.rim, shade: 0.32, strength: 0.32, halo: 22, rimWidth: 2, in: context)
            context.setShadow(offset: .zero, blur: 2.5, color: UIColor(white: 0, alpha: 0.7).cgColor)
            UIColor.white.setFill()
            let mark = UIBezierPath(roundedRect: CGRect(x: -1.4, y: markMiddle - 7, width: 2.8, height: 8.5), cornerRadius: 1.4)
            mark.append(UIBezierPath(ovalIn: CGRect(x: -1.7, y: markMiddle + 3.4, width: 3.4, height: 3.4)))
            mark.fill()
        }
        guard let image else { throw Studio.DrawingError() }
        return image
    }

    // MARK: One sign

    @MainActor
    private final class Marker {
        let warning: CarWarning
        let entity: Entity
        var isLeaving = false
        /// How much of its light it gives, from 0 to 1. It gets there gradually.
        var emphasis: Float = 1
        private var brightness = Spring<Float>(1)
        private(set) var presence = Spring<Float>(0)
        /// Its middle in the view, in points. Nil if it is behind the camera.
        private(set) var screenPosition: CGPoint?
        /// How far it is from the camera, in metres.
        private(set) var depth: Float = 0
        /// Its place in the row of signs in its zone: 0 is the middle.
        private var slot: Spring<Float>?
        private var targetSlot: Float = 0

        init(_ warning: CarWarning, material: UnlitMaterial, size: Float, on car: Entity) {
            self.warning = warning
            // One unit to the point: `update` scales it.
            entity = ModelEntity(mesh: .generatePlane(width: size, height: size), materials: [material])
            entity.name = "Warning"
            entity.isEnabled = false
            car.addChild(entity)
        }

        /// A new sign appears in its place, and one that was there moves over.
        func place(inSlot new: Float) {
            targetSlot = new
            if slot == nil { slot = Spring(new) }
        }

        func move(smoothTime: Float, dt: Float) {
            presence.move(to: isLeaving ? 0 : 1, smoothTime: smoothTime, dt: dt)
            brightness.move(to: emphasis, smoothTime: smoothTime, dt: dt)
            slot?.move(to: targetSlot, smoothTime: smoothTime, dt: dt)
        }

        func update(camera: Entity, pointSize: Float, size: Float, spacing: Float, viewport: CGSize) {
            entity.isEnabled = presence.value > 0.01
            guard entity.isEnabled, let car = entity.parent else { return }
            let anchor = warning.zone.anchor
            let eye = camera.position(relativeTo: car)
            let facing = dot(warning.zone.direction, normalize(eye - anchor))
            // Dim behind the car, but never gone: a warning shouldn't depend on how the car is turned.
            let light = 0.55 + 0.45 * simd_smoothstep(-0.8, -0.4, facing)
            entity.components.set(OpacityComponent(opacity: presence.value * light * brightness.value))

            depth = -camera.convert(position: anchor, from: car).z
            let scale = max(depth, 0.1) * pointSize
            let right = car.convert(direction: camera.convert(direction: [1, 0, 0], to: nil), from: nil)
            var position = anchor + right * ((slot?.value ?? 0) * spacing * scale)
            if warning.zone.standsOnAnchor { position.y += size / 2 * scale }
            let seen = camera.convert(position: position, from: car)
            screenPosition = seen.z < 0 ? CGPoint(
                x: viewport.width / 2 + CGFloat(seen.x / (-seen.z * pointSize)),
                y: viewport.height / 2 - CGFloat(seen.y / (-seen.z * pointSize))) : nil
            // Bring it closer to the camera, so that it is drawn after the tire labels and the light in
            // the charging cord, and critical signs after the others. It is scaled to match, so it
            // looks the same.
            let nearness: Float = warning.severity == .critical ? 0.2 : 0.3
            entity.position = eye + (position - eye) * nearness
            entity.setOrientation(camera.orientation(relativeTo: nil), relativeTo: nil)
            entity.setScale(.init(repeating: scale * nearness * (0.6 + 0.4 * presence.value)), relativeTo: nil)
        }
    }
}

extension CarWarning.Zone {
    /// The middle of the zone on the car of `MachE.usdz`, in metres.
    fileprivate var anchor: SIMD3<Float> {
        switch self {
        case .front: [0, 0.48, 2.6]
        case .rear: [0, 0.8, -2.6]
        case .hood: [0, 1.25, 1.45]
        case .roof: [0, 1.85, -0.3]
        case .driverWindow: [1, 1.46, 0.1]
        case .passengerWindow: [-1, 1.46, 0.1]
        case .chargePort: ChargePort.position + [0.1, 0.1, 0]
        }
    }

    /// Whether signs stand on the anchor rather than being centred on it, so that they don't cover
    /// what is below, from close by or far away.
    fileprivate var standsOnAnchor: Bool { self == .chargePort }

    /// The side of the car it is on.
    fileprivate var direction: SIMD3<Float> {
        switch self {
        case .front: [0, 0, 1]
        case .rear: [0, 0, -1]
        case .hood, .roof: [0, 1, 0]
        case .driverWindow, .chargePort: [1, 0, 0]
        case .passengerWindow: [-1, 0, 0]
        }
    }
}
