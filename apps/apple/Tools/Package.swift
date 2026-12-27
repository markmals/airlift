// swift-tools-version: 6.4

import PackageDescription

// Host-side tooling for the Apple apps: the iPhone simulator to test on, release orchestration
// and the Homebrew cask. Mise runs it with
// `swift run --package-path apps/apple/Tools apple-tools <command>`. Nothing here ships in the
// apps.
let package = Package(
    name: "AppleTools",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "apple-tools", targets: ["apple-tools"])
    ],
    targets: [
        .target(name: "AppleToolsCore", swiftSettings: [.treatAllWarnings(as: .error)]),
        .executableTarget(
            name: "apple-tools",
            dependencies: ["AppleToolsCore"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AppleToolsCoreTests",
            dependencies: ["AppleToolsCore"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ],
    swiftLanguageModes: [.v6]
)
