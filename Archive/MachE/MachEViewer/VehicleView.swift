import simd

/// The sides of the car the buttons can turn to face the camera.
enum VehicleView: String, CaseIterable, Identifiable {
    case front, rear, driverSide, passengerSide, chargePort

    var id: Self { self }

    var title: String {
        switch self {
        case .front: "Front"
        case .rear: "Rear"
        case .driverSide: "Driver Side"
        case .passengerSide: "Passenger Side"
        case .chargePort: "Charge Port"
        }
    }

    /// Nil if the car has nothing to show there.
    @MainActor
    func pose(for car: Car) -> Pose? {
        let half = car.size / 2
        let middle = SIMD3<Float>(0, half.y, 0)
        switch self {
        case .front: return Pose(yaw: 0, focus: middle, halfWidth: half.x * 1.06, depth: half.z)
        case .rear: return Pose(yaw: .pi, focus: middle, halfWidth: half.x * 1.06, depth: half.z)
        case .driverSide: return Pose(yaw: -.pi / 2, focus: middle, halfWidth: half.z * 1.05, depth: half.x)
        case .passengerSide: return Pose(yaw: .pi / 2, focus: middle, halfWidth: half.z * 1.05, depth: half.x)
        case .chargePort:
            guard let port = car.chargePort else { return nil }
            return Pose(yaw: -.pi / 2, pitch: 0.05, focus: port.position, halfWidth: 0.42, halfHeight: 0.26, depth: 0.1)
        }
    }
}

/// How the car is turned and framed.
struct Pose {
    /// Rotation about the vertical axis. At 0 the nose faces the camera.
    var yaw: Float
    /// How far the camera looks down on the car.
    var pitch: Float = 0.12
    /// The point on the car, in the car's own coordinates, that sits in the centre of the view.
    var focus: SIMD3<Float>
    /// What has to fit in view around the focus point, in metres. `depth` is how far the car
    /// extends from the focus point toward the camera.
    var halfWidth: Float
    var halfHeight: Float = 1.0
    var depth: Float

    /// The three-quarter view shown at launch and while dragging.
    static func threeQuarter(yaw: Float = -0.65, size: SIMD3<Float>) -> Pose {
        Pose(yaw: yaw, pitch: 0.17, focus: [0, size.y / 2, 0], halfWidth: size.z / 2, depth: 1.5)
    }
}
