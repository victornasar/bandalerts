// swift-tools-version: 6.0
import PackageDescription

/// Band Alerts without Xcode: `swift build` + `scripts/build-app.sh`.
/// Money logic stays in the nested `BandalertsCore` package (`cd BandalertsCore && swift test`).
let package = Package(
    name: "bandalerts",
    // macOS 27 SDK's SwiftUI turns @State into macros whose plugin ships only with Xcode.
    // Pin the package to 26 so Command Line Tools alone can build the app.
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "BandAlerts", targets: ["BandAlerts"]),
    ],
    dependencies: [
        .package(path: "BandalertsCore"),
    ],
    targets: [
        .executableTarget(
            name: "BandAlerts",
            dependencies: [
                .product(name: "BandalertsCore", package: "BandalertsCore"),
            ],
            path: "App",
            exclude: [
                "Assets.xcassets",
                "BandAlerts.entitlements",
                "Info.plist",
            ],
            resources: [
                .copy("Resources"),
            ]
        ),
    ]
)
