import RealityKit
import SwiftUI

/// The car in 3D. It has no buttons of its own: it shows whatever state it is given, and animates
/// when that changes.
///
///     CarView(isStarted: car.isRunning, charge: car.chargeState, angle: $angle)
///
/// On a screen about energy, start with the charger in view, whether or not the car is plugged in:
///
///     CarView(isStarted: car.isRunning, charge: car.chargeState, defaultView: .charging)
///
/// The background is clear. The glow of the lights and the cord looks best over something dark.
public struct CarView: View {
    /// Height of the strips at the top and bottom where the view fades out.
    static let edgeFade: CGFloat = 18

    private let isStarted: Bool
    private let charge: ChargeState
    private let defaultView: DefaultView
    private let paint: PaintColor
    private let tires: TirePressures?
    private let warnings: [CarWarning]
    private let camera: CarCamera?
    private let onOpenWarning: ((CarWarning) -> Void)?
    @Binding private var angle: CarAngle?

    @State private var scene = CarScene()
    @State private var loadError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - isStarted: Turns the headlights and taillights on.
    ///   - charge: Whether the car is plugged in, and whether it is charging. Plugging it in brings
    ///     the charger in, and the camera goes there too. If the car is already plugged in when the
    ///     view appears, it is shown that way from the start.
    ///   - defaultView: Where the car is shown from while `angle` is nil. With `.charging` that is
    ///     the charger's view, and the charger is always there: while the car is unplugged, the plug
    ///     hangs on the charger. If this changes to `.charging`, the camera goes there.
    ///   - paint: The colour of the car. Black if left out.
    ///   - tires: The pressures to show beside the tires, or nil for none. When they appear, the
    ///     camera goes overhead, where all four can be seen.
    ///   - warnings: The alerts to show as signs around the car, each in its own zone. The camera
    ///     doesn't move to them. Tapping a sign opens a banner with the title and details.
    ///   - angle: Set this to turn the car, or to nil for the default view. It becomes nil by
    ///     itself when the user drags the car, or when the camera goes to the charger, and `.top`
    ///     when it goes overhead for the tires. Leave it out
    ///     if the app has no buttons for this.
    ///   - camera: For buttons that reset the view: see `CarCamera`.
    ///   - onOpenWarning: Called when the user taps the banner of a warning, for the app to show a
    ///     screen about it. Without this, banners only show their text.
    public init(
        isStarted: Bool, charge: ChargeState, defaultView: DefaultView = .automatic, paint: PaintColor = .shadowBlack,
        tires: TirePressures? = nil, warnings: [CarWarning] = [], angle: Binding<CarAngle?> = .constant(nil),
        camera: CarCamera? = nil, onOpenWarning: ((CarWarning) -> Void)? = nil
    ) {
        self.isStarted = isStarted
        self.charge = charge
        self.defaultView = defaultView
        self.paint = paint
        self.tires = tires
        self.warnings = warnings
        self.camera = camera
        self.onOpenWarning = onOpenWarning
        _angle = angle
    }

    /// For apps that only know whether the car is charging: when it isn't, it is shown unplugged.
    public init(
        isStarted: Bool, isCharging: Bool, defaultView: DefaultView = .automatic, paint: PaintColor = .shadowBlack,
        tires: TirePressures? = nil, warnings: [CarWarning] = [], angle: Binding<CarAngle?> = .constant(nil),
        camera: CarCamera? = nil, onOpenWarning: ((CarWarning) -> Void)? = nil
    ) {
        self.init(
            isStarted: isStarted, charge: isCharging ? .charging : .unplugged, defaultView: defaultView, paint: paint,
            tires: tires, warnings: warnings, angle: angle, camera: camera,
            onOpenWarning: onOpenWarning)
    }

    public var body: some View {
        model
            .onChange(of: reduceMotion, initial: true) { scene.reduceMotion = reduceMotion }
            .onChange(of: paint, initial: true) { scene.paint = paint }
            .onChange(of: isStarted, initial: true) { scene.isStarted = isStarted }
            .onChange(of: charge, initial: true) { scene.setCharge(charge) }
            .onChange(of: defaultView, initial: true) { scene.setDefaultView(defaultView) }
            .onChange(of: tires, initial: true) { scene.setTires(tires) }
            .onChange(of: onOpenWarning != nil, initial: true) { scene.bannersOpen = onOpenWarning != nil }
            .onChange(of: warnings, initial: true) { scene.setWarnings(warnings) }
            // After the ones that move the camera: an angle given at the same time wins.
            .onChange(of: angle, initial: true) {
                if angle != scene.selection { scene.show(angle) }
            }
            .onChange(of: scene.selection) { angle = scene.selection }
            .onChange(of: camera?.request) {
                if let request = camera?.request { scene.reset(to: request.destination) }
            }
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
        .gesture(
            SpatialTapGesture()
                .onEnded { if let warning = scene.tap(at: $0.location) { onOpenWarning?(warning) } },
            isEnabled: !warnings.isEmpty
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
                    .frame(height: Self.edgeFade)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.edgeFade)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("3D model of a \(paint.name) \(Car.title)")
        .accessibilityValue(spokenState)
        .accessibilityActions {
            if let onOpenWarning {
                ForEach(warnings, id: \.self) { warning in
                    Button(warning.title) { onOpenWarning(warning) }
                }
            }
        }
    }

    private var spokenState: String {
        let view = scene.selection?.title ?? (scene.isFramingCharger ? "Charger view" : "Three-quarter view")
        return ([view, charge.spoken, tires?.spoken].compactMap(\.self) + warnings.map(\.spoken)).joined(separator: ", ")
    }
}
