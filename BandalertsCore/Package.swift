// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BandalertsCore",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "BandalertsCore", targets: ["BandalertsCore"]),
    ],
    targets: [
        .target(name: "BandalertsCore"),
        .testTarget(
            name: "BandalertsCoreTests",
            dependencies: ["BandalertsCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
