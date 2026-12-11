// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OtageiAR",
    platforms: [.iOS(.v17)],
    products: [.library(name: "OtageiARCore", targets: ["OtageiARCore"])],
    targets: [.target(name: "OtageiARCore")]
)
