import simd

/// The sides of the car that can be turned to face the camera.
public enum CarAngle: String, CaseIterable, Identifiable {
    case front, rear, driverSide, passengerSide, top, chargePort

    public var id: Self { self }

    /// A name to put on a button.
    public var title: String {
        switch self {
        case .front: "Front"
        case .rear: "Rear"
        case .driverSide: "Driver Side"
        case .passengerSide: "Passenger Side"
        case .top: "Top"
        case .chargePort: "Charge Port"
        }
    }

    /// How to frame a car of this size, and the charger if it is there. The charge port needs more
    /// room with a plug in it, and the front and rear with labels beside the tires: `labelWidth` is
    /// how much of the width of the view one takes up, from 0 to 1. `signs` is the room for the
    /// warnings, if there are any.
    func pose(size: SIMD3<Float>, hasCharger: Bool, isPluggedIn: Bool, labelWidth: Float, signs: SignRoom?) -> Pose {
        let half = size / 2
        let middle = SIMD3<Float>(0, half.y, 0)
        let endWidth = max(half.x * (labelWidth > 0 ? 1.16 : 1.06) / (1 - 2 * min(labelWidth, 0.35)),
            signs.map { $0.halfWidth(to: $0.side) } ?? 0)
        let sideWidth = max(half.z * 1.05, signs.map { $0.halfWidth(to: $0.length) } ?? 0)
        switch self {
        case .front: return Pose(yaw: 0, focus: middle, halfWidth: endWidth, depth: half.z)
        case .rear: return Pose(yaw: .pi, focus: middle, halfWidth: endWidth, depth: half.z)
        case .driverSide: return Pose(yaw: -.pi / 2, focus: middle, halfWidth: sideWidth, depth: half.x)
        case .passengerSide: return Pose(yaw: .pi / 2, focus: middle, halfWidth: sideWidth, depth: half.x)
        case .top:
            // Straight down, with the nose up the screen and the driver's side on the left. The
            // charger stands ahead of the car on that side. The tail is taller than the nose, so it
            // looks bigger from here: the focus is a little behind the middle to even that out.
            let halfHeight = max(half.z * 1.2, signs.map { $0.halfHeight(to: $0.length + 0.06) } ?? 0)
            return Pose(
                yaw: .pi, pitch: .pi / 2, focus: hasCharger ? [0.6, half.y, 0.75] : [0, half.y, -0.06],
                halfWidth: hasCharger ? 2 : half.x * 1.1, halfHeight: hasCharger ? 3.5 : halfHeight, depth: 0)
        case .chargePort:
            return Pose(
                yaw: -.pi / 2 + (isPluggedIn ? 0.45 : 0.15), focus: ChargePort.position,
                halfWidth: isPluggedIn ? 0.62 : 0.36, halfHeight: 0.36, depth: 0.1)
        }
    }
}

/// What the camera has to fit in for the warnings.
struct SignRoom {
    /// How far the signs are from the middle of the car, to the side and lengthwise, in metres.
    var side: Float
    var length: Float
    /// How much of the width of the view the widest row of them takes up, from 0 to 1.
    var widthShare: Float
    /// How much of its height one takes up, along with the edges, where the view fades out.
    var heightShare: Float

    /// Half the width of a view that shows a sign this far from its middle in full.
    func halfWidth(to distance: Float) -> Float { distance / (1 - min(widthShare, 0.5)) }
    func halfHeight(to distance: Float) -> Float { distance / (1 - min(heightShare, 0.5)) }
}

/// How the car is turned and framed.
struct Pose {
    /// Rotation about the vertical axis. At 0 the nose faces the camera.
    var yaw: Float
    /// How far the camera looks down on the car, up to a right angle when it is overhead.
    var pitch: Float = 0.12
    /// The point on the car, in the car's own coordinates, that sits in the centre of the view.
    var focus: SIMD3<Float>
    /// What has to fit in view around the focus point, in metres. `depth` is how far the car
    /// extends from the focus point toward the camera.
    var halfWidth: Float
    var halfHeight: Float = 1.0
    var depth: Float
    /// How far away the camera is, in metres. It zooms to fit the car in view. If nil, it moves
    /// closer or further away for that instead, with its normal lens.
    var distance: Float?
    /// How far the front wheels are turned to the left, in radians.
    var steering: Float = 0

    /// The three-quarter view shown at launch and while dragging: the nose to the right, from the
    /// passenger's side, low and far away through a long lens. It takes in the charger too, if that
    /// is there.
    static func threeQuarter(yaw: Float = 0.304, size: SIMD3<Float>, hasCharger: Bool = false, signs: SignRoom? = nil) -> Pose {
        let extra: Float = hasCharger ? 0.6 : 0
        // The car takes up more room the more it is seen from the side.
        var halfWidth = max(abs(sin(yaw)) * size.z / 2 + abs(cos(yaw)) * size.x / 2 + 0.25, 1.9)
        if let signs {
            halfWidth = max(halfWidth, signs.halfWidth(to: abs(sin(yaw)) * signs.length + abs(cos(yaw)) * signs.side))
        }
        return Pose(
            yaw: yaw, pitch: -0.031, focus: [0, size.y / 2, extra], halfWidth: halfWidth + extra, halfHeight: 1.2,
            depth: 1.5, distance: 15.8, steering: 0.24)
    }

    /// The charger, the cord and the front of the car, from the driver's side.
    static let charging = Pose(yaw: -1.25, pitch: 0.16, focus: [1.3, 0.85, 2.1], halfWidth: 1.75, halfHeight: 1.2, depth: 0.6)
}
