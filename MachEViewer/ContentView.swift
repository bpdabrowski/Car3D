import Car3D
import SwiftUI

/// A demo of `CarView`, with buttons to try everything it can do. In a real app the state comes from
/// the car, and the buttons are the app's own.
struct ContentView: View {
    @State private var isStarted = false
    @State private var isCharging = false
    @State private var paint = PaintColor.cyberOrange
    @State private var showsTires = false
    @State private var angle: CarAngle?
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            header
            CarView(
                isStarted: isStarted, isCharging: isCharging, paint: paint, tires: showsTires ? Self.sampleTires : nil,
                angle: $angle
            )
                .ignoresSafeArea(edges: .horizontal)
            controls
                .padding(.horizontal)
                .padding(.bottom, 12)
        }
        .background {
            LinearGradient(colors: [Color(white: 0.03), Color(white: 0.17)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: angle) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: paint)
        .sensoryFeedback(.impact, trigger: isStarted)
        .sensoryFeedback(.impact, trigger: isCharging)
        .sensoryFeedback(.selection, trigger: showsTires)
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

    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 5) {
                ForEach(CarAngle.allCases) { button(for: $0) }
                tiresButton
                chargingButton
                startStopButton
            }
        } else {
            VStack {
                HStack { button(for: .front); button(for: .rear) }
                HStack { button(for: .driverSide); button(for: .passengerSide) }
                HStack { button(for: .top); button(for: .chargePort) }
                HStack { tiresButton; chargingButton; startStopButton }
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

    /// Plugs the car into the charger, or unplugs it.
    private var chargingButton: some View {
        Button {
            isCharging.toggle()
        } label: {
            label("Charging", icon: "bolt.fill", fill: isCharging ? Self.neon : nil, text: isCharging ? .black : .white)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isCharging ? "On" : "Off")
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

    /// The colour of the electricity in the cord.
    private static let neon = Color(red: 0.76, green: 1, blue: 0.04)

    /// Translucent, unless given a fill colour. In landscape all the buttons share one row, so the
    /// text is small and wraps between words.
    private func label(_ title: String, icon: String?, fill: Color?, text: Color = .white) -> some View {
        let isCompact = verticalSizeClass == .compact
        return HStack(spacing: isCompact ? 4 : nil) {
            if let icon { Image(systemName: icon) }
            Text(title)
                .lineLimit(isCompact && title.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
        }
        .font((isCompact ? Font.footnote : .body).weight(.medium))
        .padding(.horizontal, isCompact ? 2 : 8)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(text)
        .background(fill ?? .white.opacity(0.16), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }
}

#Preview {
    ContentView()
}
