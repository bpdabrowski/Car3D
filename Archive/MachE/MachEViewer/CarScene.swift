import Observation
import RealityKit
import SwiftUI

/// Owns the 3D scene and turns the car toward whichever view is selected.
@MainActor
@Observable
final class CarScene {
    /// The car to show. Try `.machE` for the Mustang Mach-E.
    static let source = CarSource.fordGT

    private(set) var selection: VehicleView?
    /// Whether the car is started. Its headlights and taillights are on only while it is.
    private(set) var isStarted = false

    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var viewportSize = CGSize(width: 1, height: 1)

    @ObservationIgnored private let turntable = Entity()
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var car: Car?
    @ObservationIgnored private var updates: EventSubscription?

    /// Replaced by the real size once the car has loaded.
    @ObservationIgnored private var size = SIMD3<Float>(2, 1.5, 4.7)
    @ObservationIgnored private var target: Pose
    @ObservationIgnored private var yaw: Spring<Float>
    @ObservationIgnored private var pitch: Spring<Float>
    @ObservationIgnored private var focus: Spring<SIMD3<Float>>
    @ObservationIgnored private var distance: Spring<Float>?
    @ObservationIgnored private var doorOpening = Spring<Float>(0)
    @ObservationIgnored private var dragStartYaw: Float?

    private static let fieldOfView: Float = 36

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
        let car = try await Car.load(from: Self.source)
        self.car = car
        size = car.size
        target = .threeQuarter(yaw: target.yaw, size: size)
        focus = Spring(target.focus)
        turntable.addChild(car.entity)
        turntable.addChild(try Studio.groundShadow(under: size))
        content.add(turntable)

        camera.camera.fieldOfViewInDegrees = Self.fieldOfView
        camera.camera.fieldOfViewOrientation = .horizontal
        camera.camera.near = 0.05
        content.add(camera)
        content.add(try await Studio.lighting(for: turntable))

        turnToSelection()
        updateLights()
        applyPose()
        updates = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.step(Float(event.deltaTime))
        }
    }

    // MARK: Starting and stopping

    func toggleStarted() {
        isStarted.toggle()
        updateLights()
    }

    private func updateLights() {
        car?.lamps.forEach { $0.set(on: isStarted) }
    }

    // MARK: Turning the car

    func show(_ view: VehicleView) {
        selection = view
        dragStartYaw = nil
        turnToSelection()
    }

    /// Drags spin the car freely, in the full-vehicle framing.
    func drag(by points: CGFloat) {
        if dragStartYaw == nil {
            dragStartYaw = yaw.value
            selection = nil
        }
        target = .threeQuarter(yaw: dragStartYaw! + Float(points) * 0.008, size: size)
    }

    func endDrag() { dragStartYaw = nil }

    /// Does nothing until the car has loaded; `build` calls it again then.
    private func turnToSelection() {
        guard let car, let pose = selection?.pose(for: car) else { return }
        turn(to: pose)
    }

    private func turn(to pose: Pose) {
        target = pose
        // Go the short way round.
        let turns = ((pose.yaw - yaw.value) / (2 * .pi)).rounded()
        target.yaw = pose.yaw - turns * 2 * .pi
    }

    private func step(_ elapsed: Float) {
        let dt = min(elapsed, 1 / 20)
        let time: Float = reduceMotion ? 0 : dragStartYaw == nil ? 0.32 : 0.08
        yaw.move(to: target.yaw, smoothTime: time, dt: dt)
        pitch.move(to: target.pitch, smoothTime: time, dt: dt)
        focus.move(to: target.focus, smoothTime: time, dt: dt)
        distance?.move(to: fittingDistance(for: target), smoothTime: time, dt: dt)

        // The charge port door opens once the car has nearly finished turning.
        let facingPort = selection == .chargePort && abs(yaw.value - target.yaw) < 0.12
        doorOpening.move(to: facingPort ? 1 : 0, smoothTime: reduceMotion ? 0 : 0.22, dt: dt)
        applyPose()
    }

    private func applyPose() {
        if distance == nil, viewportSize.width > 1 { distance = Spring(fittingDistance(for: target)) }
        // Turn the car about its focus point, which stays at the origin in front of the camera.
        let rotation = simd_quatf(angle: yaw.value, axis: [0, 1, 0])
        turntable.orientation = rotation
        turntable.position = -rotation.act(focus.value)

        let away = distance?.value ?? 9
        camera.look(at: .zero, from: [0, sin(pitch.value) * away, cos(pitch.value) * away], relativeTo: nil)
        car?.chargePort?.setOpen(doorOpening.value)
    }

    private func fittingDistance(for pose: Pose) -> Float {
        let horizontal = tan(Self.fieldOfView / 2 * .pi / 180)
        let vertical = horizontal * Float(viewportSize.height / max(viewportSize.width, 1))
        return pose.depth + max(pose.halfWidth / horizontal, pose.halfHeight / vertical)
    }
}

/// Critically damped spring: settles on its target without overshoot, and can be redirected
/// mid-move without a jump.
private struct Spring<Value: SpringValue> {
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

private protocol SpringValue {
    func plus(_ other: Self) -> Self
    func scaled(by factor: Float) -> Self
}

extension Float: SpringValue {
    fileprivate func plus(_ other: Float) -> Float { self + other }
    fileprivate func scaled(by factor: Float) -> Float { self * factor }
}

extension SIMD3<Float>: SpringValue {
    fileprivate func plus(_ other: Self) -> Self { self + other }
    fileprivate func scaled(by factor: Float) -> Self { self * factor }
}
