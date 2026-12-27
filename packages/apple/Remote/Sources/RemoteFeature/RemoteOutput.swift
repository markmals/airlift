/// A request that leaves the Remote feature. The application shell resolves it.
public enum RemoteOutput: Equatable, Sendable {
    /// Open this app's page in Settings, where the person allows local network access.
    case openSettings
}
