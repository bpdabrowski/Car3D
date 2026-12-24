import RealityKit
import SwiftUI

struct ContentView: View {
    @State private var scene = CarScene()
    @State private var loadError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            header
            car
            controls
                .padding(.horizontal)
                .padding(.bottom, 12)
        }
        .background {
            LinearGradient(colors: [Color(white: 0.03), Color(white: 0.17)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .onChange(of: reduceMotion, initial: true) { scene.reduceMotion = reduceMotion }
        .sensoryFeedback(.selection, trigger: scene.selection) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: scene.paint)
        .sensoryFeedback(.impact, trigger: scene.isStarted)
        .sensoryFeedback(.impact, trigger: scene.isCharging)
    }

    @ViewBuilder
    private var header: some View {
        let title = Text(Car.title).font(.title2.weight(.semibold))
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
                Text(scene.paint.name)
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
            ForEach(PaintColor.all) { paint in
                let isSelected = scene.paint == paint
                Button {
                    scene.paint = paint
                } label: {
                    Circle()
                        .fill(Color(paint.uiColor))
                        .stroke(.white.opacity(0.35), lineWidth: 1)
                        .frame(width: 26, height: 26)
                        .padding(4)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 2).opacity(isSelected ? 1 : 0) }
                        .frame(width: swatchWidth, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paint.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Color")
    }

    private var car: some View {
        RealityView { content in
            do {
                try await scene.build(in: &content)
            } catch {
                loadError = error.localizedDescription
            }
        } placeholder: {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { scene.viewportSize = $0 }
        .gesture(
            DragGesture()
                .onChanged { scene.drag(by: $0.translation.width) }
                .onEnded { _ in scene.endDrag() }
        )
        .overlay {
            if let loadError {
                ContentUnavailableView("Couldn't Load the Car", systemImage: "car", description: Text(loadError))
            }
        }
        // Light on the ground runs to the sides of the screen, and fades out at the top and bottom.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
            }
        }
        .ignoresSafeArea(edges: .horizontal)
        .accessibilityLabel("3D model of a \(scene.paint.name) \(Car.title)")
        .accessibilityValue((scene.selection?.title ?? "Three-quarter view") + (scene.isCharging ? ", charging" : ""))
    }

    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            HStack {
                ForEach(VehicleView.allCases) { button(for: $0) }
                chargingButton
                startStopButton
            }
        } else {
            VStack {
                HStack { button(for: .front); button(for: .rear) }
                HStack { button(for: .driverSide); button(for: .passengerSide) }
                HStack { button(for: .top); button(for: .chargePort) }
                HStack { chargingButton; startStopButton }
            }
            .frame(maxWidth: 520)
        }
    }

    private func button(for view: VehicleView) -> some View {
        let isSelected = scene.selection == view
        return Button {
            scene.show(view)
        } label: {
            label(view.title, icon: nil, fill: isSelected ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Starts the car, which turns its headlights and taillights on, or stops it.
    private var startStopButton: some View {
        Button {
            scene.toggleStarted()
        } label: {
            label(scene.isStarted ? "Stop" : "Start", icon: "power", fill: scene.isStarted ? .red : nil)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Turns the headlights and taillights \(scene.isStarted ? "off" : "on")")
    }

    /// Plugs the car into the charger, or unplugs it.
    private var chargingButton: some View {
        Button {
            scene.toggleCharging()
        } label: {
            label("Charging", icon: "bolt.fill", fill: scene.isCharging ? Self.neon : nil, text: scene.isCharging ? .black : .white)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(scene.isCharging ? "On" : "Off")
    }

    private static let neon = Color(red: ChargingStation.neon.x, green: ChargingStation.neon.y, blue: ChargingStation.neon.z)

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
        .padding(.horizontal, isCompact ? 4 : 8)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(text)
        .background(fill ?? .white.opacity(0.16), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }
}

#Preview {
    ContentView()
}
