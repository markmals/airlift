import Foundation

/// A simulator device from `xcrun simctl list devices available --json`.
public struct SimulatorDevice: Decodable, Equatable, Sendable {
    public let udid: String
    public let name: String
    public let state: String
    /// The device type, such as `com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro`.
    public let deviceTypeIdentifier: String?

    public init(udid: String, name: String, state: String, deviceTypeIdentifier: String? = nil) {
        self.udid = udid
        self.name = name
        self.state = state
        self.deviceTypeIdentifier = deviceTypeIdentifier
    }

    public var isBooted: Bool { state == "Booted" }

    /// Whether this is an iPhone. A device's name is whatever its creator chose, so its type
    /// decides; the name only when the type is unknown.
    public var isIPhone: Bool {
        guard let deviceTypeIdentifier else { return name.hasPrefix("iPhone") }
        return deviceTypeIdentifier.hasPrefix("com.apple.CoreSimulator.SimDeviceType.iPhone-")
    }
}

/// Chooses the simulator the iPhone app's tests run on.
public enum Simulators {
    private struct Listing: Decodable {
        let devices: [String: [SimulatorDevice]]
    }

    /// The device to use from `simctl`'s JSON listing, on the newest iOS runtime.
    ///
    /// With `name`, the device with exactly that name (such as `iPhone 17 Pro`). Without it, a
    /// booted iPhone, then any iPhone. Device names repeat across runtimes, so the newest runtime
    /// that has a match wins.
    public static func choose(from listing: Data, named name: String?) throws -> SimulatorDevice? {
        let runtimes = try JSONDecoder().decode(Listing.self, from: listing).devices
            .compactMap { identifier, devices in
                version(ofRuntime: identifier).map { ($0, devices) }
            }
            .sorted { $0.0.lexicographicallyPrecedes($1.0) }
            .reversed()
        for (_, devices) in runtimes {
            if let name {
                if let device = devices.first(where: { $0.name == name }) { return device }
                continue
            }
            let iPhones = devices.filter(\.isIPhone)
            if let device = iPhones.first(where: \.isBooted) ?? iPhones.first { return device }
        }
        return nil
    }

    /// `[27, 0]` for `com.apple.CoreSimulator.SimRuntime.iOS-27-0`; nil for another platform's
    /// runtime.
    static func version(ofRuntime identifier: String) -> [Int]? {
        let prefix = "com.apple.CoreSimulator.SimRuntime.iOS-"
        guard identifier.hasPrefix(prefix) else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: "-").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }
    }
}
