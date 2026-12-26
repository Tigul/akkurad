// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BikeKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "BikeKit", targets: ["BikeKit"])],
    targets: [
        .target(name: "BikeKit"),
        .testTarget(name: "BikeKitTests", dependencies: ["BikeKit"]),
    ]
)
