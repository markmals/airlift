import Foundation
import Testing

@testable import AppleToolsCore

@Suite("Release plans")
struct ReleasePlanTests {
    let credentials = Credentials(
        teamID: "TEAM",
        keyID: "KEY",
        issuerID: "ISSUER",
        keyDirectory: "/tmp/keys"
    )

    func commands(_ plan: ReleasePlan) -> [[String]] {
        plan.steps.compactMap { step in
            if case .run(let tool, let arguments, _) = step { [tool] + arguments } else { nil }
        }
    }

    /// The `ExportOptions.plist` that `plan` writes, parsed.
    func writtenExportOptions(_ plan: ReleasePlan) throws -> [String: String] {
        let contents = try #require(
            plan.steps.lazy.compactMap { step -> String? in
                if case .writeExportOptions(_, let contents) = step { contents } else { nil }
            }.first
        )
        return try #require(
            try PropertyListSerialization.propertyList(from: Data(contents.utf8), format: nil)
                as? [String: String]
        )
    }

    @Test("--channel and --platform name a channel only together")
    func channels() {
        #expect(Channel("developer-id", platform: nil) == .developerID)
        #expect(Channel("developer-id", platform: "macos") == .developerID)
        #expect(Channel("developer-id", platform: "ios") == nil)
        #expect(Channel("testflight", platform: "ios") == nil)
        #expect(Channel("testflight", platform: "macos") == .testFlight(.macos))
        #expect(Channel("testflight", platform: nil) == nil)
        #expect(Channel("testflight", platform: "watchos") == nil)
        #expect(Channel("macos", platform: nil) == nil)
    }

    @Test("an unsigned archive builds Release without signing")
    func unsigned() {
        let plan = ReleasePlan.unsigned(.macos, build: "7")
        let archive = commands(plan)[0]
        #expect(archive.starts(with: ["xcrun", "xcodebuild", "archive"]))
        #expect(archive.contains("CODE_SIGNING_ALLOWED=NO"))
        #expect(archive.contains("CURRENT_PROJECT_VERSION=7"))
        #expect(archive.contains("Airlift-macOS"))
        #expect(archive.contains("generic/platform=macOS"))
        #expect(plan.artifact == "dist/apple/Airlift-macOS.xcarchive")
    }

    @Test("an unsigned archive without a build number keeps Version.xcconfig's")
    func unsignedWithoutBuild() {
        let archive = commands(ReleasePlan.unsigned(.macos, build: nil))[0]
        #expect(archive.contains("CODE_SIGNING_ALLOWED=NO"))
        #expect(!archive.contains { $0.hasPrefix("CURRENT_PROJECT_VERSION=") })
    }

    @Test("Developer ID signs, notarizes the zip, staples the app and zips it again")
    func developerID() throws {
        let plan = ReleasePlan.signed(.developerID, build: "12", credentials: credentials)
        let archive = commands(plan)[0]
        #expect(archive.contains("CODE_SIGN_IDENTITY=Developer ID Application"))
        #expect(archive.contains("ENABLE_HARDENED_RUNTIME=YES"))
        #expect(archive.contains("DEVELOPMENT_TEAM=TEAM"))
        #expect(archive.contains("-scheme") && archive.contains("Airlift-macOS"))
        #expect(archive.contains("generic/platform=macOS"))
        #expect(
            try writtenExportOptions(plan) == [
                "method": "developer-id",
                "teamID": "TEAM",
                "signingStyle": "manual",
                "signingCertificate": "Developer ID Application",
            ]
        )

        let notarize = try #require(
            plan.steps.firstIndex { if case .notarize = $0 { true } else { false } }
        )
        let staple = try #require(
            plan.steps.firstIndex {
                $0 == .run("xcrun", ["stapler", "staple", "dist/apple/export/Airlift.app"])
            }
        )
        #expect(notarize < staple)
        #expect(plan.steps.last == plan.steps[notarize - 1])
        #expect(plan.artifact == "dist/apple/Airlift.zip")
        guard case .notarize(_, _, let authentication) = plan.steps[notarize] else { return }
        #expect(
            authentication == [
                "--key", "/tmp/keys/AuthKey_KEY.p8", "--key-id", "KEY", "--issuer", "ISSUER",
            ]
        )
    }

    @Test("TestFlight signs automatically, exports for App Store Connect, validates, then uploads")
    func testFlight() throws {
        let package = "dist/apple/export/Airlift.pkg"
        let plan = ReleasePlan.signed(.testFlight(.macos), build: "12", credentials: credentials)
        let runs = commands(plan)
        #expect(runs[0].starts(with: ["xcrun", "xcodebuild", "archive"]))
        #expect(runs[0].contains("-allowProvisioningUpdates"))
        #expect(runs[0].contains("CODE_SIGN_STYLE=Automatic"))
        #expect(runs[0].contains("Airlift-macOS"))
        #expect(runs[0].contains("generic/platform=macOS"))
        #expect(runs[0].contains("CURRENT_PROJECT_VERSION=12"))
        // App Store distribution: no Developer ID signing, hardened runtime or notarization.
        #expect(!runs.joined().contains { $0.contains("Developer ID") })
        #expect(!runs[0].contains("ENABLE_HARDENED_RUNTIME=YES"))
        #expect(!plan.steps.contains { if case .notarize = $0 { true } else { false } })
        #expect(
            try writtenExportOptions(plan) == [
                "method": "app-store-connect",
                "teamID": "TEAM",
                "signingStyle": "automatic",
            ]
        )
        #expect(runs[1].starts(with: ["xcrun", "xcodebuild", "-exportArchive"]))
        #expect(runs[1].contains("-allowProvisioningUpdates"))

        let uploads = runs.suffix(2)
        #expect(uploads.map { $0[2] } == ["--validate-app", "--upload-app"])
        for upload in uploads {
            #expect(Array(upload[3..<7]) == ["-f", package, "-t", "macos"])
        }
        #expect(plan.artifact == package)
        guard case .run(_, _, let environment) = plan.steps.last else { return }
        #expect(environment == ["API_PRIVATE_KEYS_DIR": "/tmp/keys"])
    }

    @Test("export options name the method and signing")
    func exportOptions() throws {
        let options = ReleasePlan.exportOptions(
            method: "developer-id",
            teamID: "TEAM",
            signing: .manual(certificate: "Developer ID Application")
        )
        #expect(options.contains("<key>method</key>\n    <string>developer-id</string>"))
        #expect(options.contains("<string>Developer ID Application</string>"))
        #expect(
            try PropertyListSerialization.propertyList(from: Data(options.utf8), format: nil)
                as? [String: String] == [
                    "method": "developer-id",
                    "teamID": "TEAM",
                    "signingStyle": "manual",
                    "signingCertificate": "Developer ID Application",
                ]
        )
    }

    @Test("the build number is --build, else GitHub Actions' run and attempt, else none")
    func buildNumber() throws {
        func ci(_ run: Int, _ attempt: Int) -> [String: String] {
            ["GITHUB_RUN_NUMBER": "\(run)", "GITHUB_RUN_ATTEMPT": "\(attempt)"]
        }
        #expect(releaseBuildNumber("300", environment: ci(41, 2)) == "300")
        #expect(releaseBuildNumber(nil, environment: ci(41, 2)) == "41.2")
        #expect(releaseBuildNumber(nil, environment: [:]) == nil)
        #expect(releaseBuildNumber("", environment: [:]) == nil)
        #expect(releaseBuildNumber(nil, environment: ["GITHUB_RUN_NUMBER": "41"]) == nil)

        // Re-runs and later runs only raise it, compared as App Store Connect compares them.
        let numbers = try [ci(41, 1), ci(41, 2), ci(41, 10), ci(42, 1)].map {
            try #require(releaseBuildNumber(nil, environment: $0))
        }
        for (earlier, later) in zip(numbers, numbers.dropFirst()) {
            #expect(later.compare(earlier, options: .numeric) == .orderedDescending)
        }
    }

    @Test("notarytool's JSON result is read for the status")
    func notaryResult() {
        let accepted = NotaryResult.parse(
            Data(#"{"id":"abc","status":"Accepted","message":"ok"}"#.utf8)
        )
        #expect(accepted?.isAccepted == true)
        let invalid = NotaryResult.parse(Data(#"{"id":"abc","status":"Invalid"}"#.utf8))
        #expect(invalid?.isAccepted == false)
        #expect(invalid?.id == "abc")
        #expect(NotaryResult.parse(Data("not json".utf8)) == nil)
    }
}

@Suite("Homebrew cask")
struct CaskTests {
    @Test("the cask downloads the tagged release's zip and installs the app")
    func render() {
        let cask = Cask(version: "1.2.0", sha256: "abc123")
        let source = cask.render()
        #expect(cask.path == "Casks/airlift.rb")
        #expect(source.hasPrefix("cask \"airlift\" do\n"))
        #expect(source.contains("  version \"1.2.0\"\n  sha256 \"abc123\"\n"))
        #expect(
            source.contains(
                "url \"https://github.com/markmals/airlift/releases/download/v#{version}/Airlift.zip\""
            )
        )
        #expect(source.contains("  app \"Airlift.app\"\nend\n"))
    }
}
