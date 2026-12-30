// swift-tools-version: 6.4

import PackageDescription

// The Remote feature: an iPhone controls the video Airlift plays on the person's Mac. The Mac runs
// the control server; the iPhone finds it, proves it holds the remote key, and sends commands.
//
// Dependencies point one way: the UIKit adapter -> feature state and service contracts -> domain
// values. The services implement the contracts with Network framework and the keychain; only the
// adapter imports UIKit, and its sources compile only for iOS, so `swift test` on a Mac builds
// every target.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
let uiKit = TargetDependencyCondition.when(platforms: [.iOS])

let package = Package(
    name: "Remote",
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [
        .library(name: "RemoteDomain", targets: ["RemoteDomain"]),
        .library(name: "RemoteFeature", targets: ["RemoteFeature"]),
        .library(name: "RemoteServices", targets: ["RemoteServices"]),
        .library(name: "RemoteUIKit", targets: ["RemoteUIKit"]),
        // Test doubles for this package's suites, the iPhone app's tests and the harness; never
        // link it into an app target.
        .library(name: "RemoteTestSupport", targets: ["RemoteTestSupport"]),
    ],
    dependencies: [
        .package(url: "https://github.com/proj-theseus/Cider", .upToNextMinor(from: "0.1.0")),
        .package(path: "../DesignSystem"),
    ],
    targets: [
        .target(name: "RemoteDomain", swiftSettings: strict),
        .target(name: "RemoteFeature", dependencies: ["RemoteDomain"], swiftSettings: strict),
        .target(
            name: "RemoteServices",
            dependencies: ["RemoteDomain", "RemoteFeature"],
            swiftSettings: strict
        ),
        .target(
            name: "RemoteUIKit",
            dependencies: [
                "RemoteDomain",
                "RemoteFeature",
                "DesignSystem",
                .product(name: "Configurable", package: "Cider", condition: uiKit),
                .product(name: "Layout", package: "Cider", condition: uiKit),
            ],
            swiftSettings: strict
        ),
        // Test doubles and waiting helpers shared by the suites below, the iPhone app's tests and
        // the harness.
        .target(
            name: "RemoteTestSupport",
            dependencies: ["RemoteDomain", "RemoteFeature"],
            path: "Tests/RemoteTestSupport",
            swiftSettings: strict
        ),
        .testTarget(
            name: "RemoteDomainTests",
            dependencies: ["RemoteDomain"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RemoteFeatureTests",
            dependencies: ["RemoteDomain", "RemoteFeature", "RemoteTestSupport"],
            swiftSettings: strict
        ),
        // The control server and the connector, over loopback with a test key.
        .testTarget(
            name: "RemoteServicesTests",
            dependencies: ["RemoteDomain", "RemoteFeature", "RemoteServices"],
            swiftSettings: strict
        ),
    ],
    swiftLanguageModes: [.v6]
)
