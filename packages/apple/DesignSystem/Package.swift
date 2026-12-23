// swift-tools-version: 6.4

import PackageDescription

// Shared spacing for the AppKit adapters.
let package = Package(
    name: "DesignSystem",
    platforms: [.macOS(.v27)],
    products: [
        .library(name: "DesignSystem", targets: ["DesignSystem"])
    ],
    targets: [
        .target(name: "DesignSystem", swiftSettings: [.treatAllWarnings(as: .error)])
    ],
    swiftLanguageModes: [.v6]
)
