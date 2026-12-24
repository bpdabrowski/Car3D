import RealityKit
import SwiftUI

/// The car in 3D. It has no buttons of its own: it shows whatever state it is given, and animates
/// when that changes.
///
///     CarView(isStarted: car.isRunning, isCharging: car.isCharging, angle: $angle)
///
/// The background is clear. The glow of the lights and the cord looks best over something dark.
public struct CarView: View {
    private let isStarted: Bool
    private let isCharging: Bool
    private let paint: PaintColor
    private let tires: TirePressures?
    @Binding private var angle: CarAngle?

    @State private var scene = CarScene()
    @State private var loadError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - isStarted: Turns the headlights and taillights on.
    ///   - isCharging: Brings the charger in and plugs it into the car. The camera goes there too.
    ///     If this is already true when the view appears, the car is plugged in from the start.
    ///   - paint: The colour of the car. Black if left out.
    ///   - tires: The pressures to show beside the tires, or nil for none. When they appear, the
    ///     camera goes overhead, where all four can be seen.
    ///   - angle: Set this to turn the car, or to nil for the three-quarter view, which is the
    ///     charger's view while the car charges. It becomes nil by
    ///     itself when the user drags the car, or when the camera goes to the charger, and `.top`
    ///     when it goes overhead for the tires. Leave it out
    ///     if the app has no buttons for this.
    public init(
        isStarted: Bool, isCharging: Bool, paint: PaintColor = .shadowBlack, tires: TirePressures? = nil,
        angle: Binding<CarAngle?> = .constant(nil)
    ) {
        self.isStarted = isStarted
        self.isCharging = isCharging
        self.paint = paint
        self.tires = tires
        _angle = angle
    }

    public var body: some View {
        model
            .onChange(of: reduceMotion, initial: true) { scene.reduceMotion = reduceMotion }
            .onChange(of: paint, initial: true) { scene.paint = paint }
            .onChange(of: isStarted, initial: true) { scene.isStarted = isStarted }
            .onChange(of: isCharging, initial: true) { scene.setCharging(isCharging) }
            .onChange(of: tires, initial: true) { scene.setTires(tires) }
            // After the ones that move the camera: an angle given at the same time wins.
            .onChange(of: angle, initial: true) {
                if angle != scene.selection { scene.show(angle) }
            }
            .onChange(of: scene.selection) { angle = scene.selection }
    }

    private var model: some View {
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
        // Light on the ground fades out at the top and bottom of the view.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("3D model of a \(paint.name) \(Car.title)")
        .accessibilityValue(spokenState)
    }

    private var spokenState: String {
        let view = scene.selection?.title ?? "Three-quarter view"
        return [view, isCharging ? "charging" : nil, tires?.spoken].compactMap(\.self).joined(separator: ", ")
    }
}
