import Foundation
import Network
import RemoteDomain
import RemoteFeature

/// Connects to a Mac's control server over the local network, authenticated by the remote key.
public struct NetworkMacConnector: MacConnector {
    public init() {}

    public func connect(to mac: AdvertisedMac, key: RemoteKey) async throws(ConnectionFailure)
        -> any MacConnection
    {
        try await connect(to: ControlChannel.endpoint(of: mac), key: key)
    }

    /// Connects to `endpoint`: TLS with `key`, then hellos speaking `protocolVersion`. Cancelling
    /// the task abandons the attempt at once.
    func connect(
        to endpoint: NWEndpoint,
        key: RemoteKey,
        protocolVersion: Int = RemoteProtocol.version
    ) async throws(ConnectionFailure) -> any MacConnection {
        let connection = NWConnection(to: endpoint, using: ControlChannel.parameters(key: key))
        let result = await withTaskCancellationHandler {
            await Self.handshake(on: connection, protocolVersion: protocolVersion)
        } onCancel: {
            connection.cancel()
        }
        return try result.get()
    }

    /// Opens `connection`, then exchanges hellos.
    private static func handshake(on connection: NWConnection, protocolVersion: Int) async
        -> Result<any MacConnection, ConnectionFailure>
    {
        let queue = DispatchQueue(label: "me.malstrom.airlift.remote.connection")
        switch await connection.open(on: queue, timeout: ControlChannel.handshakeTimeout) {
        case .ready:
            break
        case .failed(let error):
            let failure = Self.failure(for: error, on: connection.currentPath)
            connection.cancel()
            return .failure(failure)
        case .timedOut:
            return .failure(.unreachable)
        }
        connection.send(.hello(RemoteHello(protocolVersion: protocolVersion)))
        let reply = await connection.receiveMessage(
            on: queue,
            timeout: ControlChannel.handshakeTimeout
        )
        guard case .hello(let hello) = reply, let mac = hello.mac else {
            connection.cancel()
            return .failure(.unreachable)
        }
        let compatibility = RemoteProtocol.compatibility(
            ofPeer: hello.protocolVersion,
            local: protocolVersion
        )
        guard compatibility == .compatible else {
            connection.cancel()
            return .failure(.incompatible(compatibility))
        }
        return .success(NetworkMacConnection(connection: connection, identity: mac))
    }

    /// A TLS failure means the Mac didn't accept the key: the handshake can't complete with
    /// different pre-shared keys.
    static func failure(for error: NWError, on path: NWPath?) -> ConnectionFailure {
        if path?.unsatisfiedReason == .localNetworkDenied { return .localNetworkDenied }
        if case .tls = error { return .unverified }
        return .unreachable
    }
}

/// An open control connection: it reports the Mac's playback as it arrives.
final class NetworkMacConnection: MacConnection {
    let identity: MacIdentity
    let playback: AsyncStream<RemotePlayback>
    private let connection: NWConnection

    init(connection: NWConnection, identity: MacIdentity) {
        self.connection = connection
        self.identity = identity
        let (playback, continuation) = AsyncStream.makeStream(of: RemotePlayback.self)
        self.playback = playback
        let receiver = Task {
            while let message = await connection.receiveMessage() {
                if case .playback(let report) = message { continuation.yield(report) }
            }
            continuation.finish()
            connection.cancel()
        }
        continuation.onTermination = { _ in
            receiver.cancel()
            connection.cancel()
        }
    }

    func send(_ command: RemoteCommand) {
        connection.send(.command(command))
    }

    func close() {
        connection.cancel()
    }
}
