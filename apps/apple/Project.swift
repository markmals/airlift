import ProjectDescription

// The source of truth for the Xcode project. `mise run generate` hands it to Tuist, which writes
// `Airlift.xcodeproj` and `Airlift.xcworkspace` here (both gitignored). Edit this file, never the
// generated project.
//
// Airlift is a Mac app with an iPhone remote: a thin AppKit shell in `macOS/` that composes the
// Playback package and the Remote package's control server, and a thin UIKit shell in `iOS/` that
// composes the Remote package's remote. Both apps use one bundle ID, so they share the remote
// key's keychain group.

let bundleId = "me.malstrom.airlift"
let displayName = "Airlift"

/// The control channel's Bonjour service, which both apps advertise or browse.
let bonjourServices: Plist.Value = ["_airlift-remote._tcp"]
/// The remote key's keychain group with the signing team's prefix expanded. Builds without a team
/// leave the prefix empty, and the keychain refuses them.
let remoteKeychainGroup: Plist.Value = "$(AppIdentifierPrefix)\(bundleId)"

/// The iPhone shell's scene manifest: one window, delegated to the shell's `SceneDelegate`.
let sceneManifest: Plist.Value = [
    "UIApplicationSupportsMultipleScenes": false,
    "UISceneConfigurations": [
        "UIWindowSceneSessionRoleApplication": [
            [
                "UISceneConfigurationName": "Default Configuration",
                "UISceneDelegateClassName": "$(PRODUCT_MODULE_NAME).SceneDelegate",
            ]
        ]
    ],
]

let project = Project(
    name: "Airlift",
    packages: [
        // The same Cider requirement as the feature packages, for the AppKit shell's bindings.
        .remote(
            url: "https://github.com/markmals/Cider",
            requirement: .upToNextMinor(from: "0.1.0")
        ),
        .local(path: "../../packages/apple/Playback"),
        .local(path: "../../packages/apple/Remote"),
    ],
    settings: .settings(
        base: [
            "SWIFT_VERSION": "6.0",
            "SWIFT_STRICT_CONCURRENCY": "complete",
            "SWIFT_TREAT_WARNINGS_AS_ERRORS": "YES",
            // Everyday builds sign to run locally and need no certificate. The release tool,
            // `mise run dev` and `mise run install` pass automatic signing and the team, and
            // `Config/Publish.xcconfig` does the same for `mise run publish`.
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
                    "Airlift serves the video you open to your TV over your local network, finds TVs that can play it, and lets your iPhone control what it plays.",
                "NSBonjourServices": bonjourServices,
                "RemoteKeychainGroup": remoteKeychainGroup,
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
            dependencies: [
                .package(product: "PlaybackDomain"),
                .package(product: "PlaybackFeature"),
                .package(product: "PlaybackServices"),
                .package(product: "PlaybackAppKit"),
                .package(product: "RemoteDomain"),
                .package(product: "RemoteServices"),
                .package(product: "UIObservationBinding"),
            ],
            settings: .settings(base: [
                "ASSETCATALOG_COMPILER_APPICON_NAME": "Airlift",
                // App Store Connect rejects a Mac app outside the App Sandbox, so every channel
                // ships it sandboxed; add an entitlement only for a capability the app uses.
                // Builds signed with the team pass AIRLIFT_ENTITLEMENTS=TeamSigned.entitlements,
                // which adds the remote key's keychain group and needs a provisioning profile.
                "AIRLIFT_ENTITLEMENTS": "App.entitlements",
                "CODE_SIGN_ENTITLEMENTS": "macOS/$(AIRLIFT_ENTITLEMENTS)",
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
        // The iPhone remote. It plays nothing: it controls the Mac app's playback.
        .target(
            name: "Airlift-iOS",
            destinations: [.iPhone],
            product: .app,
            productName: "Airlift",
            bundleId: bundleId,
            deploymentTargets: .iOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": .string(displayName),
                "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                "UIApplicationSceneManifest": sceneManifest,
                "UILaunchScreen": [:],
                // Tuist's default still names armv7; every iOS 27 device is arm64.
                "UIRequiredDeviceCapabilities": ["arm64"],
                "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
                "NSLocalNetworkUsageDescription":
                    "Airlift finds your Mac on your local network so you can control what it plays.",
                "NSBonjourServices": bonjourServices,
                "RemoteKeychainGroup": remoteKeychainGroup,
            ]),
            sources: ["iOS/Sources/**"],
            resources: ["Resources/**"],
            // The remote key's keychain group, shared with the Mac app through the bundle ID.
            entitlements: .file(path: "iOS/App.entitlements"),
            dependencies: [
                .package(product: "RemoteFeature"),
                .package(product: "RemoteServices"),
                .package(product: "RemoteUIKit"),
            ],
            settings: .settings(base: [
                "ASSETCATALOG_COMPILER_APPICON_NAME": "Airlift"
            ])
        ),
        // The UIKit adapter needs a window scene, so its tests live here, run inside the app.
        .target(
            name: "Airlift-iOSTests",
            destinations: [.iPhone],
            product: .unitTests,
            bundleId: "\(bundleId).ios-tests",
            deploymentTargets: .iOS("27.0"),
            sources: ["iOS/Tests/**"],
            dependencies: [
                .target(name: "Airlift-iOS"),
                .package(product: "RemoteTestSupport"),
            ]
        ),
    ]
)
