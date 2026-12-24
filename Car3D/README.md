# Car3D

The 3D Mustang Mach-E as a SwiftUI view for any app on iOS 18 or later. It has no buttons: it shows
the state it is given, and animates when that changes.

## Adding it to an app

1. In Xcode, choose File > Add Package Dependencies, enter
   `https://github.com/bpdabrowski/Car3D`, and add the `Car3D` library to the app's target.
2. Put the view on a screen, and pass it the state the app already has:

```swift
import Car3D

CarView(isStarted: car.isRunning, isCharging: car.isCharging)
    .frame(height: 320)
    .background(.black)
```

If the app lists its packages in a `Package.swift`:

```swift
.package(url: "https://github.com/bpdabrowski/Car3D", exact: "0.2.0")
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
| `isCharging` | Brings the charger in, plugs it in, and moves the camera there. If it is true from the start, the car appears already plugged in. |
| `paint` | Black if left out. For another colour, pass one such as `.grabberBlue`. The package has no colour picker: the one in the demo app is built from `PaintColor.all`. You can also make your own: `PaintColor` is `Decodable`, so it can come from a server. |
| `tires` | The pressures to show beside the tires, or nil for none. When they appear, the camera goes overhead, where all four can be seen. |
| `angle` | A binding to turn the car: `.front`, `.rear`, `.driverSide`, `.passengerSide`, `.top`, `.chargePort`, or nil for the default: a low three-quarter view from the passenger's side, or the charger while the car charges. What it holds at the start is where the car starts. Goes back to nil when the user drags the car. |

`paint`, `tires` and `angle` are optional. `ContentView.swift` in the MachEViewer app uses them all.

### Tire pressures

```swift
CarView(
    isStarted: car.isRunning,
    isCharging: car.isCharging,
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

The positions of the lamps, the paint, the charge port and the wheels are measured on this `MachE.usdz`, so a
different car model needs its own: see `Lamp.swift`, `Car.swift`, `ChargePort.swift`
and `TireIndicators.swift`.
