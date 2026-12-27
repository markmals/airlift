import ProjectDescription

// A runnable iPhone host for the Remote feature's UIKit adapter, with fixture Macs instead of the
// network and the keychain. It uses the same public products the app does. It is not a SwiftPM
// test target, no shipping target depends on it, and no release builds it: run it with
// `mise run harness:remote`.
let project = Project(
    name: "RemoteHarness",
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
            name: "RemoteHarness-iOS",
            destinations: [.iPhone],
            product: .app,
            productName: "RemoteHarness",
            bundleId: "me.malstrom.airlift.remote-harness",
            deploymentTargets: .iOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": "Remote Harness",
                "UIApplicationSceneManifest": [
                    "UIApplicationSupportsMultipleScenes": false,
                    "UISceneConfigurations": [
                        "UIWindowSceneSessionRoleApplication": [
                            [
                                "UISceneConfigurationName": "Default Configuration",
                                "UISceneDelegateClassName":
                                    "$(PRODUCT_MODULE_NAME).HarnessSceneDelegate",
                            ]
                        ]
                    ],
                ],
                "UILaunchScreen": [:],
                "UIRequiredDeviceCapabilities": ["arm64"],
            ]),
            sources: ["Sources/**"],
            dependencies: [
                .package(product: "RemoteDomain"),
                .package(product: "RemoteFeature"),
                .package(product: "RemoteUIKit"),
            ]
        )
    ]
)
