// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Rackside",
    platforms: [.macOS("15.0")],
    products: [
        .executable(name: "Rackside", targets: ["Rackside"]),
        .library(name: "RacksideCore", targets: ["RacksideCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/orlandos-nl/Citadel.git", from: "0.9.2"),
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.5"),
        .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.6.0"),
    ],
    targets: [
        // Models, parsers and remote command definitions. No UI, no networking: unit-testable.
        .target(name: "RacksideCore"),
        .executableTarget(
            name: "Rackside",
            dependencies: [
                "RacksideCore",
                .product(name: "Citadel", package: "Citadel"),
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "Sparkle", package: "Sparkle"),
            ]
        ),
        .testTarget(name: "RacksideCoreTests", dependencies: ["RacksideCore"]),
        // Talks to a real server; skipped unless RACKSIDE_LIVE=1. See dev/test-server.
        .testTarget(name: "RacksideLiveTests", dependencies: ["Rackside", "RacksideCore"]),
    ]
)
