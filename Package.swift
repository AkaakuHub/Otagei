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
        .target(name: "OtageiARCore"),
        .target(name: "OtageiMotion", resources: [.process("Resources")]),
    ]
)
