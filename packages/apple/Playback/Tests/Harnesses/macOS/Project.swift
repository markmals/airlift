import ProjectDescription

// A runnable host for the Playback feature's AppKit adapter, with a fixture publisher instead of
// the product's media server. It uses the same public products the app does. It is not a SwiftPM
// test target, no shipping target depends on it, and no release builds it: run it with
// `mise run harness`.
let project = Project(
    name: "PlaybackHarness",
    packages: [
        .local(path: "../../..")
    ],
    settings: .settings(
        base: [
            "SWIFT_VERSION": "6.0",
            "SWIFT_STRICT_CONCURRENCY": "complete",
            "SWIFT_TREAT_WARNINGS_AS_ERRORS": "YES",
            "CODE_SIGN_IDENTITY": "-",
            "CODE_SIGN_STYLE": "Manual",
            "DEVELOPMENT_TEAM": "",
        ]
    ),
    targets: [
        .target(
            name: "PlaybackHarness-macOS",
            destinations: .macOS,
            product: .app,
            productName: "PlaybackHarness",
            bundleId: "me.malstrom.airlift.playback-harness",
            deploymentTargets: .macOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": "Playback Harness",
                "NSMainStoryboardFile": "",
            ]),
            sources: ["Sources/**"],
            dependencies: [
                .package(product: "PlaybackDomain"),
                .package(product: "PlaybackFeature"),
                .package(product: "PlaybackAppKit"),
            ]
        )
    ]
)
