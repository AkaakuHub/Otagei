// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Otagei",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "OtageiARCore", targets: ["OtageiARCore"]),
        .library(name: "OtageiMotion", targets: ["OtageiMotion"]),
    ],
    targets: [
        .target(name: "OtageiARCore", path: "shared/ar"),
        .target(
            name: "OtageiMotion", path: "shared/motion",
            exclude: ["web.mjs"], resources: [.process("Resources")]
        ),
    ]
)
