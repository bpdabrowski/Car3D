// swift-tools-version: 6.0
import PackageDescription

// Lets apps add Car3D by this repository's URL. The demo app uses Car3D/Package.swift as a local
// package instead. Both build the same sources, so keep the two in step.
let package = Package(
    name: "Car3D",
    platforms: [.iOS(.v18)],
    products: [.library(name: "Car3D", targets: ["Car3D"])],
    targets: [
        .target(name: "Car3D", path: "Car3D/Sources/Car3D", resources: [.process("Resources")])
    ]
)
