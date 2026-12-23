import Foundation
import RemoteDomain
import RemoteFeature
import Synchronization

/// What the harness's network and keychain do, one scenario per remote state.
enum Scenario: String, CaseIterable {
    case oneMac = "One Mac Playing"
    case severalMacs = "Several Macs"
    case nothingOpen = "Nothing Open"
    case preparing = "Getting Ready"
    case failed = "Failed to Play"
    case localNetworkDenied = "Local Network Denied"
    case noKey = "No Key"
    case unverified = "Airlift That Can’t Be Verified"
    case noAirlift = "No Airlift"
    case incompatible = "Incompatible Versions"
    case droppedConnection = "Dropped Connection"
}

/// Fixture Macs for a scenario: the harness's key store, browser and connector in one. Nothing
/// here touches the network or the keychain.
final class FixtureMacs: RemoteKeyStore, MacBrowser, MacConnector {
    private static let key = RemoteKey(bytes: Data(repeating: 1, count: RemoteKey.byteCount))!
    private static let studio = MacIdentity(installID: UUID(), name: "Studio")
    private static let laptop = MacIdentity(installID: UUID(), name: "Laptop")
    private static let studioAd = AdvertisedMac(serviceName: "Airlift 1A2B3C")
    private static let laptopAd = AdvertisedMac(serviceName: "Airlift 4D5E6F")

    let scenario: Scenario

    init(scenario: Scenario) {
        self.scenario = scenario
    }

    func key() throws -> RemoteKey? { scenario == .noKey ? nil : Self.key }

    func keyCreatingIfNeeded() throws -> RemoteKey { Self.key }

    func browse() -> AsyncStream<BrowseEvent> {
        let scenario = scenario
        return AsyncStream { continuation in
            switch scenario {
            case .localNetworkDenied: continuation.yield(.localNetworkDenied)
            case .noAirlift: continuation.yield(.found([]))
            case .severalMacs: continuation.yield(.found([Self.studioAd, Self.laptopAd]))
            default: continuation.yield(.found([Self.studioAd]))
            }
        }
    }

    func connect(to mac: AdvertisedMac, key: RemoteKey) async throws(ConnectionFailure)
        -> any MacConnection
    {
        // A real handshake takes a moment; so does this one, so "connecting" shows.
        try? await Task.sleep(for: .milliseconds(600))
        switch scenario {
        case .unverified: throw .unverified
        case .incompatible: throw .incompatible(.updateThisApp)
        default: break
        }
        let identity = mac == Self.laptopAd ? Self.laptop : Self.studio
        let shown: SimulatedMac.Shown =
            switch (scenario, mac == Self.laptopAd) {
            case (_, true), (.nothingOpen, _): .nothingOpen
            case (.preparing, _): .preparing
            case (.failed, _): .failed
            default: .ready
            }
        return SimulatedMac(
            identity: identity,
            shown: shown,
            dropsAfter: scenario == .droppedConnection ? .seconds(5) : nil
        )
    }
}

/// A Mac's Airlift playing a 51-minute episode: it carries out commands and reports its
/// playback the way the real one does.
final class SimulatedMac: MacConnection {
    enum Shown {
        case ready, nothingOpen, preparing, failed
    }

    private struct Player {
        var isPlaying = true
        var position: TimeInterval = 724
        var since = ContinuousClock.now

        func position(at instant: ContinuousClock.Instant) -> TimeInterval {
            guard isPlaying else { return position }
            let elapsed = instant - since
            return min(SimulatedMac.duration, position + Double(elapsed.components.seconds))
        }
    }

    private static let title = "Dig - S01E02"
    private static let duration: TimeInterval = 3090

    let identity: MacIdentity
    let playback: AsyncStream<RemotePlayback>
    private let continuation: AsyncStream<RemotePlayback>.Continuation
    private let shown: Shown
    private let player = Mutex(Player())

    init(identity: MacIdentity, shown: Shown, dropsAfter: Duration?) {
        self.identity = identity
        self.shown = shown
        (playback, continuation) = AsyncStream.makeStream(of: RemotePlayback.self)
        report()
        if let dropsAfter {
            let continuation = continuation
            Task {
                try? await Task.sleep(for: dropsAfter)
                continuation.finish()
            }
        }
    }

    func send(_ command: RemoteCommand) {
        guard shown == .ready else { return }
        player.withLock { player in
            let now = ContinuousClock.now
            player.position = player.position(at: now)
            player.since = now
            switch command {
            case .play: player.isPlaying = true
            case .pause: player.isPlaying = false
            case .seek(let time): player.position = min(max(0, time), Self.duration)
            case .skip(let interval):
                player.position = min(max(0, player.position + interval), Self.duration)
            }
        }
        report()
    }

    func close() {
        continuation.finish()
    }

    private func report() {
        switch shown {
        case .nothingOpen:
            continuation.yield(.nothingOpen)
        case .preparing:
            continuation.yield(.preparing(title: Self.title))
        case .failed:
            continuation.yield(
                .failed(
                    title: Self.title,
                    message:
                        "The operation couldn’t be completed. (AVFoundationErrorDomain error -11800.)"
                )
            )
        case .ready:
            let player = player.withLock { $0 }
            continuation.yield(
                .ready(
                    title: Self.title,
                    transport: RemoteTransport(
                        isPlaying: player.isPlaying,
                        position: player.position(at: .now),
                        rate: player.isPlaying ? 1 : 0,
                        duration: Self.duration
                    )
                )
            )
        }
    }
}
