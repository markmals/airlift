import Foundation
import Network
import RemoteDomain
import RemoteFeature
import Synchronization
import Testing

@testable import RemoteServices

/// The control server and the connector over loopback, each side holding a key the test chose.
@MainActor
@Suite("Control server", .timeLimit(.minutes(1)))
final class RemoteControlServerTests {
    let key = RemoteKey(bytes: Data(repeating: 1, count: RemoteKey.byteCount))!
    let identity = MacIdentity(installID: UUID(), name: "Studio")
    let store: MemoryKeyStore
    var playback: RemotePlayback = .nothingOpen
    var performed: [RemoteCommand] = []
    var servers: [RemoteControlServer] = []
    var connections: [any MacConnection] = []

    init() {
        store = MemoryKeyStore(key)
    }

    deinit {
        let servers = servers
        let connections = connections
        Task { @MainActor in
            for connection in connections { connection.close() }
            for server in servers { server.stop() }
        }
    }

    func startServer(
        protocolVersion: Int = RemoteProtocol.version,
        resendInterval: Duration = .seconds(60)
    ) async throws -> RemoteControlServer {
        let server = RemoteControlServer(
            keyStore: store,
            identity: identity,
            advertises: false,
            protocolVersion: protocolVersion,
            resendInterval: resendInterval
        )
        servers.append(server)
        // Weak: a server outlives its test until the deinit's stop() runs.
        try await server.start(
            playback: { [weak self] in self?.playback ?? .nothingOpen },
            perform: { [weak self] in self?.performed.append($0) }
        )
        return server
    }

    func connect(
        to server: RemoteControlServer,
        with key: RemoteKey? = nil,
        protocolVersion: Int = RemoteProtocol.version
    ) async throws(ConnectionFailure) -> any MacConnection {
        let port = NWEndpoint.Port(rawValue: server.port ?? 0)!
        let connection = try await NetworkMacConnector().connect(
            to: .hostPort(host: "127.0.0.1", port: port),
            key: key ?? self.key,
            protocolVersion: protocolVersion
        )
        connections.append(connection)
        return connection
    }

    @Test("a remote with the key learns who the Mac is and gets its playback on connect")
    func connects() async throws {
        playback = .preparing(title: "Dig - S01E02")
        let server = try await startServer()
        let connection = try await connect(to: server)
        #expect(connection.identity == identity)
        var reports = connection.playback.makeAsyncIterator()
        #expect(await reports.next() == .preparing(title: "Dig - S01E02"))
    }

    @Test("commands from a remote reach the Mac in the order they were sent")
    func commands() async throws {
        let server = try await startServer()
        let connection = try await connect(to: server)
        let sent: [RemoteCommand] = [
            .play, .seek(to: 300), .skip(by: -10), .skip(by: 10), .pause, .seek(to: 0),
        ]
        for command in sent { connection.send(command) }
        await wait { performed.count == sent.count }
        #expect(performed == sent)
    }

    @Test("a remote holding another key is refused, and its commands never arrive")
    func refusesOtherKeys() async throws {
        let server = try await startServer()
        await #expect(throws: ConnectionFailure.unverified) {
            _ = try await self.connect(to: server, with: RemoteKey.random())
        }
        let connection = try await connect(to: server)
        connection.send(.play)
        await wait { performed == [.play] }
        #expect(performed == [.play])
    }

    @Test("every connected remote hears when playback changes")
    func broadcasts() async throws {
        let server = try await startServer()
        let first = try await connect(to: server)
        let second = try await connect(to: server)
        var firstReports = first.playback.makeAsyncIterator()
        var secondReports = second.playback.makeAsyncIterator()
        #expect(await firstReports.next() == .nothingOpen)
        #expect(await secondReports.next() == .nothingOpen)

        playback = .failed(title: "Dig - S01E02", message: "The network is unavailable.")
        server.playbackChanged()
        #expect(await firstReports.next() == playback)
        #expect(await secondReports.next() == playback)
    }

    @Test("while a video plays, the Mac sends its playback again without being asked")
    func resendsWhilePlaying() async throws {
        playback = .ready(
            title: "Dig - S01E02",
            transport: RemoteTransport(isPlaying: true, position: 10, rate: 1, duration: 600)
        )
        let server = try await startServer(resendInterval: .milliseconds(50))
        let connection = try await connect(to: server)
        var reports = connection.playback.makeAsyncIterator()
        #expect(await reports.next() == playback)
        #expect(await reports.next() == playback)
        #expect(await reports.next() == playback)
    }

    @Test("a paused video's playback is sent only when it changes")
    func quietWhilePaused() async throws {
        playback = .ready(
            title: "Dig - S01E02",
            transport: RemoteTransport(isPlaying: false, position: 10, rate: 0, duration: 600)
        )
        let server = try await startServer(resendInterval: .milliseconds(20))
        let connection = try await connect(to: server)
        let reports = Recorder(connection.playback)
        await wait { reports.values.count == 1 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(reports.values == [playback])
    }

    @Test("a Mac speaking a newer or older version is reported, naming the app to update")
    func incompatible() async throws {
        let newer = try await startServer(protocolVersion: RemoteProtocol.version + 1)
        await #expect(throws: ConnectionFailure.incompatible(.updateThisApp)) {
            _ = try await self.connect(to: newer)
        }
        let older = try await startServer(protocolVersion: RemoteProtocol.version - 1)
        await #expect(throws: ConnectionFailure.incompatible(.updatePeerApp)) {
            _ = try await self.connect(to: older)
        }
        #expect(performed.isEmpty)
    }

    @Test("when iCloud Keychain delivers a new key, the Mac listens with it")
    func adoptsNewKey() async throws {
        let server = try await startServer()
        let oldPort = server.port
        let newKey = RemoteKey.random()
        store.current = newKey

        // The connection that reveals the change is turned away while the listener restarts.
        await #expect(throws: ConnectionFailure.self) {
            _ = try await self.connect(to: server, with: newKey)
        }
        await wait { server.port != nil && server.port != oldPort }
        let connection = try await connect(to: server, with: newKey)
        #expect(connection.identity == identity)
        await #expect(throws: ConnectionFailure.unverified) {
            _ = try await self.connect(to: server, with: self.key)
        }
    }

    @Test("without a usable keychain the server doesn't listen")
    func keychainUnavailable() async throws {
        store.failure = MemoryKeyStore.Unavailable()
        let server = RemoteControlServer(keyStore: store, identity: identity, advertises: false)
        servers.append(server)
        await #expect(throws: MemoryKeyStore.Unavailable.self) {
            try await server.start(playback: { .nothingOpen }, perform: { _ in })
        }
        #expect(server.port == nil)
    }

    @Test(
        "cancelling a connection attempt abandons it at once instead of waiting out the handshake"
    )
    func cancelledAttempt() async throws {
        // A listener that accepts TCP and never answers TLS, like a Mac that stalls mid-handshake.
        let silent = try NWListener(using: .tcp)
        let accepted = Mutex<[NWConnection]>([])
        silent.newConnectionHandler = { connection in
            accepted.withLock { $0.append(connection) }
            connection.start(queue: .global())
        }
        let ready = AsyncStream<UInt16> { continuation in
            silent.stateUpdateHandler = { state in
                if case .ready = state, let port = silent.port { continuation.yield(port.rawValue) }
            }
        }
        silent.start(queue: .global())
        defer {
            silent.cancel()
            for connection in accepted.withLock({ $0 }) { connection.cancel() }
        }
        var ports = ready.makeAsyncIterator()
        let port = try #require(await ports.next())

        let key = key
        let started = ContinuousClock.now
        let attempt = Task {
            try await NetworkMacConnector().connect(
                to: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!),
                key: key
            )
        }
        try await Task.sleep(for: .milliseconds(200))
        attempt.cancel()
        await #expect(throws: ConnectionFailure.self) { _ = try await attempt.value }
        #expect(ContinuousClock.now - started < .seconds(2))
    }

    @Test("a remote that closes its connection stops receiving, and others carry on")
    func remoteCloses() async throws {
        let server = try await startServer()
        let leaving = try await connect(to: server)
        let staying = try await connect(to: server)
        leaving.close()
        var reports = staying.playback.makeAsyncIterator()
        #expect(await reports.next() == .nothingOpen)
        playback = .preparing(title: "Dig - S01E03")
        server.playbackChanged()
        #expect(await reports.next() == playback)
    }
}

/// A key store in memory that can be told to fail like an unsigned build's keychain.
final class MemoryKeyStore: RemoteKeyStore {
    struct Unavailable: Error, Equatable {}

    private struct State {
        var key: RemoteKey?
        var failure: Unavailable?
    }

    private let state: Mutex<State>

    init(_ key: RemoteKey?) {
        state = Mutex(State(key: key))
    }

    var current: RemoteKey? {
        get { state.withLock { $0.key } }
        set { state.withLock { $0.key = newValue } }
    }

    var failure: Unavailable? {
        get { state.withLock { $0.failure } }
        set { state.withLock { $0.failure = newValue } }
    }

    func key() throws -> RemoteKey? {
        try state.withLock { state in
            if let failure = state.failure { throw failure }
            return state.key
        }
    }

    func keyCreatingIfNeeded() throws -> RemoteKey {
        try state.withLock { state in
            if let failure = state.failure { throw failure }
            if let key = state.key { return key }
            let key = RemoteKey.random()
            state.key = key
            return key
        }
    }
}

/// Collects a stream's values on the main actor as they arrive.
@MainActor
final class Recorder<Value: Sendable> {
    private(set) var values: [Value] = []
    private var task: Task<Void, Never>?

    init(_ stream: AsyncStream<Value>) {
        task = Task { [weak self] in
            for await value in stream { self?.values.append(value) }
        }
    }

    deinit { task?.cancel() }
}

@MainActor
func wait(timeout: Duration = .seconds(5), until condition: () -> Bool) async {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(2))
    }
}
