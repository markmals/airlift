import RemoteDomain

/// What the remote can tell the person right now, most important first: a problem they can fix,
/// the Mac they control, or what the remote is still doing.
public enum RemoteSituation: Equatable, Sendable {
    /// Looking for the person's Macs.
    case searching
    /// The person hasn't allowed local network access; they can in Settings.
    case localNetworkDenied
    /// The remote key hasn't reached this device through iCloud Keychain.
    case noKey
    /// Airlift is on the network, but no Mac accepted this device's key.
    case unverifiedOnly
    /// No Airlift has been found on this network.
    case noAirlift
    /// A Mac's Airlift speaks an incompatible version: `.updateThisApp` or `.updatePeerApp`.
    case incompatible(Compatibility)
    /// Several of the person's Macs run Airlift; the person chooses one, listed by name.
    case choosing([MacIdentity])
    /// Connecting to the chosen Mac; `afterDrop` when its connection dropped and the remote is
    /// reconnecting.
    case connecting(MacIdentity, afterDrop: Bool)
    /// Controlling the Mac, which last reported `playback`.
    case connected(MacIdentity, RemotePlayback)
}
