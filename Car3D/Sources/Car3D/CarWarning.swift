/// An alert to show on the car, such as "Airbag System Fault", as a sign near the part it is about.
///
/// Which alerts there are, how severe each one is and where it goes are up to the app.
public struct CarWarning: Hashable, Identifiable, Sendable {
    public enum Severity: Sendable {
        /// A yellow circle with an exclamation mark.
        case warning
        /// A red triangle with an exclamation mark.
        case critical
    }

    /// Where a sign can go. Signs in the same zone stand side by side.
    public enum Zone: String, CaseIterable, Sendable {
        /// Ahead of the front bumper.
        case front
        /// Behind the rear bumper.
        case rear
        case hood
        case roof
        case driverWindow
        case passengerWindow
        /// Just above the charge port, on the driver's front fender.
        case chargePort
    }

    /// For telling which alert the user opened. The title, unless the app gives it something of its own.
    public var id: String
    /// Shown when the user taps the sign, and read out by VoiceOver.
    public var title: String
    /// More about the alert, shown under the title. Best kept to a sentence.
    public var detail: String?
    public var severity: Severity
    public var zone: Zone

    public init(_ title: String, id: String? = nil, detail: String? = nil, severity: Severity, zone: Zone) {
        self.id = id ?? title
        self.title = title
        self.detail = detail
        self.severity = severity
        self.zone = zone
    }
}

extension CarWarning {
    /// For VoiceOver.
    var spoken: String {
        "\(severity == .critical ? "critical alert" : "warning"): " + [title, detail].compactMap(\.self).joined(separator: ", ")
    }
}
