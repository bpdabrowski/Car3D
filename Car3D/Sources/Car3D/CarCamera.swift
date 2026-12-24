import Observation

/// Lets the app's buttons move the camera of a `CarView`.
///
///     @State private var camera = CarCamera()
///
///     CarView(isStarted: car.isRunning, charge: car.chargeState, camera: camera)
///     Button("Reset") { camera.reset() }
///
/// Give each `CarView` its own.
@MainActor
@Observable
public final class CarCamera {
    enum Destination { case defaultView, charging }

    struct Request: Equatable {
        let destination: Destination
        /// Tells a request from an earlier one for the same thing.
        let number: Int
    }

    private(set) var request: Request?

    public init() {}

    /// Goes back to the default view, after the user has dragged the car or chosen an angle. That is
    /// the `defaultView` of the `CarView`.
    public func reset() { go(to: .defaultView) }

    /// Goes to the charger's view, whatever the default is. If the car is unplugged, this brings the
    /// charger in, and it stays until `reset()` or until `defaultView` changes.
    public func resetToCharging() { go(to: .charging) }

    private func go(to destination: Destination) {
        request = Request(destination: destination, number: (request?.number ?? 0) + 1)
    }
}
