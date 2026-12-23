import AppleToolsCore
import Foundation

// Run from the repository root through Mise, for example `mise run release:archive` or
// `mise run release:dry-run`. Every external tool runs with inherited output.

let usage = """
    Usage: apple-tools <command> [options]

    Commands:
      simulator [--name <name>]
          Print the UDID of the simulator to test the iPhone app on: SIMULATOR_NAME or --name
          (for example "iPhone 17 Pro"), otherwise a booted (or the first) iPhone on the newest
          iOS runtime.
      archive --platform macos [--team <team id>] [--build <number>]
          Archive a Release build of the macOS app. Without --team it is unsigned and needs no
          credentials. With --team it is signed by that team to run on this Mac, through the
          Xcode account here, and carries TeamSigned.entitlements for the iPhone remote.
      release --channel developer-id|testflight [--platform macos] [--build <number>]
              [--dry-run]
          Archive, sign and ship. developer-id signs the macOS app with Developer ID, then
          notarizes and staples it; testflight uploads it to App Store Connect for TestFlight.
          --dry-run prints every step and runs none. A signed release reads
          APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID and ASC_API_KEY_P8 from the environment
          (Varlock). The build number is --build, else <GITHUB_RUN_NUMBER>.<GITHUB_RUN_ATTEMPT>
          in GitHub Actions; a signed release anywhere else needs --build.
      cask --version <version> --sha256 <hash>
          Print the Homebrew cask for a notarized macOS release.
    """

struct Failure: Error, CustomStringConvertible {
    let description: String
}

/// `--flag value` and `--switch` options after the command name.
struct Options {
    private var values: [String: String] = [:]
    private var switches: Set<String> = []

    init(_ arguments: ArraySlice<String>, switches known: Set<String>) throws {
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            guard argument.hasPrefix("--") else {
                throw Failure(description: "unexpected \(argument)")
            }
            let name = String(argument.dropFirst(2))
            if known.contains(name) {
                switches.insert(name)
            } else if let value = remaining.popFirst() {
                values[name] = value
            } else {
                throw Failure(description: "\(argument) needs a value")
            }
        }
    }

    subscript(_ name: String) -> String? { values[name] }

    func has(_ name: String) -> Bool { switches.contains(name) }
}

/// Values that must never appear in printed commands.
nonisolated(unsafe) var secrets: [String] = []

func redacted(_ text: String) -> String {
    secrets.filter { !$0.isEmpty }.reduce(text) { $0.replacingOccurrences(of: $1, with: "***") }
}

func describe(_ tool: String, _ arguments: [String]) -> String {
    redacted(([tool] + arguments).map { $0.contains(" ") ? "'\($0)'" : $0 }.joined(separator: " "))
}

/// Runs `tool` from PATH. Returns standard output when captured, and fails on a nonzero exit
/// unless `checked` is false.
@discardableResult
func run(
    _ tool: String,
    _ arguments: [String],
    environment: [String: String] = [:],
    capture: Bool = false,
    checked: Bool = true
) throws -> Data {
    FileHandle.standardError.write(Data("▸ \(describe(tool, arguments))\n".utf8))
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [tool] + arguments
    process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
    let output = Pipe()
    if capture { process.standardOutput = output }
    try process.run()
    let data = capture ? output.fileHandleForReading.readDataToEndOfFile() : Data()
    process.waitUntilExit()
    guard process.terminationStatus == 0 || !checked else {
        throw Failure(description: "\(tool) exited with status \(process.terminationStatus)")
    }
    return data
}

/// Reads the release credentials and writes the API key where the Apple tools expect it.
func loadCredentials() throws -> Credentials {
    let environment = ProcessInfo.processInfo.environment
    func required(_ name: String) throws -> String {
        guard let value = environment[name], !value.isEmpty else {
            throw Failure(description: "\(name) is not set; run releases through `varlock run`")
        }
        secrets.append(value)
        return value
    }
    let teamID = try required("APPLE_TEAM_ID")
    let keyID = try required("ASC_KEY_ID")
    let issuerID = try required("ASC_ISSUER_ID")
    let key = try required("ASC_API_KEY_P8")
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("asc-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
        at: directory,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700]
    )
    let credentials = Credentials(
        teamID: teamID,
        keyID: keyID,
        issuerID: issuerID,
        keyDirectory: directory.path
    )
    secrets.append(directory.path)
    guard
        FileManager.default.createFile(
            atPath: credentials.keyPath,
            contents: Data(key.utf8),
            attributes: [.posixPermissions: 0o600]
        )
    else { throw Failure(description: "could not write the App Store Connect key") }
    return credentials
}

func execute(_ plan: ReleasePlan) throws {
    try? FileManager.default.removeItem(atPath: ReleasePlan.output)
    try FileManager.default.createDirectory(
        atPath: ReleasePlan.output,
        withIntermediateDirectories: true
    )
    for step in plan.steps {
        switch step {
        case .run(let tool, let arguments, let environment):
            try run(tool, arguments, environment: environment)
        case .writeExportOptions(let path, let contents):
            try contents.write(toFile: path, atomically: true, encoding: .utf8)
        case .notarize(let artifact, let log, let authentication):
            // A rejected submission can exit nonzero; its JSON still says why.
            let output = try run(
                "xcrun",
                ["notarytool", "submit", artifact, "--wait", "--output-format", "json"]
                    + authentication,
                capture: true,
                checked: false
            )
            let result = NotaryResult.parse(output)
            guard result?.isAccepted != true else { continue }
            if let id = result?.id {
                _ = try? run("xcrun", ["notarytool", "log", id, log] + authentication)
            }
            throw Failure(
                description: "notarization ended '\(result?.status ?? "unknown")'; see \(log)"
            )
        }
    }
}

func printPlan(_ plan: ReleasePlan) {
    for step in plan.steps {
        switch step {
        case .run(let tool, let arguments, let environment):
            let prefix = environment.keys.sorted().map { "\($0)=\(environment[$0]!) " }.joined()
            print(prefix + describe(tool, arguments))
        case .writeExportOptions(let path, let contents):
            print("write \(path):\n\(contents)")
        case .notarize(let artifact, let log, let authentication):
            print(
                describe(
                    "xcrun",
                    ["notarytool", "submit", artifact, "--wait", "--output-format", "json"]
                        + authentication
                )
            )
            print("  (unless Accepted: xcrun notarytool log <submission id> \(log), then fail)")
        }
    }
}

func buildNumber(_ options: Options) -> String? {
    releaseBuildNumber(options["build"], environment: ProcessInfo.processInfo.environment)
}

func chooseSimulator(_ options: Options) throws -> SimulatorDevice {
    let environment = ProcessInfo.processInfo.environment
    let name = (options["name"] ?? environment["SIMULATOR_NAME"]).flatMap {
        $0.isEmpty ? nil : $0
    }
    let listing = try run(
        "xcrun",
        ["simctl", "list", "devices", "available", "--json"],
        capture: true
    )
    guard let device = try Simulators.choose(from: listing, named: name) else {
        throw Failure(
            description: name.map { "no available simulator named '\($0)'" }
                ?? "no available iPhone simulator; create one in Xcode or set SIMULATOR_NAME"
        )
    }
    return device
}

func archive(_ options: Options) throws {
    guard let platform = options["platform"].flatMap(Platform.init(rawValue:)) else {
        throw Failure(description: "--platform must be macos")
    }
    let build = buildNumber(options)
    if let team = options["team"] {
        let plan = ReleasePlan.teamSigned(platform, teamID: team, build: build)
        try execute(plan)
        print("team-signed archive: \(plan.artifact)")
    } else {
        let plan = ReleasePlan.unsigned(platform, build: build)
        try execute(plan)
        print("unsigned archive: \(plan.artifact)")
    }
}

func release(_ options: Options) throws {
    guard let name = options["channel"], let channel = Channel(name, platform: options["platform"])
    else {
        throw Failure(
            description: "use --channel developer-id, or --channel testflight --platform macos"
        )
    }
    let build = buildNumber(options)
    if options.has("dry-run") {
        printPlan(
            ReleasePlan.signed(
                channel,
                build: build ?? "$GITHUB_RUN_NUMBER.$GITHUB_RUN_ATTEMPT",
                credentials: .placeholders
            )
        )
        print("dry run: nothing was run")
    } else {
        guard let build else {
            throw Failure(description: "--build is required outside GitHub Actions")
        }
        let credentials = try loadCredentials()
        defer { try? FileManager.default.removeItem(atPath: credentials.keyDirectory) }
        let plan = ReleasePlan.signed(channel, build: build, credentials: credentials)
        try execute(plan)
        print("released: \(plan.artifact)")
    }
}

func cask(_ options: Options) throws {
    guard let version = options["version"], let sha256 = options["sha256"] else {
        throw Failure(description: "cask needs --version and --sha256")
    }
    print(Cask(version: version, sha256: sha256).render(), terminator: "")
}

let arguments = CommandLine.arguments.dropFirst()
do {
    switch arguments.first {
    case "simulator":
        print(try chooseSimulator(try Options(arguments.dropFirst(), switches: [])).udid)
    case "archive":
        try archive(try Options(arguments.dropFirst(), switches: []))
    case "release":
        try release(try Options(arguments.dropFirst(), switches: ["dry-run"]))
    case "cask":
        try cask(try Options(arguments.dropFirst(), switches: []))
    case "help", "--help", "-h":
        print(usage)
    default:
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        exit(2)
    }
} catch {
    FileHandle.standardError.write(Data("error: \(redacted(String(describing: error)))\n".utf8))
    exit(1)
}
