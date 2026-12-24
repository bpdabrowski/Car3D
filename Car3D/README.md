# Car3D

The 3D Mustang Mach-E as a SwiftUI view for any app on iOS 18 or later. It has no buttons: it shows
the state it is given, and animates when that changes.

## Adding it to an app

1. In Xcode, choose File > Add Package Dependencies, enter
   `https://github.com/bpdabrowski/Car3D`, and add the `Car3D` library to the app's target.
2. Put the view on a screen, and pass it the state the app already has:

```swift
import Car3D

CarView(isStarted: car.isRunning, charge: car.chargeState)
    .frame(height: 320)
    .background(.black)
```

If the app lists its packages in a `Package.swift`:

```swift
.package(url: "https://github.com/bpdabrowski/Car3D", exact: "0.4.0")
.product(name: "Car3D", package: "Car3D")
```

To work without the repository, copy this `Car3D` folder next to the app's project instead, and
choose Add Local.

The app's buttons stay as they are. They never talk to `CarView`: they change the app's state, and
the car follows.

Pass what the car reports, not which button was tapped. Then the car also reacts when charging
starts or stops without the app, and does nothing if a command fails.

## What it takes

| Parameter | What it does |
| --- | --- |
| `isStarted` | Turns the headlights and taillights on. |
| `charge` | `.unplugged`, `.pluggedIn` or `.charging`: see below. Plugging in brings the charger in and moves the camera there. If the car is plugged in from the start, it appears that way. |
| `defaultView` | Where the car is shown from while `angle` is nil. `.automatic`, if left out: a low three-quarter view from the passenger's side, or the charger while the car is plugged in. `.charging`: always the charger. |
| `paint` | Black if left out. For another colour, pass one such as `.grabberBlue`. The package has no colour picker: the one in the demo app is built from `PaintColor.all`. You can also make your own: `PaintColor` is `Decodable`, so it can come from a server. |
| `tires` | The pressures to show beside the tires, or nil for none. When they appear, the camera goes overhead, where all four can be seen. |
| `warnings` | The alerts to show as signs around the car: see below. None if left out. |
| `angle` | A binding to turn the car: `.front`, `.rear`, `.driverSide`, `.passengerSide`, `.top`, `.chargePort`, or nil for the default view. What it holds at the start is where the car starts. Goes back to nil when the user drags the car. |
| `camera` | A `CarCamera`, for buttons that reset the view: see below. |
| `onOpenWarning` | Called when the user taps the banner of a warning: see below. |

`defaultView`, `paint`, `tires`, `warnings`, `angle`, `camera` and `onOpenWarning` are optional. `ContentView.swift` in the MachEViewer app uses them all.

### Charging

| `charge` | What it shows |
| --- | --- |
| `.unplugged` | The plug hangs on the charger. The charger is only there with `defaultView: .charging`. |
| `.pluggedIn` | The plug is in the car, and the cord is dark. |
| `.charging` | The plug is in the car, and green pulses run along the cord. |

On a screen about energy, make the charger's view the default. The car then starts there in all
three states, and the plug moves between the charger and the car when the state changes:

```swift
CarView(isStarted: car.isRunning, charge: car.chargeState, defaultView: .charging)
```

If one `CarView` stays on screen while the user switches tabs, change it along with the tab, and the
camera goes to the charger and back:

```swift
CarView(isStarted: car.isRunning, charge: car.chargeState, defaultView: tab == .energy ? .charging : .automatic)
```

While the car is plugged in, `.automatic` shows the charger too.

A `CarView` in each tab works as well. Avoid showing more than two on screen at once: RealityKit then
sometimes draws the glow of the lights and the cord in white.

An app that only knows whether the car is charging can pass `isCharging: car.isCharging` instead of
`charge`.

### Resetting the view

Users can drag the car round. To let them go back with a button, make a `CarCamera`, pass it to the
view, and call it from the button:

```swift
@State private var camera = CarCamera()

CarView(isStarted: car.isRunning, charge: car.chargeState, camera: camera)
Button("Reset") { camera.reset() }
Button("Show Charger") { camera.resetToCharging() }
```

- `reset()` goes back to the default view: the `defaultView` of that `CarView`.
- `resetToCharging()` goes to the charger's view, whatever the default is. If the car is unplugged,
  the charger comes in, and stays until `reset()` or until `defaultView` changes.

Both also set `angle` back to nil. Give each `CarView` its own `CarCamera`.

### Tire pressures

```swift
CarView(
    isStarted: car.isRunning,
    charge: car.chargeState,
    tires: TirePressures(
        frontLeft: TirePressure("36 psi"),
        frontRight: TirePressure("35 psi"),
        rearLeft: TirePressure("28 psi", status: .low),
        rearRight: TirePressure("36 psi")
    )
)
```

The app decides the units, the wording and what counts as low: `CarView` shows the text as it is.
Normal pressures are green. A tire that is `.low` glows amber, and its label gets a warning sign.
Left is the driver's side.

Pass nil when the pressures shouldn't show, such as when the user leaves a tire screen. If they are
there from the start, the car appears in its usual view, with the labels of the tires that face the
user. Pass `angle` as well to choose the view yourself.

### Warnings

```swift
CarView(
    isStarted: car.isRunning,
    charge: car.chargeState,
    warnings: [
        CarWarning("Pre-Collision Assist Not Available", severity: .warning, zone: .front),
        CarWarning("Charging System Malfunction", severity: .warning, zone: .chargePort),
        CarWarning(
            "Airbag System Fault", detail: "The airbags may not work in a crash.",
            severity: .critical, zone: .driverWindow),
    ]
)
```

| `severity` | What it shows |
| --- | --- |
| `.warning` | A glowing yellow circle with an exclamation mark. |
| `.critical` | A glowing red triangle with an exclamation mark. |

| `zone` | Where the sign goes |
| --- | --- |
| `.front`, `.rear` | Just off the bumper. |
| `.hood`, `.roof` | Above it. |
| `.driverWindow`, `.passengerWindow` | Beside the front window. |
| `.chargePort` | Just above the port, on the driver's front fender. |

The app decides which zone an alert belongs to. Signs in the same zone stand side by side, in the
order of the list.

Signs are translucent, so the car shows through. They keep their size on the screen, and the car
never hides them: one on the far side is dimmed. The glow looks best over a dark background.

The camera doesn't move when signs appear, except to make room for them. Take a warning out of the
list when it is resolved, and its sign goes away.

#### Opening a screen about a warning

Tapping a sign opens a banner next to it, with the title and `detail`. Tapping the sign again, or
anywhere else on the car, closes it. Tapping the banner calls `onOpenWarning`, where the app goes to
a screen of its own:

```swift
@State private var openWarning: CarWarning?

NavigationStack {
    CarView(isStarted: car.isRunning, charge: car.chargeState, warnings: warnings, onOpenWarning: { openWarning = $0 })
        .navigationDestination(item: $openWarning) { AlertScreen(alertID: $0.id) }
}
```

`id` is the title, unless you pass one, such as the code the car reports:
`CarWarning("Airbag System Fault", id: "airbag", severity: .critical, zone: .driverWindow)`. Give each
warning its own.

Without `onOpenWarning`, banners still open, but have no arrow and lead nowhere. With VoiceOver, each
warning is an action of the car that calls `onOpenWarning` directly.

In a UIKit app, wrap it in a `UIHostingController`, and set its `rootView` again when the state changes.

## Changing the car model

The app ships `MachE.reality`, which RealityKit loads several times faster than a USDZ file. It is
made from `Models/MachE.usdz`, at the top of the repository. After changing that file, run this from
there, on a Mac with macOS 15 or later:

```sh
swift Models/ExportReality.swift Models/MachE.usdz Car3D/Sources/Car3D/Resources/MachE.reality
```

## Licences of the models

- `MachE.reality`, made from `MachE.usdz`: "2021 Ford Mustang Mach-E GT 4x" by Ddiaz Design, CC BY-NC-SA 4.0. **Not for
  commercial use**, credit the author, share changes under the same licence.
  https://sketchfab.com/3d-models/2021-ford-mustang-mach-e-gt-4x-98c3a8f248b44670834a37761afbd12c
- `Charger.usdz`: "EV Charger - Generic low poly" by LagzDesign, CC BY 4.0. Credit the author.
  https://sketchfab.com/3d-models/ev-charger-generic-low-poly-dd82fa534ef44037b840943a9c4f1fa7

The positions of the lamps, the paint, the charge port, the wheels and the zones for warnings are
measured on this `MachE.usdz`, so a different car model needs its own: see `Lamp.swift`, `Car.swift`, `ChargePort.swift`,
`TireIndicators.swift` and `WarningMarkers.swift`.
