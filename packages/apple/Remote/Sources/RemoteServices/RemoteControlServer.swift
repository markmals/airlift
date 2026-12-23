import Foundation
import Network
import RemoteDomain
import RemoteFeature
import os

/// The Mac's side of the remote: a listener, separate from the media server, that remotes holding
/// the account's remote key connect to.
///
/// It advertises `_airlift-remote._tcp` over Bonjour under a name that is random on every launch
/// and says nothing about the Mac. A connection that doesn't complete TLS with the remote key as
/// the pre-shared key receives nothing. After the handshake the Mac introduces itself and sends its
/// playback: on connect, whenever ``playbackChanged()`` is called, and at least every
/// ``resendInterval`` while playing. Commands reach `perform` on the main actor in the order each
/// remote sent them. The server reads the key again whenever a remote connects and restarts its
/// listener when the key changed, so devices agree once iCloud Keychain syncs.
@MainActor
public final class RemoteControlServer {
    /// How often a playing video's playback is sent even when nothing changed.
    public static let resendInterval: Duration = .seconds(5)

    private let keyStore: any RemoteKeyStore
    private let identity: MacIdentity
    private let advertises: Bool
    private let protocolVersion: Int
    private let resendInterval: Duration

    public convenience init(keyStore: any RemoteKeyStore, identity: MacIdentity) {
        self.init(keyStore: keyStore, identity: identity, advertises: true)
    }

    init(
        keyStore: any RemoteKeyStore,
        identity: MacIdentity,
        advertises: Bool,
        protocolVersion: Int = RemoteProtocol.version,
        resendInterval: Duration = RemoteControlServer.resendInterval
    ) {
        self.keyStore = keyStore
        self.identity = identity
        self.advertises = advertises
        self.protocolVersion = protocolVersion
        self.resendInterval = resendInterval
    }

    /// The port the listener is on; nil until it is ready.
    private(set) var port: UInt16?

    private nonisolated static let log = Logger(
        subsystem: "me.malstrom.airlift",
        category: "remote"
    )
    private let queue = DispatchQueue(label: "me.malstrom.airlift.remote")
    private var listener: NWListener?
    /// Tells connections from a replaced listener apart from the current one's.
    private var listenerGeneration = UUID()
    private var listenerKey: RemoteKey?
    /// Remotes that finished the handshake and the hellos.
    private var remotes: [ObjectIdentifier: NWConnection] = [:]
    private var playback: (@MainActor () -> RemotePlayback)?
    private var commands: AsyncStream<RemoteCommand>.Continuation?
    private var tasks: [Task<Void, Never>] = []
    private var isRunning = false

    /// Starts listening with the account's remote key, creating the key when there is none.
    /// Throws when the keychain can't be used or the listener can't start; Airlift then runs
    /// without the remote.
    ///
    /// - Parameters:
    ///   - playback: What the Mac is playing now; read whenever the server sends playback.
    ///   - perform: Carries out a remote's command.
    public func start(
        playback: @escaping @MainActor () -> RemotePlayback,
        perform: @escaping @MainActor (RemoteCommand) -> Void
    ) async throws {
        let key = try keyStore.keyCreatingIfNeeded()
        isRunning = true
        self.playback = playback
        let (stream, continuation) = AsyncStream.makeStream(of: RemoteCommand.self)
        commands = continuation
        tasks.append(
            Task {
                for await command in stream { perform(command) }
            }
        )
        tasks.append(
            Task { [weak self, resendInterval] in
                while true {
                    do { try await Task.sleep(for: resendInterval) } catch { return }
                    guard let self else { return }
                    if self.playback?().transport?.isPlaying == true { playbackChanged() }
                }
            }
        )
        do {
            try await listen(with: key)
        } catch {
            stop()
            throw error
        }
    }

    /// Sends the current playback to every connected remote.
    public func playbackChanged() {
        guard let current = playback?() else { return }
        for remote in remotes.values { remote.send(.playback(current)) }
    }

    /// Stops listening and closes every connection.
    public func stop() {
        isRunning = false
        listener?.cancel()
        listener = nil
        port = nil
        for remote in remotes.values { remote.cancel() }
        remotes = [:]
        commands?.finish()
        commands = nil
        for task in tasks { task.cancel() }
        tasks = []
    }

    private func listen(with key: RemoteKey) async throws {
        let listener = try NWListener(using: ControlChannel.parameters(key: key))
        if advertises {
            listener.service = NWListener.Service(
                name: ControlChannel.randomServiceName(),
                type: ControlChannel.serviceType
            )
        }
        let generation = UUID()
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.accept(connection, from: generation) }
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
                    return
                }
                // Handlers run one at a time on the listener's queue, so clearing this one
                // guarantees the continuation resumes exactly once.
                listener.stateUpdateHandler = nil
                continuation.resume(with: outcome)
            }
            listener.start(queue: queue)
        }
        // stop() may have run while this listener got ready, as during a restart.
        guard isRunning else {
            listener.cancel()
            throw CancellationError()
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard case .failed(let error) = state else { return }
            Self.log.error("The remote's listener failed: \(error, privacy: .public)")
            Task { @MainActor in self?.listenerFailed(generation) }
        }
        listener.serviceRegistrationUpdateHandler = { change in
            Self.log.info(
                "The remote's advertisement changed: \(String(describing: change), privacy: .public)"
            )
        }
        self.listener?.cancel()
        self.listener = listener
        listenerGeneration = generation
        listenerKey = key
        self.port = port
        Self.log.info("The remote listens on port \(port, privacy: .public)")
    }

    private func accept(_ connection: NWConnection, from generation: UUID) {
        guard generation == listenerGeneration, listener != nil else {
            connection.cancel()
            return
        }
        do {
            let key = try keyStore.keyCreatingIfNeeded()
            guard key == listenerKey else {
                connection.cancel()
                Self.log.info("The remote key changed")
                relisten(with: key)
                return
            }
        } catch {
            Self.log.error("The remote couldn't read its key: \(error, privacy: .public)")
        }
        // Not kept with the server's own tasks: it ends with its connection, which stop() closes.
        Task { await serve(connection) }
    }

    /// Replaces the listener with one that uses `key`, which iCloud Keychain delivered after the
    /// current listener started. Remotes already connected stay connected.
    private func relisten(with key: RemoteKey, after delay: Duration = .zero) {
        Self.log.info("The remote listens again")
        listener?.cancel()
        listener = nil
        port = nil
        listenerKey = nil
        Task {
            do {
                try await Task.sleep(for: delay)
                guard isRunning else { return }
                try await listen(with: key)
            } catch {
                Self.log.error("The remote couldn't listen again: \(error, privacy: .public)")
            }
        }
    }

    /// A listener that failed after it was ready is replaced, a moment later so a failure that
    /// repeats can't spin.
    private func listenerFailed(_ generation: UUID) {
        guard isRunning, generation == listenerGeneration, let key = listenerKey else { return }
        relisten(with: key, after: .seconds(1))
    }

    /// Handshake, hellos, the current playback, then the remote's commands until it leaves.
    private func serve(_ connection: NWConnection) async {
        let id = ObjectIdentifier(connection)
        defer {
            remotes[id] = nil
            connection.cancel()
        }
        guard
            case .ready = await connection.open(on: queue, timeout: ControlChannel.handshakeTimeout)
        else { return }
        connection.send(.hello(RemoteHello(protocolVersion: protocolVersion, mac: identity)))
        let reply = await connection.receiveMessage(
            on: queue,
            timeout: ControlChannel.handshakeTimeout
        )
        guard case .hello(let hello) = reply,
            RemoteProtocol.compatibility(ofPeer: hello.protocolVersion, local: protocolVersion)
                == .compatible
        else { return }
        remotes[id] = connection
        if let current = playback?() { connection.send(.playback(current)) }
        while let message = await connection.receiveMessage() {
            if case .command(let command) = message { commands?.yield(command) }
        }
    }
}
