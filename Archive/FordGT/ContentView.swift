import RealityKit
import SwiftUI

struct ContentView: View {
    @State private var scene = CarScene()
    @State private var loadError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 0) {
            Text(Car.title)
                .font(.title2.weight(.semibold))
                .padding(.top, 12)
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
        .sensoryFeedback(.impact, trigger: scene.isStarted)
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
        // Light on the ground runs to the sides of the screen, and fades out above the buttons.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
            }
        }
        .ignoresSafeArea(edges: .horizontal)
        .accessibilityLabel("3D model of a \(Car.title)")
        .accessibilityValue(scene.selection?.title ?? "Three-quarter view")
    }

    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            HStack {
                ForEach(VehicleView.allCases) { button(for: $0) }
                startStopButton
            }
        } else {
            VStack {
                HStack { button(for: .front); button(for: .rear) }
                HStack { button(for: .driverSide); button(for: .passengerSide) }
                HStack { button(for: .chargePort, icon: "bolt.fill"); startStopButton }
            }
            .frame(maxWidth: 520)
        }
    }

    private func button(for view: VehicleView, icon: String? = nil) -> some View {
        let isSelected = scene.selection == view
        return Button {
            scene.show(view)
        } label: {
            label(view.title, icon: icon, fill: isSelected ? .accentColor : nil)
        }
        .buttonStyle(.plain)
        .disabled(!view.isAvailable)
        .opacity(view.isAvailable ? 1 : 0.4)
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

    /// Translucent, unless given a fill colour.
    private func label(_ title: String, icon: String?, fill: Color?) -> some View {
        HStack {
            if let icon { Image(systemName: icon) }
            Text(title).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(.white)
        .background(fill ?? .white.opacity(0.16), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }
}

#Preview {
    ContentView()
}
