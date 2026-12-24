// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Car3D",
    platforms: [.iOS(.v18)],
    products: [.library(name: "Car3D", targets: ["Car3D"])],
    targets: [.target(name: "Car3D", resources: [.process("Resources")])]
)
