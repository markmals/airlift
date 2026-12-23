import Foundation

/// An Apple platform the app ships on. The raw value is the command-line name, which is also
/// `altool`'s `--type`. Airlift ships on macOS only.
public enum Platform: String, CaseIterable, Sendable {
    case macos

    /// The name Xcode uses in schemes and destinations.
    var name: String {
        switch self {
        case .macos: "macOS"
        }
    }

    var scheme: String { "\(ReleasePlan.appName)-\(name)" }

    /// What an App Store Connect export writes: an installer package for macOS.
    var appStorePackage: String {
        switch self {
        case .macos: "\(ReleasePlan.appName).pkg"
        }
    }
}

/// Where a release goes. The pipelines differ and must not be mixed.
public enum Channel: Equatable, Sendable {
    /// Developer ID signing, hardened runtime, notarization and stapling: a macOS `.zip` to
    /// download or install with Homebrew. No App Review.
    case developerID
    /// App Store distribution signing and an upload to App Store Connect, where the build goes to
    /// TestFlight testers on the platform. Notarization does not apply.
    case testFlight(Platform)

    /// The channel that `--channel` and `--platform` name: `developer-id`, which ships only the
    /// macOS app, or `testflight` with `macos`. Nil for any other combination.
    public init?(_ name: String, platform: String?) {
        switch name {
        case "developer-id" where platform == nil || platform == Platform.macos.rawValue:
            self = .developerID
        case "testflight":
            guard let platform = platform.flatMap(Platform.init(rawValue:)) else { return nil }
            self = .testFlight(platform)
        default:
            return nil
        }
    }
}

/// The App Store Connect API key and team a signed release uses. The key's contents arrive in
/// the environment; the tool writes them to a private temporary file whose path goes here.
public struct Credentials: Equatable, Sendable {
    public let teamID: String
    public let keyID: String
    public let issuerID: String
    public let keyPath: String
    /// The directory holding `AuthKey_<keyID>.p8`, which `altool` finds by name.
    public let keyDirectory: String

    public init(teamID: String, keyID: String, issuerID: String, keyDirectory: String) {
        self.teamID = teamID
        self.keyID = keyID
        self.issuerID = issuerID
        self.keyDirectory = keyDirectory
        keyPath = "\(keyDirectory)/AuthKey_\(keyID).p8"
    }

    /// Stand-ins for a dry run, which needs no credentials and prints where each one goes.
    public static let placeholders = Credentials(
        teamID: "$APPLE_TEAM_ID",
        keyID: "$ASC_KEY_ID",
        issuerID: "$ASC_ISSUER_ID",
        keyDirectory: "<temporary key directory>"
    )
}

/// One thing a release does.
public enum ReleaseStep: Equatable, Sendable {
    /// Runs `xcrun <arguments>` or another tool, with extra environment.
    case run(_ tool: String, _ arguments: [String], environment: [String: String] = [:])
    /// Writes the `ExportOptions.plist` for `method`.
    case writeExportOptions(path: String, contents: String)
    /// Submits `artifact` to the notary service, waits, and fails with the log unless accepted.
    case notarize(artifact: String, log: String, authentication: [String])
}

/// The steps of a release, as data: a dry run prints them, a release runs them.
public struct ReleasePlan: Equatable, Sendable {
    public static let workspace = "apps/apple/Airlift.xcworkspace"
    public static let output = "dist/apple"
    public static let appName = "Airlift"
    /// Points the Mac app's `AIRLIFT_ENTITLEMENTS` build setting at the entitlements that add
    /// the remote key's keychain group. Only a build signed by the team, which embeds a
    /// provisioning profile authorizing the group, can carry them; any other build keeps the
    /// default, `App.entitlements`.
    static let teamSignedEntitlements = "AIRLIFT_ENTITLEMENTS=TeamSigned.entitlements"

    public let steps: [ReleaseStep]
    /// What the release leaves in `dist/apple` for the next job.
    public let artifact: String

    /// An unsigned Release archive of the app for `platform`: proves the release build without
    /// any credentials. Without `build` it keeps `Version.xcconfig`'s build number, since it is
    /// never uploaded.
    public static func unsigned(_ platform: Platform, build: String?) -> ReleasePlan {
        let archive = archivePath(platform)
        return ReleasePlan(
            steps: [
                .run(
                    "xcrun",
                    archiveArguments(platform, archive: archive)
                        + ["CODE_SIGNING_ALLOWED=NO"]
                        + (build.map { ["CURRENT_PROJECT_VERSION=\($0)"] } ?? [])
                )
            ],
            artifact: archive
        )
    }

    /// A Release archive of the app for `platform`, signed by the team `teamID` to run on this
    /// Mac. Automatic signing through the Xcode account on this Mac, not an API key, creates the
    /// development provisioning profile that authorizes `TeamSigned.entitlements`' keychain
    /// group. That profile lists the Macs it runs on, so Xcode may register this Mac with the
    /// team. Without `build` it keeps `Version.xcconfig`'s build number, since it is never
    /// uploaded.
    public static func teamSigned(_ platform: Platform, teamID: String, build: String?)
        -> ReleasePlan
    {
        let archive = archivePath(platform)
        return ReleasePlan(
            steps: [
                .run(
                    "xcrun",
                    archiveArguments(platform, archive: archive) + [
                        "-allowProvisioningUpdates",
                        "-allowProvisioningDeviceRegistration",
                        "CODE_SIGN_STYLE=Automatic",
                        "CODE_SIGN_IDENTITY=Apple Development",
                        "DEVELOPMENT_TEAM=\(teamID)",
                        teamSignedEntitlements,
                    ] + (build.map { ["CURRENT_PROJECT_VERSION=\($0)"] } ?? [])
                )
            ],
            artifact: archive
        )
    }

    /// A signed release for `channel`.
    public static func signed(
        _ channel: Channel,
        build: String,
        credentials: Credentials
    ) -> ReleasePlan {
        switch channel {
        case .developerID: developerID(build: build, credentials: credentials)
        case .testFlight(let platform):
            testFlight(platform, build: build, credentials: credentials)
        }
    }

    /// Developer ID: archive with `TeamSigned.entitlements` and automatic signing through the API
    /// key, export for Developer ID through the key, notarize, staple the app, verify it as
    /// Gatekeeper will, and zip the stapled app. The export signs with the Developer ID
    /// certificate and embeds a Developer ID provisioning profile, which authorizes the remote
    /// key's keychain group. The app keeps its App Sandbox entitlements; the hardened runtime is
    /// added here, for notarization.
    static func developerID(build: String, credentials: Credentials) -> ReleasePlan {
        let archive = archivePath(.macos)
        let options = "\(output)/ExportOptions.plist"
        let app = "\(output)/export/\(appName).app"
        let zip = "\(output)/\(appName).zip"
        let notary = [
            "--key", credentials.keyPath,
            "--key-id", credentials.keyID,
            "--issuer", credentials.issuerID,
        ]
        // ditto, not zip or Finder: those mangle bundle symlinks, and notarization rejects it.
        let compress = ReleaseStep.run("ditto", ["-c", "-k", "--keepParent", app, zip])
        return ReleasePlan(
            steps: [
                .run(
                    "xcrun",
                    archiveArguments(.macos, archive: archive)
                        + authentication(credentials) + [
                            "CODE_SIGN_STYLE=Automatic",
                            "CODE_SIGN_IDENTITY=Apple Development",
                            "DEVELOPMENT_TEAM=\(credentials.teamID)",
                            teamSignedEntitlements,
                            "ENABLE_HARDENED_RUNTIME=YES",
                            "OTHER_CODE_SIGN_FLAGS=--timestamp",
                            "CURRENT_PROJECT_VERSION=\(build)",
                        ]
                ),
                .writeExportOptions(
                    path: options,
                    contents: exportOptions(method: "developer-id", teamID: credentials.teamID)
                ),
                .run(
                    "xcrun",
                    [
                        "xcodebuild", "-exportArchive",
                        "-archivePath", archive,
                        "-exportOptionsPlist", options,
                        "-exportPath", "\(output)/export",
                    ] + authentication(credentials)
                ),
                compress,
                .notarize(artifact: zip, log: "\(output)/notary-log.json", authentication: notary),
                // A zip can't be stapled: staple the app, then zip it again.
                .run("xcrun", ["stapler", "staple", app]),
                .run("xcrun", ["stapler", "validate", app]),
                .run("codesign", ["--verify", "--deep", "--strict", "--verbose=2", app]),
                // `-t exec` is the check a person's first launch meets.
                .run("spctl", ["--assess", "--type", "exec", "-vv", app]),
                .run("rm", ["-f", zip]),
                compress,
            ],
            artifact: zip
        )
    }

    /// TestFlight: archive and export with automatic App Store signing through the API key, then
    /// validate and upload the package. The export signs with Apple Distribution and embeds an
    /// App Store provisioning profile, whose application identifier TestFlight requires; for
    /// macOS it also signs the installer package, and the app must be sandboxed
    /// (`apps/apple/macOS/App.entitlements`), or App Store Connect rejects it. The archive
    /// carries `TeamSigned.entitlements`: the keychain group is the app ID, which the App Store
    /// profile already authorizes.
    static func testFlight(
        _ platform: Platform,
        build: String,
        credentials: Credentials
    ) -> ReleasePlan {
        let archive = archivePath(platform)
        let options = "\(output)/ExportOptions.plist"
        let package = "\(output)/export/\(platform.appStorePackage)"
        let keys = ["API_PRIVATE_KEYS_DIR": credentials.keyDirectory]
        // `--apiIssuer` is for a Team key; an Individual key answers 401 to it.
        let altool = [
            "-f", package, "-t", platform.rawValue,
            "--apiKey", credentials.keyID,
            "--apiIssuer", credentials.issuerID,
        ]
        return ReleasePlan(
            steps: [
                .run(
                    "xcrun",
                    archiveArguments(platform, archive: archive)
                        + authentication(credentials) + [
                            "CODE_SIGN_STYLE=Automatic",
                            "CODE_SIGN_IDENTITY=Apple Development",
                            "DEVELOPMENT_TEAM=\(credentials.teamID)",
                            teamSignedEntitlements,
                            "CURRENT_PROJECT_VERSION=\(build)",
                        ]
                ),
                .writeExportOptions(
                    path: options,
                    contents: exportOptions(method: "app-store-connect", teamID: credentials.teamID)
                ),
                .run(
                    "xcrun",
                    [
                        "xcodebuild", "-exportArchive",
                        "-archivePath", archive,
                        "-exportOptionsPlist", options,
                        "-exportPath", "\(output)/export",
                    ] + authentication(credentials)
                ),
                // A rejected upload still uses up its build number, so validate first.
                .run("xcrun", ["altool", "--validate-app"] + altool, environment: keys),
                .run("xcrun", ["altool", "--upload-app"] + altool, environment: keys),
            ],
            artifact: package
        )
    }

    static func archivePath(_ platform: Platform) -> String {
        "\(output)/\(appName)-\(platform.name).xcarchive"
    }

    static func archiveArguments(_ platform: Platform, archive: String) -> [String] {
        [
            "xcodebuild", "archive",
            "-workspace", workspace,
            "-scheme", platform.scheme,
            "-configuration", "Release",
            "-destination", "generic/platform=\(platform.name)",
            "-archivePath", archive,
        ]
    }

    /// Lets `xcodebuild` manage signing on a machine without an Xcode account: the API key is
    /// the only way a CI runner can.
    static func authentication(_ credentials: Credentials) -> [String] {
        [
            "-allowProvisioningUpdates",
            "-authenticationKeyPath", credentials.keyPath,
            "-authenticationKeyID", credentials.keyID,
            "-authenticationKeyIssuerID", credentials.issuerID,
        ]
    }

    /// `method` is `developer-id` or `app-store-connect`; the older `app-store` is deprecated.
    /// Signing is automatic: the export picks the method's certificate and provisioning profile.
    static func exportOptions(method: String, teamID: String) -> String {
        let entries = [
            ("method", method),
            ("teamID", teamID),
            ("signingStyle", "automatic"),
        ]
        let body = entries.map { key, value in
            "    <key>\(key)</key>\n    <string>\(value)</string>\n"
        }
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" \
            "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
            \(body.joined())</dict>
            </plist>

            """
    }
}

/// The build number for a release: `explicit` (`--build`) when given, otherwise GitHub Actions'
/// `<run number>.<attempt>`, which a later run of the release workflow or a re-run of the same
/// run only raises. Elsewhere nothing guarantees an unused number, so there is none and a signed
/// release must be given one: App Store Connect rejects a build number it has already seen.
public func releaseBuildNumber(_ explicit: String?, environment: [String: String]) -> String? {
    if let explicit, !explicit.isEmpty { return explicit }
    guard let run = environment["GITHUB_RUN_NUMBER"].flatMap(UInt.init),
        let attempt = environment["GITHUB_RUN_ATTEMPT"].flatMap(UInt.init)
    else { return nil }
    return "\(run).\(attempt)"
}

/// The status `notarytool submit --wait --output-format json` reports.
public struct NotaryResult: Decodable, Equatable, Sendable {
    public let id: String?
    public let status: String?

    public var isAccepted: Bool { status == "Accepted" }

    public static func parse(_ output: Data) -> NotaryResult? {
        try? JSONDecoder().decode(NotaryResult.self, from: output)
    }
}
