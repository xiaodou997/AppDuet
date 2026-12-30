// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DualMac",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "DualMac", targets: ["DualMac"])],
    targets: [
        .target(name: "DualCore"),
        .executableTarget(name: "DualMac", dependencies: ["DualCore"]),
        .testTarget(name: "DualCoreTests", dependencies: ["DualCore"])
    ]
)
