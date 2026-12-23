// swift-tools-version: 6.4

import PackageDescription

// Shared spacing for the AppKit and UIKit adapters.
let package = Package(
    name: "DesignSystem",
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [
        .library(name: "DesignSystem", targets: ["DesignSystem"])
    ],
    targets: [
        .target(name: "DesignSystem", swiftSettings: [.treatAllWarnings(as: .error)])
    ],
    swiftLanguageModes: [.v6]
)
