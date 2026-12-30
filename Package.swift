// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AppDuet",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "DualMac", targets: ["DualMac"])],
    targets: [
        .target(name: "DualCore", resources: [.process("Resources")]),
        .executableTarget(name: "DualMac", dependencies: ["DualCore"]),
        .testTarget(name: "DualCoreTests", dependencies: ["DualCore"])
    ]
)
