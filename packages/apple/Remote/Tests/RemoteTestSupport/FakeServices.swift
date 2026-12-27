import Foundation
import RemoteDomain
import RemoteFeature
import Synchronization

/// A key store in memory. `nil` until a test or `keyCreatingIfNeeded()` puts a key in it.
public final class FakeKeyStore: RemoteKeyStore {
    private let stored: Mutex<RemoteKey?>

    public init(_ key: RemoteKey? = nil) {
        stored = Mutex(key)
    }

    /// The stored key; set it to simulate iCloud Keychain delivering or replacing one.
    public var current: RemoteKey? {
        get { stored.withLock { $0 } }
        set { stored.withLock { $0 = newValue } }
    }

    public func key() throws -> RemoteKey? { current }

    public func keyCreatingIfNeeded() throws -> RemoteKey {
        stored.withLock { stored in
            if let stored { return stored }
            let key = RemoteKey.random()
            stored = key
            return key
        }
    }
}

/// A browser whose results a test emits. Events emitted before the model starts iterating are
/// buffered, so emitting right after `start()` is safe.
public final class FakeBrowser: MacBrowser {
    private let continuations = Mutex<[UUID: AsyncStream<BrowseEvent>.Continuation]>([:])

    public init() {}

    /// How many browses are running.
    public var activeBrowses: Int { continuations.withLock { $0.count } }

    public func browse() -> AsyncStream<BrowseEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: BrowseEvent.self)
        let id = UUID()
        continuation.onTermination = { [weak self] _ in
            _ = self?.continuations.withLock { $0.removeValue(forKey: id) }
        }
        continuations.withLock { $0[id] = continuation }
        return stream
    }

    /// Reports `event` to every running browse.
    public func emit(_ event: BrowseEvent) {
        for continuation in continuations.withLock({ Array($0.values) }) {
            continuation.yield(event)
        }
    }
}

/// A connector whose attempts wait until a test answers them, so a test decides each outcome
/// and its order. A cancelled attempt fails as unreachable.
public final class FakeConnector: MacConnector {
    private struct Pending {
        let id: UUID
        let mac: AdvertisedMac
        let continuation: CheckedContinuation<Result<any MacConnection, ConnectionFailure>, Never>
    }

    private struct State {
        var attempts: [(mac: AdvertisedMac, key: RemoteKey)] = []
        var pending: [Pending] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// The Macs connected to, in order, one entry per attempt.
    public var attempts: [AdvertisedMac] { state.withLock { $0.attempts.map(\.mac) } }
    /// The keys used, in order, one entry per attempt.
    public var keys: [RemoteKey] { state.withLock { $0.attempts.map(\.key) } }

    /// How many attempts to `mac` are waiting for an answer.
    public func pendingAttempts(to mac: AdvertisedMac) -> Int {
        state.withLock { $0.pending.count { $0.mac == mac } }
    }

    public func connect(to mac: AdvertisedMac, key: RemoteKey) async throws(ConnectionFailure)
        -> any MacConnection
    {
        let id = UUID()
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                state.withLock {
                    $0.attempts.append((mac, key))
                    $0.pending.append(Pending(id: id, mac: mac, continuation: continuation))
                }
            }
        } onCancel: {
            let pending = state.withLock { state in
                state.pending.firstIndex { $0.id == id }.map { state.pending.remove(at: $0) }
            }
            pending?.continuation.resume(returning: .failure(.unreachable))
        }
        return try result.get()
    }

    /// Answers the oldest waiting attempt to `mac`: the Mac accepts the key and introduces
    /// itself as `identity`.
    @discardableResult
    public func accept(_ mac: AdvertisedMac, as identity: MacIdentity) -> FakeConnection {
        let connection = FakeConnection(identity: identity)
        answer(mac, with: .success(connection))
        return connection
    }

    /// Fails the oldest waiting attempt to `mac`.
    public func fail(_ mac: AdvertisedMac, with failure: ConnectionFailure) {
        answer(mac, with: .failure(failure))
    }

    private func answer(
        _ mac: AdvertisedMac,
        with result: Result<any MacConnection, ConnectionFailure>
    ) {
        let pending = state.withLock { state in
            state.pending.firstIndex { $0.mac == mac }.map { state.pending.remove(at: $0) }
        }
        precondition(pending != nil, "no attempt to \(mac.serviceName) is waiting")
        pending?.continuation.resume(returning: result)
    }
}

/// A connection a test drives: it reports the Mac's playback and records the commands sent.
public final class FakeConnection: MacConnection {
    private struct State {
        var sent: [RemoteCommand] = []
        var isClosed = false
    }

    public let identity: MacIdentity
    public let playback: AsyncStream<RemotePlayback>
    private let continuation: AsyncStream<RemotePlayback>.Continuation
    private let state = Mutex(State())

    public init(identity: MacIdentity) {
        self.identity = identity
        (playback, continuation) = AsyncStream.makeStream(of: RemotePlayback.self)
    }

    /// The commands sent, in order.
    public var sent: [RemoteCommand] { state.withLock { $0.sent } }
    /// Whether the remote closed the connection.
    public var isClosed: Bool { state.withLock { $0.isClosed } }

    /// The Mac reports `playback`.
    public func report(_ playback: RemotePlayback) {
        continuation.yield(playback)
    }

    /// The connection breaks from the Mac's side.
    public func drop() {
        continuation.finish()
    }

    public func send(_ command: RemoteCommand) {
        state.withLock { $0.sent.append(command) }
    }

    public func close() {
        state.withLock { $0.isClosed = true }
        continuation.finish()
    }
}

/// Sleeps that last until a test says the time has passed. A cancelled sleep throws.
public final class ManualSleeper: Sendable {
    private struct Sleep {
        let id: UUID
        let duration: Duration
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let sleeps = Mutex<[Sleep]>([])

    public init() {}

    /// The durations of the sleeps in progress.
    public var pending: [Duration] { sleeps.withLock { $0.map(\.duration) } }

    public func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                sleeps.withLock {
                    $0.append(Sleep(id: id, duration: duration, continuation: continuation))
                }
            }
        } onCancel: {
            let sleep = sleeps.withLock { sleeps in
                sleeps.firstIndex { $0.id == id }.map { sleeps.remove(at: $0) }
            }
            sleep?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Ends every sleep in progress that lasts `duration`.
    public func elapse(_ duration: Duration) {
        let ended = sleeps.withLock { sleeps in
            let ended = sleeps.filter { $0.duration == duration }
            sleeps.removeAll { $0.duration == duration }
            return ended
        }
        for sleep in ended { sleep.continuation.resume() }
    }
}
