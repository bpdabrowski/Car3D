import Foundation
import simd

enum Interior {
    static let part: Part = {
        let box = Solids.roundedBox
        var trim = box([1.44, 0.26, 0.42], 0.08, 3).moved(to: [0, 0.965, 0.70])      // dashboard
        trim.append(box([1.30, 0.06, 0.26], 0.028, 3).moved(to: [0, 1.040, 0.79]))
        trim.append(box([0.22, 0.24, 1.00], 0.05, 3).moved(to: [0, 0.64, 0.05]))     // console
        trim.append(box([1.36, 0.10, 0.62], 0.03, 3).moved(to: [0, 0.98, -1.60]))    // cargo cover
        trim.append(Solids.box(x: 0.80, y: 0.25...0.50, z: -1.06...1.06))
        for side in [Float(1), -1] {                                                // door tops
            trim.append(box([0.07, 0.30, 1.95], 0.03, 3).moved(to: [side * 0.835, 0.93, -0.25]))
        }

        // Backs of the two displays, seen through the windshield.
        trim.append(box([0.24, 0.34, 0.016], 0.007, 2).tilted(0.12).moved(to: [0, 1.0, 0.483]))
        trim.append(box([0.26, 0.10, 0.016], 0.006, 2).tilted(0.12).moved(to: [0.38, 1.13, 0.513]))

        var seats = SurfaceMesh()
        for x in [Float(0.38), -0.38] {
            seats.append(box([0.50, 0.17, 0.52], 0.07, 3).moved(to: [x, 0.68, 0.02]))
            seats.append(box([0.48, 0.66, 0.15], 0.07, 3).tilted(-0.26).moved(to: [x, 0.99, -0.31]))
            seats.append(box([0.27, 0.18, 0.10], 0.045, 3).tilted(-0.12).moved(to: [x, 1.355, -0.41]))
        }
        seats.append(box([1.26, 0.17, 0.48], 0.07, 3).moved(to: [0, 0.68, -0.86]))
        seats.append(box([1.26, 0.60, 0.15], 0.07, 3).tilted(-0.3).moved(to: [0, 0.95, -1.17]))
        for x in [Float(0.40), 0, -0.40] {
            seats.append(box([0.24, 0.13, 0.09], 0.04, 3).tilted(-0.2).moved(to: [x, 1.265, -1.265]))
        }

        var steering = Solids.torus(radius: 0.18, thickness: 0.015)
        steering.append(box([0.15, 0.09, 0.04], 0.018, 3))
        steering.append(box([0.34, 0.03, 0.018], 0.008, 3))

        return Part(name: "Interior", children: [
            Part(name: "InteriorTrim", mesh: trim, material: Finish.plastic),
            Part(name: "Seats", mesh: seats, material: Finish.seat),
            Part(name: "SteeringWheel", mesh: steering.tilted(0.38).moved(to: [0.38, 1.06, 0.36]), material: Finish.gloss),
            Part(name: "Touchscreen", mesh: box([0.23, 0.33, 0.016], 0.007, 2).tilted(0.12).moved(to: [0, 1.0, 0.47]), material: Finish.screen),
            Part(name: "DriverDisplay", mesh: box([0.25, 0.09, 0.014], 0.006, 2).tilted(0.12).moved(to: [0.38, 1.13, 0.50]), material: Finish.screen),
        ])
    }()
}
