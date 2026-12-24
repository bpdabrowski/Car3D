/// What the charger is doing.
public enum ChargeState: CaseIterable, Sendable {
    /// The plug hangs in its holder on the charger. The charger itself only shows while something
    /// asks for it: see `DefaultView.charging`.
    case unplugged
    /// The plug is in the car, but no electricity flows: the cord is dark.
    case pluggedIn
    /// Pulses of neon light run along the cord to the car.
    case charging
}

/// Where the car is shown from while no `CarAngle` is chosen.
public enum DefaultView: Sendable {
    /// The three-quarter view, or the charger's view while the car is plugged in.
    case automatic
    /// Always the charger's view, with the charger there even when the car is unplugged. For a
    /// screen about energy, for example.
    case charging
}

extension ChargeState {
    /// For VoiceOver. Nil if there is nothing to say.
    var spoken: String? {
        switch self {
        case .unplugged: nil
        case .pluggedIn: "plugged in"
        case .charging: "charging"
        }
    }
}
