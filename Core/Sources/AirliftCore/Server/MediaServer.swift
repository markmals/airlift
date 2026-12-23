import Foundation
import Network

/// An HTTP server, reachable from the local network, that serves the files in a catalog.
///
/// AirPlay receivers such as Samsung TVs refuse media that lives on the sending Mac, but
/// play a URL they can fetch themselves. This server gives each local file such a URL.
public final class MediaServer: Sendable {
    /// The TCP port the server listens on, chosen by the system.
    public let port: UInt16
    private let listener: NWListener

    private init(listener: NWListener, port: UInt16) {
        self.listener = listener
        self.port = port
    }

    deinit {
        listener.cancel()
    }

    /// Starts listening on a free port on every interface.
    public static func start(serving catalog: MediaCatalog) async throws -> MediaServer {
        let listener = try NWListener(using: .tcp)
        listener.newConnectionHandler = { connection in
            Task { await HTTPConnection(connection: connection, catalog: catalog).run() }
        }
        let port = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<UInt16, any Error>) in
            listener.stateUpdateHandler = { state in
                let outcome: Result<UInt16, any Error>
                switch state {
                case .ready:
                    // A listener reports its port once it is ready.
                    outcome = .success(listener.port!.rawValue)
                case .failed(let error):
                    outcome = .failure(error)
                case .cancelled:
                    outcome = .failure(CancellationError())
                default:
                    // `.waiting` means no network yet; the listener becomes ready once
                    // one appears.
                    return
                }
                // Handlers run one at a time on the listener's queue, so clearing this one
                // guarantees the continuation resumes exactly once.
                listener.stateUpdateHandler = nil
                continuation.resume(with: outcome)
            }
            listener.start(queue: DispatchQueue(label: "me.malstrom.airlift.listener"))
        }
        return MediaServer(listener: listener, port: port)
    }
}
