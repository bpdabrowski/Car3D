/// What to show beside each tire. Left is the driver's side.
///
/// The text is shown as it is, and so is the status: units, rounding and what counts as low are up
/// to the app.
public struct TirePressures: Equatable, Sendable {
    public var frontLeft: TirePressure
    public var frontRight: TirePressure
    public var rearLeft: TirePressure
    public var rearRight: TirePressure

    public init(frontLeft: TirePressure, frontRight: TirePressure, rearLeft: TirePressure, rearRight: TirePressure) {
        self.frontLeft = frontLeft
        self.frontRight = frontRight
        self.rearLeft = rearLeft
        self.rearRight = rearRight
    }
}

public struct TirePressure: Equatable, Sendable {
    public enum Status: Sendable {
        /// Green.
        case normal
        /// Makes the tire glow amber, and puts a warning sign on its label.
        case low
    }

    /// Best kept short, like "36" or "36 psi".
    public var text: String
    public var status: Status

    public init(_ text: String, status: Status = .normal) {
        self.text = text
        self.status = status
    }
}

extension TirePressures {
    /// For VoiceOver.
    var spoken: String {
        [("front left", frontLeft), ("front right", frontRight), ("rear left", rearLeft), ("rear right", rearRight)]
            .map { "\($0) tire \($1.text)\($1.status == .low ? ", low" : "")" }
            .joined(separator: ", ")
    }
}
