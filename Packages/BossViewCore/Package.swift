// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BossViewCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BossViewCore", targets: ["BossViewCore"])
    ],
    targets: [
        .target(name: "BossViewCore"),
        .testTarget(name: "BossViewCoreTests", dependencies: ["BossViewCore"]),
    ],
    swiftLanguageModes: [.v6]
)
