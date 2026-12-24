import Car3D
import SwiftUI

/// A demo of `CarView`, with buttons to try everything it can do. In a real app the state comes from
/// the car, and the buttons are the app's own.
struct ContentView: View {
    @State private var isStarted = false
    @State private var charge = ChargeState.unplugged
    /// Stands for being on an app's energy tab, where the car is shown at the charger.
    @State private var isOnEnergyTab = false
    @State private var paint = PaintColor.cyberOrange
    @State private var showsTires = false
    @State private var showsAlerts = false
    /// The warning whose screen is open.
    @State private var openWarning: CarWarning?
    @State private var angle: CarAngle?
    @State private var camera = CarCamera()
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        NavigationStack {
            viewer
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(item: $openWarning) { WarningDetails(warning: $0) }
        }
        .preferredColorScheme(.dark)
    }

    private var viewer: some View {
        VStack(spacing: 0) {
            header
            CarView(
                isStarted: isStarted, charge: charge, defaultView: isOnEnergyTab ? .charging : .automatic, paint: paint,
                tires: showsTires ? Self.sampleTires : nil, warnings: showsAlerts ? Self.sampleWarnings : [], angle: $angle,
                camera: camera, onOpenWarning: { openWarning = $0 }
            )
                .ignoresSafeArea(edges: .horizontal)
                .overlay(alignment: .bottomTrailing) { resetButtons }
            controls
                .padding(.horizontal)
                .padding(.bottom, 12)
        }
        .background {
            LinearGradient(colors: [Color(white: 0.03), Color(white: 0.17)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .sensoryFeedback(.selection, trigger: angle) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: paint)
        .sensoryFeedback(.impact, trigger: isStarted)
        .sensoryFeedback(.impact, trigger: charge)
        .sensoryFeedback(.selection, trigger: isOnEnergyTab)
        .sensoryFeedback(.selection, trigger: showsTires)
        .sensoryFeedback(.warning, trigger: showsAlerts) { _, new in new }
    }

    @ViewBuilder
    private var header: some View {
        let title = Text("Mustang Mach-E GT").font(.title2.weight(.semibold))
        if verticalSizeClass == .compact {
            HStack {
                title.lineLimit(1)
                Spacer()
                colorPicker(swatchWidth: 40)
            }
            .padding(.horizontal)
        } else {
            VStack(spacing: 2) {
                title
                Text(paint.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                colorPicker(swatchWidth: 46)
                    .padding(.top, 6)
            }
            .padding(.top, 12)
        }
    }

    /// A swatch for each paint, with a ring round the one the car has.
    private func colorPicker(swatchWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(PaintColor.all) { swatch in
                let isSelected = paint == swatch
                Button {
                    paint = swatch
                } label: {
                    Circle()
                        .fill(Color(swatch.uiColor))
                        .stroke(.white.opacity(0.35), lineWidth: 1)
                        .frame(width: 26, height: 26)
                        .padding(4)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 2).opacity(isSelected ? 1 : 0) }
                        .frame(width: swatchWidth, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(swatch.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Color")
    }

    /// Take the camera back to the default view, or to the charger.
    private var resetButtons: some View {
        HStack {
            resetButton("Reset View", icon: "arrow.counterclockwise") { camera.reset() }
            resetButton("Reset to Charging", icon: "ev.charger") { camera.resetToCharging() }
        }
        .padding(.trailing)
        .padding(.bottom, 8)
    }

    private func resetButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.16), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 5) {
                ForEach(CarAngle.allCases) { button(for: $0) }
                tiresButton
                alertsButton
                energyButton
                chargeMenu
                startStopButton
            }
        } else {
            VStack {
                HStack { button(for: .front); button(for: .rear) }
                HStack { button(for: .driverSide); button(for: .passengerSide) }
                HStack { button(for: .top); button(for: .chargePort) }
                HStack { tiresButton; alertsButton; energyButton; startStopButton }
                HStack { ForEach(ChargeState.allCases, id: \.self) { button(for: $0) } }
            }
            .frame(maxWidth: 520)
        }
    }

    private func button(for side: CarAngle) -> some View {
        let isSelected = angle == side
        return Button {
            angle = side
        } label: {
            label(side.title, icon: nil, fill: isSelected ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Starts the car, which turns its headlights and taillights on, or stops it.
    private var startStopButton: some View {
        Button {
            isStarted.toggle()
        } label: {
            label(isStarted ? "Stop" : "Start", icon: "power", fill: isStarted ? .red : nil)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Turns the headlights and taillights \(isStarted ? "off" : "on")")
    }

    /// Makes the charger's view the default, or goes back to the usual one.
    private var energyButton: some View {
        Button {
            isOnEnergyTab.toggle()
        } label: {
            label("Energy", icon: nil, fill: isOnEnergyTab ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOnEnergyTab ? "On" : "Off")
    }

    /// Unplugs the car, plugs it in, or charges it.
    private func button(for state: ChargeState) -> some View {
        let isSelected = charge == state
        return Button {
            charge = state
        } label: {
            chargeLabel(state, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The same choice for landscape, which has no room for three more buttons.
    private var chargeMenu: some View {
        Menu {
            Picker("Charger", selection: $charge) {
                ForEach(ChargeState.allCases, id: \.self) { Text(Self.title(of: $0)) }
            }
        } label: {
            chargeLabel(charge, isSelected: charge != .unplugged)
        }
        .buttonStyle(.plain)
    }

    private func chargeLabel(_ state: ChargeState, isSelected: Bool) -> some View {
        let isNeon = isSelected && state == .charging
        return label(
            Self.title(of: state), icon: state == .charging ? "bolt.fill" : nil,
            fill: isNeon ? Self.neon : isSelected ? .accentColor : nil, text: isNeon ? .black : .white)
    }

    private static func title(of state: ChargeState) -> String {
        switch state {
        case .unplugged: "Unplugged"
        case .pluggedIn: "Plugged In"
        case .charging: "Charging"
        }
    }

    /// Shows or hides the tire pressures.
    private var tiresButton: some View {
        Button {
            showsTires.toggle()
        } label: {
            label("Tires", icon: nil, fill: showsTires ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(showsTires ? "On" : "Off")
    }

    private static let sampleTires = TirePressures(
        frontLeft: TirePressure("36"), frontRight: TirePressure("35"),
        rearLeft: TirePressure("28", status: .low), rearRight: TirePressure("36"))

    /// Shows or hides the warnings around the car.
    private var alertsButton: some View {
        Button {
            showsAlerts.toggle()
        } label: {
            label("Alerts", icon: nil, fill: showsAlerts ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(showsAlerts ? "On" : "Off")
    }

    private static let sampleWarnings = [
        CarWarning(
            "Pre-Collision Assist Not Available", detail: "A sensor at the front may be blocked.",
            severity: .warning, zone: .front),
        CarWarning(
            "Charging System Malfunction", detail: "The car may charge slowly or not at all.",
            severity: .warning, zone: .chargePort),
        CarWarning(
            "Airbag System Fault", detail: "The airbags may not work in a crash.",
            severity: .critical, zone: .driverWindow),
    ]

    /// The colour of the electricity in the cord.
    private static let neon = Color(red: 0.76, green: 1, blue: 0.04)

    /// Translucent, unless given a fill colour. In landscape all the buttons share one row, so the
    /// text is small and wraps between words.
    private func label(_ title: String, icon: String?, fill: Color?, text: Color = .white) -> some View {
        let isCompact = verticalSizeClass == .compact
        return HStack(spacing: isCompact ? 4 : nil) {
            if let icon { Image(systemName: icon) }
            // A line for each word, as a long one would otherwise be split rather than shrunk.
            Text(isCompact ? title.replacingOccurrences(of: " ", with: "\n") : title)
                .lineLimit(isCompact && title.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
        }
        .font((isCompact ? Font.caption : .body).weight(.medium))
        .padding(.horizontal, isCompact ? 2 : 8)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(text)
        .background(fill ?? .white.opacity(0.16), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }
}

/// Stands for the app's own screen about an alert.
private struct WarningDetails: View {
    let warning: CarWarning

    var body: some View {
        let isCritical = warning.severity == .critical
        ContentUnavailableView {
            Label {
                Text(warning.title)
            } icon: {
                Image(systemName: isCritical ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(isCritical ? .red : .yellow)
            }
        } description: {
            if let detail = warning.detail { Text(detail) }
        }
        .navigationTitle("Alert")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    ContentView()
}
