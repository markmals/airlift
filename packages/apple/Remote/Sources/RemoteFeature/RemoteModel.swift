import Foundation
import Observation
import RemoteDomain

/// The iPhone remote's state: the person's Macs on this network, the one it controls, and that
/// Mac's playback.
///
/// While started, the model browses for Airlift and connects to every advertised instance with
/// the remote key; the Macs that accept the key are the person's. With one, it controls that Mac.
/// With several, the person chooses, and the model prefers that Mac next time. Commands go to the
/// chosen Mac, which owns playback: the model never changes playback state itself.
@MainActor
@Observable
public final class RemoteModel {
    /// How long the model looks before saying no Airlift is on the network.
    public static let searchPatience: Duration = .seconds(4)
    /// How often the model reads the key again and retries Macs it couldn't connect to.
    public static let retryInterval: Duration = .seconds(3)

    @ObservationIgnored private let keyStore: any RemoteKeyStore
    @ObservationIgnored private let browser: any MacBrowser
    @ObservationIgnored private let connector: any MacConnector
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let now: @Sendable () -> ContinuousClock.Instant

    /// - Parameters:
    ///   - defaults: Remembers the Mac the person chose last.
    ///   - sleep: Waits out the search patience and the retry interval.
    ///   - now: Stamps each playback report, so the time shown can advance between reports.
    public init(
        keyStore: any RemoteKeyStore,
        browser: any MacBrowser,
        connector: any MacConnector,
        defaults: UserDefaults = .standard,
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.keyStore = keyStore
        self.browser = browser
        self.connector = connector
        self.defaults = defaults
        self.sleep = sleep
        self.now = now
    }

    /// What the remote can tell the person right now.
    public var situation: RemoteSituation {
        if localNetworkDenied { return .localNetworkDenied }
        if keyMissing { return .noKey }
        if let id = chosenID, let identity = identities[id] {
            if isConnected(id), let report = reports[id] {
                return .connected(identity, report.playback)
            }
            return .connecting(identity, afterDrop: droppedIDs.contains(id))
        }
        let verified = macs
        if verified.count > 1 { return .choosing(verified) }
        for case .incompatible(let compatibility) in failures.values {
            return .incompatible(compatibility)
        }
        if failures.values.contains(.unverified) { return .unverifiedOnly }
        if patienceElapsed, advertised.allSatisfy({ failures[$0] == .unreachable }) {
            return .noAirlift
        }
        return .searching
    }

    /// The person's Macs that accepted the key, by name.
    public var macs: [MacIdentity] {
        Set(endpoints.values.compactMap(\.identity)).sorted {
            ($0.name, $0.installID.uuidString) < ($1.name, $1.installID.uuidString)
        }
    }

    /// The Mac the remote controls, if any.
    public var chosenMac: MacIdentity? { chosenID.flatMap { identities[$0] } }

    /// Starts looking for the person's Macs and connecting to them. Call when the app comes to
    /// the foreground.
    public func start() {
        guard !isRunning else { return }
        isRunning = true
        readKey()
        let events = browser.browse()
        tasks.append(
            Task { [weak self] in
                for await event in events { self?.handle(event) }
            }
        )
        tasks.append(
            Task { [weak self, sleep] in
                do { try await sleep(Self.searchPatience) } catch { return }
                self?.patienceElapsed = true
            }
        )
        tasks.append(
            Task { [weak self, sleep] in
                while true {
                    do { try await sleep(Self.retryInterval) } catch { return }
                    guard let self else { return }
                    readKey()
                    connectToAdvertisedMacs(retryingFailures: true)
                }
            }
        )
    }

    /// Closes every connection and stops looking. Call when the app leaves the foreground.
    public func stop() {
        guard isRunning else { return }
        isRunning = false
        for task in tasks + Array(attempts.values) + Array(receivers.values) { task.cancel() }
        for connection in connections.values { connection.close() }
        tasks = []
        attempts = [:]
        receivers = [:]
        connections = [:]
        key = nil
        keyMissing = false
        browseDenied = false
        patienceElapsed = false
        advertised = []
        endpoints = [:]
        failures = [:]
        owners = [:]
        identities = [:]
        reports = [:]
        chosenID = nil
        chosenByPerson = false
        droppedIDs = []
    }

    /// Controls `mac` from now on, and prefers it next time.
    public func choose(_ mac: MacIdentity) {
        guard macs.contains(mac) else { return }
        chosenID = mac.installID
        chosenByPerson = true
        defaults.set(mac.installID.uuidString, forKey: Self.preferredMacKey)
    }

    /// Plays the chosen Mac's video. Does nothing unless a video is ready.
    public func play() { send(.play) }

    /// Pauses the chosen Mac's video. Does nothing unless a video is ready.
    public func pause() { send(.pause) }

    /// Moves the chosen Mac's video to `time`, in seconds. Does nothing unless a video is ready.
    public func seek(to time: TimeInterval) { send(.seek(to: time)) }

    /// Moves the chosen Mac's video by `interval` seconds from where the Mac's player is. Does
    /// nothing unless a video is ready.
    public func skip(by interval: TimeInterval) { send(.skip(by: interval)) }

    /// The chosen Mac's time in the video at `instant`, advanced from its last report; nil unless
    /// a video is ready.
    public func position(at instant: ContinuousClock.Instant) -> TimeInterval? {
        guard let id = chosenID, isConnected(id), let report = reports[id],
            let transport = report.playback.transport
        else { return nil }
        return transport.position(after: instant - report.receivedAt)
    }

    // MARK: Connections

    private static let preferredMacKey = "RemoteModel.preferredMac"

    /// Where an advertised Airlift stands.
    private enum Endpoint: Equatable {
        case connecting
        case verified(MacIdentity)
        /// Not connected: the last attempt failed or the connection dropped. The retry interval
        /// tries again.
        case idle

        var identity: MacIdentity? {
            if case .verified(let identity) = self { identity } else { nil }
        }
    }

    /// A Mac's last playback report and when it arrived.
    private struct Report: Equatable {
        let playback: RemotePlayback
        let receivedAt: ContinuousClock.Instant
    }

    private var isRunning = false
    private var keyMissing = false
    private var browseDenied = false
    private var patienceElapsed = false
    private var advertised: Set<AdvertisedMac> = []
    private var endpoints: [AdvertisedMac: Endpoint] = [:]
    /// Why each advertisement's last attempt failed, kept while a retry runs so the remote's
    /// message doesn't flicker; cleared when the Mac accepts.
    private var failures: [AdvertisedMac: ConnectionFailure] = [:]
    /// The Mac behind each advertisement that ever accepted the key, kept through a dropped
    /// connection so the remote knows which Mac it is reconnecting to.
    private var owners: [AdvertisedMac: UUID] = [:]
    private var identities: [UUID: MacIdentity] = [:]
    private var reports: [UUID: Report] = [:]
    private var chosenID: UUID?
    /// Whether the person chose the Mac in this session, rather than the model on their behalf.
    private var chosenByPerson = false
    private var droppedIDs: Set<UUID> = []

    @ObservationIgnored private var key: RemoteKey?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var attempts: [AdvertisedMac: Task<Void, Never>] = [:]
    @ObservationIgnored private var receivers: [AdvertisedMac: Task<Void, Never>] = [:]
    @ObservationIgnored private var connections: [AdvertisedMac: any MacConnection] = [:]

    private var preferredID: UUID? {
        defaults.string(forKey: Self.preferredMacKey).flatMap(UUID.init(uuidString:))
    }

    /// Denied while browsing, or while connecting to an Airlift the browser found.
    private var localNetworkDenied: Bool {
        browseDenied || failures.values.contains(.localNetworkDenied)
    }

    private func isConnected(_ id: UUID) -> Bool {
        endpoints.values.contains { $0.identity?.installID == id }
    }

    private func readKey() {
        key = try? keyStore.key()
        keyMissing = key == nil
    }

    private func handle(_ event: BrowseEvent) {
        switch event {
        case .localNetworkDenied:
            browseDenied = true
        case .found(let found):
            browseDenied = false
            advertised = found
            for gone in endpoints.keys where !found.contains(gone) { forget(gone) }
            if let id = chosenID, !owners.values.contains(id) {
                chosenID = nil
                chosenByPerson = false
                droppedIDs.remove(id)
            }
            connectToAdvertisedMacs(retryingFailures: false)
            chooseAutomatically()
        }
    }

    private func forget(_ ad: AdvertisedMac) {
        attempts.removeValue(forKey: ad)?.cancel()
        receivers.removeValue(forKey: ad)?.cancel()
        connections.removeValue(forKey: ad)?.close()
        endpoints[ad] = nil
        failures[ad] = nil
        if let id = owners.removeValue(forKey: ad), !owners.values.contains(id) {
            reports[id] = nil
        }
    }

    private func connectToAdvertisedMacs(retryingFailures: Bool) {
        guard isRunning, let key else { return }
        for ad in advertised {
            switch endpoints[ad] {
            case nil: connect(to: ad, key: key)
            case .idle where retryingFailures: connect(to: ad, key: key)
            default: break
            }
        }
    }

    private func connect(to ad: AdvertisedMac, key: RemoteKey) {
        endpoints[ad] = .connecting
        attempts[ad] = Task { [weak self, connector] in
            let result: Result<any MacConnection, ConnectionFailure>
            do throws(ConnectionFailure) {
                result = .success(try await connector.connect(to: ad, key: key))
            } catch {
                result = .failure(error)
            }
            guard let self, !Task.isCancelled else {
                if case .success(let connection) = result { connection.close() }
                return
            }
            finishConnecting(to: ad, with: result)
        }
    }

    private func finishConnecting(
        to ad: AdvertisedMac,
        with result: Result<any MacConnection, ConnectionFailure>
    ) {
        attempts[ad] = nil
        guard isRunning, endpoints[ad] == .connecting else {
            if case .success(let connection) = result { connection.close() }
            return
        }
        switch result {
        case .failure(let failure):
            endpoints[ad] = .idle
            failures[ad] = failure
        case .success(let connection):
            let identity = connection.identity
            failures[ad] = nil
            connections[ad] = connection
            endpoints[ad] = .verified(identity)
            owners[ad] = identity.installID
            identities[identity.installID] = identity
            receive(from: connection, at: ad)
        }
        chooseAutomatically()
    }

    private func receive(from connection: any MacConnection, at ad: AdvertisedMac) {
        let id = connection.identity.installID
        receivers[ad] = Task { [weak self, now] in
            for await playback in connection.playback {
                self?.reports[id] = Report(playback: playback, receivedAt: now())
                self?.droppedIDs.remove(id)
            }
            self?.connectionEnded(connection, at: ad)
        }
    }

    private func connectionEnded(_ connection: any MacConnection, at ad: AdvertisedMac) {
        guard connections[ad] === connection else { return }
        connections[ad] = nil
        receivers[ad] = nil
        endpoints[ad] = .idle
        let id = connection.identity.installID
        guard !isConnected(id) else { return }
        reports[id] = nil
        if chosenID == id { droppedIDs.insert(id) }
    }

    /// Picks the Mac the person chose before, or the only one once no other Airlift is still
    /// answering, and leaves several to the person. While the search is still settling, a Mac
    /// picked that way gives way when the remembered Mac or a second Mac turns up; once the
    /// person has chosen, or the search has settled, the chosen Mac stays while it is on the
    /// network.
    private func chooseAutomatically() {
        if let id = chosenID, owners.values.contains(id), chosenByPerson || patienceElapsed {
            return
        }
        let verified = macs
        if let preferred = preferredID, verified.contains(where: { $0.installID == preferred }) {
            chosenID = preferred
        } else if verified.count == 1, !endpoints.values.contains(.connecting) {
            chosenID = verified[0].installID
        } else if verified.count > 1 {
            chosenID = nil
        }
    }

    private func send(_ command: RemoteCommand) {
        guard let id = chosenID, reports[id]?.playback.transport != nil,
            let connection = connections.values.first(where: { $0.identity.installID == id })
        else { return }
        connection.send(command)
    }
}
