import Foundation
import PlaybackFeature

/// Publishes files on Airlift's own HTTP server, at the Mac's Wi-Fi or Ethernet address.
///
/// The server starts when the publisher is created and serves for its lifetime.
public final class LocalNetworkPublisher: MediaPublisher {
    private let catalog = MediaCatalog()
    private let server: Task<MediaServer, any Error>

    public init() {
        let catalog = catalog
        server = Task { try await MediaServer.start(serving: catalog) }
    }

    public func publish(_ file: URL) async throws -> URL {
        let server: MediaServer
        do {
            server = try await self.server.value
        } catch {
            throw PublishingError.serverUnavailable(error.localizedDescription)
        }
        guard let host = LANAddress.current() else { throw PublishingError.noLocalNetwork }
        // An IPv4 address and a port always form a valid URL.
        let origin = URL(string: "http://\(host):\(server.port)")!
        return catalog.publish(file, origin: origin)
    }

    public func withdraw(_ url: URL) {
        catalog.withdraw(url)
    }
}

/// Why a file couldn't be published.
public enum PublishingError: LocalizedError, Equatable {
    /// The media server couldn't start listening.
    case serverUnavailable(String)
    /// The Mac has no Wi-Fi or Ethernet address a TV could reach.
    case noLocalNetwork

    public var errorDescription: String? {
        switch self {
        case .serverUnavailable(let reason):
            "Airlift couldn't start its media server: \(reason)"
        case .noLocalNetwork:
            "Connect this Mac to Wi-Fi or Ethernet so your TV can reach it."
        }
    }
}
