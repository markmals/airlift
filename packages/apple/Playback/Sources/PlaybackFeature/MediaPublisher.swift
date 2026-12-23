import Foundation

/// Makes local files reachable by URL from other devices on the network, such as an AirPlay TV.
/// The composition root chooses the implementation.
public protocol MediaPublisher: Sendable {
    /// Publishes `file` and returns the URL it is served at. Throws when the Mac can't serve
    /// files to the local network.
    func publish(_ file: URL) async throws -> URL

    /// Stops serving a URL that `publish(_:)` returned.
    func withdraw(_ url: URL)
}
