import Foundation
import simd

/// Builds the detailed Mach-E and writes it as USD. Run it through `export-usdz.sh`.
@main
enum ExportMachE {
    static func main() throws {
        let exterior = Exterior()
        let car = Part(name: "MachE", children: exterior.parts + [Interior.part] + Wheels.parts)
        try USDWriter.write(car, to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Triangles: \(triangles(in: car))")
        if CommandLine.arguments.contains("--parts") { report(car) }
    }

    private static func triangles(in part: Part) -> Int {
        (part.mesh?.indices.count ?? 0) / 3 + part.children.map(triangles).reduce(0, +)
    }

    private static func report(_ part: Part) {
        for child in part.children { print("  \(child.name): \(triangles(in: child))"); if child.name == "Body" { report(child) } }
    }
}

/// Everything the car is made of. To repaint the car, change `paint`.
enum Finish {
    static let paint = Material(name: "Paint", color: [0.035, 0.036, 0.040], roughness: 0.22, metallic: 0.25, clearcoat: 1)

    static let tint = Material(name: "Glass", color: [0.05, 0.07, 0.07], roughness: 0.04, clearcoat: 1, opacity: 0.5)
    static let privacy = Material(name: "PrivacyGlass", color: [0.03, 0.035, 0.035], roughness: 0.04, clearcoat: 1, opacity: 0.78)
    static let lens = Material(name: "Lens", color: [0.6, 0.65, 0.7], roughness: 0.03, clearcoat: 1, opacity: 0.12)
    static let roofGlass = Material(name: "RoofGlass", color: [0.015, 0.015, 0.018], roughness: 0.06, clearcoat: 1)
    static let gloss = Material(name: "GlossBlack", color: [0.03, 0.03, 0.03], roughness: 0.18, clearcoat: 0.8)
    static let satin = Material(name: "SatinBlack", color: [0.10, 0.10, 0.105], roughness: 0.45, metallic: 0.2)
    static let mesh = Material(name: "GrilleBars", color: [0.30, 0.30, 0.31], roughness: 0.35, metallic: 0.5)
    static let plastic = Material(name: "BlackPlastic", color: [0.09, 0.09, 0.09], roughness: 0.65)
    static let dark = Material(name: "Shadow", color: [0.02, 0.02, 0.02], roughness: 0.95)
    static let rubber = Material(name: "Rubber", color: [0.08, 0.08, 0.08], roughness: 0.8)
    static let wheel = Material(name: "WheelBlack", color: [0.07, 0.07, 0.075], roughness: 0.25, metallic: 0.4, clearcoat: 0.6)
    static let chrome = Material(name: "Chrome", color: [0.88, 0.88, 0.9], roughness: 0.12, metallic: 1)
    static let steel = Material(name: "Steel", color: [0.55, 0.55, 0.56], roughness: 0.35, metallic: 0.9)
    static let seat = Material(name: "Seat", color: [0.20, 0.20, 0.21], roughness: 0.75)
    static let copper = Material(name: "Copper", color: [0.85, 0.55, 0.35], roughness: 0.3, metallic: 1)
    static let plate = Material(name: "Plate", color: [0.42, 0.42, 0.43], roughness: 0.5, metallic: 0.3)

    static let headlight = Material(name: "Headlight", color: [0.9, 0.95, 1], roughness: 0.2, glow: [0.95, 0.98, 1])
    static let taillight = Material(name: "Taillight", color: [0.8, 0.05, 0.05], roughness: 0.2, glow: [0.85, 0.08, 0.06])
    static let reflector = Material(name: "Reflector", color: [0.55, 0.03, 0.04], roughness: 0.25, clearcoat: 1, glow: [0.25, 0, 0])
    static let amber = Material(name: "Amber", color: [0.95, 0.42, 0.08], roughness: 0.25, clearcoat: 1, glow: [0.45, 0.16, 0])
    static let screen = Material(name: "Screen", color: [0.05, 0.1, 0.16], roughness: 0.1, glow: [0.12, 0.32, 0.5])
    static let chargeLight = Material(name: "ChargeLight", color: [0.1, 0.75, 1], roughness: 0.2, glow: [0.1, 0.8, 1])
}
