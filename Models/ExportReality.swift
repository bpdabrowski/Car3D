// Converts a USDZ model to a .reality file, which RealityKit loads several times faster.
// Run it on a Mac with macOS 15 or later:
//
//     swift Models/ExportReality.swift Models/MachE.usdz Car3D/Sources/Car3D/Resources/MachE.reality

import Foundation
import RealityKit

guard CommandLine.arguments.count == 3 else {
    print("Usage: swift ExportReality.swift <model.usdz> <output.reality>")
    exit(1)
}
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])

Task { @MainActor in
    do {
        let model = try await Entity(contentsOf: source)
        try await model.write(to: output)
        print("Wrote \(output.path)")
        exit(0)
    } catch {
        print("Couldn't convert \(source.lastPathComponent): \(error)")
        exit(1)
    }
}
RunLoop.main.run()
