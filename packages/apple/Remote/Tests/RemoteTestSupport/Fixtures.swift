import Foundation
import RemoteDomain
import RemoteFeature

/// Macs, advertisements and playback for the suites.
public enum Fixtures {
    public static let studio = MacIdentity(
        installID: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!,
        name: "Studio"
    )
    public static let laptop = MacIdentity(
        installID: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!,
        name: "Laptop"
    )

    public static let studioAd = AdvertisedMac(serviceName: "Airlift 1A2B")
    public static let laptopAd = AdvertisedMac(serviceName: "Airlift 3C4D")
    public static let strangerAd = AdvertisedMac(serviceName: "Airlift 5E6F")

    public static let key = RemoteKey(bytes: Data(repeating: 7, count: RemoteKey.byteCount))!

    public static func playing(at position: TimeInterval = 724, duration: TimeInterval = 3090)
        -> RemotePlayback
    {
        .ready(
            title: "Dig - S01E02",
            transport: RemoteTransport(
                isPlaying: true,
                position: position,
                rate: 1,
                duration: duration
            )
        )
    }

    public static func paused(at position: TimeInterval = 724, duration: TimeInterval = 3090)
        -> RemotePlayback
    {
        .ready(
            title: "Dig - S01E02",
            transport: RemoteTransport(
                isPlaying: false,
                position: position,
                rate: 0,
                duration: duration
            )
        )
    }
}
