import Observation
import RealityKit
import SwiftUI

/// Owns the 3D scene and turns the car toward whichever view is selected.
@MainActor
@Observable
final class CarScene {
    private(set) var selection: CarAngle?
    /// Whether the car is started. Its headlights and taillights are on only while it is.
    var isStarted = false {
        didSet { updateLights() }
    }
    private(set) var charge = ChargeState.unplugged
    private(set) var defaultView = DefaultView.automatic
    /// Whether the app asked for the charger's view, though it isn't the default.
    @ObservationIgnored private var isChargerRequested = false
    /// Whether the camera is on the charger, because it goes there by default or was asked to.
    private(set) var isFramingCharger = false
    var paint = PaintColor.shadowBlack {
        didSet { car?.setPaint(paint) }
    }

    /// The pressures beside the tires, if they are to be shown.
    private(set) var tires: TirePressures?
    /// The signs around the car.
    private(set) var warnings: [CarWarning] = []

    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var viewportSize = CGSize(width: 1, height: 1) {
        // The labels and signs take up more or less of the view now.
        didSet { if tires != nil || !warnings.isEmpty, viewportSize != oldValue { fitToView() } }
    }

    @ObservationIgnored private let turntable = Entity()
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var car: Car?
    @ObservationIgnored private var station: ChargingStation?
    @ObservationIgnored private var updates: EventSubscription?

    /// Replaced by the real size once the car has loaded.
    @ObservationIgnored private var size = SIMD3<Float>(2, 1.5, 4.7)
    @ObservationIgnored private var target: Pose
    @ObservationIgnored private var yaw: Spring<Float>
    @ObservationIgnored private var pitch: Spring<Float>
    @ObservationIgnored private var focus: Spring<SIMD3<Float>>
    @ObservationIgnored private var distance: Spring<Float>?
    /// Half the width of what the camera sees one metre ahead. Smaller is zoomed in.
    @ObservationIgnored private var zoom = Spring(CarScene.normalZoom)
    @ObservationIgnored private var brightness = Spring<Float>(0)
    @ObservationIgnored private var steering = Spring<Float>(0)
    @ObservationIgnored private var dragStartYaw: Float?
    /// Whether the camera went overhead by itself, to show the pressures.
    @ObservationIgnored private var isFramingTires = false
    @ObservationIgnored private var tirePresence = Spring<Float>(0)

    // Charging happens in this order, and stops in reverse.
    @ObservationIgnored private var door = Spring<Float>(0)
    @ObservationIgnored private var charger = Spring<Float>(0)
    /// How far the plug is on its way from the charger to the car.
    @ObservationIgnored private var carried = Spring<Float>(0)
    @ObservationIgnored private var plug = Spring<Float>(0)
    @ObservationIgnored private var flow = Spring<Float>(0)

    private static let normalZoom: Float = tan(18 * .pi / 180)

    // MARK: Setup

    init() {
        let start = Pose.threeQuarter(size: size)
        target = start
        yaw = Spring(start.yaw)
        pitch = Spring(start.pitch)
        focus = Spring(start.focus)
    }

    func build(in content: inout RealityViewCameraContent) async throws {
        content.camera = .virtual
        let car = try await Car.load()
        station = try await ChargingStation.load(on: car)
        self.car = car
        car.setPaint(paint)
        size = car.size
        target = .threeQuarter(yaw: target.yaw, size: size, hasCharger: hasCharger)
        focus = Spring(target.focus)
        turntable.addChild(car.entity)
        turntable.addChild(try Studio.groundShadow(under: size))
        content.add(turntable)

        camera.camera.fieldOfViewOrientation = .horizontal
        camera.camera.near = 0.05
        content.add(camera)
        content.add(try await Studio.lighting(for: turntable))

        updateLights()
        if let tires { try car.tires.show(tires) }
        car.warnings.bannersOpen = bannersOpen
        car.warnings.show(warnings)
        settle()
        applyPose()
        updates = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.step(Float(event.deltaTime))
        }
    }

    /// Skips to the end of every animation, as the car may have been given its state before it loaded.
    private func settle() {
        turnToSelection()
        yaw = Spring(target.yaw)
        pitch = Spring(target.pitch)
        focus = Spring(target.focus)
        steering = Spring(target.steering)
        distance = nil
        brightness = Spring(isStarted ? 1 : 0)
        door = Spring(isPluggedIn || selection == .chargePort ? 1 : 0)
        charger = Spring(hasCharger ? 1 : 0)
        carried = Spring(isPluggedIn ? 1 : 0)
        plug = carried
        flow = Spring(charge == .charging ? 1 : 0)
        tirePresence = Spring(tires == nil ? 0 : 1)
        car?.warnings.settle()
    }

    private func updateLights() {
        car?.lamps.forEach { $0.set(on: isStarted) }
    }

    // MARK: Charging

    private var isPluggedIn: Bool { charge != .unplugged }
    /// Whether the charger is there, or on its way.
    private var hasCharger: Bool { isPluggedIn || defaultView == .charging || isChargerRequested }

    /// Plugs the car in or unplugs it, and turns the electricity on or off. This brings the charger
    /// in if it isn't there, and the camera goes to it.
    func setCharge(_ new: ChargeState) {
        guard new != charge else { return }
        let hadCharger = hasCharger
        charge = new
        chargerChanged(isArriving: hasCharger && !hadCharger)
    }

    /// Changing this to the charger takes the camera there, whatever it was showing.
    func setDefaultView(_ new: DefaultView) {
        guard new != defaultView else { return }
        defaultView = new
        isChargerRequested = false
        chargerChanged(isArriving: new == .charging)
    }

    private func chargerChanged(isArriving: Bool) {
        dragStartYaw = nil
        if isArriving {
            selection = nil
            isFramingCharger = true
        }
        // When the charger leaves, the camera stays on it until it has gone.
        if hasCharger || !isFramingCharger { turnToSelection() }
    }

    private func stepCharging(_ dt: Float) {
        func ease(_ time: Float) -> Float { reduceMotion ? 0 : time }
        let isPlugOut = plug.value < 0.03
        // A charger that arrives to be plugged in brings its plug along, right in front of the port.
        if charger.value < 0.01 { carried = Spring(isPluggedIn ? 1 : 0) }
        door.move(to: isPluggedIn || !isPlugOut || selection == .chargePort ? 1 : 0, smoothTime: ease(0.25), dt: dt)
        charger.move(to: hasCharger || !isPlugOut ? 1 : 0, smoothTime: ease(0.18), dt: dt)
        carried.move(to: isPluggedIn || !isPlugOut ? 1 : 0, smoothTime: ease(0.35), dt: dt)
        let canPlugIn = door.value > 0.9 && carried.value > 0.97
        plug.move(to: isPluggedIn ? (canPlugIn ? 1 : 0) : (flow.value > 0.1 ? plug.value : 0), smoothTime: ease(0.28), dt: dt)
        flow.move(to: charge == .charging && plug.value > 0.985 ? 1 : 0, smoothTime: ease(0.2), dt: dt)

        if isFramingCharger, !hasCharger, charger.value < 0.15 {
            turnToSelection()
            isFramingCharger = false
        }

        car?.chargePort.setOpen(door.value)
        car?.chargePort.setCharging(flow.value > 0.5)
        station?.update(
            presence: charger.value, carried: carried.value, plugged: plug.value, flow: flow.value,
            elapsed: reduceMotion ? 0 : dt, camera: camera.position(relativeTo: nil))
    }

    // MARK: Tires

    /// Shows the pressures beside the tires, or takes them away. If they appear while the car is on
    /// show, the camera goes overhead, where all four can be seen, and comes back afterwards.
    func setTires(_ new: TirePressures?) {
        let wereShown = tires != nil
        tires = new
        guard let car else { return }
        // A label that can't be drawn keeps its last value rather than bringing the car down.
        if let new { try? car.tires.show(new) }
        guard wereShown != (new != nil) else { return }
        if new != nil {
            let isThere = selection == .top
            show(.top)
            isFramingTires = !isThere
        } else if isFramingTires, selection == .top {
            show(nil)
        } else {
            turnToSelection()
        }
    }

    // MARK: Warnings

    /// Whether the app does something when the user taps the banner of a warning.
    var bannersOpen = false {
        didSet { car?.warnings.bannersOpen = bannersOpen }
    }

    /// Returns the warning whose banner is there, if any. Otherwise it opens or closes banners.
    func tap(at point: CGPoint) -> CarWarning? { car?.warnings.tap(at: point) }

    /// The camera stays where it is, and only makes room for the signs.
    func setWarnings(_ new: [CarWarning]) {
        warnings = new
        car?.warnings.show(new)
        fitToView()
    }

    // MARK: Turning the car

    /// Nil goes back to the default view.
    func show(_ angle: CarAngle?) {
        selection = angle
        if angle == nil { target.yaw = Pose.threeQuarter(size: size).yaw }
        // The charger can't be seen from the three-quarter view, so that waits until it has gone.
        isFramingCharger = angle == nil && hasCharger
        isFramingTires = false
        dragStartYaw = nil
        turnToSelection()
    }

    func reset(to destination: CarCamera.Destination) {
        isChargerRequested = destination == .charging
        show(nil)
    }

    /// Drags spin the car freely, in the full-vehicle framing.
    func drag(by points: CGFloat) {
        if dragStartYaw == nil {
            dragStartYaw = yaw.value
            selection = nil
            isFramingCharger = false
        }
        target = .threeQuarter(yaw: dragStartYaw! + Float(points) * 0.008, size: size, hasCharger: hasCharger, signs: signRoom)
    }

    func endDrag() { dragStartYaw = nil }

    /// Does nothing until the car has loaded; `build` calls it again then.
    private func turnToSelection() {
        guard car != nil else { return }
        if let selection {
            turn(to: selection.pose(size: size, hasCharger: hasCharger, isPluggedIn: isPluggedIn, labelWidth: labelWidth, signs: signRoom))
        } else if isFramingCharger, hasCharger {
            turn(to: .charging)
        } else {
            // Coming back from the charger, or from a free spin, which keeps its angle.
            turn(to: .threeQuarter(yaw: isFramingCharger ? Pose.threeQuarter(size: size).yaw : target.yaw, size: size, hasCharger: hasCharger, signs: signRoom))
        }
    }

    /// How much of the width of the view a tire's label takes up.
    private var labelWidth: Float {
        guard let car, tires != nil else { return 0 }
        return car.tires.labelWidth / Float(max(viewportSize.width, 1))
    }

    private var signRoom: SignRoom? { car?.warnings.room(in: viewportSize) }

    /// Frames the same view again, after something changed about what has to fit in it.
    private func fitToView() {
        // A drag does this itself, and a charger that is leaving keeps the camera until it has gone.
        guard dragStartYaw == nil, hasCharger || !isFramingCharger else { return }
        turnToSelection()
    }

    private func turn(to pose: Pose) {
        target = pose
        // Go the short way round.
        let turns = ((pose.yaw - yaw.value) / (2 * .pi)).rounded()
        target.yaw = pose.yaw - turns * 2 * .pi
    }

    private func step(_ elapsed: Float) {
        let dt = min(elapsed, 1 / 20)
        let time: Float = reduceMotion ? 0 : 0.32
        // The car keeps up with the finger while the camera eases into place.
        yaw.move(to: target.yaw, smoothTime: dragStartYaw == nil ? time : min(time, 0.08), dt: dt)
        pitch.move(to: target.pitch, smoothTime: time, dt: dt)
        focus.move(to: target.focus, smoothTime: time, dt: dt)
        steering.move(to: target.steering, smoothTime: time, dt: dt)
        let fit = framing(for: target)
        distance?.move(to: fit.distance, smoothTime: time, dt: dt)
        zoom.move(to: fit.zoom, smoothTime: time, dt: dt)

        brightness.move(to: isStarted ? 1 : 0, smoothTime: 0.12, dt: dt)
        tirePresence.move(to: tires == nil ? 0 : 1, smoothTime: reduceMotion ? 0 : 0.2, dt: dt)
        car?.warnings.move(smoothTime: reduceMotion ? 0 : 0.2, dt: dt)
        applyPose()
        stepCharging(dt)
    }

    private func applyPose() {
        if distance == nil, viewportSize.width > 1 {
            let fit = framing(for: target)
            distance = Spring(fit.distance)
            zoom = Spring(fit.zoom)
        }
        camera.camera.fieldOfViewInDegrees = 2 * atan(zoom.value) * 180 / .pi
        // Turn the car about its focus point, which stays at the origin in front of the camera.
        let rotation = simd_quatf(angle: yaw.value, axis: [0, 1, 0])
        turntable.orientation = rotation
        turntable.position = -rotation.act(focus.value)

        let away = distance?.value ?? 9
        // Tilt the camera's up direction along with it, so that it can look straight down.
        let (rise, reach) = (sin(pitch.value), cos(pitch.value))
        camera.look(at: .zero, from: [0, rise * away, reach * away], upVector: [0, reach, -rise], relativeTo: nil)
        car?.frontWheels.turn(to: steering.value)
        car?.glow.update(brightness: brightness.value, camera: camera.position(relativeTo: nil))
        let pointSize = 2 * zoom.value / Float(max(viewportSize.width, 1))
        car?.tires.update(presence: tirePresence.value, camera: camera, pointSize: pointSize)
        car?.warnings.update(camera: camera, pointSize: pointSize, viewport: viewportSize)
    }

    /// Where the camera goes and how far it zooms in to fit everything in view.
    private func framing(for pose: Pose) -> (distance: Float, zoom: Float) {
        let halfWidth = max(pose.halfWidth, pose.halfHeight * Float(viewportSize.width / max(viewportSize.height, 1)))
        if let distance = pose.distance { return (distance, halfWidth / (distance - pose.depth)) }
        return (pose.depth + halfWidth / Self.normalZoom, Self.normalZoom)
    }
}

/// Critically damped spring: settles on its target without overshoot, and can be redirected
/// mid-move without a jump.
struct Spring<Value: SpringValue> {
    private(set) var value: Value
    private var velocity: Value

    init(_ value: Value) {
        self.value = value
        velocity = value.scaled(by: 0)
    }

    mutating func move(to target: Value, smoothTime: Float, dt: Float) {
        guard smoothTime > 0 else {
            value = target
            velocity = target.scaled(by: 0)
            return
        }
        let omega = 2 / smoothTime
        let decay = exp(-omega * dt)
        let change = value.plus(target.scaled(by: -1))
        let temp = velocity.plus(change.scaled(by: omega)).scaled(by: dt)
        velocity = velocity.plus(temp.scaled(by: -omega)).scaled(by: decay)
        value = target.plus(change.plus(temp).scaled(by: decay))
    }
}

protocol SpringValue {
    func plus(_ other: Self) -> Self
    func scaled(by factor: Float) -> Self
}

extension Float: SpringValue {
    func plus(_ other: Float) -> Float { self + other }
    func scaled(by factor: Float) -> Float { self * factor }
}

extension SIMD3<Float>: SpringValue {
    func plus(_ other: Self) -> Self { self + other }
    func scaled(by factor: Float) -> Self { self * factor }
}
