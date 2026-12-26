// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RadProtokoll",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "RadProtokoll", targets: ["RadProtokoll"])],
    targets: [
        .target(name: "RadProtokoll"),
        .testTarget(name: "RadProtokollTests", dependencies: ["RadProtokoll"]),
    ]
)
