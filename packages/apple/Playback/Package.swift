// swift-tools-version: 6.4

import PackageDescription

// The Playback feature: open a local video, publish it on the Mac's own HTTP server, and play
// the published URL, so an AirPlay receiver that refuses media stored on the Mac fetches it
// itself.
//
// Dependencies point one way: the AppKit adapter -> feature state and service contracts ->
// domain values. The media server is the concrete service. Only the adapter imports AppKit, and
// only the feature state imports Cider's UI-free `LatestTask`. The package is macOS-only, so no
// dependency or source file needs a platform condition.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "Playback",
    platforms: [.macOS(.v27)],
    products: [
        .library(name: "PlaybackDomain", targets: ["PlaybackDomain"]),
        .library(name: "PlaybackFeature", targets: ["PlaybackFeature"]),
        .library(name: "PlaybackServices", targets: ["PlaybackServices"]),
        .library(name: "PlaybackAppKit", targets: ["PlaybackAppKit"]),
        // Test doubles for this package's suites and the app's test bundle; never link it into
        // an app target.
        .library(name: "PlaybackTestSupport", targets: ["PlaybackTestSupport"]),
    ],
    dependencies: [
        .package(url: "https://github.com/proj-theseus/Cider", .upToNextMinor(from: "0.1.0")),
        .package(path: "../DesignSystem"),
    ],
    targets: [
        .target(name: "PlaybackDomain", swiftSettings: strict),
        .target(
            name: "PlaybackFeature",
            dependencies: [
                "PlaybackDomain",
                .product(name: "LatestTask", package: "Cider"),
            ],
            swiftSettings: strict
        ),
        .target(
            name: "PlaybackServices",
            dependencies: ["PlaybackDomain", "PlaybackFeature"],
            swiftSettings: strict
        ),
        .target(
            name: "PlaybackAppKit",
            dependencies: [
                "PlaybackDomain",
                "PlaybackFeature",
                "DesignSystem",
                .product(name: "CocoaObservation", package: "Cider"),
                .product(name: "Configurable", package: "Cider"),
                .product(name: "Layout", package: "Cider"),
            ],
            swiftSettings: strict
        ),
        // Test doubles and waiting helpers shared by the suites below and the app's tests.
        .target(
            name: "PlaybackTestSupport",
            dependencies: ["PlaybackDomain", "PlaybackFeature"],
            path: "Tests/PlaybackTestSupport",
            swiftSettings: strict
        ),
        .testTarget(
            name: "PlaybackDomainTests",
            dependencies: ["PlaybackDomain"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "PlaybackFeatureTests",
            dependencies: ["PlaybackDomain", "PlaybackFeature", "PlaybackTestSupport"],
            swiftSettings: strict
        ),
        // The media server, exercised over loopback the way a player uses it.
        .testTarget(
            name: "PlaybackServicesTests",
            dependencies: ["PlaybackDomain", "PlaybackFeature", "PlaybackServices"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "PlaybackAppKitTests",
            dependencies: [
                "PlaybackAppKit", "PlaybackDomain", "PlaybackFeature", "PlaybackTestSupport",
            ],
            swiftSettings: strict
        ),
    ],
    swiftLanguageModes: [.v6]
)
