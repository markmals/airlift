import ProjectDescription

// The source of truth for the Xcode project. `mise run generate` hands it to Tuist, which writes
// `Airlift.xcodeproj` and `Airlift.xcworkspace` here (both gitignored). Edit this file, never the
// generated project.
//
// Airlift is a Mac app: one thin AppKit shell in `macOS/` that composes the Playback package in
// `packages/apple`.

let bundleId = "me.malstrom.airlift"
let displayName = "Airlift"

let project = Project(
    name: "Airlift",
    packages: [
        // The same Cider requirement as the feature packages, for the AppKit shell's bindings.
        .remote(
            url: "https://github.com/markmals/Cider",
            requirement: .upToNextMinor(from: "0.1.0")
        ),
        .local(path: "../../packages/apple/Playback"),
    ],
    settings: .settings(
        base: [
            "SWIFT_VERSION": "6.0",
            "SWIFT_STRICT_CONCURRENCY": "complete",
            "SWIFT_TREAT_WARNINGS_AS_ERRORS": "YES",
            // Everyday builds sign to run locally and need no certificate. The release tool
            // passes automatic signing and the team from the environment.
            "CODE_SIGN_IDENTITY": "-",
            "CODE_SIGN_STYLE": "Manual",
            "DEVELOPMENT_TEAM": "",
            "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        ],
        configurations: [
            // MARKETING_VERSION and CURRENT_PROJECT_VERSION live in one plain file that Knope
            // versions; see knope.toml.
            .debug(name: "Debug", xcconfig: "Config/Version.xcconfig"),
            .release(name: "Release", xcconfig: "Config/Version.xcconfig"),
        ]
    ),
    targets: [
        .target(
            name: "Airlift-macOS",
            destinations: .macOS,
            product: .app,
            productName: "Airlift",
            bundleId: bundleId,
            deploymentTargets: .macOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": .string(displayName),
                // Tuist's default Info.plist hardcodes these; take them from Version.xcconfig.
                "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                "LSApplicationCategoryType": "public.app-category.video",
                "NSMainStoryboardFile": "",
                "NSLocalNetworkUsageDescription":
                    "Airlift serves the video you open to your AirPlay TV over your local network.",
                // Offers Airlift in Finder's Open With menu for videos without claiming them.
                "CFBundleDocumentTypes": [
                    [
                        "CFBundleTypeName": "Video",
                        "CFBundleTypeRole": "Viewer",
                        "LSHandlerRank": "Alternate",
                        "LSItemContentTypes": ["public.movie"],
                    ]
                ],
            ]),
            sources: ["macOS/Sources/**"],
            // Assets.xcassets holds the accent color; Airlift.icon is the Icon Composer app
            // icon that assets/icon/build_icon.py generates.
            resources: ["Resources/**"],
            // App Store Connect rejects a Mac app outside the App Sandbox, so every channel ships
            // it sandboxed. Add an entitlement only for a capability the app uses.
            entitlements: .file(path: "macOS/App.entitlements"),
            dependencies: [
                .package(product: "PlaybackFeature"),
                .package(product: "PlaybackServices"),
                .package(product: "PlaybackAppKit"),
                .package(product: "UIObservationBinding"),
            ],
            settings: .settings(base: [
                "ASSETCATALOG_COMPILER_APPICON_NAME": "Airlift"
            ])
        ),
        // App-level tests run inside the app they test.
        .target(
            name: "Airlift-macOSTests",
            destinations: .macOS,
            product: .unitTests,
            bundleId: "\(bundleId).tests",
            deploymentTargets: .macOS("27.0"),
            sources: ["macOS/Tests/**"],
            dependencies: [
                .target(name: "Airlift-macOS"),
                .package(product: "PlaybackTestSupport"),
            ]
        ),
    ]
)
