import Foundation

/// The secret that a Mac and a remote share: whoever holds it may control Airlift's playback and
/// learn what it plays.
///
/// One key serves every device on an Apple Account; there is no per-device pairing. Its bytes
/// never appear in descriptions, so logging a key can't leak it.
public struct RemoteKey: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible
{
    /// The length of every key, in bytes: 256 bits.
    public static let byteCount = 32

    /// The key's bytes, always ``byteCount`` long.
    public let bytes: Data

    /// A key from stored bytes, or nil when they aren't a key's length.
    public init?(bytes: Data) {
        guard bytes.count == Self.byteCount else { return nil }
        self.bytes = bytes
    }

    /// A new key from the system's cryptographically secure random number generator.
    public static func random() -> RemoteKey {
        var generator = SystemRandomNumberGenerator()
        let bytes = Data(
            (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        )
        // Exactly `byteCount` bytes always make a key.
        return RemoteKey(bytes: bytes)!
    }

    public var description: String { "RemoteKey(redacted)" }
    public var debugDescription: String { description }
}
