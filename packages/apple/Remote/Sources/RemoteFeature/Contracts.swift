import Foundation
import RemoteDomain

/// Where the remote key lives: iCloud Keychain in the apps, memory in tests.
public protocol RemoteKeyStore: Sendable {
    /// The account's remote key, or nil when none has reached this device yet.
    func key() throws -> RemoteKey?

    /// The account's remote key, creating and saving a new one when there is none. The Mac calls
    /// this; remotes only read.
    func keyCreatingIfNeeded() throws -> RemoteKey
}

/// An Airlift a browser found advertised on the local network, not yet verified: anyone's
/// Airlift advertises the same way.
public struct AdvertisedMac: Hashable, Sendable {
    /// The Bonjour instance name, random on every launch of the Mac's Airlift.
    public let serviceName: String

    public init(serviceName: String) {
        self.serviceName = serviceName
    }
}

/// What a browser reports while it looks for Airlift on the network.
public enum BrowseEvent: Equatable, Sendable {
    /// Every Airlift advertised right now; each event replaces the previous set.
    case found(Set<AdvertisedMac>)
    /// The person hasn't allowed this app to use the local network.
    case localNetworkDenied
}

/// Finds Airlift advertised on the local network.
public protocol MacBrowser: Sendable {
    /// Browses until the consumer stops iterating, reporting each change.
    func browse() -> AsyncStream<BrowseEvent>
}

/// Why a remote couldn't connect to an advertised Airlift.
public enum ConnectionFailure: Error, Equatable, Sendable {
    /// The Mac didn't accept this device's key: it belongs to another Apple Account, or one side
    /// doesn't have the current key yet.
    case unverified
    /// The two sides speak incompatible versions of the control channel.
    case incompatible(Compatibility)
    /// The local network isn't allowed for this app.
    case localNetworkDenied
    /// Nothing answered, or the connection broke before the Mac introduced itself.
    case unreachable
}

/// Opens control connections to Macs.
public protocol MacConnector: Sendable {
    /// Connects to `mac` with `key`, exchanges hellos, and returns once the Mac has introduced
    /// itself.
    func connect(to mac: AdvertisedMac, key: RemoteKey) async throws(ConnectionFailure)
        -> any MacConnection
}

/// An open control connection to one Mac.
public protocol MacConnection: AnyObject, Sendable {
    /// Who the Mac said it is.
    var identity: MacIdentity { get }

    /// The Mac's playback, starting with what it sends on connect. Finishes when the connection
    /// ends, from either side.
    var playback: AsyncStream<RemotePlayback> { get }

    /// Sends a command; commands arrive at the Mac in the order they were sent.
    func send(_ command: RemoteCommand)

    /// Closes the connection and finishes ``playback``.
    func close()
}
