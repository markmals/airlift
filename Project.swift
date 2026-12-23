import ProjectDescription

// The Mac app. The HTTP server and its parsing live in the local `Core` SwiftPM package
// (`AirliftCore`), which tests headlessly with `swift test`. The `.xcodeproj` is generated
// by Tuist and gitignored; this manifest is the source of truth.
let project = Project(
    name: "Airlift",
    packages: [
        .package(path: "Core")
    ],
    settings: .settings(
        base: [
            "SWIFT_VERSION": "6.0",
            "MARKETING_VERSION": "0.1.0",
            "CURRENT_PROJECT_VERSION": "1",
            // The app reads whatever video file the user opens, so it isn't sandboxed.
            "ENABLE_APP_SANDBOX": "NO",
            // Signed to run locally: the app is built for this Mac, not distributed.
            "CODE_SIGN_IDENTITY": "-",
            "CODE_SIGN_STYLE": "Manual",
        ]
    ),
    targets: [
        .target(
            name: "Airlift",
            destinations: .macOS,
            product: .app,
            bundleId: "me.malstrom.airlift",
            deploymentTargets: .macOS("27.0"),
            infoPlist: .extendingDefault(
                with: [
                    "CFBundleDisplayName": "Airlift",
                    "LSApplicationCategoryType": "public.app-category.video",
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
                ]
            ),
            sources: ["macOS/Sources/**"],
            // Airlift.icon is the Icon Composer bundle built by assets/icon/build_icon.py.
            resources: ["macOS/Resources/**"],
            dependencies: [
                .package(product: "AirliftCore")
            ],
            settings: .settings(base: [
                "ASSETCATALOG_COMPILER_APPICON_NAME": "Airlift",
                // Tuist names an AccentColor asset by default; the app has none.
                "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "",
            ])
        )
    ]
)
