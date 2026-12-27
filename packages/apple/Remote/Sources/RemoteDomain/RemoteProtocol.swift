/// The control channel's version and the rule for whether two sides can talk.
public enum RemoteProtocol {
    /// The version this build speaks. Raise it for any change an older peer can't read.
    public static let version = 1

    /// Whether this side, speaking `local`, can talk to a peer speaking `peer`, and if not, which
    /// side needs an update.
    public static func compatibility(ofPeer peer: Int, local: Int = version) -> Compatibility {
        if peer > local {
            .updateThisApp
        } else if peer < local {
            .updatePeerApp
        } else {
            .compatible
        }
    }
}

/// Whether two sides of the control channel can talk.
public enum Compatibility: Equatable, Sendable {
    case compatible
    /// The peer is newer: this app needs an update.
    case updateThisApp
    /// The peer is older: the app on the other device needs an update.
    case updatePeerApp
}
