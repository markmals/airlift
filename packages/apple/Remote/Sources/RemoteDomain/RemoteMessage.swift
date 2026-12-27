import Foundation

/// One message on the control channel; each WebSocket frame carries one, as JSON.
public enum RemoteMessage: Codable, Equatable, Sendable {
    /// The first message each side sends after the handshake.
    case hello(RemoteHello)
    /// From the Mac: its playback, on connect and whenever it changes.
    case playback(RemotePlayback)
    /// From a remote: what to do with the open video.
    case command(RemoteCommand)

    /// The message as a frame's JSON.
    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// The message a frame's JSON holds. Throws on anything else.
    public init(decoding frame: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: frame)
    }
}

/// How each side introduces itself after the handshake.
public struct RemoteHello: Codable, Equatable, Sendable {
    /// The control channel's version the sender speaks; see ``RemoteProtocol``.
    public var protocolVersion: Int
    /// The Mac's identity; nil from a remote.
    public var mac: MacIdentity?

    public init(protocolVersion: Int = RemoteProtocol.version, mac: MacIdentity? = nil) {
        self.protocolVersion = protocolVersion
        self.mac = mac
    }
}

/// A Mac running Airlift, as its remotes know it. It travels only inside the encrypted channel,
/// never in the Mac's Bonjour advertisement.
public struct MacIdentity: Codable, Hashable, Sendable {
    /// Random, created once per Mac user account; stays the same across launches and networks.
    public var installID: UUID
    /// The Mac's computer name, for people to tell their Macs apart.
    public var name: String

    public init(installID: UUID, name: String) {
        self.installID = installID
        self.name = name
    }
}
