// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BossViewRender",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BossViewRender", targets: ["BossViewRender"])
    ],
    dependencies: [
        .package(path: "../BossViewCore")
    ],
    targets: [
        .target(
            name: "BossViewRender",
            dependencies: [.product(name: "BossViewCore", package: "BossViewCore")]
        ),
        .testTarget(name: "BossViewRenderTests", dependencies: ["BossViewRender"]),
    ],
    swiftLanguageModes: [.v6]
)
